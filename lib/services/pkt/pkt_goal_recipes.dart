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
        _planSshEverywhere(body, devices) ??
        _planNoShutAllDown(body, devices, interfaces);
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
}
