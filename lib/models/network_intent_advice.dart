part of 'network_intent.dart';

/// Advisory turns: the pre-build clarification popup ([PlanPrompt])
/// and the reader that recognises a recommendation/comparison/
/// sizing/review ask ([AdviceKind], [AdviceIntentReader]). Moved
/// verbatim out of network_intent.dart; still one library.

/// One question the planner puts to the user BEFORE the plan is executed, as a
/// popup with buttons rather than a sentence buried in the answer.
///
/// It exists for briefs that contradict themselves: "a corporate network for 40
/// users ... 15 PCs ... 10 PCs" asks for 40 seats and then lists 25. Both
/// readings are defensible, so the app builds the list it was given and asks -
/// instead of choosing silently for the user. Silently is what happened: 35
/// devices were built, the audit said "nothing to fix", and the 15 missing PCs
/// were never mentioned in the answer or the file.
class PlanPrompt {
  /// Stable identity, so one disagreement is asked about once, not every turn.
  final String id;
  final String title;
  final String message;
  final List<PlanPromptOption> options;

  const PlanPrompt({
    required this.id,
    required this.title,
    required this.message,
    this.options = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'message': message,
    'options': options.map((o) => o.toJson()).toList(),
  };

  factory PlanPrompt.fromJson(Map<String, dynamic> j) => PlanPrompt(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    message: j['message'] as String? ?? '',
    options: ((j['options'] as List?) ?? const [])
        .map(
          (e) => PlanPromptOption.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
  );
}

/// One button in a [PlanPrompt].
///
/// [reply] is sent as the user's own next message when the button is pressed,
/// so the choice travels the same planning path a typed request does. An empty
/// reply only closes the popup ("keep what I listed"), so agreeing to nothing
/// can never change the plan by accident.
class PlanPromptOption {
  final String label;
  final String reply;

  /// The option the app would pick - shown first, and highlighted by the UI.
  final bool recommended;

  const PlanPromptOption({
    required this.label,
    this.reply = '',
    this.recommended = false,
  });

  Map<String, dynamic> toJson() => {
    'label': label,
    'reply': reply,
    'recommended': recommended,
  };

  factory PlanPromptOption.fromJson(Map<String, dynamic> j) => PlanPromptOption(
    label: j['label'] as String? ?? '',
    reply: j['reply'] as String? ?? '',
    recommended: j['recommended'] as bool? ?? false,
  );
}

/// What kind of ADVISORY turn a message is, if any.
///
/// Advice is a turn that asks for a CHOICE, a SIZE, a COMPARISON or a
/// REVIEW - the questions whose answer is a recommendation with its
/// trade-offs, not a configuration step and not a new topology. The reader
/// is deliberately narrow:
///
/// * a device COUNT makes it a build request ("recommend 2 routers" plans),
/// * a protocol configuration question stays how-to (the concept and
///   knowledge answers own those), and
/// * something merely shaped like a question ("what cable do I use between
///   two switches") stays with the knowledge table: only phrasings that
///   really ask to choose, size, compare or review become advice.
///
/// Nothing here may ever change the plan: [NetworkIntent.followUp] uses the
/// same reader so an advice turn is never read as a specification.
enum AdviceKind {
  none,

  /// "Which router should I use?", "What firewall do we need?"
  recommendation,

  /// "Fiber or copper?", "Is Wi-Fi 6 worth it over Wi-Fi 5?"
  comparison,

  /// "How many access points for 50 users?"
  sizing,

  /// "Review my design", "What would you improve?"
  review,

  /// "The wifi is slow in the back office - what should I do?"
  troubleshoot,
}

/// The public reading of a message as an advisory turn, for the assistant
/// and for the message-understanding card.
class AdviceIntentReader {
  const AdviceIntentReader._();

  /// Asking for a recommendation in so many words.
  static final RegExp _adviceWords = RegExp(
    r'\b(?:recommend(?:ation|ations|ed|s)?|advice|advise|'
    r'suggest(?:ion|ions|ed|s)?|your opinion|'
    r'what would you (?:do|use|pick|choose)|what should i (?:do|use|get|buy)|'
    r'best approach|best practices?|worth it|is it worth|pros and cons|'
    r'trade-?offs?)\b',
    caseSensitive: false,
  );

  /// Reviewing an existing design.
  static final RegExp _reviewWords = RegExp(
    r'\b(?:review|improve|evaluate|critique|look over|go over|'
    r'sanity[- ]check)\b',
    caseSensitive: false,
  );

  /// The object advice can be about. A phrase without one of these is too
  /// vague to answer as advice.
  static final RegExp _topicWords = RegExp(
    r'\b(?:routers?|switches|switch|firewalls?|aps?|access points?|'
    r'wifi|wi-fi|wireless|mesh|modem|gateway|poe|power over ethernet|'
    r'cables?|cabling|fiber|fibre|copper|cat ?[568]e?|isp|internet|wan|vpn|'
    r'networks?|design|infrastructure|bandwidth|vlans?|ports?|devices?|'
    r'labs?|packet tracer|gns3|models?|port forwarding|ptz|cameras?|cctv|'
    r'nvr|phones?|voip|servers?|rack|ups|guest|'
    // Lab model numbers are topics too: "which is better, 2911 or 4331?"
    // is a comparison, and without these the ask fell through to the
    // missing-coverage reply because no noun it named was a topic word.
    // The families are the ones the lab-models answer covers (the Packet
    // Tracer routers/switches/APs and the ASA/ISA firewalls); keep this
    // list in step with the model table in advisor_service.dart.
    r'2950|2960|3560|1841|1941|2811|2901|2911|4321|4331|'
    r'isr ?4321|isr ?4331|isr|catalyst|asa|isa-?3000)\b',
    caseSensitive: false,
  );

  /// The choice phrasings. "what" alone is NOT one: "what cable do I use
  /// between two switches" is a knowledge question. It only becomes a
  /// selection when it names the thing to choose, or asks a decision
  /// question ("should we separate...?", "do we need...?", "where should
  /// we put the server?") about a topic this reader recognizes.
  static final RegExp _selectionWords = RegExp(
    r'\b(?:which|best|pick|choose|should|do (?:i|we|you|they) need|'
    r'where should|how should|would you '
    r'(?:use|pick|choose|recommend|go with)|'
    r'what (?:router|routers|switch|switches|firewall|firewalls|ap|aps|'
    r'access point|access points|modem|gateway|brand|model|wifi|'
    r'wi-fi|wireless|vpn|isp|poe))\b',
    caseSensitive: false,
  );

  static final RegExp _sizingWords = RegExp(
    r'\b(?:how many|how much (?:bandwidth|throughput|speed)|'
    r'size (?:the|my)|sizing|enough (?:for|to))\b',
    caseSensitive: false,
  );

  static final RegExp _comparisonWords = RegExp(
    r'\b(?:vs\.?|versus|difference between|which is better|better than|'
    r'compared (?:to|with))\b',
    caseSensitive: false,
  );

  static final RegExp _troubleWords = RegExp(
    r'\b(?:slow|sluggish|dead ?spots?|unstable|'
    r'keeps? (?:dropping|disconnecting|cutting)|drops? out|buffering|'
    r'lag(?:gy)?|congested|overloaded|coverage)\b',
    caseSensitive: false,
  );

  /// "A or B?" with a subject on BOTH sides ("port forwarding or vpn?",
  /// "mesh or access points?") is a comparison, but only when it is a
  /// question: "add a router or switch" is an addition, not advice.
  static bool _orPair(String t) {
    if (!t.endsWith('?') &&
        !RegExp(
          r'^(?:which|what|should|is|are|do|does|can|could|would)\b',
        ).hasMatch(t)) {
      return false;
    }
    final parts = t.split(RegExp(r'\bor\b'));
    if (parts.length < 2) return false;
    return parts.where((p) => _topicWords.hasMatch(p)).length >= 2;
  }

  /// The lab model numbers, for the one comparison shape a bare message can
  /// carry: two models joined by "or" ("2911 or 4331"). Keep in step with
  /// [_topicWords] and with the model table in advisor_service.dart.
  static final RegExp _modelWords = RegExp(
    r'\b(?:2950|2960|3560|1841|1941|2811|2901|2911|4321|4331|'
    r'isr ?4321|isr ?4331|asa|isa-?3000)\b',
    caseSensitive: false,
  );

  /// What turns a bare model pair into a REQUEST instead of a choice - the
  /// build/change verb family, plus the "2 x 2911" counted-spec shape. A
  /// counted build brief that happens to name models must never read as
  /// advice.
  static final RegExp _modelPairBuildGuard = RegExp(
    r'\b(?:add|adding|build|create|design|make|set ?up|setup|connect|'
    r'configure|use|deploy|install|remove|delete|replace|convert|include|'
    r'attach)\b|\b\d{1,3}\s*x\s*\d',
    caseSensitive: false,
  );

  /// "2911 or 4331", "2960 or 3560 for my lab" - two lab models joined by
  /// "or" are a comparison even without a question mark or question word,
  /// the same reading "fiber or copper?" gets. The guard keeps it from ever
  /// reading a build as advice: with a build verb ("add a 2911 or a 4331")
  /// or a counted spec ("2 x 2911") the message is a request, not a choice.
  static bool _modelPair(String t) {
    if (_modelPairBuildGuard.hasMatch(t)) return false;
    final parts = t.split(RegExp(r'\bor\b'));
    if (parts.length < 2) return false;
    return parts.where(_modelWords.hasMatch).length >= 2;
  }

  /// The advisory reading of [brief], or [AdviceKind.none].
  static AdviceKind read(String brief) {
    final t = brief.trim().toLowerCase();
    if (t.isEmpty) return AdviceKind.none;
    final topic = _topicWords.hasMatch(t);
    if ((_comparisonWords.hasMatch(t) || _orPair(t)) && topic) {
      return AdviceKind.comparison;
    }
    // The bare model pair - the one "A or B" that needs no question shape,
    // because a message made of two model numbers is never a build request.
    if (_modelPair(t)) return AdviceKind.comparison;
    if (_sizingWords.hasMatch(t) && topic) return AdviceKind.sizing;
    if (_reviewWords.hasMatch(t) && topic) return AdviceKind.review;
    if (_adviceWords.hasMatch(t)) {
      if (topic && _troubleWords.hasMatch(t)) return AdviceKind.troubleshoot;
      return AdviceKind.recommendation;
    }
    if (_troubleWords.hasMatch(t) && topic) return AdviceKind.troubleshoot;
    if (_selectionWords.hasMatch(t) && topic) return AdviceKind.recommendation;
    return AdviceKind.none;
  }
}
