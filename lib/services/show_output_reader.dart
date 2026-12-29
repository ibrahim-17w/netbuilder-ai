/// Deterministic readers for the read-only command output a network engineer
/// pastes into chat.
///
/// The diagnostic playbooks already name the command that separates a cause
/// from its alternatives. This turns the output of that command into findings:
/// which interface is down, which neighbor is stuck, which ACL line is
/// matching, and which error counters are nonzero. It is pure and offline, so the answer
/// is the same on a phone with no engine.
class ShowOutputReport {
  /// The command this output came from, e.g. `show ip interface brief`.
  final String command;

  /// What the output proves, one finding per line. Positive findings are
  /// included: \"all 24 interfaces are up/up\" is evidence too.
  final List<String> findings;
  final List<String>? arabicFindings;
  final Set<String> factTags;

  /// Read-only commands that would separate what remains.
  final List<String> nextCommands;

  const ShowOutputReport({
    required this.command,
    required this.findings,
    this.arabicFindings,
    this.factTags = const {},
    required this.nextCommands,
  });

  bool get hasProblem =>
      findings.any((f) => !f.toLowerCase().startsWith('all '));

  String toText({int priorChecks = 0}) {
    final b = StringBuffer()
      ..writeln('**$command**')
      ..writeln();
    for (final finding in findings) {
      b.writeln('- $finding');
    }
    if (priorChecks > 0) {
      b
        ..writeln()
        ..writeln(
          'This is check ${priorChecks + 1} in this case; I kept the earlier '
          'ones in context.',
        );
    }
    if (nextCommands.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Next checks:');
      for (final command in nextCommands) {
        b.writeln('- `$command`');
      }
    }
    return b.toString().trim();
  }
}

class ShowOutputReader {
  const ShowOutputReader._();

  static ShowOutputReport? analyze(String text) {
    final raw = text.trim();
    if (!raw.contains('\n')) return null;
    final lines = [for (final line in raw.split('\n')) line.trimRight()];
    final nonEmpty = lines.where((line) => line.trim().isNotEmpty).toList();
    if (nonEmpty.length < 2) return null;

    if (_hasAll(nonEmpty.first, [
      'IP-Address',
      'OK?',
      'Method',
      'Status',
      'Protocol',
    ])) {
      return _ipBrief(lines);
    }
    final routeTable = analyzeRouteTable(raw);
    if (routeTable != null) return routeTable;
    if (nonEmpty
        .take(10)
        .any((line) => _hasAll(line, ['Neighbor ID', 'State', 'Dead Time']))) {
      return _ospfNeighbors(lines);
    }
    if (_hasAll(nonEmpty.first, ['vlan', 'name', 'status', 'ports'])) {
      return _vlans(lines);
    }
    if (_hasAny(raw, [
      'Spanning tree enabled protocol',
      'Root ID    Priority',
      'Root ID\tPriority',
    ])) {
      return _spanningTree(lines);
    }
    if (_hasAny(raw, [
      'line protocol is',
      'input errors',
      'output errors',
      '5 minute input rate',
    ])) {
      return _interfaces(lines);
    }
    if (_hasAny(raw, ['IP access list', '(matches)'])) {
      return _accessLists(lines);
    }
    final syslog = RegExp(
      r'%\s*([A-Z0-9_]+)-([0-7])-([A-Z0-9_]+)',
      caseSensitive: false,
    );
    if (nonEmpty.where((line) => syslog.hasMatch(line)).length >= 2) {
      return _logging(lines, syslog);
    }
    return null;
  }

  static bool _hasAll(String line, List<String> needles) {
    final lower = line.toLowerCase();
    return needles.every((needle) => lower.contains(needle.toLowerCase()));
  }

  static bool _hasAny(String text, List<String> needles) =>
      needles.any((needle) => text.contains(needle));

  // --- show ip interface brief ---------------------------------------------

  static ShowOutputReport _ipBrief(List<String> lines) {
    final findings = <String>[];
    final next = <String>[];
    var total = 0;
    var upUp = 0;
    String? firstProblem;
    // The columns are fixed-width, not consistently two-space separated
    // ("YES manual up" is one run of single spaces), so read the row by its
    // shape rather than by splitting on whitespace runs.
    final row = RegExp(
      r'^(\S+)\s+(\S+)\s+(?:YES|NO)\s+(\S+)\s+'
      r'(administratively down|up|down)\s+(up|down)\s*$',
      caseSensitive: false,
    );
    for (final line in lines) {
      final match = row.firstMatch(line.trim());
      if (match == null) continue;
      final name = match.group(1)!;
      if (name.toLowerCase().startsWith('interface')) continue;
      total++;
      final ip = match.group(2)!;
      final status = match.group(4)!.toLowerCase();
      final protocol = match.group(5)!.toLowerCase();
      if (status == 'up' && protocol == 'up') upUp++;
      final problem = _interfaceBriefProblem(name, ip, status, protocol);
      if (problem != null) {
        findings.add(problem);
        firstProblem ??= name;
      }
      if (ip.toLowerCase() == 'unassigned') {
        findings.add('$name has no IP address.');
      }
    }
    if (total == 0) {
      findings.add('No interface rows were read from this output.');
    } else if (findings.isEmpty) {
      findings.add('All $total interfaces are up/up and addressed.');
    } else {
      findings.insert(0, '$upUp of $total interfaces are up/up.');
    }
    if (firstProblem != null) {
      next.add('show interfaces $firstProblem');
      next.add('show running-config interface $firstProblem');
    }
    next.add('show ip interface brief | include down');
    return ShowOutputReport(
      command: 'show ip interface brief',
      findings: findings,
      nextCommands: next,
    );
  }

  static String? _interfaceBriefProblem(
    String name,
    String ip,
    String status,
    String protocol,
  ) {
    if (status.contains('administratively down')) {
      return '$name is administratively down - it is shut in the config.';
    }
    if (status == 'down' && protocol == 'down') {
      return '$name is down/down - the line is not up: cable, speed/duplex, '
          'or the far end.';
    }
    if (status == 'up' && protocol == 'down') {
      return '$name is up/down - Layer 2 is up but the protocol is down: '
          'encapsulation, keepalive, or a mismatch at the far end.';
    }
    return null;
  }

  // --- show ip route --------------------------------------------------------

  /// Shared read-only route-table reader for chat and imported file review.
  static ShowOutputReport? analyzeRouteTable(String text) {
    final lines = text.trim().split('\n');
    final command = lines
        .take(10)
        .any(
          (line) => RegExp(
            r'^(?:[^\s#>]+[#>][ \t]*)?show\s+ip\s+route(?:\s|$)',
            caseSensitive: false,
          ).hasMatch(line.trim()),
        );
    final hasMarker = lines.any(
      (line) => RegExp(
        r'^\s*(?:Gateway of last resort is\b|Codes:\s*[LC]\s*-\s*(?:local|connected)\b)',
        caseSensitive: false,
      ).hasMatch(line),
    );
    final sampleRow = RegExp(
      r'^\s*(?:[LCSORDMBHUi]\*?)(?:\s+(?:IA|E[12]|N[12]|EX|L[12]))?'
      r'\s+\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}(?:\s|$)',
    );
    final twoRows = lines.where(sampleRow.hasMatch).take(2).length == 2;
    if (!hasMarker &&
        !twoRows &&
        !(command &&
            lines.any(
              (line) => line.trimLeft().startsWith('Routing Table:'),
            ))) {
      return null;
    }
    return _routes(lines);
  }

  static ShowOutputReport _routes(List<String> lines) {
    final findings = <String>[];
    final ar = <String>[];
    final next = <String>[];
    final facts = <String>{};
    final commandPattern = RegExp(
      r'^(?:[^\s#>]+[#>][ \t]*)?show\s+ip\s+route(?:\s+(.*))?$',
      caseSensitive: false,
    );
    final tablePattern = RegExp(
      r'^Routing Table:\s*(\S+)\s*$',
      caseSensitive: false,
    );
    final vrfPattern = RegExp(
      r'^vrf\s+([A-Za-z0-9_.:-]+)(?:\s+(.*))?$',
      caseSensitive: false,
    );
    final gatewayPattern = RegExp(
      r'^Gateway of last resort is\b',
      caseSensitive: false,
    );
    final tables = <String>{};
    final commands = <String>[];
    final gateways = <String>[];
    for (final line in lines) {
      final t = line.trim();
      final table = tablePattern.firstMatch(t);
      if (table != null) tables.add(table.group(1)!);
      final command = commandPattern.firstMatch(t);
      if (command != null) commands.add(command.group(1) ?? '');
      if (gatewayPattern.hasMatch(t)) gateways.add(t);
    }
    final qualifier = commands.length == 1 ? commands.single : '';
    final explicitVrf = vrfPattern.firstMatch(qualifier);
    final vrf =
        explicitVrf?.group(1) ?? (tables.length == 1 ? tables.single : null);
    final isMixed =
        tables.length > 1 ||
        commands.length > 1 ||
        gateways.length > 1 ||
        (explicitVrf != null &&
            tables.isNotEmpty &&
            !tables.contains(explicitVrf.group(1)));
    // Do not echo pasted CLI suffixes into a command or hand out a context
    // name that did not pass the same lexical check as the command parser.
    final contextKnown =
        vrf == null || RegExp(r'^[A-Za-z0-9_.:-]+$').hasMatch(vrf);
    final cmd = !isMixed && vrf != null && contextKnown
        ? 'show ip route vrf $vrf'
        : 'show ip route';
    void add(String en, String arabic) {
      findings.add(en);
      ar.add(arabic);
    }

    ShowOutputReport result() => ShowOutputReport(
      command: cmd,
      findings: findings,
      arabicFindings: ar,
      factTags: facts,
      nextCommands: next,
    );
    if (isMixed || !contextKnown) {
      add(
        'The capture mixes contexts or does not identify a usable table name. Paste the command and output for one routing table at a time.',
        'تجمع اللقطة سياقات مختلفة أو لا تعرض اسم جدول واضحاً. أرسل الأمر ومخرجات جدول توجيه واحد في كل مرة.',
      );
      return result();
    }
    final filtered =
        (explicitVrf?.group(2) ?? (explicitVrf != null ? '' : qualifier))
            .isNotEmpty;
    final route = RegExp(
      r'^(L|C|S|R|B|D(?:\s+EX)?|O(?:\s+(?:IA|E[12]|N[12]))?|'
      r'i(?:\s+(?:L[12]|ia|su))?|M|H|U)\*?\s+'
      r'(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2}))?(?=\s|,|$)',
    );
    int local = 0, connected = 0, statics = 0, dynamic = 0, other = 0;
    var defaultRoute = false;
    for (final line in lines) {
      final entry = route.firstMatch(line.trim());
      if (entry == null) continue;
      final addr = entry.group(2)!;
      final length = int.tryParse(entry.group(3) ?? '');
      if (addr.split('.').any((octet) => int.parse(octet) > 255) ||
          (length != null && length > 32)) {
        continue;
      }
      final proto = entry.group(1)![0];
      switch (proto) {
        case 'L':
          local++;
        case 'C':
          connected++;
        case 'S':
          statics++;
        case 'R' || 'B' || 'D' || 'O' || 'i':
          dynamic++;
        default:
          other++;
      }
      if (addr == '0.0.0.0' && length == 0) defaultRoute = true;
    }
    final gateway = gateways.singleOrNull;
    final noGateway = gateway?.toLowerCase().contains('not set') ?? false;
    if (noGateway && defaultRoute) {
      add(
        'The default-route row and gateway-of-last-resort line are conflicting. Repeat the lookup in the same routing table.',
        'يوجد تعارض بين صف المسار الافتراضي وسطر بوابة الملاذ الأخير. أعد البحث في جدول التوجيه نفسه.',
      );
    } else if (filtered) {
      add(
        'This is a filtered route view. It cannot establish what the complete routing table contains.',
        'هذه مخرجات مفلترة ولا تكفي لمعرفة محتويات جدول التوجيه الكامل.',
      );
    } else if (noGateway) {
      add(
        'There is no default route indicated in this capture (Gateway of last resort is not set). More-specific routes can still carry traffic.',
        'لا يشير سطر بوابة الملاذ الأخير إلى مسار افتراضي في هذه اللقطة. لا تزال المسارات الأكثر تحديداً قادرة على تمرير الحركة.',
      );
      if (vrf == null) facts.add('no_default_route');
    } else if (gateway != null) {
      add(gateway, 'تشير المخرجات إلى بوابة ملاذ أخير: $gateway.');
    } else if (defaultRoute) {
      add(
        'A default-route row is visible; this does not verify forwarding.',
        'يظهر صف لمسار افتراضي؛ هذا لا يثبت نجاح التمرير.',
      );
    } else {
      add(
        'No default route is visible in the pasted rows. More-specific routes can still carry traffic; absence from this capture does not prove absence from the table.',
        'لا يظهر مسار افتراضي في الصفوف المرسلة. يمكن للمسارات الأكثر تحديداً تمرير الحركة، ولا يثبت غياب المسار من اللقطة غيابه من الجدول.',
      );
    }
    if (local + connected + statics + dynamic + other == 0) {
      add(
        'No route entries were read from this output.',
        'تعذّر قراءة أي صف مسار من هذه المخرجات.',
      );
    } else {
      add(
        'Routes read: $connected connected, $statics static, $dynamic learned dynamically, $local local, $other other.',
        'المسارات المقروءة: $connected متصلة، $statics ثابتة، $dynamic متعلّمة ديناميكياً، $local محلية، و$other أخرى.',
      );
    }
    next.addAll(['$cmd 0.0.0.0', '$cmd <destination>', '$cmd summary']);
    return result();
  }

  // --- show ip ospf neighbor ------------------------------------------------

  static ShowOutputReport _ospfNeighbors(List<String> lines) {
    final findings = <String>[];
    final ar = <String>[];
    final next = <String>{};
    final facts = <String>{};
    var count = 0;
    final row = RegExp(
      r'^(\d{1,3}(?:\.\d{1,3}){3})\s+\d+\s+'
      r'(FULL|2-?WAY|EXSTART|EXCHANGE|LOADING|INIT|ATTEMPT|DOWN)(?:/(\S+))?\s+'
      r'\S+\s+\d{1,3}(?:\.\d{1,3}){3}\s+(\S+)$',
      caseSensitive: false,
    );
    void add(String en, String arabic) {
      findings.add(en);
      ar.add(arabic);
    }

    final prompt = RegExp(r'^\S+[#>](?:\s|$)');
    for (final line
        in lines
            .skipWhile(
              (line) => !_hasAll(line, ['Neighbor ID', 'State', 'Dead Time']),
            )
            .skip(1)) {
      if (prompt.hasMatch(line.trim())) break;
      final match = row.firstMatch(line.trim());
      if (match == null) continue;
      count++;
      final peer = match.group(1)!;
      final state = match.group(2)!.toUpperCase();
      final role = match.group(3)?.toUpperCase();
      final iface = match.group(4)!;
      final label = role == null ? state : '$state/$role';
      final prefix = 'Neighbor $peer on $iface is $label';
      final prefixAr = 'الجار $peer على $iface في الحالة $label';
      if (state == 'FULL') {
        add(
          '$prefix: adjacency formed in this capture.',
          '$prefixAr: الجيرة مكتملة في هذه اللقطة.',
        );
      } else if (state == '2WAY' || state == '2-WAY') {
        add(
          '$prefix: two-way hellos do not by themselves mean a fault. This can be normal on a broadcast segment if both routers are neither DR nor BDR. Check the local role and network type.',
          '$prefixAr: استقبال رسائل Hello في الاتجاهين لا يثبت وجود عطل. قد تكون هذه الحالة طبيعية على شبكة بث إذا لم يكن أي من الطرفين DR أو BDR. تحقق من دور الجهاز المحلي ونوع الشبكة.',
        );
        next.add('show ip ospf interface $iface');
      } else if (state == 'EXSTART' || state == 'EXCHANGE') {
        facts.add('ospf_stuck_exstart');
        add(
          '$prefix: database exchange is not complete in this capture. If it persists, compare IP MTU and router IDs at both ends and check for packet loss. This state is not proof of an IP MTU mismatch.',
          '$prefixAr: لم يكتمل تبادل قاعدة البيانات في هذه اللقطة، وهي لا تثبت السبب. إذا استمرت الحالة، قارن قيمة IP MTU ومعرّف الموجّه على الطرفين وافحص فقد الحزم.',
        );
        next.addAll([
          'show ip ospf interface $iface',
          'show interfaces $iface',
        ]);
      } else if (state == 'INIT') {
        add(
          '$prefix: the local router received a hello but did not see its own router ID in it. If this persists, check whether the remote side receives the local hellos.',
          '$prefixAr: استلم الموجّه المحلي رسالة Hello لكنها لم تتضمن معرّفه. إذا استمرت الحالة، تحقق من وصول رسائل Hello المحلية إلى الطرف الآخر.',
        );
        next.add('show ip ospf interface $iface');
      } else {
        add(
          '$prefix: no full adjacency shown for this peer in this capture.',
          '$prefixAr: لا تظهر جيرة مكتملة لهذا الجار في هذه اللقطة.',
        );
        next.add('show ip ospf interface $iface');
      }
    }
    if (count == 0) {
      add(
        'The capture contains no readable OSPF neighbor rows. Paste the full table and check whether the relevant interface participates in OSPF.',
        'لا توجد صفوف جيران OSPF قابلة للقراءة في هذه اللقطة. أرسل الجدول كاملاً وتحقق من مشاركة الواجهة المطلوبة في OSPF.',
      );
    }
    next.addAll([
      'show ip ospf neighbor detail',
      'show ip ospf interface brief',
    ]);
    return ShowOutputReport(
      command: 'show ip ospf neighbor',
      findings: findings,
      arabicFindings: ar,
      factTags: facts,
      nextCommands: next.toList(),
    );
  }

  // --- show vlan brief ------------------------------------------------------

  static ShowOutputReport _vlans(List<String> lines) {
    final findings = <String>[];
    final next = <String>[
      'show interfaces trunk',
      'show interfaces switchport',
    ];
    var active = 0;
    var inactive = 0;
    for (final line in lines) {
      final match = RegExp(
        r'^(\d{1,4})\s+(\S+)\s+(active|act/unsup|suspended)\b',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (match == null) continue;
      if (match.group(3)!.toLowerCase() == 'active') {
        active++;
      } else {
        inactive++;
        findings.add(
          'VLAN ${match.group(1)} (${match.group(2)}) is ${match.group(3)}.',
        );
      }
    }
    if (active == 0 && inactive == 0) {
      findings.add('No VLAN rows were read from this output.');
    } else {
      findings.insert(0, '$active active VLAN(s), $inactive not active.');
      if (active <= 1) {
        findings.add(
          'Only one active VLAN is present. If you expected segmentation, '
          'the VLANs were never created or the ports are all in VLAN 1.',
        );
      }
    }
    return ShowOutputReport(
      command: 'show vlan brief',
      findings: findings,
      nextCommands: next,
    );
  }

  // --- show spanning-tree ---------------------------------------------------

  static ShowOutputReport _spanningTree(List<String> lines) {
    final findings = <String>[];
    final ar = <String>[];
    final next = <String>{};
    final seen = <String>{};
    final scopeRow = RegExp(
      r'^(VLAN|MST)[ \t]*0*(\d+)\b',
      caseSensitive: false,
    );
    final identifiers = RegExp(
      r'^(Root|Bridge)\s+ID\s+Priority\s+(\d+)\b',
      caseSensitive: false,
    );
    final addr = RegExp(r'^Address\s+([0-9a-f.:-]+)\b', caseSensitive: false);
    final port = RegExp(
      r'^([A-Za-z][A-Za-z0-9./:_-]*)\s+(Root|Desg|Altn|Back|Boun|Mstr|Mast)\s+'
      r'(FWD|BLK|DSC|LRN|LIS|BKN|DIS)\*?(?=\s|$)',
      caseSensitive: false,
    );
    var scope = 'Unlabeled tree';
    var scopeAr = 'مثيل غير محدد';
    String? scopeCommand;
    var roleId = '';
    final priorities = <String, String>{};
    final addresses = <String, String>{};
    final changes = <String>{};
    final ports = <(String, String, String)>{};
    var rootMarker = false;
    var sections = 0;

    void add(String english, String arabic) {
      findings.add(english);
      ar.add(arabic);
    }

    void flush() {
      if (!rootMarker &&
          priorities.isEmpty &&
          addresses.isEmpty &&
          ports.isEmpty &&
          changes.isEmpty) {
        return;
      }
      sections++;
      final ra = addresses['root'];
      final ba = addresses['bridge'];
      final rp = priorities['root'];
      final bp = priorities['bridge'];
      final elsewhere =
          ra != null &&
          ba != null &&
          (ra != ba || (rp != null && bp != null && rp != bp));
      final same = ra != null && ra == ba && rp != null && rp == bp;
      if (!seen.add(scope)) {
        add(
          '$scope: this instance appears more than once. Compare one capture at a time.',
          '$scopeAr: يظهر هذا المثيل أكثر من مرة. قارن لقطة واحدة في كل مرة.',
        );
      } else if (rootMarker && elsewhere) {
        add(
          '$scope: conflicting root information. Verify the full instance output.',
          '$scopeAr: معلومات الجذر متعارضة. تحقق من المخرجات الكاملة لهذا المثيل.',
        );
      } else if (rootMarker || same) {
        add(
          '$scope: this switch is the root bridge in the pasted capture.',
          '$scopeAr: هذا المبدّل هو الجسر الجذري في اللقطة المرسلة.',
        );
      } else if (elsewhere) {
        add(
          '$scope: another bridge is root in the pasted capture.',
          '$scopeAr: جسر آخر هو الجذر في اللقطة المرسلة.',
        );
      } else {
        add(
          '$scope: root ownership is not confirmed by these rows.',
          '$scopeAr: هذه الصفوف لا تؤكد أي جسر هو الجذر.',
        );
      }
      if (scopeCommand != null) next.add(scopeCommand);
      for (final (name, role, state) in ports.take(30)) {
        final (roleEn, roleAr) = switch (role) {
          'ALTN' => ('alternate', 'بديل'),
          'BACK' => ('backup', 'احتياطي'),
          'ROOT' => ('root', 'جذري'),
          'DESG' => ('designated', 'معيّن'),
          'BOUN' => ('boundary', 'حدّي'),
          _ => ('master', 'رئيسي'),
        };
        final (stateEn, stateAr) = switch (state) {
          'BLK' => ('blocking', 'محجوب'),
          'DSC' => ('discarding', 'يسقط الإطارات'),
          'FWD' => ('forwarding', 'يمرّر الإطارات'),
          'LRN' => ('learning', 'في مرحلة التعلّم'),
          'LIS' => ('listening', 'في مرحلة الاستماع'),
          'BKN' => ('inconsistent or broken', 'في حالة عدم اتساق أو خلل'),
          _ => ('disabled', 'معطّل'),
        };
        add(
          '$scope: $name is $roleEn / $stateEn.',
          '$scopeAr: ‏$name منفذ $roleAr وحالته $stateAr.',
        );
        if (const {'BLK', 'DSC', 'BKN'}.contains(state) && next.length < 12) {
          next.add('show spanning-tree interface $name detail');
        }
      }
      if (ports.length > 30) {
        add(
          '$scope: only the first 30 port rows are shown.',
          '$scopeAr: عُرض أول 30 صف منفذ فقط.',
        );
      }
      if (ports.any(
        (row) =>
            const {'ALTN', 'BACK'}.contains(row.$2) &&
            const {'BLK', 'DSC'}.contains(row.$3),
      )) {
        add(
          '$scope: an alternate or backup path can be blocked normally; verify the intended forwarding path before calling it a fault.',
          '$scopeAr: قد يكون حجب المسار البديل أو الاحتياطي طبيعياً؛ افحص مسار التمرير المقصود قبل اعتباره عطلاً.',
        );
      }
      if (changes.length == 1) {
        final count = changes.single;
        add(
          '$scope: $count topology changes counted. One cumulative count does not prove current instability.',
          '$scopeAr: العدد التراكمي لتغيّرات التوصيل هو $count. قراءة واحدة لا تثبت وجود عدم استقرار حالي.',
        );
      }
    }

    for (final line in lines) {
      final t = line.trim();
      final boundary = scopeRow.firstMatch(t);
      if (boundary != null) {
        flush();
        priorities.clear();
        addresses.clear();
        changes.clear();
        ports.clear();
        roleId = '';
        rootMarker = false;
        final type = boundary.group(1)!.toUpperCase();
        final id = boundary.group(2)!;
        scope = '$type $id';
        scopeAr = scope;
        scopeCommand = type == 'VLAN'
            ? 'show spanning-tree vlan $id'
            : 'show spanning-tree mst $id';
        continue;
      }
      final identifier = identifiers.firstMatch(t);
      if (identifier != null) {
        roleId = identifier.group(1)!.toLowerCase();
        priorities[roleId] = identifier.group(2)!;
      }
      final address = addr.firstMatch(t);
      if (address != null && roleId.isNotEmpty) {
        final digits = address
            .group(1)!
            .toLowerCase()
            .replaceAll(RegExp(r'[.:-]'), '');
        if (digits.length == 12) addresses[roleId] = digits;
      }
      if (t.toLowerCase() == 'this bridge is the root') rootMarker = true;
      final p = port.firstMatch(t);
      if (p != null) {
        ports.add((
          p.group(1)!,
          p.group(2)!.toUpperCase(),
          p.group(3)!.toUpperCase(),
        ));
      }
      final change = RegExp(
        r'^Number of topology changes\s+(\d+)\b',
        caseSensitive: false,
      ).firstMatch(t);
      if (change != null) changes.add(change.group(1)!);
    }
    flush();
    if (sections == 0) {
      add(
        'No readable spanning-tree instance was included. Paste the full VLAN or MST section.',
        'لا يظهر مثيل شجرة ممتدة قابل للقراءة. أرسل قسم VLAN أو MST كاملاً.',
      );
    }
    next.add('show spanning-tree detail');
    return ShowOutputReport(
      command: 'show spanning-tree',
      findings: findings,
      arabicFindings: ar,
      nextCommands: next.toList(),
    );
  }

  // --- show interfaces ------------------------------------------------------

  static ShowOutputReport _interfaces(List<String> lines) {
    final findings = <String>[];
    final next = <String>[];
    final interfaceLine = RegExp(
      r'^(\S+) is (up|down|administratively down), line protocol is (up|down)',
    );
    String? current;
    final errors = <String, Map<String, int>>{};
    for (final line in lines) {
      final t = line.trim();
      final start = interfaceLine.firstMatch(t);
      if (start != null) {
        current = start.group(1);
        final status = start.group(2)!;
        final protocol = start.group(3)!;
        if (status != 'up' || protocol != 'up') {
          findings.add('$current is $status / $protocol.');
          next.add('show interfaces $current');
        }
        continue;
      }
      if (current == null) continue;
      final counts = errors.putIfAbsent(current, () => {});
      for (final entry in const [
        ('input errors', 'input errors'),
        ('CRC', 'CRC'),
        ('late collisions', 'late collisions'),
        ('output errors', 'output errors'),
        ('resets', 'resets'),
        ('collisions', 'collisions'),
      ]) {
        final match = RegExp(
          '\\b(\\d+)\\s+${RegExp.escape(entry.$1)}\\b',
          caseSensitive: false,
        ).firstMatch(t);
        if (match != null) {
          counts[entry.$2] = int.tryParse(match.group(1)!) ?? 0;
        }
      }
      if (RegExp(
        r'^duplex mismatch (?:detected|reported)\b',
        caseSensitive: false,
      ).hasMatch(t)) {
        findings.add(
          '$current reports a duplex mismatch warning; verify operating '
          'speed and duplex on both ends.',
        );
      }
    }
    for (final entry in errors.entries) {
      final bad = entry.value.entries.where((e) => e.value > 0).toList();
      if (bad.isEmpty) continue;
      findings.add(
        '${entry.key}: ${bad.map((e) => '${e.value} ${e.key}').join(', ')}.',
      );
      if (bad.any((e) => e.key == 'CRC' || e.key == 'late collisions')) {
        findings.add(
          'These are cumulative counts, not evidence that errors are rising. '
          'Compare another sample without clearing counters, and verify '
          'operating speed and duplex at both ends.',
        );
      }
      if (!next.contains('show interfaces ${entry.key}')) {
        next.add('show interfaces ${entry.key}');
      }
    }
    if (findings.isEmpty) {
      findings.add(
        'The interface counters shown here carry no errors or down state.',
      );
    }
    next.add('show controllers <interface>');
    return ShowOutputReport(
      command: 'show interfaces',
      findings: findings,
      nextCommands: next.take(4).toList(),
    );
  }

  // --- show access-lists ----------------------------------------------------

  static ShowOutputReport _accessLists(List<String> lines) {
    final findings = <String>[];
    final next = <String>[
      'show ip access-lists',
      'show running-config | include access-list',
    ];
    (String, int)? topDeny;
    (String, int)? topPermit;
    for (final line in lines) {
      final t = line.trim();
      final match = RegExp(
        r'^\d*\s*(permit|deny)\s+(.+?)\s*\((\d+)\s+matches?\)',
        caseSensitive: false,
      ).firstMatch(t);
      if (match == null) continue;
      final action = match.group(1)!.toLowerCase();
      final rule = '${match.group(1)} ${match.group(2)}'.trim();
      final hits = int.tryParse(match.group(3)!) ?? 0;
      if (action == 'deny' && (topDeny == null || hits > topDeny.$2)) {
        topDeny = (rule, hits);
      }
      if (action == 'permit' && (topPermit == null || hits > topPermit.$2)) {
        topPermit = (rule, hits);
      }
    }
    if (topDeny != null && topDeny.$2 > 0) {
      findings.add(
        'The busiest deny rule is `${topDeny.$1}` with ${topDeny.$2} match(es) '
        '- that line is dropping traffic.',
      );
    }
    if (topPermit != null && topPermit.$2 > 0) {
      findings.add(
        'The busiest permit rule is `${topPermit.$1}` with ${topPermit.$2} '
        'match(es).',
      );
    }
    if (findings.isEmpty) {
      findings.add(
        'No matched permit or deny lines were read. If traffic is being '
        'dropped, the rule may be implicit deny at the end of the list.',
      );
    }
    findings.add(
      'ACL counters read the order of the list: the first matching line wins.',
    );
    return ShowOutputReport(
      command: 'show access-lists',
      findings: findings,
      nextCommands: next,
    );
  }

  // --- show logging ---------------------------------------------------------

  static ShowOutputReport _logging(List<String> lines, RegExp syslog) {
    const severities = {
      '0': 'emergency',
      '1': 'alert',
      '2': 'critical',
      '3': 'error',
      '4': 'warning',
      '5': 'notice',
      '6': 'informational',
      '7': 'debug',
    };
    final findings = <String>[];
    final counts = <String, int>{};
    final severe = <String>[];
    for (final line in lines) {
      final match = syslog.firstMatch(line);
      if (match == null) continue;
      final facility = match.group(1)!.toUpperCase();
      final severity = match.group(2)!;
      final mnemonic = match.group(3)!.toUpperCase();
      final key = '$facility-$mnemonic';
      counts[key] = (counts[key] ?? 0) + 1;
      if (int.tryParse(severity)! <= 3) {
        severe.add(
          '$key is severity $severity (${severities[severity]}): '
          '${line.trim()}',
        );
      }
    }
    if (severe.isNotEmpty) {
      findings.addAll(severe.take(5));
    }
    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (top.isNotEmpty) {
      findings.add(
        'Most frequent messages: '
        '${top.take(3).map((e) => '${e.key} (${e.value})').join(', ')}.',
      );
    }
    if (findings.isEmpty) {
      findings.add('No syslog lines were read from this output.');
    }
    return ShowOutputReport(
      command: 'show logging',
      findings: findings,
      nextCommands: const ['show logging | include <MNEMONIC>'],
    );
  }
}
