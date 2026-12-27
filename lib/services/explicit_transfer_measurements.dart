/// Read-only dimensional arithmetic. A nominal link rate alone does not
/// establish how fast payload was delivered; never mutate or invent a plan.
abstract final class ExplicitTransferMeasurements {
  static final _q = RegExp(
    r'(?<![\w.,+\-/])(\d{1,12}(?:\.\d{1,6})?)\s*((?:decimal\s+)?(?:[kmgt]?i?[b](?:ps|/s)?|[kmgt]bits?\s*/\s*s|(?:kilo|mega|giga|tera)?(?:bytes?|bits?)(?:\s+(?:per|a|each)\s+second)?|(?:[كک]يلو|مي[غجك]ا|[غج]ي[غج]ا|تيرا)?\s*(?:بايت(?:ات)?|بت))(?:\s*(?:/\s*(?:ثاني[ةه]|ث)|في\s+الثاني[ةه]|بالثاني[ةه]))?|milliseconds?|msec|ms|seconds?|secnds|secs?|s|minutes?|mins?|hours?|hrs?|h|مللي\s*ثاني[ةه]|ميلي\s*ثاني[ةه]|ثاني[ةه]|ثوان(?:ي)?|دقيق[ةه]|دقائق|ساعات|ساع[ةه])(?![A-Za-z\u0621-\u064a\d/])',
    caseSensitive: false,
  );
  static final _task = RegExp(
    r'\b(?:build|configure|export|deploy|create|delete|change|install|apply|simulate|reserve)\b|(?:انشئ|احذف|ابني|انشاء|تثبيت|تصدير|اضبط|قم بتغيير)',
  );
  static final _context = RegExp(
    r'\b(?:file|wan|link|network|netwrok|copy|backup|send|sending|transfer|tranfer|receiver|throughp(?:u)?t|payload|goodput|download|upload)\b|(?:الملف|ملف|الشبك[هة]|التحميل|النقل|نقل|الرابط|البيانات|استقبلنا|وصل)',
  );
  static final _ask = RegExp(
    r'[?؟]|\b(?:how|what|compute|calculate|determine|give|find|time needed|time required)\b|(?:كم|احسب|ما (?:سرع|زمن|مدة|معدل)|هل يمكن)',
  );
  static final _timeAsk = RegExp(
    r'\bhow (?:many (?:seconds?|secnds|minutes?|hours?)|long)|(?:transfer|copy|tranfer) (?:time|duration)|(?:time|duration) (?:required|needed|to (?:copy|transfer))|(?:كم (?:ثاني[ةه]|دقيق[ةه]|ساعة)|ما (?:زمن|مد[ةه])|زمن (?:النقل|نقله)|وقت (?:النقل|نقله))',
  );
  static final _rateAsk = RegExp(
    r'\b(?:throughput|throughpt|goodput|transfer rate|average rate|payload rate)\b|(?:سرع[ةه] (?:البيانات|النقل)|معدل (?:النقل|البيانات)|السرعة الفعلي[ةه])',
  );
  static final _missing = RegExp(
    r'\b(?:not (?:given|known|stated|measured|specified)|missing|unspecified|unknown|no measured throughput|no measured throughpt|size only|(?:have|know) only the (?:file )?size|without (?:a |the )?(?:rate|speed|bandwidth))\b|(?:لم (?:تذكر|تحدد)|لا (?:اعرف|نعرف)|غير (?:معروف|مذكور|محدد)|(?:حجم|حجمم) الملف فقط|دون معرف[هة])',
  );
  static final _measured = RegExp(
    r'\b(?:payload|sustains?|sustained|delivering|delivered|measured|goodput|effective|usable|observed|actual|ideal|theoretical|no overhead|ignore overhead|excluding overhead|line rate)\b|(?:الفعلي|فعلي|مقاس|تجاهل|نظري|مثالي|دون (?:اي )?(?:حمل|ترويسات))',
  );
  static final _unsupported = RegExp(
    r'[%٪]|\b(?:nominal|rated|advertised|versus|compared|instead of|times faster|round trip|rtt|half.duplex|compression|compressed|latency|delay|parallel|simultaneous|shared|ethernet frames?|retransmissions?|packets?|per user|plus|minus|up to|less than|greater than|at most|at least)\b|(?:اسمي[ةه]|معلن[ةه]|بالمئ[ةه]|بالتوازي|مشترك|زمن التأخير|بالاضاف[ةه]|اكثر من|اقل من)',
  );
  static String _fold(String s) => s
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      })
      .replaceAll('٫', '.')
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  static String _fmt(double v) => v != 0 && v.abs() < 0.000001
      ? v.toStringAsExponential(4)
      : v == v.truncateToDouble()
      ? v.toStringAsFixed(0)
      : v
            .toStringAsFixed(6)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
  static (String, double)? _classify(String literal) {
    final u = literal.trim().replaceFirst(
      RegExp(r'^decimal\s+', caseSensitive: false),
      '',
    );
    final l = u.toLowerCase();
    if (RegExp(
      r'^(?:milliseconds?|msec|ms|مللي\s*ثاني[هة]|ميلي\s*ثاني[هة])$',
    ).hasMatch(l)) {
      return ('time', 0.001);
    }
    if (RegExp(
      r'^(?:s|seconds?|secnds|secs?|ثاني[ةه]|ثوان(?:ي)?)$',
    ).hasMatch(l)) {
      return ('time', 1);
    }
    if (RegExp(r'^(?:minutes?|mins?|دقيق[ةه]|دقائق)$').hasMatch(l)) {
      return ('time', 60);
    }
    if (RegExp(r'^(?:hours?|hrs?|h|ساعات|ساع[ةه])$').hasMatch(l)) {
      return ('time', 3600);
    }
    final rate = RegExp(
      r'ps$|/|\b(?:per|a|each)\s+second|في\s+الثاني|بالثاني',
    ).hasMatch(l);
    final sym = RegExp(r'^([kKmMgGtT]?)(i?)([bB])(?:ps|/s)?$').firstMatch(u);
    int power = 0;
    bool bytes = false, binary = false;
    if (sym != null) {
      final k = sym[1]!.toLowerCase();
      power = k.isEmpty ? 0 : 'kmgt'.indexOf(k) + 1;
      bytes = sym[3] == 'B';
      binary = sym[2] == 'i';
      if (!bytes && !rate) return null;
    } else {
      power = RegExp(r'^(?:kilo|kbit|[كک]يلو)').hasMatch(l)
          ? 1
          : RegExp(r'^(?:mega|mbit|مي[غجك]ا)').hasMatch(l)
          ? 2
          : RegExp(r'^(?:giga|gbit|[غج]ي[غج]ا)').hasMatch(l)
          ? 3
          : RegExp(r'^(?:tera|tbit|تيرا)').hasMatch(l)
          ? 4
          : 0;
      bytes = l.contains('byte') || l.contains('بايت');
    }
    double mul = bytes ? 8 : 1;
    for (int i = 0; i < power; i++) {
      mul *= binary ? 1024 : 1000;
    }
    return (rate ? 'rate' : 'size', mul);
  }

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 600 || raw.contains('\n')) return null;
    final c = _fold(raw), t = c.toLowerCase();
    if (!_context.hasMatch(t) ||
        !_ask.hasMatch(t) ||
        _task.hasMatch(t) ||
        _unsupported.hasMatch(t)) {
      return null;
    }
    if (RegExp(
      r'(?:\d\s*[-–±]\s*\d|[+\-−]\s*\d|\d[,.]\d{3}[,.]\d|\d(?:[eE][+-]?\d)|\d\s*(?:[x×*]|to)\s*\d)',
    ).hasMatch(t)) {
      return null;
    }
    final amounts = <String, double>{};
    for (final m in _q.allMatches(c)) {
      final dim = _classify(m[2]!);
      if (dim == null || amounts.containsKey(dim.$1)) return null;
      final n = double.tryParse(m[1]!);
      if (n == null || !n.isFinite || n <= 0) return null;
      amounts[dim.$1] = n * dim.$2;
    }
    if (RegExp(r'\d').hasMatch(c.replaceAll(_q, ''))) return null;
    final bits = amounts['size'];
    if (bits == null) return null;
    final s = amounts['time'], bps = amounts['rate'];
    if (_timeAsk.hasMatch(t) &&
        bps == null &&
        s == null &&
        _missing.hasMatch(t)) {
      return arabic
          ? 'لا يمكن تحديد زمن النقل من حجم الملف وحده. ما سرعة النقل الفعلية؟ زمن النقل = الحجم بالبت ÷ السرعة بالبت في الثانية.'
          : 'The file size alone is not enough to determine transfer time. What is the measured payload rate? Time = size in bits / rate in bits per second.';
    }
    if (_timeAsk.hasMatch(t) &&
        s == null &&
        bps != null &&
        _measured.hasMatch(t)) {
      final value = _fmt(bits / bps);
      return arabic
          ? 'زمن النقل: $value ثانية. نقسم حجم البيانات بالبت على معدل النقل المذكور.'
          : 'Transfer time: $value seconds. Divide the file size in bits by the stated bits per second.';
    }
    if (_rateAsk.hasMatch(t) && s != null && bps == null) {
      final value = _fmt(bits / s / 1e6);
      return arabic
          ? 'معدل النقل الفعلي: $value ميغابت في الثانية. قسمنا الحجم بالبت على الزمن المقاس.'
          : 'Average payload goodput: $value Mbps. Divide delivered bits by elapsed seconds and convert to decimal megabits per second.';
    }
    return null;
  }
}
