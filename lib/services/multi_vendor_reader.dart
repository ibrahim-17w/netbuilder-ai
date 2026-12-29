import 'ipv6_tools.dart';

/// Read-only analyzer for MikroTik RouterOS, Juniper Junos, Fortinet FortiGate,
/// and Linux networking outputs/snippets.
///
/// Produces structured findings, next read-only verification commands, fact tags
/// for [DiagnosisCase], and Cisco IOS conceptual equivalents without mutating
/// anything.
class MultiVendorReport {
  final String vendor;
  final String command;
  final List<String> findings;
  final List<String>? arabicFindings;
  final List<String> nextCommands;
  final Set<String> factTags;

  const MultiVendorReport({
    required this.vendor,
    required this.command,
    required this.findings,
    this.arabicFindings,
    required this.nextCommands,
    this.factTags = const {},
  });
}

class MultiVendorReader {
  const MultiVendorReader._();

  static MultiVendorReport? analyze(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) return null;
    final lower = text.toLowerCase();

    return _mikrotik(text, lower) ??
        _junos(text, lower) ??
        _fortigate(text, lower) ??
        _linux(text, lower);
  }

  static MultiVendorReport? _mikrotik(String text, String lower) {
    final looksMikrotik =
        RegExp(
          r'/(?:ip\s+(?:address|route|firewall|dhcp-server|pool)|'
          r'interface\s+(?:bridge|ethernet|vlan)|routing\s+ospf)\b',
        ).hasMatch(lower) ||
        (lower.contains('flags: x - disabled') &&
            (lower.contains('address') || lower.contains('dst-address')));
    if (!looksMikrotik) return null;

    final findings = <String>[];
    final next = <String>[];
    final facts = <String>{};

    if (lower.contains('dst-address') || lower.contains('/ip route')) {
      final hasDefault = RegExp(r'0\.0\.0\.0/0').hasMatch(lower);
      final inactive = RegExp(
        r'^\s*\d+\s+[A-Za-z]*I',
        multiLine: true,
      ).hasMatch(text);
      if (!hasDefault) {
        facts.add('no_default_route');
        findings.add(
          'MikroTik route table shows no `0.0.0.0/0` default gateway route '
          '(Cisco IOS equivalent: `show ip route` missing `0.0.0.0/0`).',
        );
      } else {
        findings.add('MikroTik default route `0.0.0.0/0` is present.');
      }
      if (inactive) {
        findings.add(
          'One or more routes are flagged inactive (`I`) — gateway IP may be '
          'unreachable or interface link is down.',
        );
      }
      next.add('/ip route print detail');
      next.add('/ip arp print');
      return MultiVendorReport(
        vendor: 'MikroTik RouterOS',
        command: '/ip route print',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('/ip firewall nat') || lower.contains('masquerade')) {
      final hasMasq = lower.contains('masquerade') || lower.contains('src-nat');
      findings.add(
        hasMasq
            ? 'RouterOS srcnat/masquerade rule detected — verify `out-interface` '
                  'or `out-interface-list=WAN` matches the active WAN port '
                  '(Cisco IOS equivalent: `ip nat inside source list ... overload`).'
            : 'RouterOS firewall NAT snippet detected, but no masquerade/src-nat '
                  'action was seen for outbound internet translation.',
      );
      next.add('/ip firewall nat print stats');
      next.add('/interface list member print');
      return MultiVendorReport(
        vendor: 'MikroTik RouterOS',
        command: '/ip firewall nat print',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('/interface bridge')) {
      final vlanFiltering = lower.contains('vlan-filtering=yes');
      findings.add(
        vlanFiltering
            ? 'MikroTik bridge has `vlan-filtering=yes` enabled — confirm '
                  'tagged/untagged membership under `/interface bridge vlan` '
                  '(Cisco IOS equivalent: `show interfaces trunk` / `show vlan brief`).'
            : 'MikroTik bridge snippet detected (`vlan-filtering` not enabled — '
                  'bridge forwards frames without enforcing bridge VLAN table).',
      );
      next.add('/interface bridge vlan print');
      next.add('/interface bridge port print');
      return MultiVendorReport(
        vendor: 'MikroTik RouterOS',
        command: '/interface bridge print',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('/routing ospf')) {
      findings.add(
        'MikroTik OSPF config/state detected — verify matching hello/dead '
        'timers, area ID, and MTU across peers (Cisco IOS equivalent: '
        '`show ip ospf neighbor`).',
      );
      next.add('/routing ospf neighbor print');
      next.add('/routing ospf interface print');
      return MultiVendorReport(
        vendor: 'MikroTik RouterOS',
        command: '/routing ospf print',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    final disabledCount = RegExp(
      r'^\s*\d+\s+X\b',
      multiLine: true,
    ).allMatches(text).length;
    if (disabledCount > 0) {
      facts.add('iface_admin_down');
      findings.add(
        '$disabledCount disabled (`X`) RouterOS interface/address entry found.',
      );
    } else {
      findings.add(
        'MikroTik IP addressing detected (Cisco IOS equivalent: '
        '`show ip interface brief`).',
      );
    }
    next.add('/ip address print');
    next.add('/interface print');
    return MultiVendorReport(
      vendor: 'MikroTik RouterOS',
      command: '/ip address print',
      findings: findings,
      nextCommands: next,
      factTags: facts,
    );
  }

  static MultiVendorReport? _junos(String text, String lower) {
    final looksJunos =
        RegExp(r'\bshow\s+interfaces\s+terse\b').hasMatch(lower) ||
        RegExp(r'\b(?:ge|xe|et)-\d+/\d+/\d+\b').hasMatch(lower) ||
        RegExp(
          r'^(?:set|delete)\s+(?:interfaces|protocols|routing-options)\b',
          multiLine: true,
        ).hasMatch(lower) ||
        lower.contains('inet.0:');
    if (!looksJunos) return null;

    final findings = <String>[];
    final next = <String>[];
    final facts = <String>{};

    if (lower.contains('inet.0:') || lower.contains('show route')) {
      final hasDefault = lower.contains('0.0.0.0/0');
      if (!hasDefault) {
        facts.add('no_default_route');
        findings.add(
          'Junos `inet.0` routing table shows no `0.0.0.0/0` default route '
          '(Cisco IOS equivalent: `show ip route`).',
        );
      } else {
        findings.add('Junos `inet.0` contains a `0.0.0.0/0` default route.');
      }
      next.add('show route 0.0.0.0/0 exact');
      next.add('show ospf neighbor');
      return MultiVendorReport(
        vendor: 'Juniper Junos',
        command: 'show route',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('show ospf neighbor') ||
        (lower.contains('state') &&
            lower.contains('pri') &&
            lower.contains('dead') &&
            RegExp(r'\b(?:ge|xe|et|irb|lo0)\.\d+\b').hasMatch(lower))) {
      if (lower.contains('exstart') || lower.contains('exchange')) {
        facts.add('ospf_stuck_exstart');
        findings.add(
          'Junos OSPF neighbor is stuck in `ExStart`/`Exchange` — check IP MTU '
          'and duplex across `ge`/`xe`/`irb` interfaces.',
        );
      } else if (lower.contains('init') || lower.contains('down')) {
        findings.add(
          'Junos OSPF neighbor is not Full — check area, hello/dead timers, and authentication.',
        );
      } else {
        findings.add('Junos OSPF neighbor table shows Full adjacency.');
      }
      next.add('show ospf interface extensive');
      next.add('show interfaces ge-0/0/0 | match mtu');
      return MultiVendorReport(
        vendor: 'Juniper Junos',
        command: 'show ospf neighbor',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (RegExp(r'\b(?:ge|xe|et)-\d+/\d+/\d+\b').hasMatch(lower) &&
        !lower.contains('set ')) {
      final downCount = RegExp(
        r'\b(?:ge|xe|et|ae|irb)\S*\s+(?:up|down)\s+down\b',
        caseSensitive: false,
      ).allMatches(text).length;
      if (downCount > 0) {
        facts.add('iface_link_down');
        findings.add(
          '$downCount Junos interface/unit row(s) report link/admin `down` '
          '(Cisco IOS equivalent: `show ip interface brief`).',
        );
      } else {
        findings.add('Junos `show interfaces terse` rows appear up/up.');
      }
      next.add('show interfaces <iface> extensive');
      return MultiVendorReport(
        vendor: 'Juniper Junos',
        command: 'show interfaces terse',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    findings.add(
      'Junos `set` configuration detected — verify `commit check` and inspect '
      'active operational state with `show ospf neighbor` / `show interfaces terse`.',
    );
    next.add('show configuration | compare');
    next.add('show interfaces terse');
    return MultiVendorReport(
      vendor: 'Juniper Junos',
      command: 'Junos configuration',
      findings: findings,
      nextCommands: next,
      factTags: facts,
    );
  }

  static MultiVendorReport? _fortigate(String text, String lower) {
    final looksForti =
        lower.contains('get router info routing-table') ||
        lower.contains('config firewall policy') ||
        lower.contains('diagnose sys ') ||
        RegExp(r'\bport\d+\s+.*?\b(?:up|down)\b').hasMatch(lower) &&
            lower.contains('fortigate');
    if (!looksForti) return null;

    final findings = <String>[];
    final next = <String>[];
    final facts = <String>{};

    if (lower.contains('routing-table') || lower.contains('s*')) {
      final hasDefault = lower.contains('0.0.0.0/0');
      if (!hasDefault) {
        facts.add('no_default_route');
        findings.add(
          'FortiGate routing table shows no `0.0.0.0/0` default route '
          '(Cisco IOS equivalent: `show ip route`).',
        );
      } else {
        findings.add('FortiGate `0.0.0.0/0` default route is installed.');
      }
      next.add('get router info ospf neighbor');
      next.add('diagnose debug flow filter addr <ip>');
      return MultiVendorReport(
        vendor: 'Fortinet FortiGate',
        command: 'get router info routing-table all',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('config firewall policy')) {
      final hasNat = lower.contains('set nat enable');
      findings.add(
        'FortiGate firewall policy detected: verify `srcintf`, `dstintf`, '
        '`action accept`, and ${hasNat ? 'NAT enabled (`set nat enable`)' : 'whether outbound NAT is required'} '
        '(Cisco IOS equivalent: ACL + NAT overload).',
      );
      next.add('diagnose sys session list');
      next.add('show firewall policy');
      return MultiVendorReport(
        vendor: 'Fortinet FortiGate',
        command: 'config firewall policy',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    findings.add('FortiGate system diagnostics output detected.');
    next.add('get system performance status');
    next.add('diagnose sys session stat');
    return MultiVendorReport(
      vendor: 'Fortinet FortiGate',
      command: 'diagnose sys',
      findings: findings,
      nextCommands: next,
      factTags: facts,
    );
  }

  static MultiVendorReport? _linuxPolicyRules(String text) {
    final command = RegExp(
      r'^(?:[^\r\n]*[#$][ \t]+)?ip[ \t]+(?:(-[46])[ \t]+)?'
      r'rule(?:[ \t]+(?:show|list))?[ \t]*$',
      caseSensitive: false,
      multiLine: true,
    );
    final sourceRule = RegExp(
      r'^(\d+):\s+(?:not\s+)?from\s+(\S+)\s+(.+)$',
      caseSensitive: false,
    );
    final action = RegExp(
      r'\b(?:lookup|table)\s+([A-Za-z0-9_.:-]+)'
      r'|\b(blackhole|unreachable|prohibit)\s*$'
      r'|\bgoto\s+(\d+)\s*$',
      caseSensitive: false,
    );
    bool validSource(String source) {
      if (source == 'all') return true;
      final parts = source.split('/');
      if (parts.length > 2) return false;
      final prefix = parts.length == 2 ? int.tryParse(parts.last) : null;
      if (parts.length == 2 && (prefix == null || prefix < 0)) return false;
      if (Ipv6Tools.parse(parts.first) != null) {
        return prefix == null || prefix <= 128;
      }
      final octets = parts.first.split('.');
      return (prefix == null || prefix <= 32) &&
          octets.length == 4 &&
          octets.every((part) {
            final n = int.tryParse(part);
            return n != null && n >= 0 && n <= 255;
          });
    }

    final commands = command.allMatches(text).toList();
    final rows = <(int, int, String, String, String)>[];
    var hasIpv6 = false;
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      final match = sourceRule.firstMatch(line);
      if (match == null) continue;
      final priority = int.tryParse(match.group(1)!);
      final source = match.group(2)!;
      if (priority == null || !validSource(source)) continue;
      final act = action.firstMatch(match.group(3)!);
      if (act == null) continue;
      hasIpv6 |= source.contains(':');
      final label = act.group(1) ?? act.group(2) ?? act.group(3)!;
      final type = act.group(1) != null
          ? 'lookup'
          : act.group(2) != null
          ? 'discard'
          : 'goto';
      rows.add((priority, rows.length, line, type, label));
    }
    if (commands.isEmpty && rows.isEmpty) return null;
    final family = commands.firstOrNull?.group(1) ?? (hasIpv6 ? '-6' : '');
    final ip = family.isEmpty ? 'ip' : 'ip $family';
    final en = <String>[];
    final ar = <String>[];
    final next = <String>[];
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    if (commands.length > 1) {
      add(
        'This paste combines policy-rule dumps; use one family and capture at a time.',
        'تجمع المخرجات عدة جداول لقواعد السياسة؛ أرسل لقطة واحدة لعائلة عناوين واحدة.',
      );
    } else if (rows.isEmpty) {
      add(
        'No readable policy-rule rows were found. Paste the complete rule list.',
        'لا تظهر صفوف مقروءة لقواعد السياسة. أرسل القائمة الكاملة.',
      );
      next.add('$ip rule show');
    } else {
      final shared = rows.map((row) => row.$1).toSet().length < rows.length;
      rows.sort((a, b) {
        final cmp = a.$1.compareTo(b.$1);
        return cmp == 0 ? a.$2.compareTo(b.$2) : cmp;
      });
      add(
        'Policy rules are evaluated in ascending priority. This list does not prove which rule handled a packet.',
        'تُفحص قواعد السياسة بدءاً بالأولوية الرقمية الأصغر. لا تثبت القائمة أي قاعدة عالجت حزمة بعينها.',
      );
      if (shared) {
        add(
          'Rules with a shared priority are displayed in pasted order; the capture alone cannot settle which matched first.',
          'تُعرض القواعد ذات الأولوية المتساوية بترتيب ورودها؛ اللقطة وحدها لا تثبت أيها طابقت أولاً.',
        );
      }
      for (final (_, _, line, type, label) in rows.take(40)) {
        final (finding, arabic) = switch (type) {
          'discard' => (
            'discard action if matched',
            'إجراء إسقاط إذا انطبقت القاعدة',
          ),
          'goto' => (
            'continues at priority $label if matched',
            'يتابع عند الأولوية $label إذا انطبقت القاعدة',
          ),
          _ => (
            'looks in table $label if matched',
            'يبحث في الجدول $label إذا انطبقت القاعدة',
          ),
        };
        add('$line: $finding.', '$line: $arabic.');
      }
      if (rows.length > 40) {
        add(
          'Only the first 40 parsed rules are shown.',
          'تم عرض أول 40 قاعدة مقروءة فقط.',
        );
      }
      next.add('$ip route get <destination> from <source>');
      if (rows.any((row) => RegExp(r'\bfwmark\b').hasMatch(row.$3))) {
        add(
          'For a marked flow, use the actual mark in the lookup.',
          'عند فحص اتصال له علامة حزمة استخدم العلامة الفعلية في البحث.',
        );
        next.add('$ip route get <destination> from <source> mark <fwmark>');
      }
    }
    return MultiVendorReport(
      vendor: 'Linux',
      command: '$ip rule show',
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
    );
  }

  static MultiVendorReport? _linuxRoute(String text) {
    final commandRe = RegExp(
      r'^(?:[^\r\n]*[#$][ \t]+)?ip[ \t]+(?:(-[46])[ \t]+)?'
      r'route(?:[ \t]+(.*))?$',
      caseSensitive: false,
    );
    final lineRe = RegExp(
      r'^(?:(unicast|local|broadcast|multicast|blackhole|unreachable|prohibit|throw|nat|anycast)[ \t]+)?'
      r'(default|[a-f0-9:.]+(?:/\d{1,3})?)(?:[ \t]+(.*))?$',
      caseSensitive: false,
    );
    final nextHop = RegExp(r'\b(?:via|dev|nexthop)\s+\S+');
    final discard = {'blackhole', 'unreachable', 'prohibit', 'throw'};
    final lines = text.split('\n').map((s) => s.trim()).toList();
    final commands = lines
        .map(commandRe.firstMatch)
        .whereType<RegExpMatch>()
        .toList();
    final invocation = commands.firstOrNull;
    final args = invocation?.group(2)?.trim() ?? '';
    final lookup = RegExp(r'^get\b', caseSensitive: false).hasMatch(args);
    final declaredAll = RegExp(
      r'\b(?:table|vrf)\s+all\b',
      caseSensitive: false,
    ).hasMatch(args);
    final tableNames = <String>{};
    var rows = 0;
    String? lookupRow;
    final neighborFields = RegExp(
      r"\blladdr\b|\b(?:REACHABLE|STALE|DELAY|PROBE|INCOMPLETE|FAILED|PERMANENT|NOARP)$",
      caseSensitive: false,
    );
    var sawIpv6 = false;
    var viaDefault = false;
    var devDefault = false;
    var multipathDefault = false;
    var discardDefault = false;
    for (var i = 0; i < lines.length; i++) {
      final m = lineRe.firstMatch(lines[i]);
      if (m == null) continue;
      final type = m.group(1)?.toLowerCase() ?? 'unicast';
      final dest = m.group(2)!.toLowerCase();
      final fields = m.group(3) ?? '';
      if (neighborFields.hasMatch(fields)) continue;
      final addr = dest.split('/').first;
      final prefix = dest.contains('/')
          ? int.tryParse(dest.split('/').last)
          : null;
      final ipv6 =
          addr.contains(':') &&
          Ipv6Tools.parse(addr) != null &&
          (prefix == null || prefix <= 128);
      final octets = addr.split('.');
      final ipv4 =
          octets.length == 4 &&
          octets.every((octet) {
            final n = int.tryParse(octet);
            return n != null && n >= 0 && n <= 255;
          }) &&
          (prefix == null || prefix <= 32);
      if (dest != 'default' && !ipv6 && !ipv4) continue;
      final multipath =
          i + 1 < lines.length && lines[i + 1].startsWith('nexthop ');
      if (!nextHop.hasMatch(fields) &&
          !multipath &&
          !(discard.contains(type) && invocation != null)) {
        continue;
      }
      rows++;
      if (lookup) lookupRow = lines[i];
      final table = RegExp(
        r'\btable\s+([A-Za-z0-9_.:-]+)',
      ).firstMatch(fields)?.group(1);
      tableNames.add(table ?? '');
      sawIpv6 |=
          ipv6 ||
          RegExp(r'\bvia\s+(?:inet6\s+)?[a-fA-F0-9]*:').hasMatch(fields);
      if (!const {'default', '0.0.0.0/0', '::/0'}.contains(dest)) continue;
      if (discard.contains(type)) {
        discardDefault = true;
      } else if (multipath || fields.contains('nexthop ')) {
        multipathDefault = true;
      } else if (RegExp(r'\bvia\s+\S+').hasMatch(fields)) {
        viaDefault = true;
      } else if (RegExp(r'\bdev\s+\S+').hasMatch(fields)) {
        devDefault = true;
      }
    }
    if (rows == 0 && invocation == null) return null;
    final family = invocation?.group(1) ?? (sawIpv6 ? '-6' : '');
    final ip = family.isEmpty ? 'ip' : 'ip $family';
    final next = ['$ip rule show', '$ip route get <destination> from <source>'];
    final en = <String>[];
    final ar = <String>[];
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    if (commands.length > 1 || declaredAll || tableNames.length > 1) {
      add(
        'This paste contains multiple routing tables or lookups. Compare one table or lookup at a time; a default in one table does not apply to every source.',
        'تعرض المخرجات عدة جداول أو عمليات بحث. افحص جدولاً أو بحثاً واحداً في كل مرة؛ المسار الافتراضي في جدول لا ينطبق على كل مصادر الحركة.',
      );
    } else if (lookup) {
      if (rows > 0) {
        if (rows == 1 && lookupRow != null) {
          add('Reported route: $lookupRow', 'المسار المعروض: $lookupRow');
        }
        add(
          'This lookup shows a route only for that destination and policy context. It does not prove traffic reaches the destination.',
          'تعرض عملية البحث مساراً لهذه الوجهة وضمن سياق السياسة فقط، ولا تثبت وصول الحركة إلى الوجهة.',
        );
      } else {
        add(
          'No readable route was returned for this lookup. Verify the source address, destination, and policy rules.',
          'لم يظهر مسار قابل للقراءة في نتيجة البحث. تحقق من عنوان المصدر والوجهة وقواعد التوجيه.',
        );
      }
    } else if (rows == 0) {
      add(
        'The capture contains no readable route rows. Paste the full route output for the intended family and table.',
        'لا تظهر صفوف مسارات قابلة للقراءة. أرسل المخرجات الكاملة لعائلة العناوين والجدول المقصودين.',
      );
    } else {
      if (viaDefault) {
        add(
          'A default via a next-hop address appears in the capture.',
          'يظهر مسار افتراضي عبر عنوان قفزة تالية في هذه اللقطة.',
        );
      }
      if (devDefault) {
        add(
          'A device-only default is present: a default route does not always need a via address.',
          'يوجد مسار افتراضي عبر واجهة فقط؛ لا يلزم دائماً وجود عنوان قفزة تالية.',
        );
      }
      if (multipathDefault) {
        add(
          'A multipath default is shown. Check the lookup for the actual flow before choosing a next hop.',
          'يظهر مسار افتراضي متعدد المسارات. افحص البحث للاتصال الفعلي قبل تحديد القفزة التالية.',
        );
      }
      if (discardDefault) {
        add(
          'A discard or policy fallback default is shown; do not treat it as a forwarding default.',
          'يظهر مسار افتراضي للإسقاط أو لمتابعة قواعد السياسة؛ لا تعتبره مسار تمرير افتراضياً.',
        );
      }
      if (!viaDefault && !devDefault && !multipathDefault && !discardDefault) {
        add(
          'No default is visible in these rows. This does not prove the host cannot reach remote networks: a more-specific route or a different policy table may apply.',
          'لا يظهر مسار افتراضي في هذه الصفوف. هذا لا يثبت انقطاع الوصول إلى الشبكات البعيدة؛ قد ينطبق مسار أكثر تحديداً أو جدول سياسة آخر.',
        );
      }
    }
    return MultiVendorReport(
      vendor: 'Linux',
      command: lookup ? '$ip route get' : '$ip route',
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
    );
  }

  static MultiVendorReport? _linuxInterfaces(String text) {
    final heading = RegExp(
      r'^\d+:\s+([A-Za-z0-9_.:-]+)(?:@[^:\s]+)?:\s+<([^>]*)>\s+(.+)$',
    );
    final address = RegExp(r'^(inet6?)\s+([^\s/]+)/(\d{1,3})(?:\s+(.*))?$');
    final stateRegex = RegExp(r'\bstate\s+([A-Z_]+)\b', caseSensitive: false);
    final lines = text.split('\n').map((line) => line.trim());
    final items =
        <(String, Set<String>, String, List<(String, String, String)>)>[];
    (String, Set<String>, String, List<(String, String, String)>)? current;
    for (final line in lines) {
      final m = heading.firstMatch(line);
      if (m != null) {
        final flags = m
            .group(2)!
            .toUpperCase()
            .split(',')
            .map((s) => s.trim())
            .toSet();
        final status =
            stateRegex.firstMatch(m.group(3)!)?.group(1)?.toUpperCase() ?? '';
        current = (m.group(1)!, flags, status, []);
        items.add(current);
        continue;
      }
      final a = address.firstMatch(line);
      if (a == null || current == null) continue;
      final family = a.group(1)!;
      final ip = a.group(2)!;
      final prefix = int.parse(a.group(3)!);
      final v4 = ip.split('.');
      final valid = family == 'inet6'
          ? prefix <= 128 && Ipv6Tools.parse(ip) != null
          : prefix <= 32 &&
                v4.length == 4 &&
                v4.every((part) {
                  final n = int.tryParse(part);
                  return n != null && n >= 0 && n <= 255;
                });
      if (valid) current.$4.add((family, '$ip/$prefix', a.group(4) ?? ''));
    }
    if (items.isEmpty) return null;

    final en = <String>[];
    final ar = <String>[];
    final next = <String>{};
    final facts = <String>{};
    for (final (name, flags, state, addresses) in items.take(20)) {
      void add(String english, String arabic) {
        en.add('$name: $english');
        ar.add('$name: $arabic');
      }

      final admin = flags.contains('UP');
      final status = state.isEmpty ? 'not shown' : state;
      final statusAr = state.isEmpty ? 'غير معروضة' : state;
      final adminEn = admin ? 'enabled' : 'disabled';
      final adminAr = admin ? 'مفعّل إدارياً' : 'معطّل إدارياً';
      add(
        'administratively $adminEn; operational state $status.',
        '$adminAr؛ الحالة التشغيلية $statusAr.',
      );
      if (flags.contains('NO-CARRIER') && flags.contains('LOWER_UP')) {
        add(
          'carrier flags conflict in this capture; check this interface again.',
          'علامات الحامل متعارضة في هذه اللقطة؛ أعد فحص الواجهة.',
        );
      } else if (flags.contains('NO-CARRIER')) {
        add(
          'no carrier reported; verify the local and peer link without assuming the cable is the cause.',
          'لا يظهر حامل للوصلة؛ افحص الوصلة المحلية والطرف الآخر دون افتراض أن الكابل هو السبب.',
        );
      } else if (flags.contains('LOWER_UP')) {
        add(
          'the driver reports lower-layer carrier; this does not establish application connectivity.',
          'يبلّغ برنامج التشغيل عن حامل الطبقة الأدنى؛ هذا لا يثبت اتصال التطبيق.',
        );
      }
      if (state == 'UNKNOWN') {
        add(
          'UNKNOWN alone is not evidence of a down interface.',
          'لا تعني UNKNOWN وحدها أن الواجهة متوقفة.',
        );
      }
      if (items.length == 1 && state == 'DOWN') facts.add('iface_link_down');
      for (final (family, address, flags) in addresses.take(10)) {
        final ipv6 = family == 'inet6';
        final ipLabel = ipv6 ? 'IPv6' : 'IPv4';
        add('$ipLabel $address.', '$ipLabel ‏$address.');
        if (!ipv6 && address.startsWith('169.254.')) {
          add(
            'this IPv4 address is link-local; it does not establish why it was assigned.',
            'عنوان IPv4 محلي للوصلة؛ هذا لا يحدد سبب تعيينه.',
          );
          if (items.length == 1) facts.add('apipa_169');
        }
        if (ipv6 && RegExp(r'\bdadfailed\b').hasMatch(flags)) {
          add(
            'duplicate-address detection is flagged failed for $address. Verify this address on the same link.',
            'يشير خرج $address إلى فشل اكتشاف العنوان المكرر. تحقق من العنوان على الوصلة نفسها.',
          );
        } else if (ipv6 && RegExp(r'\btentative\b').hasMatch(flags)) {
          add(
            '$address is tentative; do not treat it as a confirmed usable address.',
            'العنوان $address مؤقت أثناء التحقق؛ لا تعتبره عنواناً صالحاً مؤكداً.',
          );
        }
      }
      if (next.length < 8 &&
          (state == 'DOWN' || flags.contains('NO-CARRIER'))) {
        next.add('ip -s link show dev $name');
      }
    }
    next.addAll(['ip route', 'ip -6 route']);
    return MultiVendorReport(
      vendor: 'Linux',
      command: 'ip addr',
      findings: en,
      arabicFindings: ar,
      nextCommands: next.toList(),
      factTags: facts,
    );
  }

  static MultiVendorReport? _linux(String text, String lower) {
    final interfaces = _linuxInterfaces(text);
    if (interfaces != null) return interfaces;
    final isSs =
        lower.contains('netid') && lower.contains('local address:port') ||
        RegExp(
          r'^(?:tcp|udp)\s+(?:listen|estab)\b',
          multiLine: true,
        ).hasMatch(lower);
    final isFirewall =
        lower.contains('chain input (policy') ||
        lower.contains('status: active') &&
            lower.contains('to') &&
            lower.contains('action') ||
        (lower.contains('network:') && lower.contains('ethernets:'));

    final rule = _linuxPolicyRules(text);
    if (rule != null) return rule;
    final route = _linuxRoute(text);
    if (route != null) return route;
    if (!isSs && !isFirewall) return null;

    final findings = <String>[];
    final next = <String>[];
    final facts = <String>{};

    if (isSs) {
      findings.add(
        'Linux `ss` socket table detected — check `LISTEN` binds (`127.0.0.1` '
        'vs `0.0.0.0`) to confirm whether remote hosts can reach the service.',
      );
      next.add('ss -tulnp');
      next.add('sudo iptables -L -n -v');
      return MultiVendorReport(
        vendor: 'Linux',
        command: 'ss -tulnp',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (lower.contains('network:') && lower.contains('ethernets:')) {
      findings.add(
        'Netplan YAML detected — verify indentation, CIDR suffix (`/24`), and '
        '`routes: [{to: default, via: ...}]`, then test with `sudo netplan try`.',
      );
      next.add('ip addr');
      next.add('ip route');
      return MultiVendorReport(
        vendor: 'Linux',
        command: 'netplan',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    final dropPolicy = lower.contains('policy drop') || lower.contains('deny');
    if (dropPolicy) facts.add('acl_deny_hits');
    findings.add(
      'Linux host firewall (`iptables`/`ufw`) output detected${dropPolicy ? ' with DROP/DENY rules active' : ''}.',
    );
    next.add('sudo iptables -L -n -v');
    next.add('sudo ufw status verbose');
    return MultiVendorReport(
      vendor: 'Linux',
      command: lower.contains('chain ') ? 'iptables -L' : 'ufw status',
      findings: findings,
      nextCommands: next,
      factTags: facts,
    );
  }
}
