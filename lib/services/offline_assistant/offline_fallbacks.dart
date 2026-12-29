part of 'package:net_builder/services/offline_assistant_service.dart';

// The last-resort answers: [_oaUncovered] and its renderers, nearest-topic
// offers, and the vague / ack / recall / confirm / deny templates in EN + AR.

final _oaWhitespace = RegExp(r'\s+');

// --- conversational moves -----------------------------------------------

String _naturalizeLastComma(String value) {
  final separator = value.lastIndexOf(', ');
  if (separator < 0) return value;
  final tail = value.substring(separator + 2);
  if (RegExp(r'^and\b', caseSensitive: false).hasMatch(tail.trimLeft())) {
    return '${value.substring(0, separator)} $tail';
  }
  return '${value.substring(0, separator)} and $tail';
}

/// Openers that are answered rather than planned - a full plan dump in reply
/// to "thanks" is how a conversation turns into a form.
const List<String> _exampleReplies = [
  '2 routers, 1 switch and 4 PCs with OSPF',
  'A small office with guest wifi and port security',
  'Connect two routers over a serial WAN',
];

final RegExp _ackPattern = RegExp(
  r'^(thanks|thank you|thx|ty|ok|okay|k|cool|nice|great|perfect|got it|'
  r'understood|sounds good|good|alright|awesome|will do|that works|cheers|'
  r'works for me|that.s fine|good job|lovely|done|'
  r'شكرا|شكرًا|شكراً|تسلم|تمام|طيب|ماشي|اوكي|أوكي|حسنا|حسناً|أوك|اوك|'
  r'يعطيك العافية)[.!؟]*$',
);

/// Thanks, acknowledgements and any other social-only message, including
/// the Arabic forms with a softer tail ("شكرا جزيلا", "تسلم يا غالي") that
/// the exact pattern misses. A social message must never fall through to
/// the vague prompt or the scope decline.
bool _isAck(String t) =>
    _ackPattern.hasMatch(ScopeGate.repairSocialTypos(t)) ||
    ArabicSocialWords.isSocialOnly(t);

/// "yes, do that", "yeah go ahead", "sure, build it" - agreement with an
/// offer, which people rarely type as a bare "yes". The Arabic bare forms
/// (نعم, أيوه, ايوة) ride along: an Arabic "yes" used to fall through to
/// the vague reply, so the confirm branch it was meant to reach never
/// fired.
///
/// Every alternative is anchored to the whole turn. The first one used to be
/// open at the end (`^yes|...|^y|^ok|^right`), so any message that merely
/// STARTED with one of those words was read as agreement: "y is my ping
/// failing", "okay so what is ospf" and "you said ospf is link state" (that
/// "you" begins with a "y") all came back as "Great - what should I build?".
final RegExp _yesPattern = RegExp(
  r'^(?:yes|yeah|yep|yup|sure|do it|go ahead|go on|please do|please|of '
  r'course|correct|right|y|ok|okay|alright|absolutely|definitely|'
  r'yes please|sure thing)[.!]*$|'
  r'^(?:yes|yeah|yep|yup|sure|ok|okay)[,!.]?\s+(?:please\s+)?(?:do|go|build|'
  r'make|create|run|start|apply|edit|write|save)\b.*|'
  r'^(?:go ahead|do it|build it|make it|run it|try it|please do|sounds good)'
  r'[.!]*$',
);

/// An agreement followed by more words. The rest of the turn decides whether
/// it is still an agreement (see [_isYes]).
final RegExp _yesLead = RegExp(
  r'^(?:yes|yeah|yep|yup|sure|correct|right|y|ok|okay|alright|absolutely|'
  r'definitely|of course)[\s,.!?]+',
);

/// Words that may follow an agreement without turning the turn into a new
/// request: "ok then build this network", "yes the second one", "sure, go
/// ahead". A device, a number, a protocol or a question word is content, and
/// the agreement was only the first word of it.
const Set<String> _yesTail = {
  'please',
  'thanks',
  'thank',
  'you',
  'then',
  'so',
  'now',
  'just',
  'go',
  'on',
  'ahead',
  'and',
  'do',
  'it',
  'that',
  'this',
  'the',
  'them',
  'those',
  'these',
  'one',
  'ones',
  'first',
  'second',
  'third',
  'last',
  'other',
  'same',
  'thing',
  'sure',
  'yes',
  'yeah',
  'yep',
  'ok',
  'okay',
  'let',
  'lets',
  'us',
  's',
  'build',
  'make',
  'create',
  'run',
  'start',
  'apply',
  'edit',
  'write',
  'save',
  'proceed',
  'continue',
  'try',
  'keep',
  'confirm',
  'accept',
  'network',
  'lab',
  'plan',
  'design',
  'file',
  'pkt',
  'everything',
  'all',
  'for',
  'with',
  'to',
  'of',
  'at',
  'there',
  'is',
  'are',
  'was',
  'be',
  'fine',
  'good',
  'great',
  'perfect',
  'works',
  'sounds',
  'if',
  'can',
  'could',
  'would',
  'like',
  'want',
  'need',
  'my',
  'me',
  'we',
  'i',
  'but',
  'not',
  'no',
  'very',
  'much',
  'cool',
  'nice',
  'love',
};

bool _isYes(String t) {
  if (_yesPattern.hasMatch(t)) return true;
  final lead = _yesLead.firstMatch(t);
  if (lead == null) return false;
  final rest = t.substring(lead.end);
  if (rest.contains('?')) return false;
  return RegExp(
    r"[a-z0-9']+",
  ).allMatches(rest).every((word) => _yesTail.contains(word.group(0)));
}

/// The bare Arabic agreements: نعم (yes) and the dialectal أيوه/ايوة/
/// أي والله spellings. Checked as whole words anchored to the turn, the
/// same way the English forms are, so a longer sentence is never eaten.
final RegExp _arabicYesPattern = RegExp(
  r'^[.!؟?]*(نعم|انعم|ايوه|أيوه|ايوة|أيوة|اي والله|أي والله|اجل|إجل)[.!؟?]*$',
);

bool _isYesAr(String t) => _arabicYesPattern.hasMatch(t);

final RegExp _noPattern = RegExp(
  r'^(no|nope|nah|not now|later|stop|dont|do not|no thanks|not yet|n)[.!]*$',
);

bool _isNo(String t) => _noPattern.hasMatch(t);

/// The bare Arabic refusals: لا / لأ / لاء (no). "لا شكراً" (no thanks)
/// and longer phrases stay outside - this only owns the bare word, the
/// way the English pattern does.
final RegExp _arabicNoPattern = RegExp(
  r'^[.!؟?]*(لا|لأ|لاء|مش دلوقتي|ليس الان)[.!؟?]*$',
);

bool _isNoAr(String t) => _arabicNoPattern.hasMatch(t);

String _ackAnswer(NetworkIntent? plan, int seed, {String tone = ''}) {
  if (plan != null && plan.nodes.isNotEmpty) {
    return _pickTone(
      tone,
      [
        'Any time. Your lab is still here - ${_labLine(plan)}. Tell me what '
            'to change, or say "build the .pkt" and I\'ll compile it '
            'offline.',
        'No problem. ${_labLine(plan)} is still the plan I\'m holding, so '
            'we can pick up exactly there.',
      ],
      seed,
      casual: [
        'Any time! ${_labLine(plan)} is still sitting right here - say the '
            'word and I\'ll change it or build the .pkt.',
        'You got it. Still holding ${_labLine(plan)} for you - where were '
            'we?',
      ],
      formal: [
        'You are welcome. The lab stands as planned: ${_labLine(plan)}. '
            'State any adjustment, or request the .pkt build.',
        'With pleasure. ${_labLine(plan)} remains the current plan; we '
            'may continue from there.',
      ],
    );
  }
  return _pickTone(
    tone,
    const [
      'Any time. Whenever you\'re ready, describe the lab you want - for '
          'example "2 routers, 1 switch and 4 PCs with OSPF" - or ask me a '
          'networking question.',
      'Any time. Tell me the lab to build, or ask me about a technology, '
          'and I\'ll take it from there.',
    ],
    seed,
    casual: const [
      'Any time! Whenever you\'re ready - describe the lab ("2 routers, 1 '
          'switch and 4 PCs with OSPF") or just ask me something.',
      'No worries. Say what you want built, or throw me a networking '
          'question - I\'ve got it from there.',
    ],
    formal: const [
      'You are welcome. Whenever you are ready, describe the lab you want '
          '- for example "2 routers, 1 switch and 4 PCs with OSPF" - or '
          'ask a networking question.',
      'With pleasure. Name the lab to build, or the technology to ask '
          'about, and I will answer.',
    ],
  );
}

/// The Arabic companion of [_ackAnswer]: the conversation stays continuous
/// in the user's language.
String _ackAnswerAr(NetworkIntent? plan, int seed) {
  if (plan != null && plan.nodes.isNotEmpty) {
    return _pick([
      'على الرحب والسعة. الشبكة لا تزال محفوظة: ${_labLine(plan)}. '
          'قل لي ما تريد تغييره أو "build the .pkt" لأبني الملف دون اتصال.',
      'لا مشكلة. ${_labLine(plan)} لا تزال الخطة الحالية - نكمل من حيث '
          'توقفنا.',
    ], seed);
  }
  return _pick(const [
    'على الرحب والسعة. عندما تجهز، صِف الشبكة التي تريدها أو اسألني عن أي '
        'تقنية.',
    'على الرحب والسعة. أخبرني ماذا نبني، أو اسألني عن الشبكات، ونكمل من '
        'هناك.',
  ], seed);
}

/// The Arabic companion of [_confirmAnswer]: the same gates (a blocked
/// plan never advertises the build button) in the user's language, with
/// the technical content - findings, device names, the .pkt phrase -
/// kept in English because that is what the app and the file speak.
String _confirmAnswerAr(NetworkIntent? plan, int seed, String target) {
  if (plan == null || plan.nodes.isEmpty) {
    return 'ممتاز - ماذا تريد أن أبني؟ مثلاً "2 routers, 1 switch and 4 '
        'PCs with OSPF"، أو "شبكة مكتب صغيرة مع واي فاي للضيوف".';
  }
  final b = StringBuffer()..writeln('لنمضِ بهذه الخطة: ${_labLine(plan)}.');
  final blocked = _blocking(plan, target);
  if (blocked.isNotEmpty) {
    // Arabic plural rules differ from English: one problem is "مشكلة
    // واحدة", 3-10 take the plural "مشاكل", and 11+ take the singular
    // with the number - HumanLanguage.count only knows English plurals,
    // so the count is worded here.
    final count = blocked.length == 1
        ? 'مشكلة واحدة'
        : '${blocked.length} ${blocked.length <= 10 ? 'مشاكل' : 'مشكلة'}';
    b
      ..writeln()
      ..writeln(
        'لا أستطيع البناء بعد: $count ستُكتب في ملف .pkt، لذا أوقفت زر '
        'البناء.',
      )
      ..writeln()
      ..writeln('أصلح هذه أولاً:');
    for (final issue in blocked.take(6)) {
      b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
    }
    if (blocked.length > 6) {
      b.writeln('- ...و${blocked.length - 6} غيرها.');
    }
    b
      ..writeln()
      ..writeln(
        'قل لي بما يجب تغييره أو عدّل الخطة في مستعرض الشبكة، وسأعيد '
        'التخطيط - كله دون مفتاح API.',
      );
    return b.toString().trimRight();
  }
  b
    ..writeln()
    ..writeln(
      'اضغط "Build the .pkt" بالأسفل وسأبني الملف على هذا الجهاز - دون '
      'Packet Tracer ودون مفتاح API.',
    );
  return b.toString().trimRight();
}

/// The Arabic companion of [_denyAnswer].
String _denyAnswerAr(NetworkIntent? plan) {
  final lab = plan == null || plan.nodes.isEmpty
      ? ''
      : ' ما زلت أحتفظ بهذه الخطة: ${_labLine(plan)}.';
  return 'حسناً - لم يتغير شيء.$lab قل لي بما تريد التعديل: مثلاً "استخدم '
      'OSPF بدلاً من static" أو "اجعلها 2 routers و20 PCs".';
}

String _confirmAnswer(
  NetworkIntent? plan,
  List<String> suggestions, [
  List<ValidationIssue> blocked = const [],
  int seed = 0,
  String tone = '',
]) {
  if (plan == null || plan.nodes.isEmpty) {
    return _pickTone(
      tone,
      const [
        'Great - what should I build? For example "2 routers, 1 switch and '
            '4 PCs with OSPF", or "a small office with guest wifi".',
        'Okay. Describe the lab - counts and a routing choice is all I '
            'need, like "2 routers, 1 switch and 4 PCs with OSPF".',
      ],
      seed,
      casual: const [
        'Awesome - so what are we building? "2 routers, 1 switch and 4 PCs '
            'with OSPF", or "a small office with guest wifi" - your call.',
        'Alright! Describe the lab and I\'m on it - counts and a routing '
            'choice is all I need.',
      ],
      formal: const [
        'Very well. What should be built? For example "2 routers, 1 switch '
            'and 4 PCs with OSPF", or "a small office with guest wifi".',
        'Understood. Describe the lab - the device counts and a routing '
            'choice are all that is required.',
      ],
    );
  }
  final b = StringBuffer()..writeln('Let\'s go with ${_labLine(plan)}.');
  // A confirmation must not advertise a build the card is going to refuse:
  // "press Build" followed by "I did not build: 2 findings" is the dead end
  // that was reported. Say what is in the way and how to clear it instead.
  if (blocked.isNotEmpty) {
    b
      ..writeln()
      ..writeln(
        'I can\'t build this yet: ${HumanLanguage.count(blocked.length, 'problem')} '
        'would end up in the .pkt, so I held back the build button.',
      )
      ..writeln()
      ..writeln('Fix these first:');
    for (final issue in blocked.take(6)) {
      b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
    }
    if (blocked.length > 6) {
      b.writeln('- ...and ${blocked.length - 6} more.');
    }
    b
      ..writeln()
      ..writeln(
        _pickTone(
          tone,
          const [
            'Tell me what to change, or edit the plan in the network '
                'inspector, and I\'ll re-plan it. You don\'t need an API '
                'key for any of it.',
            'Fix one and I\'ll re-check - here in the chat or in the '
                'network inspector, whichever you prefer.',
          ],
          seed,
          casual: const [
            'Fix one and I\'ll re-check it right away - here or in the '
                'network inspector, whatever\'s easier.',
            'Sort any of those out and I\'ll take another look - your call '
                'how.',
          ],
          formal: const [
            'Resolve any finding and I will re-check the plan - here or in '
                'the network inspector. No API key is required.',
            'Correct one item and I will re-validate; the network '
                'inspector offers the same edits.',
          ],
        ),
      );
    return b.toString().trimRight();
  }
  b
    ..writeln()
    ..writeln(
      '${_pickTone(tone, const ['Press "Build the .pkt" below and I\'ll compile it offline - no '
          'Packet Tracer and no API key.', '"Build the .pkt" below writes the file on this device - no '
          'Packet Tracer and no API key.'], seed, casual: const ['Hit "Build the .pkt" below and I\'ll write the file right here '
          '- no Packet Tracer, no key.', '"Build the .pkt" below does the whole thing on this device - '
          'just say when.'], formal: const ['Press "Build the .pkt" below to compile the file offline - '
          'neither Packet Tracer nor an API key is required.', 'The "Build the .pkt" button below compiles the file on this '
          'device when you are ready.'])}${suggestions.isEmpty ? '' : ' One thing worth '
                'fixing first: ${suggestions.first}'}',
    );
  return b.toString().trimRight();
}

String _denyAnswer(NetworkIntent? plan, [int seed = 0, String tone = '']) {
  final lab = plan == null || plan.nodes.isEmpty
      ? ''
      : ' I still have ${_labLine(plan)}.';
  final openers = _pickTone(
    tone,
    const [
      'Understood - nothing changes.',
      "Okay - I've left the lab exactly as it was.",
      'Fine - nothing moves until you say so.',
    ],
    seed,
    casual: const [
      "Got it - nothing's moved.",
      'Cool - leaving it exactly as it is.',
      'Sure - hands off until you say otherwise.',
    ],
    formal: const [
      'Understood. The plan remains unchanged.',
      'Very well - no change has been made.',
      'As you wish; the plan stands.',
    ],
  );
  return '$openers$lab Tell me what to adjust: for example '
      '"use OSPF instead of static" or "make it 2 routers and 20 PCs".';
}

String _join(String a, String b) => a.trim().isEmpty ? b : '$a\n\n$b';

/// Deterministic variety: the same conversation always gets the same words.
String _pick(List<String> options, int seed) =>
    options[seed.abs() % options.length];

/// The variant pool for the user's stored tone: a senior engineer who is
/// warm and direct by default, looser with a casual "yes, that's me", and
/// more precise with a formal one. The neutral pool is what the assistant
/// has always said, so an unset preference changes nothing; a tone with no
/// pool of its own falls back to it too. Seeded like [_pick], so a
/// conversation still reads the same way on every reload.
String _pickTone(
  String tone,
  List<String> neutral,
  int seed, {
  List<String> casual = const [],
  List<String> formal = const [],
}) {
  final pool = tone == 'casual' && casual.isNotEmpty
      ? casual
      : tone == 'formal' && formal.isNotEmpty
      ? formal
      : neutral;
  return _pick(pool, seed);
}

// --- intent detection ---------------------------------------------------

/// Greetings only. "thanks" and "ok" are acknowledgements ([_isAck]), and
/// answering them as a hello is what made the chat feel deaf.
const Set<String> _greetings = {
  'hi', 'hello', 'hey', 'yo', 'sup', 'salam', 'salaam', 'hola',
  'hiya', 'heyo', 'howdy', 'greetings', 'good day',
  'morning', 'evening', 'afternoon', "what's good",
  'good morning', 'good evening', 'good afternoon',
  'whats up', "what's up", 'what is up', 'wassup', 'whats good',
  // Arabic greetings, so an Arabic opener gets the greeting branch (and
  // the Arabic greeting text) rather than the vague fallback.
  'مرحبا',
  'مرحباً',
  'مرحبتين',
  'اهلا',
  'أهلا',
  'أهلاً',
  'هلا',
  'السلام عليكم',
  'صباح الخير', 'مساء الخير',
};

bool _isGreeting(String t) {
  // Repair English typos first ("helo", "hii", "gm"), so the same words
  // the router treats as social also get the greeting answer here.
  final s = ScopeGate.repairSocialTypos(t);
  final words = s.split(' ');
  final repeatedGreeting =
      words.length > 1 && words.every((w) => _greetings.contains(w));
  return repeatedGreeting ||
      _greetings.contains(s) ||
      ArabicSocialWords.isGreeting(s) ||
      s.startsWith('hi ') ||
      s.startsWith('hello ') ||
      s.startsWith('hey ') ||
      s.startsWith('hiya ') ||
      s.startsWith('heyo ') ||
      s.startsWith('howdy ') ||
      s.startsWith('greetings ') ||
      s.startsWith('good day ') ||
      s.startsWith('مرحبا ') ||
      s.startsWith('اهلا ') ||
      s.startsWith('أهلا ');
}

/// A greeting that opens a LONGER message: "hi", "hello", "hey", "good
/// morning" and the Arabic openers, followed by a separator. [_isGreeting]
/// treats every one of these as a greeting turn however much follows it, so
/// "hi, what is OSPF?" was answered with a hello and the question two words
/// later was never read. The reply reads what comes after instead (see
/// [_afterGreeting]).
final RegExp _greetingLead = RegExp(
  r'^(?:hiya|heyo|hello|howdy|greetings|good\s+day|good\s+(?:morning|'
  r'afternoon|evening)|hey|hi|yo|sup|مرحباً|مرحبا|اهلا|أهلاً|أهلا|هلا|'
  r'السلام عليكم|صباح الخير|مساء الخير)[\s,.!؟]+',
);

/// What may follow a greeting without turning the message into a request:
/// "hi there", "hello everyone", "hey, how are you".
final RegExp _greetingFiller = RegExp(
  r'^(?:there|you|netbuilder|again|all|everyone|everybody|guys|team|people|'
  r'friend|buddy|pal|my friend|my dear|sir|ma.?am|how are you|how are you '
  r'doing|how(?:.?s| is) it going|how do you do|whats up|what is up|'
  r'كيف حالك|كيف الحال|كيفك|شخبارك)'
  r'(?:[\s,.!؟?-]+(?:there|you|again|all|everyone|everybody|guys|team|people|'
  r'netbuilder|how are you))*[\s,.!؟?-]*$',
);

/// The part of [t] after a leading greeting, or null when [t] does not open
/// with one. A blank result means the greeting was the whole message.
String? _afterGreeting(String t) {
  final s = ScopeGate.repairSocialTypos(t);
  final lead = _greetingLead.firstMatch(s);
  return lead == null ? null : s.substring(lead.end);
}

/// The request or question a greeting is carrying, or null when the message
/// is only a greeting ("hi", "hi there", "hello, how are you").
String? _greetingContent(String t) {
  final after = _afterGreeting(t);
  if (after == null) return null;
  final rest = after.trim();
  if (rest.isEmpty || _greetingFiller.hasMatch(rest)) return null;
  // Arabic greetings carry social tails the English list above has never
  // heard of ("السلام عليكم جميعا", "هلا والله"). The Arabic reader already
  // knows them all, so it decides whether anything of substance is left.
  if (ArabicSocialWords.isSocialOnly(t)) return null;
  return after;
}

/// Farewells. "later" is a goodbye here, not a "no", so this is read
/// before the yes/no branch; "cheers" stays an acknowledgement on purpose.
final RegExp _byePattern = RegExp(
  r'^(bye|bye bye|goodbye|good\s+bye|see\s+ya|see\s+you|see\s+you\s+later|'
  r'later|catch\s+you\s+later|good\s+night|goodnight|farewell|'
  r'مع السلامة|الى اللقاء|إلى اللقاء|وداعا|باي باي|باي|تصبح على خير)'
  r'[.!؟]*$',
);

bool _isBye(String t) => _byePattern.hasMatch(t);

// --- identity ------------------------------------------------------------

/// "who made you", "who created you" - answered without inventing a
/// maker: there is no company or person to name, and making one up is
/// exactly the kind of confidence the offline path exists to avoid.
final RegExp _identityMadeBy = RegExp(
  r'who\s+(made|created|built|designed|programmed)\s+you\b',
);

/// "are you an AI / a bot / a human?" - the honesty question. Model names
/// count too: "are you chatgpt?" is the same question as "are you an AI?",
/// and it used to fall through to the planner and describe the standing lab.
final RegExp _identityAi = RegExp(
  r'are\s+you\s+((really|actually|just)\s+)?(an?\s+)?'
  r'(ai|a\.i|bot|human|person|robot|real|chat\s?gpt|gpt|gemini|claude|copilot|llm)\b|'
  r'do\s+you\s+(use|run)\s+(a\s+)?(model|llm|gpt|gemini)\b',
);

/// "who are you", "what are you", "what's your name".
final RegExp _identityWho = RegExp(
  r'\b(who|what)\s+(are|r)\s+you\b|'
  r"what(?:'?s|\s+is)\s+your\s+name\b|"
  r'who\s+am\s+i\s+talking\s+to\b',
);

/// "what can you do", "what do you do", "what are you for", "what's new".
final RegExp _identitySkills = RegExp(
  r'\bwhat\s+(can|could)\s+(this\s+)?(app|assistant|you)\s+do\b|'
  r'\bwhat\s+(else\s+)?do\s+(you|this\s+(app|assistant))\s+do\b|'
  r'\bwhat\s+are\s+you\s+for\b|'
  r'\bwhat\s+does\s+(this\s+)?(app|assistant|netbuilder)\s+do\b|'
  r'\bwhat\s+do\s+you\s+support\b|'
  r'\bwhat\s+are\s+your\s+(features|skills|abilities|capabilities)\b|'
  r'\bwhat\s+is\s+(this\s+)?(app|netbuilder)\b|'
  r'\b(?:can|could)\s+(?:you|u)\s+help\b|'
  r'\bhelp\s+me\b|\bi\s+need\s+help\b|'
  r"what(?:'?s|\s+is)\s+new\b|"
  // "what can I ask you" is the same request seen from the user's side: a
  // list of things worth asking, not a list of app features.
  r'\bwhat\s+(?:can|could|should|do)\s+i\s+(?:ask|say|type)\b',
);

/// "what isn't implemented", "what can't you do", "your limitations". The
/// honest gap list, not the capability list: a user who asks this has
/// usually just hit a boundary and wants it named.
final RegExp _identityLimits = RegExp(
  r'\bwhat\s+(is\s+not|isn.?t|features?\s+(are\s+not|aren.?t))\s+'
  r'(implemented|supported|built|done|missing|there)\b|'
  r'\bwhat\s+(can.?t|cannot|do\s+you\s+not)\s+(you\s+)?(do|support)\b|'
  r'\bwhat\s+(is|are)\s+(missing|not\s+implemented)\b|'
  r'\b(limitations?|missing\s+features?|limits?)\b|'
  r'\bdo\s+you\s+know\s+everything\b|\bknow\s+everything\b',
);

/// "how are you", "how's it going" - small talk, but about the assistant.
final RegExp _identityWellbeing = RegExp(
  r'\bhow\s+(are|r)\s+you\b|'
  r"how.?s\s+it\s+going\b|"
  r'are\s+you\s+(ok|okay|alright|good)\s*[?.!]*$',
);

/// "are you offline", "do you need internet/wifi", "can you work
/// offline". Matched BEFORE the networking-vocabulary guard, because
/// these name the very words the guard looks for: "do you need wifi?" is
/// a question about the assistant even though it says wifi.
final RegExp _identityOfflineNet = RegExp(
  r'are\s+you\s+((really|fully|always|actually)\s+)?'
  r'(offline|local|on(ne)?\s+this\s+device|on\s+device)\b|'
  r'\b(can|do|does)\s+(you|it|this)\s+work\s+'
  r'(offline|without\s+(the\s+)?internet|without\s+(the\s+)?wifi)\b|'
  r'\bdo\s+you\s+need\s+(the\s+)?(internet|wifi|wi-fi|a\s+model|an\s+api)\b',
);

/// The key variants of the offline ask. These wait until AFTER the guard:
/// "do you need a key" can just as easily be an SSH or WPA question, and
/// the networking vocabulary in the sentence ('ssh', 'wpa') is what tells
/// those apart from a question about the assistant's own API key.
final RegExp _identityOfflineKey = RegExp(
  r'\bdo\s+you\s+need\s+(an?\s+)?(api\s+)?key\b|'
  r'\bdo\s+you\s+work\s+without\s+(a\s+key|an\s+api\s+key)\b|'
  r'\bwork(s|ing)?\s+(without|with\s+no)\s+(an?\s+)?(api\s+)?key\b|'
  r'\bkey\s+(needed|required)\b',
);

/// "which model are you using", "what are you running on" - the model
/// question in its active voice. [_identityAi] only hears "are you an AI" and
/// "do you use a model", so this one was declined as small talk.
final RegExp _identityModel = RegExp(
  r'\b(?:which|what)\s+(?:ai\s+|llm\s+|language\s+)?model\s+(?:are|r)\s+you\s+'
  r'(?:using|running|built\s+on|based\s+on|powered\s+by)\b|'
  r'\b(?:which|what)\s+model\s+(?:do|does)\s+(?:you|this\s+app)\s+use\b|'
  r'\bwhat\s+model\s+(?:are|r)\s+you\b|'
  r'\bare\s+you\s+(?:using|running|powered\s+by|built\s+on)\s+'
  r'(?:a\s+|an\s+|any\s+)?(?:model|llm|gpt|gemini|claude|llama|deepseek|qwen)\b|'
  r'\b(?:which|what)\s+(?:ai|llm|bot)\s+(?:are|r)\s+you\b|'
  r'\bdo\s+you\s+use\s+(?:a\s+|an\s+)?(?:local\s+|different\s+)?(?:model|llm)\b',
);

/// "is my data private", "do you collect anything", "does this leave my
/// device" - the trust question. It is answered with what the app does on
/// each path, because a flat "everything is private" would be untrue for a
/// user who has typed an API key or pressed the microphone button.
final RegExp _identityPrivacy = RegExp(
  r'\b(?:is|are)\s+(?:my|this|the)?\s*(?:data|conversation|chat|chats|'
  r'messages?|info|information|traffic)\s+(?:private|secure|safe|encrypted|'
  r'stored|saved|shared|sent\s+anywhere|kept)\b|'
  r'\bis\s+(?:this|it|the\s+app)\s+(?:private|secure|safe)\b|'
  r'\b(?:do|does)\s+(?:you|this\s+app|it|netbuilder)\s+(?:collect|store|save|'
  r'share|sell|send|upload|track|log|record|remember|keep|listen|spy|watch)\b|'
  r'\b(?:anything|something|nothing|what|my\s+\w+)\s+(?:leave|leaves|leaving|'
  r'sent|shared|uploaded)\b|'
  r'\bleave\s+(?:my|this|the)\s+(?:device|computer|phone|machine)\b|'
  r'\b(?:my|this)\s+(?:data|messages?|chats?|conversation|voice|audio)\s+'
  r'(?:safe|secure|private|stored|saved|recorded|kept)\b|'
  r'\bprivacy\b|\btelemetry\b|\banalytics\b|\btracking\s+me\b',
);

/// "how do I use this app", "how do I start": the getting-started answer,
/// which is three steps and not a feature list.
final RegExp _identityUsage = RegExp(
  r'\bhow\s+(?:do|does|can|should)\s+(?:i|one|you)\s+(?:use|start\s+using|'
  r'get\s+started\s+with|begin\s+(?:with|using))\b.{0,30}?'
  r'\b(?:this|the|your|netbuilder)\b|'
  r'\bhow\s+(?:do|does)\s+i\s+(?:use|start)\s*(?:this|here|it)?\b|'
  r'\bget(?:ting)?\s+started\s+guide\b|'
  r'\bhow\s+to\s+use\s+(?:this\s+app|netbuilder)\b|'
  r'\bwhere\s+is\s+the\s+(?:user\s+)?guide\b|\bis\s+there\s+a\s+tutorial\b',
);

/// Arabic identity questions, matched by substring: word-boundary regexes
/// do not behave on Arabic script (every Arabic letter is a non-word char
/// to \b), so contains() is the honest matcher here. The dialect forms
/// people actually type sit next to the MSA ones. Kept to question
/// shapes, so an Arabic build request that happens to mention them is
/// never swallowed.
const List<String> _arabicIdentityWho = [
  'من أنت',
  'من انت',
  'مين انت',
  'ما اسمك',
  'شو اسمك',
  'من صنعك',
  'من أنشأك',
  'هل أنت ذكاء',
  'هل انت ذكاء',
  'هل أنت إنسان',
  'هل انت انسان',
  'هل أنت روبوت',
  'هل أنت بوت',
  'هل انت بوت',
];
const List<String> _arabicIdentitySkills = [
  'ماذا تفعل',
  'ماذا تستطيع',
  'ما الذي تستطيع',
  'وش تقدر',
  'ايش تقدر',
  'إيش تقدر',
  'وش تقدم',
  'ماذا تقدم',
  'ما الجديد',
  'وش الجديد',
  'ايش الجديد',
  'إيش الجديد',
  // The Levantine shapes people actually type, including the common
  // "شو فيك تعمل" and its typo "ضو فيك تعمل". Each one used to fall through
  // to the planner, which then invented a 1-router lab in reply to "what can
  // you do?".
  'شو فيك تعمل',
  'ضو فيك تعمل',
  'شو بتعمل',
  'شو تعمل',
  'شو تقدر تعمل',
  'شو تقدر',
  'ايش بتعمل',
  'إيش بتعمل',
  'وش بتعمل',
  'شو فيك تسوي',
  'شو بتسوي',
  'بماذا تساعد',
  'بشو تساعد',
  'شو وظيفتك',
  'شو شغلك',
  'ما هي قدراتك',
  'ما قدراتك',
];
const List<String> _arabicIdentityWellbeing = [
  'كيف حالك',
  'كيف الحال',
  'كيفك',
  'شخبارك',
  'اخبارك',
  'أخبارك',
];
const List<String> _arabicIdentityOffline = [
  'هل تعمل دون اتصال',
  'هل تعمل بدون انترنت',
  'هل تعمل بدون إنترنت',
  'هل تحتاج انترنت',
  'هل تحتاج إنترنت',
  'هل تحتاج مفتاح',
  'هل يعمل بدون مفتاح',
  'هل يعمل بدون انترنت',
];

/// Which identity question [t] asks, or null when it is not one. The
/// guard comes first (except for the offline asks about the internet or
/// wifi, which name the very words the guard looks for): a message that
/// carries networking vocabulary keeps its route.
String? _identityKind(String t) {
  if (_identityOfflineNet.hasMatch(t)) return 'offline';
  // A question about output files is about the assistant, whatever Packet
  // Tracer or GNS3 words it carries. It runs before the networking guard for
  // the same reason the offline ask does: the guard would otherwise send
  // "can you make packet tracer files?" into the planner.
  final files = ScopeGate.capabilityKind(t);
  if (files != null) return files;
  if (_deviceWords.hasMatch(t) || _networkWords.hasMatch(t)) return null;
  if (_identityOfflineKey.hasMatch(t)) return 'offline';
  if (_identityMadeBy.hasMatch(t)) return 'made';
  if (_identityAi.hasMatch(t)) return 'ai';
  if (_identityModel.hasMatch(t)) return 'model';
  if (_identityPrivacy.hasMatch(t)) {
    final flowTelemetry = RegExp(r'\b(?:netflow|ipfix|sflow|flow telemetry)\b');
    final appSubject = RegExp(r'\b(?:you|your|netbuilder|this app)\b');
    if (!flowTelemetry.hasMatch(t) || appSubject.hasMatch(t)) return 'privacy';
    return null;
  }
  if (_identityUsage.hasMatch(t)) return 'usage';
  if (_identityLimits.hasMatch(t)) return 'limits';
  if (_identitySkills.hasMatch(t)) return 'skills';
  if (_identityWho.hasMatch(t)) return 'who';
  if (_identityWellbeing.hasMatch(t)) return 'wellbeing';
  return _arabicIdentityKind(t);
}

String? _arabicIdentityKind(String t) {
  if (_arabicIdentityOffline.any(t.contains)) return 'offline';
  if (_arabicIdentityWellbeing.any(t.contains)) return 'wellbeing';
  if (_arabicIdentitySkills.any(t.contains)) return 'skills';
  if (_arabicIdentityWho.any(t.contains)) return 'who';
  return null;
}

/// Example prompts for the identity replies - all three are things the
/// offline path answers for real, so a tap is never a dead end.
const List<String> _identityReplies = [
  '2 routers, 1 switch and 4 PCs with OSPF',
  'What is better, OSPF or static routing?',
  'How do I configure PAT overload?',
];

/// What the assistant says about itself, by kind. Honest by design: it is
/// a rule-based local assistant, and every answer says where the line is.
String _identityAnswer(String kind, int seed, {String tone = ''}) {
  switch (kind) {
    case 'made':
      return 'I\'m built into NetBuilder AI as its offline brain - rules '
          'that run on this device, not a model in a cloud. There\'s no '
          'company to call and no account to sign into; every answer is '
          'computed right here.';
    case 'ai':
      return 'I\'m a local, rule-based assistant - no model, no cloud, no '
          'API key. That\'s why the same question always gets the same '
          'answer, and why nothing you type ever leaves this device. When '
          'a question needs one more detail, I ask for it instead of '
          'guessing.';
    case 'model':
      return 'This answer comes from the local, rule-based assistant, so no '
          'model is involved: the same question gets the same answer, on '
          'this device, with no key. If you enter your own API key under '
          'Settings > "AI provider and API key", NetBuilder can send '
          'questions to the model you chose there instead - that is off '
          'until you turn it on, and Private mode pauses it.';
    case 'usage':
      return 'Three steps, all on this device:\n\n'
          '1. Describe the network in plain words - "2 routers, 1 switch and '
          '4 PCs with OSPF", or "a small office for 20 people with guest '
          'wifi". I plan it and show the devices, links and addressing.\n'
          '2. Adjust it by talking - "add a server", "use OSPF", "make it 3 '
          'switches" - or ask for a check: "validate the plan", "fix the '
          'plan".\n'
          '3. Press "Build the .pkt" to compile the real Packet Tracer file. '
          'The Action Hub exports the same plan as IOS config, a GNS3 '
          'project or Terraform.\n\n'
          'In between, ask any networking question - "what is a wildcard '
          'mask?", "why is my OSPF neighbor stuck?" - or open Practice labs '
          'for a scored CCNA exam.';
    case 'privacy':
      return 'Here is what happens on each path, without a blanket promise:\n\n'
          '- **Typed messages** are read on this device. This assistant has '
          'no model and no network code behind it; the conversation is kept '
          'in the local store only.\n'
          '- **With your own API key** (Settings > "AI provider and API '
          'key"): the messages you send, with the plan context, go to that '
          'provider. That is the only way chat text leaves the device, and '
          'it is off until you turn it on.\n'
          '- **Voice input**: the microphone button hands your audio to the '
          'operating system\'s speech recognizer, which on some devices is '
          'an online service of the OS vendor. NetBuilder does not upload '
          'audio itself and keeps no recording - type instead if that '
          'matters on your network.\n'
          '- **Update check**: one plain request to the update feed, cached '
          'for 12 hours. It carries no message, plan or key.\n\n'
          'Memories and rules are stored locally, and diagnostics are local '
          'and redacted - exported only when you choose to export them.';
    case 'skills':
      return 'I can do a few concrete things, all on this device:\n\n'
          '- Plan a lab from plain words: "2 routers, 1 switch and 4 PCs '
          'with OSPF".\n'
          '- Build the real .pkt file - no Packet Tracer needed.\n'
          '- Export the same plan as a GNS3 project, IOS config or Terraform '
          'from the Action Hub.\n'
          '- Answer config questions: "how do I configure SSH?", "what is '
          'a wildcard mask?".\n'
          '- Do subnet math: "what is the broadcast address of '
          '192.168.10.5/26?".\n'
          '- Give design advice: "which router should I get for a home?".\n'
          '- Repair a plan: say "fix the plan" and I clear what can be '
          'cleared.\n\n'
          'Ask one of these, or just describe your network.';
    case 'files-pkt':
      return 'Yes - Packet Tracer files are the main thing I build. Describe '
          'the lab (or say "build the .pkt" for the plan already on the '
          'table) and I compile a real .pkt on this device from the bundled '
          'templates: no Packet Tracer window, no API key, nothing uploaded. '
          'The file appears under Packet Tracer files and opens in the '
          'topology viewer, where you can inspect and edit it.\n\n'
          'Want a different format from the same plan? The Action Hub '
          'exports IOS configuration, GNS3 and Terraform.';
    case 'files-gns3':
      return 'Yes. The plan on the table can be exported as a GNS3 project '
          'from the Action Hub ("Export the plan: IOS, PT, GNS3, '
          'Terraform"). That writes the project file locally; pushing it to a '
          'live GNS3 server is a separate action that asks for approval and '
          'uses the server configured in Settings.\n\n'
          'The plan also builds a real .pkt on this device - say "build the '
          '.pkt" when you want that file.';
    case 'files-all':
      return 'Yes - there are three local output paths, and none of them '
          'needs a cloud service:\n\n'
          '- **.pkt**: built on this device from bundled templates when you '
          'say "build the .pkt".\n'
          '- **GNS3 project**: exported from the Action Hub for the current '
          'plan.\n'
          '- **IOS config / Terraform**: the same Action Hub export.\n\n'
          'Tell me which one, and describe the lab if there is no plan yet.';
    case 'files-pkt-ar':
      return 'نعم - ملفات Packet Tracer هي الأساس هنا. صِف المعمل (أو قل '
          '"build the .pkt" للخطة الموجودة) وأبني ملف .pkt حقيقياً على جهازك '
          'من القوالب المرفقة: دون فتح Packet Tracer ودون مفتاح API ودون '
          'رفع أي شيء. يظهر الملف في Packet Tracer files ويفتح في عارض '
          'الطوبولوجيا للفحص والتعديل.';
    case 'limits':
      // Named boundaries, because a capability list that hides its gaps is
      // worse than no list: the user asking this has just met one.
      return 'Here is the honest line, because a list that hides its gaps '
          'is useless:\n\n'
          '- Works offline on this device: planning from plain words, '
          'building the .pkt from bundled templates, subnet math, the config '
          'corpus, plan checks and repairs.\n'
          '- Desktop only: driving the real Packet Tracer window (open, '
          'place, cable, verify) needs Windows with Packet Tracer installed. '
          'That is live control, not file work.\n'
          '- Needs an API key: a question that needs a model\'s wider '
          'reading. Without one I answer from what I have, ask for the one '
          'detail that narrows it, or offer the closest topic - never a '
          'guess.\n'
          '- A picture of a network is read only as far as it can be proven: '
          'attach a photo of a topology and, with an API key, the configured '
          'vision model reads the devices and cables; without one, the text '
          'in the image is read on this device and the device names become a '
          'draft you confirm before anything is planned, with the cabling '
          'left to the planner.\n'
          '- Not supported: non-Cisco platforms, and anything outside '
          'networking.\n'
          '- On a phone it is the on-device build path only: a phone cannot '
          'host the engine, so live control is out of reach there by '
          'design.\n\n'
          'Everything else is real - try "2 routers, 1 switch and 4 PCs with '
          'OSPF", "what is the wildcard mask for /27", or "fix the plan".';
    case 'wellbeing':
      return _pickTone(
        tone,
        const [
          'Running fast - everything is local, so there is no server to '
              'wait on. What are we building?',
          'All good - no key to check and no server to wait on. What are '
              'we building?',
        ],
        seed,
        casual: const [
          "Running great - it's all local, so nothing's waiting on a "
              "server. What are we building?",
          "Never better - no key, no server, no waiting. What's next?",
        ],
        formal: const [
          'Operating normally. Everything runs locally, so there is no '
              'server to wait on. What would you like to build?',
          'All functions are working. No key is required and nothing is '
              'waiting on a server.',
        ],
      );
    case 'offline':
      return 'Yes - fully offline. Planning, building the .pkt, the '
          'answers and the repairs all run on this device: no API key, no '
          'cloud and no internet needed, and nothing you type leaves it.';
    default: // 'who'
      return 'I\'m the NetBuilder assistant - a fully offline networking '
          'copilot. I plan labs from plain language, compile real Packet '
          'Tracer .pkt files on this device, answer Cisco config and '
          'subnet questions, and repair plans. No API key, and nothing '
          'you type leaves this device.';
  }
}

/// The Arabic companions of [_identityAnswer]: the same honesty, in the
/// user's language, with the technical examples kept in English (commands
/// ARE English).
String _identityAnswerAr(String kind, int seed) {
  switch (kind) {
    case 'made':
      return 'أني مدمج في NetBuilder AI كعقل يعمل دون اتصال - قواعد تعمل '
          'على جهازك، لا نموذج في السحابة. لا شركة تُستدعى ولا حساب '
          'يُسجَّل فيه؛ كل جواب يُحسب هنا.';
    case 'ai':
      return 'أنا مساعد محلي يعمل بالقواعد - لا نموذج ولا سحابة ولا مفتاح '
          'API. لهذا يكون الجواب نفسه دائماً للسؤال نفسه، ولا يخرج شيء '
          'مما تكتبه من جهازك. وأقول بصراحة عندما يكون السؤال خارج ما '
          'أغطيه دون اتصال.';
    case 'model':
      return 'هذا الجواب يأتي من المساعد المحلي الذي يعمل بالقواعد، فلا '
          'نموذج في الأمر: السؤال نفسه يعطي الجواب نفسه، على جهازك، ودون '
          'مفتاح. إذا أدخلت مفتاح API خاصاً بك في الإعدادات تحت "AI provider '
          'and API key" يمكن لـ NetBuilder إرسال الأسئلة إلى النموذج الذي '
          'اخترته هناك بدلاً من ذلك - وهذا غير مفعّل حتى تشغّله، ووضع '
          'Private mode يوقفه.';
    case 'usage':
      return 'ثلاث خطوات، وكلها على جهازك:\n\n'
          '- صِف الشبكة بكلماتك: "2 routers, 1 switch and 4 PCs with OSPF" '
          'أو "a small office for 20 people with guest wifi"، فأخططها وأعرض '
          'الأجهزة والروابط والعناوين.\n'
          '- عدّلها بالحديث: "add a server" أو "use OSPF" أو "make it 3 '
          'switches"، أو اطلب فحصاً: "validate the plan" أو "fix the plan".\n'
          '- اضغط "Build the .pkt" لتوليد ملف Packet Tracer الحقيقي، وصدّر '
          'الخطة نفسها من Action Hub كإعداد IOS أو مشروع GNS3 أو Terraform.\n\n'
          'وفي الأثناء اسأل أي سؤال شبكي - "what is a wildcard mask?" - أو '
          'افتح Practice labs لامتحان CCNA مصحّح.';
    case 'privacy':
      return 'هذا ما يحدث في كل مسار، دون وعد عام:\n\n'
          '- **الرسائل المكتوبة** تُقرأ على جهازك. هذا المساعد لا نموذج خلفه '
          'ولا شيفرة شبكية؛ والمحادثة تُحفظ في المخزن المحلي فقط.\n'
          '- **بمفتاح API خاص بك** (الإعدادات > "AI provider and API key"): '
          'الرسائل التي ترسلها مع سياق الخطة تذهب إلى ذلك المزود. هذا هو '
          'الطريق الوحيد الذي يخرج به نص المحادثة من الجهاز، وهو غير مفعّل '
          'حتى تشغّله.\n'
          '- **الإدخال الصوتي**: زر الميكروفون يسلّم صوتك إلى خدمة التعرف '
          'على الكلام في نظام التشغيل، وهي على بعض الأجهزة خدمة عبر '
          'الإنترنت تابعة لصانع النظام. NetBuilder نفسه لا يرفع الصوت ولا '
          'يحتفظ بتسجيل - اكتب بدلاً من ذلك إذا كان هذا مهماً عندك.\n'
          '- **فحص التحديثات**: طلب واحد بسيط إلى خلاصة التحديثات يُحفظ '
          'لـ 12 ساعة، ولا يحمل رسالة ولا خطة ولا مفتاحاً.\n\n'
          'الذكريات والقواعد محفوظة محلياً، والتشخيصات محلية ومنقّاة - ولا '
          'تُصدَّر إلا عندما تختار ذلك.';
    case 'skills':
      return 'أستطيع أشياء محددة، وكلها على جهازك:\n\n'
          '- تخطيط معمل من وصف بسيط: "2 routers, 1 switch and 4 PCs with '
          'OSPF".\n'
          '- بناء ملف .pkt حقيقي دون Packet Tracer.\n'
          '- الإجابة عن أسئلة الإعداد: "how do I configure SSH?".\n'
          '- حسابات الشبكات الفرعية: "what is a wildcard mask?".\n'
          '- نصائح التصميم: "which router should I get for a home?".\n'
          '- إصلاح الخطة: قل "fix the plan".\n\n'
          'جرّب أحدها، أو صِف شبكتك بكلماتك.';
    case 'limits':
      return 'هذا هو الخط الصريح، لأن قائمة قدرات تخفي ثغراتها لا فائدة منها:\n\n'
          '- يعمل دون اتصال على جهازك: التخطيط، وبناء ملف .pkt من القوالب '
          'المرفقة، وحسابات الشبكات، ومادة الإعداد، وفحص الخطة وإصلاحها.\n'
          '- سطح المكتب فقط: التحكم في نافذة Packet Tracer نفسها (فتح، '
          'إضافة، توصيل، تحقق) يحتاج Windows مع Packet Tracer مثبتاً.\n'
          '- يحتاج مفتاح API: الأسئلة المفتوحة التي لا تغطيها مادتي دون '
          'اتصال؛ وبدونه تحصل على جواب صريح لا على تخمين.\n'
          '- غير منفَّذ أصلاً: قراءة صورة أو لقطة شاشة لجهاز (خطوة OCR تعمل '
          'مع محرك سطح المكتب فقط)، والمنصات غير Cisco، وكل ما هو خارج '
          'الشبكات.\n'
          '- على الهاتف: مسار البناء على الجهاز فقط؛ لا يمكن استضافة المحرك '
          'على هاتف، فالتحكم المباشر غير متاح هناك بحكم التصميم.';
    case 'wellbeing':
      return _pick(const [
        'بخير - كل شيء محلي على جهازك، فلا انتظار لأي خادم. ماذا نبني؟',
        'تمام - لا مفتاح ولا خادم ننتظره. ماذا نبني؟',
      ], seed);
    case 'offline':
      return 'نعم - دون اتصال تماماً. التخطيط وبناء ملف .pkt والإجابات '
          'والإصلاحات كلها تعمل على جهازك: لا مفتاح API ولا سحابة ولا '
          'إنترنت، ولا شيء مما تكتبه يخرج منه.';
    case 'files-pkt':
    case 'files-pkt-ar':
      return 'نعم - ملفات Packet Tracer هي الأساس هنا. صِف المعمل (أو قل '
          '"build the .pkt" للخطة الموجودة) وأبني ملف .pkt حقيقياً على جهازك '
          'من القوالب المرفقة: دون فتح Packet Tracer ودون مفتاح API ودون '
          'رفع أي شيء. يظهر الملف في Packet Tracer files ويفتح في عارض '
          'الطوبولوجيا للفحص والتعديل.\n\n'
          'وتريد صيغة أخرى للخطة نفسها؟ يصدّر Action Hub إعداد IOS وGNS3 '
          'وTerraform.';
    case 'files-gns3':
      return 'نعم. يمكن تصدير الخطة الحالية كمشروع GNS3 من Action Hub '
          '("Export the plan: IOS, PT, GNS3, Terraform"). يُكتب ملف المشروع '
          'محلياً، أما دفعه إلى خادم GNS3 حي فهو إجراء منفصل يطلب الموافقة '
          'ويستخدم الخادم المضبوط في Settings.\n\n'
          'والخطة نفسها تبني ملف .pkt حقيقياً على جهازك - قل "build the '
          '.pkt" عندما تريده.';
    case 'files-all':
      return 'نعم - هناك ثلاثة مخارج محلية، ولا يحتاج أي منها خدمة سحابية:\n\n'
          '- **.pkt**: يُبنى على جهازك من القوالب المرفقة عند قولك '
          '"build the .pkt".\n'
          '- **مشروع GNS3**: يُصدَّر من Action Hub للخطة الحالية.\n'
          '- **إعداد IOS / Terraform**: من التصدير نفسه.\n\n'
          'قل لي أي واحدة تريد، وصِف المعمل إن لم تكن هناك خطة بعد.';
    default: // 'who'
      return 'أنا مساعد NetBuilder - يعمل بالكامل دون اتصال. أخطط المعامل '
          'من وصف بسيط، وأبني ملفات Packet Tracer حقيقية على جهازك، وأجيب '
          'عن أسئلة إعداد Cisco وحسابات الشبكات، وأصلح الخطط. بلا مفتاح '
          'API، ولا شيء مما تكتبه يخرج من جهازك.';
  }
}

/// "what did I ask you to build?", "remind me", "as I said" - a
/// question about the conversation itself, answered from memory.
///
/// The spellings are the ones people actually type: "what was i asking for",
/// "what were we doing", "do you still remember", "what did you just build".
final RegExp _recallPattern = RegExp(
  r'\b(what (did|was|were) (i|my|we|you)|remind me|what did i (ask|say|tell|'
  r'mean|want)|my (first|original|earlier) (ask|request|message|idea)|'
  r'as i (asked|said)|what was the (original|first)|do you remember|'
  r'do you still remember|what (were|are) we (doing|building|working on)|'
  r'what did you (just )?(build|make|create)|what have you (built|made)|'
  r'what file|which file|where (is|was) the file)\b',
);

/// The Arabic recall cues. Dart's RegExp `\b` is ASCII-only, so the
/// `\b...\b` anchors in [_recallPattern] can never match around Arabic
/// text - these phrases are matched bare instead, and they are distinct
/// enough that a bare match cannot collide with a build request.
final RegExp _arabicRecallPattern = RegExp(
  r'(ماذا طلبت|ماذا قلت|ماذا كتبت|ما كان الطلب|هل تتذكر|هل تذكر|ذكرني بما)',
);

bool _isRecall(String t) =>
    _recallPattern.hasMatch(t) || _arabicRecallPattern.hasMatch(t);

/// Answer a recall question with the user's own words, oldest first.
String _recallAnswer(
  List<String> asks,
  String normalized,
  NetworkIntent? plan,
) {
  final current = normalized.trim().toLowerCase();
  final prior = <String>[
    for (final ask in asks)
      if (current.isEmpty ||
          !current.contains(
            ask.toLowerCase().substring(0, ask.length < 24 ? ask.length : 24),
          ))
        ask,
  ];
  if (prior.isEmpty) {
    return 'This is the start of our conversation - you haven\'t asked me '
        'for anything yet. Tell me what you want to build and I\'ll plan '
        'it, or ask me a networking question.';
  }
  final b = StringBuffer()
    ..writeln('Here\'s what you\'ve asked me, oldest first:')
    ..writeln();
  for (var i = 0; i < prior.length; i++) {
    b.writeln('${i + 1}. ${prior[i]}');
  }
  b.writeln();
  b.writeln('Your original ask was: "${prior.first}".');
  if (plan != null && plan.nodes.isNotEmpty) {
    b.writeln(
      'The plan for it is still here: '
      '${plan.nodes.map((n) => n.name).join(', ')}.',
    );
  }
  return b.toString().trimRight();
}

/// The Arabic companion of [_recallAnswer]: the asks are quoted as the
/// user typed them (their own words, whatever language they are in), the
/// framing is Arabic.
String _recallAnswerAr(List<String> asks, NetworkIntent? plan) {
  if (asks.isEmpty) {
    return 'هذه بداية محادثتنا - لم تطلب مني شيئاً بعد. قل لي ماذا تريد '
        'أن تبني وسأخططه، أو اسألني سؤالاً عن الشبكات.';
  }
  final b = StringBuffer()
    ..writeln('هذا ما طلبته مني، بالترتيب:')
    ..writeln();
  for (var i = 0; i < asks.length; i++) {
    b.writeln('${i + 1}. ${asks[i]}');
  }
  b.writeln();
  b.writeln('طلبك الأصلي كان: "${asks.first}".');
  if (plan != null && plan.nodes.isNotEmpty) {
    b.writeln(
      'الخطة ما تزال محفوظة: '
      '${plan.nodes.map((n) => n.name).join(', ')}.',
    );
  }
  return b.toString().trimRight();
}

/// Explicit exits from an active troubleshooting flow. Anchored so a
/// real answer to the flow's question ("no, never mind that port") is
/// not mistaken for an exit - only a leading "stop/never mind/..." quits.
final RegExp _flowExit = RegExp(
  r"^\s*(stop|never\s?mind|forget\s+it|quit\s+this|cancel\s+(this|the)\s+"
  r'(diagnos|flow|troubleshoot)|exit\s+this)\b',
);

/// The answer when there is nothing to parse. The three example briefs
/// and the three completing questions are ALREADY on this reply as
/// tappable chips ([_exampleReplies] and [_vagueQuestions]), so the prose
/// names one example and the shape of a complete plan instead of
/// repeating every chip as a numbered list - the wall of text that made
/// the vague reply read like a form.
String _vagueAnswer(
  String originalAsk, {
  String tone = '',
  bool concise = false,
}) {
  final trimmedAsk = originalAsk.trim();
  final isQuestionAsk =
      trimmedAsk.contains('?') ||
      trimmedAsk.contains('؟') ||
      RegExp(
        r'^(?:what|why|how|when|where|which|who|can|could|would|should|is|are|do|does|did)\b',
        caseSensitive: false,
      ).hasMatch(trimmedAsk);
  if (trimmedAsk.isNotEmpty && !isQuestionAsk) {
    return 'I did not understand "$trimmedAsk". Tell me the devices and '
        'routing you want (for example, "2 routers, 1 switch and 4 PCs with '
        'OSPF"), or pick an example below.';
  }
  if (concise) {
    return 'Tell me the devices and routing you want (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or pick an example below.';
  }
  return _pickTone(
    tone,
    const [
      'Tell me the devices and routing you want (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or pick an example below.',
    ],
    0,
    casual: const [
      'Tell me what gear and routing you want (like "2 routers, 1 switch and 4 PCs with OSPF"), or tap an example below!',
    ],
    formal: const [
      'Please specify the devices and routing you require (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or select an example below.',
    ],
  );
}

/// The short Arabic opener answer: honest, in the user's language, without
/// pretending to have parsed a plan request it cannot read.
const _vagueAnswerAr =
    'أنا هنا - أخبرني ماذا تريد أن تبني أو اسألني سؤالاً عن الشبكات '
    '(بالعربية أو الإنجليزية)، وسأجاوِبك دون اتصال.\n\n'
    'استخدم أسماء الأجهزة بالإنجليزية، مثلاً: "2 routers, 1 switch and '
    '4 PCs with OSPF".';

/// The Arabic framing line prepended to English technical answers: device
/// commands really are English, and saying so beats a wall of unexplained
/// English.
const _arabicLead =
    'أوامر الأجهزة إنجليزية، لذا سأشرح بالإنجليزية - واطلب توضيح أي خطوة '
    'وسأعيدها بالعربية.';

/// The Arabic reply when nothing near the question matches. It leads with
/// the next useful move, never with a statement about what the assistant
/// does or does not hold: the user asked for help, not a coverage report.
const _arabicMissing =
    'سآخذك إلى أقرب ما لديّ: سمِّ الجهاز أو البروتوكول أو العَرَض (مثلاً '
    '"how do OSPF areas work") وسأتابع من هناك. وإذا كانت المشكلة أمامك '
    'الآن، صف ما تراه وسأبدأ من أول فحص.';

/// The reply to a real question the exact readers did not match.
///
/// English is answered by [_uncovered]: the entry the question names, the
/// method for a fault, or the nearest ground - and never a line about what
/// the assistant does not cover. Arabic keeps the reply it had: the
/// question is matched against [_topicCatalog], the nearest topics are
/// named with their sample questions as quick replies, and with nothing
/// near the honest line stays. Every sample is a question the offline path
/// really answers, so a tap is never a dead end.
AssistantReply _missingReply(
  String t, {
  required String rawText,
  required bool arabic,
  required String opening,
  NetworkIntent? plan,
  List<UnifiedKnowledgeHit> semanticHits = const [],
}) {
  final resolved = _uncovered(
    rawText: rawText,
    t: t,
    plan: plan,
    opening: opening,
    arabic: arabic,
    semanticHits: semanticHits,
  );
  if (resolved != null) return resolved;
  if (arabic) {
    return AssistantReply(
      _join(opening, _arabicMissing),
      quickReplies: [
        ..._nextStepsFor(plan, help: true).take(3),
        'Not what I meant?',
      ],
      intent: 'missing',
    );
  }
  return AssistantReply(_join(opening, _vagueAnswer(t)), intent: 'missing');
}

// --- uncovered asks, and the last answer continued -----------------------

/// The chips that continue any entry the retrieval index answered with.
/// Each one is a follow-up [DialogueFollowup] reads, so a tap continues the
/// answer instead of starting over.
const List<String> _followUpChips = [
  'Why?',
  'Give me the commands',
  'How do I verify it?',
  'Simpler',
  'More detail',
];

/// Samples from [_topicCatalog], for a reply that has nothing nearer to
/// offer. Each is a question the offline path answers (enforced by test).
const List<String> _catalogSamples = [
  'How do I configure SSH on a switch',
  'What is router-on-a-stick',
  'Request timed out when pinging across routers',
];

/// The reply for an English message with networking in it that none of the
/// exact readers matched. This is the end of the line for an uncovered
/// ask, and it is not a dead end:
///
/// 1. a follow-up with nothing to continue is asked what it refers to;
/// 2. a fault gets the playbook that fits it, or the method for narrowing
///    one that fits nothing yet ([NetworkingTriage.unmatched]);
/// 3. a question that names an entry gets that entry;
/// 4. otherwise the nearest entries are offered as chips beside a question
///    that would narrow the ask.
///
/// What it never says is that the question is outside some body of
/// material. The user asked for help, not for a coverage report. A message
/// with no networking in it at all gets the scope decline instead.
AssistantReply? _uncovered({
  required String rawText,
  required String t,
  required NetworkIntent? plan,
  required String opening,
  bool arabic = false,
  List<UnifiedKnowledgeHit> semanticHits = const [],
}) {
  if (t.trim().isEmpty) return null;
  final fault = FaultReport.isReport('$rawText\n$t');
  final followUp = DialogueFollowup.read(rawText);
  if (!followUp.isNone && !followUp.standalone) {
    // "hmm" or "and 2 switches" with nothing before them is an opener or
    // a lab continuation, not a follow-up; the ordinary reply is right.
    if ((followUp.kind == FollowUpKind.retry && followUp.bare) ||
        DialogueFollowup.isCountedAspect(followUp)) {
      return null;
    }
    // A follow-up gets here only when there was no answer to continue
    // ([_resumeLastAnswer] runs first). Its own words get one chance
    // before it is asked what it refers to: "what about the routers and
    // switches?" is about routers and switches.
    if (followUp.kind == FollowUpKind.aspect) {
      final own = _ownAnswer(followUp.aspect, plan: plan);
      if (own != null) return own;
    }
    // Nothing to continue is a question, never a refusal: the message is
    // networking dialogue that lost its thread. With a lab on the table
    // the lab is the most likely subject, so it is offered by name.
    final hasLab = plan != null && plan.nodes.isNotEmpty;
    final question = followUp.kind == FollowUpKind.retry
        ? _retryQuestion
        : hasLab
        ? 'Which part of this lab should ${_followUpFocus(followUp.kind)} '
              'focus on?'
        : 'About which part? Name the device or the protocol and I\'ll '
              'take it from there.';
    return AssistantReply(
      _join(opening, question),
      questions: [question],
      quickReplies: hasLab
          ? [
              for (final node in plan.nodes.take(4)) 'Explain ${node.name}',
              'Not what I meant?',
            ]
          : const [
              'What is OSPF?',
              'How do I configure SSH on a switch',
              'Not what I meant?',
            ],
      intent: 'missing',
    );
  }
  final understood = NetworkingLanguage.understand(
    KnowledgeIndex.correctTypos(CasualEnglish.canonical(t)),
  );
  // A lab brief with a question attached ("2 routers and 4 switches, where
  // do I start?") is not a topic search: the goal is what is missing, and
  // the nearest entries would be the devices the user has just counted.
  if (_deviceCount.hasMatch(t) && !fault) {
    final question = EnglishNetworkingHelp.clarification(t);
    return AssistantReply(
      _join(opening, arabic ? '$_arabicLead\n\n$question' : question),
      questions: [question],
      quickReplies: [..._exampleReplies, 'Not what I meant?'],
      intent: 'missing',
    );
  }
  final named = KnowledgeIndex.named(understood, fault: fault);
  if (named != null) {
    final rendered = _renderHit(named, understood);
    final body = !arabic
        ? rendered
        : (ArabicKnowledgeRenderer.renderFor(
                topicId: named.id,
                understood: understood,
                rawText: rawText,
              ) ??
              '$_arabicLead\n\n$rendered');
    return AssistantReply(
      _join(opening, body),
      quickReplies: [..._followUpChips, ..._nextStepsFor(plan, help: true)],
      intent: 'howto',
    );
  }
  if (fault) {
    // Two or more playbooks each name part of the report, with a real
    // symptom phrase and most of what was said: they are offered, because
    // the user can tell which one is theirs at a glance.
    final candidates =
        KnowledgeIndex.search(
              understood,
              kind: KnowledgeKind.playbook,
              limit: 4,
            )
            .where(
              (hit) =>
                  hit.named &&
                  hit.score >= 6 &&
                  hit.coverage >= 0.6 &&
                  hit.phrase.length >= 8,
            )
            .toList();
    if (candidates.length >= 2) {
      final b = StringBuffer()..writeln('That reads like one of these:');
      for (final hit in candidates) {
        b.writeln('- **${hit.title}** - ${_oneLine(hit)}');
      }
      b
        ..writeln()
        ..writeln(
          'Pick the closest one, or tell me the scope (one device, one '
          'VLAN, or everything) and I\'ll narrow it:',
        );
      return AssistantReply(
        _join(opening, b.toString().trimRight()),
        quickReplies: [
          for (final hit in candidates) KnowledgeIndex.sampleQuestion(hit),
        ],
        intent: 'howto',
      );
    }
    if (arabic) {
      final nativeFault = ArabicKnowledgeRenderer.renderFor(
        understood: understood,
        rawText: rawText,
      );
      if (nativeFault != null) {
        return AssistantReply(
          _join(opening, nativeFault),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
      return AssistantReply(
        _join(
          opening,
          '$_arabicLead\n\n${NetworkingTriage.unmatched(understood)}',
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    return AssistantReply(
      _join(opening, NetworkingTriage.unmatched(understood)),
      quickReplies: _nextStepsFor(plan, help: true),
      intent: 'howto',
    );
  }
  // The nearest ground, from the corpus index and from the sample
  // questions that are traced to real answers. Each line names the entry
  // and says what it is about; each chip asks for it.
  final dynamicHits = UnifiedKnowledgeIndex.search(
    understood,
    limit: 3,
    kinds: const {'learned', 'concept'},
  );
  if (dynamicHits.isNotEmpty && dynamicHits.first.score >= 2.2) {
    final top = dynamicHits.first;
    final label = top.verified
        ? (top.source.isNotEmpty
              ? 'Verified note (${top.source})'
              : 'Verified note')
        : (top.source.isNotEmpty ? 'Saved note (${top.source})' : 'Saved note');
    return AssistantReply(
      _join(opening, '**${top.title}**\n\n${top.body}\n\n*$label*'),
      quickReplies: const [
        'Give me the commands',
        'Why?',
        'Shorter',
        'Not what I meant?',
      ],
      intent: 'learned',
    );
  }
  // SEMANTIC PROMOTION: hybrid retrieval (FTS5 + optional semantic vectors)
  // can land on the right entry even when the question shares no keyword
  // with it. A hit is promoted only when it is in scope AND genuinely
  // confident - a high-score vector hit, or a long, high-scoring lexical
  // one - so a weak near-match never displaces the precise answers above.
  if (semanticHits.isNotEmpty) {
    // Prefer the best confident vector hit; the RRF merge can rank a weak
    // lexigram above it when the paraphrase shares no keyword with the doc.
    UnifiedKnowledgeHit? top;
    for (final hit in semanticHits) {
      if (hit.source == 'semantic' &&
          hit.score >= 0.45 &&
          hit.body.trim().isNotEmpty) {
        top = hit;
        break;
      }
    }
    if (top == null) {
      // A lexical hit is confident only when the question and the entry share
      // real content words, not a single incidental one: BM25 scores are high
      // even for one matching term, and one term is not an answer ("document
      // rack elevation" must not become a rack-power fact).
      final first = semanticHits.first;
      final overlap = _contentTokens(
        t,
      ).intersection(_contentTokens('${first.title} ${first.body}')).length;
      if (first.body.trim().length >= 30 &&
          first.score >= 2.5 &&
          overlap >= 2) {
        top = first;
      }
    }
    final semanticInScope =
        ScopeGate.isNetworking(rawText) || ScopeGate.isNetworking(t);
    if (semanticInScope && top != null) {
      final body = !arabic
          ? '**${top.title}**\n\n${top.body}'
          : (ArabicKnowledgeRenderer.renderFor(
                  topicId: top.docId,
                  understood: understood,
                  rawText: rawText,
                ) ??
                '$_arabicLead\n\n**${top.title}**\n\n${top.body}');
      return AssistantReply(
        _join(opening, body),
        quickReplies: arabic
            ? const ['أوامر', 'لماذا', 'أقصر']
            : const ['Give me the commands', 'Why?', 'Shorter'],
        intent: 'howto',
      );
    }
  }
  final hits = KnowledgeIndex.suggest(understood);
  final inScope = ScopeGate.isNetworking(t) || ScopeGate.isNetworking(rawText);
  if (arabic && (hits.isNotEmpty || inScope)) {
    final nativeAr = ArabicKnowledgeRenderer.renderFor(
      understood: understood,
      rawText: rawText,
    );
    if (nativeAr != null) {
      return AssistantReply(
        _join(opening, nativeAr),
        quickReplies: [
          ..._followUpChips.take(3),
          ..._nextStepsFor(plan, help: true),
        ],
        intent: 'howto',
      );
    }
  }
  if (hits.isNotEmpty || inScope) {
    final composed = CompositionalFallback.compose(
      rawText: rawText,
      understood: understood,
      arabic: arabic,
      nearHits: hits,
      plan: plan,
    );
    if (composed != null) {
      return AssistantReply(
        _join(opening, composed.text),
        questions: composed.questions,
        quickReplies: composed.quickReplies,
        intent: composed.intent,
      );
    }
  }
  final entries = _nearTopics(t);
  final offers = <String>[];
  for (final sample in [
    for (final hit in hits) KnowledgeIndex.sampleQuestion(hit),
    for (final entry in entries) entry.sample,
  ]) {
    if (offers.length >= 4) break;
    if (!offers.contains(sample)) offers.add(sample);
  }
  if (offers.isNotEmpty) {
    final b = StringBuffer();
    if (hits.isNotEmpty) {
      final lead = _oneLine(hits.first);
      b.writeln('**${hits.first.title}**${lead.isEmpty ? '' : ' - $lead'}');
      b.writeln();
    }
    final samples = [
      for (final hit in hits.skip(hits.isEmpty ? 0 : 1))
        '**${hit.title}** - ${_oneLine(hit)}',
      for (final entry in entries.take(2))
        '**${entry.topic}** - for example: "${entry.sample}"',
    ];
    if (samples.isNotEmpty) {
      b.writeln(samples.take(3).join('\n'));
      b.writeln();
    }
    b.writeln(
      'Which part do you need - how it works, the configuration, or the '
      'fault? Name the device, protocol or symptom and I\'ll go straight '
      'to that part.',
    );
    return AssistantReply(
      _join(opening, b.toString().trimRight()),
      quickReplies: [...offers, 'Not what I meant?'],
      intent: 'missing',
    );
  }
  // Nothing near. A message with no networking in it at all is outside
  // what this assistant does, and the scope decline is the honest answer.
  // The test is whether an entry was NAMED: a shared ordinary word
  // ("set up an email campaign") is not networking.
  final nearest = KnowledgeIndex.search(understood, limit: 1).firstOrNull;
  if (!ScopeGate.isNetworking(t) &&
      !ArabicSocialWords.isSocialOnly(t) &&
      (nearest == null || !nearest.named || nearest.score < 5)) {
    return AssistantReply(
      _join(
        opening,
        ScopeGate.declineFor(rawText.trim().isNotEmpty ? rawText : t),
      ),
      quickReplies: const [
        'Plan a network for 10 employees on two floors',
        'What is better, OSPF or static routing?',
      ],
      intent: 'offtopic',
    );
  }
  // A networking message with no near entry is one answer away.
  final question = EnglishNetworkingHelp.clarification(t);
  return AssistantReply(
    _join(opening, arabic ? '$_arabicLead\n\n$question' : question),
    questions: [question],
    quickReplies: [..._catalogSamples, 'Not what I meant?'],
    intent: 'missing',
  );
}

String _renderHit(KnowledgeHit hit, String question) {
  final playbook = hit.playbook;
  if (playbook != null) return NetworkingPlaybooks.render(playbook);
  final fact = hit.fact;
  if (fact != null) return fact.answer;
  final tech = hit.topic;
  if (tech == null) return '';
  return NetworkingIntellect.renderTopic(question, tech);
}

/// One line about an entry, for the "closest to what you asked" list.
String _oneLine(KnowledgeHit hit) {
  final playbook = hit.playbook;
  if (playbook != null) return _firstSentence(playbook.meaning);
  final fact = hit.fact;
  if (fact != null) return _firstSentence(fact.answer);
  return hit.topic?.summary ?? '';
}

String _firstSentence(String text) {
  final trimmed = text.trim();
  final stop = trimmed.indexOf('. ');
  final cut = stop < 0 || stop > 170 ? trimmed.length : stop + 1;
  return trimmed.substring(0, cut);
}

/// The last exchange that answered a real question: the user's ask and the
/// answer that followed it. Acknowledgements, yes/no turns, earlier
/// follow-ups and build requests are not topics and are stepped over; so
/// is the turn being answered now ([current]), which the chat has already
/// appended.
({String ask, String answer})? _lastAnsweredAsk(
  List<ChatMessage> history, {
  required String current,
}) {
  final now = current.trim().toLowerCase();
  for (var i = history.length - 1; i >= 0; i--) {
    final message = history[i];
    if (!message.isUser) continue;
    final text = message.text.trim().toLowerCase();
    if (text.isEmpty || text == now) continue;
    if (_isAck(text) || _isYes(text) || _isNo(text)) continue;
    if (DialogueFollowup.isFollowUp(message.text)) continue;
    if (NetworkingHelpReader.isFollowup(message.text)) continue;
    // A lab request ("add a PC", "2 routers and a switch") changes the
    // plan; it is not a topic a "why" or a "shorter" continues.
    if (_isChange(text) ||
        const {
          'build',
          'change',
          'addition',
        }.contains(NetworkIntent.classifyBrief(message.text))) {
      continue;
    }
    for (var j = i + 1; j < history.length; j++) {
      final reply = history[j];
      if (reply.isUser) break;
      if (reply.isError) continue;
      return (ask: message.text, answer: reply.text);
    }
    return (ask: message.text, answer: '');
  }
  return null;
}

/// What an earlier question was about, read with the same readers that
/// answered it: the senior layer's own topic id first, then the concept
/// layer's key, then the retrieval index.
({NetworkTech? tech, DiagnosticPlaybook? playbook}) _answerFocus(String ask) {
  final t = KnowledgeIndex.correctTypos(
    NetworkingLanguage.understand(CasualEnglish.canonical(ask.toLowerCase())),
  );
  var id = NetworkingIntellect.answer(t)?.topic ?? '';
  // A comparison names two entries; the first is the one to continue. A
  // fact is not an entry to continue at all.
  if (id.contains('-vs-')) id = id.split('-vs-').first;
  if (id == 'fact') id = '';
  final concept = id.isEmpty ? _concept(ask) : null;
  if (concept != null) {
    // The concept layer's own explainers have no catalog entry to
    // continue, and no neighbour should be guessed in their place.
    id = _conceptCatalogIds[concept] ?? '';
    if (id.isEmpty) return (tech: null, playbook: null);
  }
  final direct = _corpusEntry(id);
  if (direct.tech != null || direct.playbook != null) return direct;
  final fault = FaultReport.isReport(ask);
  final named = KnowledgeIndex.named(t, fault: fault);
  if (named != null) {
    return (tech: named.topic, playbook: named.playbook);
  }
  final near = KnowledgeIndex.search(t, limit: 1).firstOrNull;
  if (near != null && near.score >= 6 && near.coverage >= 0.5) {
    return (tech: near.topic, playbook: near.playbook);
  }
  return (tech: null, playbook: null);
}

({NetworkTech? tech, DiagnosticPlaybook? playbook}) _corpusEntry(String id) {
  if (id.isEmpty) return (tech: null, playbook: null);
  return (
    tech: networkCatalog.where((e) => e.id == id).firstOrNull,
    playbook: NetworkingPlaybooks.byId(id),
  );
}

/// The topics the offline material actually covers, for the near-miss
/// reply above. The sample question is what gets tapped, so each one is
/// traced to a real answer: the computed subnet/wildcard/summarization
/// entries, the concept explainers, the config battery, the advisor and
/// the planner itself (the .pkt build).
const List<({String topic, String sample})> _topicCatalog = [
  (
    topic: 'Subnet math and VLSM',
    sample: 'how many hosts does a /28 subnet support',
  ),
  (topic: 'Wildcard masks', sample: 'what is the wildcard mask for /27'),
  (topic: 'Route summarization', sample: 'how does route summarization work'),
  (topic: 'VLANs', sample: 'how do VLANs work'),
  (topic: 'Inter-VLAN routing', sample: 'what is router-on-a-stick'),
  (
    topic: 'Trunk vs access ports',
    sample: 'what is the difference between a trunk and an access port',
  ),
  (topic: 'Spanning tree (STP)', sample: 'how does spanning tree work'),
  (topic: 'EtherChannel', sample: 'how does EtherChannel work'),
  (topic: 'DHCP', sample: 'how does DHCP work'),
  (topic: 'DNS', sample: 'how do I point the PCs at a DNS server'),
  (topic: 'NAT and internet access', sample: 'how do I configure PAT overload'),
  (topic: 'ACLs', sample: 'what is an ACL'),
  (topic: 'OSPF', sample: 'how do I verify OSPF neighbors'),
  (topic: 'EIGRP', sample: 'how does EIGRP work'),
  (topic: 'BGP', sample: 'how does BGP work'),
  (topic: 'Static and default routes', sample: 'static route syntax'),
  (topic: 'HSRP', sample: 'how do I configure HSRP'),
  (topic: 'SSH access', sample: 'how do I configure SSH on a switch'),
  (topic: 'Port security', sample: 'how do I enable port security on a switch'),
  (topic: 'VPN and IPsec', sample: 'how do I configure a site-to-site VPN'),
  (topic: 'Wireless and wifi', sample: 'how to secure wifi with WPA2'),
  (topic: 'MAC addresses', sample: 'what is a MAC address'),
  (topic: 'IP addressing', sample: 'what is an IP address'),
  (topic: 'IPv6', sample: 'how does IPv6 addressing work'),
  (
    topic: 'Ping and traceroute faults',
    sample: 'request timed out when pinging across routers',
  ),
  (
    topic: 'Packet Tracer basics',
    sample: 'how do I add a device in Packet Tracer',
  ),
  (
    topic: 'Design and sizing advice',
    sample: 'which router should I get for a home?',
  ),
  (
    topic: 'Building the .pkt',
    sample: '2 routers, 1 switch and 4 PCs with OSPF',
  ),
];

/// Words that carry no topic meaning on either side of the comparison:
/// question scaffolding and verbs so generic that matching on them would
/// suggest topics at random.
const Set<String> _topicStopwords = {
  'what',
  'how',
  'why',
  'when',
  'where',
  'which',
  'who',
  'is',
  'are',
  'was',
  'were',
  'am',
  'be',
  'been',
  'do',
  'does',
  'did',
  'i',
  'you',
  'your',
  'me',
  'my',
  'we',
  'us',
  'it',
  'its',
  'this',
  'that',
  'these',
  'those',
  'there',
  'here',
  'a',
  'an',
  'the',
  'to',
  'for',
  'of',
  'in',
  'on',
  'at',
  'by',
  'with',
  'without',
  'from',
  'into',
  'and',
  'or',
  'if',
  'can',
  'could',
  'should',
  'would',
  'will',
  'shall',
  'may',
  'might',
  'must',
  'need',
  'needs',
  'want',
  'use',
  'used',
  'using',
  'work',
  'works',
  'working',
  'set',
  'setup',
  'get',
  'gets',
  'got',
  'make',
  'making',
  'configure',
  'configuring',
  'config',
  'tell',
  'show',
  'see',
  'look',
  'about',
  'up',
  'out',
  'off',
  'many',
  'much',
  'right',
  'best',
  'good',
  'instead',
  'also',
  'just',
};

final RegExp _tokenSeparators = RegExp(r'[^a-z0-9+#]+');

/// The content words of [t]. Lowercased first: the token pattern only
/// accepts a-z, so an unlowercased 'VLSM' or 'OSPF' would be shredded
/// into separator characters and the topic would lose its best word.
Set<String> _contentTokens(String t) {
  final out = <String>{};
  for (final w in t.toLowerCase().split(_tokenSeparators)) {
    if (w.length < 2 || _topicStopwords.contains(w)) continue;
    out.add(w);
  }
  return out;
}

/// A tolerant stem: plurals and -ing, so 'switches' meets 'switch' and
/// 'pinging' meets 'ping'. Deliberately crude - it only has to decide
/// whether two words are about the same thing, not parse English.
String _topicStem(String w) {
  for (final suffix in const ['ing', 'ies', 'es', 's']) {
    if (w.length > suffix.length + 2 && w.endsWith(suffix)) {
      return w.substring(0, w.length - suffix.length);
    }
  }
  return w;
}

bool _tokensMeet(String a, String b) {
  final sa = _topicStem(a);
  final sb = _topicStem(b);
  if (sa == sb) return true;
  // Short technical words ('nat', 'stp', 'acl') must match exactly - a
  // prefix rule on three letters would tie unrelated acronyms together.
  // Longer words may share a stem ('switch' / 'switchport').
  if (sa.length >= 4 &&
      sb.length >= 4 &&
      (sa.startsWith(sb) || sb.startsWith(sa))) {
    return true;
  }
  return false;
}

/// How near a catalog topic sits to what the user asked: the share of
/// the SMALLER side's content words the two have in common. At least one
/// shared word is required, so an unrelated question (an email campaign,
/// say) matches nothing at all, and the 0.3 floor keeps a single stray
/// word from dragging a topic in.
double _topicScore(Set<String> asked, String topicText) {
  final topicTokens = _contentTokens(topicText);
  if (topicTokens.isEmpty || asked.isEmpty) return 0;
  var shared = 0;
  for (final w in topicTokens) {
    if (asked.any((a) => _tokensMeet(a, w))) shared++;
  }
  if (shared == 0) return 0;
  final smaller = asked.length < topicTokens.length
      ? asked.length
      : topicTokens.length;
  return shared / smaller;
}

/// Up to 3 catalog topics nearest to [t], best first; ties keep catalog
/// order so the offer is stable for the same question.
List<({String topic, String sample})> _nearTopics(String t) {
  final asked = _contentTokens(t);
  if (asked.isEmpty) return const [];
  final scored = <(int, double)>[];
  for (var i = 0; i < _topicCatalog.length; i++) {
    final entry = _topicCatalog[i];
    final score = _topicScore(asked, '${entry.topic} ${entry.sample}');
    if (score >= 0.3) scored.add((i, score));
  }
  scored.sort((a, b) {
    final byScore = b.$2.compareTo(a.$2);
    return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
  });
  return [for (final (i, _) in scored.take(3)) _topicCatalog[i]];
}

final RegExp _openWhLead = RegExp(r'^(what|why|how|which|where|who)\b');

final RegExp _openArabicLead = RegExp(r'^(ما|ماذا|كيف|لماذا|هل|أين|من)');

/// A real question the offline material did not match. Deliberately
/// narrow: a two-word opener belongs to the vague path, and a stated
/// device count belongs to the planner.
///
/// The old version also refused when the text named routers, switches,
/// PCs, servers, a lab or a plan - so a technology question that happened
/// to name a device met a plan dump or the vague reply instead of an
/// honest gap. The advisor ([AdvisorService]) is consulted BEFORE this,
/// so an advice question has already had its expert answer; a question
/// about the plan itself still gets the plan answer below.
bool _openQuestion(String t, int wordCount, {bool hasPlan = false}) {
  if (wordCount < 3) return false;
  final shaped =
      t.endsWith('?') ||
      t.endsWith('؟') ||
      _openWhLead.hasMatch(t) ||
      _openArabicLead.hasMatch(t);
  if (!shaped) return false;
  if (_deviceCount.hasMatch(t)) return false;
  // A NON-help question with a plan on the table is answered by the build
  // reply that describes that plan - the standing behaviour, kept
  // deliberately: it is the only answer that uses the lab's real names.
  // (Help-shaped asks never reach here; the help branch runs first.)
  if (hasPlan) return false;
  return true;
}

/// Words that point at the lab already on the table. A message carrying none
/// of them - "can you make coffee?", "do you sleep?", "sing me a song" - is
/// not a request to describe the standing plan, and echoing the lab back was
/// how noise became an invented build.
final RegExp _planReference = RegExp(
  r'\b(?:it|its|this|that|these|those|'
  r'the\s+(?:lab|plan|network|topology|design|file|pkt|project)|'
  r'my\s+(?:lab|plan|network|project)|'
  r'build|rebuild|show|display|export|save|undo|redo|'
  r'change|update|edit|remove|delete|add)\b',
);

/// A statement that something is broken. It must reach troubleshooting (or an
/// honest nearest-ground answer), never the "here is your lab" description:
/// "my network is not working" is a fault report, not a build request.
final RegExp _faultSymptom = RegExp(
  r"\b(?:not|isn'?t|isnt|no|never)\s+"
  r'(?:work(?:ing|in)?|connect(?:ing|ed)?|up|reachable|ping(?:ing)?|respond(?:ing)?)\b|'
  r'\b(?:down|dead|broken|broke|fails?|failing|stuck|slow|timeout|timed out|'
  r'keeps? (?:reboot|restart|drop|cras)\w*|flapp\w*)\b',
  caseSensitive: false,
);

const List<String> _vagueQuestions = [
  'How many routers, switches, PCs and servers do you want?',
  'Should routing be static or OSPF?',
  'Do you need security (port security, an ACL, or a VPN)?',
];

/// Devices named in the plural, for the question a countless brief gets.
const List<String> _pluralDevices = [
  'routers',
  'switches',
  'pcs',
  'servers',
  'laptops',
  'phones',
  'access points',
  'firewalls',
  'tablets',
  'printers',
  'hubs',
];

List<String> _pluralDeviceKinds(String t) => [
  for (final kind in _pluralDevices)
    if (RegExp('\\b${RegExp.escape(kind)}\\b').hasMatch(t)) kind,
];

/// A quantity word with no number behind it.
final RegExp _vagueQuantity = RegExp(
  r'\b(?:a\s+few|few|some|several|a\s+couple\s+of|couple\s+of|'
  r'a\s+bunch\s+of|bunch\s+of|lots\s+of|a\s+lot\s+of|plenty\s+of|'
  r'a\s+handful\s+of|a\s+number\s+of|various|certain|many|loads\s+of|'
  r'tons\s+of|some\s+more|a\s+little)\b',
);

/// True for a brief that names devices with a quantity word and no number:
/// "a few routers and a couple of switches". False for a question, a fault
/// report, a change to the standing plan or anything with a digit in it -
/// those all carry information that a request for counts would bury.
bool _vagueDeviceCount(String t) {
  if (t.isEmpty || t.contains(RegExp(r'\d'))) return false;
  if (!_vagueQuantity.hasMatch(t)) return false;
  if (_pluralDeviceKinds(t).isEmpty) return false;
  if (t.contains('?') || _whWord.hasMatch(t) || _howtoShaped(t)) return false;
  if (FaultReport.isReport(t)) return false;
  if (_isChange(t)) return false;
  final shaped = NetworkIntent.classifyBrief(t);
  return shaped != 'change' && shaped != 'addition';
}
