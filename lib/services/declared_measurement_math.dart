// Patterns here are composed from raw-string pieces with `+`: raw strings
// cannot interpolate, and most of these contain `$`.
// ignore_for_file: prefer_interpolation_to_compose_strings
/// Read-only judgments from stated distance limits, closed frequency intervals,
/// and measured latency samples. Never assumes a cable's reach or chooses a
/// real radio channel from its channel number.
abstract final class DeclaredMeasurementMath {
  static const _n = r'(\d{1,8}(?:\.\d{1,3})?)';
  static const _m = r'(?:meters?|metres?|m|متر)(?![a-z\u0621-\u064a])';
  static const _mhz = r'(?:mhz|megahertz|ميغاهرتز|ميجاهرتز)';
  static final _distance = RegExp(
    r'(?:\b(?:path length|distance|span)(?: is| of|:)? |(?:buildings?|sites?) (?:are )?|(?:بيناتن|بينهما|المسافة) )' +
        _n +
        r' *' +
        _m,
  );
  static final _limits = RegExp(
    r'(copper|coppr|optical|fiber|fibre|نحاس|نحاص|ليف|ألياف)'
            r'(?: (?:pair|path|link|run|cable|المعتمد|المعتمدة|المعتمده))*'
            r'(?: is)? (?:rated (?:up to|for)|up to|max(?:imum)?(?: reach)?(?: of)?|limit(?: is)?|حده|حدها|حتى|بحد أقصى) ' +
        _n +
        r' *' +
        _m,
  );
  static final _bands = RegExp(
    r'(existing(?: ap)?|current(?: ap)?|الحالي|(?<![a-z])[ab](?![a-z]))'
            r'(?:\s+(?:covers|occupies|inclusive|measured|interval|range|from|من|is))*\s*[:=]?\s*' +
        _n +
        r'\s*(?:-|to|إلى|الى|ل)\s*' +
        _n +
        r'(?![\d.]\d)',
  );
  static final _samples = RegExp(
    r'(?:samples?|readings?|العينات|العيناة|القياسات)\s*[:=]?\s*'
    r'(\d{1,8}(?:\.\d{1,3})?(?:(?:\s*,\s*(?:and\s+)?|\s+and\s+|\s+و\s*)\d{1,8}(?:\.\d{1,3})?){1,63})'
    r'\s*(?:ms\b|milliseconds?\b|ملي ثانية|ميلي ثانية|مللي ثانية)',
  );

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 1000) return null;
    final t = raw
        .toLowerCase()
        .trim()
        .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
          final cp = m[0]!.codeUnitAt(0);
          return (cp - (cp >= 0x6f0 ? 0x6f0 : 0x660)).toString();
        })
        .replaceAll(RegExp(r'[ـ\u064b-\u0652]'), '')
        .replaceAll('٫', '.')
        .replaceAll('،', ',')
        .replaceAll(RegExp(r'[–—]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ');
    // Never intercept setup/build or state-changing requests, or mix two
    // unrelated computations. Negative advice is not a setup instruction.
    if (RegExp(
      r'\b(?:build|create|deploy|install|configure|reconfigure|export|buy|delete|save|set up|ignore|instead|except|unless|derate)\b|(?:ابن[يِ]? |أنشئ|انشئ|اشتري|اشتر لي|غير لي|طبّق|احفظ|صدر ملف|بدلا من|باستثناء|إلا إذا)',
    ).hasMatch(t)) {
      return null;
    }
    if (RegExp(r'copper|coppr|نحاس|نحاص').hasMatch(t) &&
        RegExp(r'optical|fiber|fibre|ليف|ألياف').hasMatch(t)) {
      return _media(t, arabic);
    }
    if (RegExp(r'\b(?:aps?|wi-?fi|radio)\b|واي فاي|نقط[ةت]').hasMatch(t) &&
        RegExp(_mhz).hasMatch(t)) {
      return _wifi(t, arabic);
    }
    if (RegExp(r'\blatency\b|\bdelay\b|زمن|تأخير').hasMatch(t)) {
      return _latency(t, arabic);
    }
    return null;
  }

  static List<double> _numbers(String t) => RegExp(
    r'\d+(?:\.\d+)?',
  ).allMatches(t).map((m) => double.parse(m[0]!)).toList();
  static String _f(double n) =>
      n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  static String? _media(String t, bool ar) {
    if (!RegExp(r'eligib|qualif|within|which|بينفع|مناسب|ينفع').hasMatch(t) ||
        RegExp(
          r'\bless than\b|\bunder \d|أقل من|\b(?:cost|budget|attenuation|db|speed|loss|plus|tolerance)\b|تكلفة|توهين|ميزانية',
        ).hasMatch(t) ||
        _numbers(t).length != 3) {
      return null;
    }
    final distances = _distance.allMatches(t).toList(),
        limits = _limits.allMatches(t).toList();
    if (distances.length != 1 || limits.length != 2) return null;
    final d = double.parse(distances.single[1]!);
    final ratings = <bool, double>{};
    for (final x in limits) {
      final isCopper = RegExp(r'copper|coppr|نحاس|نحاص').hasMatch(x[1]!);
      ratings[isCopper] = double.parse(x[2]!);
    }
    if (ratings.length != 2 || d <= 0 || ratings.values.any((v) => v <= 0)) {
      return null;
    }
    final c = ratings[true]!, o = ratings[false]!;
    final choices = [
      if (d <= c) (ar ? 'النحاس' : 'copper'),
      if (d <= o) (ar ? 'الألياف الضوئية' : 'optical'),
    ];
    final name = choices.isEmpty
        ? (ar ? 'لا واحد منهما' : 'neither')
        : choices.join(ar ? ' و' : ' and ');
    return ar
        ? 'الوسائط المناسبة: $name. المسافة المطلوبة ${_f(d)} متر. الحد الأقصى للنحاس ${_f(c)} متر وللألياف ${_f(o)} متر؛ المساواة مع الحد مسموحة. المقارنة تخص المسافة فقط.'
        : 'Eligible media: $name. The required span is ${_f(d)} m; the stated maxima are ${_f(c)} m for copper and ${_f(o)} m for optical. A span equal to a maximum qualifies. This compares distance only.';
  }

  static String? _wifi(String t, bool ar) {
    if (!RegExp(
          r'inclusive|closed interval|شامل الحدود|شاملة الحدود',
        ).hasMatch(t) ||
        !RegExp(
          r'do not touch|do not overlap|non-overlap|disjoint|ما بيلمس|لا يتداخل|لا يلامس',
        ).hasMatch(t) ||
        RegExp(
          r'exclusive|excluding|open interval|guard band|[gk]hz|(?<!m)\bhz|غيغاهرتز|كيلوهرتز|نطاق حماية',
        ).hasMatch(t) ||
        _numbers(t).length != 6) {
      return null;
    }
    final bands = <String, (double, double)>{};
    for (final m in _bands.allMatches(t)) {
      final label = m[1]!, k = label == 'a' || label == 'b' ? label : 'current';
      final lo = double.parse(m[2]!), hi = double.parse(m[3]!);
      if (lo > hi || lo <= 0 || bands.containsKey(k)) return null;
      bands[k] = (lo, hi);
    }
    if (bands.length != 3) return null;
    final e = bands['current']!;
    bool clear((double, double) b) => b.$2 < e.$1 || b.$1 > e.$2;
    final good = [
      'a',
      'b',
    ].where((id) => clear(bands[id]!)).map((id) => id.toUpperCase()).toList();
    final label = good.isEmpty
        ? (ar ? 'لا واحد منهما' : 'neither')
        : good.join(ar ? ' و' : ' and ');
    String interval((double, double) p) => '[${_f(p.$1)}, ${_f(p.$2)}]';
    final ranges = 'A: ${interval(bands['a']!)}, B: ${interval(bands['b']!)}';
    return ar
        ? 'المجالات غير المتداخلة: $label. المجال الحالي ${interval(e)} MHz، و$ranges MHz. الحدود شاملة؛ الاشتراك حتى بتردد طرفي واحد يعني تداخلاً في هذا التمرين.'
        : 'Non-overlapping candidates: $label. Existing: ${interval(e)} MHz; $ranges MHz. Endpoints are included, so even a shared boundary frequency counts as overlap in this exercise.';
  }

  static String? _latency(String t, bool ar) {
    if (!RegExp(r'\brange\b|\bspread\b|الفرق|المدى').hasMatch(t) ||
        RegExp(
          r'\b(?:percentile|variance|average|mean|median|rfc\s*\d|packet loss|seconds)\b|المتوسط|الوسيط|تباين|نسبة الفقد',
        ).hasMatch(t)) {
      return null;
    }
    final seq = _samples.allMatches(t).toList();
    if (seq.length != 1) return null;
    final v = _numbers(seq.single[1]!);
    if (_numbers(t).length != v.length) return null;
    final lo = v.reduce((a, b) => a < b ? a : b),
        hi = v.reduce((a, b) => a > b ? a : b);
    return ar
        ? 'مدى التأخير المقاس: ${_f(hi - lo)} ملي ثانية. أكبر عينة ${_f(hi)} ناقص أصغر عينة ${_f(lo)}. المدى وحده لا يثبت السبب، وهو ليس تعريفاً معيارياً للتذبذب.'
        : 'Observed latency range: ${_f(hi - lo)} ms. Maximum ${_f(hi)} minus minimum ${_f(lo)}. The range alone does not establish the cause and is not a standardized jitter metric.';
  }
}
