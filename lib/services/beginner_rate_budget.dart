/// Read-only arithmetic for novice bitrate, transfer, and growth questions.
abstract final class BeginnerRateBudget {
  static const _n = r'(\d{1,6}(?:\.\d{1,3})?)';
  static const _rateUnit = r'(?:mbps|mbit/s|megabits?\s+per\s+second)';
  static const _arRate =
      r'(?:ميغابت|ميجابت|مغابت)\s+(?:بال(?:ثاني(?:ة|ه))|في\s+الثاني(?:ة|ه))';
  static final _digits = RegExp(r'[\u0660-\u0669\u06f0-\u06f9]');
  static final _incompatibleByteRate = RegExp(
    r'\b(?:MB\s*/\s*s|MBps|MiB\s*/\s*s)\b|megabytes?\s+per\s+second|ميغابايت\s+بالثاني',
  );
  static final _actionOrUncertainty = RegExp(
    r'\b(?:build|export|configure|generate|install|either|maybe|between\s+\d)\b|'
    r'(?:^|\s)(?:تقريبا|تقريباً|صد[ّ]?ر|ابني|ابنِ)(?:\s|$)',
  );

  /// Chat-only, non-mutating path for an explicit wired-seat growth question.
  static String? wiredGrowthAdvice(String raw, {required bool arabic}) {
    final t = raw.trim().toLowerCase();
    if (t.length > 340 ||
        !RegExp(r'[?؟]').hasMatch(t) ||
        _actionOrUncertainty.hasMatch(t) &&
            !RegExp(
              r'\b(?:either|maybe|between)\b|تقريب(?:ا|اً)',
            ).hasMatch(t) ||
        RegExp(
          arabic
              ? r'(?:أنشئ|ابني|ابنِ|اعمل\s+(?:شبكة|مخطط)|صمم|عدّل|عدل|احذف|اضبط|صدّر|نفّذ)'
              : r'\b(?:build|export|configure|generate|install|create|apply|update|replace|change|remove)\b',
        ).hasMatch(t)) {
      return null;
    }
    final target = RegExp(
      arabic
          ? r'(?:كم|قديش)\s+(?:نحتاج\s+|بدنا\s+)?(?:مقعد|مقاعد|أماكن|اماكن)\s+(?:سلكي(?:ة)?|ب(?:كبل|كيبل|كابل))'
          : r'\bhow many\s+(?:simultaneous\s+)?(?:wired|cabled)\s+(?:seats?|places?|desks?|workstations?)\b',
    ).hasMatch(t);
    final increase = RegExp(
      arabic
          ? r'(?:زيادة|يزيد|بيرتفع|يرتفع|النمو).{0,32}(?:%|٪|بالمية|بالمئة|نسبة)'
          : r'(?:%|\bpercent(?:age)?\b).{0,25}\b(?:more|growth|increase|higher)\b|\b(?:growing|growth|increase)\b.{0,20}(?:%|\bpercent(?:age)?\b)',
    ).hasMatch(t);
    final rounds = RegExp(
      arabic
          ? r'(?:قرب|قرّب|التقريب|تقريب|دوّر)\s+(?:لفوق|للأعلى)'
          : r'\bround(?:ing)?\s+(?:the\s+)?(?:future\s+total\s+)?up\b',
    ).hasMatch(t);
    if (!target || !increase || !rounds) return null;
    return answer(raw, arabic: arabic, wiredGrowthOnly: true) ??
        (arabic
            ? 'حتى احسب المقاعد من دون تخمين، أعطني عدد الأشخاص اللي بيستخدموا أجهزة موصولة بكبل بنفس الوقت ونسبة زيادة عددهم المتوقعة عند الذروة.'
            : 'To size the seats without guessing, what is the current number of people using wired computers at the same time, and what percentage will that number grow at peak?');
  }

  /// A single in-flight byte window divided by a measured round trip.
  static String? singleFlowIdealCeiling(String raw, {required bool arabic}) {
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(_digits, (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
        })
        .replaceAll('٫', '.');
    if (t.length > 310 ||
        RegExp(
          r'\b(?:build|export|configure|generate|install|apply|write|script|code)\b|(?:ابني|ولّد|صدّر|اضبط|اكتب)',
        ).hasMatch(t)) {
      return null;
    }
    final window = RegExp(
      arabic
          ? r'في\s+اتص(?:ل)?ال\s+واحد\s+بيقدر\s+يكون\s+معه\s+' +
                _n +
                r'\s+كيلوبايت\s+عشري\s+بالطريق'
          : r'\ba\s+single\s+con{1,2}ection\s+can\s+keep\s+' +
                _n +
                r'\s+decimal\s+kb\s+in\s+flight\b',
    ).firstMatch(t);
    final roundTrip = RegExp(
      arabic
          ? r'زمن\s+الرايح\s+جاي\s+' + _n + r'\s+ملي\s+ثانية'
          : r'\bround\s+trip\s+is\s+' + _n + r'\s+ms\b',
    ).firstMatch(t);
    final question = RegExp(
      arabic
          ? r'من\s+دون\s+ترويسات\s+أو\s+حدود\s+تانية،?\s+قديش\s+السقف\s+النظري\s+بالميغابت\s+بالثانية[؟?]?$'
          : r'\bignoring\s+headers\s+and\s+all\s+other\s+caps,?\s+what\s+is\s+its\s+ideal\s+ceiling\s+in\s+mbps\??$',
    ).firstMatch(t);
    if (window == null ||
        roundTrip == null ||
        question == null ||
        window.end > roundTrip.start ||
        roundTrip.end > question.start ||
        t.substring(roundTrip.end, question.start).trim() != '.') {
      return null;
    }
    final kb = double.parse(window[1]!);
    final ms = double.parse(roundTrip[1]!);
    if (kb <= 0 || ms <= 0) return null;
    final maximum = kb * 8 / ms;
    var formatted = maximum.toStringAsFixed(6);
    while (formatted.endsWith('0')) {
      formatted = formatted.substring(0, formatted.length - 1);
    }
    if (formatted.endsWith('.')) {
      formatted = formatted.substring(0, formatted.length - 1);
    }
    return arabic
        ? 'السقف النظري ≈ **$formatted ميغابت/ثانية**. نحسب ${window[1]} كيلوبايت عشري × 8 ÷ ${roundTrip[1]} ملي ثانية. هذا حد النافذة لاتصال واحد، وليس سرعة مضمونة؛ الاختناق على المسار قد يخفضه.'
        : 'The ideal ceiling is ≈ **$formatted Mbps**: ${window[1]} decimal kB × 8 ÷ ${roundTrip[1]} ms. This is a single-flow window limit, not guaranteed throughput; a path bottleneck could lower it.';
  }

  static String? answer(
    String raw, {
    required bool arabic,
    bool wiredGrowthOnly = false,
    bool transferOnly = false,
  }) {
    if (raw.length > 340 || _incompatibleByteRate.hasMatch(raw)) return null;
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(_digits, (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
        })
        .replaceAll('٪', '%')
        .replaceAll('٫', '.')
        .replaceAll(RegExp(r'\bmegabtis\b'), 'megabits')
        .replaceAll(RegExp(r'\bcamras?\b'), 'cameras')
        .replaceAll(RegExp(r'\bhwo many\b'), 'how many')
        .replaceAll(RegExp(r'\bwhta(?=\s+total)'), 'what')
        .replaceAll('كامرهت', 'كاميرات')
        .replaceAll('بكيبل', 'بكبل')
        .replaceAll(RegExp(r'\bwierd(?=\s+users?)'), 'wired')
        .replaceAll('وات', 'واط')
        .replaceAll('ثانيه', 'ثانية')
        .replaceAll('بالنثانية', 'بالثانية')
        .replaceAll('سرعه', 'سرعة')
        .replaceAll('قدش', 'قديش');
    final directSum = RegExp(
      arabic
          ? r'(?:^|[.!؟]\s*)احسب\s+(?:مجموع|إجمالي|اجمالي)'
          : r'(?:^|[.!?]\s*)(?:add\s+up|sum|calculate)\s+(?:only\s+)?(?:the\s+)?',
    ).hasMatch(t);
    final question = t.contains('?') || t.contains('؟');
    if ((!question && !directSum) ||
        _actionOrUncertainty.hasMatch(t) ||
        RegExp(r'[\d][,.]\d{4,}\b|\b\d{7,}\b|\b\d{1,3},\d{3}\b').hasMatch(t)) {
      return null;
    }
    if (wiredGrowthOnly) return question ? _growth(t, arabic) : null;
    // Lowercased "mb" does not tell us whether the user means bits or bytes.
    final byteOutput =
        arabic ||
        RegExp(r'\bmegabytes?\b', caseSensitive: false).hasMatch(raw) ||
        RegExp(r'\bMB\b').hasMatch(raw);
    final transfer = question && byteOutput ? _transfer(t, arabic) : null;
    if (transferOnly) return transfer;
    final candidates = <String>[
      if (_streams(t, arabic) case final String result) result,
      if (transfer case final String result) result,
      if ((question ? _growth(t, arabic) : null) case final String result)
        result,
    ];
    return candidates.length == 1 ? candidates.single : null;
  }

  static RegExpMatch? _one(RegExp pattern, String text) {
    final matches = pattern.allMatches(text).take(2).toList();
    return matches.length == 1 ? matches.single : null;
  }

  static String _display(double value) =>
      value.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');

  static String? _streams(String t, bool ar) {
    final group = _one(
      RegExp(
        ar
            ? r'(\d{1,4})\s+كامير(?:ا|ات|ة|ه)'
            : r'\b(\d{1,4})\s+(?:(?:security|video|network|ip|poe)\s+)?cameras?\b',
      ),
      t,
    );
    if (group == null ||
        !RegExp(
          ar
              ? r'سوا|بنفس الوقت|مع بعض'
              : r'\b(?:same time|simultaneous(?:ly)?|at once)\b',
        ).hasMatch(t) ||
        !RegExp(
          ar
              ? r'كم\s+(?:ميغابت|ميجابت|مغابت).{0,40}(?:مسج|مسجل)|(?:مجموع|إجمالي|اجمالي).{0,25}(?:فيديو|البث).{0,15}(?:الداخل|الوارد)'
              : r'\b(?:what|how much)\b.{0,55}\b(?:total|aggregate)\b.{0,40}\b(?:bitrate|bit rate|bandwidth)\b|\b(?:add\s+up|sum|calculate)\b.{0,42}\b(?:incoming|received)\s+(?:video\s+)?(?:rates?|bitrate|bit rates?|bandwidth)\b',
        ).hasMatch(t)) {
      return null;
    }
    final rate = _one(
      RegExp(_n + r'\s*' + (ar ? _arRate : _rateUnit + r'\b')),
      t,
    );
    if (rate == null ||
        !(ar
            ? RegExp(
                r'كل\s+(?:كامير(?:ا|ة|ه)|وحد(?:ة|ه)|واحد(?:ة|ه))',
              ).hasMatch(t)
            : RegExp(r'\beach\b|\bper camera\b').hasMatch(t))) {
      return null;
    }
    if (RegExp(r'(?<![0-9.])\d+(?:\.\d+)?(?![0-9.])').allMatches(t).length !=
        2) {
      return null;
    }
    final cameras = int.parse(group[1]!);
    final mbps = double.parse(rate[1]!);
    if (cameras == 0 || mbps <= 0) return null;
    final total = _display(cameras * mbps);
    final rateText = _display(mbps);
    if (ar) {
      return 'الحمل الداخل $total ميغابت بالثانية: $cameras كاميرات × '
          '$rateText ميغابت بالثانية لكل واحدة. هذا حمل الفيديو قبل أي حمل إضافي.';
    }
    return 'Total incoming video bitrate: $total Mbps '
        '($cameras cameras × $rateText Mbps each). Protocol overhead or variable-rate peaks can need more.';
  }

  static String? _transfer(String t, bool ar) {
    // A measured payload rate already excludes transport overhead.
    // A nominal line rate does not prove how many application bytes arrived.
    final asksBytes = RegExp(
      ar
          ? r'(?:كم|قديش)\s+مي(?:غ|ج)ابايت'
          : r'\bhow many\s+(?:decimal\s+)?(?:megabytes?|mb)\b',
    ).hasMatch(t);
    if (!asksBytes ||
        RegExp(
          ar
              ? r'(?:حمل|سرعة).{0,22}(?:متغيّر|متغير)|(?:حتى|حدود)\s+\d|\bmi(?:b|bytes?)\b'
              : r'\b(?:mebibytes?|mib|up to|at least|at most|variable(?: rate)?|bursting)\b',
        ).hasMatch(t)) {
      return null;
    }
    const enPayload =
        r'of\s+(?:application\s+|actual\s+|useful\s+)?(?:payload(?:\s+data)?|useful\s+data|application\s+data)';
    const arPayload =
        r'(?:من|مِن)\s+(?:البيانات(?:\s+الفعلية)?|بيانات\s+التطبيق|الحمولة\s+الفعلية)';
    final rate = _one(
      RegExp(
        _n +
            r'\s*' +
            (ar
                ? r'(?:ميغابت|ميجابت|مغابت)(?:\s+(' +
                      arPayload +
                      r'))?\s+(?:بالثاني(?:ة|ه)|في\s+الثاني(?:ة|ه))'
                : r'(?:megabits?(?:\s+(' +
                      enPayload +
                      r'))?\s+per\s+second\b|mbps\b|mbit/s\b)'),
      ),
      t,
    );
    final time = _one(
      RegExp(
        (ar ? r'(?:لمد(?:ة|ه)|خلال|طوال)\s*' : r'\b(?:for|over|during)\s+') +
            _n +
            (ar ? r'\s+ثاني(?:ة|ه)' : r'\s+seconds?\b'),
      ),
      t,
    );
    if (time == null || rate == null) return null;
    final payloadRate =
        rate[2] != null ||
        RegExp(
          ar
              ? r'سرعة\s+(?:البيانات\s+الفعلية|الحمولة)'
              : r'\b(?:measured|sustained|effective)\s+(?:application\s+)?(?:payload|goodput)(?:\s+(?:rate|throughput))?\b',
        ).hasMatch(t);
    final explicitlyIdeal = RegExp(
      ar
          ? r'تجاهل(?:نا)?\s+(?:الحمل|النفقات)|بدون\s+حمل|من\s+دون\s+حمل|مثالي(?:ة|ه)?'
          : r'\b(?:perfect|ideal|ignore(?: all)? overhead|without(?: any)? overhead|assuming no overhead)\b',
    ).hasMatch(t);
    if (!payloadRate && !explicitlyIdeal) return null;
    // Reject additional quantities rather than silently ignoring a second
    // rate, window, overhead percentage, or pause.
    if (RegExp(r'(?<![0-9.])\d+(?:\.\d+)?(?![0-9.])').allMatches(t).length !=
        2) {
      return null;
    }
    final rateText = rate[1]!, timeText = time[1]!;
    final rateUnits = BigInt.parse(rateText.replaceAll('.', ''));
    final timeUnits = BigInt.parse(timeText.replaceAll('.', ''));
    if (rateUnits == BigInt.zero || timeUnits == BigInt.zero) return null;
    int decimalPlaces(String text) =>
        text.contains('.') ? text.split('.').last.length : 0;
    // 1/8 is exactly 125/1000. Keep the parsed decimals through the
    // multiplication so a small valid transfer does not round down to zero.
    final scale = decimalPlaces(rateText) + decimalPlaces(timeText) + 3;
    final digits = (rateUnits * timeUnits * BigInt.from(125))
        .toString()
        .padLeft(scale + 1, '0');
    final total =
        ('${digits.substring(0, digits.length - scale)}.${digits.substring(digits.length - scale)}')
            .replaceFirst(RegExp(r'\.?0+$'), '');
    final qualifier = ar
        ? (payloadRate
              ? 'على أساس معدل البيانات الفعلية المذكور.'
              : 'بافتراض نقل مثالي بلا حمل إضافي.')
        : (payloadRate
              ? 'using the stated payload rate.'
              : 'assuming the full reported link rate is usable with no overhead.');
    return ar
        ? 'بينتقل $total ميغابايت عشري (MB): $rateText ميغابت بالثانية × $timeText ثانية ÷ 8 بِت لكل بايت، $qualifier'
        : '$total decimal MB cross the link: $rateText Mbps × $timeText s ÷ 8 bits per byte, $qualifier';
  }

  static String? _growth(String t, bool ar) {
    final roundUp = RegExp(
      ar
          ? r'(?:قرب|قرّب|دوّر|التقريب|تقريب)\s+(?:لفوق|للأعلى)'
          : r'\bround(?:ing)?\s+(?:the\s+)?(?:future\s+total\s+)?up\b',
    ).hasMatch(t);
    if (!roundUp ||
        RegExp(
          ar
              ? r'(?:نقص|انخفاض|خصم|وينخفض|ينزل|أقل|اقل|لكل وردية|بكل وردية)'
              : r'\b(?:decrease|decline|discounts?|fewer|less|per shift|in shifts)\b',
        ).hasMatch(t) ||
        RegExp(r'(?<![0-9.])\d+(?:\.\d+)?(?![0-9.])').allMatches(t).length !=
            2) {
      return null;
    }

    final users = _one(
      RegExp(
        ar
            ? r'(\d{1,5})\s+(?:مستخدم(?:ين)?|شخص|أشخاص|اشخاص|مقعد|مقاعد)\s+(?:سلكي(?:ة|ين|ون)?|ب(?:كبل|كيبل|كابل)|(?:على|مع|بيستخدموا)\s+(?:أجهزة\s+)?كمب(?:ي)?وتر(?:ات)?\s+(?:ب(?:كبل|كيبل|كابل)|موصول(?:ة)?\s+ب(?:كبل|كيبل|كابل)))'
            : r'\b(\d{1,5})\s+(?:(?:wired|cabled)\s+(?:users?|people|desks?|seats?|workstations?)|(?:people|users?|students?|employees?|staff)\s+(?:using|on|at|with)\s+(?:wired|cabled|wierd)\s+(?:computers?|computrs|desks?|pcs?|workstations?))\b',
      ),
      t,
    );
    final growth = _one(
      RegExp(
        (ar
                ? r'(?:يزيدوا|زيادة|يزيد|بيرتفع(?:وا)?)\s*'
                : r'\b(?:expect|expects|expecting|grow by|grows by|will grow by|plan for)\s+(?:a\s+)?') +
            _n +
            (ar
                ? r'\s*(?:%|بالمية|بالمئة)'
                : r'\s*%\s*(?:more|growth|increase)\b'),
      ),
      t,
    );
    if (users == null || growth == null || users.end > growth.start) {
      return null;
    }
    if (RegExp(
      ar
          ? r'^\s+(?:من\s+)?(?:لل)?(?:كهربا|الكهربا|الطاقة|طاقة|التكلفة|السرعة|سرعة|الحمل|الفيديو|البث)'
          : r'^\s+(?:(?:in|for|of)\s+)?(?:electricity|power|capacity|bandwidth|speed|storage|cost|discount|revenue|sales|cameras?|printers?|switches?)\b',
    ).hasMatch(t.substring(growth.end))) {
      return null;
    }
    final base = int.parse(users[1]!);
    final parts = growth[1]!.split('.');
    final f = parts.length == 2 ? parts.last : '';
    var scale = 1;
    for (var i = 0; i < f.length; i++) {
      scale *= 10;
    }
    final denominator = 100 * scale;
    final percentage = int.parse(parts.first) * scale + (int.tryParse(f) ?? 0);
    if (base < 1 || percentage > 1000 * scale) return null;
    final numerator = base * (denominator + percentage);
    final seats = (numerator + denominator - 1) ~/ denominator;
    final percent = growth[1]!;
    return ar
        ? 'حضّر $seats أماكن للمستخدمين السلكيين: $base × (1 + $percent ÷ 100) مع التقريب لفوق. إذا لكل مستخدم وصلة واحدة، احسب منافذ الربط والأجهزة الإضافية لحالها.'
        : 'Budget for $seats wired users after rounding up: $base × (1 + $percent ÷ 100). This is a user count; count network uplinks and any extra wired devices separately.';
  }
}
