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
  final List<String> nextCommands;
  final Set<String> factTags;

  const MultiVendorReport({
    required this.vendor,
    required this.command,
    required this.findings,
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

  static MultiVendorReport? _linux(String text, String lower) {
    final isIpAddr =
        RegExp(
          r'^\d+:\s+(?:lo|eth|ens|enp|eno|wlan|br|docker|wg)\S*:',
          multiLine: true,
        ).hasMatch(lower) ||
        lower.contains('link/ether');
    final isIpRoute = RegExp(
      r'^(?:default\s+via|\d{1,3}(?:\.\d{1,3}){3}/\d+\s+dev)\b',
      multiLine: true,
    ).hasMatch(lower);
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

    if (!isIpAddr && !isIpRoute && !isSs && !isFirewall) return null;

    final findings = <String>[];
    final next = <String>[];
    final facts = <String>{};

    if (isIpRoute) {
      final hasDefault = lower.contains('default via');
      if (!hasDefault) {
        facts.add('no_default_route');
        findings.add(
          'Linux `ip route` shows no `default via` gateway — host cannot '
          'reach remote subnets (Cisco IOS equivalent: `show ip route`).',
        );
      } else {
        findings.add('Linux `ip route` includes a `default via` gateway.');
      }
      next.add('ip addr show');
      next.add('ip neigh show');
      return MultiVendorReport(
        vendor: 'Linux',
        command: 'ip route',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

    if (isIpAddr) {
      final hasApipa = lower.contains('169.254.');
      final hasDown = RegExp(r'\bstate\s+down\b').hasMatch(lower);
      if (hasApipa) {
        facts.add('apipa_169');
        findings.add(
          'Linux interface holds a `169.254.x.x` link-local IP — DHCP '
          'lease failed.',
        );
      }
      if (hasDown) {
        facts.add('iface_link_down');
        findings.add('One or more Linux interfaces report `state DOWN`.');
      }
      if (findings.isEmpty) {
        findings.add(
          'Linux `ip addr` addressing detected (Cisco IOS equivalent: '
          '`show ip interface brief`).',
        );
      }
      next.add('ip route');
      next.add('ip -s link');
      return MultiVendorReport(
        vendor: 'Linux',
        command: 'ip addr',
        findings: findings,
        nextCommands: next,
        factTags: facts,
      );
    }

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
