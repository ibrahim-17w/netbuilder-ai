/// Read-only arithmetic for explicitly supplied switch, power and VLAN data.
/// Does not inspect hardware, change configurations, or persist plans.
abstract final class DeclaredCapacityMath {
  // Numeric roles are extracted separately, not inferred from numeral order.
  static const _i = r'(\d{1,7})';
  static const _q = r'(\d{1,7}(?:\.\d{1,3})?)';
  static const _entries = r'(?:entr(?:y|ies|ys)|addresses|slots)';
  static const _powerUnit = r'(?:watts?\b|w\b|واط|وات)';
  static final _number = RegExp(r'\d+(?:\.\d+)?');

  static bool _sees(String text, String pattern) =>
      RegExp(pattern).hasMatch(text);
  static String? _field(String text, String pattern) {
    final matches = RegExp(pattern).allMatches(text).toList();
    return matches.length == 1 ? matches.single[1] : null;
  }

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 500 || raw.contains('\n')) return null;
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        })
        .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('٫', '.')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (_number
        .allMatches(t)
        .any((m) => !RegExp(r'^\d{1,7}(?:\.\d{1,3})?$').hasMatch(m[0]!))) {
      return null;
    }
    if (_sees(
      t,
      r'\b(?:build|create|clear|flush|export|configure|install|generate|apply|delete|reset|remove|attack|flood|simulate|approximately|about|roughly|reserve|reserved)\b|'
      r'صمم|ابني|انشئ|صدر|طبق|اضبط|امسح|احذف|تقريبا|محجوز|'
      r'[-−+]\s*\d|\d[,\u066c]\d|\d\s*(?:%|٪|±|–)|\bat (?:least|most)\b|(?:اقل|اكثر) من',
    )) {
      return null;
    }
    if (_sees(t, r'\bmac\b') && !_sees(t, r'\b(?:wh|vlans?|ups)\b')) {
      return _mac(t, arabic);
    }
    if (_sees(t, r'\bups\b|بطاري[ةه]') && !_sees(t, r'\b(?:mac|vlans?)\b')) {
      return _runtime(t, arabic);
    }
    if (_sees(t, r'\bvlans?\b') && !_sees(t, r'\b(?:mac|ups)\b')) {
      return _domains(t, arabic);
    }
    return null;
  }

  static String? _mac(String t, bool ar) {
    if (_number.allMatches(t).length != 2 ||
        _sees(t, r'\d\.\d') ||
        !_sees(
          t,
          r'\b(?:headroom|additional|free|remaining|available|left|more)\b|زيادة|اضافي|متاح|باقي|بقي|متبق',
        ) ||
        _sees(
          t,
          r'\b(?:rate|minute|second|duplicates?|reserved)\b|مكرر|بالثانية',
        )) {
      return null;
    }
    final cap = _field(
      t,
      r'(?:holds|fits|capacity(?:\s+(?:is|of))?[:=]?|limit[:=]?|(?:بي|ي)تسع ل|سعته)\s*' +
          _i +
          r'\s*(?:(?:simultaneous(?:ly)?|learned|distinct|mac)\s+)*(?:' +
          _entries +
          r'|عنوان|عناوين)',
    );
    final used = _field(
      t,
      r'(?:has|with|using|currently using|currently holds|occupied[:=]?|in use[:=]?|used[:=]?|وموجود|موجود|مستخدم|المستخدم)\s*' +
          _i +
          r'\s*(?:(?:distinct|learned|occupied|current|different|mac)\s+)*(?:' +
          _entries +
          r'|عنوان|عناوين)',
    );
    if (cap == null || used == null) return null;
    final capacity = int.parse(cap), occupied = int.parse(used);
    if (occupied > capacity) return null; // Contradictory observations.
    final remaining = capacity - occupied;
    return ar
        ? 'المتاح: $remaining عنوان MAC إضافي. السعة $capacity ناقص $occupied عنوانًا مستخدمًا؛ الحساب للحظة الحالية، دون افتراض انتهاء صلاحية أي إدخال.'
        : 'Headroom: $remaining additional MAC ${remaining == 1 ? 'entry' : 'entries'}. Capacity $capacity minus $occupied occupied entries, with no credit for aging.';
  }

  // Thousandths keep rounding down exact at whole-minute boundaries.
  static int _milli(String v) {
    final p = v.split('.');
    return int.parse(p.first) * 1000 +
        (p.length == 1 ? 0 : int.parse(p[1].padRight(3, '0')));
  }

  static String? _runtime(String t, bool ar) {
    if (_number.allMatches(t).length != 3 ||
        !_sees(
          t,
          r'\bwhole minutes?\b|\bround(?:ing)? down\b|دق(?:يقة|ائق) كامل|للناقص|تقريب للاسفل',
        ) ||
        !_sees(t, r'\b(?:usable|useable|delivered)\b|فعلي|متاح') ||
        !_sees(t, r'\boutput\b|الخرج|المخرج') ||
        _sees(
          t,
          r'\b(?:input|nameplate|kwh|kva|nominal|peak|varying|variable|intermittent|standby|removed|unplugged)\b|اسمية|الدخل|متغير|مفصول|فولت',
        )) {
      return null;
    }
    final energy = _field(
      t,
      _q +
          r'\s*(?:(?:usable|useable|delivered)\s+)?(?:watt[- ]?hours?\b|wh\b|(?:واط|وات)[ -]ساعة)',
    );
    final base = _field(
      t,
      r'(?:existing load|current load|base load|الحمل (?:الحالي|الاساسي))\s*(?:is|of|draws|[:=])?\s*' +
          _q +
          r'\s*' +
          _powerUnit,
    );
    final extra = _field(
      t,
      r'(?:(?:added|additional|extra)\s+(?:(?:access point|ap|load|device)\s*)?(?:uses|draws|is|of|[:=])?|(?:زايدة|زائدة|اضافي(?:ة)?|الاضافي))\s*' +
          _q +
          r'\s*' +
          _powerUnit,
    );
    if (energy == null || base == null || extra == null) return null;
    final watts = _milli(base) + _milli(extra);
    if (watts == 0) return null;
    final minutes = _milli(energy) * 60 ~/ watts;
    return ar
        ? 'وقت التشغيل: $minutes دقيقة كاملة. الطاقة المتاحة عند الخرج $energy واط ساعة × 60 ÷ ($base + $extra واط)، مع التقريب للأسفل. هذا تقدير عند ثبات الحمل، وليس ضمانًا.'
        : 'Runtime: $minutes whole minutes. Usable output $energy Wh × 60 ÷ ($base + $extra W), rounded down. Assumes constant load; actual runtime may differ.';
  }

  static String? _domains(String t, bool ar) {
    if (_number.allMatches(t).length != 2 ||
        _sees(t, r'\d\.\d') ||
        !_sees(t, r'\bbr(?:oa|o)dcast domains?\b|نطاق(?:ات)? (?:ال)?بث') ||
        !_sees(
          t,
          r'\bno vlan (?:ever )?(?:spans|crosses) floors\b|\bno vlans? (?:are )?shared (?:between|across) floors\b|ما في vlan مشتركة بين الطوابق|لا (?:توجد|توجد اي) شبكات مشتركة بين الطوابق',
        ) ||
        _sees(
          t,
          r'\b(?:except|unless|but|bridge|trunked|two separate|two isolated)\b|باستثناء|الا ان|لكن',
        )) {
      return null;
    }
    final per = _field(
      t,
      _i +
          r'\s+(?:(?:separate|distinct|isolated)\s+)?vlans? (?:per|on each) floor',
    );
    final perAr = _field(
      t,
      _i + r' (?:شبكات|شبكة) vlan (?:منفصلة|مستقلة) (?:بكل|في كل|لكل) طابق',
    );
    final floors = _field(
      t,
      r'(?:across|on|over|من اصل|على مدى|عددها)\s+' +
          _i +
          r'\s*(?:floors\b|طوابق|طوابئ)',
    );
    if ((per ?? perAr) == null || floors == null) return null;
    final positive = _sees(
      t,
      r'(?:isolated|separate) (?:out-of-band|management) network adds one (?:separate )?domain|one (?:extra |additional )?(?:isolated |separate )(?:management|out-of-band) (?:domain|network)|شبكة ادارة (?:منفصلة|مستقلة) (?:زيادة|اضافية)',
    );
    final negative = _sees(
      t,
      r'\bno (?:extra |additional |separate )?(?:out-of-band|management) (?:domain|network)|لا توجد شبكة ادارة منفصلة',
    );
    if (positive == negative) return null;
    final v = int.parse((per ?? perAr)!), f = int.parse(floors);
    if (v == 0 || f == 0) return null;
    final other = positive ? 1 : 0;
    final result = v * f + other;
    return ar
        ? 'العدد: $result نطاق بث. لكل طابق $v، وعدد الطوابق $f، ولا تمتد هذه الشبكات بين الطوابق. الحساب: $v × $f + $other، حيث $other هو عدد نطاقات الإدارة الإضافية.'
        : 'Total: $result broadcast domains. $v floor-local VLANs × $f floors + $other separate management domain(s). A VLAN is counted per floor only because none span floors.';
  }
}
