import '../../models/network_intent.dart';
import '../topology_reasoner.dart';

/// One candidate fix choice inside an interactive Break-Fix lab scenario.
class BreakFixOption {
  final String id;
  final String label;
  final String labelAr;
  final String cliCommand;
  final bool isCorrect;
  final String explanation;
  final String explanationAr;

  const BreakFixOption({
    required this.id,
    required this.label,
    required this.labelAr,
    required this.cliCommand,
    required this.isCorrect,
    required this.explanation,
    required this.explanationAr,
  });
}

/// Interactive Packet-Tracer-style troubleshooting lab scenario modeled in pure Dart.
class BreakFixScenario {
  final String id;
  final String title;
  final String titleAr;
  final String difficulty;
  final String difficultyAr;
  final String symptom;
  final String symptomAr;
  final String hint;
  final String hintAr;
  final String sourceNode;
  final String targetNode;
  final List<String> devices;
  final List<String> quickCommands;
  final List<BreakFixOption> fixOptions;
  final NetworkIntent Function({required bool fixed}) planFactory;
  final ReachabilityVerdict Function({required bool fixed}) traceFactory;
  final String Function(String device, String command, {required bool fixed})
  cliFactory;
  final bool Function(String rawCli) cliMatcher;

  const BreakFixScenario({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.difficulty,
    required this.difficultyAr,
    required this.symptom,
    required this.symptomAr,
    required this.hint,
    required this.hintAr,
    required this.sourceNode,
    required this.targetNode,
    required this.devices,
    required this.quickCommands,
    required this.fixOptions,
    required this.planFactory,
    required this.traceFactory,
    required this.cliFactory,
    required this.cliMatcher,
  });

  static const _subnetScenarioId = 'bf-gateway-mask';
  bool get usesSubnetModel => id == _subnetScenarioId;

  /// Apply only a complete host address instruction, never prose or a snippet.
  NetworkIntent? applySubnetFix(
    String input, {
    String? device,
    NetworkIntent? current,
  }) {
    if (!usesSubnetModel) return null;
    final selected = fixOptions.where((o) => o.id == input.trim()).firstOrNull;
    if (selected == null && (device ?? sourceNode) != sourceNode) return null;
    final match = RegExp(
      r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})(?:/(\d{1,2})|\s+(\d{1,3}(?:\.\d{1,3}){3}))$',
      caseSensitive: false,
    ).firstMatch((selected?.cliCommand ?? input).trim());
    if (match == null) return null;
    final ip = match[1]!;
    if (ip.split('.').any((p) => int.parse(p) > 255)) return null;
    int? prefix = int.tryParse(match[2] ?? '');
    if (prefix == null) {
      final octets = match[3]!.split('.').map(int.parse).toList();
      if (octets.any((n) => n > 255)) return null;
      final bits = octets.map((n) => n.toRadixString(2).padLeft(8, '0')).join();
      if (!RegExp(r'^1*0*$').hasMatch(bits)) return null;
      prefix = bits.split('0').first.length;
    }
    if (prefix > 32) return null;
    final plan = current ?? buildBrokenPlan();
    return plan.copyWith(
      addressing: [
        for (final row in plan.addressing)
          if (row.node == sourceNode && row.iface == 'Fa0')
            InterfaceAddr(
              node: row.node,
              iface: row.iface,
              ipCidr: '$ip/$prefix',
              ip6Cidr: row.ip6Cidr,
            )
          else
            row,
      ],
    );
  }

  String subnetDiagnostic(NetworkIntent plan, String device, String command) {
    final low = command.trim().toLowerCase();
    final address = plan.addressing.where((a) => a.node == device).firstOrNull;
    if (low == 'ipconfig' || low == 'ipconfig /all') {
      if (device != sourceNode || address == null) {
        return 'Not a PC command on this device.';
      }
      final parts = address.ipCidr.split('/');
      final prefix = int.parse(parts.last);
      final mask = 0xffffffff & (0xffffffff << (32 - prefix));
      final dotted = [
        24,
        16,
        8,
        0,
      ].map((shift) => (mask >> shift) & 255).join('.');
      return 'IPv4 Address: ${parts.first}\nSubnet Mask: $dotted\nDefault Gateway: 192.168.30.1';
    }
    if (low == 'show ip interface brief') {
      return address == null
          ? 'No addressed interface.'
          : '${address.iface}  ${address.ipCidr}  up  up';
    }
    final match = RegExp(r'^ping\s+(\S+)$').firstMatch(low);
    if (match != null) {
      final endpoint = plan.addressing
          .where((a) => a.ipCidr.split('/').first == match[1])
          .firstOrNull;
      if (endpoint == null) return 'Destination not present in this lab.';
      final ok =
          device == endpoint.node ||
          TopologyReasoner.explain(
                plan: plan,
                from: device,
                to: endpoint.node,
                target: match[1]!,
              ).reachable ==
              true;
      return ok ? 'Reply from ${match[1]}.' : 'Destination unreachable.';
    }
    return 'Command not modeled in this lab.';
  }

  bool subnetRepaired(NetworkIntent plan) =>
      usesSubnetModel &&
      plan.addressing.any(
        (r) =>
            r.node == sourceNode &&
            r.iface == 'Fa0' &&
            r.ipCidr == '192.168.30.200/24',
      ) &&
      TopologyReasoner.explain(
            plan: plan,
            from: sourceNode,
            to: targetNode,
            target: targetNode,
          ).reachable ==
          true;

  NetworkIntent buildBrokenPlan() => planFactory(fixed: false);

  NetworkIntent buildFixedPlan() => planFactory(fixed: true);

  ReachabilityVerdict evaluateTrace({required bool fixed}) =>
      traceFactory(fixed: fixed);

  String runSimulatedCommand(
    String device,
    String command, {
    required bool fixed,
  }) => cliFactory(device, command, fixed: fixed);

  ({bool passed, String feedback, String feedbackAr, String cliApplied})
  gradeFix(String optionIdOrCli, {String? device, NetworkIntent? current}) {
    if (usesSubnetModel) {
      final updated = applySubnetFix(
        optionIdOrCli,
        device: device,
        current: current,
      );
      final passed = updated != null && subnetRepaired(updated);
      final choice = fixOptions
          .where((o) => o.id == optionIdOrCli.trim())
          .firstOrNull;
      return (
        passed: passed,
        feedback: passed
            ? fixOptions.firstWhere((o) => o.isCorrect).explanation
            : 'PC1 must keep its IP, share the gateway subnet, and reach R1. Apply the address on PC1.',
        feedbackAr: passed
            ? fixOptions.firstWhere((o) => o.isCorrect).explanationAr
            : '\u0644\u0645 \u064a\u062a\u0645 \u0625\u0635\u0644\u0627\u062d \u0627\u0644\u0627\u062a\u0635\u0627\u0644 PC1 - R1.',
        cliApplied: choice?.cliCommand ?? optionIdOrCli.trim(),
      );
    }
    final trimmed = optionIdOrCli.trim();
    if (trimmed.isEmpty) {
      return (
        passed: false,
        feedback: 'Select a remediation option or type a CLI command first.',
        feedbackAr: 'اختر خيار الإصلاح أو اكتب أمر CLI أولاً.',
        cliApplied: '',
      );
    }

    for (final opt in fixOptions) {
      if (opt.id == trimmed) {
        return (
          passed: opt.isCorrect,
          feedback: opt.explanation,
          feedbackAr: opt.explanationAr,
          cliApplied: opt.cliCommand,
        );
      }
    }

    if (cliMatcher(trimmed)) {
      final correctOpt = fixOptions.firstWhere((o) => o.isCorrect);
      return (
        passed: true,
        feedback: correctOpt.explanation,
        feedbackAr: correctOpt.explanationAr,
        cliApplied: trimmed,
      );
    }

    return (
      passed: false,
      feedback:
          'That CLI command does not resolve the root fault. Re-check the trace '
          'failure hop and `show` outputs.',
      feedbackAr:
          'هذا الأمر لا يعالج السبب الجذري للعطل. راجع نقطة توقف المسار ومخرجات `show`.',
      cliApplied: trimmed,
    );
  }
}

/// Collection of 6 bilingual interactive Break-Fix labs covering CCNA/CCNP faults.
class BreakFixScenarios {
  const BreakFixScenarios._();

  static final List<BreakFixScenario> all = [
    _dhcpRelayScenario,
    _trunkAllowedVlanScenario,
    _ospfPassiveInterfaceScenario,
    _invertedAclScenario,
    _missingNatOverloadScenario,
    _wrongSubnetMaskScenario,
    _bgpActiveScenario,
    _lacpMismatchScenario,
    _portSecurityErrDisabledScenario,
    _routerOnAStickDot1qScenario,
    _ipv6RaScenario,
    _dnsSplitScenario,
  ];

  // 1. Missing ip helper-address on branch gateway
  static final BreakFixScenario _dhcpRelayScenario = BreakFixScenario(
    id: 'bf-dhcp-relay',
    title: 'Branch PC gets 169.254.x.x (DHCP Relay)',
    titleAr: 'فشل DHCP في الفرع وظهور 169.254.x.x',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 in the branch LAN receives APIPA 169.254.10.22 instead of a lease from DHCP-SRV (10.0.100.10).',
    symptomAr:
        'يحصل الحاسوب PC1 في شبكة الفرع على عنوان APIPA 169.254.10.22 بدلاً من أخذ عنوان من خادم DHCP-SRV (10.0.100.10).',
    hint:
        'DHCP Discover is a broadcast that stops at R1 unless a helper relays it to the remote server.',
    hintAr:
        'رسالة DHCP Discover بث لا يعبر الراوتر R1 دون أمر ترحيل يشير لعنوان الخادم البعيد.',
    sourceNode: 'PC1',
    targetNode: 'DHCP-SRV',
    devices: const ['PC1', 'SW1', 'R1', 'DHCP-SRV'],
    quickCommands: const [
      'ipconfig',
      'show running-config',
      'show ip interface brief',
      'show ip route',
      'ping 10.0.100.10',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-helper',
        label: 'Configure `ip helper-address 10.0.100.10` on R1 Gi0/0',
        labelAr: 'إضافة `ip helper-address 10.0.100.10` على واجهة R1 Gi0/0',
        cliCommand:
            'interface GigabitEthernet0/0\n ip helper-address 10.0.100.10',
        isCorrect: true,
        explanation:
            'Correct! Adding `ip helper-address 10.0.100.10` on the client-facing R1 gateway interface forwards DHCP broadcasts across the routed subnet to DHCP-SRV.',
        explanationAr:
            'صحيح! إضافة `ip helper-address 10.0.100.10` على واجهة البوابة في R1 يرحّل طلبات DHCP إلى خادم DHCP-SRV.',
      ),
      BreakFixOption(
        id: 'opt-helper-wan',
        label: 'Add `ip helper-address` on R1 WAN Gi0/1 facing DHCP-SRV',
        labelAr: 'إضافة `ip helper-address` على واجهة R1 الخارجية Gi0/1',
        cliCommand:
            'interface GigabitEthernet0/1\n ip helper-address 10.0.100.10',
        isCorrect: false,
        explanation:
            'Not quite — `ip helper-address` must sit on the client-facing LAN interface (Gi0/0) where the broadcast arrives, not the WAN interface.',
        explanationAr:
            'غير دقيق — يجب وضع `ip helper-address` على الواجهة المواجهة للعملاء (Gi0/0) التي يصلها البث.',
      ),
      BreakFixOption(
        id: 'opt-no-shut',
        label: 'Enable R1 Gi0/0 with `no shutdown`',
        labelAr: 'تشغيل منفذ R1 Gi0/0 بأمر `no shutdown`',
        cliCommand: 'interface GigabitEthernet0/0\n no shutdown',
        isCorrect: false,
        explanation:
            'R1 Gi0/0 is already up/up — the link is physical up, but DHCP broadcasts are not relayed.',
        explanationAr:
            'الواجهة Gi0/0 فعالة بالفعل (up/up)، لكن طلبات البث لا تُرحّل.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-DHCP-Relay',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'DHCP-SRV', type: 'server', services: ['dhcp']),
      ],
      links: [
        NetLink(
          a: 'PC1',
          aIf: 'FastEthernet0',
          b: 'SW1',
          bIf: 'FastEthernet0/1',
        ),
        NetLink(
          a: 'SW1',
          aIf: 'GigabitEthernet0/1',
          b: 'R1',
          bIf: 'GigabitEthernet0/0',
        ),
        NetLink(
          a: 'R1',
          aIf: 'GigabitEthernet0/1',
          b: 'DHCP-SRV',
          bIf: 'FastEthernet0',
        ),
      ],
      addressing: [
        InterfaceAddr(
          node: 'PC1',
          iface: 'FastEthernet0',
          ipCidr: '192.168.10.20/24',
        ),
        InterfaceAddr(
          node: 'R1',
          iface: 'GigabitEthernet0/0',
          ipCidr: '192.168.10.1/24',
        ),
        InterfaceAddr(
          node: 'R1',
          iface: 'GigabitEthernet0/1',
          ipCidr: '10.0.100.1/24',
        ),
        InterfaceAddr(
          node: 'DHCP-SRV',
          iface: 'FastEthernet0',
          ipCidr: '10.0.100.10/24',
        ),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'DHCP-SRV',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'SW1', 'R1', 'DHCP-SRV']
          : const ['PC1', 'SW1', 'R1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: true),
              (from: 'R1', to: 'DHCP-SRV', ok: true),
            ]
          : const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'Link',
          detail: 'PC1 -> SW1 L1/L2 access port is up/up.',
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        ReasonStep(
          check: 'Relay',
          detail: fixed
              ? 'R1 Gi0/0 relays DHCP Discover via ip helper-address 10.0.100.10.'
              : 'R1 Gi0/0 drops DHCP Discover broadcast (missing ip helper-address).',
          blocked: !fixed,
          linkFrom: 'SW1',
          linkTo: 'R1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Lease',
            detail: 'DHCP-SRV (10.0.100.10) assigns 192.168.10.20/24 cleanly.',
            linkFrom: 'R1',
            linkTo: 'DHCP-SRV',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'PC1') {
        if (low.contains('ipconfig')) {
          return fixed
              ? 'IPv4 Address. . : 192.168.10.20\nSubnet Mask . . : 255.255.255.0\nDefault Gateway : 192.168.10.1\nDHCP Server . . : 10.0.100.10'
              : 'Autoconfiguration IPv4 Address. . : 169.254.10.22\nSubnet Mask . . : 255.255.0.0\nDefault Gateway . . : (none)';
        }
        return 'Ping ${fixed ? 'to 10.0.100.10 succeeded (4/4)' : 'failed: no valid IP lease'}.';
      }
      if (device == 'R1') {
        if (low.contains('running')) {
          return 'interface GigabitEthernet0/0\n ip address 192.168.10.1 255.255.255.0\n'
              '${fixed ? ' ip helper-address 10.0.100.10\n' : '! (no ip helper-address configured)\n'}'
              'interface GigabitEthernet0/1\n ip address 10.0.100.1 255.255.255.0';
        }
        if (low.contains('brief')) {
          return 'GigabitEthernet0/0  192.168.10.1  YES manual up  up\n'
              'GigabitEthernet0/1  10.0.100.1    YES manual up  up';
        }
        if (low.contains('route')) {
          return 'C 192.168.10.0/24 is directly connected, GigabitEthernet0/0\n'
              'C 10.0.100.0/24 is directly connected, GigabitEthernet0/1';
        }
        return 'ICMP echo to 10.0.100.10: !!!!! (100%)';
      }
      return '$device>$command\nStatus: interface operational (${fixed ? 'DHCP relayed' : 'no relay requests'}).';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('helper-address') &&
          low.contains('10.0.100.10') &&
          (low.contains('gi0/0') || low.contains('gigabitethernet0/0'));
    },
  );

  // 2. Trunk allowed VLAN missing VLAN 20
  static final BreakFixScenario _trunkAllowedVlanScenario = BreakFixScenario(
    id: 'bf-trunk-vlan',
    title: 'Guest VLAN 20 fails across switch trunk',
    titleAr: 'انقطاع اتصال VLAN 20 عبر وصلة الترانك',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC-GUEST1 on SW1 cannot ping PC-GUEST2 on SW2 (both in VLAN 20), while Staff VLAN 10 works fine.',
    symptomAr:
        'لا يستطيع PC-GUEST1 على SW1 الوصول إلى PC-GUEST2 على SW2 في VLAN 20، بينما تعمل VLAN 10 للموظفين بشكل سليم.',
    hint: 'Compare `show interfaces trunk` allowed VLAN lists on SW1 and SW2.',
    hintAr:
        'افحص قائمة الشبكات المسموحة في `show interfaces trunk` على السويتشين.',
    sourceNode: 'PC-GUEST1',
    targetNode: 'PC-GUEST2',
    devices: const ['PC-GUEST1', 'SW1', 'SW2', 'PC-GUEST2'],
    quickCommands: const [
      'show interfaces trunk',
      'show vlan brief',
      'show running-config',
      'ping 192.168.20.12',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-trunk-add20',
        label:
            'Allow VLAN 20 on SW1 Gi0/1 (`switchport trunk allowed vlan add 20`)',
        labelAr:
            'السماح بـ VLAN 20 على ترانك SW1 (`switchport trunk allowed vlan add 20`)',
        cliCommand:
            'interface GigabitEthernet0/1\n switchport trunk allowed vlan add 20',
        isCorrect: true,
        explanation:
            'Correct! SW1 Gi0/1 filtered VLAN 20 because `allowed vlan` only listed 10. Adding 20 permits tagged frames across the trunk.',
        explanationAr:
            'صحيح! منفذ الترانك على SW1 كان يسمح بـ VLAN 10 فقط؛ إضافة 20 تمرر إطارات الضيوف عبر الوصلة.',
      ),
      BreakFixOption(
        id: 'opt-access',
        label: 'Switch SW1 Gi0/1 to `switchport mode access`',
        labelAr: 'تحويل منفذ الترانك إلى `switchport mode access`',
        cliCommand: 'interface GigabitEthernet0/1\n switchport mode access',
        isCorrect: false,
        explanation:
            'Converting an inter-switch trunk to access breaks multi-VLAN tagging for Staff VLAN 10 as well.',
        explanationAr:
            'تحويل الترانك بين السويتشين إلى Access يعطل نقل باقي شبكات VLAN.',
      ),
      BreakFixOption(
        id: 'opt-native',
        label: 'Change `native vlan` on SW1 to 20 only',
        labelAr: 'تغيير Native VLAN على SW1 فقط إلى 20',
        cliCommand:
            'interface GigabitEthernet0/1\n switchport trunk native vlan 20',
        isCorrect: false,
        explanation:
            'Changing native VLAN on one side causes a native VLAN mismatch and does not add VLAN 20 to the allowed list.',
        explanationAr:
            'تغيير Native VLAN من طرف واحد يسبب تعارضاً ولا يضيف VLAN 20 للقائمة المسموحة.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-Trunk-VLAN',
      nodes: [
        NetNode(name: 'PC-GUEST1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'SW2', type: 'switch'),
        NetNode(name: 'PC-GUEST2', type: 'pc'),
      ],
      links: [
        NetLink(a: 'PC-GUEST1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(
          a: 'SW1',
          aIf: 'Gi0/1',
          b: 'SW2',
          bIf: 'Gi0/1',
          cable: 'copper-cross',
        ),
        NetLink(a: 'SW2', aIf: 'Fa0/1', b: 'PC-GUEST2', bIf: 'Fa0'),
      ],
      vlans: [10, 20],
      addressing: [
        InterfaceAddr(
          node: 'PC-GUEST1',
          iface: 'Fa0',
          ipCidr: '192.168.20.11/24',
        ),
        InterfaceAddr(
          node: 'PC-GUEST2',
          iface: 'Fa0',
          ipCidr: '192.168.20.12/24',
        ),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC-GUEST1',
      to: 'PC-GUEST2',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC-GUEST1', 'SW1', 'SW2', 'PC-GUEST2']
          : const ['PC-GUEST1', 'SW1', 'SW2'],
      hopEdges: fixed
          ? const [
              (from: 'PC-GUEST1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'SW2', ok: true),
              (from: 'SW2', to: 'PC-GUEST2', ok: true),
            ]
          : const [
              (from: 'PC-GUEST1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'SW2', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'VLAN Tag',
          detail: 'SW1 Fa0/1 tags frames from PC-GUEST1 into VLAN 20.',
          linkFrom: 'PC-GUEST1',
          linkTo: 'SW1',
        ),
        ReasonStep(
          check: 'Trunk Allowed',
          detail: fixed
              ? 'SW1 Gi0/1 trunk permits VLANs 10,20 toward SW2.'
              : 'SW1 Gi0/1 drops VLAN 20 frame (trunk allowed list is 10 only).',
          blocked: !fixed,
          linkFrom: 'SW1',
          linkTo: 'SW2',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'SW2 delivers VLAN 20 frame to PC-GUEST2 (192.168.20.12).',
            linkFrom: 'SW2',
            linkTo: 'PC-GUEST2',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if ((device == 'SW1' || device == 'SW2') && low.contains('trunk')) {
        final allowed = (device == 'SW1' && !fixed) ? '10' : '10,20';
        return 'Port      Mode         Encapsulation  Status        Native vlan\n'
            'Gi0/1     on           802.1q         trunking      1\n'
            'Port      Vlans allowed on trunk\n'
            'Gi0/1     $allowed';
      }
      if (device == 'SW1' && low.contains('running')) {
        return 'interface GigabitEthernet0/1\n switchport mode trunk\n'
            ' switchport trunk allowed vlan ${fixed ? '10,20' : '10'}';
      }
      if (low.contains('ping')) {
        return fixed
            ? 'Reply from 192.168.20.12: bytes=32 time<1ms TTL=128'
            : 'Request timed out.';
      }
      return '10 Staff active  Fa0/2\n20 Guest active  Fa0/1';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('allowed vlan') && low.contains('20');
    },
  );

  // 3. OSPF passive-interface on transit link
  static final BreakFixScenario
  _ospfPassiveInterfaceScenario = BreakFixScenario(
    id: 'bf-ospf-passive',
    title: 'OSPF neighbor fails across R1–R2 transit link',
    titleAr: 'فشل تجاور OSPF بين الراوترين R1 و R2',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'R1 and R2 can ping each other directly on 10.0.0.0/30, yet `show ip ospf neighbor` is empty and LAN subnets never appear.',
    symptomAr:
        'يستطيع R1 و R2 عمل Ping على الوصلة 10.0.0.0/30، لكن جدول جيران OSPF فارغ ولا تظهر الشبكات البعيدة.',
    hint:
        'Check `show running-config` under `router ospf 1` for interfaces suppressing OSPF Hello packets.',
    hintAr:
        'افحص قسم `router ospf 1` للتحقق من تعطيل رسائل Hello عبر `passive-interface`.',
    sourceNode: 'PC1',
    targetNode: 'PC2',
    devices: const ['PC1', 'R1', 'R2', 'PC2'],
    quickCommands: const [
      'show running-config',
      'show ip ospf neighbor',
      'show ip ospf interface brief',
      'show ip route',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-no-passive',
        label:
            'Remove suppression with `no passive-interface GigabitEthernet0/1` on R1',
        labelAr:
            'تفعيل رسائل Hello بالأمر `no passive-interface GigabitEthernet0/1` على R1',
        cliCommand: 'router ospf 1\n no passive-interface GigabitEthernet0/1',
        isCorrect: true,
        explanation:
            'Correct! `passive-interface GigabitEthernet0/1` silenced OSPF Hellos on the transit link to R2; removing it restores the FULL adjacency and routes.',
        explanationAr:
            'صحيح! أمر `passive-interface` أوقف إرسال Hello على وصلة الترانزيت؛ إزالته تعيد تجاور FULL وتبادل المسارات.',
      ),
      BreakFixOption(
        id: 'opt-area1',
        label: 'Change R1 transit network statement to `area 1`',
        labelAr: 'تغيير شبكة الربط على R1 إلى `area 1`',
        cliCommand: 'router ospf 1\n network 10.0.0.0 0.0.0.3 area 1',
        isCorrect: false,
        explanation:
            'Changing R1 to area 1 while R2 uses area 0 creates an area mismatch and breaks adjacency even further.',
        explanationAr: 'تغيير المنطقة لطرف واحد يُحدث تعارض مناطق بين R1 و R2.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-OSPF-Passive',
      routing: 'ospf',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'R2', type: 'router'),
        NetNode(name: 'PC2', type: 'pc'),
      ],
      links: [
        NetLink(
          a: 'PC1',
          aIf: 'Fa0',
          b: 'R1',
          bIf: 'Gi0/0',
          cable: 'copper-cross',
        ),
        NetLink(
          a: 'R1',
          aIf: 'Gi0/1',
          b: 'R2',
          bIf: 'Gi0/0',
          cable: 'copper-cross',
        ),
        NetLink(
          a: 'R2',
          aIf: 'Gi0/1',
          b: 'PC2',
          bIf: 'Fa0',
          cable: 'copper-cross',
        ),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.1.10/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
        InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '10.0.0.2/30'),
        InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '192.168.2.1/24'),
        InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '192.168.2.10/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'PC2',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'R1', 'R2', 'PC2']
          : const ['PC1', 'R1', 'R2'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'R2', ok: true),
              (from: 'R2', to: 'PC2', ok: true),
            ]
          : const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'R2', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'Gateway',
          detail: 'PC1 reaches default gateway R1 (192.168.1.1).',
          linkFrom: 'PC1',
          linkTo: 'R1',
        ),
        ReasonStep(
          check: 'OSPF Route',
          detail: fixed
              ? 'R1 Gi0/1 forms OSPF FULL neighbor with R2 and learns 192.168.2.0/24.'
              : 'R1 has no route to 192.168.2.0/24 (Gi0/1 marked passive-interface in OSPF).',
          blocked: !fixed,
          linkFrom: 'R1',
          linkTo: 'R2',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'R2 forwards packet to PC2 (192.168.2.10).',
            linkFrom: 'R2',
            linkTo: 'PC2',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'R1' && low.contains('running')) {
        return 'router ospf 1\n network 10.0.0.0 0.0.0.3 area 0\n'
            ' network 192.168.1.0 0.0.0.255 area 0\n'
            '${fixed ? ' passive-interface GigabitEthernet0/0' : ' passive-interface GigabitEthernet0/1'}';
      }
      if (low.contains('neighbor')) {
        return fixed
            ? 'Neighbor ID  Pri  State    Dead Time  Address   Interface\n2.2.2.2      1    FULL/DR  00:00:34   10.0.0.2  Gi0/1'
            : '(no OSPF neighbors formed)';
      }
      if (low.contains('route')) {
        return fixed
            ? 'O 192.168.2.0/24 [110/2] via 10.0.0.2, Gi0/1'
            : 'C 10.0.0.0/30 Gi0/1\nC 192.168.1.0/24 Gi0/0';
      }
      return 'Gi0/1  10.0.0.1/30  Area 0  ${fixed ? 'DR' : 'Passive'}';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('no passive-interface') &&
          (low.contains('gi0/1') || low.contains('gigabitethernet0/1'));
    },
  );

  // 4. Inverted ACL blocking staff traffic
  static final BreakFixScenario _invertedAclScenario = BreakFixScenario(
    id: 'bf-acl-inverted',
    title: 'Extended ACL order blocks Staff -> APP-SRV',
    titleAr: 'ترتيب قاعدة ACL يحجب موظفي الشبكة عن الخادم',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'After applying ACL `SRV-PROTECT` on R1, Staff PC1 (192.168.10.20) cannot reach HTTP/HTTPS on APP-SRV (10.10.10.50).',
    symptomAr:
        'بعد تطبيق قائمة `SRV-PROTECT` على R1 تعذّر وصول الموظف PC1 (192.168.10.20) لخادم APP-SRV (10.10.10.50).',
    hint:
        'ACLs evaluate top-down: inspect sequence 10 vs 20 in `show access-lists`.',
    hintAr:
        'تُقرأ قوائم ACL من الأعلى للأسفل: قارن السطر 10 والسطر 20 في `show access-lists`.',
    sourceNode: 'PC1',
    targetNode: 'APP-SRV',
    devices: const ['PC1', 'R1', 'APP-SRV'],
    quickCommands: const [
      'show access-lists',
      'show running-config',
      'ping 10.10.10.50',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-fix-acl',
        label:
            'Replace broad deny 10 before permit so Staff (192.168.10.0/24) is permitted first',
        labelAr:
            'تصحيح ترتيب ACL بالسماح لـ 192.168.10.0/24 قبل قاعدة الحجب العام',
        cliCommand:
            'ip access-list extended SRV-PROTECT\n no 10\n 5 permit ip 192.168.10.0 0.0.0.255 host 10.10.10.50',
        isCorrect: true,
        explanation:
            'Correct! Because ACL lines are evaluated top-down, permitting `192.168.10.0/24` before broader deny rules unblocks Staff immediately.',
        explanationAr:
            'صحيح! تمرير `permit 192.168.10.0 0.0.0.255` قبل قاعدة المنع العام يُنهي الحجب عن الموظفين.',
      ),
      BreakFixOption(
        id: 'opt-add-tail',
        label:
            'Append `permit ip any any` at sequence 30 without removing line 10',
        labelAr: 'إضافة `permit ip any any` في نهاية القائمة مع بقاء السطر 10',
        cliCommand:
            'ip access-list extended SRV-PROTECT\n 30 permit ip any any',
        isCorrect: false,
        explanation:
            'Traffic from 192.168.10.20 already matches the deny at sequence 10 and never reaches sequence 30.',
        explanationAr:
            'الحزمة تطابق السطر 10 (`deny`) وتتوقف قبل أن تصل للسطر 30.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-ACL-Order',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'APP-SRV', type: 'server', services: ['http']),
      ],
      links: [
        NetLink(
          a: 'PC1',
          aIf: 'Fa0',
          b: 'R1',
          bIf: 'Gi0/0',
          cable: 'copper-cross',
        ),
        NetLink(
          a: 'R1',
          aIf: 'Gi0/1',
          b: 'APP-SRV',
          bIf: 'Fa0',
          cable: 'copper-cross',
        ),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.10.20/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.10.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.10.10.1/24'),
        InterfaceAddr(node: 'APP-SRV', iface: 'Fa0', ipCidr: '10.10.10.50/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'APP-SRV',
      target: 'packet-tracer',
      hopNodes: fixed ? const ['PC1', 'R1', 'APP-SRV'] : const ['PC1', 'R1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'APP-SRV', ok: true),
            ]
          : const [(from: 'PC1', to: 'R1', ok: false)],
      ladder: [
        ReasonStep(
          check: 'ACL Filter',
          detail: fixed
              ? 'R1 ACL SRV-PROTECT permits 192.168.10.0/24 to 10.10.10.50.'
              : 'R1 ACL SRV-PROTECT line 10 (`deny ip any host 10.10.10.50`) drops Staff packet before line 20 permit.',
          blocked: !fixed,
          linkFrom: 'PC1',
          linkTo: 'R1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'APP-SRV (10.10.10.50) responds to Staff PC1.',
            linkFrom: 'R1',
            linkTo: 'APP-SRV',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (low.contains('access-list')) {
        return fixed
            ? 'Extended IP access list SRV-PROTECT\n'
                  '  5 permit ip 192.168.10.0 0.0.0.255 host 10.10.10.50 (4 matches)\n'
                  ' 20 deny ip any host 10.10.10.50'
            : 'Extended IP access list SRV-PROTECT\n'
                  ' 10 deny ip any host 10.10.10.50 (18 matches)\n'
                  ' 20 permit ip 192.168.10.0 0.0.0.255 host 10.10.10.50 (0 matches)';
      }
      if (low.contains('ping')) {
        return fixed
            ? 'Reply from 10.10.10.50: time=1ms'
            : 'Reply from 192.168.10.1: Destination net unreachable (administratively prohibited).';
      }
      return 'interface Gi0/0\n ip access-group SRV-PROTECT in';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('permit') &&
          low.contains('192.168.10.0') &&
          (low.contains('no 10') || low.contains('5 permit'));
    },
  );

  // 5. Missing NAT overload on WAN edge
  static final BreakFixScenario _missingNatOverloadScenario = BreakFixScenario(
    id: 'bf-nat-overload',
    title: 'LAN hosts cannot reach WAN server (missing NAT Overload)',
    titleAr: 'فشل وصول LAN إلى خادم خارجي بسبب نقص NAT Overload',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 reaches R1 Gi0/0 cleanly, and R1 reaches ISP-SRV (203.0.113.10), yet PC1 pings to 203.0.113.10 time out.',
    symptomAr:
        'يصل PC1 إلى R1، ويصل R1 إلى ISP-SRV (203.0.113.10)، لكن وصول PC1 إلى 203.0.113.10 تنتهي مهلته.',
    hint:
        'Private RFC 1918 addresses are unroutable on ISP-SRV without PAT overload.',
    hintAr:
        'العناوين الخاصة لا تُوجَّه في الخادم الخارجي دون ترجمة NAT Overload.',
    sourceNode: 'PC1',
    targetNode: 'ISP-SRV',
    devices: const ['PC1', 'R1', 'ISP-SRV'],
    quickCommands: const [
      'show ip nat translations',
      'show running-config',
      'ping 203.0.113.10',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-nat-pat',
        label:
            'Enable PAT (`ip nat inside source list 10 interface GigabitEthernet0/1 overload`)',
        labelAr:
            'تفعيل PAT (`ip nat inside source list 10 interface GigabitEthernet0/1 overload`)',
        cliCommand:
            'ip nat inside source list 10 interface GigabitEthernet0/1 overload',
        isCorrect: true,
        explanation:
            'Correct! R1 already had `inside`/`outside` interfaces and ACL 10, and adding `overload` translates LAN private sources to the WAN IP.',
        explanationAr:
            'صحيح! إضافة `overload` تترجم عناوين LAN الخاصة إلى عنوان الواجهة الخارجية.',
      ),
      BreakFixOption(
        id: 'opt-wrong-acl',
        label: 'Point NAT only to `ip nat outside` on both interfaces',
        labelAr: 'ضبط كلتا الواجهتين كـ `ip nat outside`',
        cliCommand: 'interface GigabitEthernet0/0\n ip nat outside',
        isCorrect: false,
        explanation:
            'The LAN side must stay `ip nat inside` for inside-to-outside translation.',
        explanationAr:
            'يجب بقاء جهة الشبكة الداخلية مضبوطة كـ `ip nat inside`.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-NAT-Overload',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'ISP-SRV', type: 'server', services: ['http']),
      ],
      links: [
        NetLink(
          a: 'PC1',
          aIf: 'Fa0',
          b: 'R1',
          bIf: 'Gi0/0',
          cable: 'copper-cross',
        ),
        NetLink(
          a: 'R1',
          aIf: 'Gi0/1',
          b: 'ISP-SRV',
          bIf: 'Fa0',
          cable: 'copper-cross',
        ),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.50.10/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.50.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '203.0.113.2/30'),
        InterfaceAddr(node: 'ISP-SRV', iface: 'Fa0', ipCidr: '203.0.113.10/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'ISP-SRV',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'R1', 'ISP-SRV']
          : const ['PC1', 'R1', 'ISP-SRV'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'ISP-SRV', ok: true),
            ]
          : const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'ISP-SRV', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'LAN Hop',
          detail: 'PC1 sends packet to default gateway R1.',
          linkFrom: 'PC1',
          linkTo: 'R1',
        ),
        ReasonStep(
          check: 'NAT Translation',
          detail: fixed
              ? 'R1 PAT translates 192.168.50.10 -> 203.0.113.2 and ISP-SRV replies.'
              : 'R1 forwards untranslated private source 192.168.50.10; ISP-SRV drops return traffic.',
          blocked: !fixed,
          linkFrom: 'R1',
          linkTo: 'ISP-SRV',
        ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (low.contains('nat translations')) {
        return fixed
            ? 'Pro Inside global      Inside local       Outside local      Outside global\n'
                  'icmp 203.0.113.2:1   192.168.50.10:1  203.0.113.10:1     203.0.113.10:1'
            : '(empty translation table)';
      }
      if (low.contains('running')) {
        return 'interface Gi0/0\n ip address 192.168.50.1 255.255.255.0\n ip nat inside\n'
            'interface Gi0/1\n ip address 203.0.113.2 255.255.255.252\n ip nat outside\n'
            'access-list 10 permit 192.168.50.0 0.0.0.255\n'
            '${fixed ? 'ip nat inside source list 10 interface GigabitEthernet0/1 overload' : '! (no ip nat inside source configured)'}';
      }
      return fixed
          ? 'Reply from 203.0.113.10: bytes=32 time=2ms'
          : 'Request timed out.';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('ip nat inside source') && low.contains('overload');
    },
  );

  // 6. Wrong host subnet mask (/25 vs /24) isolating PC1 from gateway .1
  static final BreakFixScenario _wrongSubnetMaskScenario = BreakFixScenario(
    id: 'bf-gateway-mask',
    title: 'Host subnet mask (/25) mismatches gateway (/24)',
    titleAr: 'خطأ قناع الشبكة (/25) يعزل الجهاز عن البوابة (/24)',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 has IP 192.168.30.200 with mask 255.255.255.128 (/25) and gateway 192.168.30.1, and fails every ping off-subnet.',
    symptomAr:
        'يحمل الجهاز PC1 العنوان 192.168.30.200 بقناع 255.255.255.128 (/25) وبوابة 192.168.30.1 ولا يستطيع الوصول خارجياً.',
    hint:
        'Compare whether 192.168.30.1 sits inside `192.168.30.128/25` or needs `/24`.',
    hintAr:
        'تحقق هل تقع البوابة 192.168.30.1 ضمن نطاق `/25` أم تحتاج إلى `/24` (`255.255.255.0`).',
    sourceNode: 'PC1',
    targetNode: 'R1',
    devices: const ['PC1', 'SW1', 'R1'],
    quickCommands: const [
      'ipconfig',
      'show ip interface brief',
      'ping 192.168.30.1',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-fix-mask',
        label: 'Change PC1 subnet mask to 255.255.255.0 (/24)',
        labelAr: 'تعديل قناع الشبكة في PC1 إلى 255.255.255.0 (/24)',
        cliCommand: 'ip address 192.168.30.200 255.255.255.0',
        isCorrect: true,
        explanation:
            'Correct! Under `/25`, `.200` belongs to `192.168.30.128/25` so gateway `.1` was unreachable off-subnet. Changing to `/24` aligns PC1 with R1.',
        explanationAr:
            'صحيح! القناع `/25` وضع `.200` في نطاق `.128/25` بعيداً عن البوابة `.1`؛ ضبطه على `255.255.255.0` يحل المشكلة.',
      ),
      BreakFixOption(
        id: 'opt-gw-wrong',
        label: 'Point PC1 default gateway to 192.168.1.1',
        labelAr: 'تعيين البوابة الافتراضية على 192.168.1.1',
        cliCommand: 'ip default-gateway 192.168.1.1',
        isCorrect: false,
        explanation:
            '192.168.1.1 does not match the router interface 192.168.30.1/24.',
        explanationAr:
            'العنوان 192.168.1.1 لا يطابق واجهة الراوتر 192.168.30.1/24.',
      ),
    ],
    planFactory: ({required fixed}) => NetworkIntent(
      projectName: 'BreakFix-Subnet-Mask',
      nodes: const [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'R1', type: 'router'),
      ],
      links: const [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'SW1', aIf: 'Gi0/1', b: 'R1', bIf: 'Gi0/0'),
      ],
      addressing: [
        InterfaceAddr(
          node: 'PC1',
          iface: 'Fa0',
          ipCidr: fixed ? '192.168.30.200/24' : '192.168.30.200/25',
        ),
        const InterfaceAddr(
          node: 'R1',
          iface: 'Gi0/0',
          ipCidr: '192.168.30.1/24',
        ),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'R1',
      target: 'packet-tracer',
      hopNodes: fixed ? const ['PC1', 'SW1', 'R1'] : const ['PC1', 'SW1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: true),
            ]
          : const [(from: 'PC1', to: 'SW1', ok: false)],
      ladder: [
        ReasonStep(
          check: 'Subnet Mask',
          detail: fixed
              ? 'PC1 (192.168.30.200/24) shares subnet with gateway R1 (192.168.30.1/24).'
              : 'PC1 mask /25 puts .200 in 192.168.30.128/25, leaving gateway .1 unreachable.',
          blocked: !fixed,
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Gateway',
            detail: 'R1 Gi0/0 responds to ARP & ICMP.',
            linkFrom: 'SW1',
            linkTo: 'R1',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'PC1' && low.contains('ipconfig')) {
        return 'IPv4 Address. . : 192.168.30.200\n'
            'Subnet Mask . . : ${fixed ? '255.255.255.0' : '255.255.255.128'}\n'
            'Default Gateway : 192.168.30.1';
      }
      if (low.contains('ping')) {
        return fixed
            ? 'Reply from 192.168.30.1: bytes=32 time<1ms TTL=255'
            : 'PING: transmit failed. General failure (gateway not on local subnet).';
      }
      return 'GigabitEthernet0/0  192.168.30.1/24  up  up';
    },
    cliMatcher: (cli) => cli.contains('255.255.255.0') || cli.contains('/24'),
  );

  // 7. eBGP session stuck in Active (wrong remote-as)
  static final BreakFixScenario _bgpActiveScenario = BreakFixScenario(
    id: 'bf-bgp-active',
    title: 'eBGP peer stuck in Active state',
    titleAr: 'جلسة eBGP عالقة في حالة Active',
    difficulty: 'CCNP',
    difficultyAr: 'CCNP',
    symptom:
        'R1 never establishes eBGP with R2 (203.0.113.2): the peer sits in Active and SRV1 (10.20.30.50) is unreachable from PC1.',
    symptomAr:
        'لا تنجح جلسة eBGP بين R1 و R2 (203.0.113.2): يبقى الجار في حالة Active ولا يصل PC1 إلى الخادم SRV1 (10.20.30.50).',
    hint:
        'Compare the neighbor AS in `show running-config` with the remote peer AS 65002.',
    hintAr:
        'قارن رقم AS للجار في `show running-config` مع الرقم الصحيح 65002 للطرف البعيد.',
    sourceNode: 'PC1',
    targetNode: 'SRV1',
    devices: const ['PC1', 'R1', 'R2', 'SRV1'],
    quickCommands: const [
      'show ip bgp summary',
      'show running-config',
      'show ip route',
      'ping 10.20.30.50',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-bgp-remoteas',
        label:
            'Correct the neighbor AS: `neighbor 203.0.113.2 remote-as 65002`',
        labelAr: 'تصحيح رقم AS للجار: `neighbor 203.0.113.2 remote-as 65002`',
        cliCommand: 'router bgp 65001\n neighbor 203.0.113.2 remote-as 65002',
        isCorrect: true,
        explanation:
            'Correct! R1 was configured with remote-as 65099, so the OPEN was rejected and the session never left Active. Matching the real peer AS 65002 brings it to Established.',
        explanationAr:
            'صحيح! كان الجار مضبوطاً على 65099 فرفض الطرف البعيد رسالة OPEN وبقيت الجلسة Active. مطابقة 65002 تُصلح الجلسة.',
      ),
      BreakFixOption(
        id: 'opt-bgp-multihop',
        label: 'Add `neighbor 203.0.113.2 ebgp-multihop 2`',
        labelAr: 'إضافة `neighbor 203.0.113.2 ebgp-multihop 2`',
        cliCommand: 'router bgp 65001\n neighbor 203.0.113.2 ebgp-multihop 2',
        isCorrect: false,
        explanation:
            'The peers share a directly connected /30, so multihop does not address the AS mismatch.',
        explanationAr:
            'الجاران على وصلة /30 مباشرة، لذا لا علاقة لأمر multihop بمشكلة رقم AS.',
      ),
      BreakFixOption(
        id: 'opt-bgp-updatesource',
        label: 'Set `neighbor 203.0.113.2 update-source Loopback0`',
        labelAr: 'ضبط `neighbor 203.0.113.2 update-source Loopback0`',
        cliCommand:
            'router bgp 65001\n neighbor 203.0.113.2 update-source Loopback0',
        isCorrect: false,
        explanation:
            'Changing the update source would only break the directly connected TCP session further.',
        explanationAr: 'تغيير مصدر الاتصال سيزيد تعطيل جلسة TCP المباشرة.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-BGP-Active',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'R2', type: 'router'),
        NetNode(name: 'SRV1', type: 'server'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'R1', bIf: 'Gi0/0'),
        NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/0'),
        NetLink(a: 'R2', aIf: 'Gi0/1', b: 'SRV1', bIf: 'Fa0'),
      ],
      routing: 'bgp',
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.1.10/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '203.0.113.1/30'),
        InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '203.0.113.2/30'),
        InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.20.30.1/24'),
        InterfaceAddr(node: 'SRV1', iface: 'Fa0', ipCidr: '10.20.30.50/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'SRV1',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'R1', 'R2', 'SRV1']
          : const ['PC1', 'R1', 'R2'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'R2', ok: true),
              (from: 'R2', to: 'SRV1', ok: true),
            ]
          : const [
              (from: 'PC1', to: 'R1', ok: true),
              (from: 'R1', to: 'R2', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'Gateway',
          detail: 'PC1 resolves R1 Gi0/0 (192.168.1.1).',
          linkFrom: 'PC1',
          linkTo: 'R1',
        ),
        ReasonStep(
          check: 'BGP',
          detail: fixed
              ? 'R1 neighbor 203.0.113.2 (remote-as 65002) is Established and advertises 10.20.30.0/24.'
              : 'R1 neighbor 203.0.113.2 is stuck Active: configured remote-as 65099 does not match peer AS 65002.',
          blocked: !fixed,
          linkFrom: 'R1',
          linkTo: 'R2',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'R2 forwards the packet to SRV1 (10.20.30.50).',
            linkFrom: 'R2',
            linkTo: 'SRV1',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'R1' && low.contains('bgp')) {
        return 'BGP router identifier 1.1.1.1, local AS number 65001\n'
            'Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd\n'
            '203.0.113.2     4 ${fixed ? '65002     48      46        3    0    0 00:12:41 12' : '65099      0       0        1    0    0 never    Active'}';
      }
      if (device == 'R1' && low.contains('running')) {
        return 'router bgp 65001\n neighbor 203.0.113.2 remote-as ${fixed ? '65002' : '65099'}';
      }
      if (low.contains('route')) {
        return fixed
            ? 'B 10.20.30.0/24 [20/0] via 203.0.113.2, 00:12:41'
            : 'C 192.168.1.0/24 Gi0/0\nC 203.0.113.0/30 Gi0/1';
      }
      return fixed
          ? 'Reply from 10.20.30.50: bytes=32 time=3ms TTL=253'
          : 'Destination host unreachable (no BGP route to 10.20.30.0/24).';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('remote-as') && low.contains('65002');
    },
  );

  // 8. EtherChannel suspended because both sides are LACP passive
  static final BreakFixScenario _lacpMismatchScenario = BreakFixScenario(
    id: 'bf-lacp-mismatch',
    title: 'EtherChannel Po1(SD) between two passive switches',
    titleAr: 'قناة EtherChannel عالقة Po1(SD) بسبب LACP passive',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 cannot reach PC2 across the SW1-SW2 bundle: `show etherchannel summary` shows Po1(SD) with members Gi0/1(I) and Gi0/2(s).',
    symptomAr:
        'لا يستطيع PC1 الوصول إلى PC2 عبر وصلة SW1-SW2: يظهر `show etherchannel summary` الحزمة Po1(SD) والأعضاء Gi0/1(I) وGi0/2(s).',
    hint:
        'LACP needs at least one side in `active` mode; two `passive` sides never exchange LACPDUs.',
    hintAr:
        'يحتاج LACP إلى طرف واحد على الأقل بوضع `active`؛ طرفان `passive` لا يتبادلان رسائل LACPDU.',
    sourceNode: 'PC1',
    targetNode: 'PC2',
    devices: const ['PC1', 'SW1', 'SW2', 'PC2'],
    quickCommands: const [
      'show etherchannel summary',
      'show running-config',
      'show interfaces trunk',
      'ping 192.168.50.11',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-lacp-active',
        label: 'Set the bundle to `channel-group 1 mode active` on SW1',
        labelAr: 'ضبط الحزمة على `channel-group 1 mode active` في SW1',
        cliCommand:
            'interface range GigabitEthernet0/1-2\n channel-group 1 mode active',
        isCorrect: true,
        explanation:
            'Correct! With SW2 passive and SW1 active, LACP negotiates and Po1 moves to (SU).',
        explanationAr:
            'صحيح! عند جعل SW1 بوضع active والطرف الآخر passive يتفاوض LACP وتعمل Po1 بحالة (SU).',
      ),
      BreakFixOption(
        id: 'opt-lacp-passive',
        label: 'Leave both sides `channel-group 1 mode passive`',
        labelAr: 'إبقاء الطرفين على `channel-group 1 mode passive`',
        cliCommand:
            'interface range GigabitEthernet0/1-2\n channel-group 1 mode passive',
        isCorrect: false,
        explanation:
            'Two passive sides never initiate LACP, so the bundle stays suspended.',
        explanationAr:
            'طرفان passive لا يبدآن تفاوض LACP، لذا تبقى الحزمة معلّقة.',
      ),
      BreakFixOption(
        id: 'opt-po-shut',
        label:
            'Bounce the bundle: `interface Port-channel1` / `shutdown` / `no shutdown`',
        labelAr:
            'إعادة تشغيل الحزمة: `interface Port-channel1` ثم `shutdown` و`no shutdown`',
        cliCommand: 'interface Port-channel1\n shutdown\n no shutdown',
        isCorrect: false,
        explanation:
            'Bouncing the port-channel does not change the LACP mode, so it returns to (SD).',
        explanationAr:
            'إعادة تشغيل الواجهة لا تغيّر وضع LACP، لذا تعود الحزمة إلى (SD).',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-LACP',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'SW2', type: 'switch'),
        NetNode(name: 'PC2', type: 'pc'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'SW1', aIf: 'Gi0/1', b: 'SW2', bIf: 'Gi0/1'),
        NetLink(a: 'SW2', aIf: 'Fa0/1', b: 'PC2', bIf: 'Fa0'),
      ],
      vlans: [50],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.50.10/24'),
        InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '192.168.50.11/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'PC2',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'SW1', 'SW2', 'PC2']
          : const ['PC1', 'SW1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'SW2', ok: true),
              (from: 'SW2', to: 'PC2', ok: true),
            ]
          : const [(from: 'PC1', to: 'SW1', ok: false)],
      ladder: [
        ReasonStep(
          check: 'Access Port',
          detail: 'SW1 Fa0/1 carries VLAN 50 for PC1.',
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        ReasonStep(
          check: 'EtherChannel',
          detail: fixed
              ? 'SW1 negotiates LACP with SW2; Po1 is (SU) and forwards VLAN 50.'
              : 'SW1 Gi0/1-2 are in LACP passive while SW2 is passive too: Po1(SD) suspended.',
          blocked: !fixed,
          linkFrom: 'SW1',
          linkTo: 'SW2',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'SW2 delivers the frame to PC2 (192.168.50.11).',
            linkFrom: 'SW2',
            linkTo: 'PC2',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if ((device == 'SW1' || device == 'SW2') &&
          low.contains('etherchannel')) {
        return 'Number of channel-groups in use: 1\n'
            'Group  Port-channel  Protocol    Ports\n'
            '------+-------------+-----------+-------------------------------\n'
            '1      Po1(${fixed ? 'SU' : 'SD'})         LACP      '
            'Gi0/1(${fixed ? 'P' : 'I'})    Gi0/2(${fixed ? 'P' : 's'})';
      }
      if ((device == 'SW1' || device == 'SW2') && low.contains('running')) {
        return 'interface GigabitEthernet0/1\n channel-group 1 mode '
            '${device == 'SW1' && fixed ? 'active' : 'passive'}';
      }
      return fixed
          ? 'Reply from 192.168.50.11: bytes=32 time<1ms TTL=128'
          : 'Request timed out (Po1 suspended).';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('channel-group') && low.contains('mode active');
    },
  );

  // 9. Port-security violation leaves the access port err-disabled
  static final BreakFixScenario
  _portSecurityErrDisabledScenario = BreakFixScenario(
    id: 'bf-portsec-errdisable',
    title: 'Access port err-disabled after a MAC move',
    titleAr: 'تعطّل منفذ الوصول (err-disabled) بعد انتقال عنوان MAC',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 lost connectivity after its NIC was swapped: SW1 Fa0/1 is err-disabled by port-security (maximum 2 MACs).',
    symptomAr:
        'فقد PC1 الاتصال بعد تبديل كرت الشبكة: منفذ SW1 Fa0/1 في حالة err-disabled بسبب port-security (الحد الأقصى 2 MAC).',
    hint:
        'Raise the secure MAC limit, then recover the port with `shutdown` / `no shutdown`.',
    hintAr:
        'ارفع حد عناوين MAC المسموح ثم أعد تفعيل المنفذ بأمر `shutdown` ثم `no shutdown`.',
    sourceNode: 'PC1',
    targetNode: 'PC2',
    devices: const ['PC1', 'SW1', 'PC2'],
    quickCommands: const [
      'show port-security',
      'show interfaces status err-disabled',
      'show running-config',
      'ping 192.168.60.11',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-ps-raise',
        label:
            'Raise the MAC limit and recover: `switchport port-security maximum 3` + `shutdown` / `no shutdown`',
        labelAr:
            'رفع حد MAC ثم إعادة التفعيل: `switchport port-security maximum 3` مع `shutdown` و`no shutdown`',
        cliCommand:
            'interface FastEthernet0/1\n switchport port-security maximum 3\n shutdown\n no shutdown',
        isCorrect: true,
        explanation:
            'Correct! The second learned MAC exceeded maximum 2 and tripped the violation. Raising the limit and cycling the port recovers it as secure-up.',
        explanationAr:
            'صحيح! تجاوز عنوان MAC الثاني الحد 2 فأطلق المخالفة. رفع الحد وإعادة تشغيل المنفذ يعيده إلى secure-up.',
      ),
      BreakFixOption(
        id: 'opt-ps-off',
        label: 'Remove port-security entirely: `no switchport port-security`',
        labelAr: 'إزالة port-security بالكامل: `no switchport port-security`',
        cliCommand: 'interface FastEthernet0/1\n no switchport port-security',
        isCorrect: false,
        explanation:
            'That removes the control the lab is meant to keep and still leaves the port err-disabled until it is cycled.',
        explanationAr:
            'هذا يلغي الضابط المطلوب في المختبر ويترك المنفذ معطلاً حتى يُعاد تشغيله.',
      ),
      BreakFixOption(
        id: 'opt-clear-mac',
        label: 'Clear the MAC table: `clear mac address-table dynamic`',
        labelAr: 'مسح جدول MAC: `clear mac address-table dynamic`',
        cliCommand: 'clear mac address-table dynamic',
        isCorrect: false,
        explanation:
            'Clearing learned MACs does not clear the violation or re-enable the err-disabled port.',
        explanationAr:
            'مسح العناوين المتعلمة لا يزيل المخالفة ولا يعيد تفعيل المنفذ.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-PortSecurity',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'PC2', type: 'pc'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC2', bIf: 'Fa0'),
      ],
      vlans: [60],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.60.10/24'),
        InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '192.168.60.11/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'PC2',
      target: 'packet-tracer',
      hopNodes: fixed ? const ['PC1', 'SW1', 'PC2'] : const ['PC1', 'SW1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'PC2', ok: true),
            ]
          : const [(from: 'PC1', to: 'SW1', ok: false)],
      ladder: [
        ReasonStep(
          check: 'Access Port',
          detail: fixed
              ? 'SW1 Fa0/1 is secure-up with 2 authorized MACs (limit 3).'
              : 'SW1 Fa0/1 is err-disabled after PSECURE_VIOLATION (2 MAC limit exceeded).',
          blocked: !fixed,
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'SW1 forwards to PC2 in VLAN 60 (192.168.60.11).',
            linkFrom: 'SW1',
            linkTo: 'PC2',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device != 'SW1') {
        return fixed
            ? 'Reply from 192.168.60.11: bytes=32 time<1ms TTL=128'
            : 'Destination host unreachable.';
      }
      if (low.contains('err-disabled') || low.contains('port-security')) {
        return fixed
            ? 'Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action\n'
                  'Fa0/1                  3            2                  0         Shutdown'
            : 'Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action\n'
                  'Fa0/1                  2            2                  1         Shutdown\n'
                  '%PORT_SECURITY-2-PSECURE_VIOLATION: Security violation occurred on Fa0/1';
      }
      if (low.contains('running')) {
        return 'interface FastEthernet0/1\n switchport mode access\n switchport port-security\n'
            ' switchport port-security maximum ${fixed ? '3' : '2'}\n switchport port-security violation shutdown';
      }
      return 'Fa0/1  ${fixed ? 'connected  1  full  100  secure-up' : 'err-disabled 1  auto  auto  secure-shutdown'}';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('port-security maximum') &&
          low.contains('shutdown') &&
          low.contains('no shutdown');
    },
  );

  // 10. Router-on-a-Stick subinterface tagged with the wrong VLAN
  static final BreakFixScenario _routerOnAStickDot1qScenario = BreakFixScenario(
    id: 'bf-roas-dot1q',
    title: 'Router-on-a-Stick subinterface on the wrong 802.1Q VLAN',
    titleAr: 'واجهة Router-on-a-Stick موسومة بـ VLAN خاطئة',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'VLAN 20 guests cannot reach their gateway: R1 Gi0/0.20 is configured with `encapsulation dot1Q 10`.',
    symptomAr:
        'لا تصل شبكة الضيوف VLAN 20 إلى بوابتها: الواجهة R1 Gi0/0.20 مضبوطة على `encapsulation dot1Q 10`.',
    hint:
        'The subinterface tag must equal the VLAN the switch tags onto the trunk.',
    hintAr: 'يجب أن يطابق وسم الواجهة الفرعية رقم VLAN الموسوم على الترانك.',
    sourceNode: 'PC2',
    targetNode: 'PC1',
    devices: const ['PC1', 'PC2', 'SW1', 'R1'],
    quickCommands: const [
      'show running-config',
      'show ip interface brief',
      'show interfaces trunk',
      'ping 192.168.10.10',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-dot1q-20',
        label: 'Retag the subinterface: `encapsulation dot1Q 20` on Gi0/0.20',
        labelAr: 'تصحيح الوسم: `encapsulation dot1Q 20` على الواجهة Gi0/0.20',
        cliCommand:
            'interface GigabitEthernet0/0.20\n encapsulation dot1Q 20\n ip address 192.168.20.1 255.255.255.0',
        isCorrect: true,
        explanation:
            'Correct! Tagging Gi0/0.20 with VLAN 20 makes R1 decapsulate the guest frames instead of treating them as VLAN 10.',
        explanationAr:
            'صحيح! وسم الواجهة بـ VLAN 20 يجعل الراوتر يفك تغليف إطارات الضيوف بدل معاملتها كـ VLAN 10.',
      ),
      BreakFixOption(
        id: 'opt-dot1q-10',
        label: 'Keep `encapsulation dot1Q 10` and add an IP alias',
        labelAr: 'إبقاء `encapsulation dot1Q 10` وإضافة عنوان ثانوي',
        cliCommand:
            'interface GigabitEthernet0/0.20\n encapsulation dot1Q 10\n ip address 192.168.20.1 255.255.255.0 secondary',
        isCorrect: false,
        explanation:
            'The encapsulation tag still matches VLAN 10, so VLAN 20 frames never reach this subinterface.',
        explanationAr:
            'الوسم ما زال VLAN 10، لذا لا تصل إطارات VLAN 20 إلى هذه الواجهة.',
      ),
      BreakFixOption(
        id: 'opt-dot1q-native',
        label: 'Make VLAN 20 the native VLAN on Gi0/0.20',
        labelAr: 'جعل VLAN 20 هو Native على الواجهة Gi0/0.20',
        cliCommand:
            'interface GigabitEthernet0/0.20\n encapsulation dot1Q 20 native',
        isCorrect: false,
        explanation:
            'Native encapsulation expects untagged frames, but SW1 tags VLAN 20 on the trunk.',
        explanationAr:
            'تغليف native يتوقع إطارات غير موسومة، بينما SW1 يوسم VLAN 20 على الترانك.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-ROAS',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'PC2', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'R1', type: 'router'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'PC2', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/2'),
        NetLink(a: 'SW1', aIf: 'Gi0/1', b: 'R1', bIf: 'Gi0/0'),
      ],
      vlans: [10, 20],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.10.10/24'),
        InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '192.168.20.10/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0.10', ipCidr: '192.168.10.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0.20', ipCidr: '192.168.20.1/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC2',
      to: 'PC1',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC2', 'SW1', 'R1', 'PC1']
          : const ['PC2', 'SW1', 'R1'],
      hopEdges: fixed
          ? const [
              (from: 'PC2', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: true),
              (from: 'R1', to: 'PC1', ok: true),
            ]
          : const [
              (from: 'PC2', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'Access VLAN',
          detail: 'SW1 Fa0/2 assigns PC2 to VLAN 20.',
          linkFrom: 'PC2',
          linkTo: 'SW1',
        ),
        ReasonStep(
          check: '802.1Q Tag',
          detail: fixed
              ? 'R1 Gi0/0.20 decapsulates dot1Q 20 and owns 192.168.20.1/24.'
              : 'R1 Gi0/0.20 is tagged dot1Q 10, so VLAN 20 frames are dropped/misrouted.',
          blocked: !fixed,
          linkFrom: 'SW1',
          linkTo: 'R1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'R1 routes to VLAN 10 and reaches PC1 (192.168.10.10).',
            linkFrom: 'R1',
            linkTo: 'PC1',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'R1' && low.contains('running')) {
        return 'interface GigabitEthernet0/0.10\n encapsulation dot1Q 10\n'
            ' ip address 192.168.10.1 255.255.255.0\n'
            'interface GigabitEthernet0/0.20\n encapsulation dot1Q '
            '${fixed ? '20' : '10'}\n ip address 192.168.20.1 255.255.255.0';
      }
      if (device == 'R1' && low.contains('brief')) {
        return 'Gi0/0.10  192.168.10.1  YES manual up  up\n'
            'Gi0/0.20  192.168.20.1  YES manual up  up';
      }
      if (device == 'SW1' && low.contains('trunk')) {
        return 'Port   Mode  Encapsulation  Status     Native vlan\n'
            'Gi0/1  on    802.1q         trunking   1\n'
            'Port   Vlans allowed on trunk\nGi0/1  10,20';
      }
      return fixed
          ? 'Reply from 192.168.10.10: bytes=32 time=2ms TTL=127'
          : 'Request timed out (VLAN 20 gateway does not answer).';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('dot1q 20') && !low.contains('native');
    },
  );

  // 11. IPv6 SLAAC clients get link-local only (no ipv6 unicast-routing)
  static final BreakFixScenario _ipv6RaScenario = BreakFixScenario(
    id: 'bf-ipv6-ra',
    title: 'IPv6 clients get link-local only (no Router Advertisements)',
    titleAr: 'عملاء IPv6 يحصلون على link-local فقط (لا إعلانات راوتر)',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 and PC2 show only fe80:: addresses after SLAAC: R1 has no `ipv6 unicast-routing`, so no Router Advertisements are sent.',
    symptomAr:
        'يعرض PC1 وPC2 عناوين fe80:: فقط بعد SLAAC: الراوتر R1 يفتقد `ipv6 unicast-routing` فلا تُرسل إعلانات راوتر.',
    hint:
        'A router only sources Router Advertisements when IPv6 unicast routing is enabled globally.',
    hintAr: 'لا يرسل الراوتر إعلانات RA إلا عند تفعيل التوجيه IPv6 عالمياً.',
    sourceNode: 'PC1',
    targetNode: 'PC2',
    devices: const ['PC1', 'PC2', 'SW1', 'R1'],
    quickCommands: const [
      'ipconfig',
      'show ipv6 interface brief',
      'show running-config',
      'ping 2001:db8:10::20',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-ipv6-routing',
        label: 'Enable `ipv6 unicast-routing` globally on R1',
        labelAr: 'تفعيل `ipv6 unicast-routing` عالمياً على R1',
        cliCommand: 'ipv6 unicast-routing',
        isCorrect: true,
        explanation:
            'Correct! `ipv6 unicast-routing` makes R1 send RAs, so PC1/PC2 build global addresses from the advertised prefix.',
        explanationAr:
            'صحيح! تفعيل `ipv6 unicast-routing` يجعل R1 يرسل RA فتبني الأجهزة عناوين عالمية من البادئة المعلنة.',
      ),
      BreakFixOption(
        id: 'opt-autoconfig',
        label: 'Add `ipv6 address autoconfig` on R1 Gi0/0',
        labelAr: 'إضافة `ipv6 address autoconfig` على واجهة R1 Gi0/0',
        cliCommand: 'interface GigabitEthernet0/0\n ipv6 address autoconfig',
        isCorrect: false,
        explanation:
            'That makes the router a SLAAC client; it does not make it advertise a prefix.',
        explanationAr: 'هذا يجعل الراوتر عميلاً لـ SLAAC ولا يجعله يعلن بادئة.',
      ),
      BreakFixOption(
        id: 'opt-suppress-ra',
        label: 'Add `ipv6 nd suppress-ra` on R1 Gi0/0',
        labelAr: 'إضافة `ipv6 nd suppress-ra` على واجهة R1 Gi0/0',
        cliCommand: 'interface GigabitEthernet0/0\n ipv6 nd suppress-ra',
        isCorrect: false,
        explanation:
            'Suppressing RAs is the opposite of the fix - it guarantees clients stay link-local.',
        explanationAr:
            'كتم إعلانات RA هو عكس الحل ويضمن بقاء العملاء على link-local.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-IPv6-RA',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'PC2', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'R1', type: 'router'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'PC2', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/2'),
        NetLink(a: 'SW1', aIf: 'Gi0/1', b: 'R1', bIf: 'Gi0/0'),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '2001:db8:10::10/64'),
        InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '2001:db8:10::20/64'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '2001:db8:10::1/64'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'PC2',
      target: 'packet-tracer',
      hopNodes: fixed ? const ['PC1', 'SW1', 'PC2'] : const ['PC1', 'SW1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'PC2', ok: true),
            ]
          : const [(from: 'PC1', to: 'SW1', ok: false)],
      ladder: [
        ReasonStep(
          check: 'IPv6 Address',
          detail: fixed
              ? 'PC1 forms 2001:db8:10::10/64 from the RA and defaults to R1.'
              : 'PC1 has only fe80:: because R1 advertises no prefix (ipv6 unicast-routing is off).',
          blocked: !fixed,
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Delivery',
            detail: 'PC1 reaches PC2 at 2001:db8:10::20 on the same /64.',
            linkFrom: 'SW1',
            linkTo: 'PC2',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'PC1' && low.contains('ipconfig')) {
        return fixed
            ? 'IPv6 Address. . . . . : 2001:db8:10::10(Preferred)\n'
                  'Default Gateway . . : fe80::1'
            : 'IPv6 Address. . . . . : fe80::20c:29ff:fe11:2233%4\n'
                  'Default Gateway . . : (none)';
      }
      if (device == 'R1' && low.contains('running')) {
        return '${fixed ? 'ipv6 unicast-routing\n' : '! ipv6 unicast-routing is not configured\n'}'
            'interface GigabitEthernet0/0\n ipv6 address 2001:db8:10::1/64\n ipv6 nd ra-interval 30';
      }
      if (device == 'R1' && low.contains('ipv6')) {
        return 'GigabitEthernet0/0 [up/up]\n 2001:db8:10::1/64 ${fixed ? 'advertised via RA' : 'RA suppressed (routing disabled)'}';
      }
      return fixed
          ? 'Reply from 2001:db8:10::20: time<1ms'
          : 'PING: transmit failed (no global IPv6 address).';
    },
    cliMatcher: (cli) => cli.toLowerCase().contains('ipv6 unicast-routing'),
  );

  // 12. IP works, names do not: DHCP pool has no dns-server
  static final BreakFixScenario _dnsSplitScenario = BreakFixScenario(
    id: 'bf-dns-split',
    title: 'Ping by IP works but nslookup fails (missing DNS option)',
    titleAr: 'النجاح بـ ping بالعنوان وفشل nslookup (خيار DNS مفقود)',
    difficulty: 'CCNA',
    difficultyAr: 'CCNA',
    symptom:
        'PC1 can ping 8.8.8.8 but every nslookup fails: the DHCP pool hands out no DNS server.',
    symptomAr:
        'يستطيع PC1 عمل ping إلى 8.8.8.8 لكن كل استعلامات nslookup تفشل: تجمّع DHCP لا يوزّع خادم DNS.',
    hint:
        'Check `ipconfig /all` for an empty DNS Server list, then the DHCP pool options.',
    hintAr:
        'تحقق من قائمة DNS الفارغة في `ipconfig /all` ثم من خيارات تجمّع DHCP.',
    sourceNode: 'PC1',
    targetNode: 'DNS-SRV',
    devices: const ['PC1', 'SW1', 'R1', 'DNS-SRV'],
    quickCommands: const [
      'ipconfig /all',
      'nslookup intranet.example',
      'show running-config',
      'ping 8.8.8.8',
    ],
    fixOptions: const [
      BreakFixOption(
        id: 'opt-dns-server',
        label: 'Add `dns-server 8.8.8.8` to the DHCP pool on R1',
        labelAr: 'إضافة `dns-server 8.8.8.8` إلى تجمّع DHCP على R1',
        cliCommand:
            'ip dhcp pool LAN\n network 192.168.70.0 255.255.255.0\n dns-server 8.8.8.8',
        isCorrect: true,
        explanation:
            'Correct! The pool was handing out an address and gateway only; adding `dns-server` gives clients a resolver.',
        explanationAr:
            'صحيح! كان التجمّع يوزّع العنوان والبوابة فقط؛ إضافة `dns-server` تمنح العملاء خادم أسماء.',
      ),
      BreakFixOption(
        id: 'opt-name-server',
        label: 'Configure `ip name-server 8.8.8.8` on R1 only',
        labelAr: 'ضبط `ip name-server 8.8.8.8` على الراوتر فقط',
        cliCommand: 'ip name-server 8.8.8.8',
        isCorrect: false,
        explanation:
            '`ip name-server` only lets the router resolve names; DHCP clients still receive no DNS option.',
        explanationAr:
            '`ip name-server` يخدم الراوتر نفسه فقط، ولا يوزّع خادم DNS على العملاء.',
      ),
      BreakFixOption(
        id: 'opt-default-route',
        label: 'Add a default route to 8.8.8.8',
        labelAr: 'إضافة مسار افتراضي نحو 8.8.8.8',
        cliCommand: 'ip route 0.0.0.0 0.0.0.0 8.8.8.8',
        isCorrect: false,
        explanation:
            'Routing already works (the 8.8.8.8 ping succeeds); the fault is the missing DNS option.',
        explanationAr:
            'التوجيه يعمل بالفعل (ping إلى 8.8.8.8 ينجح)؛ العطل هو خيار DNS المفقود.',
      ),
    ],
    planFactory: ({required fixed}) => const NetworkIntent(
      projectName: 'BreakFix-DNS-Split',
      nodes: [
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
        NetNode(name: 'R1', type: 'router', services: ['dhcp']),
        NetNode(name: 'DNS-SRV', type: 'server', services: ['dns']),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'Fa0', b: 'SW1', bIf: 'Fa0/1'),
        NetLink(a: 'SW1', aIf: 'Gi0/1', b: 'R1', bIf: 'Gi0/0'),
        NetLink(a: 'R1', aIf: 'Gi0/1', b: 'DNS-SRV', bIf: 'Fa0'),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.70.10/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.70.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '8.8.8.1/24'),
        InterfaceAddr(node: 'DNS-SRV', iface: 'Fa0', ipCidr: '8.8.8.8/24'),
      ],
    ),
    traceFactory: ({required fixed}) => ReachabilityVerdict(
      reachable: fixed,
      from: 'PC1',
      to: 'DNS-SRV',
      target: 'packet-tracer',
      hopNodes: fixed
          ? const ['PC1', 'SW1', 'R1', 'DNS-SRV']
          : const ['PC1', 'SW1', 'R1'],
      hopEdges: fixed
          ? const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: true),
              (from: 'R1', to: 'DNS-SRV', ok: true),
            ]
          : const [
              (from: 'PC1', to: 'SW1', ok: true),
              (from: 'SW1', to: 'R1', ok: true),
              (from: 'R1', to: 'DNS-SRV', ok: false),
            ],
      ladder: [
        const ReasonStep(
          check: 'IP Reachability',
          detail: 'PC1 pings 8.8.8.8 successfully - routing is healthy.',
          linkFrom: 'PC1',
          linkTo: 'SW1',
        ),
        ReasonStep(
          check: 'DNS Option',
          detail: fixed
              ? 'DHCP pool LAN advertises dns-server 8.8.8.8 to PC1.'
              : 'DHCP pool LAN has no dns-server option, so nslookup has no resolver.',
          blocked: !fixed,
          linkFrom: 'R1',
          linkTo: 'DNS-SRV',
        ),
        if (fixed)
          const ReasonStep(
            check: 'Resolution',
            detail: 'DNS-SRV resolves intranet.example for PC1.',
            linkFrom: 'R1',
            linkTo: 'DNS-SRV',
          ),
      ],
    ),
    cliFactory: (device, command, {required fixed}) {
      final low = command.trim().toLowerCase();
      if (device == 'PC1' && low.contains('ipconfig')) {
        return 'IPv4 Address. . . . . : 192.168.70.10\n'
            'Subnet Mask . . . . . : 255.255.255.0\n'
            'Default Gateway . . . : 192.168.70.1\n'
            'DNS Servers . . . . . : ${fixed ? '8.8.8.8' : '(none)'}';
      }
      if (device == 'PC1' && low.contains('nslookup')) {
        return fixed
            ? 'Server:  8.8.8.8\nName:    intranet.example\nAddress: 10.10.10.20'
            : '*** Can\'t find server name for address 0.0.0.0: Timed out';
      }
      if (device == 'R1' && low.contains('running')) {
        return 'ip dhcp pool LAN\n network 192.168.70.0 255.255.255.0\n'
            ' default-router 192.168.70.1\n'
            '${fixed ? ' dns-server 8.8.8.8' : '! (no dns-server configured)'}';
      }
      if (low.contains('ping')) {
        return 'Reply from 8.8.8.8: bytes=32 time=12ms TTL=252';
      }
      return 'GigabitEthernet0/0  192.168.70.1/24  up  up';
    },
    cliMatcher: (cli) {
      final low = cli.toLowerCase();
      return low.contains('dns-server') && low.contains('8.8.8.8');
    },
  );
}
