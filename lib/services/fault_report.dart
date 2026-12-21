import 'arabic_networking_bridge.dart';
import 'casual_english.dart';
import 'english_networking_help.dart';
import 'networking_help_reader.dart';

/// Recognises a message that says something is not working.
///
/// A fault rarely arrives as a question. It arrives as "the link between the
/// switches is down", "i can ping 8.8.8.8 but not google.com", "pc3 suddenly
/// lost connection to everything". None of those has a question mark or a
/// question word, and a router that treats only questions as questions reads
/// them as something else entirely - here, as a build brief, which is how a
/// report of a dead link used to come back as "how many routers do you
/// want?".
///
/// This reader is deliberately narrow in one direction: it never fires on an
/// instruction to build or change something, and an adjective only counts
/// when something is said to be it ("the network is slow", not "a slow WAN
/// link" in a brief).
class FaultReport {
  const FaultReport._();

  /// Something that should work does not.
  static final RegExp _cannotReach = RegExp(
    r"\b(?:cannot|can't|cant|unable\s+to|fails?\s+to|won't|wont|"
    r"will\s+not|doesn't|does\s+not|didn't|did\s+not)\s+"
    r"(?:ping|connect|reach|resolve|access|obtain|get|open|browse|load|"
    r"log\s*in|login|register|join|associate|lease|renew|communicate|talk|"
    r"see)\b",
  );

  /// Something is said to be in a bad state. The adverbs allow "is very
  /// slow", "keeps going down" and "is only intermittently reachable".
  static final RegExp _state = RegExp(
    r'\b(?:is|are|was|were|seems?|seemed|gets?|got|becomes?|became|keeps?|'
    r'kept|goes|went|gone|stays?|stayed|shows?|showed|reads?|appears?|'
    r'feels?|remains?|turned|turns)\s+'
    r'(?:(?:very|really|extremely|pretty|a\s+bit|a\s+little|quite|'
    r'completely|totally|slightly|randomly|constantly|repeatedly|'
    r'intermittently|only|still|again|also|just|suddenly|going|going\s+down|'
    r'going\s+out|down|back|administratively)\s+){0,3}'
    r'(?:down|out|off|dead|red|orange|amber|yellow|unreachable|disabled|'
    r'wrong|missing|broken|lost|flapping|err-?disabled?|shut\s?down|'
    r'saturated|overloaded|unstable|slow|sluggish|flaky|intermittent|laggy|'
    r'congested|looping|dropping|dropped|failed|failing|stuck|frozen|hung)\b',
  );

  /// "keeps going into err-disable", "keeps dropping", "keeps rebooting".
  static final RegExp _keepsOn = RegExp(
    r'\b(?:keeps?|keeps\s+on|continues?\s+to|constantly|repeatedly)\s+'
    r'(?:\w+\s+){0,3}?'
    r'(?:down|out|off|flapping|dropping|dropped|err-?disabled?|looping|'
    r'rebooting|restarting|breaking|failing|timing\s+out|times?\s+out|'
    r'disconnecting|losing\s+connection|losing\s+the\s+link)\b',
  );

  /// An event that is itself a fault, wherever it sits in the sentence.
  static final RegExp _events = RegExp(
    r"\b(?:dropped|dropping|drops\s+(?:out|packets?|connections?|calls?|"
    r"the\s+link|my\s+connection)|disconnects?|disconnected|disconnecting|"
    r"times?\s*out|timed\s*out|freezes?|frozen|hangs?|hung|crashes?|crashed|"
    r"reboots?|rebooted|restarts?|restarted|fails?|failed|failing|broke|"
    r"broken|stops?\s+(?:working|responding)|stopped\s+(?:working|"
    r"responding)|lost\s+(?:connection|connectivity|my\s+connection|network|"
    r"internet|access|the\s+link|it)|err-?disabled?|duplex\s+mismatch|"
    r"asymmetric\s+routing|broadcast\s+storm|mac\s+flap|ip\s+conflict|"
    r"duplicate\s+ip)\b|"
    // "the network drops every hour", "my wifi keeps dropping out"
    r"\b(?:network|internet|connection|link|wi-?fi|signal|vpn|call|"
    r"session|line)s?\s+(?:\w+\s+){0,2}?drops?\b",
  );

  /// A change the user made, then a bad state: "i changed the ip on my pc
  /// and now nothing works". The change names its own suspect, so the
  /// report is answered as a fault even though no symptom word from the
  /// lists above is in it.
  static final RegExp _changedNow = RegExp(
    r'\b(?:changed|moved|removed|deleted|added|replaced|edited|updated|'
    r'swapped|reconfigured|upgraded|rebooted|restarted|reset|renumbered|'
    r're-ip(?:ped)?d?|readdressed|migrated)\b.{0,80}?'
    r'\b(?:and\s+now|but\s+now|now|since\s+then|since)\b.{0,60}?'
    r'\b(?:nothing\s+(?:works?|responds?|pings?|is\s+reachable)|'
    r'no\s+longer\s+(?:works?|responds?|pings?|connects?)|'
    r'(?:everything|it\s+all|the\s+whole\s+\w+)\s+(?:is\s+)?'
    r'(?:down|broke|broken|stopped|gone|dead)|'
    r'it\s+(?:broke|is\s+(?:broken|down|dead|gone)|stopped\s+working|'
    r'won.t\s+(?:start|boot|come\s+up|connect))|'
    r'(?:is\s+)?(?:broken|dead)\b|stopped\s+working|went\s+down|'
    r'broke\b|all\s+gone)\b',
  );

  /// "works here but not there": the shape that already contains its own
  /// boundary. "we can use ospf but not bgp" is a specification and is left
  /// alone by the lookahead.
  static final RegExp _contrast = RegExp(
    r"\b(?:i|we|it|they|users?|everyone|everybody|clients?|phones?|pcs?|"
    r"my\s+[a-z]+|the\s+[a-z]+)\s+(?:can|could)\s+"
    r"(?!use|have|add|get|run|choose|put|make|build|try)\s*"
    r"(?:[a-z0-9.]+\s+){0,5}?but\s+(?:not|cannot|can't|cant|won't|won|don't|"
    r"doesn't|isn't|no\s+one|nothing)\b",
  );

  /// A change followed by a failure names its own prime suspect.
  static final RegExp _afterChange = RegExp(
    r'\b(?:after|since|when)\b.{0,60}?\b(?:broke|broken|stopped|'
    r'nothing\s+(?:works|worked)|no\s+longer|went\s+(?:down|out)|'
    r'everything\s+(?:went\s+)?down|it\s+died)\b',
  );

  static final RegExp _lostConnection = RegExp(
    r'\b(?:lost|loses?|dropped|drops?|keep\s+losing|keeps?\s+losing)\s+'
    r'(?:my\s+|the\s+|its\s+|their\s+|his\s+|her\s+)?'
    r'(?:connection|connectivity|network|internet|link|signal|lease|'
    r'address|ip)\b',
  );

  static final RegExp _abrupt = RegExp(
    r'\b(?:suddenly|all\s+of\s+a\s+sudden|no\s+longer|out\s+of\s+nowhere|'
    r'for\s+no\s+reason)\b',
  );

  /// Something that should be configured is not: "the clock rate is not set",
  /// "ospf is not configured on r2". A statement about a device, not an
  /// instruction - "the clock rate is not set" used to be read as "set the
  /// clock rate" and answered as a change to the plan.
  static final RegExp _unconfigured = RegExp(
    r'\b(?:is|are|was|were|seems?|looks?|reads?|shows?|appears?)\s+'
    r'(?:not|never)\s+(?:been\s+)?(?:set|configured|enabled|applied|'
    r'defined|present)\b|'
    r'\b(?:has|have)\s+(?:not|never)\s+been\s+'
    r'(?:set|configured|enabled|applied)\b',
  );

  /// An instruction to build or change something is not a report, whatever
  /// words it contains: "add a PC that cannot ping the server" is a brief
  /// with a goal, and the planner owns it.
  static final RegExp _imperative = RegExp(
    r'^(?:(?:please|pls|now|can\s+you|could\s+you)\s+)*'
    r'(?:build|create|make|plan|design|draw|generate|add|remove|delete|'
    r'replace|rename|use|connect|put|place|set|give\s+me|show\s+me|list)\b',
  );

  /// The instruction that follows a missing-configuration statement: "the
  /// default route is not set, add one". The missing piece is then the reason
  /// for a change the planner owns, not a fault to diagnose.
  static final RegExp _instructionAfter = RegExp(
    r'(?:,|;|\band\b|\bthen\b|\bso\b)\s*(?:please\s+|can\s+you\s+)?'
    r'(?:build|create|make|plan|add|remove|delete|replace|use|connect|put|'
    r'place|set|configure|enable|disable|fix|turn\s+on)\b',
  );

  /// True when [text] describes something not working.
  static bool isReport(String text) {
    final raw = text.trim().toLowerCase();
    if (raw.isEmpty || raw.length > 600) return false;
    if (ArabicNetworkingBridge.isArabicFaultReport(text)) return true;
    final t = CasualEnglish.canonical(raw);
    if (_imperative.hasMatch(t)) return false;
    final evidence = '$raw\n$t';
    if (EnglishNetworkingHelp.isTroubleReport(raw)) return true;
    if (NetworkingHelpReader.describesSymptom(raw)) return true;
    return _cannotReach.hasMatch(evidence) ||
        _state.hasMatch(evidence) ||
        _keepsOn.hasMatch(evidence) ||
        _events.hasMatch(evidence) ||
        _contrast.hasMatch(evidence) ||
        _afterChange.hasMatch(evidence) ||
        _changedNow.hasMatch(evidence) ||
        _lostConnection.hasMatch(evidence) ||
        _abrupt.hasMatch(evidence) ||
        (_unconfigured.hasMatch(evidence) &&
            !_instructionAfter.hasMatch(evidence));
  }

  /// True when a fault is tied to a change that was just made: "I changed
  /// the IP and now nothing works", "after adding an ACL the network broke".
  /// The change is then the first thing to check, before any ladder for the
  /// symptom itself.
  static bool afterChange(String text) {
    final t = CasualEnglish.canonical(text.trim().toLowerCase());
    return _afterChange.hasMatch(t) || _changedNow.hasMatch(t);
  }
}
