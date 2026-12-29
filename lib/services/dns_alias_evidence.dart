// Offline, opt-in comparison of two explicitly scoped dig ANSWER captures.
class DnsAliasEvidence {
  static final _marker = RegExp(
    r'^(?:DNS alias trace|تتبع اسم DNS)\s*:?$',
    caseSensitive: false,
  );
  static String? reply(String raw, {required bool arabic}) {
    final nl = raw.indexOf('\n');
    final first = (nl < 0 ? raw : raw.substring(0, nl)).trim();
    if (!_marker.hasMatch(first)) return null;
    String t(String en, String ar) => arabic ? ar : en;
    final help = t(
      'Paste two complete dig replies. Before each, add View: <same client/network view> and At: <UTC time, e.g. 2026-12-29T12:00:00Z>. Keep the QUESTION, ANSWER, flags and SERVER lines. Use IN A or IN AAAA.',
      'ألصق ردَّي dig كاملين. أضف قبل كل رد View: باسم سياق العميل والشبكة، وAt: بوقت UTC مثل 2026-12-29T12:00:00Z. احتفظ بالسؤال والإجابة والأعلام وسطر SERVER. استخدم IN A أو IN AAAA.',
    );
    if (nl < 0 || raw.length > 65536) return help;
    final body = raw.substring(nl + 1);
    final views = RegExp(
      r'^View:[^\r\n]*',
      multiLine: true,
      caseSensitive: false,
    ).allMatches(body).toList();
    if (views.length != 2 ||
        body.substring(0, views.first.start).trim().isNotEmpty) {
      return help;
    }
    final a = _Capture.parse(
      body.substring(views.first.start, views.last.start),
    );
    final b = _Capture.parse(body.substring(views.last.start));
    if (a == null || b == null) {
      return t(
            'Not joined: invalid, incomplete, truncated or unsupported evidence. ',
            'لم يُدمج الردّان: الدليل ناقص أو مقتطع أو غير مدعوم. ',
          ) +
          help;
    }
    if (a.view != b.view || a.server != b.server || a.type != b.type) {
      return t(
        'Not joined: resolver, view or query type differs.',
        'لم يُدمج الردّان: اختلف المحلّل أو سياق الشبكة أو نوع السؤال.',
      );
    }
    final elapsed = b.at.difference(a.at);
    if (elapsed.isNegative || elapsed > const Duration(seconds: 60)) {
      return t(
        'Not joined: capture order or time is incompatible. Capture the pair together, in order, within 60 seconds.',
        'لم يُدمج الردّان: التوقيت أو الترتيب غير مناسب. اجمع الردّين بالترتيب خلال 60 ثانية.',
      );
    }

    String explain(_Walk w) {
      final path = w.names.join(' → ');
      switch (w.kind) {
        case 'addresses':
          return '${t('Observed in the pasted answers: ', 'النتيجة المشاهدة في الردّين: ')}$path → ${w.values.join(', ')}${t('. This does not prove connectivity or the current DNS state.', '. لا تثبت هذه النتيجة إمكانية الاتصال أو حالة DNS الحالية.')}';
        case 'loop':
          return t('Observed alias loop: ', 'حلقة أسماء مستعارة ظاهرة: ') +
              path;
        case 'conflict':
          return t('Conflicting answers at ', 'إجابات متعارضة عند ') +
              w.names.last +
              t(
                '; no single chain is established.',
                '؛ لا يمكن إثبات مسار واحد.',
              );
        default:
          return t(
                'Incomplete alias chain: ',
                'مسار الاسم المستعار غير مكتمل: ',
              ) +
              path +
              t(
                '. No terminal address is shown; this does not establish NXDOMAIN.',
                '. لم يظهر عنوان نهائي؛ وهذا لا يثبت عدم وجود الاسم.',
              );
      }
    }

    final firstWalk = _walk(a.query, a.records);
    if (firstWalk.usedTtls.any((v) => elapsed >= Duration(seconds: v))) {
      return t(
        'Not joined: a required answer TTL expired by the later capture. Recollect both replies.',
        'لم يُدمج الردّان: انتهت صلاحية سجل مطلوب بحلول الرد الثاني. اجمع الردّين مجدداً.',
      );
    }
    if (b.query == a.query) {
      final next = _walk(b.query, b.records);
      if (!firstWalk.sameAs(next)) {
        return t(
          'The two replies to the same question disagree or differ in completeness. No single chain is established.',
          'اختلف الردّان على السؤال نفسه في المحتوى أو الاكتمال، فلا يمكن إثبات مسار واحد.',
        );
      }
      return explain(next);
    }
    if (firstWalk.kind != 'gap' ||
        firstWalk.names.length < 2 ||
        firstWalk.names.last != b.query) {
      return t(
            'Not joined: the second question is not the unresolved target of the first chain. ',
            'لم يُدمج الردّان: السؤال الثاني ليس عن الهدف الناقص في المسار الأول. ',
          ) +
          explain(firstWalk);
    }
    // Only carry forward records reachable in each answer. Unrelated rows in
    // the first reply are not independent evidence for the second question.
    final secondWalk = _walk(b.query, b.records);
    final joined = <String, Set<_Record>>{};
    for (final w in [(firstWalk, a), (secondWalk, b)]) {
      for (final name in w.$1.names) {
        final records = w.$2.records[name];
        if (records != null) (joined[name] ??= {}).addAll(records);
      }
    }
    return explain(_walk(a.query, joined));
  }
}

typedef _Record = ({String type, String data, int ttl});

class _Walk {
  final String kind;
  final List<String> names, values;
  final List<int> usedTtls;
  _Walk(this.kind, this.names, this.values, this.usedTtls);
  bool sameAs(_Walk other) =>
      kind == other.kind &&
      names.join('|') == other.names.join('|') &&
      values.join('|') == other.values.join('|');
}

_Walk _walk(String start, Map<String, Set<_Record>> byOwner) {
  var name = start;
  final visited = <String>{};
  final path = <String>[];
  final ttls = <int>[];
  while (true) {
    path.add(name);
    if (!visited.add(name)) return _Walk('loop', path, [], ttls);
    final rows = byOwner[name] ?? <_Record>{};
    ttls.addAll(rows.map((r) => r.ttl));
    final edges = rows
        .where((r) => r.type == 'CNAME')
        .map((r) => r.data)
        .toSet();
    final addresses = rows
        .where((r) => r.type != 'CNAME')
        .map((r) => r.data)
        .toSet();
    if (edges.length > 1 || (edges.isNotEmpty && addresses.isNotEmpty)) {
      return _Walk('conflict', path, [], ttls);
    }
    if (edges.isEmpty) {
      return _Walk(
        addresses.isEmpty ? 'gap' : 'addresses',
        path,
        addresses.toList()..sort(),
        ttls,
      );
    }
    name = edges.single;
  }
}

class _Capture {
  final String view, server, query, type;
  final DateTime at;
  final Map<String, Set<_Record>> records;
  _Capture(
    this.view,
    this.at,
    this.server,
    this.query,
    this.type,
    this.records,
  );
  static String? _name(String raw) {
    if (!raw.endsWith('.') || raw.length > 254 || raw.length < 2) return null;
    final labels = raw.substring(0, raw.length - 1).split('.');
    if (labels.any(
      (l) => !RegExp(
        r'^[a-zA-Z0-9_](?:[a-zA-Z0-9_-]{0,61}[a-zA-Z0-9_])?$',
      ).hasMatch(l),
    )) {
      return null;
    }
    return raw.toLowerCase();
  }

  static String? _ip(String text, String type) {
    try {
      if (type == 'A') {
        if (!RegExp(
          r'^(?:0|[1-9][0-9]{0,2})(?:\.(?:0|[1-9][0-9]{0,2})){3}$',
        ).hasMatch(text)) {
          return null;
        }
        return Uri.parseIPv4Address(text).join('.');
      }
      if (!text.contains(':') || !RegExp(r'^[a-fA-F0-9:.]+$').hasMatch(text)) {
        return null;
      }
      final bytes = Uri.parseIPv6Address(text);
      return List.generate(
        8,
        (i) => ((bytes[2 * i] << 8) | bytes[2 * i + 1]).toRadixString(16),
      ).join(':');
    } on FormatException {
      return null;
    }
  }

  static _Capture? parse(String text) {
    final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim()).toList();
    String? unique(RegExp re) {
      final matches = lines.map(re.firstMatch).nonNulls.toList();
      return matches.length == 1 ? matches.single.group(1) : null;
    }

    final view = unique(RegExp(r'^View:\s*(\S.{0,95})$', caseSensitive: false));
    final stamp = unique(
      RegExp(
        r'^At:\s*(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)$',
        caseSensitive: false,
      ),
    );
    final at = DateTime.tryParse(stamp ?? '');
    if (view == null ||
        at == null ||
        at.toIso8601String().replaceFirst('.000Z', 'Z') != stamp) {
      return null;
    }
    final server = unique(
      RegExp(r'^;;\s*SERVER:\s*([\da-fA-F:.]+#\d+)(?:\([^)]*\))?(?:\s.*)?$'),
    );
    if (server == null) return null;
    final endpoint = server.split('#');
    final addr = _ip(endpoint[0], endpoint[0].contains(':') ? 'AAAA' : 'A');
    final port = int.tryParse(endpoint[1]);
    if (addr == null || port == null || port < 1 || port > 65535) return null;
    final status = unique(
      RegExp(r'^;;\s*->>HEADER<<-\s*opcode:\s*QUERY,\s*status:\s*(\w+),'),
    );
    if (status != 'NOERROR') return null;
    final flags = unique(RegExp(r'^;;\s*flags:\s*([^;]*);'));
    final count = unique(
      RegExp(r'^;;\s*flags:.*;\s*QUERY:\s*1,\s*ANSWER:\s*(\d+),'),
    );
    final flagList = flags?.trim().split(RegExp(r'\s+')) ?? [];
    if (!flagList.contains('qr') || flagList.contains('tc') || count == null) {
      return null;
    }
    final records = <String, Set<_Record>>{};
    var section = '', qsections = 0, asections = 0, questions = 0, rows = 0;
    String? qname, type;
    for (final line in lines) {
      if (line == ';; QUESTION SECTION:') {
        qsections++;
        section = 'q';
        continue;
      }
      if (line == ';; ANSWER SECTION:') {
        asections++;
        section = 'a';
        continue;
      }
      if (line.startsWith(';;')) {
        section = '';
        continue;
      }
      if (line.isEmpty) continue;
      if (section == 'q') {
        final m = RegExp(
          r'^;\s*(\S+)\s+IN\s+(AAAA|A)$',
          caseSensitive: false,
        ).firstMatch(line);
        if (m == null) return null;
        qname = _name(m[1]!);
        type = m[2]!.toUpperCase();
        questions++;
      } else if (section == 'a') {
        final words = line.split(RegExp(r'\s+'));
        if (words.length != 5 || words[2].toUpperCase() != 'IN') return null;
        final owner = _name(words[0]),
            ttl = int.tryParse(words[1]),
            rt = words[3].toUpperCase();
        if (owner == null ||
            ttl == null ||
            !RegExp(r'^\d+$').hasMatch(words[1]) ||
            ttl > 2147483647 ||
            (rt != 'CNAME' && rt != type)) {
          return null;
        }
        final value = rt == 'CNAME' ? _name(words[4]) : _ip(words[4], rt);
        if (value == null) return null;
        (records[owner] ??= {}).add((type: rt, data: value, ttl: ttl));
        rows++;
      }
    }
    if (qsections != 1 ||
        asections > 1 ||
        questions != 1 ||
        qname == null ||
        type == null ||
        rows != int.tryParse(count)) {
      return null;
    }
    return _Capture(view, at, '$addr#$port', qname, type, records);
  }
}
