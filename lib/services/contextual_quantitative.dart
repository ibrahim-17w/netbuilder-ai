import 'network_tools.dart';

/// Calculations for short read-only follow-through questions. Do not assume
/// that an endpoint rating is the total switch budget.
abstract final class ContextualQuantitative {
  static final _power = RegExp(r'\b(?:poe|power over ethernet)\b');
  static final _total = RegExp(
    r'\bbudget(?:\s+(?:of|is))?\s+(\d{1,4})\s*w(?:atts?)?\b',
  );
  static final _camRating = RegExp(
    r'\b(?:camera|cameras)(?:\s+(?:says?|is|rated|draws?|at|uses?|lists?))*\s+(\d{1,3})\s*w(?:atts?)?\b',
  );
  static final _camCount = RegExp(
    r'\b(\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten)\s+cameras?\b',
  );
  static final _apRating = RegExp(
    r'\b(?:ap|access point)(?:\s+(?:says?|is|rated|draws?|at|uses?|lists?))*\s+(\d{1,3})\s*w(?:atts?)?\b|\b(\d{1,3})\s*w(?:atts?)?\s+(?:ap|access point)\b',
  );
  static final _oneAp = RegExp(
    r'\b(?:an?|one|1)\s+(?:\d{1,3}\s*w(?:atts?)?\s+)?(?:ap|access point)\b',
  );
  static final _addr = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
  static final _prefix = RegExp(r'/([0-9]{1,2})\b');
  static const _numbers = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
  };

  static final _fullCidr = RegExp(
    r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\s*/\s*[0-9]{1,2}\b',
  );
  static final _flexPrefix = RegExp(r'/\s*([0-9]{1,2})\b');
  static final _reservedRange = RegExp(
    r'\b((?:[0-9]{1,3}\.){3}[0-9]{1,3})\s*(?:-|–|—|to|through|إلى|الى)\s*((?:[0-9]{1,3}\.){3}[0-9]{1,3})\b',
  );
  static final _child = RegExp(
    r'\b(\d{1,4}|one|two|three|four|five|six|seven|eight|nine|ten)\s+(?:equal\s+)?(?:/\s*\d{1,2}\s+)?(?:vlans?|subnets?|blocks?)\b|'
    r'(?:^|\s)(شبكتين|كتلتين|ثلاث شبكات|أربع شبكات|اربع شبكات)(?=\s|$)',
  );

  /// Only explicit address/reservation arithmetic and route comparisons.
  /// Real routes are neither queried nor changed by this calculator.
  static String? planningAnswer(String raw, {bool arabic = false}) {
    final firstSlash = raw.indexOf('/');
    if (firstSlash < 0 ||
        raw.indexOf('/', firstSlash + 1) < 0 ||
        raw.length > 400 ||
        raw.contains('\n') ||
        !RegExp(r'[?؟]\s*$').hasMatch(raw)) {
      return null;
    }
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) =>
          ('٠١٢٣٤٥٦٧٨٩'.contains(m[0]!)
                  ? '٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)
                  : '۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!))
              .toString(),
    );
    if (RegExp(
      r'\b(?:build|configure|deploy|generate|reconfigure|delete|clear|apply|rewrite)\b|ابني|أنشئ|انشئ|احذف|طبّق|طبق',
    ).hasMatch(t)) {
      return null;
    }
    final prefixes = _flexPrefix
        .allMatches(t)
        .map((m) => int.parse(m[1]!))
        .toList();
    if (prefixes.length < 2 ||
        prefixes.length > 6 ||
        prefixes.any((bits) => bits > 32)) {
      return null;
    }
    return _blockCapacity(t, prefixes, arabic) ??
        _bestRoute(t, prefixes, arabic);
  }

  static String? _blockCapacity(String t, List<int> prefixes, bool arabic) {
    if (prefixes.length != 2 ||
        prefixes[0] == prefixes[1] ||
        !RegExp(
          r'\b(?:fit|enough|room|inside|within)\b|بيكف|بيركب|تكفي|بتسع',
        ).hasMatch(t) ||
        !RegExp(r'\breserv(?:ed|ation|es?)\b|محجوز|حجز').hasMatch(t)) {
      return null;
    }
    final n = _child.allMatches(t).toList();
    final r = _reservedRange.allMatches(t).toList();
    final blocks = _fullCidr.allMatches(t).toList();
    if (n.length != 1 || r.length != 1 || blocks.length > 1) return null;
    final requested = n.single[1] == null
        ? const {
            'شبكتين': 2,
            'كتلتين': 2,
            'ثلاث شبكات': 3,
            'أربع شبكات': 4,
            'اربع شبكات': 4,
          }[n.single[2]]
        : _numbers[n.single[1]] ?? int.tryParse(n.single[1]!);
    final start = NetworkTools.ipToInt(r.single[1]!);
    final end = NetworkTools.ipToInt(r.single[2]!);
    if (requested == null ||
        requested < 1 ||
        start == null ||
        end == null ||
        end < start) {
      return null;
    }
    final childBits = prefixes[0] > prefixes[1] ? prefixes[0] : prefixes[1];
    final parentBits = prefixes[0] < prefixes[1] ? prefixes[0] : prefixes[1];
    if (childBits > 30 || parentBits >= childBits) return null;
    final parent = blocks.isEmpty
        ? NetworkTools.subnet('${r.single[1]}/$parentBits')
        : NetworkTools.subnet(blocks.single[0]!.replaceAll(RegExp(r'\s'), ''));
    if (parent == null || parent.prefix != parentBits) return null;
    final base = NetworkTools.ipToInt(parent.network)!;
    final upper = NetworkTools.ipToInt(parent.broadcast)!;
    if (start < base || end > upper) return null;
    final childSize = 1 << (32 - childBits);
    final blocked = (end - base) ~/ childSize - (start - base) ~/ childSize + 1;
    final all = 1 << (childBits - parentBits);
    final available = all - blocked;
    final fits = available >= requested;
    final parentLabel = blocks.isEmpty
        ? '/$parentBits'
        : '${parent.network}/$parentBits';
    if (arabic) {
      return '${fits ? 'إي، ضمن هالافتراضات.' : 'لا، ما بيكفوا.'} '
          'الكتلة $parentLabel فيها $all كتل محاذية بحجم /$childBits، '
          'والنطاق المحجوز بيتقاطع مع $blocked منها. بيضل $available كتل غير محجوزة '
          'مقابل $requested مطلوبة. ما حسبت أي حجوزات تانية.';
    }
    return '${fits ? 'Yes, with that reservation only.' : 'No, not without changing the available space or the requirement.'} '
        '$parentLabel has $all aligned /$childBits blocks. The reserved interval '
        'overlaps $blocked of them, leaving $available available for $requested requested. '
        'A count of free addresses alone does not establish which aligned blocks fit.';
  }

  static String? _bestRoute(String t, List<int> prefixes, bool arabic) {
    if (!RegExp(
          r'\b(?:route|routes|routing|destination|next hop|gateway|path)\b|مسار|مسارات|وجهة|توجيه',
        ).hasMatch(t) ||
        !RegExp(
          r'\b(?:which|what|where|would|why|does|how)\b|أي|اي|ليش|شو|وين|كيف',
        ).hasMatch(t) ||
        RegExp(
          r'\b(?:policy routing|policy-based routing|pbr|different vrf|not installed|not matching|withdrawn|unreachable)\b',
        ).hasMatch(t)) {
      return null;
    }
    final routes = _fullCidr
        .allMatches(t)
        .map((m) => m[0]!.replaceAll(RegExp(r'\s'), ''))
        .toList();
    final addresses = _addr.allMatches(t.replaceAll(_fullCidr, ' ')).toList();
    if (addresses.length > 1) return null;
    final destination = addresses.isEmpty ? null : addresses.single[0];

    int? bestBits;
    String? bestCidr;
    var tie = false;
    var conditional = false;
    if (routes.length == prefixes.length && destination != null) {
      if (NetworkTools.ipToInt(destination) == null) return null;
      var bestCandidateCount = 0;
      for (final cidr in routes) {
        final net = NetworkTools.subnet(cidr);
        if (net == null) return null;
        if (!NetworkTools.contains(cidr, destination)) continue;
        if (bestBits == null || net.prefix > bestBits) {
          bestBits = net.prefix;
          bestCidr = '${net.network}/${net.prefix}';
          bestCandidateCount = 1;
        } else if (net.prefix == bestBits) {
          bestCandidateCount++;
        }
      }
      if (bestBits == null) {
        return arabic
            ? 'ولا بادئة من المذكورين بتطابق الوجهة $destination. افحص المسارات المثبتة، ومن ضمنها المسار الافتراضي إذا كان موجوداً؛ القائمة لحالها ما بتثبت طريق الحزمة.'
            : 'None of the listed prefixes matches destination $destination. Check the installed forwarding table, including any default route; those candidates alone cannot establish a path.';
      }
      tie = bestCandidateCount > 1;
    } else if (routes.isEmpty &&
        destination == null &&
        RegExp(
          r'\b(?:matches|match both|match|cover)\b|بيطابق|مطابق',
        ).hasMatch(t)) {
      bestBits = prefixes.reduce((a, b) => a > b ? a : b);
      tie = prefixes.where((p) => p == bestBits).length > 1;
    } else if (routes.length == 1 &&
        destination != null &&
        prefixes.length == 3 &&
        prefixes.toSet().length == 2 &&
        RegExp(r'\b(?:covering|covers|cover)\b').hasMatch(t)) {
      final summary = NetworkTools.subnet(routes.single);
      if (summary == null) return null;
      final candidate = prefixes.firstWhere((p) => p != summary.prefix);
      if (candidate <= summary.prefix ||
          !NetworkTools.contains(routes.single, destination)) {
        return null;
      }
      bestBits = candidate;
      tie = prefixes.where((bits) => bits == candidate).length > 1;
      conditional = true;
    } else {
      return null;
    }
    final choice = bestCidr ?? '/$bestBits';
    if (arabic) {
      return '${conditional ? 'إذا كانت بادئة $choice تشمل $destination، فهي المطابقة الأكثر تحديداً وتسبق المسار المجمّع الأوسع.' : 'البادئة $choice هي أطول بادئة مطابقة من الخيارات المذكورة${destination == null ? '' : ' للوجهة $destination'}.'} '
          '${tie ? 'إذا كان في أكثر من طريق لنفس البادئة، الطول ما بيفصل بينهن. افحص المسار المثبّت وتفضيل مصدره.' : 'المسافة الإدارية تقارن مصادر نفس البادئة، مو بادئتين بطولين مختلفين.'} '
          'النتيجة بتفترض توجيه عادي حسب الوجهة ومسارات مثبتة وقابلة للاستخدام.';
    }
    return '${conditional ? 'If the actual $choice prefix contains destination $destination, it is more specific than the covering route and wins.' : '$choice is the longest matching prefix among the stated candidates${destination == null ? '' : ' for destination $destination'}.'} '
        '${tie ? 'Prefix length cannot choose between candidates for the same exact prefix. Check what is installed; administrative distance can select the source, and eligible equal-cost paths can coexist.' : 'Administrative distance can select among route sources for the same prefix; it does not override a longer installed match.'} '
        'This assumes normal destination-based forwarding and an installed, resolved route; this is not a live forwarding check.';
  }

  /// Compare an explicit two-group nameplate load against a stated budget.
  static String? correctedPoeBudget(
    String raw, {
    required bool arabic,
    required String? previousUser,
  }) {
    if (previousUser == null) return null;
    final t = raw.toLowerCase().trim().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) => (m[0]!.codeUnitAt(0) & 15).toString(),
    );
    if (t.length > 185 || t.contains('\n')) return null;
    final shorter = RegExp(
      arabic
          ? r'^(\d{1,4})\s*(?:واط|وات)\s*[,،]\s*(?:مو|مش|وليس)\s+(\d{1,4})(?:\s*(?:واط|وات))?[.!؟?]?$'
          : r'^(\d{1,4})\s*w(?:atts?)?\s*,\s*not\s+(\d{1,4})(?:\s*w(?:atts?)?)?[.!?]?$',
    ).firstMatch(t);
    final explicit = RegExp(
      arabic
          ? r'^(?:تصحيح\s*:\s*)?(?:بس\s+)?الميزانية\s+(\d{1,4})\s*(?:واط|وات)(?:\s*[,،.]\s*نفس الأجهزة ونفس المنافذ)?[.،]?(?:\s*(?:هلق|هلأ)\s+بكفي[؟?])?$'
          : r'^(?:correction\s*:\s*)?(?:only the\s+)?(?:power\s+)?budget\s+is\s+(\d{1,4})\s*w(?:atts?)?(?:[.,]\s*same devices and same ports)?[.]?(?:\s*is it enough now\?)?$',
    ).firstMatch(t);
    final match = shorter ?? explicit;
    if (match == null) return null;
    return _statedPoeBudget(
      previousUser,
      arabic: arabic,
      budgetOverride: int.parse(match[1]!),
      expectedOldBudget: shorter == null ? null : int.parse(shorter[2]!),
    );
  }

  static String? statedPoeBudget(String raw, {required bool arabic}) =>
      _statedPoeBudget(raw, arabic: arabic);

  static String? _statedPoeBudget(
    String raw, {
    required bool arabic,
    int? budgetOverride,
    int? expectedOldBudget,
  }) {
    final t = raw
        .toLowerCase()
        .trim()
        .replaceAllMapped(
          RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
          (m) => (m[0]!.codeUnitAt(0) & 15).toString(),
        )
        .replaceAll('السوتش', 'السويتش')
        .replaceAll('كل وحده', 'كل وحدة')
        .replaceAllMapped(
          RegExp(r'(\d)\s+وات(?![\u0621-\u064A])'),
          (m) => '${m[1]!} واط',
        )
        .replaceAll(RegExp(r'\bcamras\b'), 'cameras')
        .replaceAll(RegExp(r'\bcamra\b'), 'camera');
    if (RegExp(r'\d[.,٫]\d').hasMatch(t)) return null;
    final ports = RegExp(
      arabic
          ? r'(\d{1,3})\s*(?:منافذ|منافد|منفذ)\s*(?:بتغذي|تغذي|poe)'
          : r'\b(\d{1,3})[\s-]+(?:powered|poe)\s+ports?\b',
    ).allMatches(t).toList();
    if (ports.length > 1) return null;
    final poweredPorts = ports.isEmpty ? null : int.parse(ports.single[1]!);
    final plainSwitchPower = RegExp(
      arabic
          ? r'(?:السويتش|المبدّل|المبدل)\s+(?:بيغذي|بغذي|يغذي|بيشغّل|بيشغل|يشغّل|يشغل|بيعطي كهربا)'
          : r'\b(?:switch|swtich)\s+(?:powers|supplies power to|feeds power to)\b',
    ).hasMatch(t);
    if (t.length > 320 ||
        !(t.endsWith('?') || t.endsWith('؟')) ||
        t.contains('\n') ||
        (!_power.hasMatch(t) &&
            !plainSwitchPower &&
            poweredPorts == null &&
            !(arabic &&
                RegExp(
                  r'ميزانية\s+(?:السويتش|المبدّل|المبدل)\s+\d{1,4}\s*واط',
                ).hasMatch(t))) ||
        RegExp(
          r'^\s*(?:please\s+)?(?:build|configure|install|generate|export|delete)\b|أنشئ|احذف|اضبط',
        ).hasMatch(t) ||
        RegExp(
          r'\b(?:without|excluding|per switch|each switch|another switch|up to)\b|بدون|باستثناء',
        ).hasMatch(t)) {
      return null;
    }
    const n = r'(\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten)';
    const w = r'(\d{1,4})[\s-]*(?:watts?\b|w\b|واط)';
    final budget = RegExp(
      (arabic
              ? r'(?:ميزاني(?:ته|تها|ة)(?:\s+(?:السويتش|المبدّل|المبدل))?\s*)'
              : r'(?:\bbudget(?:\s+(?:of|is))?\s+|\bsays\s+)') +
          w,
    ).allMatches(t).toList();
    final suffixBudget = !arabic
        ? RegExp(
            r'\b' + w + r'[\s-]+(?:poe\s+)?budget\b',
          ).allMatches(t).toList()
        : <RegExpMatch>[];
    final acceptedBudgets = [...budget, ...suffixBudget];
    final cameras = RegExp(
      n +
          (arabic
              ? r'\s*كاميرا(?:ت)?\s+كل\s+(?:وحدة|واحدة)\s+' + w
              : r'[\s-]+' + w + r'[\s-]+cameras?\b'),
    ).allMatches(t).toList();
    final aps = RegExp(
      arabic
          ? r'(?:(?:نقطتين|نقطتان)\s+وصول|' +
                n +
                r'\s+نق(?:طة|اط)\s+وصول)\s+كل\s+(?:وحدة|واحدة)\s+' +
                r'(\d{1,4})(?:(?:\s+واط)|(?=\s*[.،؟?]))'
          : n + r'[\s-]+' + w + r'[\s-]+(?:access points?|aps?)\b',
    ).allMatches(t).toList();
    final namedCameras = !arabic && cameras.isEmpty
        ? RegExp(
            n +
                r'\s+cameras?\s+(?:at|rated at|drawing|using)\s+' +
                w +
                r'\s+each\b',
          ).allMatches(t).toList()
        : cameras;
    final namedAps = !arabic && aps.isEmpty
        ? RegExp(
            n +
                r'\s+(?:access points?|aps?)\s+(?:at|rated at|drawing|using)\s+' +
                w +
                r'\s+each\b',
          ).allMatches(t).toList()
        : aps;
    if (acceptedBudgets.length != 1 ||
        namedCameras.length != 1 ||
        namedAps.length != 1) {
      return null;
    }
    int count(String? value) =>
        value == null ? 2 : _numbers[value] ?? int.parse(value);
    final c = count(namedCameras.single[1]), a = count(namedAps.single[1]);
    final cw = int.parse(namedCameras.single[2]!),
        aw = int.parse(namedAps.single[2]!);
    final originalBudget = int.parse(acceptedBudgets.single[1]!);
    if (expectedOldBudget != null && expectedOldBudget != originalBudget) {
      return null;
    }
    final wattMentions = RegExp(w).allMatches(t).length;
    final apOmitsUnit = arabic && !RegExp(w).hasMatch(namedAps.single[0]!);
    if (wattMentions != (apOmitsUnit ? 2 : 3)) return null;
    final b = budgetOverride ?? originalBudget;
    if ([c, a, cw, aw, b, originalBudget].any((v) => v <= 0)) return null;
    final total = c * cw + a * aw;
    final endpoints = c + a;
    final portShort = poweredPorts != null && poweredPorts < endpoints;
    final bool short = total > b;
    if (arabic) {
      final status = short
          ? 'الميزانية لا تكفي حتى لو في منافذ فاضية: يلزم ${total - b} واط إضافية.'
          : 'الميزانية تكفي للمجموع المذكور، وبيضل ${b - total} واط قبل هامش الأمان.';
      final portLine = poweredPorts == null
          ? ''
          : ' عدد المنافذ المطلوبة $endpoints من $poweredPorts.${portShort ? ' المنافذ المتاحة ما بتكفي.' : ''}';
      return 'الأجهزة المذكورة تحتاج $total واط ($c × $cw + $a × $aw)، وميزانية السويتش $b واط. $status$portLine تحقق من قدرة كل منفذ وفئة PoE والطاقة المحجوزة قبل الاعتماد عليه.';
    }
    final status = short
        ? 'That exceeds the PoE budget by ${total - b} W even if switch ports are free.'
        : 'That fits on paper for total watts, with ${b - total} W left before allowing for headroom.';
    final portLine = poweredPorts == null
        ? ''
        : ' The listed devices need $endpoints of $poweredPorts powered ports.${portShort ? ' There are not enough powered ports.' : ''}';
    return 'The listed devices need $total W ($c × $cw + $a × $aw) against a $b W switch budget. $status$portLine Check per-port PoE compatibility and the power the switch actually allocates.';
  }

  /// Count an explicitly inclusive pair of full IPv4 assignment endpoints.
  static String? _fullAutomaticRange(String raw, {required bool arabic}) {
    // ''Before reservations'' requests the mathematical pre-reservation
    // maximum; no actual reservations or exclusions are being counted.
    final t = raw
        .replaceAll('جهااز', 'جهاز')
        .replaceFirst(
          RegExp(
            arabic
                ? r'\s+قبل\s+(?:أي\s+)?(?:الحجوزات|حجوزات)(?=[؟?]$)'
                : r'\s+(?:before|befor)\s+(?:any\s+)?reservations(?=[?]$)',
          ),
          '',
        );
    if (t.length > 320 ||
        t.contains('\n') ||
        !(t.endsWith('?') || t.endsWith('؟')) ||
        RegExp(
          r'\b(?:build|configure|install|generate|export|delete|except|excluding|reserved|reservations?|mask|filters?)\b|(?:احذف|أنشئ|اضبط|استثناء|ما عدا|محجوز|قناع)',
        ).hasMatch(t) ||
        RegExp(r'/\s*\d').hasMatch(t)) {
      return null;
    }
    final countAsk = RegExp(
      arabic
          ? r'(?:كم|قديش|قدش)\s+(?:موبايل|موبيل|جهاز|عنوان|عنون)'
          : r'\b(?:how|hwo) many\s+(?:(?:tagged|wireless|temporary)\s+)?(?:phones?|phons?|devices?|devcies?|(?:ip )?addresses?|addreses?|clients?|leases?)\b',
    );
    final inclusive = RegExp(
      arabic
          ? r'(?:مع الطرفين|شامل الطرفين|بما فيهم الطرفين|الطرفين محسوبين)'
          : r'\b(?:both (?:ends |endpoints )?included|inclusive|including both (?:ends|endpoints))\b',
    );
    if (!countAsk.hasMatch(t) || !inclusive.hasMatch(t)) return null;
    const ip = r'(\d{1,3}(?:\.\d{1,3}){3})(?![\d.])';
    final explicitRange = RegExp(
      arabic
          ? r'(?:(?:الراوتر|الرواتر|الموجّه|الموجه)\s+(?:بيعطي|بيوزع|يعطي|يوزع)|(?:بتوزع|بتوزّع|بيوزع|توزع))\s+(?:عناوين|عنوان|عنون)\s+(?:(?:ipv4)\s+)?من\s+' +
                ip +
                r'\s+(?:لحد|لغاية|إلى|الى)\s+' +
                ip
          : r'\b(?:(?:automatic (?:ip )?(?:addresses|addreses|adresses)|dhcp (?:pool|range))\s+(?:start(?:s)? at|(?:go|runs?) from|is from)|(?:lends?|leases?|hands?\s+out|assigns?|distributes?)\s+ipv4\s+(?:addresses|addreses|adresses)\s+from)\s+' +
                ip +
                r'\s+(?:and end(?:s)? at|to|through)\s+' +
                ip,
    ).allMatches(t).toList();
    if (explicitRange.length != 1 || _addr.allMatches(t).length != 2) {
      return null;
    }
    final a = explicitRange.single[1]!.split('.').map(int.parse).toList();
    final b = explicitRange.single[2]!.split('.').map(int.parse).toList();
    if ([...a, ...b].any((n) => n > 255) ||
        a.first == 0 ||
        a.first == 127 ||
        a.first >= 224 ||
        a[3] == 0 ||
        b[3] == 255 ||
        a[3] > b[3] ||
        List.generate(3, (i) => a[i] == b[i]).contains(false)) {
      return null;
    }
    final count = b[3] - a[3] + 1;
    return arabic
        ? 'من الطرف الأول للأخير في $count عنوان، لأن الطرفين محسوبين. هاد الحدّ قبل أي حجوزات أو استثناءات، وبشرط كل العناوين تكون صالحة للأجهزة بنفس الشبكة الفرعية. مو ضمان لعدد الموبايلات اللي بيحملها الواي فاي.'
        : 'There are $count addresses from start to finish, counting both ends. That is the maximum number of automatic leases if the whole range is valid in the same subnet and nothing is reserved or excluded. It is not the Wi-Fi capacity.';
  }

  /// Count an explicitly inclusive same-prefix shorthand address range.
  static String? inclusiveDhcpRange(String raw, {required bool arabic}) {
    final t = raw
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[\u200e\u200f\u061c]'), '')
        .replaceAllMapped(
          RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
          (m) => (m[0]!.codeUnitAt(0) & 15).toString(),
        );
    final full = _fullAutomaticRange(t, arabic: arabic);
    if (full != null) return full;
    if (t.length > 320 ||
        t.contains('\n') ||
        !(t.endsWith('?') || t.endsWith('؟')) ||
        !RegExp(r'\bdhcp\b').hasMatch(t) ||
        RegExp(
          r'^\s*(?:please\s+)?(?:build|configure|install|generate|export|delete)\b|أنشئ|احذف|اضبط',
        ).hasMatch(t) ||
        !RegExp(
          arabic
              ? r'شامل الطرفين.*(?:بلا|دون) استثناءات'
              : r'\binclusive\b.*\b(?:no addresses are excluded|no exclusions|without exclusions)\b',
        ).hasMatch(t)) {
      return null;
    }
    final ranges = RegExp(
      arabic
          ? r'(?:مجال|نطاق)\s+dhcp\s+من\s+\.(\d{1,3})\s+(?:لـ?|إلى)\s*\.(\d{1,3})(?!\d)'
          : r'\bdhcp range (?:is|of|from)\s+\.(\d{1,3})\s+(?:to|through)\s+\.(\d{1,3})(?!\d)',
    ).allMatches(t).toList();
    if (ranges.length != 1) return null;
    final lo = int.parse(ranges.single[1]!), hi = int.parse(ranges.single[2]!);
    if (lo < 1 || hi > 254 || lo > hi) return null;
    final count = hi - lo + 1;
    return arabic
        ? 'النطاق يسع $count عنوان DHCP ($hi − $lo + 1)، إذا كان الطرفان والنطاق بينهما عناوين صالحة للتأجير ضمن نفس الشبكة الفرعية وما في حجوزات أو استثناءات. هاد عدد عناوين، مو عدد أجهزة الواي فاي اللي بتتحملها نقطة الوصول.'
        : 'That is $count DHCP lease addresses ($hi − $lo + 1) if both endpoints and the whole span are valid on the same subnet, with no reservations or exclusions. Lease capacity is not Wi-Fi access point or overall network capacity.';
  }

  static String? answer(String raw) {
    if (raw.length > 320 ||
        !raw.trimRight().endsWith('?') ||
        raw.contains('\n')) {
      return null;
    }
    final t = raw.trim().toLowerCase();
    if (_power.hasMatch(t) &&
        RegExp(r'\b(?:enough|fit|sufficient)\b').hasMatch(t)) {
      final budgets = _total.allMatches(t).toList();
      final ratings = _camRating.allMatches(t).toList();
      final counts = _camCount.allMatches(t).toList();
      final accessPoint = _apRating.allMatches(t).toList();
      if (budgets.length == 1 &&
          ratings.length == 1 &&
          counts.length == 1 &&
          accessPoint.length == 1 &&
          _oneAp.hasMatch(t) &&
          !RegExp(
            r'\b(?:without|excluding|each switch|per switch|plus other)\b',
          ).hasMatch(t)) {
        final budget = int.parse(budgets.single[1]!);
        final camera = int.parse(ratings.single[1]!);
        final quantity =
            _numbers[counts.single[1]!] ?? int.parse(counts.single[1]!);
        final ap = int.parse(accessPoint.single[1] ?? accessPoint.single[2]!);
        if (quantity <= 0 || camera <= 0 || ap <= 0 || budget <= 0) return null;
        final minDraw = quantity * camera + ap;
        return 'If those $quantity cameras each draw $camera W, plus one $ap W '
            'access point, the listed equipment needs at least $minDraw W '
            'before headroom. The stated switch budget is $budget W. '
            '${minDraw > budget ? 'That is not enough even before cable losses or reserves.' : 'The nameplate sum fits, but verify the switch-side PoE class allocation, per-port limit, losses and headroom before relying on it.'}';
      }
    }
    if (!RegExp(
      r'\b(?:last usable|is reserved|broadcast address|host bits)\b',
    ).hasMatch(t)) {
      return null;
    }
    final addr = _addr.firstMatch(t)?[0];
    final prefixes = _prefix.allMatches(t).toList();
    if (addr == null || prefixes.length != 1) return null;
    final info = NetworkTools.subnet('$addr/${prefixes.single[1]}');
    if (info == null || info.prefix >= 31) return null;
    if (addr == info.broadcast) {
      return '$addr is the broadcast address for ${info.network}/${info.prefix}: '
          'all host bits are 1. It is not a host address. '
          'The last usable host is ${info.lastHost}.';
    }
    if (addr == info.lastHost) {
      return '$addr is the last usable host in ${info.network}/${info.prefix}; '
          '${info.broadcast} has all host bits set and is reserved for broadcast.';
    }
    return null;
  }
}
