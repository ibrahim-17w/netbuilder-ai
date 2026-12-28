/// Read-only wiring advice: a workforce total is not an at-once seat count.
abstract final class PeakWiredSeats {
  static const _n = r'(\d{1,6}(?:\.\d{1,3})?)';
  static final _numbers = RegExp(r'(?<![a-z0-9])\d+(?:\.\d+)?(?![a-z0-9])');

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 620) return null;
    final t = _normalize(raw);
    if (!RegExp(r'[?؟]').hasMatch(t) ||
        RegExp(
          arabic
              ? r'(?:^|[.!؟]\s*|وبعدين\s+)(?:ابني|أنشئ|صمم|صدر|اعمل\s+(?:مخطط|شبكة))|(?:اريد|بدي)\s+(?:تبني|تعمل\s+شبكة|تطلب\s+سويتش)'
              : r'(?:^|[.!?]\s*|\b(?:and|then|also)\s+)(?:please\s+)?(?:build|generate|configure|export|order|purchase|install)\b|\b(?:i want|need|ask you)\s+(?:you\s+)?to\s+(?:build|generate|configure|export|order|purchase|install)\b',
        ).hasMatch(t)) {
      return null;
    }
    final wants = RegExp(
      arabic
          ? r'(?:كم|قديش)\s+(?:مقعد(?:ا)?|مقاعد|مكتب|مكاتب)(?:\s+سلكي(?:ة)?)?'
          : r'\b(?:how many|hwo many|what(?:\s+whole)?)\b.{0,38}\b(?:seats?|desks?|workstations?)\b',
    ).hasMatch(t);
    if (!wants) return null;
    final pct = _one(
      RegExp(_n + (arabic ? r'\s*(?:%|بالمية|بالمئة)' : r'\s*(?:%|percent\b)')),
      t,
    );
    final forecast = RegExp(
      arabic
          ? r'يزيد|زيادة|نمو|هامش'
          : r'\b(?:rise|grow(?:th)?|increase|more|cushion|headroom)\b',
    ).hasMatch(t);
    if (pct == null ||
        !forecast ||
        RegExp(
          arabic
              ? r'(?:بين|حوالي|تقريبا)\s+\d|(?:نقص|خصم)\s+\d|\d.{0,18}(?:واط|ميغابت)'
              : r'\b(?:between|about|roughly|at least|up to)\s+\d|\b(?:discount|decrease|fewer|lower)\b|\d\s*%\s+(?:more\s+)?(?:power|bandwidth|speed|cost|sales)\b',
        ).hasMatch(t)) {
      return null;
    }
    final percent = pct[1]!;
    final shifts = RegExp(
      arabic ? r'ورديات|عورديات|مناوب|شفتات' : r'\b(?:shifts?|rotates?)\b',
    ).hasMatch(t);
    final rounds = RegExp(
      arabic
          ? r'التقريب|تقريب|عدد صحيح'
          : r'\bround(?:ed|ing)?\s+up\b|\bwhole\b',
    ).hasMatch(t);
    final totalNumbers = _numbers.allMatches(t).length;
    final peak = _one(
      RegExp(
        arabic
            ? r'(?:وقت\s+الذروة|بس(?:اعة)?\s+الذروة|بنفس\s+الوقت|بوقت\s+واحد)\s+(\d{1,5})\s+(?:شخص|موظف|فني)(?:ا|ين)?\s+(?:و)?كل\s+واحد\s+(?:بده|بدو|يحتاج|بحاجة إلى)\s+(?:مقعد|مكتب)\s+سلكي'
            : r'\b(?:at (?:the )?(?:busiest (?:moment|time)|peak)|at once|simultaneously|concurrently)\s+(\d{1,5})\s+(?:people|users?|employees?|staff|staffers?|workers?)\s+(?:each\s+)?(?:need|require|use)\s+(?:a\s+)?(?:separate\s+|dedicated\s+|their own\s+)?(?:wired|cabled)\s+(?:seat|desk|workstation)s?\b',
      ),
      t,
    );
    final staff = _one(
      RegExp(
        arabic
            ? r'(\d{1,5})\s+(?:موظف|شخص|عامل|فني)(?:ا|ين)?(?:\s+موزعين)?\s+(?:ع|على\s+)?ورديات'
            : r'\b(\d{1,5})\s+(?:people|users?|employees?|staff|workers?)\s+(?:spread\s+)?(?:across|over|in|on)\s+(?:different\s+)?shifts?\b',
      ),
      t,
    );
    if (shifts &&
        peak != null &&
        rounds &&
        totalNumbers == (staff == null ? 2 : 3) &&
        peak.end < pct.start) {
      final concurrent = int.parse(peak[1]!);
      if (concurrent <= 0 ||
          (staff != null && concurrent > int.parse(staff[1]!))) {
        return _ask(arabic);
      }
      final result = _grow(concurrent, percent);
      if (result == null) return null;
      return arabic
          ? '$result مقعد سلكي متزامن: احسب $concurrent وقت الذروة × (1 + $percent ÷ 100) وقرب لفوق. ما منحسب مجموع موظفي الورديات، وما اخترت أجهزة.'
          : '$result concurrent wired seats: use $concurrent at peak × (1 + $percent ÷ 100), rounded up. Do not size from the all-shift headcount. No equipment selected.';
    }

    final drawing = RegExp(
      arabic
          ? r'المخطط الهندسي|على المخطط|عالمخطط|رسم هندسي'
          : r'\b(?:architect|architectural|drawing|floor plan)\b',
    ).hasMatch(t);
    final ownConnection = RegExp(
      arabic
          ? r'كل\s+مكتب.{0,32}(?:كبل\s+شبكة|مقبس|منفذ).{0,12}(?:لحاله|خاص|واحد)'
          : r'\b(?:each|every)\s+(?:future\s+)?desk\b.{0,40}\b(?:own|one|single)\s+(?:ethernet|network)\s+(?:socket|jack|lead|connection|cable)\b',
    ).hasMatch(t);
    final drawingBase = _one(
      RegExp(
        arabic
            ? r'(?:بدنا|عنا|عندي|لدينا)\s+(\d{1,5})\s+(?:مكتب|مكاتب|مقعد|مقاعد)\s+سلكي(?:ة)?'
            : r'\b(?:we (?:currently )?(?:need|have)|there are|current count is)\s+(\d{1,5})\s+(?:wired|cabled)\s+(?:desks?|seats?|workstations?)\b',
      ),
      t,
    );
    if (!shifts &&
        drawing &&
        ownConnection &&
        drawingBase != null &&
        rounds &&
        totalNumbers == 2 &&
        drawingBase.end < pct.start) {
      final current = int.parse(drawingBase[1]!);
      if (current <= 0) return null;
      final result = _grow(current, percent);
      if (result == null) return null;
      return arabic
          ? 'حط $result مكتب سلكي على المخطط: $current × (1 + $percent ÷ 100)، مع التقريب لفوق. لكل مكتب نقطة Ethernet واحدة. هاد تقدير للرسم، مو اختيار سويتش أو طلب شراء.'
          : 'Put $result wired desks on the drawing: $current × (1 + $percent ÷ 100), rounded up. Allow one Ethernet outlet per desk. This is a drawing quantity, not switch selection or an equipment order.';
    }
    final missing = RegExp(
      arabic
          ? r'(?:ما بعرف|بعرف|المعروف).{0,15}(?:العدد الكلي|عدد الموظفين)|ما حسبنا.{0,16}(?:المقاعد|المكاتب)'
          : r'\bonly (?:the )?(?:total |overall )?(?:staff|headcount|workforce)(?: count)? is known\b|\b(?:haven.t|have not)\s+(?:counted|measured)\s+(?:the\s+)?(?:wired|simultaneous|physical)\s+(?:desks?|seats?)\b',
    ).hasMatch(t);
    if (shifts && missing && peak == null) return _ask(arabic);
    return null;
  }

  static String _ask(bool ar) => ar
      ? 'كم مكتب سلكي فعلي رح يكون موصول بنفس الوقت عند الذروة؟ عدد الموظفين بكل الورديات ومتطوعي الواي فاي ما بيحدد هالعدد. بعد ما تعطيني هالعدد بطبق نسبة النمو.'
      : 'How many physical wired desks need to be connected at the same time at the busiest point? The total staff across shifts and phone-only volunteers do not establish that number. Apply growth only after the peak wired-seat count is known.';
  static String? _grow(int base, String growth) {
    final p = growth.split('.');
    final unit = BigInt.from(10).pow(p.length == 2 ? p.last.length : 0);
    final percent = BigInt.parse(p.join());
    if (percent > BigInt.from(1000) * unit) return null;
    final denom = BigInt.from(100) * unit;
    return ((BigInt.from(base) * (denom + percent) + denom - BigInt.one) ~/
            denom)
        .toString();
  }

  static RegExpMatch? _one(RegExp p, String t) {
    final m = p.allMatches(t).take(2).toList();
    return m.length == 1 ? m.single : null;
  }

  static String _normalize(String t) => t
      .toLowerCase()
      .trim()
      .replaceAll('٪', '%')
      .replaceAll('٫', '.')
      .replaceAll('ـ', '')
      .replaceAll('’', "'")
      .replaceAll('موضف', 'موظف')
      .replaceAll('مكااتب', 'مكاتب')
      .replaceAll('كيبل', 'كبل')
      .replaceAll('كابل', 'كبل')
      .replaceAll('شبكه', 'شبكة')
      .replaceAll(RegExp(r'\bwierd\b'), 'wired')
      .replaceAll(RegExp(r'\bpeple\b'), 'people')
      .replaceAll(RegExp(r'\bseets\b'), 'seats')
      .replaceAll(RegExp(r'\bstaf\b'), 'staff')
      .replaceAll(RegExp(r'\barchtect\b'), 'architect')
      .replaceAll(RegExp(r'\bcushon\b'), 'cushion')
      .replaceAll(RegExp(r'[\u064b-\u0652]'), '')
      .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
      });
}
