import '../network_math.dart';
import '../network_tools.dart';
import '../semantic_intent_normalizer.dart';

/// Result returned by [PktGoalRecipes.plan] when a plain-English goal expands
/// cleanly into multi-device capture edits (or needs one missing credential/input).
class PktGoalPlan {
  final List<Map<String, dynamic>> fixes;
  final String preview;
  final String summary;
  final String? clarificationQuestion;

  const PktGoalPlan({
    required this.fixes,
    required this.preview,
    required this.summary,
    this.clarificationQuestion,
  });
}

/// Expands high-level multi-device goals on an active `.pkt` capture into
/// deterministic surgical ops (`fix_cli`, `host_port`, `server_service`).
class PktGoalRecipes {
  const PktGoalRecipes._();

  static final RegExp _readOnlyLeadRe = RegExp(
    r'^(?:why|what|how|explain|describe|tell\s+me|show|list|which|where|when|who|compare|diff|difference|are\s+there|is\s+there|summarize|summarise|overview|check\s+(?:for|the|this)|find\s+(?:the\s+)?errors?|what\s+if)\b',
    caseSensitive: false,
  );

  static final RegExp _politeLeadRe = RegExp(
    r'^(?:please\s+)?(?:(?:can|could|would|will)\s+you(?:\s+please)?\s+)?',
    caseSensitive: false,
  );

  static PktGoalPlan? plan(String rawQuestion, Map<String, dynamic> analysis) {
    final normalized = SemanticIntentNormalizer.normalize(rawQuestion);
    if (normalized.isEmpty) return null;
    if (_readOnlyLeadRe.hasMatch(normalized)) return null;
    if (RegExp(
      r'\b(?:fix|repair)\s+(?:the\s+|this\s+|my\s+)?plan\b',
      caseSensitive: false,
    ).hasMatch(normalized)) {
      return null;
    }

    final body = normalized.replaceFirst(_politeLeadRe, '').trim();
    if (body.isEmpty || _readOnlyLeadRe.hasMatch(body)) return null;

    final devices = <Map<String, dynamic>>[
      for (final raw in (analysis['devices'] as List?) ?? const [])
        if (raw is Map && '${raw['name'] ?? ''}'.trim().isNotEmpty)
          Map<String, dynamic>.from(raw),
    ];
    if (devices.isEmpty) return null;
    final interfaces = <Map<String, dynamic>>[
      for (final raw in (analysis['interfaces'] as List?) ?? const [])
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];
    final links = <Map<String, dynamic>>[
      for (final raw in (analysis['links'] as List?) ?? const [])
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];

    return _planCentralDhcp(body, devices, interfaces, links) ??
        _planOspfEverywhere(body, devices, interfaces) ??
        _planOspfAdvanced(body, devices, interfaces, links) ??
        _planSshEverywhere(body, devices) ??
        _planNoShutAllDown(body, devices, interfaces) ??
        _planRouterOnAStick(body, devices, interfaces, links) ??
        _planNatOverload(body, devices, interfaces, links) ??
        _planExtendedAcl(body, devices, interfaces) ??
        _planSwitchHardening(body, devices, interfaces, links) ??
        _planRouterDhcpPools(body, devices, interfaces) ??
        _planEtherChannelLacp(body, devices, links) ??
        _planHsrp(body, devices, interfaces) ??
        _planL3SwitchSvi(body, devices, interfaces) ??
        _planDhcpRelay(body, devices, interfaces) ??
        _planGreIpsecVpn(body, devices, interfaces) ??
        _planIpv6Ospfv3(body, devices, interfaces);
  }

  static PktGoalPlan? _planCentralDhcp(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
    List<Map<String, dynamic>> links,
  ) {
    final hasAllHostsGoal = RegExp(
      r'\b(?:all|every)\s+(?:pcs?|hosts?|clients?|laptops?|end[\s-]*devices?)\b',
      caseSensitive: false,
    ).hasMatch(body);
    final hasAllLansGoal = RegExp(
      r'\b(?:across\s+(?:all\s+)?(?:lans?|subnets?|the\s+network)|for\s+(?:all\s+)?(?:lans?|subnets?))\b',
      caseSensitive: false,
    ).hasMatch(body);
    final asksDhcpOrAuto = RegExp(
      r'\b(?:dhcp|auto(?:matic(?:ally)?)?\s+ips?|ips?\s+auto(?:matic(?:ally)?)?|obtain\s+(?:an\s+)?ip|get\s+ips?\s+auto(?:matic(?:ally)?)?)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksDhcpOrAuto) return null;

    final namesServerSource = RegExp(
      r'\b(?:from|on|using|via)\s+([A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(body);
    final mentionsSingleSwitchOnly =
        RegExp(
          r'\bon\s+(?:sw\d+|switch\d+)\b',
          caseSensitive: false,
        ).hasMatch(body) &&
        namesServerSource == null;

    if (mentionsSingleSwitchOnly) return null;
    if (!hasAllHostsGoal && !(hasAllLansGoal && namesServerSource != null)) {
      return null;
    }

    final servers = devices
        .where((d) => '${d['type']}'.toLowerCase() == 'server')
        .toList();
    if (servers.isEmpty) {
      return const PktGoalPlan(
        fixes: [],
        preview: '',
        summary: '',
        clarificationQuestion:
            'I do not see a server device in this file to host DHCP pools. '
            'Add a server first (for example `add a server`) or configure router DHCP pools directly.',
      );
    }

    Map<String, dynamic>? server;
    if (namesServerSource != null) {
      final token = namesServerSource.group(1)!.toLowerCase();
      for (final s in servers) {
        if ('${s['name']}'.toLowerCase() == token) {
          server = s;
          break;
        }
      }
    }
    if (server == null) {
      if (servers.length == 1) {
        server = servers.single;
      } else {
        final dhcpEnabledServers = servers.where((s) {
          final svcs = (s['services'] as List?) ?? const [];
          return svcs.any((v) => '$v'.toLowerCase() == 'dhcp');
        }).toList();
        if (dhcpEnabledServers.length == 1) {
          server = dhcpEnabledServers.single;
        } else {
          final names = servers.map((s) => '`${s['name']}`').join(', ');
          return PktGoalPlan(
            fixes: const [],
            preview: '',
            summary: '',
            clarificationQuestion:
                'This capture has multiple servers ($names). Which server should hand out DHCP leases?',
          );
        }
      }
    }

    final serverName = '${server['name']}'.trim();
    final serverIf = interfaces.cast<Map<String, dynamic>?>().firstWhere((r) {
      final dev = '${r!['device'] ?? ''}'.trim().toLowerCase();
      final ip = '${r['ip'] ?? ''}'.trim();
      return dev == serverName.toLowerCase() &&
          ip.isNotEmpty &&
          ip != '0.0.0.0' &&
          NetworkTools.ipToInt(ip) != null;
    }, orElse: () => null);
    final serverIp = serverIf == null ? '' : '${serverIf['ip']}'.trim();
    if (serverIp.isEmpty) {
      return PktGoalPlan(
        fixes: const [],
        preview: '',
        summary: '',
        clarificationQuestion:
            '`$serverName` does not have a static IPv4 address yet, so routers cannot point `ip helper-address` to it. '
            'Assign `$serverName` an IP first (for example: `set $serverName IP to 192.168.100.10/24`).',
      );
    }

    final serverServices = {
      for (final s in (server['services'] as List?) ?? const [])
        '$s'.toLowerCase(),
    };
    final dnsIp = serverServices.contains('dns') ? serverIp : '0.0.0.0';
    final existingPools = <Map<String, dynamic>>[
      for (final raw in (server['dhcpPools'] as List?) ?? const [])
        if (raw is Map) Map<String, dynamic>.from(raw),
    ];

    final roles = <String, String>{
      for (final d in devices)
        '${d['name']}'.trim(): '${d['type']}'.trim().toLowerCase(),
    };

    // Build link adjacency by device name -> list of neighbor entries.
    final adj = <String, List<({String port, String peer, String peerPort})>>{};
    for (final l in links) {
      final a = '${l['a'] ?? ''}'.trim();
      final b = '${l['b'] ?? ''}'.trim();
      final aIf = '${l['aIf'] ?? l['aPort'] ?? ''}'.trim();
      final bIf = '${l['bIf'] ?? l['bPort'] ?? ''}'.trim();
      if (a.isEmpty || b.isEmpty) continue;
      adj.putIfAbsent(a, () => []).add((port: aIf, peer: b, peerPort: bIf));
      adj.putIfAbsent(b, () => []).add((port: bIf, peer: a, peerPort: aIf));
    }

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];

    if (!serverServices.contains('dhcp')) {
      fixes.add({
        'device': serverName,
        'server_service': {
          'action': 'toggle',
          'service': 'dhcp',
          'enabled': true,
        },
        'text': '$serverName: enable DHCP service',
      });
      previews.add('$serverName: enable DHCP service');
    }

    final coveredSubnets = <String>{};
    for (final p in existingPools) {
      final net = '${p['network'] ?? ''}'.trim();
      final mask = '${p['mask'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask);
      if (net.isEmpty || prefix == null) continue;
      final sub = NetworkTools.subnet('$net/$prefix');
      if (sub != null) coveredSubnets.add('${sub.network}/$prefix');
    }

    final seenHelpers = <String>{};
    final routerLanInterfaces = interfaces.where((row) {
      final dev = '${row['device'] ?? ''}'.trim();
      final role = roles[dev];
      final ip = '${row['ip'] ?? ''}'.trim();
      final mask = '${row['mask'] ?? ''}'.trim();
      return role == 'router' &&
          ip.isNotEmpty &&
          ip != '0.0.0.0' &&
          NetworkTools.ipToInt(ip) != null &&
          NetworkMath.prefixFromMask(mask) != null;
    });

    for (final rIf in routerLanInterfaces) {
      final router = '${rIf['device']}'.trim();
      final ifName = '${rIf['name'] ?? ''}'.trim();
      final gwIp = '${rIf['ip']}'.trim();
      final mask = '${rIf['mask']}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask)!;
      final subnet = NetworkTools.subnet('$gwIp/$prefix');
      if (subnet == null || ifName.isEmpty) continue;

      final l2 = _collectL2DomainFromRouterPort(router, ifName, adj, roles);
      if (l2.pcs.isEmpty) continue;

      final cidrKey = '${subnet.network}/$prefix';
      if (!coveredSubnets.contains(cidrKey)) {
        coveredSubnets.add(cidrKey);
        final netInt = NetworkTools.ipToInt(subnet.network)!;
        final gwInt = NetworkTools.ipToInt(gwIp)!;
        final bcastInt = NetworkTools.ipToInt(subnet.broadcast)!;
        var startInt = netInt + 10;
        if (startInt >= bcastInt || startInt == gwInt) {
          startInt = netInt + 2;
        }
        if (startInt == gwInt && startInt + 1 < bcastInt) {
          startInt++;
        }
        final startIp = NetworkTools.intToIp(startInt);
        final poolName = 'LAN_${subnet.network.replaceAll('.', '_')}';
        fixes.add({
          'device': serverName,
          'server_service': {
            'action': 'dhcp_pool',
            'poolName': poolName,
            'network': subnet.network,
            'mask': mask,
            'startIp': startIp,
            'gateway': gwIp,
            'dnsServer': dnsIp,
          },
          'text':
              '$serverName: add DHCP pool $poolName ($cidrKey, gw $gwIp, start $startIp)',
        });
        previews.add(
          '$serverName: add DHCP pool `$poolName` for `$cidrKey` (gateway `$gwIp`, start `$startIp`)',
        );
      }

      final serverInThisLan =
          l2.servers.contains(serverName) ||
          NetworkTools.sameSubnet('$serverIp/$prefix', '$gwIp/$prefix');
      if (!serverInThisLan) {
        final helperKey = '$router|$ifName';
        if (seenHelpers.add(helperKey)) {
          fixes.add({
            'device': router,
            'fix_cli': ['interface $ifName', 'ip helper-address $serverIp'],
            'text': '$router $ifName: ip helper-address $serverIp',
          });
          previews.add('$router `$ifName`: `ip helper-address $serverIp`');
        }
      }
    }

    final pcDevices = devices
        .where((d) {
          final t = '${d['type']}'.toLowerCase();
          return t == 'pc' || t == 'laptop';
        })
        .map((d) => '${d['name']}'.trim())
        .toList();

    final pcsNeedingDhcp = <String>[];
    for (final pc in pcDevices) {
      final pcIf = interfaces.cast<Map<String, dynamic>?>().firstWhere(
        (row) => '${row!['device'] ?? ''}'.trim() == pc,
        orElse: () => null,
      );
      if (pcIf != null && pcIf['dhcp'] == true) continue;
      pcsNeedingDhcp.add(pc);
      fixes.add({
        'device': pc,
        'host_port': const {'mode': 'dhcp'},
        'text': '$pc: switch IP Configuration to DHCP',
      });
    }
    if (pcsNeedingDhcp.isNotEmpty) {
      final label = pcsNeedingDhcp.length <= 4
          ? pcsNeedingDhcp.join(', ')
          : '${pcsNeedingDhcp.first}..${pcsNeedingDhcp.last} (${pcsNeedingDhcp.length} PCs)';
      previews.add('$label: set Desktop > IP Configuration to DHCP');
    }

    if (fixes.isEmpty) {
      return PktGoalPlan(
        fixes: const [],
        preview: '',
        summary: '',
        clarificationQuestion:
            'Every PC in this save is already set to DHCP and every LAN subnet already has a pool on `$serverName`.',
      );
    }

    final summary =
        'Configure centralized DHCP from $serverName across all PCs and LANs';
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: summary,
    );
  }

  static ({Set<String> pcs, Set<String> servers})
  _collectL2DomainFromRouterPort(
    String router,
    String port,
    Map<String, List<({String port, String peer, String peerPort})>> adj,
    Map<String, String> roles,
  ) {
    final pcs = <String>{};
    final servers = <String>{};
    final visited = <String>{router};
    final queue = <String>[];

    final portLower = port.toLowerCase();
    for (final edge in adj[router] ?? const []) {
      if (edge.port.isEmpty || edge.port.toLowerCase() == portLower) {
        if (visited.add(edge.peer)) queue.add(edge.peer);
      }
    }

    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      final role = roles[cur] ?? '';
      if (role == 'router' || role == 'firewall') continue;
      if (role == 'pc' || role == 'laptop') pcs.add(cur);
      if (role == 'server') servers.add(cur);
      if (role == 'switch' || role == 'ap') {
        for (final edge in adj[cur] ?? const []) {
          if (visited.add(edge.peer)) queue.add(edge.peer);
        }
      }
    }
    return (pcs: pcs, servers: servers);
  }

  static PktGoalPlan? _planOspfEverywhere(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final matchesGoal =
        RegExp(
          r'\b(?:enable|configure|turn\s+on|set\s+up|add|run)\s+ospf\b.*\b(?:across|on)\s+(?:all\s+|every\s+)?routers?\b',
          caseSensitive: false,
        ).hasMatch(body) ||
        RegExp(
          r'\bospf\b.*\b(?:across|on)\s+(?:all\s+|every\s+)routers?\b',
          caseSensitive: false,
        ).hasMatch(body);
    if (!matchesGoal) return null;

    final pid =
        RegExp(
          r'\b(?:ospf|process)\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(body)?.group(1) ??
        '1';
    final area =
        RegExp(
          r'\barea\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(body)?.group(1) ??
        '0';

    final routers = devices
        .where((d) => '${d['type']}'.toLowerCase() == 'router')
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.isEmpty) return null;

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];

    for (final router in routers) {
      final cmds = <String>['router ospf $pid'];
      final seenNets = <String>{};
      for (final row in interfaces) {
        if ('${row['device'] ?? ''}'.trim() != router) continue;
        final ip = '${row['ip'] ?? ''}'.trim();
        final mask = '${row['mask'] ?? ''}'.trim();
        final prefix = NetworkMath.prefixFromMask(mask);
        if (ip.isEmpty || ip == '0.0.0.0' || prefix == null) continue;
        final subnet = NetworkTools.subnet('$ip/$prefix');
        final wildcard = NetworkMath.wildcardFromMask(mask);
        if (subnet == null || wildcard.isEmpty) continue;
        final key = '${subnet.network} $wildcard';
        if (seenNets.add(key)) {
          cmds.add('network ${subnet.network} $wildcard area $area');
        }
      }
      if (cmds.length == 1) continue;
      fixes.add({
        'device': router,
        'fix_cli': cmds,
        'text':
            '$router: enable OSPF $pid area $area (${cmds.length - 1} network(s))',
      });
      previews.add('$router: `${cmds.join('` / `')}`');
    }

    if (fixes.isEmpty) {
      return const PktGoalPlan(
        fixes: [],
        preview: '',
        summary: '',
        clarificationQuestion:
            'None of the routers have addressed interfaces yet, so there are no subnets to advertise in OSPF.',
      );
    }

    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary:
          'Enable OSPF process $pid (area $area) across ${fixes.length} router(s)',
    );
  }

  static PktGoalPlan? _planSshEverywhere(
    String body,
    List<Map<String, dynamic>> devices,
  ) {
    final sshGoal = RegExp(
      r'\b(?:configure|enable|set\s+up|turn\s+on)\s+ssh(?:\s+v?2)?\b.*\b(?:across|on|for)\s+(?:all\s+|every\s+)?(routers\s+and\s+switches|switches\s+and\s+routers|routers|switches|devices)\b',
      caseSensitive: false,
    ).firstMatch(body);
    if (sshGoal == null) return null;

    final scope = sshGoal.group(1)!.toLowerCase();
    final wantRouters = scope.contains('router') || scope.contains('device');
    final wantSwitches = scope.contains('switch') || scope.contains('device');

    final targets = devices
        .where((d) {
          final role = '${d['type']}'.toLowerCase();
          return (wantRouters && role == 'router') ||
              (wantSwitches && role == 'switch');
        })
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (targets.isEmpty) return null;

    final userMatch = RegExp(
      r'\buser(?:name)?\s+([A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(body);
    final passMatch = RegExp(
      r'\b(?:pass(?:word)?|secret)\s+(\S+)\b',
      caseSensitive: false,
    ).firstMatch(body);
    final domainMatch = RegExp(
      r'\bdomain(?:-name)?\s+([A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(body);

    if (userMatch == null || passMatch == null) {
      return PktGoalPlan(
        fixes: const [],
        preview: '',
        summary: '',
        clarificationQuestion:
            'I will not invent an SSH username or password. Tell me the credentials you want applied across ${targets.join(', ')} '
            '(for example: `configure SSH across all routers with username netadmin secret YourPass123 domain lab.local`).',
      );
    }

    final username = userMatch.group(1)!;
    final secret = passMatch.group(1)!;
    final domain = domainMatch?.group(1) ?? 'lab.local';
    final cli = [
      'ip domain-name $domain',
      'username $username privilege 15 secret $secret',
      'crypto key generate rsa modulus 1024',
      'ip ssh version 2',
      'line vty 0 4',
      'transport input ssh',
      'login local',
    ];
    final fixes = [
      for (final dev in targets)
        {
          'device': dev,
          'fix_cli': cli,
          'text': '$dev: configure SSHv2 (user $username, domain $domain)',
        },
    ];
    return PktGoalPlan(
      fixes: fixes,
      preview: targets
          .map(
            (d) =>
                '- $d: set `ip domain-name $domain`, `username $username`, RSA 1024, `ip ssh version 2`, `line vty 0 4` (`transport input ssh`, `login local`)',
          )
          .join('\n'),
      summary: 'Configure SSHv2 across ${targets.length} device(s)',
    );
  }

  static PktGoalPlan? _planNoShutAllDown(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final matchesGoal = RegExp(
      r'\b(?:enable|bring\s+up|turn\s+on|unshut|no\s+shut(?:down)?)\s+(?:all\s+)?(?:shut(?:down)?|administratively\s+down|admin[- ]?down|down)\s+(?:ports|interfaces)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!matchesGoal) return null;

    final roles = {
      for (final d in devices)
        '${d['name']}'.trim(): '${d['type']}'.trim().toLowerCase(),
    };
    final byDevice = <String, List<String>>{};
    for (final row in interfaces) {
      final dev = '${row['device'] ?? ''}'.trim();
      final ifName = '${row['name'] ?? ''}'.trim();
      final status = '${row['status'] ?? ''}'.trim().toLowerCase();
      final role = roles[dev] ?? '';
      if (dev.isEmpty || ifName.isEmpty) continue;
      if (role != 'router' && role != 'switch') continue;
      if (status != 'admin-down') continue;
      byDevice.putIfAbsent(dev, () => []).add(ifName);
    }

    if (byDevice.isEmpty) {
      return const PktGoalPlan(
        fixes: [],
        preview: '',
        summary: '',
        clarificationQuestion:
            'There are no administratively down router or switch interfaces reported in this save.',
      );
    }

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (final entry in byDevice.entries) {
      final cmds = <String>[];
      for (final ifName in entry.value) {
        cmds.add('interface $ifName');
        cmds.add('no shutdown');
      }
      fixes.add({
        'device': entry.key,
        'fix_cli': cmds,
        'text': '${entry.key}: no shutdown on ${entry.value.join(', ')}',
      });
      previews.add('${entry.key}: `no shutdown` on ${entry.value.join(', ')}');
    }

    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Enable shut interfaces across ${fixes.length} device(s)',
    );
  }

  static PktGoalPlan? _planRouterOnAStick(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
    List<Map<String, dynamic>> links,
  ) {
    final asksRoas = RegExp(
      r'\b(?:router[\s-]+on[\s-]+a[\s-]+stick|inter[\s-]?vlan\s+routing|sub[\s-]?interfaces?)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksRoas) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    final switches = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('switch'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.isEmpty || switches.isEmpty) return null;

    final explicitVlans =
        RegExp(
            r'\bvlan\s+(\d{1,4})\b',
            caseSensitive: false,
          ).allMatches(body).map((m) => int.parse(m.group(1)!)).toSet().toList()
          ..sort();
    final savedVlans = <int>{
      for (final d in devices)
        for (final v in ((d['vlans'] as List?) ?? const []).whereType<num>())
          if (v.toInt() > 1 && v.toInt() < 1002) v.toInt(),
    }.toList()..sort();
    final vlans = explicitVlans.isNotEmpty
        ? explicitVlans
        : (savedVlans.isNotEmpty ? savedVlans : <int>[10, 20]);

    Map<String, dynamic>? trunkLink;
    for (final l in links) {
      final a = '${l['a'] ?? ''}'.trim();
      final b = '${l['b'] ?? ''}'.trim();
      if ((routers.contains(a) && switches.contains(b)) ||
          (routers.contains(b) && switches.contains(a))) {
        trunkLink = l;
        break;
      }
    }
    if (trunkLink == null) return null;

    final a = '${trunkLink['a']}'.trim();
    final aIf = '${trunkLink['aIf']}'.trim();
    final b = '${trunkLink['b']}'.trim();
    final bIf = '${trunkLink['bIf']}'.trim();
    final routerName = routers.contains(a) ? a : b;
    final routerIf = routers.contains(a) ? aIf : bIf;
    final swName = routers.contains(a) ? b : a;
    final swIf = routers.contains(a) ? bIf : aIf;

    final routerCli = <String>['interface $routerIf', 'no shutdown'];
    for (final vid in vlans) {
      routerCli.addAll([
        'interface $routerIf.$vid',
        'encapsulation dot1Q $vid',
        'ip address 192.168.$vid.1 255.255.255.0',
      ]);
    }
    final swCli = <String>[
      for (final vid in vlans) ...['vlan $vid', 'name VLAN_$vid'],
      'interface $swIf',
      'switchport mode trunk',
      'switchport trunk allowed vlan ${vlans.join(',')}',
    ];

    return PktGoalPlan(
      fixes: [
        {
          'device': routerName,
          'fix_cli': routerCli,
          'text':
              '$routerName: Router-on-a-Stick on $routerIf (${vlans.map((v) => 'VLAN $v').join(', ')})',
        },
        {
          'device': swName,
          'fix_cli': swCli,
          'text': '$swName: trunk $swIf for VLANs ${vlans.join(', ')}',
        },
      ],
      preview:
          '- $routerName $routerIf: subinterfaces for VLANs ${vlans.join(', ')} (`.1/24` gateways)\n'
          '- $swName $swIf: `switchport mode trunk` allowing ${vlans.join(',')}',
      summary: 'Configure Router-on-a-Stick between $routerName and $swName',
    );
  }

  static PktGoalPlan? _planNatOverload(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
    List<Map<String, dynamic>> links,
  ) {
    final asksNat = RegExp(
      r'\b(?:nat\s+overload|configure\s+nat|enable\s+nat|pat\b|nat\s+to\s+(?:the\s+)?(?:internet|wan|isp|cloud))\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksNat) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.isEmpty) return null;

    String? chosenRouter;
    for (final r in routers) {
      if (RegExp(
        '\\b${RegExp.escape(r)}\\b',
        caseSensitive: false,
      ).hasMatch(body)) {
        chosenRouter = r;
        break;
      }
    }
    chosenRouter ??= routers.first;

    final rolesByName = {
      for (final d in devices)
        '${d['name']}'.trim().toLowerCase(): '${d['type'] ?? ''}'
            .trim()
            .toLowerCase(),
    };
    final rIfs = interfaces
        .where(
          (i) =>
              '${i['device'] ?? ''}'.toLowerCase() ==
                  chosenRouter!.toLowerCase() &&
              '${i['name'] ?? ''}'.trim().isNotEmpty,
        )
        .toList();
    if (rIfs.length < 2) return null;

    final insideIfs = <String>[];
    final insideSubnets = <({String net, String wc})>[];
    String? outsideIf;

    for (final row in rIfs) {
      final ifName = '${row['name']}'.trim();
      final ip = '${row['ip'] ?? ''}'.trim();
      final mask = '${row['mask'] ?? ''}'.trim();
      final lowIf = ifName.toLowerCase();
      var peerRole = '';
      for (final l in links) {
        if ('${l['a'] ?? ''}'.toLowerCase() == chosenRouter.toLowerCase() &&
            '${l['aIf'] ?? ''}'.toLowerCase() == lowIf) {
          peerRole = rolesByName['${l['b'] ?? ''}'.toLowerCase()] ?? '';
        } else if ('${l['b'] ?? ''}'.toLowerCase() ==
                chosenRouter.toLowerCase() &&
            '${l['bIf'] ?? ''}'.toLowerCase() == lowIf) {
          peerRole = rolesByName['${l['a'] ?? ''}'.toLowerCase()] ?? '';
        }
      }
      final looksWan =
          lowIf.startsWith('serial') ||
          peerRole.contains('cloud') ||
          peerRole.contains('router') ||
          peerRole.contains('modem');
      if (looksWan && outsideIf == null) {
        outsideIf = ifName;
      } else {
        insideIfs.add(ifName);
        if (ip.isNotEmpty && ip != '0.0.0.0' && mask.isNotEmpty) {
          final prefix = NetworkMath.prefixFromMask(mask);
          final sub = prefix == null
              ? null
              : NetworkTools.subnet('$ip/$prefix');
          if (sub != null) {
            insideSubnets.add((
              net: sub.network,
              wc: NetworkMath.wildcardFromPrefix(sub.prefix),
            ));
          }
        }
      }
    }

    outsideIf ??= '${rIfs.last['name']}'.trim();
    if (insideIfs.isEmpty) {
      final alt = rIfs.firstWhere((r) => '${r['name']}'.trim() != outsideIf);
      insideIfs.add('${alt['name']}'.trim());
    }

    final cli = <String>[
      for (final iif in insideIfs) ...['interface $iif', 'ip nat inside'],
      'interface $outsideIf',
      'ip nat outside',
      if (insideSubnets.isEmpty)
        'access-list 1 permit 192.168.0.0 0.0.255.255'
      else
        for (final s in insideSubnets) 'access-list 1 permit ${s.net} ${s.wc}',
      'ip nat inside source list 1 interface $outsideIf overload',
    ];

    return PktGoalPlan(
      fixes: [
        {
          'device': chosenRouter,
          'fix_cli': cli,
          'text':
              '$chosenRouter: NAT/PAT overload (inside ${insideIfs.join(', ')}, outside $outsideIf)',
        },
      ],
      preview:
          '- $chosenRouter: `ip nat inside` on ${insideIfs.join(', ')}, `ip nat outside` on $outsideIf, ACL 1 + PAT `overload`',
      summary: 'Configure NAT/PAT overload on $chosenRouter',
    );
  }

  static PktGoalPlan? _planExtendedAcl(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final m = RegExp(
      r'\b(?:acl|access[- ]list)\b.*\bblock\s+(\S+)\s+from\s+(?:reaching|accessing|pinging)\s+(\S+)',
      caseSensitive: false,
    ).firstMatch(body);
    if (m == null) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.isEmpty) return null;
    final router = routers.first;
    final src = NetworkTools.subnet(m.group(1)!);
    final dst = NetworkTools.subnet(m.group(2)!);
    if (src == null && dst == null) return null;
    final srcClause = src != null
        ? '${src.network} ${NetworkMath.wildcardFromPrefix(src.prefix)}'
        : (NetworkTools.ipToInt(m.group(1)!) != null
              ? 'host ${m.group(1)!}'
              : 'any');
    final dstClause = dst != null
        ? '${dst.network} ${NetworkMath.wildcardFromPrefix(dst.prefix)}'
        : (NetworkTools.ipToInt(m.group(2)!) != null
              ? 'host ${m.group(2)!}'
              : 'any');
    final firstIf = interfaces
        .where(
          (i) =>
              '${i['device'] ?? ''}'.toLowerCase() == router.toLowerCase() &&
              '${i['name'] ?? ''}'.trim().isNotEmpty,
        )
        .map((i) => '${i['name']}')
        .firstOrNull;
    final cli = [
      'ip access-list extended NETBUILDER_FILTER',
      'deny ip $srcClause $dstClause',
      'permit ip any any',
      if (firstIf != null) ...[
        'interface $firstIf',
        'ip access-group NETBUILDER_FILTER in',
      ],
    ];
    return PktGoalPlan(
      fixes: [
        {
          'device': router,
          'fix_cli': cli,
          'text': '$router: extended ACL blocking $srcClause -> $dstClause',
        },
      ],
      preview:
          '- $router: extended ACL blocking `$srcClause` -> `$dstClause` (permit any else)',
      summary: 'Configure extended ACL policy on $router',
    );
  }

  static PktGoalPlan? _planSwitchHardening(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
    List<Map<String, dynamic>> links,
  ) {
    final wantsPortFast = RegExp(
      r'\b(?:portfast|bpduguard)\b',
      caseSensitive: false,
    ).hasMatch(body);
    final wantsPortSec = RegExp(
      r'\b(?:port[- ]?security|sticky\s+mac)\b',
      caseSensitive: false,
    ).hasMatch(body);
    final wantsStpRoot = RegExp(
      r'\b(?:stp\s+root|root\s+bridge|spanning[- ]tree\s+root)\b',
      caseSensitive: false,
    ).hasMatch(body);
    final wantsEtherChannel = RegExp(
      r'\b(?:etherchannel|port[- ]channel|lacp|pagp)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!wantsPortFast &&
        !wantsPortSec &&
        !wantsStpRoot &&
        !wantsEtherChannel) {
      return null;
    }

    final switches = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('switch'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (switches.isEmpty) return null;

    final rolesByName = {
      for (final d in devices)
        '${d['name']}'.trim().toLowerCase(): '${d['type'] ?? ''}'
            .trim()
            .toLowerCase(),
    };
    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];

    if (wantsEtherChannel && switches.length >= 2) {
      final pairPorts = <(String, String)>[];
      for (final l in links) {
        final a = '${l['a'] ?? ''}'.trim();
        final b = '${l['b'] ?? ''}'.trim();
        if (rolesByName[a.toLowerCase()] == 'switch' &&
            rolesByName[b.toLowerCase()] == 'switch') {
          pairPorts.add(('${l['a']}::${l['aIf']}', '${l['b']}::${l['bIf']}'));
        }
      }
      if (pairPorts.isNotEmpty) {
        final bySw = <String, List<String>>{};
        for (final (left, right) in pairPorts) {
          final ls = left.split('::');
          final rs = right.split('::');
          bySw.putIfAbsent(ls[0], () => []).add(ls[1]);
          bySw.putIfAbsent(rs[0], () => []).add(rs[1]);
        }
        for (final entry in bySw.entries) {
          final cli = <String>[
            for (final p in entry.value) ...[
              'interface $p',
              'channel-group 1 mode active',
            ],
            'interface Port-channel1',
            'switchport mode trunk',
          ];
          fixes.add({
            'device': entry.key,
            'fix_cli': cli,
            'text':
                '${entry.key}: LACP Port-channel1 across ${entry.value.join(', ')}',
          });
          previews.add(
            '${entry.key}: LACP `channel-group 1 mode active` on ${entry.value.join(', ')}',
          );
        }
      }
    }

    if (wantsStpRoot) {
      final targetSw = switches.firstWhere(
        (s) => RegExp(
          '\\b${RegExp.escape(s)}\\b',
          caseSensitive: false,
        ).hasMatch(body),
        orElse: () => switches.first,
      );
      final vlans = RegExp(
        r'\bvlan\s+(\d{1,4})\b',
        caseSensitive: false,
      ).allMatches(body).map((m) => int.parse(m.group(1)!)).toList();
      final rootVlans = vlans.isEmpty ? [1] : vlans;
      fixes.add({
        'device': targetSw,
        'fix_cli': [
          for (final v in rootVlans) 'spanning-tree vlan $v root primary',
        ],
        'text':
            '$targetSw: STP root primary for VLAN(s) ${rootVlans.join(', ')}',
      });
      previews.add(
        '$targetSw: STP root primary for VLAN ${rootVlans.join(', ')}',
      );
    }

    if (wantsPortFast || wantsPortSec) {
      final hostRoles = {'pc', 'laptop', 'printer', 'server', 'phone'};
      for (final sw in switches) {
        final accessPorts = <String>[];
        for (final l in links) {
          final a = '${l['a'] ?? ''}'.trim();
          final b = '${l['b'] ?? ''}'.trim();
          if (a.toLowerCase() == sw.toLowerCase() &&
              hostRoles.any(
                (hr) => (rolesByName[b.toLowerCase()] ?? '').contains(hr),
              )) {
            accessPorts.add('${l['aIf'] ?? ''}'.trim());
          } else if (b.toLowerCase() == sw.toLowerCase() &&
              hostRoles.any(
                (hr) => (rolesByName[a.toLowerCase()] ?? '').contains(hr),
              )) {
            accessPorts.add('${l['bIf'] ?? ''}'.trim());
          }
        }
        if (accessPorts.isEmpty) continue;
        final cli = <String>[];
        for (final p in accessPorts) {
          if (p.isEmpty) continue;
          cli.addAll(['interface $p', 'switchport mode access']);
          if (wantsPortFast) {
            cli.addAll([
              'spanning-tree portfast',
              'spanning-tree bpduguard enable',
            ]);
          }
          if (wantsPortSec) {
            cli.addAll([
              'switchport port-security',
              'switchport port-security maximum 1',
              'switchport port-security mac-address sticky',
              'switchport port-security violation restrict',
            ]);
          }
        }
        if (cli.isEmpty) continue;
        fixes.add({
          'device': sw,
          'fix_cli': cli,
          'text': '$sw: harden ${accessPorts.length} access port(s)',
        });
        previews.add(
          '$sw: harden ${accessPorts.length} host port(s) (${accessPorts.take(5).join(', ')})',
        );
      }
    }

    if (fixes.isEmpty) return null;
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Apply switch L2 hardening across ${fixes.length} device(s)',
    );
  }

  static PktGoalPlan? _planRouterDhcpPools(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final asksRouterDhcp = RegExp(
      r'\b(?:router\s+(?:as\s+)?dhcp|ios\s+dhcp|dhcp\s+pools?\s+on\s+(?:the\s+)?routers?)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksRouterDhcp) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.isEmpty) return null;

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (final r in routers) {
      final lanIfs = interfaces.where((row) {
        if ('${row['device'] ?? ''}'.toLowerCase() != r.toLowerCase()) {
          return false;
        }
        final name = '${row['name'] ?? ''}'.toLowerCase();
        if (name.startsWith('serial') || name.startsWith('loopback')) {
          return false;
        }
        final ip = '${row['ip'] ?? ''}'.trim();
        final mask = '${row['mask'] ?? ''}'.trim();
        final prefix = NetworkMath.prefixFromMask(mask);
        final sub = prefix == null ? null : NetworkTools.subnet('$ip/$prefix');
        return sub != null && sub.prefix < 30;
      }).toList();
      if (lanIfs.isEmpty) continue;
      final cli = <String>[];
      var idx = 1;
      for (final row in lanIfs) {
        final ip = '${row['ip']}'.trim();
        final mask = '${row['mask']}'.trim();
        final prefix = NetworkMath.prefixFromMask(mask)!;
        final sub = NetworkTools.subnet('$ip/$prefix')!;
        final pool = '${r}_LAN$idx';
        idx++;
        cli.addAll([
          'ip dhcp excluded-address $ip',
          'ip dhcp pool $pool',
          'network ${sub.network} $mask',
          'default-router $ip',
        ]);
      }
      fixes.add({
        'device': r,
        'fix_cli': cli,
        'text': '$r: IOS DHCP pools for ${lanIfs.length} LAN subnet(s)',
      });
      previews.add(
        '$r: ${lanIfs.length} IOS DHCP pool(s) with router IP excluded',
      );
    }
    if (fixes.isEmpty) return null;
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Configure IOS DHCP pools across ${fixes.length} router(s)',
    );
  }

  /// 1. OSPF multi-area + passive LAN interfaces + default-information originate.
  static PktGoalPlan? _planOspfAdvanced(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
    List<Map<String, dynamic>> links,
  ) {
    final asksAdvanced = RegExp(
      r'\b(?:multi-?area\s+ospf|ospf\s+area\s+[1-9]\d*|passive-?interface|default-?information\s+originate|advertise\s+default\s+route)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksAdvanced) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .toList();
    if (routers.isEmpty) return null;

    final areaMatch = RegExp(
      r'\barea\s+([1-9]\d*)\b',
      caseSensitive: false,
    ).firstMatch(body);
    final secondaryArea = areaMatch?.group(1) ?? '10';
    final wantsDefaultOrig = RegExp(
      r'\b(?:default-?information|advertise\s+default|default\s+route)\b',
      caseSensitive: false,
    ).hasMatch(body);

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (var i = 0; i < routers.length; i++) {
      final rName = '${routers[i]['name']}'.trim();
      final rIfs = interfaces
          .where(
            (row) =>
                '${row['device'] ?? ''}'.toLowerCase() == rName.toLowerCase(),
          )
          .toList();
      final cli = <String>['router ospf 1'];
      var passiveCount = 0;
      for (final row in rIfs) {
        final ifName = '${row['name'] ?? ''}'.trim();
        final ip = '${row['ip'] ?? ''}'.trim();
        final mask = '${row['mask'] ?? ''}'.trim();
        final prefix = NetworkMath.prefixFromMask(mask);
        final sub = prefix == null ? null : NetworkTools.subnet('$ip/$prefix');
        if (sub != null) {
          final wildcard = NetworkMath.wildcardFromMask(mask);
          final area = i == 0 ? '0' : secondaryArea;
          cli.add('network ${sub.network} $wildcard area $area');
        }
        // Passive-interface on switch/PC facing access links (non-router peer).
        final linkedToHostOrSwitch = links.any((l) {
          final a = '${l['a'] ?? ''}'.toLowerCase();
          final b = '${l['b'] ?? ''}'.toLowerCase();
          final aIf = '${l['aPort'] ?? l['aIf'] ?? ''}'.toLowerCase();
          final bIf = '${l['bPort'] ?? l['bIf'] ?? ''}'.toLowerCase();
          final peerName =
              a == rName.toLowerCase() && aIf == ifName.toLowerCase()
              ? b
              : b == rName.toLowerCase() && bIf == ifName.toLowerCase()
              ? a
              : '';
          if (peerName.isEmpty) return false;
          final peerDev = devices.firstWhere(
            (d) => '${d['name'] ?? ''}'.toLowerCase() == peerName,
            orElse: () => const {},
          );
          final peerType = '${peerDev['type'] ?? ''}'.toLowerCase();
          return peerType.contains('switch') ||
              peerType.contains('pc') ||
              peerType.contains('server');
        });
        if (linkedToHostOrSwitch && ifName.isNotEmpty) {
          cli.add('passive-interface $ifName');
          passiveCount++;
        }
      }
      if (wantsDefaultOrig && i == 0) {
        cli.add('default-information originate');
      }
      if (cli.length <= 1) continue;
      fixes.add({
        'device': rName,
        'fix_cli': cli,
        'text':
            '$rName: OSPF area ${i == 0 ? '0' : secondaryArea}'
            '${passiveCount > 0 ? ', $passiveCount passive-interface(s)' : ''}',
      });
      previews.add('$rName: OSPF process 1 (${cli.length - 1} directives)');
    }
    if (fixes.isEmpty) return null;
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Configure advanced OSPF across ${fixes.length} router(s)',
    );
  }

  /// 2. LACP EtherChannel + Port-channel trunk on parallel links between switches.
  static PktGoalPlan? _planEtherChannelLacp(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> links,
  ) {
    final asksEc = RegExp(
      r'\b(?:etherchannel|port-?channel|lacp|bundle\s+(?:the\s+)?links?)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksEc) return null;

    final switchNames = {
      for (final d in devices)
        if ('${d['type'] ?? ''}'.toLowerCase().contains('switch'))
          '${d['name']}'.trim(),
    };
    if (switchNames.length < 2) return null;

    // Group links between pairs of switches.
    final pairLinks = <String, List<Map<String, dynamic>>>{};
    for (final l in links) {
      final a = '${l['a'] ?? ''}'.trim();
      final b = '${l['b'] ?? ''}'.trim();
      if (!switchNames.contains(a) || !switchNames.contains(b) || a == b) {
        continue;
      }
      final key = a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';
      pairLinks.putIfAbsent(key, () => []).add(l);
    }

    final fixesByDev = <String, List<String>>{};
    var groupNum = 1;
    for (final entry in pairLinks.entries) {
      if (entry.value.length < 2) continue;
      final parts = entry.key.split('|');
      final swA = parts[0];
      final swB = parts[1];
      for (final link in entry.value) {
        final a = '${link['a']}'.trim();
        final aPort = '${link['aPort'] ?? link['aIf'] ?? ''}'.trim();
        final bPort = '${link['bPort'] ?? link['bIf'] ?? ''}'.trim();
        if (aPort.isNotEmpty) {
          fixesByDev.putIfAbsent(a, () => []).addAll([
            'interface $aPort',
            'channel-group $groupNum mode active',
            'no shutdown',
          ]);
        }
        final b = '${link['b']}'.trim();
        if (bPort.isNotEmpty) {
          fixesByDev.putIfAbsent(b, () => []).addAll([
            'interface $bPort',
            'channel-group $groupNum mode active',
            'no shutdown',
          ]);
        }
      }
      for (final sw in [swA, swB]) {
        fixesByDev.putIfAbsent(sw, () => []).addAll([
          'interface Port-channel$groupNum',
          'switchport mode trunk',
        ]);
      }
      groupNum++;
    }
    if (fixesByDev.isEmpty) return null;
    final fixes = [
      for (final e in fixesByDev.entries)
        {
          'device': e.key,
          'fix_cli': e.value,
          'text': '${e.key}: LACP Port-channel trunk',
        },
    ];
    return PktGoalPlan(
      fixes: fixes,
      preview: fixes.map((f) => '- ${f['text']}').join('\n'),
      summary: 'Configure LACP EtherChannel across ${fixes.length} switch(es)',
    );
  }

  /// 3. HSRP active/standby gateway redundancy across two routers on a shared subnet.
  static PktGoalPlan? _planHsrp(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    if (!RegExp(
      r'\b(?:hsrp|standby\s+(?:gateway|redundancy)|first-?hop\s+redundancy)\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      return null;
    }

    final routers = {
      for (final d in devices)
        if ('${d['type'] ?? ''}'.toLowerCase().contains('router'))
          '${d['name']}'.trim().toLowerCase(): '${d['name']}'.trim(),
    };
    if (routers.length < 2) return null;

    // Group router interfaces by subnet CIDR.
    final bySubnet =
        <
          String,
          List<({String device, String iface, String ip, SubnetInfo sub})>
        >{};
    for (final row in interfaces) {
      final devLow = '${row['device'] ?? ''}'.trim().toLowerCase();
      final dev = routers[devLow];
      if (dev == null) continue;
      final ifName = '${row['name'] ?? ''}'.trim();
      final ip = '${row['ip'] ?? ''}'.trim();
      final mask = '${row['mask'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask);
      final sub = prefix == null ? null : NetworkTools.subnet('$ip/$prefix');
      if (sub == null || ifName.isEmpty) continue;
      bySubnet.putIfAbsent('${sub.network}/${sub.prefix}', () => []).add((
        device: dev,
        iface: ifName,
        ip: ip,
        sub: sub,
      ));
    }

    final explicitVip = RegExp(
      r'\bvip\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
      caseSensitive: false,
    ).firstMatch(body)?.group(1);

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (final entry in bySubnet.entries) {
      final peers = entry.value;
      if (peers.length < 2) continue;
      final usedIps = {for (final p in peers) p.ip};
      final firstSub = peers.first.sub;
      var vip = explicitVip;
      if (vip == null || usedIps.contains(vip)) {
        // Choose .1 if unused, else lastUsable (.254).
        vip = !usedIps.contains(firstSub.firstHost)
            ? firstSub.firstHost
            : firstSub.lastHost;
      }
      for (var i = 0; i < peers.length; i++) {
        final peer = peers[i];
        final cli = <String>[
          'interface ${peer.iface}',
          'standby 10 ip $vip',
          'standby 10 priority ${i == 0 ? 110 : 90}',
          if (i == 0) 'standby 10 preempt',
        ];
        fixes.add({
          'device': peer.device,
          'fix_cli': cli,
          'text':
              '${peer.device} (${peer.iface}): HSRP group 10 VIP $vip '
              '(priority ${i == 0 ? 110 : 90})',
        });
        previews.add('${peer.device} ${peer.iface}: HSRP VIP $vip');
      }
    }
    if (fixes.isEmpty) return null;
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary:
          'Configure HSRP redundancy on ${fixes.length} router interface(s)',
    );
  }

  /// 4. L3 switch `ip routing` + SVI `interface Vlan<id>`.
  static PktGoalPlan? _planL3SwitchSvi(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final asksSvi = RegExp(
      r'\b(?:svi|layer\s*3\s*switch|l3\s*switch|ip\s+routing\s+on\s+(?:the\s+)?switch)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksSvi) return null;

    final l3Switches = devices.where((d) {
      final t = '${d['type'] ?? ''} ${d['model'] ?? ''} ${d['name'] ?? ''}'
          .toLowerCase();
      return t.contains('3560') ||
          t.contains('3650') ||
          t.contains('3850') ||
          t.contains('l3') ||
          t.contains('multilayer') ||
          (t.contains('switch') &&
              RegExp(r'\bsvi\b', caseSensitive: false).hasMatch(body));
    }).toList();
    if (l3Switches.isEmpty) return null;

    // Extract requested VLAN & optional IP/prefix (`vlan 10 192.168.10.1/24`)
    final explicitMatches = RegExp(
      r'\bvlan\s*(\d{1,4})(?:\s+(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2}))?)?',
      caseSensitive: false,
    ).allMatches(body).toList();

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (final sw in l3Switches) {
      final swName = '${sw['name']}'.trim();
      final cli = <String>['ip routing'];
      if (explicitMatches.isNotEmpty) {
        for (final m in explicitMatches) {
          final vlanId = m.group(1)!;
          final ip = m.group(2) ?? '10.$vlanId.0.1';
          final prefix = (int.tryParse(m.group(3) ?? '24') ?? 24).clamp(1, 30);
          final mask = NetworkTools.prefixToMask(prefix);
          cli.addAll([
            'vlan $vlanId',
            'interface Vlan$vlanId',
            'ip address $ip $mask',
            'no shutdown',
          ]);
        }
      } else {
        final existingSvis = interfaces.where(
          (row) =>
              '${row['device'] ?? ''}'.toLowerCase() == swName.toLowerCase() &&
              '${row['name'] ?? ''}'.toLowerCase().startsWith('vlan'),
        );
        if (existingSvis.isEmpty) {
          cli.addAll([
            'vlan 10',
            'interface Vlan10',
            'ip address 192.168.10.1 255.255.255.0',
            'no shutdown',
          ]);
        }
      }
      fixes.add({
        'device': swName,
        'fix_cli': cli,
        'text': '$swName: enable ip routing and SVI interface(s)',
      });
      previews.add('$swName: L3 routing + SVI (${cli.length} lines)');
    }
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Configure L3 switch SVIs on ${fixes.length} switch(es)',
    );
  }

  /// 5. DHCP relay (`ip helper-address <dhcp-ip>`) on non-server LAN interfaces.
  static PktGoalPlan? _planDhcpRelay(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    if (!RegExp(
      r'\b(?:dhcp\s+relay|ip\s+helper(?:-address)?)\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      return null;
    }

    var helperIp = RegExp(
      r'(\d{1,3}(?:\.\d{1,3}){3})',
    ).firstMatch(body)?.group(1);

    if (helperIp == null) {
      for (final d in devices) {
        if (!'${d['type'] ?? ''}'.toLowerCase().contains('server')) continue;
        final srvName = '${d['name'] ?? ''}'.toLowerCase();
        for (final row in interfaces) {
          if ('${row['device'] ?? ''}'.toLowerCase() != srvName) continue;
          final ip = '${row['ip'] ?? ''}'.trim();
          if (ip.isNotEmpty) {
            helperIp = ip;
            break;
          }
        }
        if (helperIp != null) break;
      }
    }
    if (helperIp == null) return null;

    final routers = {
      for (final d in devices)
        if ('${d['type'] ?? ''}'.toLowerCase().contains('router'))
          '${d['name']}'.trim().toLowerCase(): '${d['name']}'.trim(),
    };
    final fixesByDev = <String, List<String>>{};
    for (final row in interfaces) {
      final devLow = '${row['device'] ?? ''}'.trim().toLowerCase();
      final dev = routers[devLow];
      if (dev == null) continue;
      final ifName = '${row['name'] ?? ''}'.trim();
      final ip = '${row['ip'] ?? ''}'.trim();
      final mask = '${row['mask'] ?? ''}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask);
      final sub = prefix == null ? null : NetworkTools.subnet('$ip/$prefix');
      if (sub == null || sub.prefix >= 30 || ifName.isEmpty) continue;
      if (NetworkTools.sameSubnet('$helperIp/$prefix', '$ip/$prefix')) continue;
      fixesByDev.putIfAbsent(dev, () => []).addAll([
        'interface $ifName',
        'ip helper-address $helperIp',
      ]);
    }
    if (fixesByDev.isEmpty) return null;
    final fixes = [
      for (final e in fixesByDev.entries)
        {
          'device': e.key,
          'fix_cli': e.value,
          'text': '${e.key}: add ip helper-address $helperIp',
        },
    ];
    return PktGoalPlan(
      fixes: fixes,
      preview: fixes.map((f) => '- ${f['text']}').join('\n'),
      summary: 'Configure DHCP relay ($helperIp) on ${fixes.length} router(s)',
    );
  }

  /// 6. GRE / IPsec VPN tunnel — NEVER invents a pre-shared key.
  static PktGoalPlan? _planGreIpsecVpn(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final asksVpn = RegExp(
      r'\b(?:gre\s+tunnel|ipsec|site-?to-?site\s+vpn|vpn\s+tunnel)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksVpn) return null;

    final wantsIpsec = RegExp(
      r'\b(?:ipsec|site-?to-?site|vpn)\b',
      caseSensitive: false,
    ).hasMatch(body);

    final pskMatch = RegExp(
      r'(?:psk|pre-?shared(?:\s+key)?|key)\s*[:=]?\s*"?([A-Za-z0-9!@#\$%^&*._-]{3,64})"?',
      caseSensitive: false,
    ).firstMatch(body);

    if (wantsIpsec && pskMatch == null) {
      return const PktGoalPlan(
        fixes: [],
        preview: '',
        summary: 'IPsec VPN requires a pre-shared key',
        clarificationQuestion:
            'What pre-shared key (PSK) should I use for the IPsec tunnel between the peer routers?',
      );
    }

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .map((d) => '${d['name']}'.trim())
        .toList();
    if (routers.length < 2) return null;

    String? routerWanIp(String name) {
      final rows = interfaces.where(
        (r) =>
            '${r['device'] ?? ''}'.toLowerCase() == name.toLowerCase() &&
            '${r['ip'] ?? ''}'.trim().isNotEmpty,
      );
      return rows.isEmpty ? null : '${rows.first['ip']}'.trim();
    }

    final r1 = routers[0];
    final r2 = routers[1];
    final ip1 = routerWanIp(r1);
    final ip2 = routerWanIp(r2);
    if (ip1 == null || ip2 == null) return null;

    final psk = pskMatch?.group(1);
    List<String> cliFor(String localIp, String peerIp, String tunIp) {
      final cmds = <String>[
        if (wantsIpsec && psk != null) ...[
          'crypto isakmp policy 10',
          'encryption aes',
          'authentication pre-share',
          'group 2',
          'crypto isakmp key $psk address $peerIp',
          'crypto ipsec transform-set TS esp-aes esp-sha-hmac',
          'crypto ipsec profile VPN_PROF',
          'set transform-set TS',
        ],
        'interface Tunnel0',
        'ip address $tunIp 255.255.255.252',
        'tunnel source $localIp',
        'tunnel destination $peerIp',
        if (wantsIpsec) 'tunnel protection ipsec profile VPN_PROF',
        'no shutdown',
      ];
      return cmds;
    }

    final fixes = [
      {
        'device': r1,
        'fix_cli': cliFor(ip1, ip2, '172.16.0.1'),
        'text': '$r1: ${wantsIpsec ? 'GRE over IPsec' : 'GRE'} Tunnel0 -> $ip2',
      },
      {
        'device': r2,
        'fix_cli': cliFor(ip2, ip1, '172.16.0.2'),
        'text': '$r2: ${wantsIpsec ? 'GRE over IPsec' : 'GRE'} Tunnel0 -> $ip1',
      },
    ];
    return PktGoalPlan(
      fixes: fixes,
      preview: fixes.map((f) => '- ${f['text']}').join('\n'),
      summary:
          'Configure ${wantsIpsec ? 'GRE/IPsec VPN' : 'GRE tunnel'} between $r1 and $r2',
    );
  }

  /// 7. IPv6 unicast routing + OSPFv3 dual-stack.
  static PktGoalPlan? _planIpv6Ospfv3(
    String body,
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> interfaces,
  ) {
    final asksIpv6 = RegExp(
      r'\b(?:ospfv3|ipv6\s+(?:ospf|routing|unicast|dual)|dual-?stack)\b',
      caseSensitive: false,
    ).hasMatch(body);
    if (!asksIpv6) return null;

    final routers = devices
        .where((d) => '${d['type'] ?? ''}'.toLowerCase().contains('router'))
        .toList();
    if (routers.isEmpty) return null;

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];
    for (var i = 0; i < routers.length; i++) {
      final rName = '${routers[i]['name']}'.trim();
      final rIfs = interfaces
          .where(
            (row) =>
                '${row['device'] ?? ''}'.toLowerCase() == rName.toLowerCase(),
          )
          .toList();
      final rid = '${i + 1}.${i + 1}.${i + 1}.${i + 1}';
      final cli = <String>[
        'ipv6 unicast-routing',
        'ipv6 router ospf 1',
        'router-id $rid',
      ];
      var ifCount = 0;
      for (final row in rIfs) {
        final ifName = '${row['name'] ?? ''}'.trim();
        final ip = '${row['ip'] ?? ''}'.trim();
        if (ifName.isEmpty || ip.isEmpty) continue;
        cli.addAll(['interface $ifName', 'ipv6 enable', 'ipv6 ospf 1 area 0']);
        ifCount++;
      }
      if (ifCount == 0) continue;
      fixes.add({
        'device': rName,
        'fix_cli': cli,
        'text': '$rName: IPv6 unicast routing + OSPFv3 ($ifCount interface(s))',
      });
      previews.add('$rName: OSPFv3 PID 1 (router-id $rid)');
    }
    if (fixes.isEmpty) return null;
    return PktGoalPlan(
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: 'Enable IPv6 & OSPFv3 across ${fixes.length} router(s)',
    );
  }
}
