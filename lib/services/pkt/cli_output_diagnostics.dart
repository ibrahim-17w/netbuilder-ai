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
        _analyzePingOrTracert(text) ??
        _analyzeLoneLines(text);
  }

  // --- single lines, copied without the command or the header -------------

  /// Up to this many pasted lines are read line by line; more is a whole
  /// output and belongs to the readers above.
  static const int _loneLineLimit = 12;

  static final RegExp _interfaceState = RegExp(
    r'^([A-Za-z][A-Za-z0-9/-]*\d(?:/\d+)*)\s+is\s+'
    r'(administratively\s+down|up|down),?\s+line\s+protocol\s+is\s+(up|down)'
    r'(?:\s+\(([^)]+)\))?\s*[.]*$',
    caseSensitive: false,
  );

  static final RegExp _portStatusRow = RegExp(
    r'^((?:Fa|Gi|Te|Se|Fo|Tw|Hu)\d+(?:/\d+){1,2}|'
    r'(?:Fast|Gigabit|TenGigabit|FortyGigabit)Ethernet[\d/]+)\s+'
    r'((?:[A-Za-z].*?\s+){0,3})?'
    r'(connected|notconnect|err-disabled|disabled|suspended|monitoring)\s+'
    r'(\S+)\s+(a-full|a-half|full|half|auto)\s+(\S+)\s+(\S+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _macRow = RegExp(
    r'^(\d{1,4})\s+([0-9a-fA-F]{4}\.[0-9a-fA-F]{4}\.[0-9a-fA-F]{4})\s+'
    r'(dynamic|static|self)\s+(\S+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _arpRow = RegExp(
    r'^Internet\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\S+)\s+'
    r'(Incomplete|[0-9a-fA-F]{4}\.[0-9a-fA-F]{4}\.[0-9a-fA-F]{4})\s+'
    r'(\S+)\s+(\S+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _routeRow = RegExp(
    r'^(C|L|S\*?|O|D|R|B|I|i|E)\s+(\S+)\s+(?:\[[^\]]+\]\s+)?'
    r'(?:is directly connected,\s*|via\s+)(\S+?)'
    r'(?:,\s*(?:\d\d:\d\d:\d\d,\s*)?(\S+))?\s*$',
    caseSensitive: false,
  );

  static final RegExp _ospfNeighborRow = RegExp(
    r'^(\d{1,3}(?:\.\d{1,3}){3})\s+(\d+)\s+([A-Za-z][A-Za-z0-9/-]*)\s+'
    r'(\d\d:\d\d:\d\d)\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\S+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _replyFrom = RegExp(
    r'^Reply from (\d{1,3}(?:\.\d{1,3}){3})[:\s]+(.*)$',
    caseSensitive: false,
  );

  /// One pasted line of output with no command in front of it: a row of
  /// `show interfaces status` or of the MAC address table, an interface
  /// state line, a single ping reply, an ARP entry, one route. The readers
  /// above need their header; a student copies the one line that looks wrong.
  static ({
    String text,
    List<Map<String, dynamic>> fixes,
    String preview,
    String summary,
  })?
  _analyzeLoneLines(String text) {
    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty || lines.length > _loneLineLimit) return null;
    final b = StringBuffer();
    var matched = 0;
    for (final line in lines) {
      final note = _loneLineNote(line);
      if (note == null) continue;
      matched++;
      if (matched == 1) b.writeln('What that line says:');
      final shown = line.length > 56 ? '${line.substring(0, 56)}...' : line;
      b.writeln('- `$shown`');
      b.writeln('  $note');
    }
    if (matched == 0) return null;
    return (
      text: b.toString().trimRight(),
      fixes: const [],
      preview: '',
      summary: '',
    );
  }

  static String? _loneLineNote(String line) {
    final state = _interfaceState.firstMatch(line);
    if (state != null) {
      final iface = state.group(1)!;
      final status = state
          .group(2)!
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ');
      final proto = state.group(3)!.toLowerCase();
      final reason = state.group(4)?.toLowerCase() ?? '';
      final tail = reason.isEmpty ? '' : ' The line adds: "$reason".';
      if (status == 'administratively down') {
        return '$iface is shut down in the configuration: `interface $iface` '
            'then `no shutdown`.';
      }
      if (status == 'down') {
        return '$iface has no physical link (the first "down" is layer 1). '
            'Check the cable, the port it is in, and that the device at the '
            'other end is on and has finished booting.$tail';
      }
      if (proto == 'down') {
        return '$iface has a link but its line protocol is down (layer 2). '
            'On Ethernet the far end is usually shut or err-disabled; on a '
            'serial link the clock rate, the encapsulation or the far end is '
            'missing.$tail';
      }
      return '$iface is up/up: the link and the line protocol are both '
          'working, so anything failing above it is not this port.$tail';
    }

    final port = _portStatusRow.firstMatch(line);
    if (port != null) {
      final name = port.group(1)!;
      final status = port.group(3)!.toLowerCase();
      final vlan = port.group(4)!;
      final duplex = port.group(5)!;
      final speed = port.group(6)!;
      switch (status) {
        case 'connected':
          return 'Port $name is up: VLAN $vlan, duplex $duplex, speed $speed. '
              'Nothing to fix on this port.';
        case 'notconnect':
          return 'Port $name has no link: nothing is plugged in, the cable is '
              'in another port, or the device at the other end is off.';
        case 'err-disabled':
          return 'Port $name was shut off by a protection feature (port '
              'security, BPDU Guard, a loop). Fix the cause, then `shutdown` '
              'and `no shutdown` on the port.';
        case 'disabled':
          return 'Port $name is shut down in the configuration: '
              '`interface $name` then `no shutdown`.';
        case 'suspended':
          return 'Port $name is suspended: its VLAN no longer exists or is '
              'suspended. `show vlan brief` shows whether VLAN $vlan is there.';
      }
      return 'Port $name reports "$status" (VLAN $vlan, $duplex, $speed).';
    }

    final mac = _macRow.firstMatch(line);
    if (mac != null) {
      final vlan = mac.group(1)!;
      final address = mac.group(2)!;
      final type = mac.group(3)!.toLowerCase();
      final portName = mac.group(4)!;
      if (type == 'self') {
        return '$address is the switch\'s own address on $portName '
            '(VLAN $vlan).';
      }
      return 'The switch has learned $address on port $portName in VLAN '
          '$vlan${type == 'static' ? ' (configured by hand)' : ''}: the '
          'device on that port has sent at least one frame.';
    }

    final arp = _arpRow.firstMatch(line);
    if (arp != null) {
      final ip = arp.group(1)!;
      final entry = arp.group(3)!;
      final iface = arp.group(5)!;
      if (entry.toLowerCase() == 'incomplete') {
        return 'ARP for $ip got no answer on $iface: no device with that '
            'address is on this segment - a wrong address, a different VLAN, '
            'or a host that is off.';
      }
      return '$ip is at $entry, reached through $iface.';
    }

    final route = _routeRow.firstMatch(line);
    if (route != null) {
      final code = route.group(1)!;
      final prefix = route.group(2)!;
      final via = route.group(3)!;
      const sources = {
        'C': 'a directly connected network',
        'L': 'a local address of this router',
        'S': 'a static route',
        'S*': 'the static default route',
        'O': 'learned by OSPF',
        'D': 'learned by EIGRP',
        'R': 'learned by RIP',
        'B': 'learned by BGP',
        'I': 'learned by IS-IS',
        'i': 'learned by IS-IS',
        'E': 'learned by EIGRP (external)',
      };
      final source = sources[code] ?? 'a route of code $code';
      if (via.toLowerCase() == 'connected,') {
        final iface = route.group(4) ?? '';
        return '$prefix is $source, on $iface.';
      }
      return '$prefix is $source, through $via.';
    }

    final neighbor = _ospfNeighborRow.firstMatch(line);
    if (neighbor != null) {
      final id = neighbor.group(1)!;
      final ospfState = neighbor.group(3)!.toUpperCase();
      final address = neighbor.group(5)!;
      final iface = neighbor.group(6)!;
      if (ospfState.startsWith('FULL')) {
        return 'OSPF neighbour $id ($address on $iface) is in state '
            '$ospfState: the adjacency is fully formed.';
      }
      return 'OSPF neighbour $id ($address on $iface) is only in state '
          '$ospfState. EXSTART or EXCHANGE usually means an MTU mismatch, '
          '2WAY without a DR is normal on broadcast links, and anything '
          'lower means hellos are not getting through.';
    }

    final reply = _replyFrom.firstMatch(line);
    if (reply != null) {
      final ip = reply.group(1)!;
      final rest = reply.group(2)!;
      final time = RegExp(
        r'time[=<](\d+)\s*ms',
        caseSensitive: false,
      ).firstMatch(rest);
      final ttl = RegExp(
        r'ttl[=<](\d+)',
        caseSensitive: false,
      ).firstMatch(rest);
      final bits = [
        if (time != null) 'in ${time.group(1)} ms',
        if (ttl != null) 'with TTL ${ttl.group(1)}',
      ];
      return '$ip answered${bits.isEmpty ? '' : ' (${bits.join(', ')})'}: the '
          'path there and back is working.';
    }
    return null;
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
    // One row copied without its header is still a row: the shape alone
    // (interface, address, YES/NO, method, status, protocol) is distinctive.
    if (!hasHeader && rows.isEmpty) return null;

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
    bool validIp(String value) {
      final octets = value.split('.');
      return octets.length == 4 &&
          octets.every(
            (x) => RegExp(r'^\d{1,3}$').hasMatch(x) && int.parse(x) <= 255,
          );
    }

    final ipv4 = RegExp(r'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])');
    if (isTracert) {
      final header =
          RegExp(
            r'^\s*Tracing\s+route\s+to\s+([^\r\n]+)',
            caseSensitive: false,
            multiLine: true,
          ).firstMatch(text)?.group(1) ??
          '';
      final target = ipv4.firstMatch(header)?.group(0);
      final rows = RegExp(r'^[ \t]*(\d{1,3})[ \t]+([^\r\n]+)$', multiLine: true)
          .allMatches(text)
          .where(
            (row) => RegExp(
              r'(?:\bms\b|\*|timed out|unreachable)',
              caseSensitive: false,
            ).hasMatch(row[2]!),
          )
          .toList();
      final unanswered = <String>[];
      String? lastIp;
      String? lastHop;
      bool reached = false;
      for (final row in rows) {
        final n = row[1]!;
        final details = row[2]!;
        final ip = ipv4.firstMatch(details)?.group(0);
        if (ip != null && validIp(ip)) {
          lastIp = ip;
          lastHop = n;
          if (target != null &&
              target == ip &&
              !RegExp(
                r'unreachable|timed out',
                caseSensitive: false,
              ).hasMatch(details)) {
            reached = true;
          }
        } else if (details.contains('*') ||
            details.toLowerCase().contains('timed out')) {
          unanswered.add(n);
        }
      }
      if (rows.isEmpty) {
        b.writeln(
          '- No hop rows were included. Paste the numbered hop rows below the trace header.',
        );
      } else if (reached) {
        b.writeln('- The target responded at `$target` in the pasted trace.');
        if (unanswered.isNotEmpty) {
          b.writeln(
            '- Intermediate hop(s) ${unanswered.join(', ')} did not reply; later replies show that this alone did not stop the trace.',
          );
        }
      } else {
        final last = lastIp == null
            ? ''
            : ' Last reported address: `$lastIp` (hop $lastHop).';
        b.writeln(
          '- Reaching the target is not confirmed by the pasted trace.$last',
        );
        if (unanswered.isNotEmpty) {
          b.writeln(
            '- No reply shown at hop(s) ${unanswered.join(', ')}. A timeout alone does not identify a broken device.',
          );
        }
      }
    } else {
      final unreachable = RegExp(
        r'^(?:Reply from\s+([^\s:]+)[:\s]+)?[^\r\n]*Destination\s+(?:host|net|network)\s+unreachable',
        caseSensitive: false,
        multiLine: true,
      ).firstMatch(text);
      final echo = RegExp(
        r'^Reply from\s+([^\s:]+)[:\s]+[^\r\n]*(?:bytes=\d+|TTL=\d+)',
        caseSensitive: false,
        multiLine: true,
      ).allMatches(text).map((m) => m[1]!).toSet();
      final counts = RegExp(
        r'Packets:\s*Sent\s*=\s*(\d+),\s*Received\s*=\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(text);
      // Counters with nothing received, or a shown timeout, are loss. The
      // counters line alone would leave the user with no next step.
      final showsLoss =
          (counts != null && int.parse(counts[2]!) == 0) ||
          RegExp(
            r'Request\s+timed\s+out|100%\s+loss|Success\s+rate\s+is\s+0\s+percent',
            caseSensitive: false,
          ).hasMatch(text);
      const lossGuidance =
          '- The output shows a timeout or loss. Verify the gateway first, '
          'then the return route (routing in both directions); this output '
          'alone does not identify the fault.';
      if (unreachable != null) {
        final from = unreachable[1];
        b.writeln(
          '- Destination unreachable${from == null ? '' : ' reported by `$from`'}: this is an error reply, not proof the target answered. Check the gateway and routing in both directions.',
        );
      }
      if (echo.isNotEmpty) {
        b.writeln(
          '- Echo reply shown from ${echo.map((ip) => '`$ip`').join(', ')}.',
        );
      }
      if (counts != null) {
        final sent = int.parse(counts[1]!);
        final received = int.parse(counts[2]!);
        if (received <= sent) {
          b.writeln(
            '- The pasted counters report $received of $sent received. Counters alone do not identify the responding device.',
          );
          if (showsLoss) b.writeln(lossGuidance);
        } else {
          b.writeln(
            '- The pasted counters do not agree. Paste the complete output before interpreting it.',
          );
        }
      } else if (showsLoss) {
        b.writeln(lossGuidance);
      } else if (echo.isEmpty && unreachable == null) {
        b.writeln(
          '- No reply lines and no packet counts were included. Paste the replies or sent/received summary to tell what happened.',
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
