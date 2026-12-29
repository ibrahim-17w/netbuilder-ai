/// Offline, bounded OSPFv2 observations from one link in one capture window.
/// Source: RFC 2328, sections 10.4, 10.5 and 10.6.
abstract final class OspfNeighborPairEvidence {
  static const sample = '''OSPF adjacency pair
Link: R1 Gi0/0 <-> R2 Gi0/1
Window: same capture
R1 Gi0/0 interface: vrf=default pid=1 rid=1.1.1.1 ip=10.0.0.1 area=0 net=broadcast role=DR hello=10 dead=40
R2 Gi0/1 interface: vrf=default pid=70 rid=2.2.2.2 ip=10.0.0.2 area=0 net=broadcast role=DROTHER hello=10 dead=40
R1 Gi0/0 neighbor: vrf=default pid=1 rid=2.2.2.2 ip=10.0.0.2 state=EXSTART
R2 Gi0/1 neighbor: vrf=default pid=70 rid=1.1.1.1 ip=10.0.0.1 state=EXCHANGE''';
  static const _marker = 'ospf adjacency pair';
  static final _link = RegExp(
    r'^Link:\s*([\w.-]{1,48})\s+([\w./-]{1,48})\s*<->\s*([\w.-]{1,48})\s+([\w./-]{1,48})$',
    caseSensitive: false,
  );
  static final _record = RegExp(
    r'^([\w.-]{1,48})\s+([\w./-]{1,48})\s+(interface|neighbor):\s*(.+)$',
    caseSensitive: false,
  );
  static final _field = RegExp(
    r'^([a-z]{1,8})=([\w./-]{1,48})$',
    caseSensitive: false,
  );
  static const _ifKeys = {
    'vrf',
    'pid',
    'rid',
    'ip',
    'area',
    'net',
    'role',
    'hello',
    'dead',
  };
  static const _nbrKeys = {'vrf', 'pid', 'rid', 'ip', 'state'};
  static const _states = {
    'down',
    'init',
    'attempt',
    '2way',
    'exstart',
    'exchange',
    'loading',
    'full',
    'none',
  };

  /// A nonincident is not claimed. A malformed explicit request returns a
  /// bounded guide; values from incomplete or mixed captures are never guessed.
  static String? reply(String raw, {bool arabic = false}) {
    String say(String en, String ar) => arabic ? ar : en;
    if (raw.length > 20000 || !raw.toLowerCase().contains(_marker)) return null;
    final lines = raw.split('\n').map((line) => line.trim()).toList();
    final header = lines.indexWhere((s) => s.toLowerCase() == _marker);
    if (header < 0) return null;
    final guide = say(
      'Use one OSPFv2 link. Copy interface settings and peer-specific neighbor states from both routers at the same time, using the exact interface labels below. Local process IDs and VRF names need not match across routers. Use state=NONE only for an explicitly checked peer that was absent. Example format:',
      'حدّد وصلة OSPFv2 واحدة. انقل إعدادات المنفذين وحالة كل جار من الموجّهين في الوقت نفسه وبنفس تسميات المنافذ. أرقام العمليات وأسماء VRF محلية. استخدم state=NONE فقط إذا تحققت من غياب الجار المعني. مثال:',
    );
    String ask(String en, String ar) => say(en, ar);
    final rows = <(int, String)>[];
    for (var i = 0; i < lines.length; i++) {
      if (i == header || lines[i].isEmpty) continue;
      rows.add((i + 1, lines[i]));
    }
    if (rows.length != 6 ||
        rows[0].$2.length > 256 ||
        rows.any((r) => r.$2.length > 512)) {
      return '$guide\n$sample';
    }
    final link = _link.firstMatch(rows[0].$2);
    if (link == null || rows[1].$2.toLowerCase() != 'window: same capture') {
      return '$guide\n$sample';
    }
    String norm(String id) => id.toLowerCase();
    final a = norm('${link[1]} ${link[2]}'), b = norm('${link[3]} ${link[4]}');
    if (norm(link[1]!) == norm(link[3]!)) {
      return ask(
        'Name two distinct router endpoints.',
        'حدّد موجّهين مختلفين.',
      );
    }
    final records = <String, Map<String, String>>{};
    final refs = <String, int>{};
    for (final row in rows.skip(2)) {
      final m = _record.firstMatch(row.$2);
      if (m == null) return '$guide\n$sample';
      final id = norm('${m[1]} ${m[2]}'), kind = norm(m[3]!);
      final key = '$id $kind';
      if ((id != a && id != b) || records.containsKey(key)) {
        return ask(
          'Which two exact device interfaces form this link? Remove duplicated or unrelated observations.',
          'ما المنفذان المعنيان تحديداً؟ احذف الملاحظات المكررة أو الخاصة بوصلة أخرى.',
        );
      }
      final fields = <String, String>{};
      for (final word in m[4]!.split(RegExp(r'\s+'))) {
        final f = _field.firstMatch(word);
        if (f == null || fields.containsKey(norm(f[1]!))) {
          return '$guide\n$sample';
        }
        fields[norm(f[1]!)] = f[2]!;
      }
      final needed = kind == 'interface' ? _ifKeys : _nbrKeys;
      if (fields.keys.toSet().difference(needed).isNotEmpty ||
          !fields.keys.toSet().containsAll(needed)) {
        return '$guide\n$sample';
      }
      records[key] = fields;
      refs[key] = row.$1;
    }
    if (records.length != 4) return '$guide\n$sample';
    final x = records['$a interface']!,
        y = records['$b interface']!,
        p = records['$a neighbor']!,
        q = records['$b neighbor']!;
    String rowRef(String key) => 'L${refs[key]} ($key)';
    final src =
        '${rowRef('$a interface')}; ${rowRef('$b interface')}; ${rowRef('$a neighbor')}; ${rowRef('$b neighbor')}';
    String report(String en, String ar) =>
        '${say(en, ar)}\n${say("Source rows", "سطور الدليل")}: $src';
    for (final pair in [(x, p), (y, q)]) {
      final i = pair.$1, n = pair.$2;
      final h = _uint(i['hello']!, 65535), d = _uint(i['dead']!, 4294967295);
      if (_uint(i['pid']!, 65535) == null ||
          i['pid'] == '0' ||
          i['pid'] != n['pid'] ||
          i['vrf'] != n['vrf']) {
        return report(
          'Do the interface and neighbor rows on each individual router come from the same local VRF and OSPF process? Recapture the mismatched side.',
          'هل سطرا المنفذ والجار في الموجّه نفسه من نفس VRF والعملية المحلية؟ أعد التقاط الطرف غير المتطابق.',
        );
      }
      if (_ip(i['rid']!) == null ||
          _ip(i['rid']!) == 0 ||
          _ip(i['ip']!) == null ||
          _ip(i['ip']!) == 0 ||
          _ip(n['rid']!) == null ||
          _ip(n['ip']!) == null ||
          _area(i['area']!) == null ||
          h == null ||
          d == null ||
          h == 0 ||
          d == 0 ||
          !_states.contains(_state(n['state']!))) {
        return '$guide\n$sample';
      }
      final network = norm(i['net']!), role = norm(i['role']!);
      if (!(network == 'p2p' && role == 'p2p' ||
          network == 'broadcast' && {'dr', 'bdr', 'drother'}.contains(role))) {
        return report(
          'This comparison supports broadcast (DR/BDR/DROTHER) and point-to-point (p2p) only. What network type and local role does each interface actually report?',
          'تدعم المقارنة هنا broadcast بأدوار DR/BDR/DROTHER وp2p فقط. ما نوع الشبكة والدور الفعلي لكل منفذ؟',
        );
      }
    }
    if (p['rid'] != y['rid'] ||
        q['rid'] != x['rid'] ||
        p['ip'] != y['ip'] ||
        q['ip'] != x['ip'] ||
        x['ip'] == y['ip']) {
      return report(
        'These rows do not identify reciprocal peers with distinct interface IPs. Which neighbor row matches the opposite router ID, interface address and local interface?',
        'لا تحدد هذه السطور جارين متقابلين بعناوين منافذ مختلفة. أي سطر يطابق معرّف الموجّه المقابل وعنوان منفذه والمنفذ المحلي؟',
      );
    }
    final s = _state(p['state']!), t = _state(q['state']!);
    final blockers = <String>[
      if (x['rid'] == y['rid']) 'router ID: ${x['rid']} = ${y['rid']}',
      if (_area(x['area']!) != _area(y['area']!))
        'area: ${x['area']} / ${y['area']}',
      if (x['hello'] != y['hello']) 'Hello: ${x['hello']} / ${y['hello']}',
      if (x['dead'] != y['dead']) 'Dead: ${x['dead']} / ${y['dead']}',
    ];
    if (blockers.isNotEmpty) {
      final detail = blockers.join('; ');
      if (s == 'full' || t == 'full') {
        return report(
          'FULL conflicts with the indicated incompatibility ($detail). Can you repeat both peer and interface captures together before changing anything?',
          'تتعارض حالة FULL مع الإعداد غير المتوافق ($detail). هل يمكنك إعادة التقاط مخرجات الطرفين معاً قبل أي تغيير؟',
        );
      }
      return report(
        'Confirmed OSPFv2 incompatibility on the declared link ($detail). Which values does the intended link design specify? Do not infer the correct side from this capture.',
        'هناك تعارض OSPFv2 مثبت على الوصلة ($detail). ما القيم المحددة في التصميم المطلوب؟ لا تحدد اللقطة أي الطرفين يجب تغييره.',
      );
    }
    if (norm(x['net']!) != norm(y['net']!)) {
      return report(
        'Network types differ (${x['net']} / ${y['net']}); that is not proof of a single cause. Which type is intended for this link?',
        'نوعا الشبكة مختلفان (${x['net']} / ${y['net']})، ولا يثبت ذلك سبباً وحيداً. ما النوع المطلوب لهذه الوصلة؟',
      );
    }
    if (s == 'full' && t == 'full') {
      return report(
        'Both endpoints report FULL for each other in this capture. If traffic still fails, what destination prefix is missing on which router? Adjacency does not prove end-to-end forwarding.',
        'الجاران في حالة FULL في هذه اللقطة. إذا استمر فشل المرور، فأي بادئة وجهة غائبة وعلى أي موجّه؟ اكتمال المجاورة لا يثبت التمرير من طرف إلى طرف.',
      );
    }
    if (s == '2way' &&
        t == '2way' &&
        norm(x['net']!) == 'broadcast' &&
        norm(x['role']!) == 'drother' &&
        norm(y['role']!) == 'drother') {
      return report(
        '2-WAY between two DROTHERs on a broadcast network is expected, not a stuck adjacency. Is each router FULL with the elected DR or BDR?',
        'حالة 2-WAY طبيعية بين موجّهين DROTHER على شبكة broadcast، وليست مجاورة عالقة. هل كل موجّه في حالة FULL مع DR أو BDR المنتخب؟',
      );
    }
    if (s == 'none' ||
        t == 'none' ||
        s == 'down' ||
        t == 'down' ||
        s == 'init' ||
        t == 'init' ||
        s == 'attempt' ||
        t == 'attempt') {
      return report(
        'Bidirectional discovery is not established in both observations ($s / $t). On the receiving interface, does the peer Hello list the local router ID? An absent row alone does not identify a cause.',
        'لا تثبت اللقطتان اكتشافاً ثنائي الاتجاه ($s / $t). هل تتضمن حزمة Hello الواردة معرّف الموجّه المحلي؟ غياب السطر وحده لا يثبت السبب.',
      );
    }
    if ({'exstart', 'exchange'}.contains(s) ||
        {'exstart', 'exchange'}.contains(t)) {
      return report(
        'The database-description exchange is incomplete ($s / $t). One snapshot does not prove it is stuck or that MTU is wrong. If the state persists, what interface MTU does each side advertise in its DBD packets?',
        'تبادل وصف قاعدة البيانات غير مكتمل ($s / $t). لا تثبت لقطة واحدة توقف العملية أو خطأ MTU. إذا استمرت الحالة، فما قيمة MTU المعلنة في حزم DBD لكل طرف؟',
      );
    }
    if (s == 'loading' || t == 'loading') {
      return report(
        'At least one peer is loading link-state data ($s / $t). Do the same link-state requests remain outstanding across two timed captures?',
        'أحد الطرفين يحمّل معلومات حالة الوصلات ($s / $t). هل تبقى طلبات حالة الوصلة نفسها معلقة بين لقطتين مؤقتتين؟',
      );
    }
    return report(
      'These observations ($s / $t) do not establish a persistent fault. What are the elected DR/BDR and both states on a second timed capture?',
      'لا تثبت الحالتان ($s / $t) عطلاً مستمراً. من هما DR وBDR وما حالة الطرفين في لقطة ثانية مؤقتة؟',
    );
  }

  static String _state(String s) => s.toLowerCase().replaceAll('-', '');
  static int? _uint(String s, int max) {
    if (!RegExp(r'^(?:0|[1-9][0-9]{0,9})$').hasMatch(s)) return null;
    final v = int.tryParse(s);
    return v != null && v <= max ? v : null;
  }

  static int? _ip(String addr) {
    final a = addr.split('.');
    if (a.length != 4) return null;
    var out = 0;
    for (final octet in a) {
      final v = _uint(octet, 255);
      if (v == null) return null;
      out = out * 256 + v;
    }
    return out;
  }

  static int? _area(String val) => _uint(val, 4294967295) ?? _ip(val);
}
