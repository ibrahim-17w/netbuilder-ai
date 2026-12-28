import 'arabic_knowledge_renderer.dart';
import 'counted_addition.dart';

/// Short, context-dependent utterances must not be interpreted as stand-alone
/// topology specifications. Only handle narrowly recognized turns here.
abstract final class ChatTurnContinuity {
  static final _countedEdit = RegExp(
    r'^(?:i meant for the (?:previous|current) network[, :]*)?\s*(ad|add)\s+(\d+)\s+(pcs?|computers?|switch(?:es)?|routers?|servers?)\s*[.!?]?$',
    caseSensitive: false,
  );

  static final _groupDelimiter = RegExp(
    r'\s+and\s+|\s*[;؛\n]\s*|\s+و(?=أضف|اضف|ضيف|\d|[٠-٩۰-۹])',
    caseSensitive: false,
  );

  /// A later clause that edits a device by name, in a form the typed edit
  /// flow reads: "change only SRV9 to DNS", "remove SW3", "rename R1 to
  /// Edge1".
  ///
  /// Such a turn starts like a grouped addition, but it is a mixed edit. The
  /// grouped-addition review can only refuse it outright; the general edit
  /// flow checks the named device and reports what is wrong ("No device named
  /// SRV9"), or applies every clause.
  ///
  /// Other edits ("enable OSPF", "set the SSID", "connect it to SW1") stay
  /// on the grouped path on purpose. The general flow reads those poorly: it
  /// can drop the clause or rebuild the inventory around it. The review's
  /// refusal, which asks for separate turns, is the honest answer there.
  ///
  /// `\b` cannot follow an Arabic word (it only sees ASCII word characters),
  /// so that alternative is framed by "not a letter of either language".
  static final _namedDeviceEdit = RegExp(
    r'^(?:change|rename|remove|delete)\b[^,;\n.!?]*\b[A-Za-z]+[-_]?\d+\b'
    r'|^و?(?:غيّر|غير|احذف|ازل|أزل|سمّ|سمي)(?![A-Za-z0-9_\u0600-\u06FF])'
    r'[^,؛\n.!?]*\b[A-Za-z]+[-_]?\d+\b',
    caseSensitive: false,
    unicode: true,
  );

  static bool _editsNamedDevice(String text) => text
      .trim()
      .split(_groupDelimiter)
      .skip(1)
      .any((clause) => _namedDeviceEdit.hasMatch(clause.trim()));

  /// True for "add 2 PCs and 1 server" style turns: every clause adds
  /// devices, or names something the review must ask about. A turn that
  /// also edits a named device is not one of these.
  static bool isGroupedAddition(String text) {
    final t = text.trim();
    if (t.endsWith('?') || t.endsWith('؟')) return false;
    if (_editsNamedDevice(t)) return false;
    return RegExp(
          r'^(?:(?:please|لو سمحت|من فضلك)\s+)?(?:add|ad|أضف|اضف|ضيف|زود)\s+',
          caseSensitive: false,
        ).hasMatch(t) &&
        _groupDelimiter.hasMatch(t);
  }

  /// Only preview a complete batch. Qualified targets must not disappear.
  static String? canonicalGroup(String text) {
    if (!isGroupedAddition(text)) return null;
    final parts = text.trim().split(_groupDelimiter);
    if (parts.length < 2 || parts.length > 5) return null;
    final canonical = <String>[];
    final seen = <String>{};
    for (var i = 0; i < parts.length; i++) {
      final raw = parts[i].trim();
      final line =
          CountedAddition.canonical(raw, '', '') ??
          (i == 0 ? null : CountedAddition.canonical('add $raw', '', ''));
      if (line == null || !seen.add(line.split(' ').last)) return null;
      canonical.add(line);
    }
    return canonical.join(' and ');
  }

  static String editText(
    String raw, {
    required bool hasPlan,
    String previousQuestion = '',
    String previousAnswer = '',
  }) {
    if (!hasPlan) return raw;
    final additive = CountedAddition.canonical(
      raw,
      previousQuestion,
      previousAnswer,
    );
    if (additive != null) return additive;
    final m = _countedEdit.firstMatch(raw.trim());
    if (m == null) return raw;
    return 'add ${m[2]} ${m[3]}';
  }

  static String normalizeCorrection(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064b-\u0652\u0640]'), '')
      .replaceFirst(RegExp(r'[?.!؟]+$'), '')
      .trim();

  static bool startsCorrection(String text) => const {
    'not what i meant',
    'هذا ليس ما قصدت',
    'مو هيك قصدي',
    'مش هيك قصدي',
  }.contains(normalizeCorrection(text));

  static bool cancelsCorrection(String text) => const {
    'cancel',
    'never mind',
    'إلغاء',
    'الغاء',
    'لا إلغاء',
    'لا الغاء',
    'ألغ',
    'الغي',
    'انس الموضوع',
    'انسى',
  }.contains(normalizeCorrection(text).replaceAll(RegExp(r'[،,]'), '').trim());

  static bool repeatInArabic(String text) {
    final t = text.trim().toLowerCase().replaceAll(RegExp(r'[.!?]+$'), '');
    return CountedAddition.arabicRepeat(text) ||
        RegExp(
          r'^(?:(?:please )?(?:repeat|say|explain|translate)(?: (?:it|that|this|the (?:answer|explanation)))? in arabic|in arabic(?: please)?)$',
        ).hasMatch(t);
  }

  static ({int users, int aps})? accessPointAdvice(
    String question,
    String answer,
  ) {
    if (!RegExp(
      r'\b(?:access points?|aps?|wi-?fi|wireless)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      return null;
    }
    final users = RegExp(
      r'\b(\d+)\s+(?:users?|employees?|people)\b',
      caseSensitive: false,
    ).firstMatch(question);
    final aps = RegExp(
      r'\bplan for (\d+) (?:wired )?access points?\b',
      caseSensitive: false,
    ).firstMatch(answer);
    if (users == null || aps == null) return null;
    return (users: int.parse(users[1]!), aps: int.parse(aps[1]!));
  }

  static bool buildFromAdvice(String text) => RegExp(
    r'^(?:(?:ok|okay)[, ]+)?build (?:me )?(?:the|this|that) network(?: then)?[.!]?$',
    caseSensitive: false,
  ).hasMatch(text.trim());

  static bool showWifiRequirements(String text) => RegExp(
    r'^(?:show (?:wi-?fi |wireless |lab )?requirements|عرض متطلبات الشبكة)[.!؟?]?$',
    caseSensitive: false,
  ).hasMatch(text.trim());

  /// Explicit scoped changes only, never infer four independent quantities.
  static Map<String, int>? wifiRequirementsEdit(String text) {
    final normalized = text.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return (c - (c >= 0x6f0 ? 0x6f0 : 0x660)).toString();
    });
    final command = RegExp(
      r'^(?:set (?:wi-?fi |wireless |lab )?requirements|تعديل متطلبات الشبكة)\s*:\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(normalized.trim());
    if (command == null) return null;
    final values = <String, int>{};
    for (final clause in command[1]!.split(RegExp(r'\s*[,،;؛]\s*'))) {
      final match = RegExp(
        r'^(users|people|wired pcs|wireless clients|access points|aps|مستخدمون|أجهزة سلكية|أجهزة لاسلكية|نقاط وصول)\s*=\s*(\d{1,4})$',
        caseSensitive: false,
      ).firstMatch(clause);
      if (match == null) return {};
      final slot = switch (match[1]!.toLowerCase()) {
        'users' || 'people' || 'مستخدمون' => 'wifiUsers',
        'wired pcs' || 'أجهزة سلكية' => 'wifiWired',
        'wireless clients' || 'أجهزة لاسلكية' => 'wifiClients',
        _ => 'wifiAccessPoints',
      };
      if (values.containsKey(slot)) return {};
      values[slot] = int.parse(match[2]!);
    }
    return values;
  }

  static String? reply(
    String text, {
    required String previousQuestion,
    required String previousAnswer,
    required int routers,
    required bool hasPlan,
  }) {
    final t = text.trim().toLowerCase().replaceAll(RegExp(r'[.!?]+$'), '');
    if (hasPlan) {
      final question = CountedAddition.clarification(text);
      if (question != null) return question;
    }
    if (repeatInArabic(text)) {
      final original = previousAnswer.trim();
      if (original.isEmpty) {
        return 'لا يوجد رد سابق لترجمته. لم يتغير مخطط الشبكة.';
      }
      if (!RegExp(r'[A-Za-z]').hasMatch(original) &&
          CountedAddition.usesArabic(original)) {
        return original;
      }
      final estimate = accessPointAdvice(previousQuestion, original);
      String? faithful;
      if (estimate != null &&
          RegExp(
            r'^plan for \d+ wired access points? as a starting estimate\. verify coverage and peak traffic on site; user count alone is not enough\.$',
            caseSensitive: false,
          ).hasMatch(original)) {
        faithful =
            'خطّط لاستخدام ${estimate.aps} نقطة وصول سلكية كتقدير أولي. تحقّق من التغطية والازدحام وقت الذروة في الموقع؛ عدد المستخدمين وحده لا يكفي.';
      }
      if (faithful != null) return faithful;
      // Do not regenerate or silently drop addresses, model names, CLI, or
      // values. An arbitrary answer cannot be faithfully translated offline.
      final knownIpPrimer = RegExp(
        r"^(?:what(?: is|'s)|define|explain) (?:an? |the )?(?:ip|ipv4)(?: address)?[?.!]*$",
        caseSensitive: false,
      ).hasMatch(previousQuestion.trim());
      final local = knownIpPrimer
          ? 'عنوان IP يعرّف واجهةً على الشبكة. معلومة إضافية: يستخدم IPv4 عناوين من ٣٢ بت، بينما يستخدم IPv6 عناوين من ١٢٨ بت.'
          : previousQuestion.isEmpty
          ? null
          : ArabicKnowledgeRenderer.renderFor(rawText: previousQuestion);
      return [
        if (local != null) 'شرح عربي إضافي، وليس ترجمة حرفية:\n$local',
        'لا تتوفر ترجمة محلية كاملة لهذا الرد. لم أغيّر مخطط الشبكة.',
        '**الرد السابق كما هو:**',
        original,
      ].join('\n\n');
    }
    if (RegExp(
          r'\bcorresponding\s+(?:pcs?|computers?)\s+and\s+servers?\b',
        ).hasMatch(t) &&
        RegExp(r'^(?:please )?(?:add|build)\b').hasMatch(t)) {
      return 'How many PCs and servers should I add? Their counts do not follow from the router or switch count. Please repeat the full edit with all four counts; the plan has not changed.';
    }
    if (hasPlan &&
        routers == 1 &&
        RegExp(r'^(?:use|enable) ospf(?: for routing)?$').hasMatch(t)) {
      return 'The plan has one router. It can run OSPF but has no router neighbor to exchange routes with. Add a second connected router first if you want to test route exchange. The plan has not changed.';
    }
    final apEstimate = RegExp(
      r'\bplan for (\d+) (?:wired )?access points?\b',
      caseSensitive: false,
    ).firstMatch(previousAnswer);
    if (t ==
            previousQuestion.trim().toLowerCase().replaceAll(
              RegExp(r'[.!?]+$'),
              '',
            ) &&
        RegExp(
          r'^how many access points do i need for \d+ users$',
        ).hasMatch(t) &&
        apEstimate != null) {
      return 'Plan for ${apEstimate[1]} wired access points as a starting estimate. Verify coverage and peak traffic on site; user count alone is not enough.';
    }
    if (!hasPlan &&
        RegExp(
          r'^(?:(?:ok|okay)[, ]+)?build (?:me )?(?:the|this|that) network(?: then)?$',
        ).hasMatch(t)) {
      final count = RegExp(
        r'\b(\d+)\s+(?:users?|employees?|people)\b',
        caseSensitive: false,
      ).firstMatch(previousQuestion);
      final aps = RegExp(
        r'\bplan for (\d+) (?:wired )?access points?\b',
        caseSensitive: false,
      ).firstMatch(previousAnswer);
      if (count != null && aps != null) {
        return 'The estimate for ${count[1]} users was ${aps[1]} access points, subject to a coverage survey. How many wired PCs and wireless clients should the lab actually contain? Specify those counts with the access points before building; no default lab was created.';
      }
    }
    return null;
  }
}
