import '../network_math.dart';
import '../network_tools.dart';
import '../semantic_intent_normalizer.dart';
import 'saved_gateway_edit.dart';

/// Parses plain-English surgical modification requests for an inspected `.pkt`
/// capture into structured `fix_cli`, `host_port`, and `server_service` items
/// consumable by `OnDevicePktFixer.applyFixes`.
class PktEditRequestParser {
  const PktEditRequestParser._();

  static final RegExp _readOnlyLeadRe = RegExp(
    r'^(?:why|what|how|explain|describe|tell\s+me|show|list|which|where|when|who|compare|diff|difference|are\s+there|is\s+there|summarize|summarise|overview|check\s+(?:for|the|this)|find\s+(?:the\s+)?errors?)\b',
    caseSensitive: false,
  );

  static final RegExp _nonEditGuardRe = RegExp(
    r'\bwhat\s+if\b|'
    r'\b(?:fix|repair)\s+(?:the\s+|this\s+|my\s+)?plan\b|'
    r'^\s*(?:build|compile|generate|create|export)\s+(?:the\s+|a\s+|my\s+|new\s+)?(?:\.?pkt|packet\s+tracer|file)\b',
    caseSensitive: false,
  );

  static final RegExp _politeLeadRe = RegExp(
    r'^(?:please\s+)?(?:(?:can|could|would|will)\s+you(?:\s+please)?\s+)?',
    caseSensitive: false,
  );

  static final RegExp _clauseSplitRe = RegExp(
    r'\s*;\s*|\s+(?:and|then)\s+(?=(?:set|change|modify|update|switch|make|put|assign|add|create|configure|enable|disable|turn\s+(?:on|off)|shut(?:\s+down)?|no\s+shut(?:down)?|bring\s+up|give|point)\b)',
    caseSensitive: false,
  );

  static final RegExp _ipv4CidrRe = RegExp(
    r'\b(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2})|\s+(\d{1,3}(?:\.\d{1,3}){3}))?\b',
  );

  static final RegExp _ifaceRe = RegExp(
    r'\b((?:gigabitethernet|fastethernet|ethernet|serial|port-?channel|loopback|vlan|gig|gi|fa|se|lo|po|vl|[gfe])\s*\d+(?:/\d+)*(?:\.\d+)?)\b',
    caseSensitive: false,
  );

  static ({List<Map<String, dynamic>> fixes, String preview, String summary})?
  parse(String rawQuestion, Map<String, dynamic> analysis) {
    final normalized = SemanticIntentNormalizer.normalize(rawQuestion);
    if (normalized.isEmpty || SavedGatewayEdit.refersToTransition(normalized)) {
      return null;
    }
    if (_readOnlyLeadRe.hasMatch(normalized) ||
        _nonEditGuardRe.hasMatch(normalized)) {
      return null;
    }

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

    final ctx = _CaptureContext(
      devices: devices,
      interfaces: interfaces,
      links: links,
    );

    final body = normalized.replaceFirst(_politeLeadRe, '').trim();
    if (body.isEmpty || _readOnlyLeadRe.hasMatch(body)) return null;

    final rawClauses = body
        .split(_clauseSplitRe)
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    if (rawClauses.isEmpty) return null;

    final fixes = <Map<String, dynamic>>[];
    final previews = <String>[];

    for (final clause in rawClauses) {
      final parsed = _parseClause(clause, ctx);
      if (parsed == null) return null;
      fixes.addAll(parsed.fixes);
      previews.addAll(parsed.previews);
    }
    if (fixes.isEmpty) return null;

    final deviceCount = fixes.map((f) => '${f['device']}').toSet().length;
    final summary = fixes.length == 1 && previews.length == 1
        ? previews.single
        : 'Apply ${fixes.length} surgical edit(s) across $deviceCount device(s) in a new copy';
    return (
      fixes: fixes,
      preview: previews.map((p) => '- $p').join('\n'),
      summary: summary,
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseClause(String clause, _CaptureContext ctx) {
    final low = clause.toLowerCase();

    // 1. DHCP pool creation/update (Server-PT or IOS router pool).
    if (RegExp(r'\bdhcp\s+pool\b', caseSensitive: false).hasMatch(low)) {
      return _parseDhcpPool(clause, ctx) ??
          _parseRouterIosDhcpPool(clause, ctx);
    }

    // 2. Server DNS A-record creation/update.
    if (RegExp(
      r'\bdns\s+(?:a[\s-]+)?record\b',
      caseSensitive: false,
    ).hasMatch(low)) {
      return _parseDnsRecord(clause, ctx);
    }

    // 3. DHCP relay / ip helper-address on router interface.
    if (RegExp(
      r'\b(?:helper-?address|dhcp\s+relay|ip\s+helper)\b',
      caseSensitive: false,
    ).hasMatch(low)) {
      return _parseDhcpRelay(clause, ctx);
    }

    // 4. Static or default route on router.
    if (RegExp(
      r'\b(?:default|static)\s+route\b|\bip\s+route\b',
      caseSensitive: false,
    ).hasMatch(low)) {
      return _parseRouteEdit(clause, ctx);
    }

    // 5. OSPF network statement.
    if (RegExp(r'\bospf\b', caseSensitive: false).hasMatch(low) &&
        RegExp(r'\bnetwork\b|\badd\b', caseSensitive: false).hasMatch(low)) {
      return _parseOspfEdit(clause, ctx);
    }

    // 6. Switch trunk / access VLAN / create VLAN.
    if (RegExp(r'\bvlan\b|\btrunk\b', caseSensitive: false).hasMatch(low)) {
      final vlanRes = _parseSwitchVlanOrTrunk(clause, ctx);
      if (vlanRes != null) return vlanRes;
    }

    // 6b. Structural topology mutations (add/remove/rename device, add/remove link).
    final structuralRes = _parseStructuralEdit(clause, ctx);
    if (structuralRes != null) return structuralRes;

    // 6c. Single-device NAT, port-security, PortFast, STP root, or extended ACL.
    final advancedRes = _parseAdvancedSingleDeviceClause(clause, ctx);
    if (advancedRes != null) return advancedRes;

    // 7. Server service toggles ("enable https on srv2", "turn off http on srv1").
    final svcToggle = _parseServerServiceToggle(clause, ctx);
    if (svcToggle != null) return svcToggle;

    // 8. Shutdown / no shutdown on router or switch interface.
    if (RegExp(
      r'\b(?:no\s+shutdown|shutdown|shut\s+down|shut|bring\s+up|enable|disable|turn\s+(?:on|off))\b',
      caseSensitive: false,
    ).hasMatch(low)) {
      final shutRes = _parseInterfaceAdminState(clause, ctx);
      if (shutRes != null) return shutRes;
    }

    // 9. Host DHCP mode ("switch PC8-PC13 to dhcp", "set all PCs on SW2 to dhcp").
    if (RegExp(r'\bdhcp\b', caseSensitive: false).hasMatch(low) &&
        RegExp(
          r'\b(?:switch|set|change|enable|use|obtain|move|make|put)\b',
          caseSensitive: false,
        ).hasMatch(low)) {
      final dhcpRes = _parseHostDhcp(clause, ctx);
      if (dhcpRes != null) return dhcpRes;
    }

    // 10. Interface IP change on router/switch OR host static IP/gateway/DNS.
    return _parseAddressingEdit(clause, ctx);
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseDhcpPool(String clause, _CaptureContext ctx) {
    final server =
        _findDeviceByRole(clause, ctx, preferredRole: 'server') ??
        ctx.singleDeviceOfRole('server');
    if (server == null || ctx.roleOf(server) != 'server') return null;

    final nameMatch = RegExp(
      r'\bdhcp\s+pool\s+([A-Za-z0-9_.-]+)',
      caseSensitive: false,
    ).firstMatch(clause);
    final poolName = nameMatch?.group(1) ?? 'LAN';

    final netMatch = RegExp(
      r'(?:network\s+|for\s+|pool\s+[A-Za-z0-9_.-]+\s+)(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2})|\s+(\d{1,3}(?:\.\d{1,3}){3}))?',
      caseSensitive: false,
    ).firstMatch(clause);
    final cidrMatch = netMatch ?? _ipv4CidrRe.firstMatch(clause);
    if (cidrMatch == null) return null;
    final rawNet = cidrMatch.group(1)!;
    final mask = _resolveMask(
      prefixGroup: cidrMatch.group(2),
      maskGroup: cidrMatch.group(3),
      fallbackPrefix: 24,
    );
    final prefix = NetworkMath.prefixFromMask(mask) ?? 24;
    final subnet = NetworkTools.subnet('$rawNet/$prefix');
    if (subnet == null) return null;

    final startIp = RegExp(
      r'\bstart(?:ing)?(?:\s+ip)?\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
      caseSensitive: false,
    ).firstMatch(clause)?.group(1);

    final gwMatch = RegExp(
      r'\b(?:gateway|default-router|router)\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
      caseSensitive: false,
    ).firstMatch(clause);

    final dnsMatch = RegExp(
      r'\bdns(?:\s+server)?\s+([A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    var dnsServer = ctx.resolveIpOrDevice(dnsMatch?.group(1) ?? '') ?? '';
    if (dnsServer.isEmpty) {
      dnsServer = ctx.primaryIpOf(server) ?? '0.0.0.0';
    }

    final op = <String, dynamic>{
      'action': 'dhcp_pool',
      'poolName': poolName,
      'network': subnet.network,
      'mask': mask,
      'startIp': ?startIp,
      'gateway': gwMatch?.group(1) ?? subnet.firstHost,
      'dnsServer': dnsServer,
    };
    final desc =
        '$server: upsert DHCP pool $poolName (${subnet.network}/$prefix'
        '${startIp == null ? '' : ', start $startIp'}, gw ${op['gateway']})';
    return (
      fixes: [
        {'device': server, 'server_service': op, 'text': desc},
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseDnsRecord(String clause, _CaptureContext ctx) {
    final server =
        _findDeviceByRole(clause, ctx, preferredRole: 'server') ??
        ctx.singleDeviceOfRole('server');
    if (server == null || ctx.roleOf(server) != 'server') return null;

    final match = RegExp(
      r'\bdns\s+(?:a[\s-]+)?record\s+([A-Za-z0-9_.-]+)\s+(?:->|to\s+|ip\s+)?(\d{1,3}(?:\.\d{1,3}){3}|[A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (match == null) return null;
    final host = match.group(1)!;
    final ip = ctx.resolveIpOrDevice(match.group(2)!);
    if (ip == null) return null;

    final desc = '$server: add DNS A record $host -> $ip';
    return (
      fixes: [
        {
          'device': server,
          'server_service': {
            'action': 'dns_record',
            'name': host,
            'address': ip,
          },
          'text': desc,
        },
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseDhcpRelay(String clause, _CaptureContext ctx) {
    final target =
        _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
        _findDeviceByRole(clause, ctx);
    final iface = _extractInterface(clause);
    if (target == null || iface == null) return null;

    String? serverIp = _ipv4CidrRe.firstMatch(clause)?.group(1);
    if (serverIp == null) {
      final ptrMatch = RegExp(
        r'\b(?:pointing\s+to|to|server|for)\s+([A-Za-z0-9_-]+)\b',
        caseSensitive: false,
      ).allMatches(clause);
      for (final m in ptrMatch) {
        final cand = ctx.resolveDeviceName(m.group(1)!);
        if (cand != null && cand.toLowerCase() != target.toLowerCase()) {
          serverIp = ctx.primaryIpOf(cand);
          if (serverIp != null) break;
        }
      }
      serverIp ??= () {
        for (final cand in ctx.mentionedDevices(clause)) {
          if (cand.toLowerCase() != target.toLowerCase()) {
            final ip = ctx.primaryIpOf(cand);
            if (ip != null) return ip;
          }
        }
        return null;
      }();
    }
    if (serverIp == null || NetworkTools.ipToInt(serverIp) == null) return null;

    final cli = ['interface $iface', 'ip helper-address $serverIp'];
    final desc = '$target $iface: ip helper-address $serverIp';
    return (
      fixes: [
        {'device': target, 'fix_cli': cli, 'text': desc},
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseRouteEdit(String clause, _CaptureContext ctx) {
    final router =
        _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
        ctx.singleDeviceOfRole('router');
    if (router == null) return null;

    final viaMatch = RegExp(
      r'\b(?:via|next[\s-]?hop|gateway)\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (viaMatch == null) return null;
    final nextHop = viaMatch.group(1)!;

    final isDefault = RegExp(
      r'\bdefault\s+route\b',
      caseSensitive: false,
    ).hasMatch(clause);
    late final String net;
    late final String mask;
    if (isDefault) {
      net = '0.0.0.0';
      mask = '0.0.0.0';
    } else {
      final destMatch = RegExp(
        r'(?:route|to|network)\s+(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2})|\s+(\d{1,3}(?:\.\d{1,3}){3}))',
        caseSensitive: false,
      ).firstMatch(clause);
      if (destMatch == null) return null;
      mask = _resolveMask(
        prefixGroup: destMatch.group(2),
        maskGroup: destMatch.group(3),
        fallbackPrefix: 24,
      );
      final prefix = NetworkMath.prefixFromMask(mask) ?? 24;
      net =
          NetworkTools.subnet('${destMatch.group(1)!}/$prefix')?.network ??
          destMatch.group(1)!;
    }

    final cmd = 'ip route $net $mask $nextHop';
    return (
      fixes: [
        {
          'device': router,
          'fix_cli': [cmd],
          'text': '$router: $cmd',
        },
      ],
      previews: ['$router: `$cmd`'],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseOspfEdit(String clause, _CaptureContext ctx) {
    final router =
        _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
        ctx.singleDeviceOfRole('router');
    if (router == null) return null;
    final m = _ipv4CidrRe.firstMatch(clause);
    if (m == null) return null;
    final mask = _resolveMask(
      prefixGroup: m.group(2),
      maskGroup: m.group(3),
      fallbackPrefix: 24,
    );
    final prefix = NetworkMath.prefixFromMask(mask) ?? 24;
    final net =
        NetworkTools.subnet('${m.group(1)!}/$prefix')?.network ?? m.group(1)!;
    final rawWildcard = NetworkMath.wildcardFromMask(mask);
    final wildcard = rawWildcard.isEmpty ? '0.0.0.255' : rawWildcard;
    final area =
        RegExp(
          r'\barea\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(clause)?.group(1) ??
        '0';
    final pid =
        RegExp(
          r'\bospf\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(clause)?.group(1) ??
        '1';
    final cli = ['router ospf $pid', 'network $net $wildcard area $area'];
    return (
      fixes: [
        {
          'device': router,
          'fix_cli': cli,
          'text': '$router: ${cli.join(' ; ')}',
        },
      ],
      previews: ['$router: `${cli.join(' ; ')}`'],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseSwitchVlanOrTrunk(String clause, _CaptureContext ctx) {
    final sw =
        _findDeviceByRole(clause, ctx, preferredRole: 'switch') ??
        _findDeviceByRole(clause, ctx);
    if (sw == null) return null;

    final iface = _extractInterface(clause);
    final low = clause.toLowerCase();

    if (low.contains('trunk') && iface != null) {
      final allowed = RegExp(
        r'\ballowed\s+vlans?\s+([0-9,\-]+)\b',
        caseSensitive: false,
      ).firstMatch(clause)?.group(1);
      final cli = [
        'interface $iface',
        'switchport mode trunk',
        if (allowed != null) 'switchport trunk allowed vlan $allowed',
      ];
      return (
        fixes: [
          {'device': sw, 'fix_cli': cli, 'text': '$sw $iface: trunk'},
        ],
        previews: ['$sw $iface: `${cli.skip(1).join(' ; ')}`'],
      );
    }

    final vlanMatch = RegExp(
      r'\bvlan\s+(\d{1,4})\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (vlanMatch == null) return null;
    final vid = int.tryParse(vlanMatch.group(1)!);
    if (vid == null || vid < 1 || vid > 4094) return null;

    if (iface != null) {
      final cli = [
        'vlan $vid',
        'exit',
        'interface $iface',
        'switchport mode access',
        'switchport access vlan $vid',
      ];
      return (
        fixes: [
          {
            'device': sw,
            'fix_cli': cli,
            'text': '$sw $iface: access vlan $vid',
          },
        ],
        previews: ['$sw $iface: assign access VLAN $vid'],
      );
    }

    final vlanName = RegExp(
      r'\bname(?:d)?\s+([A-Za-z0-9_-]+)\b',
      caseSensitive: false,
    ).firstMatch(clause)?.group(1);
    final cli = ['vlan $vid', if (vlanName != null) 'name $vlanName'];
    return (
      fixes: [
        {'device': sw, 'fix_cli': cli, 'text': '$sw: create vlan $vid'},
      ],
      previews: [
        '$sw: create VLAN $vid${vlanName == null ? '' : ' ($vlanName)'}',
      ],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseServerServiceToggle(String clause, _CaptureContext ctx) {
    final low = clause.toLowerCase();
    final isEnable = RegExp(
      r'\b(?:enable|turn\s+on|start|activate)\b',
      caseSensitive: false,
    ).hasMatch(low);
    final isDisable = RegExp(
      r'\b(?:disable|turn\s+off|stop|deactivate)\b',
      caseSensitive: false,
    ).hasMatch(low);
    if (!isEnable && !isDisable) return null;

    final svcMatch = RegExp(
      r'\b(https|http|dns|dhcp|ftp|tftp|syslog|ntp|aaa)\b',
      caseSensitive: false,
    ).firstMatch(low);
    if (svcMatch == null) return null;
    final service = svcMatch.group(1)!.toLowerCase();

    final mentionsHostGroup = RegExp(
      r'\b(?:pcs?|hosts?|laptops?|clients?)\b',
      caseSensitive: false,
    ).hasMatch(low);
    final server = mentionsHostGroup && service == 'dhcp'
        ? _findDeviceByRole(clause, ctx, preferredRole: 'server')
        : (_findDeviceByRole(clause, ctx, preferredRole: 'server') ??
              ctx.singleDeviceOfRole('server'));
    if (server == null || ctx.roleOf(server) != 'server') return null;

    final enable = isEnable && !isDisable;
    final desc =
        '$server: ${enable ? 'enable' : 'disable'} ${service.toUpperCase()}';
    return (
      fixes: [
        {
          'device': server,
          'server_service': {
            'action': 'toggle',
            'service': service,
            'enabled': enable,
          },
          'text': desc,
        },
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseInterfaceAdminState(String clause, _CaptureContext ctx) {
    final iface = _extractInterface(clause);
    final target = _findDeviceByRole(clause, ctx);
    if (target == null || iface == null) return null;

    final low = clause.toLowerCase();
    final isNoShut = RegExp(
      r'\bno\s+shut(?:down)?\b|\bbring\s+up\b|\benable\b|\bturn\s+on\b',
      caseSensitive: false,
    ).hasMatch(low);
    final shut =
        !isNoShut &&
        RegExp(
          r'\b(?:shutdown|shut\s+down|shut|disable|turn\s+off)\b',
          caseSensitive: false,
        ).hasMatch(low);
    final cmd = shut ? 'shutdown' : 'no shutdown';
    final desc = '$target $iface: $cmd';
    return (
      fixes: [
        {
          'device': target,
          'fix_cli': ['interface $iface', cmd],
          'text': desc,
        },
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseHostDhcp(String clause, _CaptureContext ctx) {
    final targets = _resolveHostTargets(clause, ctx);
    if (targets.isEmpty) return null;

    final fixes = [
      for (final name in targets)
        {
          'device': name,
          'host_port': const {'mode': 'dhcp'},
          'text': '$name: switch IP Configuration to DHCP',
        },
    ];
    final label = targets.length == 1
        ? targets.single
        : '${targets.first}..${targets.last} (${targets.length} hosts)';
    return (
      fixes: fixes,
      previews: ['$label: set Desktop > IP Configuration to DHCP'],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseAddressingEdit(String clause, _CaptureContext ctx) {
    final iface = _extractInterface(clause);
    final singleTarget = _findDeviceByRole(clause, ctx);
    final isRouterOrSwitch =
        singleTarget != null &&
        (ctx.roleOf(singleTarget) == 'router' ||
            ctx.roleOf(singleTarget) == 'switch');

    if (isRouterOrSwitch && iface != null) {
      final ipMatch = _ipv4CidrRe.firstMatch(clause);
      if (ipMatch == null) return null;
      final ip = ipMatch.group(1)!;
      if (NetworkTools.ipToInt(ip) == null) return null;
      final mask = _resolveMask(
        prefixGroup: ipMatch.group(2),
        maskGroup: ipMatch.group(3),
        fallbackPrefix: 24,
      );
      final cli = ['interface $iface', 'ip address $ip $mask', 'no shutdown'];
      final desc = '$singleTarget $iface: ip address $ip $mask';
      return (
        fixes: [
          {'device': singleTarget, 'fix_cli': cli, 'text': desc},
        ],
        previews: [desc],
      );
    }

    // Host static IP / mask / gateway / DNS edits.
    final hostTargets = _resolveHostTargets(clause, ctx);
    if (hostTargets.isEmpty) return null;

    final op = <String, dynamic>{};
    final parts = <String>[];

    final gwMatch = RegExp(
      r'\b(?:gateway|gw)\s+(?:to\s+)?(\d{1,3}(?:\.\d{1,3}){3})\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (gwMatch != null) {
      op['gateway'] = gwMatch.group(1)!;
      parts.add('gateway ${op['gateway']}');
    }

    final dnsMatch = RegExp(
      r'\bdns(?:\s+server)?\s+(?:to\s+)?([A-Za-z0-9_.-]+)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (dnsMatch != null) {
      final resolvedDns = ctx.resolveIpOrDevice(dnsMatch.group(1)!);
      if (resolvedDns != null) {
        op['dns'] = resolvedDns;
        parts.add('DNS $resolvedDns');
      }
    }

    // Main IP / mask when explicitly changing IP (excluding the gateway/dns matches).
    final strippedClause = clause
        .replaceAll(
          RegExp(
            r'\b(?:gateway|gw|dns(?:\s+server)?)\s+(?:to\s+)?[A-Za-z0-9_./-]+\b',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    final ipMatch = _ipv4CidrRe.firstMatch(strippedClause);
    if (ipMatch != null) {
      final ip = ipMatch.group(1)!;
      if (NetworkTools.ipToInt(ip) != null) {
        final mask = _resolveMask(
          prefixGroup: ipMatch.group(2),
          maskGroup: ipMatch.group(3),
          fallbackPrefix: 24,
        );
        op['mode'] = 'static';
        op['ip'] = ip;
        op['mask'] = mask;
        parts.insert(0, 'IP $ip/$mask');
      }
    }

    if (op.isEmpty) return null;
    if (op.containsKey('ip') && hostTargets.length > 1) {
      // Never assign the exact same static IP to multiple hosts at once.
      return null;
    }

    final fixes = [
      for (final name in hostTargets)
        {
          'device': name,
          'host_port': Map<String, dynamic>.from(op),
          'text': '$name: ${parts.join(', ')}',
        },
    ];
    final label = hostTargets.length == 1
        ? hostTargets.single
        : '${hostTargets.first}..${hostTargets.last} (${hostTargets.length} hosts)';
    return (fixes: fixes, previews: ['$label: set ${parts.join(', ')}']);
  }

  static List<String> _resolveHostTargets(String clause, _CaptureContext ctx) {
    final results = <String>[];
    void addIfEndpoint(String? name) {
      if (name == null) return;
      final role = ctx.roleOf(name);
      if (role == 'pc' ||
          role == 'laptop' ||
          role == 'server' ||
          role == 'printer') {
        if (!results.contains(name)) results.add(name);
      }
    }

    // Ranges such as "PC8-PC13" or "PC1 to PC7".
    for (final m in RegExp(
      r'\b([A-Za-z]+)(\d+)\s*(?:-|–|to)\s*\1?(\d+)\b',
      caseSensitive: false,
    ).allMatches(clause)) {
      final prefix = m.group(1)!;
      final start = int.tryParse(m.group(2)!);
      final end = int.tryParse(m.group(3)!);
      if (start == null || end == null) continue;
      final lo = start < end ? start : end;
      final hi = start > end ? start : end;
      if (hi - lo > 100) continue;
      for (var i = lo; i <= hi; i++) {
        addIfEndpoint(ctx.resolveDeviceName('$prefix$i'));
      }
    }
    if (results.isNotEmpty) return results;

    // Peer-scoped groups: "all PCs on SW2" / "all hosts connected to SW2".
    final peerMatch = RegExp(
      r'\ball\s+(?:the\s+)?(pcs?|hosts?|laptops?|clients?|devices?)\s+(?:on|connected\s+to|behind|under)\s+([A-Za-z0-9_-]+)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (peerMatch != null) {
      final wantRole = _groupRole(peerMatch.group(1)!);
      final anchor = ctx.resolveDeviceName(peerMatch.group(2)!);
      if (anchor != null) {
        for (final peer in ctx.connectedEndpoints(anchor)) {
          if (wantRole == null || ctx.roleOf(peer) == wantRole) {
            addIfEndpoint(peer);
          }
        }
        if (results.isNotEmpty) return results;
      }
    }

    // Global endpoint group: "all PCs", "all hosts", "every pc".
    final groupMatch = RegExp(
      r'\b(?:all|every)\s+(?:the\s+)?(pcs?|hosts?|laptops?|clients?|printers?)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (groupMatch != null) {
      final wantRole = _groupRole(groupMatch.group(1)!);
      for (final d in ctx.devices) {
        final name = '${d['name']}';
        final role = ctx.roleOf(name);
        if (wantRole == null || role == wantRole) {
          addIfEndpoint(name);
        }
      }
      if (results.isNotEmpty) return results;
    }

    // Individual endpoint names (excluding DNS target name).
    final cleanedForTargets = clause.replaceAll(
      RegExp(
        r'\bdns(?:\s+server)?\s+(?:to\s+)?[A-Za-z0-9_-]+\b',
        caseSensitive: false,
      ),
      '',
    );
    for (final name in ctx.mentionedDevices(cleanedForTargets)) {
      addIfEndpoint(name);
    }
    return results;
  }

  static String? _groupRole(String word) {
    final low = word.toLowerCase();
    if (low.startsWith('pc')) return 'pc';
    if (low.startsWith('laptop')) return 'laptop';
    if (low.startsWith('printer')) return 'printer';
    return null;
  }

  static String? _findDeviceByRole(
    String clause,
    _CaptureContext ctx, {
    String? preferredRole,
  }) {
    final mentioned = ctx.mentionedDevices(clause);
    if (preferredRole != null) {
      for (final name in mentioned) {
        if (ctx.roleOf(name) == preferredRole) return name;
      }
    }
    return mentioned.firstOrNull;
  }

  static String? _extractInterface(String clause) {
    final m = _ifaceRe.firstMatch(clause);
    if (m == null) return null;
    final normalized = SemanticIntentNormalizer.normalizeInterfaceToken(
      m.group(1)!,
    );
    return normalized.isEmpty ? null : normalized;
  }

  static String _resolveMask({
    required String? prefixGroup,
    required String? maskGroup,
    required int fallbackPrefix,
  }) {
    if (maskGroup != null && NetworkMath.prefixFromMask(maskGroup) != null) {
      return maskGroup;
    }
    final prefix = int.tryParse(prefixGroup ?? '');
    if (prefix != null && prefix >= 0 && prefix <= 32) {
      return _maskFromPrefix(prefix);
    }
    return _maskFromPrefix(fallbackPrefix);
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseStructuralEdit(String clause, _CaptureContext ctx) {
    // 0. Rename device ("rename R1 to CoreR1", "rename SW2 as AccessSW2")
    final ren = RegExp(
      r'^(?:rename|change\s+(?:the\s+)?(?:hostname|name)\s+(?:of|on))\s+'
      r'([A-Za-z0-9_.-]+)\s+(?:to|as)\s+([A-Za-z][A-Za-z0-9_-]{0,31})\s*$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (ren != null) {
      final oldDev = ctx.resolveDeviceName(ren.group(1)!);
      final newName = ren.group(2)!.trim();
      if (oldDev != null &&
          oldDev.toLowerCase() != newName.toLowerCase() &&
          ctx.resolveDeviceName(newName) == null) {
        final desc = 'Rename $oldDev to $newName';
        return (
          fixes: [
            {
              'device': oldDev,
              'structural': {
                'action': 'rename_device',
                'device': oldDev,
                'newName': newName,
              },
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // 1. Remove link ("disconnect R1 from R2", "remove link between R1 and R2")
    final rmLink = RegExp(
      r'^(?:disconnect|unlink|remove\s+(?:the\s+)?(?:link|cable|connection)\s+(?:between|from))\s+'
      r'([A-Za-z0-9_.-]+)(?:\s+((?:gigabitethernet|fastethernet|ethernet|serial|gig|gi|fa|se|et)\s*\d+(?:/\d+)*))?\s+'
      r'(?:from|and|to)\s+'
      r'([A-Za-z0-9_.-]+)(?:\s+((?:gigabitethernet|fastethernet|ethernet|serial|gig|gi|fa|se|et)\s*\d+(?:/\d+)*))?\s*$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (rmLink != null) {
      final fromDev = ctx.resolveDeviceName(rmLink.group(1)!);
      final toDev = ctx.resolveDeviceName(rmLink.group(3)!);
      if (fromDev != null && toDev != null) {
        final fromPort = rmLink.group(2) == null
            ? ''
            : SemanticIntentNormalizer.normalizeInterfaceToken(
                rmLink.group(2)!,
              );
        final toPort = rmLink.group(4) == null
            ? ''
            : SemanticIntentNormalizer.normalizeInterfaceToken(
                rmLink.group(4)!,
              );
        final desc = 'Disconnect $fromDev from $toDev';
        return (
          fixes: [
            {
              'device': fromDev,
              'structural': {
                'action': 'remove_link',
                'from': fromDev,
                'to': toDev,
                if (fromPort.isNotEmpty) 'fromPort': fromPort,
                if (toPort.isNotEmpty) 'toPort': toPort,
              },
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // 2. Remove device ("remove PC25", "delete SW4")
    final rmDev = RegExp(
      r'^(?:remove|delete|drop)\s+([A-Za-z0-9_.-]+)\s*$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (rmDev != null) {
      final dev = ctx.resolveDeviceName(rmDev.group(1)!);
      if (dev != null) {
        final desc = 'Remove device $dev and its attached links';
        return (
          fixes: [
            {
              'device': dev,
              'structural': {'action': 'remove_device', 'device': dev},
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // 3. Add link ("connect R1 Gi0/2 to R3 Gi0/2", "cable PC1 to SW2")
    final addLink = RegExp(
      r'^(?:connect|cable|link|wire|plug)\s+'
      r'([A-Za-z0-9_.-]+)(?:\s+((?:gigabitethernet|fastethernet|ethernet|serial|gig|gi|fa|se|et)\s*\d+(?:/\d+)*))?\s+'
      r'(?:to|with|into)\s+'
      r'([A-Za-z0-9_.-]+)(?:\s+((?:gigabitethernet|fastethernet|ethernet|serial|gig|gi|fa|se|et)\s*\d+(?:/\d+)*))?\s*$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (addLink != null) {
      final fromDev = ctx.resolveDeviceName(addLink.group(1)!);
      final toDev = ctx.resolveDeviceName(addLink.group(3)!);
      if (fromDev != null && toDev != null && fromDev != toDev) {
        final fromPort = addLink.group(2) == null
            ? ''
            : SemanticIntentNormalizer.normalizeInterfaceToken(
                addLink.group(2)!,
              );
        final toPort = addLink.group(4) == null
            ? ''
            : SemanticIntentNormalizer.normalizeInterfaceToken(
                addLink.group(4)!,
              );
        final fromLabel = fromPort.isEmpty ? fromDev : '$fromDev $fromPort';
        final toLabel = toPort.isEmpty ? toDev : '$toDev $toPort';
        final desc = 'Connect $fromLabel to $toLabel';
        return (
          fixes: [
            {
              'device': fromDev,
              'structural': {
                'action': 'add_link',
                'from': fromDev,
                'to': toDev,
                if (fromPort.isNotEmpty) 'fromPort': fromPort,
                if (toPort.isNotEmpty) 'toPort': toPort,
              },
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // 4. Add device ("add 2 more PCs to SW3", "add PC25 to SW3", "add a server to SW1")
    final addDev = RegExp(
      r'^(?:add|create|insert|put)\s+'
      r'(?:(\d+|an?|another|one|two|three|four|five|six|seven|eight|nine|ten)\s+(?:more\s+)?)?'
      r'([A-Za-z0-9_.-]+)'
      r'(?:\s+(?:(?:and\s+)?(?:connect(?:ed)?|cabled?|wired?|plugged?|link(?:ed)?)\s+)?(?:to|on|into)\s+'
      r'([A-Za-z0-9_.-]+)(?:\s+(?:port\s+)?((?:gigabitethernet|fastethernet|ethernet|serial|gig|gi|fa|se|et)\s*\d+(?:/\d+)*))?)?'
      r'(?:\s+(?:with|on|using)\s+(dhcp))?\s*$',
      caseSensitive: false,
    ).firstMatch(clause);
    if (addDev != null) {
      final rawCount = addDev.group(1);
      final what = addDev.group(2)!.trim();
      final connectRaw = addDev.group(3);
      final peerPortRaw = addDev.group(4);
      final wantDhcp = addDev.group(5) != null;

      final roleInfo = _parseDeviceRoleOrExplicitName(what);
      if (roleInfo != null) {
        final count = _parseSmallCount(rawCount);
        final connectTo = connectRaw == null
            ? ''
            : (ctx.resolveDeviceName(connectRaw) ?? '');
        if (connectRaw != null && connectTo.isEmpty) return null;
        final peerPort = peerPortRaw == null
            ? ''
            : SemanticIntentNormalizer.normalizeInterfaceToken(peerPortRaw);
        final label = roleInfo.explicitName.isNotEmpty && count == 1
            ? roleInfo.explicitName
            : '$count new ${roleInfo.role}(s)';
        final desc = connectTo.isEmpty
            ? 'Add $label'
            : 'Add $label and connect to $connectTo${peerPort.isEmpty ? '' : ' $peerPort'}';
        return (
          fixes: [
            {
              'device': roleInfo.explicitName.isNotEmpty
                  ? roleInfo.explicitName
                  : (connectTo.isNotEmpty ? connectTo : roleInfo.role),
              'structural': {
                'action': 'add_device',
                'role': roleInfo.role,
                'count': count,
                if (roleInfo.explicitName.isNotEmpty && count == 1)
                  'name': roleInfo.explicitName,
                if (connectTo.isNotEmpty) 'connectTo': connectTo,
                if (peerPort.isNotEmpty) 'peerPort': peerPort,
                'dhcp': wantDhcp,
              },
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }
    return null;
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseRouterIosDhcpPool(String clause, _CaptureContext ctx) {
    final router =
        _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
        ctx.singleDeviceOfRole('router');
    if (router == null || ctx.roleOf(router) != 'router') return null;

    final nameMatch = RegExp(
      r'\bdhcp\s+pool\s+([A-Za-z0-9_.-]+)',
      caseSensitive: false,
    ).firstMatch(clause);
    final poolName = nameMatch?.group(1) ?? 'LAN';

    final cidrMatch = _ipv4CidrRe.firstMatch(clause);
    if (cidrMatch == null) return null;
    final rawNet = cidrMatch.group(1)!;
    final mask = _resolveMask(
      prefixGroup: cidrMatch.group(2),
      maskGroup: cidrMatch.group(3),
      fallbackPrefix: 24,
    );
    final prefix = NetworkMath.prefixFromMask(mask) ?? 24;
    final subnet = NetworkTools.subnet('$rawNet/$prefix');
    if (subnet == null) return null;

    final gw =
        RegExp(
          r'\b(?:gateway|default-router|router)\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
          caseSensitive: false,
        ).firstMatch(clause)?.group(1) ??
        subnet.firstHost;

    final cli = [
      'ip dhcp excluded-address $gw',
      'ip dhcp pool $poolName',
      'network ${subnet.network} $mask',
      'default-router $gw',
    ];
    final desc =
        '$router: configure IOS DHCP pool $poolName (${subnet.network}/$prefix, default-router $gw)';
    return (
      fixes: [
        {'device': router, 'fix_cli': cli, 'text': desc},
      ],
      previews: [desc],
    );
  }

  static ({List<Map<String, dynamic>> fixes, List<String> previews})?
  _parseAdvancedSingleDeviceClause(String clause, _CaptureContext ctx) {
    final low = clause.toLowerCase();

    // NAT inside / outside on a router interface.
    final natMatch = RegExp(
      r'\bnat\s+(inside|outside)\b',
      caseSensitive: false,
    ).firstMatch(low);
    if (natMatch != null) {
      final router =
          _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
          ctx.singleDeviceOfRole('router');
      final ifMatch = _ifaceRe.firstMatch(clause);
      if (router != null && ifMatch != null) {
        final iface = SemanticIntentNormalizer.normalizeInterfaceToken(
          ifMatch.group(1)!,
        );
        final side = natMatch.group(1)!.toLowerCase();
        final desc = '$router $iface: set ip nat $side';
        return (
          fixes: [
            {
              'device': router,
              'fix_cli': ['interface $iface', 'ip nat $side'],
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // Port security or PortFast / BPDUGuard on switch port.
    if (low.contains('port security') ||
        low.contains('port-security') ||
        low.contains('portfast') ||
        low.contains('bpduguard')) {
      final sw =
          _findDeviceByRole(clause, ctx, preferredRole: 'switch') ??
          ctx.singleDeviceOfRole('switch');
      final ifMatch = _ifaceRe.firstMatch(clause);
      if (sw != null && ifMatch != null) {
        final iface = SemanticIntentNormalizer.normalizeInterfaceToken(
          ifMatch.group(1)!,
        );
        final cmds = <String>['interface $iface', 'switchport mode access'];
        final tags = <String>[];
        if (low.contains('port security') || low.contains('port-security')) {
          cmds.addAll([
            'switchport port-security',
            'switchport port-security maximum 1',
            'switchport port-security mac-address sticky',
            'switchport port-security violation restrict',
          ]);
          tags.add('port-security');
        }
        if (low.contains('portfast') || low.contains('bpduguard')) {
          cmds.add('spanning-tree portfast');
          if (low.contains('bpduguard') || low.contains('portfast')) {
            cmds.add('spanning-tree bpduguard enable');
          }
          tags.add('PortFast/BPDUGuard');
        }
        final desc = '$sw $iface: enable ${tags.join(' + ')}';
        return (
          fixes: [
            {'device': sw, 'fix_cli': cmds, 'text': desc},
          ],
          previews: [desc],
        );
      }
    }

    // STP root primary on a switch.
    final stpRoot = RegExp(
      r'\bstp\s+root\b|\bspanning[- ]tree\b.*\broot\b|\broot\s+bridge\b',
      caseSensitive: false,
    ).hasMatch(low);
    if (stpRoot) {
      final sw =
          _findDeviceByRole(clause, ctx, preferredRole: 'switch') ??
          ctx.singleDeviceOfRole('switch');
      if (sw != null && ctx.roleOf(sw) == 'switch') {
        final vlanM = RegExp(
          r'\bvlan\s+(\d{1,4})\b',
          caseSensitive: false,
        ).firstMatch(clause);
        final vlanId = vlanM?.group(1) ?? '1';
        final desc = '$sw: set spanning-tree vlan $vlanId root primary';
        return (
          fixes: [
            {
              'device': sw,
              'fix_cli': ['spanning-tree vlan $vlanId root primary'],
              'text': desc,
            },
          ],
          previews: [desc],
        );
      }
    }

    // Block <src> from reaching <dst> via extended ACL on router.
    final blockM = RegExp(
      r'^(?:block|deny)\s+([A-Za-z0-9_./-]+)\s+from\s+(?:reaching|accessing|pinging)\s+([A-Za-z0-9_./-]+)',
      caseSensitive: false,
    ).firstMatch(clause);
    if (blockM != null) {
      final router =
          _findDeviceByRole(clause, ctx, preferredRole: 'router') ??
          ctx.singleDeviceOfRole('router');
      final srcSpec = _resolveAclSpec(blockM.group(1)!, ctx);
      final dstSpec = _resolveAclSpec(blockM.group(2)!, ctx);
      if (router != null && srcSpec != null && dstSpec != null) {
        final inIf = ctx.interfaces
            .where(
              (r) =>
                  '${r['device'] ?? ''}'.toLowerCase() ==
                      router.toLowerCase() &&
                  '${r['name'] ?? ''}'.trim().isNotEmpty,
            )
            .map((r) => '${r['name']}')
            .firstOrNull;
        final cli = [
          'ip access-list extended NETBUILDER_ACL',
          'deny ip $srcSpec $dstSpec',
          'permit ip any any',
          if (inIf != null) ...[
            'interface $inIf',
            'ip access-group NETBUILDER_ACL in',
          ],
        ];
        final desc = '$router: extended ACL blocking $srcSpec -> $dstSpec';
        return (
          fixes: [
            {'device': router, 'fix_cli': cli, 'text': desc},
          ],
          previews: [desc],
        );
      }
    }
    return null;
  }

  static String? _resolveAclSpec(String token, _CaptureContext ctx) {
    final clean = token.trim();
    if (clean.toLowerCase() == 'any') return 'any';
    final sub = NetworkTools.subnet(clean);
    if (sub != null) {
      final wc = NetworkMath.wildcardFromPrefix(sub.prefix);
      return '${sub.network} $wc';
    }
    if (NetworkTools.ipToInt(clean) != null) return 'host $clean';
    final dev = ctx.resolveDeviceName(clean);
    if (dev != null) {
      final ip = ctx.primaryIpOf(dev);
      if (ip != null) return 'host $ip';
    }
    return null;
  }

  static ({String role, String explicitName})? _parseDeviceRoleOrExplicitName(
    String token,
  ) {
    final low = token.toLowerCase();
    if (RegExp(r'^(?:pcs?|hosts?|clients?)$').hasMatch(low)) {
      return (role: 'pc', explicitName: '');
    }
    if (RegExp(r'^laptops?$').hasMatch(low)) {
      return (role: 'laptop', explicitName: '');
    }
    if (RegExp(r'^switch(?:es)?$').hasMatch(low)) {
      return (role: 'switch', explicitName: '');
    }
    if (RegExp(r'^routers?$').hasMatch(low)) {
      return (role: 'router', explicitName: '');
    }
    if (RegExp(r'^servers?$').hasMatch(low)) {
      return (role: 'server', explicitName: '');
    }
    if (RegExp(r'^pc\d+$', caseSensitive: false).hasMatch(token)) {
      return (role: 'pc', explicitName: token.toUpperCase());
    }
    if (RegExp(r'^laptop\d+$', caseSensitive: false).hasMatch(token)) {
      return (role: 'laptop', explicitName: token);
    }
    if (RegExp(r'^(?:sw|switch)\d+$', caseSensitive: false).hasMatch(token)) {
      return (role: 'switch', explicitName: token.toUpperCase());
    }
    if (RegExp(r'^(?:r|router)\d+$', caseSensitive: false).hasMatch(token)) {
      return (role: 'router', explicitName: token.toUpperCase());
    }
    if (RegExp(r'^(?:srv|server)\d+$', caseSensitive: false).hasMatch(token)) {
      return (role: 'server', explicitName: token.toUpperCase());
    }
    return null;
  }

  static int _parseSmallCount(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 1;
    final low = raw.trim().toLowerCase();
    final numeric = int.tryParse(low);
    if (numeric != null) return numeric.clamp(1, 24);
    return switch (low) {
      'a' || 'an' || 'another' || 'one' => 1,
      'two' => 2,
      'three' => 3,
      'four' => 4,
      'five' => 5,
      'six' => 6,
      'seven' => 7,
      'eight' => 8,
      'nine' => 9,
      'ten' => 10,
      _ => 1,
    };
  }

  static String _maskFromPrefix(int prefix) {
    if (prefix <= 0) return '0.0.0.0';
    if (prefix >= 32) return '255.255.255.255';
    return NetworkTools.intToIp((0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF);
  }
}

class _CaptureContext {
  final List<Map<String, dynamic>> devices;
  final List<Map<String, dynamic>> interfaces;
  final List<Map<String, dynamic>> links;
  late final Map<String, Map<String, dynamic>> _byLower;

  _CaptureContext({
    required this.devices,
    required this.interfaces,
    required this.links,
  }) {
    _byLower = {
      for (final d in devices) '${d['name'] ?? ''}'.trim().toLowerCase(): d,
    };
  }

  String? resolveDeviceName(String raw) {
    final clean = raw.trim().replaceFirst(
      RegExp(r"[’']s$", caseSensitive: false),
      '',
    );
    final d = _byLower[clean.toLowerCase()];
    return d == null ? null : '${d['name']}';
  }

  String roleOf(String deviceName) {
    final raw = '${_byLower[deviceName.toLowerCase()]?['type'] ?? ''}'
        .toLowerCase();
    if (raw.contains('router')) return 'router';
    if (raw.contains('switch')) return 'switch';
    if (raw.contains('server')) return 'server';
    if (raw.contains('laptop')) return 'laptop';
    if (raw.contains('printer')) return 'printer';
    if (raw.contains('pc')) return 'pc';
    return raw;
  }

  String? singleDeviceOfRole(String role) {
    final matches = [
      for (final d in devices)
        if (roleOf('${d['name']}') == role) '${d['name']}',
    ];
    return matches.length == 1 ? matches.single : null;
  }

  List<String> mentionedDevices(String text) {
    final low = text.toLowerCase();
    final hits = <(int, String)>[];
    for (final d in devices) {
      final name = '${d['name']}'.trim();
      final m = RegExp(
        '(?<![A-Za-z0-9_-])${RegExp.escape(name.toLowerCase())}(?:[’\']s)?(?![A-Za-z0-9_-])',
      ).firstMatch(low);
      if (m != null) hits.add((m.start, name));
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final h in hits) h.$2];
  }

  String? primaryIpOf(String deviceName) {
    for (final row in interfaces) {
      if ('${row['device'] ?? ''}'.toLowerCase() != deviceName.toLowerCase()) {
        continue;
      }
      final ip = '${row['ip'] ?? ''}'.trim();
      if (ip.isNotEmpty &&
          ip != '0.0.0.0' &&
          NetworkTools.ipToInt(ip) != null) {
        return ip;
      }
    }
    return null;
  }

  String? resolveIpOrDevice(String token) {
    final clean = token.trim();
    if (clean.isEmpty) return null;
    if (NetworkTools.ipToInt(clean) != null) return clean;
    final dev = resolveDeviceName(clean);
    return dev == null ? null : primaryIpOf(dev);
  }

  List<String> connectedEndpoints(String anchor) {
    final out = <String>[];
    final anchorLow = anchor.toLowerCase();
    for (final link in links) {
      final a = '${link['a'] ?? ''}'.trim();
      final b = '${link['b'] ?? ''}'.trim();
      if (a.toLowerCase() == anchorLow && b.isNotEmpty) {
        if (!out.contains(b)) out.add(b);
      } else if (b.toLowerCase() == anchorLow && a.isNotEmpty) {
        if (!out.contains(a)) out.add(a);
      }
    }
    return out;
  }
}
