import 'arabic_networking_bridge.dart';

/// What a short turn with no topic of its own is doing with the answer
/// before it.
///
/// People do not restate the topic to ask the next thing about it. They say
/// "why", "give me the commands", "and the timers?", "still red". Each of
/// those is about the last answer, and each used to be read as a fresh
/// message with no networking in it - which is how "why" came back as "tell
/// me the devices and routing you want".
enum FollowUpKind {
  /// "shorter", "briefly" - the same answer, condensed.
  shorter,

  /// "simpler", "like I'm 5" - the same answer in plain terms.
  simpler,

  /// "more detail", "go on" - the full answer.
  longer,

  /// "why", "what's the point" - the reason and the mechanism.
  why,

  /// "give me the commands" - the configuration.
  commands,

  /// "how do I check it" - the verification.
  verify,

  /// "give me an example" - the configuration as worked steps.
  example,

  /// "still red", "didn't work" - the answer did not fix it; what is next.
  retry,

  /// "and the timers?" - another aspect of the same topic. [FollowUp.aspect]
  /// carries the words the user added.
  aspect,

  /// "less formal" - a tone preference, not a question.
  tone,

  none,
}

class FollowUp {
  const FollowUp(
    this.kind, {
    this.aspect = '',
    this.tone = '',
    this.standalone = false,
    this.combine = false,
    this.bare = false,
  });

  final FollowUpKind kind;

  /// The words an aspect follow-up adds: "port roles" in "and the port
  /// roles?".
  final String aspect;

  /// `casual` or `formal`, for [FollowUpKind.tone].
  final String tone;

  /// An aspect follow-up that is phrased as a whole question ("what is the
  /// native vlan?"). It is about the last topic only when its words have no
  /// answer of its own, so it never counts as a follow-up for routing.
  final bool standalone;

  /// An aspect follow-up that joins its words to the topic even when the
  /// words answer alone: "and for ipv6?" is about IPv6 of the last topic,
  /// not about IPv6.
  final bool combine;

  /// A retry turn that is only an interjection ("hmm", "what now?"). It says
  /// that the last answer did not land and nothing about what is on screen,
  /// so with no last answer it is not a retry at all.
  final bool bare;

  bool get isNone => kind == FollowUpKind.none;
}

class DialogueFollowup {
  const DialogueFollowup._();

  static final RegExp _interjection = RegExp(
    r"^(?:hmm+|huh+|um+|uhh+|what now|now what|and now|what(?:'s| is) next|"
    r'next step|what else)[?!.]*$',
  );

  static final RegExp _shorter = RegExp(
    r'^(?:(?:make|can you make|and make)\s+it\s+(?:shorter|brief|briefer|'
    r'concise|quicker)|shorter|brief|briefer|briefly|be brief|more brief|'
    r'short answer|short version|quick version|concise|be concise|'
    r'less detail(?:ed)?|less words?|summarize|summary|sum (?:it|that) up|'
    r'tl;?dr|in (?:one|1|a few|two|three|2|3)\s+sentences?|one sentence|'
    r'cut (?:it|that|this) down|trim (?:it|that)(?: down)?|'
    r'(?:shorten|condense) (?:it|that|this))'
    r'(?:\s+please|\s+pls|\s+thanks)?$',
  );

  static final RegExp _simpler = RegExp(
    r'^(?:simpler|in simple (?:terms|words|english)|simply(?: put)?|'
    r'plain (?:english|words?|language)|dumb(?:er)? it down|dumber|'
    r'explain (?:it |that |this )?(?:a (?:bit|little) )?(?:more )?'
    r'(?:simply|simplier|easier)|explain (?:it |that )?(?:like|as if)\s+'
    r"i(?:'m| am)?\s+(?:5|five)|like i(?:'m| am)?\s+(?:5|five)|eli5|"
    r'for (?:a |a complete )?beginner|beginner version|'
    r'easier to understand|make it (?:simpler|simple|easier)|'
    r'break (?:it|that|this) down|what does (?:it|that|this) mean|'
    r"meaning|i don(?:'t|.?t) (?:get|understand)(?: it| that)?|"
    r"i(?:'m| am) confused|confused|lost)(?:\s+please|\s+pls)?$",
  );

  static final RegExp _longer = RegExp(
    r'^(?:more detail(?:ed)?|details?|longer|more|expand|elaborate|'
    r'go (?:deeper|into (?:more )?detail|on)|in (?:more|full) depth|'
    r'full version|full answer|more info(?:rmation)?|continue|go on|'
    r'keep going|tell me more|explain more)(?:\s+please|\s+pls)?$',
  );

  static final RegExp _why = RegExp(
    r'^(?:why|but why|and why|why is (?:that|it|this)'
    r'(?: (?:so|important|needed|necessary|useful))?|'
    r'why (?:does|do) (?:it|that|this|i|we)'
    r'(?: (?:matter|exist|happen|work|need it))?|why so|'
    r"what(?:'s| is) the point(?: of (?:it|that|this))?|how come|so what|"
    r"what(?:'s| is) it for|what (?:is|does|do) (?:it|that|this) do)"
    r'[?!]*$',
  );

  static final RegExp _commands = RegExp(
    r'^(?:(?:give|show|tell)\s+(?:me\s+)?(?:the\s+|a\s+)?'
    r'(?:commands?|config|configuration|cli|syntax|steps?|code)|'
    r'(?:the\s+)?(?:commands?|config|configuration|cli|syntax)'
    r'(?:\s+please|\s+pls)?|'
    r'how (?:do|would|can) i (?:set|type|enter|put|configure|do|write) '
    r'(?:it|that|this)(?: in| on)?|what (?:do i|to) type|'
    r'copy(?: and| &)? paste(?: version)?|'
    r'what (?:does|do) (?:that|the|this|these) (?:last )?commands? do)'
    r'[?!.]*$',
  );

  static final RegExp _verify = RegExp(
    r'^(?:(?:and\s+)?how (?:do|can|would|should) i '
    r'(?:check|verify|test|confirm|know)(?: it| that)?|'
    r'how to (?:check|verify|test)|'
    r'(?:and\s+)?(?:the\s+)?(?:verify|verification|checking|checks|testing|'
    r'how do i know)|is it working|did it work|how (?:do|can) i tell)'
    r'[?!.]*$',
  );

  static final RegExp _example = RegExp(
    r'^(?:give me (?:an? )?example|an? example|example please|'
    r'(?:can you |could you )?(?:show|give)(?: me)? (?:an? )?example|'
    r'for example|like what|such as)[?!.]*$',
  );

  static final RegExp _retry = RegExp(
    r"^(?:still (?:no|nothing|not working|the same|same|red|down|dead|"
    r"failing|fails|broken|doesn.t work|does not work|won.t work|"
    r"wont work|times? out|timed out|stuck)|its still .{1,40}|"
    r"it(?:'s| is) still .{1,40}|same (?:thing|issue|problem|result|error)|"
    r"didn.t work|did not work|doesn.t work|does not work|not working|"
    r"no luck|hmm+|what now|now what|and now|what(?:'s| is) next|"
    r"next step|what else|tried that|i tried (?:it|that)|"
    r"that didn.t help)[?!.]*$",
  );

  /// "and the port roles?", "what about the timers". A lead, then one to
  /// five words. Group 1 is the lead and group 2 the words; the assistant
  /// decides whether the words stand alone as a topic.
  static final RegExp _aspect = RegExp(
    r"^(and|what about|how about|tell me about|what(?:'s| is| are)|"
    r'explain|and the|and for|and on|and in|about)\s+'
    r"(?:the\s+|a\s+|an\s+|its\s+|it's\s+)?"
    r'([a-z0-9][a-z0-9 ./-]{1,48})$',
  );

  /// An aspect that is a device count ("and 2 switches"): it continues a
  /// lab, not an answer, and the planner owns it.
  static final RegExp _counted = RegExp(r'^\d');

  /// Leads that join their words to the last topic whatever the words answer
  /// alone.
  static const Set<String> _combiningLeads = {'and for', 'and on', 'and in'};

  /// Leads that read as a whole question rather than as a continuation.
  /// "about ospf" and "with ospf" on their own are a topic, not a piece of
  /// the one before, so they are not leads at all.
  static const Set<String> _standaloneLeads = {
    'tell me about',
    "what's",
    'what is',
    'what are',
    'explain',
    'about',
  };

  /// "is it on by default?", "is it secure?"
  static final RegExp _predicate = RegExp(
    r'^(?:is|are) (?:it|that|this) (?:on |enabled |turned on |still on )?'
    r'(by default|default|secure|safe|required|necessary|free|fast)'
    r'[?!.]*$',
  );

  static final RegExp _tone = RegExp(
    r'^(less formal|more formal|casual|be casual|be more casual|'
    r'keep it (?:casual|formal)|less casual|formal|be friendly|'
    r'more friendly|friendlier|be professional|loosen up)'
    r'(?:\s+please)?$',
  );

  static final RegExp _padding = RegExp(r'[\s?!.]+$');

  static final RegExp _spaces = RegExp(r'\s+');

  /// What [rawText] is doing with the answer before it, or
  /// [FollowUpKind.none] when it is a message of its own.
  static FollowUp read(String rawText) {
    final text = rawText
        .trim()
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll(_spaces, ' ')
        .replaceFirst(_padding, '');
    if (text.isEmpty) return const FollowUp(FollowUpKind.none);
    if (ArabicNetworkingBridge.hasArabic(rawText)) {
      final ar = ArabicNetworkingBridge.readArabicFollowUp(rawText);
      if (!ar.isNone) return ar;
    }
    if (_shorter.hasMatch(text)) return const FollowUp(FollowUpKind.shorter);
    if (_simpler.hasMatch(text)) return const FollowUp(FollowUpKind.simpler);
    if (_longer.hasMatch(text)) return const FollowUp(FollowUpKind.longer);
    if (_why.hasMatch(text)) return const FollowUp(FollowUpKind.why);
    if (_commands.hasMatch(text)) {
      return const FollowUp(FollowUpKind.commands);
    }
    if (_verify.hasMatch(text)) return const FollowUp(FollowUpKind.verify);
    if (_example.hasMatch(text)) return const FollowUp(FollowUpKind.example);
    if (_retry.hasMatch(text)) {
      return FollowUp(FollowUpKind.retry, bare: _interjection.hasMatch(text));
    }
    final predicate = _predicate.firstMatch(text);
    if (predicate != null) {
      return FollowUp(
        FollowUpKind.aspect,
        aspect: predicate.group(1)!.contains('default') ? 'default' : 'secure',
      );
    }
    if (_tone.hasMatch(text)) {
      return FollowUp(
        FollowUpKind.tone,
        tone:
            text.contains('formal') && !text.startsWith('less') ||
                text.contains('professional')
            ? 'formal'
            : 'casual',
      );
    }
    final aspect = _aspect.firstMatch(text);
    if (aspect != null) {
      final words = aspect.group(2)!.trim();
      if (words.split(' ').length <= 5) {
        return FollowUp(
          FollowUpKind.aspect,
          aspect: words,
          standalone: _standaloneLeads.contains(aspect.group(1)),
          combine: _combiningLeads.contains(aspect.group(1)),
        );
      }
    }
    return const FollowUp(FollowUpKind.none);
  }

  /// True when [text] continues the last answer instead of starting a new
  /// request. The chat's routing asks this before the planner does: a
  /// follow-up must never be parsed into a lab of its own.
  static bool isFollowUp(String text) {
    final followUp = read(text);
    if (followUp.isNone) return false;
    if (followUp.standalone && followUp.aspect != '') return false;
    if (followUp.kind == FollowUpKind.aspect &&
        _counted.hasMatch(followUp.aspect)) {
      return false;
    }
    return true;
  }

  /// True when [text] continues the last answer with a topic of its own to
  /// add, and the words are a device count the planner must keep.
  static bool isCountedAspect(FollowUp followUp) =>
      followUp.kind == FollowUpKind.aspect &&
      _counted.hasMatch(followUp.aspect);

  /// True when [text] is only a tone preference ("less formal").
  static bool isToneRequest(String text) =>
      read(text).kind == FollowUpKind.tone;
}
