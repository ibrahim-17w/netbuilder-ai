import 'network_tools.dart';

/// Exact answers for self-contained planning exercises. Nothing is read from or
/// written to the open plan. Incomplete or mixed requests are left to the
/// normal chat/planning routes.
class ExplicitServiceQuestions {
  static const _quad = r'(?:[0-9]{1,3}\.){3}[0-9]{1,3}';
  static const _between = r'\s*(?:through|to|until|الي|حتي|[-–—])\s*';
  static const _seconds = r'(?:seconds?\b|secs?\b|ثانية|ثوان(?:ي)?)';
  static final _address = RegExp(
    r'(?<![0-9a-z./-])'
    '$_quad'
    r'(?![0-9a-z-]|\.[0-9])',
  );
  static final _cidr = RegExp(
    r'(?<![0-9a-z./-])'
    '$_quad'
    r'/[0-9]{1,2}(?![0-9a-z/-]|\.[0-9])',
  );

  static final _mutations = RegExp(
    r'\b(?:build|create|configure|deploy|delete|apply|modify|install|replace|implement|add|remove|update|simulate|export|renumber|assign|allocate|draw|reserve)\b'
    r'|(?:انشئ|انشي|صمم|احذف|اضف|طبق|عدل|غير|ارسم|خصص|احجز|اعد ترقيم)(?:\s|$)',
  );

  static bool _asksForChange(String s) {
    // Ignore explicitly prohibited actions, not later affirmative clauses.
    final readOnly = s.replaceAll(
      RegExp(
        r"\b(?:do not|don.t|never)\s+(?:renumber|draw|build|create|configure|deploy|delete|apply|modify|update|assign|allocate)"
        r"(?:\s+or\s+(?:renumber|draw|build|create|configure|apply|modify|update|assign|allocate))*\b"
        r'|(?:فلا|ولا|لا)\s+(?:تغير|ترسم|تنشئ|تضف|تحذف|تعدل|تخصص|تعد ترقيم)(?=\s|$)',
      ),
      ' ',
    );
    return _mutations.hasMatch(readOnly);
  }

  static String _normalize(String raw) {
    return raw
        .toLowerCase()
        .replaceAllMapped(
          RegExp('[٠-٩۰-۹]'),
          (m) => (m[0]!.codeUnitAt(0) % 16).toString(),
        )
        .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
        .replaceAll(RegExp('[إأآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('adress', 'address')
        .replaceAll('recrod', 'record')
        .replaceAll('onyl', 'only')
        .replaceAll('عناون', 'عنوان')
        .replaceAll('هلل', 'هل')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 1800) return null;
    final s = _normalize(raw);
    if (RegExp('[?؟]').allMatches(s).length != 1) return null;

    if (RegExp(r'\bdhcp\b').hasMatch(s) &&
        RegExp(
          r'\blowest\s+(?:(?:eligible|valid|available|free|ipv4)\s+){1,4}(?:ip(?:v4)?(?: address)?|address)\b|(?:اصغر|ادني)\s+عنوان(?:\s+صالح)?\s+متاح',
        ).hasMatch(s) &&
        RegExp(
          r'\bfirst eligible lease\b|(?:اي|ما هو) عنوان.{0,35}(?:اولا|مؤهل)',
        ).hasMatch(s)) {
      return _dhcp(s, arabic);
    }
    if (_asksForChange(s)) return null;

    if (RegExp(r'\bdns\b').hasMatch(s) &&
        RegExp(r'\bttl\b').hasMatch(s) &&
        RegExp(
          r'\b(?:same query|same question)\b|(?:السؤال|الاستعلام|الطلب) نفسه',
        ).hasMatch(s) &&
        RegExp(
          r'\bcached\b|\bcache\b|السجل المخزن|الذاكرة المؤقتة',
        ).hasMatch(s) &&
        RegExp(
          r'(?:seconds?|time) (?:is |are )?(?:left|remain)|كم.{0,20}(?:متبق|بقي)',
        ).hasMatch(s)) {
      return _dns(s, arabic);
    }

    if (RegExp(
      r'\b(?:overlap(?:ping)?|disjoint|intersect(?:ion)?)\b|تداخل|تقاطع|تتداخل|تتقاطع',
    ).hasMatch(s)) {
      final cidrs = _cidr.allMatches(s).map((m) => m[0]!).toList();
      if (cidrs.length != 2 ||
          _address.allMatches(s).length != 2 ||
          RegExp(
            r'\b(?:wildcard|route summary|aggregate|summarize|ipv6)\b|قناع بديل|تلخيص',
          ).hasMatch(s)) {
        return null;
      }
      final a = NetworkTools.subnet(cidrs[0]),
          b = NetworkTools.subnet(cidrs[1]);
      if (a == null || b == null) return null;
      // For two CIDR blocks, intersection is either empty or the smaller
      // block. Use the normalized network even when given an interface IP.
      final narrower = a.prefix >= b.prefix ? a : b;
      final wider = identical(narrower, a) ? b : a;
      if (!NetworkTools.contains(
        '${wider.network}/${wider.prefix}',
        narrower.network,
      )) {
        return arabic
            ? 'لا يوجد تداخل بين نطاقي العناوين.'
            : 'No address overlap. The two CIDR ranges are disjoint.';
      }
      final intersection = '${narrower.network}/${narrower.prefix}';
      return arabic
          ? 'يوجد تداخل. نطاق التقاطع: $intersection.'
          : 'The ranges overlap. Exact intersection: $intersection.';
    }
    return null;
  }

  static String? _dhcp(String s, bool arabic) {
    final scope = RegExp(
      r'(?:\bdhcp\s+(?:scope|pool)(?:\s+(?:runs|ranges|is|extends))?\s*(?:from|:)|(?:مجال|نطاق)\s+dhcp\s+(?:من|:))\s*('
      '$_quad'
      ')'
      '$_between'
      '('
      '$_quad'
      ')',
    ).allMatches(s).toList();
    if (scope.length != 1 ||
        RegExp(
          r'\b(?:exclusive|ipv6|unknown leases|maybe|possibly|unless)\b|(?:غير شامل|عدا الطرفين|ربما|قد توجد)',
        ).hasMatch(s)) {
      return null;
    }

    // In an explicitly hypothetical calculation, a "reserve A through B"
    // clause can specify exclusions rather than request a plan mutation.
    final reserves = RegExp(
      r'(?:\b(?:reserve|reserved|exclude|excluded)(?:\s+range)?\s*:?\s*|(?:الجزء|النطاق)\s+من\s+)('
      '$_quad'
      ')'
      '$_between'
      '('
      '$_quad'
      r')(?=\s+(?:for|محجوز)|[.;،؛])(?:\s+(?:for\s+(?:fixed|static)\s+(?:equipment|devices)|محجوز))?',
    ).allMatches(s).toList();
    final active = RegExp(
      r'(?:\b(?:the\s+)?only active leases\s*(?:are|:)|والتاجيرات النشطة الوحيدة\s*(?:هي|:)|التاجيرات النشطة الوحيدة\s*(?:هي|:))\s*'
      r'((?:none\b|لا شيء|لا يوجد)|'
      '$_quad'
      r'(?:\s*(?:,|،|and\b|و)\s*'
      '$_quad'
      ')*'
      r')(?=\s*(?:[.;؟،؛?]|$))',
    ).allMatches(s).toList();
    if (reserves.isEmpty || active.length != 1) return null;
    final remainder = s.replaceRange(
      active.single.start,
      active.single.end,
      ' ',
    );
    // Strip the complete matched exclusion clause, not a free-floating
    // "reserve" elsewhere in the request.
    var mutations = remainder;
    for (final r in reserves) {
      mutations = mutations.replaceFirst(r[0]!, ' ');
    }
    if (_asksForChange(mutations)) return null;

    final lo = NetworkTools.ipToInt(scope.single[1]!);
    final hi = NetworkTools.ipToInt(scope.single[2]!);
    if (lo == null || hi == null || lo > hi) return null;

    final blocked = <(int, int)>[];
    for (final r in reserves) {
      final start = NetworkTools.ipToInt(r[1]!),
          end = NetworkTools.ipToInt(r[2]!);
      if (start == null ||
          end == null ||
          start > end ||
          start < lo ||
          end > hi) {
        return null;
      }
      blocked.add((start, end));
    }
    final leases = _address.allMatches(active.single[1]!).toList();
    if (_address.allMatches(s).length !=
            2 + 2 * reserves.length + leases.length ||
        _cidr.hasMatch(s)) {
      return null;
    }
    for (final m in leases) {
      final ip = NetworkTools.ipToInt(m[0]!);
      if (ip == null || ip < lo || ip > hi) return null;
      blocked.add((ip, ip));
    }
    // Skip whole reserved intervals rather than walking an arbitrarily large pool.
    blocked.sort((a, b) => a.$1.compareTo(b.$1));
    var free = lo;
    for (final (start, end) in blocked) {
      if (start > free) break;
      if (end >= free) free = end + 1;
    }
    if (free > hi) {
      return arabic
          ? 'لا يوجد عنوان متاح ضمن المجال المحدد.'
          : 'No eligible address remains in the stated scope.';
    }
    return NetworkTools.intToIp(free);
  }

  static String? _dns(String s, bool arabic) {
    if (!RegExp(
          r'\bno\s+(?:serve[- ]stale|stale serving)(?:,\s*|\s+and\s+)prefetch(?:,\s*|\s+(?:and|or)\s+)(?:(?:or|and)\s+)?(?:earlier\s+)?refresh\b'
          r'|لا تجديد مسبق ولا اعادة جلب ولا تقديم بيانات قديمة',
        ).hasMatch(s) ||
        RegExp(
          r'\b(?:nxdomain|negative cache|ttl cap|different query|unless)\b|(?:استعلام مختلف|تخزين سلبي)',
        ).hasMatch(s)) {
      return null;
    }
    final ttl = RegExp(
      r'\bttl\b\s*(?:(?:of|is|was|تساوي|=|:)\s*)?([0-9]{1,10})\s*' + _seconds,
    ).allMatches(s).toList();
    final elapsed = RegExp(
      r'(?:\bafter\s+|بعد\s+)([0-9]{1,10})\s*' +
          _seconds +
          r'|(?<![0-9.-])([0-9]{1,10})\s*' +
          _seconds +
          r'\s+(?:later|elapsed)\b',
    ).allMatches(s).toList();
    if (ttl.length != 1 ||
        elapsed.length != 1 ||
        RegExp(r'(?<![0-9a-z.])[0-9]+\s*' + _seconds).allMatches(s).length !=
            2) {
      return null;
    }
    final lifespan = int.parse(ttl.single[1]!);
    final passed = int.parse((elapsed.single[1] ?? elapsed.single[2])!);
    if (lifespan > 2147483647 || passed > 4294967295) return null;
    final left = lifespan - passed;
    if (left <= 0) {
      return arabic
          ? 'انتهت صلاحية السجل المخزن. تبقى 0 ثانية؛ على المحلل إجراء استعلام جديد.'
          : 'Expired: 0 seconds remain. The resolver must resolve the query again rather than answer from that cached record.';
    }
    return arabic
        ? 'نعم، السجل المخزن لا يزال صالحًا. تبقى $left ثانية.'
        : 'Yes. The cached record is still valid; $left ${left == 1 ? "second remains" : "seconds remain"}.';
  }
}
