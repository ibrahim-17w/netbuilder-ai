import 'english_networking_help.dart';
import 'nlu/parser.dart' show bridgeBrief;

/// Recognizes requests to learn or diagnose, rather than change a topology.
class NetworkingHelpReader {
  const NetworkingHelpReader._();

  static final _instruction = RegExp(
    r'\b(?:explain|teach|describe|clarify|troubleshoot|diagnose)\b|'
    r'\b(?:help\s+(?:me\s+)?(?:understand|with|troubleshoot)|'
    r'tell\s+me\s+about|'
    r'how\s+(?:to|do\s+i|can\s+i|should\s+i|does|do\s+we)|'
    r'walk\s+me\s+through|step[\s-]*by[\s-]*step|'
    r'(?:give|show)\s+me\s+(?:an?\s+)?(?:example|instructions|steps))\b',
  );

  /// A whole-message WH question ("what is ospf?"). Anchored both ends so a
  /// question riding behind a device inventory is NOT swallowed.
  static final _whQuestion = RegExp(
    r'^(?:what|why|which|where|when|who)\b[^!?.]*[?!.,]?$',
  );
  static final _symptom = RegExp(
    r"\b(?:can(?:not|'t)|unable\s+to|fails?\s+to)\s+"
    r'(?:ping|connect|reach|resolve|access|obtain|get)\b|'
    r"\b(?:no\s+internet|not\s+working|does(?:n't|\s+not)\s+work|"
    r'dropping\s+(?:packets|connections)|slow\s+(?:network|internet|wi[ -]?fi))\b',
  );
  static final _change = RegExp(
    r'^(?:(?:please|can\s+you|could\s+you|now)\s+)*'
    r'(?:add|remove|delete|replace|rename|change|update|use|enable|disable|'
    r'build|create|design|plan|make|configure|connect|set\s+up)\b',
  );
  static final _topic = RegExp(
    r'^(?:and\s+|what\s+about\s+)?(?:ospf|eigrp|bgp|stp|dhcp|dns|nat|'
    r'vlans?|subnetting|subnets?|ipv6|ssh|acls?|vpn|routing|port\s+security)'
    r'[\s?!.,]*$',
  );

  /// "help me" on its own asks for help; "help me build a network" does not,
  /// so the whole message has to be the ask. Arabic reaches it through the
  /// bridge ("ساعدني" -> "help me").
  static final _bareHelpAsk = RegExp(r'^help\s+me[\s?!.,]*$');
  static final _followup = RegExp(
    r'^(?:(?:ok|okay|so|and|alright)\s+)?(?:please\s+)?'
    r'(?:explain\s+(?:it\s+)?more|tell\s+me\s+more|'
    r'give\s+(?:me\s+)?(?:an?\s+)?example|show\s+(?:me\s+)?'
    r'(?:an?\s+)?example|what\s+(?:should\s+i\s+check\s+)?(?:next|now)|'
    r'what\s+does\s+that\s+mean|explain\s+(?:it|that)|'
    r'continue|go\s+on)[\s?!.,]*$',
  );

  static bool isFollowup(String text) => _followup.hasMatch(_normalize(text));

  /// True when the message states a symptom ("cannot ping", "not working",
  /// "no internet"). Public for the chat's routing, which has to know a fault
  /// report is a request for help before the planner reads it as a brief.
  static bool describesSymptom(String text) =>
      _symptom.hasMatch(_normalize(text));

  /// True for wording that asks the assistant to explain or diagnose. A bare
  /// networking topic can still be an answer to an open clarification, so it
  /// is intentionally excluded even though [matches] can answer it as help.
  static bool asksForExplanation(String text) {
    final t = _normalize(text);
    return _instruction.hasMatch(t) ||
        _whQuestion.hasMatch(t) ||
        _symptom.hasMatch(t) ||
        _followup.hasMatch(t) ||
        EnglishNetworkingHelp.isVaguePing(t) ||
        EnglishNetworkingHelp.firstCheck(t) != null ||
        EnglishNetworkingHelp.isTroubleReport(t);
  }

  static final _deviceCount = RegExp(
    r'\b\d{1,3}\s*(?:routers?|switches|switch|pcs?|servers?|laptops?|'
    r'printers?|firewalls?|phones?|tablets?|access\s+points?)\b',
  );

  static bool matches(String text) {
    final t = _normalize(text);
    if (t.isEmpty) return false;
    if (_followup.hasMatch(t)) return true;
    if (_deviceCount.hasMatch(t)) return false;
    if (_change.hasMatch(t)) return false;
    if (EnglishNetworkingHelp.isVaguePing(t) ||
        EnglishNetworkingHelp.firstCheck(t) != null ||
        EnglishNetworkingHelp.isTroubleReport(t)) {
      return true;
    }
    if (_instruction.hasMatch(t) || _symptom.hasMatch(t)) return true;
    if (_bareHelpAsk.hasMatch(t)) return true;
    if (_whQuestion.hasMatch(t)) return true;
    return _topic.hasMatch(t) ||
        RegExp(r'\b(?:instructions|guidance|advice)\s+only\b').hasMatch(t);
  }

  static final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF]');

  /// Arabic question words and the Arabic question mark are invisible to the
  /// English patterns above, so "ما هو الـ VLAN" used to reach the planner and
  /// come back as an invented 1-router lab. The vocabulary bridge the planner
  /// already uses turns them into the words these patterns read. English text
  /// is returned untouched.
  static String _normalize(String text) {
    final t = text.trim().toLowerCase().replaceAll('\u2019', "'");
    return _arabicScript.hasMatch(t) ? bridgeBrief(t) : t;
  }
}
