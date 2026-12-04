import 'pkt_engine_builder.dart';

/// Deterministic offline analyzer for pasted live CLI/OS diagnostic outputs
/// (`show ip interface brief`, `show ip ospf neighbor`, `show ip route`,
/// `show interfaces trunk`, `show vlan brief`, `ipconfig`, `ping`, `tracert`).
class CliOutputDiagnostics {
  const CliOutputDiagnostics._();

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  analyze(String rawText, {Map<String, dynamic>? analysis}) {
    final text = rawText.trim();
    if (text.isEmpty || !text.contains('\n') && text.length < 40) {
      // Single-line ping/ipconfig/neighbor lines are still accepted when their
      // strict signature matches below.
    }

    return _analyzeShowIpIntBrief(text, analysis: analysis) ??
        _analyzeOspfNeighbor(text, analysis: analysis) ??
        _analyzeShowIpRoute(text) ??
        _analyzeInterfacesTrunk(text) ??
        _analyzeVlanBrief(text) ??
        _analyzeIpconfig(text, analysis: analysis) ??
        _analyzePingOrTracert(text);
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeShowIpIntBrief(String text, {Map<String, dynamic>? analysis}) {
    final hasHeader = RegExp(
      r'Interface\s+IP-Address\s+OK\?\s+Method\s+Status\s+Protocol',
      caseSensitive: false,
    ).hasMatch(text);
    final rowRe = RegExp(
      r'^([A-Za-z][A-Za-z0-9/-]*(?:\.\d+)?)\s+'
      r'(\d{1,3}(?:\.\d{1,3}){3}|unassigned)\s+'
      r'(?:YES|NO)\s+\S+\s+'
      r'(administratively\s+down|up|down)\s+'
      r'(up|down)\b',
      caseSensitive: false,
      multiLine: true,
    );
    final rows = rowRe.allMatches(text).toList();
    if (!hasHeader && rows.length < 2) return null;
    if (rows.isEmpty) return null;

    final adminDown = <String>[];
    final protoDown = <String>[];
    final unassignedUp = <String>[];
    final healthy = <String>[];
    final fixes = <Map<String, dynamic>>[];

    final targetDevice = _inferSingleRouterOrMatchingDevice(text, analysis);

    for (final m in rows) {
      final iface = m.group(1)!;
      final ip = m.group(2)!.toLowerCase();
      final status = m.group(3)!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      final proto = m.group(4)!.toLowerCase();
      if (status == 'administratively down') {
        adminDown.add('$iface ($ip)');
        if (targetDevice != null) {
          final normIf = normalizePortName(iface);
          fixes.add({
            'id': 'cli_noshut_${targetDevice}_$iface',
            'device': targetDevice,
            'severity': 'high',
            'text': 'Enable $iface on $targetDevice (`no shutdown`)',
            'fix_cli': ['interface $normIf', 'no shutdown'],
          });
        }
      } else if (status == 'up' && proto == 'down') {
        protoDown.add('$iface ($ip)');
      } else if (status == 'down' && proto == 'down') {
        protoDown.add('$iface (up/down or down/down)');
      } else if (status == 'up' && proto == 'up') {
        if (ip == 'unassigned' &&
            !iface.toLowerCase().startsWith('fastethernet0/')) {
          unassignedUp.add(iface);
        } else {
          healthy.add('$iface -> $ip');
        }
      }
    }

    final b = StringBuffer()
      ..writeln('**`show ip interface brief` diagnosis**')
      ..writeln();
    if (adminDown.isNotEmpty) {
      b.writeln(
        '- **Administratively shut down (${adminDown.length}):** '
        '${adminDown.join(', ')} — run `no shutdown` on each needed interface.',
      );
    }
    if (protoDown.isNotEmpty) {
      b.writeln(
        '- **Line/protocol down (${protoDown.length}):** '
        '${protoDown.join(', ')} — check cable connection, peer `no shutdown`, '
        'speed/duplex, encapsulation, or `clock rate` on a serial DCE side.',
      );
    }
    if (unassignedUp.isNotEmpty) {
      b.writeln(
        '- **Up without an IP address:** ${unassignedUp.join(', ')} — normal '
        'for L2 switchports or subinterface parents, otherwise assign `ip address`.',
      );
    }
    if (adminDown.isEmpty && protoDown.isEmpty) {
      b.writeln(
        '- **All parsed interfaces are up/up** (${healthy.length} healthy).',
      );
    }

    return (
      text: b.toString().trimRight(),
      fixes: fixes,
      preview: fixes.isEmpty
          ? ''
          : fixes.map((f) => '- ${f['text']}').join('\n'),
      summary: fixes.isEmpty
          ? ''
          : 'Enable ${fixes.length} administratively down interface(s) on $targetDevice',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeOspfNeighbor(String text, {Map<String, dynamic>? analysis}) {
    final hasHeader = RegExp(
      r'Neighbor\s+ID\s+Pri\s+State',
      caseSensitive: false,
    ).hasMatch(text);
    final rowRe = RegExp(
      r'^(\d{1,3}(?:\.\d{1,3}){3})\s+\d+\s+'
      r'(FULL|EXSTART|EXCHANGE|LOADING|INIT|2WAY|ATTEMPT|DOWN)(?:/\S*)?\s+\S+\s+'
      r'\d{1,3}(?:\.\d{1,3}){3}\s+(\S+)',
      caseSensitive: false,
      multiLine: true,
    );
    final rows = rowRe.allMatches(text).toList();
    if (!hasHeader && rows.isEmpty) return null;

    final b = StringBuffer()
      ..writeln('**OSPF Neighbor State Diagnosis**')
      ..writeln();
    if (rows.isEmpty) {
      b.writeln(
        '- Neighbor table is empty — check `show ip ospf interface`, verify '
        'both ends use the same Area ID, subnet mask, Hello/Dead timers, and '
        'aren\'t blocked by `passive-interface` or ACLs.',
      );
      return (
        text: b.toString().trimRight(),
        fixes: const [],
        preview: '',
        summary: '',
      );
    }

    var issues = 0;
    for (final m in rows) {
      final nbrId = m.group(1)!;
      final state = m.group(2)!.toUpperCase();
      final iface = m.group(3)!;
      switch (state) {
        case 'FULL':
          b.writeln(
            '- Neighbor `$nbrId` on `$iface`: **FULL** (healthy adjacency).',
          );
        case 'EXSTART':
        case 'EXCHANGE':
          issues++;
          b.writeln(
            '- Neighbor `$nbrId` on `$iface` stuck in **$state** — almost '
            'always an **IP MTU mismatch** (`show interface $iface` / `ip mtu`) '
            'or duplicate Router ID.',
          );
        case 'INIT':
          issues++;
          b.writeln(
            '- Neighbor `$nbrId` on `$iface` stuck in **INIT** — hellos are '
            'one-way. Check ACLs blocking multicast `224.0.0.5`, asymmetric '
            'authentication, or Layer-2 reachability.',
          );
        case '2WAY':
          b.writeln(
            '- Neighbor `$nbrId` on `$iface` is in **2WAY** — normal between '
            'two `DROTHER` routers on Ethernet; problematic only if **both** '
            'sides set `ip ospf priority 0`.',
          );
        default:
          issues++;
          b.writeln(
            '- Neighbor `$nbrId` on `$iface` is **$state** — adjacency has not converged.',
          );
      }
    }
    if (issues == 0) {
      b.writeln(
        '\nNo broken OSPF states detected; if routes are still missing, check `show ip route ospf` and matching subnet masks.',
      );
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeShowIpRoute(String text) {
    final hasHeader = RegExp(
      r'Gateway\s+of\s+last\s+resort|Codes:\s*[A-Z]\s*-\s*connected',
      caseSensitive: false,
    ).hasMatch(text);
    final routeLines = RegExp(
      r'^[CSORDB\*]\s+[^\n]+',
      multiLine: true,
    ).allMatches(text).toList();
    if (!hasHeader && routeLines.length < 2) return null;

    final noDefault = RegExp(
      r'Gateway\s+of\s+last\s+resort\s+is\s+not\s+set',
      caseSensitive: false,
    ).hasMatch(text);
    final hasOspf = RegExp(r'^O', multiLine: true).hasMatch(text);
    final hasStatic = RegExp(r'^S', multiLine: true).hasMatch(text);
    final connectedCount = RegExp(
      r'^C\s+',
      multiLine: true,
    ).allMatches(text).length;

    final b = StringBuffer()
      ..writeln('**`show ip route` Diagnosis**')
      ..writeln()
      ..writeln('- **Connected subnets (`C`):** $connectedCount')
      ..writeln(
        '- **Static / Dynamic:** '
        '${hasStatic ? 'static routes present' : 'no static routes'}, '
        '${hasOspf ? 'OSPF routes present' : 'no OSPF (`O`) routes learned'}',
      );
    if (noDefault) {
      b.writeln(
        '- **Warning:** `Gateway of last resort is not set` — add a default '
        'route (`ip route 0.0.0.0 0.0.0.0 <next-hop>`) or verify '
        '`default-information originate` if this router needs upstream exit.',
      );
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeInterfacesTrunk(String text) {
    if (!RegExp(
      r'Port\s+Mode\s+Encapsulation\s+Status\s+Native\s+vlan',
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }
    final ports = RegExp(
      r'^([A-Za-z0-9/-]+)\s+\S+\s+\S+\s+(trunking|not-trunking)\s+(\d+)',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(text).toList();
    final b = StringBuffer()
      ..writeln('**`show interfaces trunk` Diagnosis**')
      ..writeln();
    if (ports.isEmpty) {
      b.writeln(
        '- No active trunk links listed — verify `switchport mode trunk` and '
        'that at least one end is configured as trunk/desirable.',
      );
    } else {
      for (final p in ports) {
        b.writeln(
          '- Port `${p.group(1)}`: status **${p.group(2)}**, native VLAN `${p.group(3)}` '
          '(ensure both ends of the trunk agree on native VLAN and allowed VLANs).',
        );
      }
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeVlanBrief(String text) {
    if (!RegExp(
      r'VLAN\s+Name\s+Status\s+Ports',
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }
    final rows = RegExp(
      r'^(\d{1,4})\s+(\S+)\s+(active|suspended|act/lshut)\s*(.*)$',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(text).toList();
    final suspended = <String>[];
    final emptyCustom = <String>[];
    for (final r in rows) {
      final id = int.tryParse(r.group(1)!) ?? 0;
      final name = r.group(2)!;
      final status = r.group(3)!.toLowerCase();
      final ports = r.group(4)!.trim();
      if (status != 'active') suspended.add('VLAN $id ($name: $status)');
      if (id > 1 && id < 1002 && ports.isEmpty) {
        emptyCustom.add('VLAN $id ($name)');
      }
    }
    final b = StringBuffer()
      ..writeln('**`show vlan brief` Diagnosis**')
      ..writeln()
      ..writeln('- Parsed ${rows.length} VLAN entry/entries.');
    if (suspended.isNotEmpty) {
      b.writeln(
        '- **Non-active VLANs:** ${suspended.join(', ')} — verify `no shutdown` under `vlan <id>` and `state active`.',
      );
    }
    if (emptyCustom.isNotEmpty) {
      b.writeln(
        '- **Custom VLANs with no access ports shown:** ${emptyCustom.join(', ')} '
        '(remember trunk ports do NOT appear under `show vlan brief`; check `show interfaces trunk` too).',
      );
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeIpconfig(String text, {Map<String, dynamic>? analysis}) {
    final ipMatch = RegExp(
      r'IP(?:v4)?\s+Address[^:]*:\s*(\d{1,3}(?:\.\d{1,3}){3})',
      caseSensitive: false,
    ).firstMatch(text);
    final hasMaskOrGw = RegExp(
      r'(?:Subnet\s+Mask|Default\s+Gateway)[\s.]*:',
      caseSensitive: false,
    ).hasMatch(text);
    if (ipMatch == null || !hasMaskOrGw) return null;

    final ip = ipMatch.group(1)!;
    final gwMatch = RegExp(
      r'Default\s+Gateway[^:]*:\s*(\d{1,3}(?:\.\d{1,3}){3}|)',
      caseSensitive: false,
    ).firstMatch(text);
    final gw = gwMatch?.group(1)?.trim() ?? '';

    final b = StringBuffer()
      ..writeln('**`ipconfig` Diagnosis**')
      ..writeln();
    if (ip.startsWith('169.254.')) {
      b.writeln(
        '- **APIPA address (`$ip`):** DHCP discovery failed — the host never received a lease.',
      );
      b.writeln(
        '- Check: (1) access port VLAN assignment, (2) DHCP server or router pool enabled, '
        '(3) `ip helper-address <dhcp-server-ip>` on the router LAN interface if the DHCP server sits in another subnet.',
      );
      if (analysis != null) {
        final dhcpDevs = ((analysis['devices'] as List?) ?? const [])
            .whereType<Map>()
            .where((d) {
              final svcs = (d['services'] as List?) ?? const [];
              final pools = (d['dhcpPools'] as List?) ?? const [];
              return svcs.any((s) => '$s'.toLowerCase().contains('dhcp')) ||
                  pools.isNotEmpty;
            })
            .map((d) => '${d['name']}')
            .toList();
        if (dhcpDevs.isNotEmpty) {
          b.writeln(
            '- **In this `.pkt` save:** DHCP is configured on ${dhcpDevs.join(', ')}; '
            'you can ask me `"give all PCs DHCP"` or `"add ip helper-address ..."` to prepare fixes.',
          );
        }
      }
    } else if (ip == '0.0.0.0') {
      b.writeln(
        '- **IP is `0.0.0.0`:** Interface is disconnected, shut down, or waiting for DHCP.',
      );
    } else {
      b.writeln('- **IPv4:** `$ip`');
      if (gw.isEmpty || gw == '0.0.0.0') {
        b.writeln(
          '- **Warning:** Default Gateway is missing — host can only reach its local subnet until a gateway is configured.',
        );
      } else {
        b.writeln(
          '- **Default Gateway:** `$gw` (ping `$gw` first to verify L2 + gateway reachability).',
        );
      }
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzePingOrTracert(String text) {
    final isPing =
        RegExp(
          r'Pinging\s+\S+\s+with\s+\d+\s+bytes',
          caseSensitive: false,
        ).hasMatch(text) ||
        RegExp(
          r'Packets:\s*Sent\s*=\s*\d+,\s*Received\s*=\s*\d+',
          caseSensitive: false,
        ).hasMatch(text) ||
        RegExp(
          r'Success\s+rate\s+is\s+\d+\s+percent',
          caseSensitive: false,
        ).hasMatch(text);
    final isTracert = RegExp(
      r'Tracing\s+route\s+to\s+\S+',
      caseSensitive: false,
    ).hasMatch(text);
    if (!isPing && !isTracert) return null;

    final b = StringBuffer()
      ..writeln(isTracert ? '**`tracert` Diagnosis**' : '**`ping` Diagnosis**')
      ..writeln();

    if (isPing) {
      final hasTimeout = RegExp(
        r'Request\s+timed\s+out|100%\s+loss|Success\s+rate\s+is\s+0\s+percent',
        caseSensitive: false,
      ).hasMatch(text);
      final hasUnreach = RegExp(
        r'Destination\s+(?:host|net)\s+unreachable',
        caseSensitive: false,
      ).hasMatch(text);
      if (hasUnreach) {
        b.writeln(
          '- **Destination unreachable:** A router along the path has no route '
          'to the destination subnet (or ARP failed locally). Check `show ip route` '
          'and default gateway.',
        );
      } else if (hasTimeout) {
        b.writeln(
          '- **All/some packets timed out:** Packet either failed to reach the '
          'target OR the **return route** back from target to source is missing. '
          'Verify gateway ping first, then bidirectional routes/NAT/ACLs.',
        );
      } else {
        b.writeln('- Ping output shows replies succeeding.');
      }
    } else {
      final hops = RegExp(
        r'^\s*(\d+)\s+(.*)$',
        multiLine: true,
      ).allMatches(text).toList();
      final timedOutHops = <String>[];
      String? lastGoodHop;
      for (final h in hops) {
        final hopNum = h.group(1)!;
        final rest = h.group(2)!;
        if (rest.contains('Request timed out') ||
            rest.trim().startsWith('* * *')) {
          timedOutHops.add(hopNum);
        } else {
          final ipM = RegExp(r'(\d{1,3}(?:\.\d{1,3}){3})').firstMatch(rest);
          if (ipM != null) lastGoodHop = 'hop $hopNum (`${ipM.group(1)}`)';
        }
      }
      if (timedOutHops.isEmpty) {
        b.writeln('- Traceroute completed without stalled hops.');
      } else {
        b.writeln(
          '- Traceroute stalled at hop(s) ${timedOutHops.join(', ')}'
          '${lastGoodHop == null ? '' : ' right after $lastGoodHop'}.',
        );
        b.writeln(
          '- Inspect routing table (`show ip route`) and interface states on '
          '${lastGoodHop ?? 'the first gateway'} and the next hop.',
        );
      }
    }
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static String? _inferSingleRouterOrMatchingDevice(
    String text,
    Map<String, dynamic>? analysis,
  ) {
    if (analysis == null) return null;
    final devices = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .toList();
    final low = text.toLowerCase();
    for (final d in devices) {
      final name = '${d['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      if (RegExp(
        '(?:^|\\s)${RegExp.escape(name.toLowerCase())}[>#]',
      ).hasMatch(low)) {
        return name;
      }
    }
    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .toList();
    if (routers.length == 1) return '${routers.first['name']}';
    return null;
  }
}
