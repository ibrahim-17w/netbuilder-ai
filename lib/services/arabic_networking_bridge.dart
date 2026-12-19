import 'dialogue_followup.dart';

/// Deterministic Arabic -> canonical networking-token bridge.
///
/// Preserves all original Arabic text, English technical terms, IP addresses,
/// CIDRs, and interface names while appending canonical English tokens so
/// [DialogueFollowup], [FaultReport], [NetworkingIntellect], [AdvisorService],
/// and [KnowledgeIndex] can understand Arabic and mixed Arabic/English turns
/// offline with zero model latency.
class ArabicNetworkingBridge {
  const ArabicNetworkingBridge._();

  static final RegExp _arabicScript = RegExp(r'[\u0621-\u064a]');

  static bool hasArabic(String text) => _arabicScript.hasMatch(text);

  static const Map<String, String> _arabicDigits = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };

  static const List<(String phrase, String canonical)> _phraseMap = [
    ('ماكو اتصال', 'cannot connect'),
    ('ماكو ping', 'cannot ping'),
    ('ماكو بنگ', 'cannot ping'),
    ('شنو الفرق بين', 'difference between'),
    ('شنو', 'what is'),
    ('ما دا يشتغل', 'not working'),
    // Question & comparison frames
    ('ما هو الفرق بين', 'difference between'),
    ('ما الفرق بين', 'difference between'),
    ('الفرق بين', 'difference between'),
    ('كيف أخطط', 'how to plan design'),
    ('كيف اخطط', 'how to plan design'),
    ('كيف أوثق', 'how to document'),
    ('كيف اوثق', 'how to document'),
    ('توثيق الشبكة', 'network documentation'),
    ('تفاصيل أكثر', 'more detail'),
    ('تفاصيل اكثر', 'more detail'),
    ('اشرح أكثر', 'more detail'),
    ('اشرح اكثر', 'more detail'),
    ('اعطني الأوامر', 'give me the commands'),
    ('أعطني الأوامر', 'give me the commands'),
    ('اعطني الاوامر', 'give me the commands'),
    ('كيف أتحقق', 'how do i verify'),
    ('كيف اتحقق', 'how do i verify'),
    ('كيف أتأكد', 'how do i verify'),
    ('كيف اتاكد', 'how do i verify'),
    ('نفس المشكلة', 'still not working'),
    ('ما زال لا يعمل', 'still not working'),
    ('مازال لا يعمل', 'still not working'),
    ('لسه مش شغال', 'still not working'),
    ('لسا مش شغال', 'still not working'),
    ('وماذا عن', 'what about'),
    ('وبالنسبة ل', 'what about'),
    ('ماذا عن', 'what about'),

    // Fault symptoms
    ('لا يمكنه الوصول', 'cannot ping unreachable'),
    ('انقطع الاتصال', 'no connectivity'),
    ('مفيش نت', 'no connectivity'),
    ('ما في نت', 'no connectivity'),
    ('مافي نت', 'no connectivity'),
    ('لا يوجد نت', 'no connectivity'),
    ('لا يوجد انترنت', 'no connectivity'),
    ('لا يوجد إنترنت', 'no connectivity'),
    ('لا يعمل', 'not working'),
    ('لا تعمل', 'not working'),
    ('مش شغال', 'not working'),
    ('مش شغالة', 'not working'),
    ('ما يشتغل', 'not working'),
    ('ما تشتغل', 'not working'),
    ('لا يبنق', 'cannot ping'),
    ('ما يبنق', 'cannot ping'),
    ('ما في بينغ', 'cannot ping'),
    ('مافي بينغ', 'cannot ping'),
    ('ما في بنق', 'cannot ping'),
    ('مافي بنق', 'cannot ping'),
    ('ما في ping', 'cannot ping'),
    ('مافي ping', 'cannot ping'),
    ('ما فيه ping', 'cannot ping'),
    ('ما يعطي اي بي', 'no ip dhcp not working'),
    ('ما يعطي آي بي', 'no ip dhcp not working'),
    ('ما يعطي ip', 'no ip dhcp not working'),
    ('آخد config', 'show running config'),
    ('اخذ config', 'show running config'),
    ('config للراوتر', 'show running config router'),
    ('اعدادات الراوتر', 'show running config router'),
    ('ما يوصل', 'unreachable'),
    ('لا يصل', 'unreachable'),
    ('فشل البينج', 'cannot ping'),
    ('فشل البنق', 'cannot ping'),
    ('لمبة برتقالية', 'amber link stp'),
    ('ضوء برتقالي', 'amber link stp'),
    ('برتقالية', 'amber link stp'),
    ('برتقالي', 'amber link stp'),
    ('تقطيع في المكالمات', 'qos jitter voip'),
    ('المواقع ما تفتح', 'dns cannot open websites'),
    ('ابنج', 'ping'),
    ('الاي بي', 'ip'),
    ('ما يطلع جيران', 'ospf neighbor down'),
    ('جيران', 'neighbors'),
    ('ترنك', 'trunk'),
    ('راوتنج', 'routing'),
    ('فيلانات', 'vlans'),
    ('مثلث أحمر', 'link down'),
    ('مثلث احمر', 'link down'),
    ('لا يحصل على عنوان', 'no ip dhcp not working'),
    ('ما ياخذ اي بي', 'no ip dhcp not working'),
    ('ما يأخذ آي بي', 'no ip dhcp not working'),
    ('تعارض اي بي', 'duplicate ip'),
    ('تعارض آي بي', 'duplicate ip'),
    ('تعارض العناوين', 'duplicate ip'),
    ('بطء الشبكة', 'slow network'),
    ('بنج عالي', 'high latency'),
    ('تأخير', 'latency'),
    ('لاق', 'latency jitter'),
    ('فصل النت', 'no connectivity'),
    ('النت فاصل', 'no connectivity'),
    ('ما يشبك', 'cannot connect'),
    ('ما يتصل', 'cannot connect'),
    ('مو شغال', 'not working'),
    ('خربان', 'not working'),
    ('يفصل', 'flapping'),
    ('تقطع', 'flapping'),
    ('مسدود', 'blocked'),
    ('محجوب', 'blocked'),
    ('الخط كله احمر', 'link down red'),
    ('الخط احمر', 'link down red'),
    ('اللمبة الحمراء', 'link down red'),
    ('ما يحصل على عنوان', 'no ip dhcp not working'),
    ('ما يحصل على اي بي', 'no ip dhcp not working'),
    ('ما يحصل على IP', 'no ip dhcp not working'),
    ('مافي اتصال', 'no connectivity'),
    ('ما في اتصال', 'no connectivity'),
    ('مافي انترنت', 'no connectivity'),
    ('ما في انترنت', 'no connectivity'),
    ('يفصل كل شوي', 'keeps disconnecting'),
    ('يفصل كثير', 'keeps disconnecting'),
    ('ما يوزع عناوين', 'dhcp not working'),
    ('ما يوزع IP', 'dhcp not working'),
    ('ما اقدر اشبك', 'cannot connect'),
    ('كيف اغير الـ IP', 'how to change ip'),
    ('كيف اغير ال IP', 'how to change ip'),
    ('ابغى احمي', 'security harden'),
    ('شلون', 'how'),
    ('ازاي', 'how'),
    ('إزاي', 'how'),
    ('كيف اسوي', 'how to configure'),
    ('كيف أعمل', 'how to configure'),
    ('كم عنوان صالح', 'how many usable hosts'),
    ('كم عنوان متاح', 'how many usable hosts'),
    ('كم عنوان', 'how many hosts'),
    ('كم مضيف', 'how many hosts'),
    ('عدد العناوين', 'how many usable hosts'),
    ('عنوان صالح', 'usable hosts'),
    ('تدقيق', 'audit'),

    // Core networking concepts & hardware
    ('بورت سكيورتي', 'port security'),
    ('كروس اوفر', 'crossover'),
    ('كروس أوفر', 'crossover'),
    ('في لان', 'vlan'),
    ('سبنتنج', 'subnetting'),
    ('سبنت', 'subnet'),
    ('او اس بي اف', 'ospf'),
    ('أو إس بي إف', 'ospf'),
    ('اي اي جي ار بي', 'eigrp'),
    ('بي جي بي', 'bgp'),
    ('اي سي ال', 'acl'),
    ('اس اس اتش', 'ssh'),
    ('اس تي بي', 'stp'),
    ('ايثر تشانل', 'etherchannel'),
    ('دي ان اس', 'dns'),
    ('واير جارد', 'wireguard'),
    ('وايرشارك', 'wireshark'),
    ('اي بيرف', 'iperf3'),
    ('سيسلوج', 'syslog'),
    ('فايروول', 'firewall'),
    ('جدار ناري', 'firewall'),
    ('شبكة افتراضية', 'vlan'),
    ('بوابة افتراضية', 'default gateway'),
    ('قناع الشبكة', 'subnet mask'),
    ('تقسيم الشبكة', 'subnetting'),
    ('ترجمة العناوين', 'nat'),
    ('توزيع عناوين', 'dhcp'),
    ('واي فاي', 'wifi wireless'),
    ('آي بي', 'ip'),
    ('اي بي', 'ip'),
    ('دي اتش سي بي', 'dhcp'),

    // Single words / stems
    ('أجهزة كمبيوتر', 'pcs'),
    ('كمبيوتر', 'pc'),
    ('حاسوب', 'pc'),
    ('أجهزة', 'pcs'),
    ('طابعة', 'printer'),
    ('هاتف', 'phone'),
    ('راوترات', 'routers'),
    ('راوتر', 'router'),
    ('موجه', 'router'),
    ('سويتشات', 'switches'),
    ('سويتش', 'switch'),
    ('مبدل', 'switch'),
    ('مودم', 'modem'),
    ('فيلان', 'vlan'),
    ('نات', 'nat'),
    ('بات', 'pat'),
    ('فيلان', 'vlan'),
    ('ترانك', 'trunk'),
    ('توجيه', 'routing'),
    ('لاسلكي', 'wireless'),
    ('كابل', 'cable'),
    ('منفذ', 'port'),
    ('بورت', 'port'),
    ('سيرفر', 'server'),
    ('خادم', 'server'),
    ('بينج', 'ping'),
    ('بنق', 'ping'),
    ('تعارض', 'duplicate'),
    ('بطيء', 'slow'),
    ('بطيئة', 'slow'),
    ('ثقيل', 'slow'),
    ('تقطيع', 'flapping'),
    ('يقطع', 'flapping'),
    ('واقع', 'down'),
    ('مفصول', 'disconnected'),
    ('انقطاع', 'outage'),
    ('مستشفى', 'hospital'),
    ('مدرسة', 'school'),
    ('مكتب', 'office'),
    ('شركة', 'company'),
    ('فرع', 'branch'),
    ('أمان', 'security'),
    ('امان', 'security'),
    ('حماية', 'security'),
    ('توثيق', 'documentation'),
    ('شبكات', 'networks'),
    ('شبكة', 'network'),
    ('لماذا', 'why'),
    ('ليه', 'why'),
    ('ليش', 'why'),
    ('الأوامر', 'commands'),
    ('الاوامر', 'commands'),
    ('أوامر', 'commands'),
    ('اوامر', 'commands'),
    ('كوماند', 'commands'),
    ('تحقق', 'verify'),
    ('فحص', 'verify'),
    ('أقصر', 'shorter'),
    ('اقصر', 'shorter'),
    ('اختصر', 'shorter'),
    ('باختصار', 'shorter'),
    ('أبسط', 'simpler'),
    ('ابسط', 'simpler'),
    ('ببساطة', 'simpler'),
  ];

  static String _normalizeDigits(String text) {
    final sb = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      sb.write(_arabicDigits[ch] ?? ch);
    }
    return sb.toString();
  }

  /// Spelled-out and dual counts become digits the planner can read:
  /// خمسة -> 5, خمسة عشر -> 15, راوترين -> 2 routers. Without this the
  /// pipeline's canonical text quietly downgraded every dual to one device
  /// and dropped spelled counts entirely, while the raw-text planner (which
  /// has its own Arabic lexicon) read them right - the two views disagreed.
  ///
  /// Matching is on folded whole tokens (hamza/ة/tatweel/diacritics folded,
  /// و/ف conjunction and ال article peeled only for the lookup), compounds
  /// (ones + عشر, ones + tens) fold before single tokens, and a bare spelled
  /// number converts only before an indefinite countable noun - fractions
  /// (ثلاثة أرباع), partitives (عشر العناوين) and frequencies (ثلاث مرات)
  /// are not counts of anything. Lexical lookalikes (الاثنين Monday,
  /// الست the lady, وست West) are excepted on the original token. Definite
  /// duals (بين الراوترين) convert too: in a brief they are inventory, and
  /// fault reports reach their playbooks before any device-count gate, so
  /// the QA impact is limited to definition-style questions (accepted,
  /// pinned by the golden fault case).
  static String _expandArabicCounts(String text) {
    if (!hasArabic(text)) return text;
    // Tokenize keeping the separators: Dart's split drops capture groups,
    // so the whitespace runs are reinserted here by offset instead.
    final parts = <String>[];
    var scanFrom = 0;
    for (final sep in RegExp(r'\s+').allMatches(text)) {
      parts.add(text.substring(scanFrom, sep.start));
      parts.add(sep.group(0)!);
      scanFrom = sep.end;
    }
    parts.add(text.substring(scanFrom));
    final units =
        <
          int,
          ({
            String lead,
            String tail,
            String conj,
            String foldedCore,
            String foldedBody,
            bool definite,
            bool exception,
          })
        >{};
    for (var i = 0; i < parts.length; i += 2) {
      final token = parts[i];
      if (token.isEmpty) continue;
      var start = 0;
      while (start < token.length && '([{"\'«'.contains(token[start])) {
        start++;
      }
      var end = token.length;
      while (end > start && '،.؟?!:؛,)]}"\'»'.contains(token[end - 1])) {
        end--;
      }
      final lead = token.substring(0, start);
      final tail = token.substring(end);
      var core = token.substring(start, end);
      final foldedCore = _foldArabic(core);
      var conj = '';
      if (core.length > 1 && (core.startsWith('و') || core.startsWith('ف'))) {
        conj = core[0];
        core = core.substring(1);
      }
      var definite = false;
      if (core.startsWith('ال') && core.length > 2) {
        definite = true;
        core = core.substring(2);
      }
      units[i] = (
        lead: lead,
        tail: tail,
        conj: conj,
        foldedCore: foldedCore,
        foldedBody: _foldArabic(core),
        definite: definite,
        exception: _countExceptions.contains(foldedCore),
      );
    }
    int? nextToken(int idx) {
      var j = idx + 2;
      while (j < parts.length) {
        if (units.containsKey(j)) return j;
        j += 2;
      }
      return null;
    }

    final replaced = <int, String>{};
    var skipBeforeOrAt = -1;
    for (final idx in units.keys) {
      if (idx <= skipBeforeOrAt) continue;
      final u = units[idx]!;
      if (u.exception) continue;
      final conjPrefix = u.conj.isEmpty ? '' : '${u.conj} ';
      final nxt = nextToken(idx);
      final nextUnit = nxt == null ? null : units[nxt];
      // Compounds first: ones + عشر (teens) or ones + tens.
      final ones = _compoundOnes[u.foldedBody] ?? _compoundOnes[u.foldedCore];
      if (ones != null && nextUnit != null && nxt != null) {
        final tens = _tens[nextUnit.foldedBody] ?? _tens[nextUnit.foldedCore];
        if (tens != null) {
          replaced[idx] = '${u.lead}$conjPrefix${ones + tens}${u.tail}';
          replaced[nxt] = '';
          skipBeforeOrAt = nxt;
          continue;
        }
        if (nextUnit.foldedBody == 'عشر' && ones <= 9) {
          replaced[idx] = '${u.lead}$conjPrefix${ones + 10}${u.tail}';
          replaced[nxt] = '';
          skipBeforeOrAt = nxt;
          continue;
        }
      }
      // Duals carry their own kind; a following توجيه/لاسلكي overrides the
      // generic جهازين -> pcs default (two routing/wireless devices).
      final dualCore = u.foldedBody;
      var dual = _dualNounsFolded[dualCore] ?? _dualNounsFolded[u.foldedCore];
      if (dual != null && dualCore == 'جهازين' && nextUnit != null) {
        final nextCore = nextUnit.foldedBody;
        if (nextCore == 'توجيه') dual = '2 routers';
        if (nextCore == 'لاسلكي' || nextCore == 'لاسلكيين') {
          dual = '2 wireless routers';
        }
      }
      if (dual != null) {
        replaced[idx] = '${u.lead}$conjPrefix$dual${u.tail}';
        continue;
      }
      // Bare spelled numbers: exact folded core first (واحد is its own
      // spelling - stripping its و first would leave the dead key احد),
      // then the stripped body. Either way the countable gate applies.
      final spelled =
          _spelledFolded[u.foldedCore] ?? _spelledFolded[u.foldedBody];
      if (spelled != null &&
          nextUnit != null &&
          !nextUnit.definite &&
          _countableNouns.contains(nextUnit.foldedBody) &&
          !_partitiveNext.contains(nextUnit.foldedBody)) {
        replaced[idx] = '${u.lead}$conjPrefix$spelled${u.tail}';
      }
    }
    for (var i = 0; i < parts.length; i++) {
      final hit = replaced[i];
      if (hit != null) parts[i] = hit;
    }
    return parts.join();
  }

  static String _foldArabic(String s) => s
      .replaceAll('ـ', '')
      .replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');

  /// Whole tokens that must never become counts however they strip:
  /// weekdays and lookalikes (Monday, the lady, West, Sunday).
  static const Set<String> _countExceptions = {
    'الاثنين',
    'الاتنين',
    'الست',
    'السبع',
    'الاحد',
    'وست',
  };

  static const Set<String> _countableNouns = {
    'راوتر',
    'راوترات',
    'سويتش',
    'سويتشات',
    'جهاز',
    'جهازا',
    'اجهزه',
    'كمبيوتر',
    'حاسوب',
    'خادم',
    'سيرفر',
    'هاتف',
    'هواتف',
    'طابعه',
    'فرع',
    'فروع',
    'موقع',
    'مواقع',
    'شبكه',
    'شبكات',
    'مستخدم',
    'مستخدمون',
    'عنوان',
    'عناوين',
    'اشخاص',
    'افراد',
    'router',
    'routers',
    'switch',
    'switches',
    'pc',
    'pcs',
    'server',
    'servers',
    'laptop',
    'laptops',
    'printer',
    'printers',
    'phone',
    'phones',
    'host',
    'hosts',
    'device',
    'devices',
    'site',
    'sites',
    'branch',
    'branches',
    'user',
    'users',
    'address',
    'addresses',
    'building',
    'buildings',
    'floor',
    'floors',
    'office',
    'offices',
    'network',
    'networks',
  };

  /// Following tokens that make a spelled number a fraction/partitive,
  /// not a count: من (of), أرباع (quarters), نصف/ربع (half/quarter).
  static const Set<String> _partitiveNext = {'من', 'ارباع', 'نصف', 'ربع'};

  static const Map<String, String> _dualNouns = {
    'راوترين': '2 routers',
    'سويتشين': '2 switches',
    'جهازين': '2 pcs',
    'هاتفين': '2 phones',
    'هاتفان': '2 phones',
    'طابعتين': '2 printers',
    'جهازان': '2 pcs',
    'كمبيوترين': '2 pcs',
    'سيرفرين': '2 servers',
    'حاسوبين': '2 pcs',
    'فايروولين': '2 firewalls',
    'شبكتين': '2 networks',
    'فرعين': '2 branches',
    'موقعين': '2 sites',
  };

  static final Map<String, String> _dualNounsFolded = {
    for (final e in _dualNouns.entries) _foldArabic(e.key): e.value,
  };

  static const Map<String, String> _spelledNumbers = {
    'واحد': '1',
    'واحدة': '1',
    'اثنان': '2',
    'اثنين': '2',
    'اتنين': '2',
    'تنين': '2',
    'ثلاثة': '3',
    'ثلاث': '3',
    'تلاتة': '3',
    'أربعة': '4',
    'أربع': '4',
    'اربعة': '4',
    'خمسة': '5',
    'خمس': '5',
    'ستة': '6',
    'ست': '6',
    'سبعة': '7',
    'سبع': '7',
    'ثمانية': '8',
    'ثمان': '8',
    'تمانية': '8',
    'تسعة': '9',
    'تسع': '9',
    'عشرة': '10',
    'عشر': '10',
    'عشرين': '20',
    'عشرون': '20',
    'ثلاثين': '30',
    'ثلاثون': '30',
    'أربعين': '40',
    'أربعون': '40',
    'خمسين': '50',
    'خمسون': '50',
    'ستين': '60',
    'ستون': '60',
    'سبعين': '70',
    'سبعون': '70',
    'ثمانين': '80',
    'ثمانون': '80',
    'تسعين': '90',
    'تسعون': '90',
    'مئة': '100',
    'ميه': '100',
    'مية': '100',
    'مئتين': '200',
    'ميتين': '200',
    'ألف': '1000',
    'ألفين': '2000',
  };

  static final Map<String, String> _spelledFolded = {
    for (final e in _spelledNumbers.entries) _foldArabic(e.key): e.value,
  };

  /// Ones usable in compounds (أحد عشر, اثنا عشر, خمسة وعشرين...), folded.
  static const Map<String, int> _compoundOnes = {
    'احد': 1,
    'واحد': 1,
    'اثنا': 2,
    'اثنان': 2,
    'اثنين': 2,
    'اتنين': 2,
    'تنين': 2,
    'ثلاثه': 3,
    'ثلاث': 3,
    'تلاته': 3,
    'اربعه': 4,
    'اربع': 4,
    'خمسه': 5,
    'خمس': 5,
    'سته': 6,
    'ست': 6,
    'سبعه': 7,
    'سبع': 7,
    'ثمانيه': 8,
    'ثمان': 8,
    'تسعه': 9,
    'تسع': 9,
  };

  static final Map<String, int> _tens = {
    for (final e in _spelledFolded.entries)
      if (int.tryParse(e.value) case final v?
          when v >= 20 && v <= 90 && v % 10 == 0)
        e.key: int.parse(e.value),
  };

  /// Appends canonical English networking tokens for any recognized Arabic
  /// phrases while preserving the original text untouched. Idempotent.
  static String bridge(String raw) {
    final normalizedDigits = _expandArabicCounts(_normalizeDigits(raw.trim()));
    if (normalizedDigits.isEmpty || !hasArabic(normalizedDigits)) {
      return normalizedDigits;
    }
    final additions = <String>[];
    final lower = normalizedDigits.toLowerCase();
    for (final (phrase, canonical) in _phraseMap) {
      final matched = _phraseMatches(phrase, normalizedDigits);
      if (!matched) continue;
      final tokens = canonical
          .split(' ')
          .where((token) => token.isNotEmpty)
          .toList();
      // Append the canonical phrase as a UNIT when any of it is missing, so a
      // multi-word form stays contiguous even if one word already appears in
      // the Arabic text: "pc ما في ping" must yield "cannot ping", not a lone
      // "cannot" separated from the "ping" it belongs to.
      final anyMissing = tokens.any(
        (token) => !RegExp('\\b${RegExp.escape(token)}\\b').hasMatch(lower),
      );
      if (!anyMissing) continue;
      for (final token in tokens) {
        if (!additions.contains(token)) additions.add(token);
      }
    }
    if (additions.isEmpty) return normalizedDigits;
    return '$normalizedDigits ${additions.join(' ')}';
  }

  /// Shared phrase test for [bridge] and [bridgeReplace]: short phrases
  /// need a word boundary (so a fragment inside a longer word never fires),
  /// long phrases match as substrings.
  static bool _phraseMatches(String phrase, String text) =>
      phrase.length <= 3 && !phrase.contains(' ')
      ? RegExp(
          '(?:^|[\\s،؟?!.,و])(?:ال)?${RegExp.escape(phrase)}(?:\$|[\\s،؟?!.,])',
        ).hasMatch(text)
      : text.contains(phrase);

  /// Replace-in-place sibling of [bridge]: recognized Arabic phrases are
  /// swapped for their canonical English in situ instead of appended, so a
  /// mixed sentence keeps its word order ("pc ما في ping" reads "pc cannot
  /// ping" contiguously) and no Arabic is left to dilute token-overlap
  /// scoring downstream. The pipeline still keeps the raw original in its
  /// raw/evidence views, so Arabic-aware readers lose nothing.
  static String bridgeReplace(String raw) {
    var result = _expandArabicCounts(_normalizeDigits(raw.trim()));
    if (result.isEmpty || !hasArabic(result)) return result;
    for (final (phrase, canonical) in _phraseMap) {
      if (phrase.length <= 3 && !phrase.contains(' ')) {
        final span = RegExp(
          '(^|[\\s،؟?!.,و])((?:ال)?${RegExp.escape(phrase)})(\$|[\\s،؟?!.,])',
        );
        result = result.replaceAllMapped(span, (m) {
          // A leading و is the conjunction glued to the word; a clean
          // separator keeps the canonical token matchable downstream.
          final prefix = m[1] == 'و' ? ' ' : m[1] ?? '';
          return '$prefix$canonical${m[3] ?? ''}';
        });
      } else if (result.contains(phrase)) {
        result = result.replaceAll(phrase, canonical);
      }
    }
    return result.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static final RegExp _arWhy = RegExp(r'^(?:لماذا|ليه|ليش)[؟?!.\s]*$');
  static final RegExp _arShorter = RegExp(
    r'^(?:أقصر|اقصر|اختصر|باختصار|مختصر)[؟?!.\s]*$',
  );
  static final RegExp _arSimpler = RegExp(
    r'^(?:أبسط|ابسط|ببساطة|اشرح ببساطة)[؟?!.\s]*$',
  );
  static final RegExp _arLonger = RegExp(
    r'^(?:تفاصيل أكثر|تفاصيل اكثر|اشرح أكثر|اشرح اكثر|بالتفصيل|المزيد)[؟?!.\s]*$',
  );
  static final RegExp _arCommands = RegExp(
    r'^(?:اعطني الأوامر|أعطني الأوامر|اعطني الاوامر|الأوامر|الاوامر|أوامر|اوامر)[؟?!.\s]*$',
  );
  static final RegExp _arVerify = RegExp(
    r'^(?:كيف أتحقق|كيف اتحقق|كيف أتأكد|كيف اتاكد|تحقق|فحص)[؟?!.\s]*$',
  );
  static final RegExp _arExample = RegExp(
    r'^(?:مثال|اعطني مثال|أعطني مثال)[؟?!.\s]*$',
  );
  static final RegExp _arRetry = RegExp(
    r'^(?:لسه|لسا|ما زال لا يعمل|مازال لا يعمل|لسه مش شغال|لسا مش شغال|نفس المشكلة|بعده مش شغال)[؟?!.\s]*$',
  );
  static final RegExp _arAspect = RegExp(
    r'^(?:وماذا عن|وبالنسبة لـ?|ماذا عن|عن)\s+(.+?)[؟?!.\s]*$',
  );

  /// Recognizes pure Arabic or mixed follow-up turns for [DialogueFollowup].
  static FollowUp readArabicFollowUp(String raw) {
    final t = raw.trim();
    if (t.isEmpty || !hasArabic(t)) {
      return const FollowUp(FollowUpKind.none);
    }
    if (_arWhy.hasMatch(t)) return const FollowUp(FollowUpKind.why);
    if (_arShorter.hasMatch(t)) return const FollowUp(FollowUpKind.shorter);
    if (_arSimpler.hasMatch(t)) return const FollowUp(FollowUpKind.simpler);
    if (_arLonger.hasMatch(t)) return const FollowUp(FollowUpKind.longer);
    if (_arCommands.hasMatch(t)) return const FollowUp(FollowUpKind.commands);
    if (_arVerify.hasMatch(t)) return const FollowUp(FollowUpKind.verify);
    if (_arExample.hasMatch(t)) return const FollowUp(FollowUpKind.example);
    if (_arRetry.hasMatch(t)) return const FollowUp(FollowUpKind.retry);
    final aspect = _arAspect.firstMatch(t);
    if (aspect != null) {
      final rest = bridge(aspect.group(1)!.trim());
      if (rest.isNotEmpty) {
        return FollowUp(FollowUpKind.aspect, aspect: rest);
      }
    }
    return const FollowUp(FollowUpKind.none);
  }

  static final RegExp _arFaultCue = RegExp(
    r'(?:ماكو اتصال|ماكو ping|ماكو بنگ|ما دا يشتغل|لا يعمل|لا تعمل|مش شغال|مش شغالة|ما يشتغل|ما تشتغل|لا يبنق|ما يبنق|'
    r'لا يمكنه الوصول|انقطع الاتصال|مفيش نت|ما في نت|مافي نت|لا يوجد نت|'
    r'لا يوجد انترنت|لا يوجد إنترنت|بطيء|بطيئة|يقطع|تقطيع|تعارض|لمبة برتقالية|'
    r'مثلث أحمر|مثلث احمر|لا يحصل على عنوان|ما ياخذ اي بي|ما يأخذ آي بي|مفصول|واقع|'
    r'ما يشبك|ما يتصل|مو شغال|خربان|فصل النت|النت فاصل|بنج عالي|يفصل|تقطع|مسدود|محجوب|'
    r'برتقالية|برتقالي|المواقع ما تفتح|ما يطلع جيران)',
  );

  /// True when an Arabic message describes a fault or broken connectivity.
  static bool isArabicFaultReport(String raw) =>
      hasArabic(raw) && _arFaultCue.hasMatch(raw);
}
