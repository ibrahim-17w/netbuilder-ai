// Configuration drift: compare a device's pasted IOS running-config with
// what the plan says that device should have.
//
// The comparison is deliberately one-directional and honest:
//
// * Every finding names what the plan states and what the device shows, in
//   the same words, so a person can tell which side is behind.
// * [ConfigDriftFinding.fix] is a paste-ready IOS snippet that moves the
//   device to the plan (interface blocks end with `exit`, router blocks end
//   with `exit`, VLAN blocks end with `exit`; top-level commands such as
//   `hostname` and `ip route` stand alone).
// * Only facts the plan actually models are compared: hostname, interface
//   IP/prefix, typed shutdown/mode/access VLAN/trunk allowed VLANs/native
//   VLAN/ACL bindings/NAT side, plan VLANs, typed static routes, typed
//   OSPF/EIGRP/RIP/BGP process networks, and the node's DHCP pools (network,
//   default-router, dns-server) plus router `ip dhcp excluded-address` ranges.
//   Interfaces the plan does not describe are
//   ignored, and VLAN/route/network/pool extras are only reported when the
//   plan models the matching thing (so a legacy plan that does not model
//   VLANs is not blamed for the device's VLANs, and a node without a DHCP
//   service is not blamed for its `ip dhcp pool` blocks).
//
// * `interface range ...` blocks in the paste are expanded to their member
//   interfaces, so every command inside them is compared per interface.
//
// Pure Dart: no I/O, no Flutter widgets, deterministic output.

import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'dhcp_pool_plan.dart';
import 'network_tools.dart';

/// How a finding relates the device to the plan.
enum ConfigDriftSeverity {
  /// Both sides state the fact, but with different values.
  mismatch,

  /// The plan states the fact and the device's config does not.
  missing,

  /// The device's config has the fact and the plan does not.
  extra,
}

/// One difference between the pasted device config and the plan.
class ConfigDriftFinding {
  /// The device name from the plan.
  final String device;

  /// `hostname`, `interface`, `vlan`, `static-route`, `dhcp-pool`, `ospf`,
  /// `eigrp`, `rip`, `bgp`, or `device`.
  final String area;

  final ConfigDriftSeverity severity;

  final String message;

  /// Paste-ready IOS commands that align the device with the plan. Empty
  /// only when no device-side command can fix the difference (unknown
  /// device).
  final String fix;

  const ConfigDriftFinding({
    required this.device,
    required this.area,
    required this.severity,
    required this.message,
    required this.fix,
  });

  @override
  String toString() => '[$area/${severity.name}] $message';
}

/// The result of comparing one pasted config with the plan.
class ConfigDriftReport {
  final String device;
  final List<ConfigDriftFinding> findings;

  const ConfigDriftReport({required this.device, required this.findings});

  bool get inSync => findings.isEmpty;

  int get driftCount => findings.length;

  int countOf(ConfigDriftSeverity severity) =>
      findings.where((f) => f.severity == severity).length;

  String get summary => inSync
      ? '$device matches the plan.'
      : '$device drifted from the plan: ${findings.length} '
            '${findings.length == 1 ? 'difference' : 'differences'} '
            '(${countOf(ConfigDriftSeverity.mismatch)} mismatched, '
            '${countOf(ConfigDriftSeverity.missing)} missing, '
            '${countOf(ConfigDriftSeverity.extra)} extra).';

  /// Chat-ready Markdown: a heading, one bullet per difference, and a single
  /// fenced block of the paste-ready fixes (separated by `!`). An in-sync
  /// report says so in one line; an unknown device is one note with no fix
  /// block, because no device-side command can invent a missing plan node.
  String toMarkdown() {
    final b = StringBuffer();
    if (inSync) {
      b
        ..writeln('**Plan check - $device**')
        ..writeln()
        ..writeln(
          'The running config matches the standing plan for the settings the '
          'plan models.',
        );
      return b.toString().trimRight();
    }
    if (findings.length == 1 && findings.single.area == 'device') {
      b
        ..writeln('**Plan check**')
        ..writeln()
        ..writeln('- ${findings.single.message}');
      return b.toString().trimRight();
    }
    b
      ..writeln('**Plan check - $device**')
      ..writeln()
      ..writeln(
        '${findings.length} '
        '${findings.length == 1 ? 'difference' : 'differences'} from the '
        'standing plan (${countOf(ConfigDriftSeverity.mismatch)} mismatched, '
        '${countOf(ConfigDriftSeverity.missing)} missing, '
        '${countOf(ConfigDriftSeverity.extra)} extra).',
      );
    for (final f in findings) {
      b.writeln('- ${f.message}');
    }
    final fixes = [
      for (final f in findings)
        if (f.fix.trim().isNotEmpty) f.fix.trim(),
    ];
    if (fixes.isNotEmpty) {
      b
        ..writeln()
        ..writeln('**Suggested fixes** (review before applying):')
        ..writeln('```')
        ..writeln(fixes.join('\n!\n'))
        ..writeln('```');
    }
    return b.toString().trimRight();
  }
}

/// Compares a pasted IOS running-config with the plan for one device.
class ConfigDriftService {
  const ConfigDriftService._();

  /// Compare [pastedConfig] with the plan's device [deviceName].
  static ConfigDriftReport compare(
    NetworkIntent plan, {
    required String deviceName,
    required String pastedConfig,
  }) {
    final wanted = deviceName.trim();
    final node = plan.nodes
        .where((n) => n.name.toLowerCase() == wanted.toLowerCase())
        .firstOrNull;
    if (node == null) {
      return ConfigDriftReport(
        device: wanted,
        findings: [
          ConfigDriftFinding(
            device: wanted,
            area: 'device',
            severity: ConfigDriftSeverity.missing,
            message:
                'Device "$wanted" is not in this plan (the plan has '
                '${plan.nodes.isEmpty ? 'no devices' : plan.nodes.map((n) => n.name).join(', ')}).',
            fix: '',
          ),
        ],
      );
    }

    final parsed = _ParsedConfig.parse(pastedConfig);
    final findings = <ConfigDriftFinding>[];
    final device = node.name;

    void add(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    ) {
      findings.add(
        ConfigDriftFinding(
          device: device,
          area: area,
          severity: severity,
          message: message,
          fix: fix,
        ),
      );
    }

    _compareHostname(device, parsed, add);
    _compareInterfaces(plan, device, parsed, add);
    // VLAN database blocks belong to switches; a router's VLANs live on
    // subinterfaces, not in `vlan N` blocks.
    if (node.type.trim().toLowerCase().contains('switch')) {
      _compareVlans(plan, device, parsed, add);
    }
    _compareStaticRoutes(plan, device, parsed, add);
    _compareRoutingProtocols(plan, device, parsed, add);
    _compareDhcpPools(plan, device, parsed, add);

    return ConfigDriftReport(
      device: device,
      findings: List<ConfigDriftFinding>.unmodifiable(findings),
    );
  }

  static void _compareHostname(
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    final host = parsed.hostname;
    if (host == null) {
      add(
        'hostname',
        ConfigDriftSeverity.missing,
        'The running config has no hostname; the plan names this device '
            '"$device".',
        'hostname $device',
      );
    } else if (host.toLowerCase() != device.toLowerCase()) {
      add(
        'hostname',
        ConfigDriftSeverity.mismatch,
        'The running config hostname is "$host" but the plan names this '
            'device "$device".',
        'hostname $device',
      );
    }
  }

  static void _compareInterfaces(
    NetworkIntent plan,
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    // Expected per-interface view from addressing rows and typed config.
    final expected = <String, _ExpectedIface>{};
    _ExpectedIface ensure(String iface) => expected.putIfAbsent(
      NetworkIntent.ifaceKey(iface),
      () => _ExpectedIface(iface: iface),
    );
    for (final row in plan.addressing) {
      if (row.node.toLowerCase() != device.toLowerCase()) continue;
      final cidr = NetworkTools.parseCidr(row.ipCidr);
      if (cidr == null) continue;
      final ip = row.ipCidr.split('/').first.trim();
      if (ip.isEmpty || ip == '0.0.0.0') continue;
      final e = ensure(row.iface);
      e.ip = ip;
      e.prefix = cidr.$2;
    }
    for (final cfg in plan.interfaces) {
      if (cfg.device.toLowerCase() != device.toLowerCase()) continue;
      ensure(cfg.iface).typed = cfg;
    }

    for (final entry in expected.entries) {
      final e = entry.value;
      final block = parsed.interfaces[entry.key];
      // Prefer the device's own interface spelling for paste-ready fixes.
      final display = block?.name ?? e.typed?.iface ?? e.iface;
      String ifaceFix(List<String> body) =>
          ['interface $display', ...body.map((l) => ' $l'), 'exit'].join('\n');

      // IP address / prefix.
      if (e.ip != null && e.prefix != null) {
        final mask = NetworkTools.prefixToMask(e.prefix!);
        final planCidr = '${e.ip}/${e.prefix}';
        final pastedIp = block?.ip;
        final pastedPrefix = block?.prefix;
        if (pastedIp == null) {
          add(
            'interface',
            ConfigDriftSeverity.missing,
            'Interface $display should have ip address ${e.ip} $mask '
                '($planCidr) from the plan, but the device has no address on '
                'it.',
            ifaceFix(['ip address ${e.ip} $mask']),
          );
        } else if (pastedIp != e.ip || pastedPrefix != e.prefix) {
          final pastedMask = pastedPrefix == null
              ? '?'
              : NetworkTools.prefixToMask(pastedPrefix);
          add(
            'interface',
            ConfigDriftSeverity.mismatch,
            'Interface $display has ip address $pastedIp $pastedMask '
                '($pastedIp/${pastedPrefix ?? '?'}) on the device, but the '
                'plan says $planCidr.',
            ifaceFix(['ip address ${e.ip} $mask']),
          );
        }
      }

      final typed = e.typed;
      if (typed == null) continue;

      // Administrative state.
      final expectedShutdown = typed.shutdown == true;
      final pastedShutdown = block?.shutdown ?? false;
      if (expectedShutdown != pastedShutdown) {
        final pastedWord = block == null
            ? 'no interface block at all (default is up)'
            : pastedShutdown
            ? 'shutdown'
            : 'no shutdown';
        add(
          'interface',
          block == null
              ? ConfigDriftSeverity.missing
              : ConfigDriftSeverity.mismatch,
          'Interface $display is ${expectedShutdown ? 'shut down' : 'up'} '
              'in the plan, but the device shows $pastedWord.',
          ifaceFix([expectedShutdown ? 'shutdown' : 'no shutdown']),
        );
      }

      // Mode.
      final planMode = typed.mode?.trim().toLowerCase();
      final pastedMode = block?.mode;
      if (planMode == 'trunk' && pastedMode != 'trunk') {
        add(
          'interface',
          block?.mode == null
              ? ConfigDriftSeverity.missing
              : ConfigDriftSeverity.mismatch,
          'Interface $display is a trunk in the plan, but the device has '
              '${pastedMode == null ? 'no switchport mode (default access)' : 'switchport mode $pastedMode'}.',
          ifaceFix(['switchport mode trunk']),
        );
      } else if (planMode == 'access' && pastedMode == 'trunk') {
        add(
          'interface',
          ConfigDriftSeverity.mismatch,
          'Interface $display is an access port in the plan, but the device '
              'is switchport mode trunk.',
          ifaceFix(['switchport mode access']),
        );
      }

      // Access VLAN.
      final accessVlan = typed.accessVlan;
      if (accessVlan != null) {
        final pastedVlan = block?.accessVlan ?? 1;
        if (pastedVlan != accessVlan) {
          add(
            'interface',
            block?.accessVlan == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Interface $display uses access VLAN $accessVlan in the plan, '
                'but the device has ${block?.accessVlan == null ? 'the default VLAN 1' : 'access VLAN $pastedVlan'}.',
            ifaceFix(['switchport access vlan $accessVlan']),
          );
        }
      }

      // Trunk allowed VLANs.
      if (typed.trunkAllowedVlans.isNotEmpty) {
        final want = typed.trunkAllowedVlans.toSet().toList()..sort();
        final have = block?.allowedVlans;
        final same =
            have != null &&
            have.length == want.length &&
            have.toSet().containsAll(want);
        if (!same) {
          final haveText = have == null
              ? 'the default (all VLANs)'
              : 'VLANs ${(have.toSet().toList()..sort()).join(',')}';
          add(
            'interface',
            have == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Trunk $display allows VLANs ${want.join(',')} in the plan, but '
                'the device allows $haveText.',
            ifaceFix(['switchport trunk allowed vlan ${want.join(',')}']),
          );
        }
      }

      // Native VLAN.
      final nativeVlan = typed.nativeVlan;
      if (nativeVlan != null) {
        final pastedNative = block?.nativeVlan ?? 1;
        if (pastedNative != nativeVlan) {
          add(
            'interface',
            block?.nativeVlan == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Trunk $display uses native VLAN $nativeVlan in the plan, but '
                'the device has ${block?.nativeVlan == null ? 'the default VLAN 1' : 'VLAN $pastedNative'}.',
            ifaceFix(['switchport trunk native vlan $nativeVlan']),
          );
        }
      }

      // ACL bindings.
      final aclIn = typed.aclIn?.trim();
      if (aclIn != null && aclIn.isNotEmpty) {
        final have = block?.aclIn?.trim();
        if (have == null || have.toLowerCase() != aclIn.toLowerCase()) {
          add(
            'interface',
            have == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Interface $display applies access list "$aclIn" inbound in the '
                'plan, but the device has ${have == null ? 'none' : '"$have"'}.',
            ifaceFix(['ip access-group $aclIn in']),
          );
        }
      }
      final aclOut = typed.aclOut?.trim();
      if (aclOut != null && aclOut.isNotEmpty) {
        final have = block?.aclOut?.trim();
        if (have == null || have.toLowerCase() != aclOut.toLowerCase()) {
          add(
            'interface',
            have == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Interface $display applies access list "$aclOut" outbound in '
                'the plan, but the device has ${have == null ? 'none' : '"$have"'}.',
            ifaceFix(['ip access-group $aclOut out']),
          );
        }
      }

      // NAT side.
      final natSide = typed.natSide?.trim().toLowerCase();
      if (natSide == 'inside' || natSide == 'outside') {
        final have = block?.natSide?.trim().toLowerCase();
        if (have != natSide) {
          add(
            'interface',
            have == null
                ? ConfigDriftSeverity.missing
                : ConfigDriftSeverity.mismatch,
            'Interface $display is ip nat $natSide in the plan, but the '
                'device has ${have == null ? 'no ip nat side' : 'ip nat $have'}.',
            ifaceFix(['ip nat $natSide']),
          );
        }
      }
    }
  }

  static void _compareVlans(
    NetworkIntent plan,
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    final want = plan.vlans.toSet().toList()..sort();
    for (final id in want) {
      if (parsed.vlans.contains(id)) continue;
      add(
        'vlan',
        ConfigDriftSeverity.missing,
        'VLAN $id is in the plan but the device has no "vlan $id" block.',
        'vlan $id\nexit',
      );
    }
    if (plan.vlans.isEmpty) return;
    final extra = parsed.vlans.difference(want.toSet()).toList()..sort();
    for (final id in extra) {
      add(
        'vlan',
        ConfigDriftSeverity.extra,
        'VLAN $id is configured on the device but not listed in the plan.',
        'no vlan $id',
      );
    }
  }

  static void _compareStaticRoutes(
    NetworkIntent plan,
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    final want = <StaticRouteConfig>[];
    for (final inst in plan.routingInstances) {
      if (inst.device.toLowerCase() != device.toLowerCase()) continue;
      if (inst.protocol.trim().toLowerCase() != 'static') continue;
      want.addAll(inst.staticRoutes);
    }

    String routeKey(String prefix, int prefixLength) {
      final ip = NetworkTools.ipToInt(prefix) ?? 0;
      final mask = prefixLength == 0
          ? 0
          : (0xFFFFFFFF << (32 - prefixLength)) & 0xFFFFFFFF;
      return '${ip & mask}/$prefixLength';
    }

    final consumed = <int>{};
    for (final r in want) {
      final key = routeKey(r.prefix, r.prefixLength);
      final mask = NetworkTools.prefixToMask(r.prefixLength);
      final planLine =
          'ip route ${r.prefix} $mask ${r.nextHop}'
          '${r.administrativeDistance == null ? '' : ' ${r.administrativeDistance}'}';
      var matched = false;
      for (var i = 0; i < parsed.routes.length; i++) {
        final p = parsed.routes[i];
        if (routeKey(p.prefix, p.prefixLength) != key) continue;
        matched = true;
        consumed.add(i);
        if (p.nextHop == r.nextHop) continue;
        add(
          'static-route',
          ConfigDriftSeverity.mismatch,
          'Static route ${r.prefix}/${r.prefixLength} goes via '
              '${p.nextHop} on the device but via ${r.nextHop} in the plan.',
          'no ip route ${p.prefix} ${NetworkTools.prefixToMask(p.prefixLength)} '
              '${p.nextHop}\n$planLine',
        );
        break;
      }
      if (!matched) {
        add(
          'static-route',
          ConfigDriftSeverity.missing,
          'Static route ${r.prefix}/${r.prefixLength} via ${r.nextHop} is in '
              'the plan but not in the device config.',
          planLine,
        );
      }
    }
    for (var i = 0; i < parsed.routes.length; i++) {
      if (consumed.contains(i)) continue;
      final p = parsed.routes[i];
      add(
        'static-route',
        ConfigDriftSeverity.extra,
        'Static route ${p.prefix}/${p.prefixLength} via ${p.nextHop} is on '
            'the device but not in the plan.',
        'no ip route ${p.prefix} ${NetworkTools.prefixToMask(p.prefixLength)} '
            '${p.nextHop}',
      );
    }
  }

  static void _compareRoutingProtocols(
    NetworkIntent plan,
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    String norm(String s) =>
        s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    String label(String protocol) => switch (protocol) {
      'ospf' => 'OSPF',
      'eigrp' => 'EIGRP',
      'rip' => 'RIP',
      'bgp' => 'BGP',
      _ => protocol.toUpperCase(),
    };

    for (final inst in plan.routingInstances) {
      if (inst.device.toLowerCase() != device.toLowerCase()) continue;
      final protocol = inst.protocol.trim().toLowerCase();
      if (!const {'ospf', 'eigrp', 'rip', 'bgp'}.contains(protocol)) continue;
      final id = protocol == 'ospf'
          ? inst.processId
          : (protocol == 'eigrp' || protocol == 'bgp')
          ? inst.autonomousSystem
          : null;
      final header = 'router $protocol${id == null ? '' : ' $id'}';
      final name = label(protocol);
      final wantNets = inst.networks;
      _ParsedRouter? block;
      for (final b in parsed.routers) {
        if (b.protocol != protocol) continue;
        if (id != null && b.id != id) continue;
        if (id == null && b.id != null) continue;
        block = b;
        break;
      }
      if (block == null) {
        add(
          protocol,
          ConfigDriftSeverity.missing,
          '$name process${id == null ? '' : ' $id'} is in the plan but the '
          'device has no "$header" block.',
          [
            header,
            for (final net in wantNets) ' network $net',
            'exit',
          ].join('\n'),
        );
        continue;
      }
      final haveNets = block.networks.map(norm).toSet();
      final wantNorm = {for (final n in wantNets) norm(n)};
      for (final net in wantNets) {
        if (haveNets.contains(norm(net))) continue;
        add(
          protocol,
          ConfigDriftSeverity.missing,
          '$name network "$net" is in the plan but missing from "$header" on '
              'the device.',
          '$header\n network $net\nexit',
        );
      }
      for (final net in block.networks) {
        if (wantNorm.contains(norm(net))) continue;
        add(
          protocol,
          ConfigDriftSeverity.extra,
          '$name network "$net" is configured on the device but not in the '
              'plan.',
          '$header\n no network $net\nexit',
        );
      }
    }
  }

  static void _compareDhcpPools(
    NetworkIntent plan,
    String device,
    _ParsedConfig parsed,
    void Function(
      String area,
      ConfigDriftSeverity severity,
      String message,
      String fix,
    )
    add,
  ) {
    final config = DhcpPoolPlan.configFor(plan, device);
    if (config == null) return;
    final rawPools = config['pools'];
    if (rawPools is! List || rawPools.isEmpty) return;

    final node = plan.nodes
        .where((n) => n.name.toLowerCase() == device.toLowerCase())
        .firstOrNull;
    final explicit = Map<String, dynamic>.from(
      (node?.serviceRules['dhcp'] as Map?) ?? const {},
    );
    final isRouterDhcp =
        node != null &&
        node.type.trim().toLowerCase() == 'router' &&
        !explicit.containsKey('pools');
    final routerPools = isRouterDhcp
        ? DhcpPoolPlan.routerPools(plan, device)
        : const <RouterDhcpPool>[];
    final routerPoolByName = {
      for (final p in routerPools) p.name.toLowerCase(): p,
    };

    final wanted = <String, _ExpectedPool>{};
    for (final raw in rawPools) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final name = (m['poolName'] ?? m['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final gatewayRaw = (m['gateway'] ?? '').toString().trim();
      final gateway = _usableIp(gatewayRaw);
      final dns = _usableIp((m['dnsServer'] ?? '').toString().trim());
      final start = _usableIp((m['startIp'] ?? '').toString().trim());
      final maskRaw = (m['mask'] ?? '255.255.255.0').toString().trim();
      final prefix = _ParsedConfig._prefixFromMask(maskRaw);
      String? network;
      if (prefix != null) {
        final base = gateway ?? start;
        final ip = base == null ? null : NetworkTools.ipToInt(base);
        if (ip != null) {
          final maskInt = prefix == 0
              ? 0
              : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
          network = NetworkTools.intToIp(ip & maskInt);
        }
      }
      wanted[name.toLowerCase()] = _ExpectedPool(
        name: name,
        gateway: gateway,
        dns: dns,
        network: network,
        prefixLength: prefix,
      );
    }
    if (wanted.isEmpty) return;

    final consumed = <String>{};
    final missingPoolKeys = <String>{};
    for (final entry in wanted.entries) {
      final w = entry.value;
      final p = parsed.pools[entry.key];
      final wantMask = NetworkTools.prefixToMask(w.prefixLength ?? 24);
      if (p == null) {
        final block = StringBuffer();
        final rp = routerPoolByName[entry.key];
        if (rp != null) block.writeln(rp.exclusionLine());
        block.write('ip dhcp pool ${w.name}');
        if (w.network != null) {
          block.write('\n network ${w.network} $wantMask');
        }
        if (w.gateway != null) {
          block.write('\n default-router ${w.gateway}');
        }
        if (w.dns != null) block.write('\n dns-server ${w.dns}');
        block.write('\nexit');
        missingPoolKeys.add(entry.key);
        add(
          'dhcp-pool',
          ConfigDriftSeverity.missing,
          'DHCP pool "${w.name}" is in the plan but the device has no '
              '"ip dhcp pool ${w.name}" block.',
          block.toString(),
        );
        continue;
      }
      consumed.add(entry.key);
      final header = 'ip dhcp pool ${p.name}';

      if (w.network != null && w.prefixLength != null) {
        final want = '${w.network} $wantMask';
        if (p.network == null || p.prefixLength == null) {
          add(
            'dhcp-pool',
            ConfigDriftSeverity.missing,
            'DHCP pool "${w.name}" should have network $want from the plan, '
                'but the device pool has no network line.',
            '$header\n network $want\nexit',
          );
        } else if (p.network != w.network || p.prefixLength != w.prefixLength) {
          final haveMask = NetworkTools.prefixToMask(p.prefixLength!);
          add(
            'dhcp-pool',
            ConfigDriftSeverity.mismatch,
            'DHCP pool "${w.name}" uses network ${p.network} $haveMask on '
                'the device, but the plan says $want.',
            '$header\n network $want\nexit',
          );
        }
      }

      if (w.gateway != null) {
        final have = p.defaultRouters;
        if (have.isEmpty) {
          add(
            'dhcp-pool',
            ConfigDriftSeverity.missing,
            'DHCP pool "${w.name}" should have default-router ${w.gateway} '
                'from the plan, but the device pool sets no default router.',
            '$header\n default-router ${w.gateway}\nexit',
          );
        } else if (have.length != 1 || have.first != w.gateway) {
          add(
            'dhcp-pool',
            ConfigDriftSeverity.mismatch,
            'DHCP pool "${w.name}" uses default router ${have.join(' ')} on '
                'the device, but the plan says ${w.gateway}.',
            '$header\n default-router ${w.gateway}\nexit',
          );
        }
      }

      if (w.dns != null) {
        final have = p.dnsServers;
        if (have.isEmpty) {
          add(
            'dhcp-pool',
            ConfigDriftSeverity.missing,
            'DHCP pool "${w.name}" should have dns-server ${w.dns} from the '
                'plan, but the device pool sets no DNS server.',
            '$header\n dns-server ${w.dns}\nexit',
          );
        } else if (have.length != 1 || have.first != w.dns) {
          add(
            'dhcp-pool',
            ConfigDriftSeverity.mismatch,
            'DHCP pool "${w.name}" uses dns-server ${have.join(' ')} on the '
                'device, but the plan says ${w.dns}.',
            '$header\n dns-server ${w.dns}\nexit',
          );
        }
      }
    }

    for (final entry in parsed.pools.entries) {
      if (consumed.contains(entry.key)) continue;
      final p = entry.value;
      add(
        'dhcp-pool',
        ConfigDriftSeverity.extra,
        'DHCP pool "${p.name}" is configured on the device but not in the '
            'plan.',
        'no ip dhcp pool ${p.name}',
      );
    }

    if (routerPools.isNotEmpty) {
      final expected = {for (final p in routerPools) p.excludedFirst: p};
      final onDevice = {for (final e in parsed.exclusions) e.first: e};
      for (final entry in expected.entries) {
        final want = entry.value;
        final have = onDevice[entry.key];
        final wantLabel = want.excludedFirst == want.excludedLast
            ? want.excludedFirst
            : '${want.excludedFirst} - ${want.excludedLast}';
        if (have == null) {
          // The missing-pool fix already carries this line.
          if (missingPoolKeys.contains(want.name.toLowerCase())) continue;
          add(
            'dhcp-pool',
            ConfigDriftSeverity.missing,
            'DHCP excluded range $wantLabel is in the plan but the device '
                'has no "${want.exclusionLine()}" line.',
            want.exclusionLine(),
          );
        } else if (have.last != want.excludedLast) {
          final haveLabel = have.first == have.last
              ? have.first
              : '${have.first} - ${have.last}';
          add(
            'dhcp-pool',
            ConfigDriftSeverity.mismatch,
            'DHCP excluded range is $haveLabel on the device, but the plan '
                'says $wantLabel.',
            '${have.exclusionLine(negate: true)}\n${want.exclusionLine()}',
          );
        }
      }
      for (final e in parsed.exclusions) {
        if (expected.containsKey(e.first)) continue;
        final label = e.first == e.last ? e.first : '${e.first} - ${e.last}';
        add(
          'dhcp-pool',
          ConfigDriftSeverity.extra,
          'DHCP excluded range $label is configured on the device but not in '
              'the plan.',
          e.exclusionLine(negate: true),
        );
      }
    }
  }

  static String? _usableIp(String value) {
    final ip = NetworkTools.ipToInt(value);
    if (ip == null || ip == 0) return null;
    return value;
  }
}

/// Expected view of one interface gathered from the plan.
class _ExpectedIface {
  final String iface;
  String? ip;
  int? prefix;
  InterfaceConfig? typed;

  _ExpectedIface({required this.iface});
}

/// Expected view of one DHCP pool gathered from the plan.
class _ExpectedPool {
  final String name;
  final String? gateway;
  final String? dns;
  final String? network;
  final int? prefixLength;

  const _ExpectedPool({
    required this.name,
    required this.gateway,
    required this.dns,
    required this.network,
    required this.prefixLength,
  });
}

/// One parsed top-level `ip dhcp excluded-address` line.
class _ParsedExclusion {
  final String first;
  final String last;

  const _ParsedExclusion(this.first, this.last);

  String exclusionLine({bool negate = false}) =>
      dhcpExclusionLine(first, last, negate: negate);
}

/// One parsed `ip dhcp pool` block from the pasted config.
class _ParsedPool {
  final String name;
  String? network;
  int? prefixLength;
  List<String> defaultRouters = [];
  List<String> dnsServers = [];

  _ParsedPool(this.name);
}

/// One parsed pasted interface block.
class _ParsedInterface {
  final String name;
  String? ip;
  int? prefix;
  bool shutdown = false;
  String? mode;
  int? accessVlan;
  int? nativeVlan;
  List<int>? allowedVlans;
  String? aclIn;
  String? aclOut;
  String? natSide;

  _ParsedInterface(this.name);
}

class _ParsedRoute {
  final String prefix;
  final int prefixLength;
  final String nextHop;

  const _ParsedRoute({
    required this.prefix,
    required this.prefixLength,
    required this.nextHop,
  });
}

class _ParsedRouter {
  final String protocol;
  final int? id;
  final List<String> networks = [];

  _ParsedRouter(this.protocol, this.id);
}

class _ParsedConfig {
  String? hostname;
  final Map<String, _ParsedInterface> interfaces = {};
  final Set<int> vlans = {};
  final List<_ParsedRoute> routes = [];
  final List<_ParsedRouter> routers = [];
  final Map<String, _ParsedPool> pools = {};
  final List<_ParsedExclusion> exclusions = [];
  List<_ParsedInterface> _currentIfaces = const [];
  _ParsedRouter? _currentRouter;
  _ParsedPool? _currentPool;

  static _ParsedConfig parse(String text) {
    final out = _ParsedConfig();
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == '!' || trimmed == 'end') continue;
      final indented = raw.startsWith(' ') || raw.startsWith('\t');
      if (indented) {
        out._parseIndented(raw.trim(), trimmed);
      } else {
        out._parseTop(trimmed);
      }
    }
    return out;
  }

  static int? _prefixFromMask(String mask) {
    final v = NetworkTools.ipToInt(mask);
    if (v == null) return null;
    if (v == 0) return 0;
    var count = 0;
    for (var i = 31; i >= 0; i--) {
      if ((v >> i) & 1 == 1) {
        count++;
      } else {
        break;
      }
    }
    // A non-contiguous mask is not a prefix.
    final expected = count == 0 ? 0 : (0xFFFFFFFF << (32 - count)) & 0xFFFFFFFF;
    return expected == v ? count : null;
  }

  void _parseTop(String line) {
    final lower = line.toLowerCase();
    _currentIfaces = const [];
    _currentRouter = null;
    _currentPool = null;
    // Prompt echoes and headers can appear in a chat paste.
    if (lower.startsWith('building configuration') ||
        lower.startsWith('current configuration') ||
        RegExp(r'^[\w.@-]+[#>]').hasMatch(line)) {
      return;
    }
    final words = line.split(RegExp(r'\s+'));
    if (lower.startsWith('hostname ') && words.length >= 2) {
      hostname = words[1];
      return;
    }
    if (lower.startsWith('interface range ')) {
      final spec = line.substring('interface range '.length).trim();
      final members = <_ParsedInterface>[];
      for (final name in _expandInterfaceRange(spec)) {
        final key = NetworkIntent.ifaceKey(name);
        members.add(interfaces.putIfAbsent(key, () => _ParsedInterface(name)));
      }
      _currentIfaces = members;
      return;
    }
    if (lower.startsWith('interface ') && words.length >= 2) {
      final name = line.substring(line.indexOf(' ') + 1).trim();
      final key = NetworkIntent.ifaceKey(name);
      _currentIfaces = [
        interfaces.putIfAbsent(key, () => _ParsedInterface(name)),
      ];
      return;
    }
    if (lower.startsWith('router ')) {
      final protocol = words[1].toLowerCase();
      final id = words.length > 2 ? int.tryParse(words[2]) : null;
      _currentRouter = _ParsedRouter(protocol, id);
      routers.add(_currentRouter!);
      return;
    }
    if (lower.startsWith('ip dhcp excluded-address ')) {
      final parts = words.sublist(3);
      if (parts.isNotEmpty && NetworkTools.ipToInt(parts[0]) != null) {
        final second =
            parts.length >= 2 && NetworkTools.ipToInt(parts[1]) != null
            ? parts[1]
            : parts[0];
        exclusions.add(_ParsedExclusion(parts[0], second));
      }
      return;
    }
    if (lower.startsWith('ip dhcp pool ')) {
      final name = line.substring('ip dhcp pool '.length).trim();
      if (name.isNotEmpty) {
        final key = name.toLowerCase();
        _currentPool = pools.putIfAbsent(key, () => _ParsedPool(name));
      }
      return;
    }
    if (words.length >= 2 &&
        words[0].toLowerCase() == 'vlan' &&
        int.tryParse(words[1]) != null) {
      vlans.add(int.parse(words[1]));
      return;
    }
    if (lower.startsWith('ip route ')) {
      final rest = words.sublist(2);
      String? prefix;
      int? prefixLength;
      int nextAt;
      if (rest.isNotEmpty && rest[0].contains('/')) {
        final parts = rest[0].split('/');
        prefix = parts[0];
        prefixLength = parts.length > 1 ? int.tryParse(parts[1]) : null;
        nextAt = 1;
      } else if (rest.length >= 3) {
        prefix = rest[0];
        prefixLength = _prefixFromMask(rest[1]);
        nextAt = 2;
      } else {
        return;
      }
      if (prefixLength == null || nextAt >= rest.length) {
        return;
      }
      routes.add(
        _ParsedRoute(
          prefix: prefix,
          prefixLength: prefixLength,
          nextHop: rest[nextAt],
        ),
      );
    }
  }

  void _parseIndented(String raw, String line) {
    final lower = line.toLowerCase();
    final words = line.split(RegExp(r'\s+'));
    if (_currentIfaces.isNotEmpty) {
      for (final iface in _currentIfaces) {
        if (lower.startsWith('ip address ')) {
          if (words.length >= 4 &&
              words[2].toLowerCase() != 'dhcp' &&
              (words.length < 5 || words[4].toLowerCase() != 'secondary')) {
            final prefix = _prefixFromMask(words[3]);
            if (prefix != null && NetworkTools.ipToInt(words[2]) != null) {
              iface.ip = words[2];
              iface.prefix = prefix;
            }
          }
          continue;
        }
        if (lower == 'shutdown') {
          iface.shutdown = true;
          continue;
        }
        if (lower == 'no shutdown') {
          iface.shutdown = false;
          continue;
        }
        if (lower.startsWith('switchport mode ')) {
          iface.mode = words.length >= 3 ? words[2].toLowerCase() : null;
          continue;
        }
        if (lower.startsWith('switchport access vlan ')) {
          iface.accessVlan = int.tryParse(words.last);
          continue;
        }
        if (lower.startsWith('switchport trunk native vlan ')) {
          iface.nativeVlan = int.tryParse(words.last);
          continue;
        }
        if (lower.startsWith('switchport trunk allowed vlan ')) {
          final rest = words.sublist(4);
          if (rest.isEmpty) continue;
          final qualifier = rest.first.toLowerCase();
          final spec = const {'add', 'remove', 'except'}.contains(qualifier)
              ? rest.sublist(1)
              : rest;
          final ids = _parseVlanList(spec.join(','));
          if (ids == null) continue;
          if (qualifier == 'add' && iface.allowedVlans != null) {
            iface.allowedVlans = {...iface.allowedVlans!, ...ids}.toList()
              ..sort();
          } else if (qualifier == 'remove' && iface.allowedVlans != null) {
            iface.allowedVlans = iface.allowedVlans!
                .where((v) => !ids.contains(v))
                .toList();
          } else if (qualifier == 'except' || qualifier == 'all') {
            // `all` and `except` do not describe a finite set we compare.
            iface.allowedVlans = null;
          } else {
            iface.allowedVlans = ids.toList()..sort();
          }
          continue;
        }
        if (lower.startsWith('ip access-group ')) {
          if (words.length >= 4) {
            final acl = words[2];
            final dir = words[3].toLowerCase();
            if (dir == 'in') iface.aclIn = acl;
            if (dir == 'out') iface.aclOut = acl;
          }
          continue;
        }
        if (lower == 'ip nat inside') {
          iface.natSide = 'inside';
          continue;
        }
        if (lower == 'ip nat outside') {
          iface.natSide = 'outside';
          continue;
        }
      }
      return;
    }
    final router = _currentRouter;
    if (router != null && lower.startsWith('network ')) {
      router.networks.add(
        line
            .substring(line.indexOf(' ') + 1)
            .trim()
            .replaceAll(RegExp(r'\s+'), ' '),
      );
      return;
    }
    final pool = _currentPool;
    if (pool != null) {
      if (lower.startsWith('network ') && words.length >= 3) {
        var maskToken = words[2];
        if (words.length >= 4 && words[2].startsWith('/')) {
          // `network 192.168.1.0 /24`
          maskToken = words[2];
        } else if (words.length >= 4) {
          maskToken = words[3];
        }
        int? prefix;
        if (maskToken.startsWith('/')) {
          prefix = int.tryParse(maskToken.substring(1));
        } else {
          prefix = _prefixFromMask(maskToken);
        }
        final ip = NetworkTools.ipToInt(words[1]);
        if (prefix != null && prefix >= 0 && prefix <= 32 && ip != null) {
          final maskInt = prefix == 0
              ? 0
              : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
          pool.network = NetworkTools.intToIp(ip & maskInt);
          pool.prefixLength = prefix;
        }
        return;
      }
      if (lower.startsWith('default-router ')) {
        pool.defaultRouters = [
          for (final w in words.sublist(1))
            if (NetworkTools.ipToInt(w) != null) w,
        ];
        return;
      }
      if (lower.startsWith('dns-server ')) {
        pool.dnsServers = [
          for (final w in words.sublist(1))
            if (NetworkTools.ipToInt(w) != null) w,
        ];
        return;
      }
    }
  }

  /// Expands an `interface range` spec such as `Fa0/1 - 3, Gi0/1-2` or
  /// `FastEthernet0/1 - FastEthernet0/4` into individual interface names.
  static List<String> _expandInterfaceRange(String spec) {
    final out = <String>[];
    final pattern = RegExp(r'^([A-Za-z-]+)\s*(\d+(?:/\d+)*)$');
    for (final part in spec.split(',')) {
      final token = part.trim();
      if (token.isEmpty) continue;
      final dash = token.indexOf('-');
      if (dash < 0) {
        out.add(token);
        continue;
      }
      final left = token.substring(0, dash).trim();
      final right = token.substring(dash + 1).trim();
      final leftMatch = pattern.firstMatch(left);
      if (leftMatch == null) {
        out.add(token);
        continue;
      }
      final type = leftMatch.group(1)!;
      final startParts = leftMatch.group(2)!.split('/');
      final rightMatch = pattern.firstMatch(right);
      List<String> endParts;
      if (rightMatch != null) {
        endParts = rightMatch.group(2)!.split('/');
      } else if (RegExp(r'^\d+$').hasMatch(right)) {
        endParts = [...startParts.sublist(0, startParts.length - 1), right];
      } else {
        out.add(token);
        continue;
      }
      if (startParts.length != endParts.length) {
        out.add(token);
        continue;
      }
      var samePrefix = true;
      for (var i = 0; i < startParts.length - 1; i++) {
        if (startParts[i] != endParts[i]) samePrefix = false;
      }
      final a = int.tryParse(startParts.last);
      final b = int.tryParse(endParts.last);
      if (!samePrefix || a == null || b == null || a > b) {
        out.add(token);
        continue;
      }
      final base = startParts.sublist(0, startParts.length - 1).join('/');
      for (var n = a; n <= b; n++) {
        out.add('$type${base.isEmpty ? '' : '$base/'}$n');
      }
    }
    return out;
  }

  /// Expands `10,20-22` into {10,20,21,22}; null when a token is not a VLAN
  /// id or range.
  static Set<int>? _parseVlanList(String spec) {
    final out = <int>{};
    for (final token in spec.split(',')) {
      final t = token.trim();
      if (t.isEmpty) continue;
      if (t.contains('-')) {
        final parts = t.split('-');
        if (parts.length != 2) return null;
        final a = int.tryParse(parts[0]);
        final b = int.tryParse(parts[1]);
        if (a == null || b == null || a > b) return null;
        for (var v = a; v <= b; v++) {
          out.add(v);
        }
      } else {
        final v = int.tryParse(t);
        if (v == null) return null;
        out.add(v);
      }
    }
    return out;
  }
}
