// Patterns here are composed from raw-string pieces with `+`: raw strings
// cannot interpolate, and most of these contain `$`.
// ignore_for_file: prefer_interpolation_to_compose_strings
/// Read-only arithmetic for declared power and DHCP-pool capacity.
abstract final class BeginnerRemainingBudget {
  static const _n = r'(\d{1,6}(?:\.\d{1,3})?)';
  static const _w = r'\s*-?\s*(?:w(?:atts?)?\b)';
  static const _wa = r'\s*واط';
  static const _ip = r'(?:\d{1,3}\.){3}\d{1,3}';
  static const _span =
      '(' + _ip + r')\s*(?:to|through|–|-|إلى|الى|لحد|حتى)\s*(' + _ip + ')';
  static final _action = RegExp(
    r'\b(?:build|configure|generate|export|assign now|install|either|maybe|approximately)\b|'
    r'(?:^|\s)(?:تقريبا|صد[ّ]?ر|ابني|ابنِ|وز[ّ]?ع هلق)(?:\s|$)',
  );

  static String? answer(
    String raw, {
    required bool arabic,
    bool sparePowerOnly = false,
    bool prefixOnly = false,
  }) {
    if (raw.length > 500) return null;
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final code = m[0]!.codeUnitAt(0);
          return (code >= 0x06f0 ? code - 0x06f0 : code - 0x0660).toString();
        })
        .replaceAll(RegExp(r'[\u064B-\u0652]'), '')
        .replaceAll('٫', '.')
        .replaceAll('قدش', 'قديش')
        .replaceAll('وات', 'واط')
        .replaceAll('كامرهت', 'كاميرات')
        .replaceAll('كامره', 'كاميرا')
        .replaceAll('عنون', 'عنوان')
        .replaceAll('عنون', 'عنوان')
        .replaceAll('الرواتر', 'الراوتر')
        .replaceAll(RegExp(r'\broutr\b'), 'router')
        .replaceAll(RegExp(r'\b(?:addreses|adresses)\b'), 'addresses')
        .replaceAll(RegExp(r'\bcamras?\b'), 'cameras')
        .replaceAll(RegExp(r'\bhwo many\b'), 'how many')
        .replaceAll(RegExp(r'\bonyl\b'), 'only')
        .replaceAll(RegExp(r'\bpritners\b'), 'printers')
        .replaceAll(RegExp(r'\balready hvae\b'), 'already have')
        .replaceAll('الاجهزه', 'الاجهزة');
    if (_action.hasMatch(t)) return null;
    final question = t.contains('?') || t.contains('؟');
    final directPrefix = RegExp(
      arabic
          ? r'(?:^|[.!،؛]\s*)(?:اختار|اختر|حدد|احسب)\s+(?:أصغر|أضيق|اصغر|اضيق).{0,24}(?:شبكة|بادئة|prefix)'
          : r'\b(?:pick|choose|determine|find|calculate)\s+(?:the\s+)?(?:smallest|most specific|tightest)\b.{0,32}\b(?:subnet|prefix|cidr)\b',
    ).hasMatch(t);
    if (prefixOnly || !question) {
      if (sparePowerOnly || (!question && !directPrefix)) return null;
      return _subnet(t, arabic);
    }
    if (sparePowerOnly) return _power(t, arabic);
    final candidates = <String>[
      if (_power(t, arabic) case final String value) value,
      if (_pool(t, arabic) case final String value) value,
      if (_subnet(t, arabic) case final String value) value,
    ];
    return candidates.length == 1 ? candidates.single : null;
  }

  /// Explicit, read-only address capacity arithmetic, no assignment.
  static String? explicitAddressRemainder(String raw, {required bool arabic}) {
    if (raw.length > 410 || raw.contains('\n')) return null;
    final t = raw.toLowerCase().trim().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    final v6 = RegExp(
      arabic
          ? r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?المكتب أخد ipv6 /(\d{1,3}) وبده (\d{1,6}) شبكات /64\. (?:كم|كمن) (?:شبكة|شبكه) /64 بتضل بعد توزيع هالشبكات[؟?]?$'
          : r'^(?:(?:hey quick thing|im a bit lost here) )?an? (?:office|site|branch) (?:gets|has|receives) an ipv6 /(\d{1,3})\. it (?:needs|uses) (\d{1,6}) equal /64 lans\. how many /64 lan slots (?:remain|remaiin) after those have been assigned\??$',
    ).firstMatch(t);
    if (v6 != null) {
      final prefix = int.parse(v6[1]!);
      if (prefix > 64) return null;
      final assigned = BigInt.parse(v6[2]!);
      final total = BigInt.one << (64 - prefix);
      if (assigned > total) {
        final short = assigned - total;
        return arabic
            ? 'بقي 0: المجال /$prefix فيه $total شبكات /64، والمطلوب $assigned. ناقصك $short شبكات /64؛ ما منوسّع المجال تلقائياً.'
            : 'Remaining 0 /64 LANs: /$prefix provides $total but $assigned are requested, so it is short by $short. No allocation was widened.';
      }
      final remains = total - assigned;
      return arabic
          ? 'بقي $remains شبكة /64: المجال /$prefix فيه $total، ومنطرح $assigned المخصّصين.'
          : 'Remaining $remains /64 LAN slots: /$prefix supplies $total, minus $assigned assigned.';
    }
    final v4 = RegExp(
      arabic
          ? r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?شبكة ipv4 عادية /(\d{1,2}) إلها عنوان بوابة واحد و(\d{1,9}) عنوان محجوزز? للبنية\. استثني عنوان الشبكة والبث\. كم عنوان بيضل للأجهزة[؟?]?$'
          : r'^(?:(?:hey quick thing|im a bit lost here) )?an ordinary ipv4 /(\d{1,2}) lan has one ip (?:gateway|gatway) and (\d{1,9}) addresses reserved for infrastructure\. exclude network and broadcast\. how many ip addresses are left for clients\??$',
    ).firstMatch(t);
    if (v4 == null) return null;
    final prefix = int.parse(v4[1]!);
    if (prefix < 1 || prefix > 30) return null;
    final reserved = int.parse(v4[2]!);
    final total = 1 << (32 - prefix);
    final remainder = total - 2 - 1 - reserved;
    if (remainder < 0) {
      final short = -remainder;
      return arabic
          ? 'بقي 0: حجوزات البنية والبوابة أكبر من العناوين القابلة للاستخدام بـ$short. ما منكبّر الشبكة تلقائياً.'
          : 'Remaining 0 client addresses: the gateway and infrastructure reservations exceed available usable addresses by $short. No prefix was widened.';
    }
    return arabic
        ? 'بقي $remainder عنوان للأجهزة: $total إجمالي ناقص عنوان الشبكة والبث (2) وبوابة واحدة و$reserved للبنية.'
        : 'Remaining $remainder client addresses: $total total minus the network and broadcast addresses (2), one gateway, and $reserved infrastructure reservations.';
  }

  /// Compare measured PoE load against independently stated port and switch
  /// ceilings. An arithmetic fit is not a hardware or installation approval.
  static String? declaredPowerCeilings(String raw, {required bool arabic}) {
    if (raw.length > 420 || raw.contains('\n')) return null;
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    const n = r'(\d{1,4}(?:\.\d{1,3})?)';
    final pattern = arabic
        ? r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?السويتش بيقبل ' +
              n +
              r' واط عالمنف[ذد] و' +
              n +
              r' واط بالمجموع\. الأجهزة بتسحب ' +
              n +
              r' و' +
              n +
              r' و' +
              n +
              r' واط كل واحدة لحال\. أي حد بينكسر، المنفذ أو المجموع أو التنين أو ولا واحد[؟?]?$'
        : r'^(?:(?:hey quick thing|im a bit lost here) )?(?:the )?(?:switch|swtich) says ' +
              n +
              r' w max per powered port and ' +
              n +
              r' w (?:overall|overal)\. devices draw ' +
              n +
              r' w, ' +
              n +
              r' w and ' +
              n +
              r' w, separately\. which ceiling fails, per-port, overall, both, or neither\? treat these as actual draws without headroom\.?$';
    final m = RegExp(pattern).firstMatch(t);
    if (m == null) return null;
    int milli(String s) {
      final parts = s.split('.');
      return int.parse(parts[0]) * 1000 +
          (parts.length == 2 ? int.parse(parts[1].padRight(3, '0')) : 0);
    }

    String watts(int v) {
      final whole = v ~/ 1000;
      var decimals = (v % 1000).toString().padLeft(3, '0');
      while (decimals.endsWith('0')) {
        decimals = decimals.substring(0, decimals.length - 1);
      }
      return decimals.isEmpty ? '$whole' : '$whole.$decimals';
    }

    final perLimit = milli(m[1]!);
    final totalLimit = milli(m[2]!);
    final devices = [milli(m[3]!), milli(m[4]!), milli(m[5]!)];
    final largest = devices.reduce((a, b) => a > b ? a : b);
    final sum = devices.reduce((a, b) => a + b);
    final portFails = largest > perLimit;
    final totalFails = sum > totalLimit;
    final maxDraw = watts(largest), sumDraw = watts(sum);
    final portRating = watts(perLimit), totalRating = watts(totalLimit);
    if (arabic) {
      final heading = portFails
          ? (totalFails ? 'الحدين بينكسروا.' : 'بس حد المنفذ بينكسر.')
          : (totalFails ? 'بس الحد الإجمالي بينكسر.' : 'ما بينكسر ولا حد.');
      return '$heading أعلى سحب لجهاز واحد $maxDraw واط (حد المنفذ $portRating واط)، ومجموع السحب $sumDraw واط (الحد الإجمالي $totalRating واط). المقارنة حسب السحب المذكور فقط، بلا افتراض هامش أو توافق الأجهزة.';
    }
    final heading = portFails
        ? (totalFails ? 'Both limits fail.' : 'Only the per-port limit fails.')
        : (totalFails ? 'Only the total limit fails.' : 'Neither limit fails.');
    return '$heading Max draw: $maxDraw W (port limit $portRating W). Total draw: $sumDraw W (switch limit $totalRating W). This compares only the stated draw and limits, not compatibility or startup headroom.';
  }

  static String? _subnet(String t, bool ar) {
    // Size only ordinary IPv4 LANs with exactly one stated host demand.
    // Point-to-point, growth, and separate or unspecified gateway counts
    // are deliberately left to the general planner.
    if (!RegExp(r'\bipv4\b').hasMatch(t) ||
        RegExp(
          r'\b(?:ipv6|point.to.point|growth|reserve|reserved|per vlan|several|multiple|excluding|assign|deploy|apply to|set the|set it|edit|change)\b|[%٪/]|(?:استثنا|نمو|شبكات|احتياط|غير الراوتر|غير البوابة)',
        ).hasMatch(t)) {
      return null;
    }
    final question = RegExp(
      ar
          ? r'(?:أصغر|اصغر|أضيق|اضيق).{0,40}(?:شبك|سابنت|بادئة|prefix)|(?:شو|ما).{0,18}(?:prefix|البادئة).{0,20}(?:أصغر|اصغر)'
          : r'\b(?:smallest|most specific|tightest)\b.{0,36}\b(?:subnet|prefix|cidr)\b',
    );
    if (!question.hasMatch(t)) return null;
    final demand = _one(
      RegExp(
        ar
            ? r'(?<=[\s:])(\d{1,10})\s+(?:عنوان|عناوين)\s+(?:ipv4\s+)?(?:قابل(?:ة)?\s+للاستعمال|قابل(?:ة)?\s+للاستخدام|صالح(?:ة)?)'
            : r'\b(\d{1,10})\s+(?:usable|assignable)\s+(?:ipv4\s+)?(?:host\s+)?addresses?\b',
      ),
      t,
    );
    if (demand == null ||
        RegExp(r'(?<![a-z0-9])\d+(?![a-z0-9])').allMatches(t).length != 1) {
      return null;
    }
    if (RegExp(ar ? r'راوتر|بواب' : r'\b(?:router|gateway)\b').hasMatch(t) &&
        !RegExp(
          ar
              ? r'(?:الراوتر|البوابة)\s+(?:محسوب[ة]?|داخل العدد|ضمن العدد)'
              : r'\b(?:including|counting)\s+(?:the\s+)?(?:router|gateway)|\b(?:router|gateway)\s+(?:is\s+)?(?:already\s+)?included\b',
        ).hasMatch(t)) {
      return null;
    }
    final needed = int.parse(demand[1]!);
    if (needed <= 0 || needed > 4294967294) return null;
    var size = 4;
    var prefix = 30;
    while (size - 2 < needed) {
      size *= 2;
      prefix--;
    }
    final usable = size - 2;
    final smallerPrefix = prefix + 1;
    final smallerUsable = size ~/ 2 - 2;
    final why = prefix == 30
        ? (ar
              ? ' /31 ليست شبكة محلية عادية؛ تُستخدم لوصلات نقطة إلى نقطة.'
              : ' /31 is for point-to-point links, not an ordinary LAN.')
        : (ar
              ? ' شبكة /$smallerPrefix الأصغر فيها $smallerUsable عنوان صالح فقط.'
              : ' The smaller /$smallerPrefix has only $smallerUsable usable addresses.');
    return ar
        ? '/$prefix هي أصغر شبكة IPv4 عادية تكفي لـ $needed عنوان: فيها $size عنوان، منها $usable للأجهزة بعد استثناء عنوان الشبكة وعنوان البث.$why'
        : '/$prefix is the smallest ordinary IPv4 subnet for $needed usable addresses: $size total, $usable usable after the network and broadcast addresses are set aside.$why';
  }

  static RegExpMatch? _one(RegExp p, String t) {
    final list = p.allMatches(t).take(2).toList();
    return list.length == 1 ? list.single : null;
  }

  static String _show(double n) =>
      n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  static String? _power(String t, bool ar) {
    if (!RegExp(
      ar
          ? r'(?:كم|قديش)\s+(?:بقي|باقي|ضل)\s+(?:واط|(?:من\s+)?ميزانية\s+(?:الكهربا|الكهرباء|الطاقة))'
          : r'\bhow many\s+watts?\s+(?:are\s+)?(?:left|remain(?:ing)?)\b|\bwhat(?:\x27s| is)\s+(?:left|remaining)\s+in\s+(?:the\s+)?(?:shared\s+|total\s+|switch\s+)?(?:poe\s+|power\s+)budget\b',
    ).hasMatch(t)) {
      return null;
    }
    final quantities = RegExp(_n + (ar ? _wa : _w)).allMatches(t).toList();
    if (quantities.length != 2) return null;
    final budget = _one(
      RegExp(
        (ar
                ? r'(?:بيعطي|بيوفر|بيقدر يعطي|ميزاني(?:ته|ة السويتش))\s+'
                : r'\b(?:can\s+(?:supply|deliver|provide)|supplies|provides|power budget is|budget is)\s+') +
            _n +
            (ar ? _wa : _w),
      ),
      t,
    );
    if (budget == null) return null;
    final rating = _one(
      RegExp(
        ar
            ? r'(?:مركب|موصل|شغلان)\s+(\d{1,4})\s+كامير(?:ا|ات)\s+و?كل\s+كامير(?:ا|ة|ه)\s+(?:بتسحب|بتستهلك|بتاخد)\s+' +
                  _n +
                  _wa
            : r'\b(?:already have|currently have|already run|currently run|currently power)\s+(\d{1,4})\s+(?:little\s+|installed\s+)?cameras?\s+(?:using|drawing|at)\s+' +
                  _n +
                  _w +
                  r'\s+(?:each|per camera)\b',
      ),
      t,
    );
    final alreadyAttached =
        rating ??
        _one(
          RegExp(
            ar
                ? r'(?:راكبين|موصلين|مركبين)\s+عليه\s+(\d{1,4})\s+كامير(?:ا|ات)\s+و?كل\s+(?:وحد(?:ة|ه)|واحد(?:ة|ه)|كاميرا)\s+(?:عم\s+)?(?:تسحب|بتسحب|تستهلك|بتستهلك)\s+' +
                      _n +
                      _wa
                : r'\b(\d{1,4})\s+(?:(?:exhibit|existing|installed|security)\s+)?(?:cameras?|camras?)\s+(?:are\s+)?already\s+(?:using|drawing|taking)\s+' +
                      _n +
                      _w +
                      r'\s+(?:each|apiece|per camera)\b',
          ),
          t,
        );
    final lump = _one(
      RegExp(
        (ar
                ? r'(?:الحمل الحالي|الحمل الموجود)\s+(?:بيسحب|بيستهلك|بياخد)\s+'
                : r'\b(?:current|existing|installed)\s+load\s+(?:draws|uses|is)\s+') +
            _n +
            (ar ? _wa : _w),
      ),
      t,
    );
    if ((alreadyAttached == null) == (lump == null)) return null;
    if (RegExp(r'(?<![0-9.])\d+(?:\.\d+)?(?![0-9.])').allMatches(t).length !=
        (alreadyAttached == null ? 2 : 3)) {
      return null;
    }
    final double load;
    if (alreadyAttached != null) {
      final count = int.parse(alreadyAttached[1]!);
      final per = double.parse(alreadyAttached[2]!);
      if (count < 1 || per <= 0) return null;
      load = count * per;
    } else {
      load = double.parse(lump![1]!);
    }
    final max = double.parse(budget[1]!);
    if (max <= 0) return null;
    final available = max - load;
    final n = _show(available.abs());
    final l = _show(load), b = _show(max);
    if (available < -0.0000001) {
      return ar
          ? 'ما بقي أي واط: الحمل $l واط بيتجاوز الميزانية $b واط بمقدار $n واط.'
          : '0 W are available: the $l W load exceeds the $b W budget by $n W.';
    }
    return ar
        ? 'بقي $n واط من الميزانية: $b واط ناقص $l واط للأجهزة الحالية. هذا المتاح إجمالاً؛ تحقق من حد كل منفذ قبل إضافة أجهزة.'
        : '$n W remain in the stated budget: $b W minus $l W of existing load. Check per-port limits and actual PoE allocations separately.';
  }

  static String? _usablePoolLedger(String t, bool ar) {
    // A total and one distinct subset are sufficient. Do not subtract
    // twice from a pool that already excludes the reservations.
    if (RegExp(
      r'[%٪/]|[0-9][.,][0-9]|\b(?:ipv6|already excluded|after reservations|excludes|excluding|may overlap|each)\b|(?:بعد استثناء|ما عدا|ممكن يتداخل|لكل)',
    ).hasMatch(t)) {
      return null;
    }
    final asks = RegExp(
      ar
          ? r'(?:كم|قديش)\s+عنوان(?:ا|اً)?\s+(?:ضل|بقي|بيضل|بيضلوا|يبقى)|(?:كم|قديش)\s+(?:ضل|بقي|بيضل)\s+(?:من\s+)?(?:عنوان|عناوين)'
          : r"\b(?:how many|what(?:'s| is) the maximum)\b.{0,34}\b(?:left|remain|remaining|available|still use)\b|"
                r'\b(?:how many|what(?:\x27s| is) the maximum)\b.{0,34}\bmaximum\s+(?:remaining|available)\b',
    ).hasMatch(t);
    if (!asks) return null;
    final total = _one(
      RegExp(
        ar
            ? r'(\d{1,6})\s+(?:عنوان|عناوين)\s+(?:ipv4\s+)?(?:قابل(?:ة)?\s+للتوزيع|متاح(?:ة)?\s+للتوزيع|للتوزيع|صالحة?\s+(?:بمجال|بمخزون)\s+التوزيع)'
            : r'\b(?:hands?\s+out|can\s+assign|can\s+hand\s+out|allocates?|has|holds|contains|provides?)\s+(\d{1,6})\s+(?:usable\s+|assignable\s+|available\s+)?(?:ipv4\s+)?(?:addresses?|leases?)\b',
      ),
      t,
    );
    if (total == null ||
        !RegExp(
          ar
              ? r'\bipv4\b|توزيع|dhcp'
              : r'\b(?:ipv4|dhcp|address pool|lease pool)\b',
        ).hasMatch(t)) {
      return null;
    }
    final distinct = _one(
      RegExp(
        ar
            ? r'(?:حاجزين|حجزنا|حجزت|حاجز|حاجزة|محجوز(?:ين|ة)?[:\s]+)\s*(\d{1,6})\s+(?:عنوان(?:ا|اً)?|عناوين)\s+(?:مختلف(?:ة)?|منفصل(?:ة)?|فريد(?:ة)?)'
            : r'\b(\d{1,6})\s+(?:different|distinct|unique)\s+(?:ones|(?:ipv4\s+)?addresses?|leases?)\s+(?:(?:are|were)\s+)?(?:already\s+)?(?:reserved|set aside)\b',
      ),
      t,
    );
    final singleSubset = _one(
      RegExp(
        ar
            ? r'(?:عامل(?:ين)?\s+حجز|حجزنا|حجزت|حاجزين)\s+(?:لـ?\s*)?(\d{1,6})\s+(?:منها|منهن|عنوان|عناوين)'
            : r'\b(?:reserve|reserved|reserving|set aside)\s+(\d{1,6})\s+(?:of\s+(?:these|those|them)|(?:ipv4\s+)?addresses?|leases?)\b',
      ),
      t,
    );
    final disjoint = RegExp(
      ar
          ? r'بدون\s+تداخل|من\s+دون\s+تداخل|ما\s+في\s+تداخل'
          : r'\b(?:no overlap|non-overlapping|nonoverlapping|disjoint)\b',
    ).hasMatch(t);
    final reserved = distinct ?? (disjoint ? singleSubset : null);
    if (reserved == null ||
        reserved.start < total.end ||
        RegExp(r'(?<![a-z0-9])\d+(?![a-z0-9])').allMatches(t).length != 2) {
      return null;
    }
    final capacity = int.parse(total[1]!);
    final count = int.parse(reserved[1]!);
    if (count > capacity) {
      return ar
          ? 'عدد العناوين المحجوزة ($count) أكبر من المجال المتاح ($capacity). هل المجال المذكور يشمل الحجوزات؟'
          : 'The $count reserved addresses exceed the $capacity stated in the pool. Does that pool count include the reservations?';
    }
    return _poolReply(capacity, count, ar);
  }

  static String? _pool(String t, bool ar) {
    if (!RegExp(_ip).hasMatch(t)) {
      final general = _usablePoolLedger(t, ar);
      if (general != null) return general;
    }
    final wants = RegExp(
      ar
          ? r'(?:كم|قديش).{0,24}(?:عنوان\s+بقي|بقي.{0,20}عنوان).{0,50}(?:الأجهزة|الاجهزة|التوزيع|المجال)'
          : r'\bhow many\b.{0,30}\b(?:addresses?|leases?)?\s*(?:remain|are left)\b',
    ).hasMatch(t);
    if (!wants) return null;
    if (RegExp(_ip).hasMatch(t)) return _ranges(t, ar);
    final pool = _one(
      RegExp(
        ar
            ? r'(\d{1,6})\s+عنوان\s+صالح\s+ضمن\s+مجال\s+التوزيع'
            : r'\b(\d{1,6})\s+(?:distinct\s+)?usable\s+addresses?\s+in\s+(?:my|our|the)\s+pool\b',
      ),
      t,
    );
    final reserved = _one(
      RegExp(
        ar
            ? r'(?:حجزت|حجزنا|رح احجز)\s+(\d{1,6})\s+(?:منهن|منها|عناوين)\s+للطابع(?:ة|ه|ات)'
            : r'\b(?:setting aside|reserving|reserve)\s+(\d{1,6})\s+(?:of\s+those\s+)?(?:addresses?\s+)?(?:just\s+)?for\s+(?:fixed\s+)?printers?\b',
      ),
      t,
    );
    if (pool == null ||
        reserved == null ||
        !RegExp(
          ar
              ? r'ما\s+في\s+تداخل|بدون\s+تداخل'
              : r'\b(?:no overlap|nonoverlapping|non-overlapping|disjoint)\b',
        ).hasMatch(t)) {
      return null;
    }
    if (RegExp(r'\d+').allMatches(t).length != 2) return null;
    final total = int.parse(pool[1]!);
    final skip = int.parse(reserved[1]!);
    if (skip > total) return null;
    return _poolReply(total, skip, ar);
  }

  static int? _ipInt(String token) {
    final octets = token.split('.').map(int.tryParse).toList();
    if (octets.length != 4 || octets.any((o) => o == null || o > 255)) {
      return null;
    }
    return octets.fold<int>(0, (ip, o) => ip * 256 + o!);
  }

  static String? _ranges(String t, bool ar) {
    final subnet = _one(RegExp('(' + _ip + r')/(\d{1,2})\b'), t);
    final pool = _one(
      RegExp(
        (ar
                ? r'(?:مجال التوزيع|المجال)\s+من\s+'
                : r'\bpool\s+(?:runs\s+)?from\s+') +
            _span,
      ),
      t,
    );
    final exclusion = _one(
      RegExp(
        ar
            ? r'(?:استثن|استبعد|احجز)\S*\s+([^.!?؟]*(?:\.(?=\d)[^.!?؟]*)*)'
            : r'\b(?:exclude|exclude the range|reserve|set aside)\s+([^!?]+)',
      ),
      t,
    );
    if (subnet == null ||
        pool == null ||
        exclusion == null ||
        pool.end > exclusion.start) {
      return null;
    }
    final prefix = int.tryParse(subnet[2]!);
    final base = _ipInt(subnet[1]!),
        lo = _ipInt(pool[1]!),
        hi = _ipInt(pool[2]!);
    if (prefix == null ||
        prefix < 1 ||
        prefix > 30 ||
        base == null ||
        lo == null ||
        hi == null) {
      return null;
    }
    final capacity = 1 << (32 - prefix);
    if (base % capacity != 0 ||
        lo <= base ||
        hi >= base + capacity - 1 ||
        lo > hi) {
      return ar
          ? 'مجال التوزيع غير صالح ضمن الشبكة المحددة؛ لازم يكون داخل عناوين الأجهزة الصالحة.'
          : 'The pool is not within the usable host range of that subnet; check the network and broadcast boundaries.';
    }
    final excluded = RegExp(_span).allMatches(exclusion[1]!).toList();
    if (excluded.isEmpty ||
        RegExp(_ip).allMatches(t).length != 3 + 2 * excluded.length) {
      return null;
    }
    final blocks = <(int, int)>[];
    for (final m in excluded) {
      final a = _ipInt(m[1]!), b = _ipInt(m[2]!);
      if (a == null || b == null || a > b || a < lo || b > hi) {
        return ar
            ? 'مجال مستثنى خارج مجال التوزيع أو حدوده معكوسة؛ حدّد النطاق من جديد.'
            : 'An exclusion is outside the pool or reversed; confirm the complete range before counting.';
      }
      blocks.add((a, b));
    }
    blocks.sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < blocks.length; i++) {
      if (blocks[i].$1 <= blocks[i - 1].$2) {
        return ar
            ? 'المجالات المستثناة متداخلة؛ لا تخصم العناوين المشتركة مرتين. ادمج الاستثناءات أو عدّلها.'
            : 'The exclusions overlap. Do not subtract shared addresses twice; merge or correct the ranges first.';
      }
    }
    final skip = blocks.fold<int>(0, (sum, r) => sum + r.$2 - r.$1 + 1);
    return _poolReply(hi - lo + 1, skip, ar);
  }

  static String _poolReply(int total, int skip, bool ar) {
    final free = total - skip;
    return ar
        ? 'بقي $free عنوان للتوزيع: $total عنوان صالح ناقص $skip عنوان محجوز. ما تم تعيين أي عنوان.'
        : '$free pool addresses remain: $total usable addresses minus $skip distinct reserved addresses. No addresses were assigned.';
  }
}
