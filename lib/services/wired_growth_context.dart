import '../models/chat_message.dart';

/// Read-only sizing. Only the immediately preceding user turn can establish
/// one current wired-seat count; never infer it from an answer or saved plan.
abstract final class WiredGrowthContext {
  static const _num = r'(\d{1,6}(?:\.\d{1,3})?)';
  static final _numbers = RegExp(r'(?<![a-z0-9])\d+(?:\.\d+)?(?![a-z0-9])');
  static final _topology = RegExp(
    r'\b(?:build|configure|deploy|export|generate|install|delete|remove|replace|reroute|vlan|subnet|firewall|pkt|port count)\b|'
    r'ابني|أنشئ|اعمل مخطط|اعمل شبكة|عدل الشبكة|اضبط|صدر|احذف|استبدل|سويتش|راوتر',
  );
  static final _seat = [
    RegExp(r'\b(?:seats?|desks?|workstations?)\b'),
    RegExp(r'مقعد|مقاعد|مكتب|مكاتب'),
  ];

  static String? answer(
    String raw, {
    required bool arabic,
    required Iterable<ChatMessage> history,
    DateTime? now,
  }) {
    final t = _normalize(raw);
    if (t.isEmpty || t.length > 420 || _topology.hasMatch(t)) return null;
    final seats = _seat[arabic ? 1 : 0].hasMatch(t);
    final wired = RegExp(
      arabic ? r'سلكي|ب(?:كبل|كيبل|كابل)' : r'\b(?:wired|cabled|wierd)\b',
    ).hasMatch(t);
    final rate = _one(
      RegExp(
        _num + (arabic ? r'\s*(?:%|بالمية|بالمئة)' : r'\s*(?:%|percent\b)'),
      ),
      t,
    );
    final cushion = RegExp(
      arabic
          ? r'هامش|احتياط|نمو|زيادة|زيد|زود|ضيف|أضف'
          : r'\b(?:cushion|headroom|growth|increase|more|add)\b',
    ).hasMatch(t);
    final missing = RegExp(
      arabic
          ? r'ما (?:حددنا|اتفقنا|قررنا)|لسا|لسه|لم (?:نحدد|نتفق|نقرر)|شو (?:الرقم|ضل|ناقص)'
          : r'\b(?:not (?:picked|set|chosen|decided)|hasn.t (?:picked|set|chosen|decided)|what (?:number|else)|still need|haven.t (?:picked|set|chosen|decided))\b',
    ).hasMatch(t);
    if (rate == null &&
        seats &&
        wired &&
        cushion &&
        missing &&
        RegExp(r'[?؟]').hasMatch(t) &&
        _baseline(t, arabic) != null) {
      return arabic
          ? 'ناقصني بس نسبة النمو أو الاحتياط بالمية حتى احسب عدد المقاعد السلكية.'
          : 'What percentage growth cushion should I use for the current wired desks?';
    }
    if (rate == null ||
        !cushion ||
        _numbers.allMatches(t).length != 1 ||
        RegExp(
          arabic
              ? r'(?:^|[^a-z0-9\u0621-\u064a])(?:مو|مش|ليس|لا\s+(?:تضيف|تزد|تحسب)|ما\s+(?:تضيف|تزيد|وافقوا|وافقو|بدنا زيادة|بدي زيادة)|بلا زيادة|بدل|نقص|انخفاض|خصم|تقريبا|حوالي|بين)(?=$|[^a-z0-9\u0621-\u064a])'
              : r'\b(?:not|don.t|do not|instead|rather|decrease|less|fewer|discount|about|roughly|between|minus)\b',
        ).hasMatch(t)) {
      return null;
    }

    final seatQuestion =
        seats &&
        RegExp(
          arabic
              ? r'كم|قديش|قدش|العدد|احسب|قرب|عدد المقاعد'
              : r'\b(?:how many|hwo many|count|calculate|total|need|rounded|round up)\b',
        ).hasMatch(t);
    final percentOnly = RegExp(
      arabic
          ? r'^(?:طيب[،,]?\s+|هلق\s+|هلأ\s+)?(?:ضيف|أضف|زيد|زود)\s+\d{1,6}(?:\.\d{1,3})?\s*(?:%|بالمية|بالمئة)(?:\s+(?:زيادة|احتياط))?[.!?؟]?$'
          : r'^(?:(?:okay|ok|now)[, ]+\s*)?(?:add|increase by)\s+\d{1,6}(?:\.\d{1,3})?\s*(?:%|percent)(?:\s+(?:growth|headroom))?[.!?]?$',
    ).hasMatch(t);
    if (!seatQuestion && !percentOnly) return null;
    if (RegExp(
      arabic
          ? r'(?:فرع تاني|فرع ثاني|غرفة تانية|موقع تاني|موضوع تاني|غير الموضوع|محل تاني|مكتب تاني)|(?:بالكشك|للكشك)'
          : r'\b(?:another|different|new|second)\s+(?:site|office|branch|room|store|kiosk)\b|\b(?:switch topics|unrelated|different topic)\b|\b(?:for|at|in)\s+(?:the|my|our|a)\s+(?:kiosk|(?:new|remote)\s+(?:room|site|office))\b',
    ).hasMatch(t)) {
      return null;
    }

    final turns = history.toList(growable: false);
    // Some offline callers have already appended the current user turn.
    // Skip that terminal duplicate only, not identical earlier messages.
    final take =
        turns.lastOrNull?.isUser == true && turns.last.text.trim() == raw.trim()
        ? turns.length - 1
        : turns.length;
    final last = turns.take(take).where((m) => m.isUser).lastOrNull;
    final when = DateTime.tryParse(last?.createdAt ?? '');
    final elapsed = when == null
        ? null
        : (now ?? DateTime.now()).difference(when);
    final current =
        last == null ||
            (elapsed != null &&
                (elapsed.isNegative || elapsed > const Duration(minutes: 30)))
        ? null
        : _baseline(
            _normalize(last.text),
            RegExp(r'[\u0600-\u06FF]').hasMatch(last.text),
          );
    if (current == null) {
      if (!seatQuestion) return null;
      return arabic
          ? 'حتى احسب من دون تخمين، على أي عدد حالي من المقاعد السلكية بدك طبق هالنسبة؟ اكتب العدد لهذه الغرفة أو المكتب.'
          : 'What current wired-seat count should I apply that percentage to? Give me the count for this room or office.';
    }
    final val = rate[1]!;
    final parts = val.split('.');
    final unit = BigInt.from(10).pow(parts.length == 2 ? parts.last.length : 0);
    final increment = BigInt.parse(parts.join());
    if (increment > BigInt.from(1000) * unit) return null;
    final denom = BigInt.from(100) * unit;
    final numerator = BigInt.from(current) * (denom + increment);
    final result = (numerator + denom - BigInt.one) ~/ denom;
    if (RegExp(
      arabic
          ? r'(?:بس\s+(?:العدد|عدد\s+المقاعد)|فقط\s+(?:العدد|عدد\s+المقاعد)|(?:العدد|عدد\s+المقاعد)(?:\s+(?:مقرب|المقرب|مدور|المدور))?(?:\s+(?:لفوق|للأعلى))?\s+(?:بس|فقط))'
          : r'\b(?:only|just)\s+(?:the\s+)?(?:rounded\s+)?(?:seat\s+)?(?:count|number)\b',
    ).hasMatch(t)) {
      return result.toString();
    }
    return arabic
        ? '$result مقعد سلكي: $current × (1 + $val ÷ 100) مع التقريب لفوق. منافذ الربط والأجهزة الإضافية بتنحسب لحالها.'
        : '$result wired seats: $current × (1 + $val ÷ 100), rounded up. Count switch uplinks and additional wired devices separately.';
  }

  static int? _baseline(String t, bool ar) {
    if (t.length > 440 ||
        _topology.hasMatch(t) ||
        _numbers.allMatches(t).length != 1 ||
        RegExp(
          ar
              ? r'(?:\sأو\s|\sاو\s|حوالي|تقريبا|يمكن|ما عنا|ما عندنا|ما في|ليس|كان عندنا|كل فرع|فرعين|وردية|بدون كبل|واي فاي)'
              : r'\b(?:or|around|approximately|roughly|maybe|used to|formerly|not(?!\s+(?:picked|set|chosen|decided)\b)|no|neither|wireless|wi-fi|different sites|each site|multiple sites|per shift)\b',
        ).hasMatch(t)) {
      return null;
    }
    final match = _one(
      RegExp(
        ar
            ? r'(?:عنا|عندي|لدينا|بالمكتب|بالغرفة|حاليا|هلأ|هلق|العدد الحالي).{0,36}?\s*(\d{1,5})\s+(?:مكتب|مكاتب|مقعد|مقاعد|مكان|أماكن)\s+(?:سلكي[ة]?|موصول(?:ة)?\s+ب(?:كبل|كيبل|كابل)|ب(?:كبل|كيبل|كابل))'
            : r'\b(?:we (?:currently |already )?have|i (?:currently |already )?have|there are|currently (?:have|seat|hold)|current (?:baseline|inventory)(?: is)?|existing count(?: is)?)\s+(\d{1,5})\s+(?:(?:dedicated|occupied|current)\s+)?(?:wired|cabled|wierd)\s+(?:seats?|desks?|workstations?)\b',
      ),
      t,
    );
    final count = int.tryParse(match?[1] ?? '');
    return count != null && count > 0 ? count : null;
  }

  static RegExpMatch? _one(RegExp p, String t) {
    final a = p.allMatches(t).take(2).toList();
    return a.length == 1 ? a.single : null;
  }

  static String _normalize(String text) => text
      .trim()
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll('٫', '.')
      .replaceAll('٪', '%')
      .replaceAll(RegExp(r'[\u064B-\u0652]'), '')
      .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
      });
}
