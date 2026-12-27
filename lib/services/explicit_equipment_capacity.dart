/// Answers narrowly scoped, read-only equipment sizing questions. Does not
/// infer a safety margin, reserve a hidden port or change an existing plan.
class ExplicitEquipmentCapacity {
  static const _number = r'([0-9]+(?:\.[0-9]+)?)';
  static const _watts = r'\s*(?:watts?\b|w\b|واط|وات)';
  static const _endpoints =
      r'(?:pcs?\b|hosts?\b|clients?\b|endpoints?\b|workstations?\b|computers?\b|حاسوب|حواسيب|جهاز|اجهزة|محطة عمل)';
  static const _powered =
      r'(?:cameras?\b|aps?\b|access points?\b|phones?\b|devices?\b|كاميرات|كامرات|كاميرا|اجهزة|هواتف|نقاط وصول)';

  static String _norm(String raw) {
    var s = raw.toLowerCase().replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      return (m[0]!.codeUnitAt(0) % 16).toString();
    });
    s = s
        .replaceAll('٫', '.')
        .replaceAllMapped(
          RegExp(r'([0-9])[,٬](?=[0-9]{3}(?:\D|$))'),
          (m) => m[1]!,
        )
        .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
        .replaceAll(RegExp('[إأآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('swtich', 'switch')
        .replaceAll('entrys', 'entries')
        .replaceAll('adress', 'address')
        .replaceAll('جدوول', 'جدول')
        .replaceAll('سوتش', 'سويتش')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return s;
  }

  /// Every candidate must bind the same value to this role. Conflicting or
  /// absent values, including a guess based on word order alone, do not match.
  static double? _value(String text, List<String> roles) {
    final values = <double>{};
    for (final role in roles) {
      for (final m in RegExp(role).allMatches(text)) {
        final n = double.tryParse(m[1]!);
        if (n == null || !n.isFinite || n < 0 || n > 1000000000) return null;
        values.add(n);
      }
    }
    return values.length == 1 ? values.single : null;
  }

  static int? _integer(String text, List<String> roles) {
    final v = _value(text, roles);
    return v != null && v == v.truncateToDouble() ? v.toInt() : null;
  }

  static bool _has(String s, String pattern) => RegExp(pattern).hasMatch(s);
  static String _display(double d) => d == d.truncateToDouble()
      ? d.toInt().toString()
      : double.parse(d.toStringAsFixed(6)).toString();

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 1800) return null;
    final s = _norm(raw);
    // Multi-part design/configuration requests belong to the normal planner.
    if (_has(
          s,
          r'\b(?:build|configure|create|deploy|delete|apply|modify|install|replace|design|implement|add|remove|update|allocate|simulate|export|draw\s+(?:a|the)\s+(?:plan|topology))\b|(?:انشئ|انشي|صمم|احذف|اضف|طبق|عد[ّل]ل?|قم ب(?:تعديل|بناء)|ابن شبكة)(?:\s|$)',
        ) ||
        RegExp('[?؟]').allMatches(s).length > 1 ||
        _has(s, r'[-−]\s*\d|\d\s*[/:%]|\d[.,]\d+[.,]\d')) {
      return null;
    }
    final count = RegExp(_number).allMatches(s).length;

    if (count == 3 &&
        _has(s, r'\bpoe\b|power over ethernet') &&
        _has(
          s,
          r'remain|spare|headroom|left|free|shortfall|deficit|over budget|متبق|تبقي|متاح|عجز|فائض',
        )) {
      final budget = _value(s, [
        '$_number$_watts'
            r'\s+(?:(?:poe|power|switch|total)\s+){0,3}budget',
        r'(?:budget|ميزانية)\s*(?:(?:is|of|equals|poe|power|the|switch|للسويتش|السويتش|قدرها|الطاقة|تبلغ|تساوي)\s*){0,5}[:=]?\s*'
            '$_number$_watts',
      ]);
      final qty = _integer(s, [
        '$_number'
            r'\s+(?:poe\s+|powered\s+)?'
            '$_powered',
      ]);
      final per = _value(s, [
        r'(?:each\s+(?:draws?|uses?|consumes?|needs?|requires?)|(?:draw|consume|use|uses|draws|consumes)|كل (?:واحدة|واحد|منها|جهاز))\s*'
            '$_number$_watts',
        '$_number$_watts'
            r'\s*(?:each\b|apiece\b|per (?:camera|device|phone|ap)\b|لكل (?:جهاز|كاميرا))',
      ]);
      if (budget == null || qty == null || per == null || per <= 0) return null;
      final load = qty * per, spare = budget - load;
      final magnitude = _display(spare.abs());
      if (spare < -0.0000001) {
        return arabic
            ? 'عجز قدره $magnitude واط: الحمل ${_display(load)} واط يتجاوز الميزانية (${_display(budget)} واط).'
            : 'Shortfall: $magnitude W. The devices draw ${_display(load)} W against a ${_display(budget)} W budget.';
      }
      return arabic
          ? 'يتبقى $magnitude واط. الاستهلاك: $qty × ${_display(per)} = ${_display(load)} واط، من ميزانية ${_display(budget)} واط.'
          : 'Remaining PoE budget: $magnitude W. The devices draw $qty × ${_display(per)} W = ${_display(load)} W out of ${_display(budget)} W.';
    }

    if (count == 3 &&
        _has(s, r'switch|سويتش') &&
        _has(s, r'uplinks?|للرفع|وصلات (?:ال)?صاعد') &&
        _has(
          s,
          r'(?:fewest|minimum|how many|number of switches|كم سويتش|اقل عدد|كحد ادني)',
        )) {
      final hosts = _integer(s, [
        '$_number'
            r'\s+(?:wired\s+)?'
            '$_endpoints',
      ]);
      final ports = _integer(s, [
        r'(?:\b(?:has|offers|contains|of its|out of|from its)\b|فيه|من اصل|يضم|يحتوي علي)\s+'
            '$_number'
            r'\s+(?:(?:physical|total|ethernet)\s+)?(?:ports?\b|منفذا?|منافذ)',
        '$_number'
            r'[\s-]+ports?[\s-]+(?:access\s+)?switch\b',
      ]);
      final reserved = _integer(s, [
        '$_number'
            r'\s+(?:(?:ports?|are|is)\s+){0,2}(?:dedicated|reserved)\s+for\s+uplinks?\b',
        r'(?:\b(?:reserves?|reserved|dedicates?)|يحجز|محجوز(?: منها)?)\s+'
            '$_number',
        r'(?:\bof which\b|\bincluding\b)\s+'
            '$_number'
            r'\s+(?:ports?\s+)?for uplinks?\b',
        '$_number'
            r'\s+(?:(?:منها|منفذا?|منافذ)\s+){0,2}محجوز',
      ]);
      if (hosts == null ||
          ports == null ||
          reserved == null ||
          ports < 1 ||
          reserved > ports) {
        return null;
      }
      final usable = ports - reserved;
      if (usable == 0 && hosts > 0) {
        return arabic
            ? 'لا يبقى أي منفذ للأجهزة بعد حجز منافذ الرفع. تكرار السويتش نفسه لن يتيح توصيل الحواسيب.'
            : 'No endpoint ports remain after the uplink reservation; adding more identical switches cannot serve the hosts.';
      }
      final needed = hosts == 0 ? 0 : (hosts + usable - 1) ~/ usable;
      return arabic
          ? 'الحد الأدنى: $needed سويتش وصول. يتبقى $usable منفذا للأجهزة في كل سويتش ($ports − $reserved)، لتوصيل $hosts جهازا.'
          : 'Minimum: $needed access ${needed == 1 ? "switch" : "switches"}. Each has $usable endpoint ports ($ports − $reserved reserved); $hosts endpoints need $needed.';
    }

    if (count == 2 &&
        _has(s, r'\bmac(?: address)? table|جدول (?:عناوين )?mac') &&
        _has(
          s,
          r'more entries|free|spare|remaining|overflow|left|available|متبق|متاح|فائض|عجز',
        )) {
      final cap = _integer(s, [
        r'(?:holds|capacity(?: of)?|limit(?: of)?|سعته|بسعة|سعة الجدول)\s*[:=]?\s*'
            '$_number',
        '$_number'
            r'\s+(?:total\s+)?slots\b',
      ]);
      final used = _integer(s, [
        r'(?:uses|occupies|learned|المستخدم|المشغول|تعلم السويتش)\s*[:=]?\s*'
            '$_number',
        '$_number'
            r'\s+(?:distinct\s+(?:entries|addresses)|(?:occupied|used|learned) entries|(?:مدخلا|عنوانا) مختلفا)',
      ]);
      if (cap == null || used == null) return null;
      final free = cap - used;
      if (free < 0) {
        return arabic
            ? '0 خانات متاحة. العدد المعطى يتجاوز السعة بمقدار ${-free} مدخلا؛ لا يمكن الاحتفاظ بها كلها في الوقت نفسه.'
            : '0 free entries. The stated count exceeds capacity by ${-free} entries, so all of those entries cannot be resident simultaneously.';
      }
      return arabic
          ? 'تبقى $free خانة متاحة في جدول MAC ($cap − $used)، من دون حذف أي عنوان.'
          : '$free free ${free == 1 ? "entry" : "entries"} ($cap − $used), without aging out any existing addresses.';
    }

    return null;
  }
}
