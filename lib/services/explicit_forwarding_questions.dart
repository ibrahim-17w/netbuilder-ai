/// Read-only conclusions from explicit forwarding tables and link costs.
/// No live observations, project mutation, inference of unspecified devices, or I/O.
abstract final class ExplicitForwardingQuestions {
  static const _ip = r'(?:[0-9]{1,3}\.){3}[0-9]{1,3}';
  static const _mac =
      r'(?:(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}|[0-9a-f]{4}(?:\.[0-9a-f]{4}){2})';
  static const _port =
      r'(?:gigabitethernet|gi(?:g)?|fastethernet|fa|ethernet|eth|te|tengigabitethernet)\s*\d+(?:/\d+){1,2}';
  static RegExp _rx(String p) => RegExp(p, caseSensitive: false, unicode: true);
  static String _fold(String s) => s
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
      .replaceAllMapped(
        RegExp(r'[٠-٩۰-۹]'),
        (m) =>
            ((m[0]!.codeUnitAt(0) -
                    (m[0]!.codeUnitAt(0) >= 0x6f0 ? 0x6f0 : 0x660)))
                .toString(),
      )
      .replaceAll('،', ',')
      .replaceAll('؛', ';');
  static String? answer(String raw, {required bool arabic}) {
    if (raw.isEmpty || raw.length > 16384) return null;
    final s = _fold(raw);
    if (!_rx(
      r'[?؟]|which|wich|what|waht|tell me|determine|identify|calculate|احسب|حدد|أجب|اجب|هل |أي |اي ',
    ).hasMatch(s)) {
      return null;
    }
    // Do not intercept commands to configure or create a topology.
    if (_rx(
      r'(?:^|[.!?؛;]\s*)(?:please\s+)?(?:configure|apply|change|build|create|add|install|اضبط|طبّق|طبق|غيّر|غير|أضف|اضف|أنشئ|انشئ)\s',
    ).hasMatch(s)) {
      return null;
    }
    if (s.contains('/')) {
      final ans = _route(s, arabic) ?? _fdb(s, arabic);
      if (ans != null) return ans;
    }
    if (_rx(r'\bospf\b').hasMatch(s)) return _ospf(s, arabic);
    if (_rx(r'\b(?:stp|rstp|spanning.tree)\b').hasMatch(s)) {
      final ans = _root(s, arabic);
      if (ans != null) return ans;
    }
    return _trunks(s, arabic);
  }

  static int? _addr(String s) {
    final parts = s.split('.');
    if (parts.length != 4) return null;
    var v = 0;
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null ||
          n < 0 ||
          n > 255 ||
          (p.length > 1 && p.startsWith('0'))) {
        return null;
      }
      v = v * 256 + n;
    }
    return v;
  }

  static final _powers = List<int>.generate(33, (k) {
    var p = 1;
    for (var i = 0; i < k; i++) {
      p *= 2;
    }
    return p;
  });
  static String? _route(String s, bool ar) {
    if (!_rx(
      r'next[- ]?hop|longest prefix|القفزة التالية|البادئة الفائزة',
    ).hasMatch(s)) {
      return null;
    }
    // Only consume snapshot notation: CIDR followed by an explicit next-hop IPv4.
    final cidrs = _rx('($_ip)/([0-9]{1,2})(?![0-9])').allMatches(s).toList();
    final rows = _rx(
      '($_ip)/([0-9]{1,2})'
      r'\s*(?:[-=]>|→|via\b|next[- ]hop\s*[:=]?|عبر)\s*'
      '($_ip)(?![0-9])',
    ).allMatches(s).toList();
    if (rows.isEmpty || rows.length != cidrs.length) return null;
    final target = _rx(
      r'(?:addressed to|dest(?:ination)?\s*(?:ip)?\s*(?:[:=]|is|of)?|packet (?:to|for)|وجهتها|وجهته|الوجهة\s*[:=]?)\s*'
      '($_ip)(?![0-9/])',
    ).allMatches(s).toList();
    if (target.length != 1) return null;
    final dst = _addr(target.single[1]!);
    if (dst == null) return null;
    var best = -1;
    var winning = '';
    final hops = <String>{};
    for (final row in rows) {
      final net = _addr(row[1]!);
      final p = int.parse(row[2]!);
      final nh = _addr(row[3]!);
      if (net == null || nh == null || p > 32 || nh == 0 || nh >= 0xe0000000) {
        return null;
      }
      final block = 0x100000000 ~/ _powers[p];
      if (net % block != 0) return null;
      if (net ~/ block != dst ~/ block || p < best) continue;
      if (p > best) {
        best = p;
        winning = '${row[1]}/$p';
        hops.clear();
      }
      hops.add(row[3]!);
    }
    if (hops.isEmpty) {
      return ar
          ? 'لا يوجد مسار مطابق في الجدول المعطى.'
          : 'No matching route in the supplied table.';
    }
    if (hops.length != 1) {
      return ar
          ? 'هناك أكثر من قفزة لنفس البادئة. لا يكفي الجدول لاختيار قفزة واحدة.'
          : 'Several next hops share the winning prefix; this snapshot does not establish a single winner.';
    }
    return ar ? '$winning عبر ${hops.single}.' : '$winning via ${hops.single}.';
  }

  static String _canonicalMac(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^0-9a-f]'), '');
  static String _canonicalPort(String s) => s
      .replaceAll(' ', '')
      .toLowerCase()
      .replaceFirst(RegExp(r'^(?:gigabitethernet|gig|gi)(?=\d)'), 'Gi')
      .replaceFirst(RegExp(r'^(?:fastethernet|fa)(?=\d)'), 'Fa')
      .replaceFirst(RegExp(r'^(?:tengigabitethernet|te)(?=\d)'), 'Te')
      .replaceFirst(RegExp(r'^(?:ethernet|eth)(?=\d)'), 'Eth');
  static String? _fdb(String s, bool ar) {
    if (!_rx(r'unicast|أحادي|احادي|أحادية|احادية').hasMatch(s)) return null;
    final rows = _rx(
      r'\b(\d{1,4})\s+('
      '$_mac'
      r')\s+(?:(?:dynamic|static)\s+)?('
      '$_port'
      ')',
    ).allMatches(s).toList();
    if (rows.isEmpty) return null;
    final scenario = s.substring(rows.last.end);
    final entry = _rx(
      r'(?:enters|ingress(?: port)?\s*[:=]?|دخل.{0,40}?من|ورد.{0,40}?من)\s*('
      '$_port'
      ')',
    ).firstMatch(scenario);
    final vid = _rx(r'\bvlan\s+(\d{1,4})\b').allMatches(scenario).toList();
    final dst = _rx(
      r'(?:for|to|dst|destination|إلى|الى)\s*[:=]?\s*('
      '$_mac'
      ')',
    ).allMatches(scenario).toList();
    if (entry == null || vid.length != 1 || dst.length != 1) return null;
    final vlan = int.parse(vid.single[1]!);
    if (vlan < 1 || vlan > 4094) return null;
    final address = _canonicalMac(dst.single[1]!);
    if (int.parse(address.substring(0, 2), radix: 16).isOdd ||
        address == '000000000000') {
      return null;
    }
    final hits = <String>{};
    for (final r in rows) {
      final v = int.parse(r[1]!);
      if (v < 1 || v > 4094) return null;
      if (v == vlan && _canonicalMac(r[2]!) == address) {
        hits.add(_canonicalPort(r[3]!));
      }
    }
    if (hits.length > 1) return null;
    final incoming = _canonicalPort(entry[1]!);
    if (hits.isEmpty) {
      return ar
          ? 'إغراق ضمن VLAN $vlan على المنافذ المسموح لها بالتمرير، عدا منفذ الدخول.'
          : 'Unknown unicast: flood eligible forwarding ports within VLAN $vlan, except ingress.';
    }
    if (hits.single == incoming) {
      return ar
          ? 'لا يُمرر الإطار: الوجهة على منفذ الدخول نفسه.'
          : 'Filter the frame: destination and ingress port are the same.';
    }
    return ar ? 'يخرج عبر ${hits.single}.' : 'Forward on ${hits.single}.';
  }

  static String? _ospf(String s, bool ar) {
    if (!_rx(
      r'(?:one|same|single|within)\s+(?:ospf\s+)?area|area\s+\d+|منطقة.{0,12}واحدة',
    ).hasMatch(s)) {
      return null;
    }
    if (!_rx(r'cost|csot|تكلف|كلف').hasMatch(s)) return null;
    if (_rx(
      r'external|inter[- ]area|redistribut|نوع خارجي|مسار خارجي|بين مناطق',
    ).hasMatch(s)) {
      return null;
    }
    // Each path must explicitly name its neighboring router and provide all link costs as a numeric list.
    final pattern =
        r'(?:\bvia\s+|عبر\s+)([a-z][\w.-]{0,31})\s*[:,]?\s*(?:(?:the\s+)?(?:outgoing\s+)?(?:(?:link|lnik)\s+)?(?:costs?|csots?)\s*(?:are|is|:|=)?|they\s+are|(?:تكلف[ةه]|كلف[ةه]|تكلفتهما|كلفتهما)(?:\s+الوصلتين)?\s*[:=]?)\s*([0-9]+(?:\s*(?:then|and|plus|ثم|و|[+,])\s*[0-9]+)*)';
    final rows = _rx(pattern).allMatches(s).toList();
    final mentions = _rx(
      r'(?:\bvia\s+|عبر\s+)[a-z][\w.-]{0,31}',
    ).allMatches(s).length;
    if (rows.length < 2 || rows.length != mentions) return null;
    final costs = <String, int>{};
    for (final row in rows) {
      // Reject a partly recognized list (e.g. "costs 2 then unknown").
      if (_rx(
        r'^\s*(?:then|and|plus|ثم|\+)\s*\S',
      ).hasMatch(s.substring(row.end))) {
        return null;
      }
      final nums = _rx(
        r'\d+',
      ).allMatches(row[2]!).map((m) => int.tryParse(m[0]!)).toList();
      if (nums.any((n) => n == null || n < 1 || n > 65535)) return null;
      final name = row[1]!;
      if (costs.keys.any((k) => k.toLowerCase() == name.toLowerCase())) {
        return null;
      }
      costs[name] = nums.fold<int>(0, (sum, n) => sum + n!);
    }
    final minimum = costs.values.reduce((a, b) => a < b ? a : b);
    final winners = costs.entries
        .where((e) => e.value == minimum)
        .map((e) => e.key)
        .join(', ');
    final tied = costs.values.where((x) => x == minimum).length > 1;
    final multipath = _rx(
      r'ecmp\s+(?:is\s+)?enabled|ecmp\s+مفعل|تفعيل\s+ecmp|equal.cost multipath (?:is )?enabled',
    ).hasMatch(s);
    if (tied && !multipath) {
      return ar
          ? 'المسارات $winners متساوية بتكلفة $minimum. عدد المسارات التي ستثبت يعتمد على إعداد ECMP.'
          : 'Equal-cost candidates: $winners, total $minimum. Installed paths depend on ECMP settings.';
    }
    return ar
        ? 'القفزة التالية: $winners. مجموع التكلفة $minimum.'
        : 'Next hop(s): $winners. Total cost: $minimum.';
  }

  static String? _root(String s, bool ar) {
    if (!_rx(r'\broot\b|الجذر').hasMatch(s)) return null;
    final data = _rx(
      r'\b([a-z][a-z0-9_-]{0,30})\s*:\s*(?:configured\s+)?(?:bridge\s+)?(?:priority|الأولوية|الاولوية|الاولويه|الأولويه)\s*[:=]?\s*(\d{1,5})\s*[,;]?\s*(?:و?(?:عنوان\s*)?mac(?:\s+هو)?\s*[:=]?\s*)('
      '$_mac'
      ')',
    ).allMatches(s).toList();
    final macCount = _rx(_mac).allMatches(s).length;
    if (data.length < 2 || data.length != macCount) return null;
    final rows = <({String name, int priority, String mac})>[];
    for (final r in data) {
      final p = int.parse(r[2]!);
      final mac = _canonicalMac(r[3]!);
      if (p > 61440 ||
          p % 4096 != 0 ||
          mac == '000000000000' ||
          int.parse(mac.substring(0, 2), radix: 16).isOdd) {
        return null;
      }
      if (rows.any(
        (e) => e.name.toLowerCase() == r[1]!.toLowerCase() || e.mac == mac,
      )) {
        return null;
      }
      rows.add((name: r[1]!, priority: p, mac: mac));
    }
    rows.sort((a, b) {
      final p = a.priority.compareTo(b.priority);
      return p == 0 ? a.mac.compareTo(b.mac) : p;
    });
    final win = rows.first.name;
    final tie = rows[0].priority == rows[1].priority;
    return ar
        ? (tie
              ? '$win: أصغر عنوان MAC بعد تعادل الأولوية.'
              : '$win: أصغر قيمة عددية للأولوية.')
        : (tie
              ? '$win: lower MAC address after a priority tie.'
              : '$win: lowest numerical bridge priority.');
  }

  static String? _trunks(String s, bool ar) {
    if (!_rx(r'\btrunks?\b|وصلات الجذع').hasMatch(s) ||
        !_rx(r'\bvlan').hasMatch(s)) {
      return null;
    }
    if (!_rx(r'allow|permitted|tagged|السماح|موسوم').hasMatch(s)) return null;
    // An explicit sequence of per-hop allowed lists. No assumption about live forwarding when a link might be blocked.
    if (_rx(r'\bblocked\b|\bdown\b|محجوب|متوقف|محظور').hasMatch(s)) return null;
    const item = r'[0-9]{1,4}(?:\s*-\s*[0-9]{1,4})?';
    const list = '$item(?:\\s*,\\s*$item)*';
    final all = _rx(
      '(:|=)\\s*($list(?:\\s*\\|\\s*$list)+)(?=\\s*(?:[.!?؟;\\n]|\$))',
    ).allMatches(s).toList();
    if (all.length != 1) return null;
    Set<int>? intersection;
    for (final chunk in all.single[2]!.split('|')) {
      final vlans = <int>{};
      for (final token in chunk.split(',')) {
        final ends = token.split('-').map((p) => int.parse(p.trim())).toList();
        final start = ends.first, end = ends.last;
        if (start < 1 || end > 4094 || start > end) return null;
        for (var v = start; v <= end; v++) {
          vlans.add(v);
        }
      }
      intersection = intersection == null
          ? vlans
          : intersection.intersection(vlans);
    }
    if (intersection == null) return null;
    if (intersection.isEmpty) {
      return ar
          ? 'لا توجد أي VLAN مشتركة بين جميع الوصلات.'
          : 'No VLAN is permitted across all links.';
    }
    final ids = intersection.toList()..sort();
    // Preserve long contiguous results compactly, rather than returning thousands of integers.
    final runs = <String>[];
    for (var i = 0; i < ids.length;) {
      final start = ids[i];
      int last = start;
      while (++i < ids.length && ids[i] == last + 1) {
        last = ids[i];
      }
      runs.add(start == last ? '$start' : '$start-$last');
    }
    return 'VLAN: ${runs.join(', ')}.';
  }
}
