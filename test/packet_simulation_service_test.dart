import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/offline_service_checks.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/services/packet_simulation_service.dart';

/// Tests for the packet-level simulation service. Fixtures are built by
/// hand (nodes, links, addressing rows) rather than through the planner,
/// so every expected hop, gateway and TTL below is a fact of the fixture
/// itself - and the reasoner verdicts these fixtures produce were checked
/// against TopologyReasoner before the expectations were written:
/// same-subnet and static-routed plans are reachable, and the same
/// routed plan with routing 'none' blocks at the reasoner's Routing step.
void main() {
  /// PC1 - SW1 - PC2, both PCs in 192.168.1.0/24.
  NetworkIntent sameSubnetPlan() => NetworkIntent(
    projectName: 'sim-same-subnet',
    nodes: const [
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'SW1', type: 'switch'),
      NetNode(name: 'PC2', type: 'pc'),
    ],
    links: const [
      NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/1'),
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
    ],
    addressing: const [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.1.20/24'),
    ],
    routing: 'static',
  );

  /// PC1 (192.168.1.0/24) - SW1 - R1 - SW2 - PC2 (192.168.2.0/24).
  NetworkIntent routedPlan({String routing = 'static'}) => NetworkIntent(
    projectName: 'sim-routed',
    nodes: const [
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'SW1', type: 'switch'),
      NetNode(name: 'R1', type: 'router'),
      NetNode(name: 'SW2', type: 'switch'),
      NetNode(name: 'PC2', type: 'pc'),
    ],
    links: const [
      NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/1'),
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'R1', bIf: 'g0/0'),
      NetLink(a: 'R1', aIf: 'g0/1', b: 'SW2', bIf: 'f0/1'),
      NetLink(a: 'SW2', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
    ],
    addressing: const [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '192.168.2.1/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
    ],
    routing: routing,
  );

  /// PC1 - SW1 - R1 - R2 - SW2 - PC2 over a 10.0.0.0/30 transit, so two
  /// routed hops decrement TTL twice.
  NetworkIntent twoRouterPlan() => NetworkIntent(
    projectName: 'sim-two-routers',
    nodes: const [
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'SW1', type: 'switch'),
      NetNode(name: 'R1', type: 'router'),
      NetNode(name: 'R2', type: 'router'),
      NetNode(name: 'SW2', type: 'switch'),
      NetNode(name: 'PC2', type: 'pc'),
    ],
    links: const [
      NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/1'),
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'R1', bIf: 'g0/0'),
      NetLink(a: 'R1', aIf: 'g0/1', b: 'R2', bIf: 'g0/0'),
      NetLink(a: 'R2', aIf: 'g0/1', b: 'SW2', bIf: 'f0/1'),
      NetLink(a: 'SW2', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
    ],
    addressing: const [
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.0.1/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.0.2/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '192.168.2.1/24'),
      InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
    ],
    routing: 'static',
  );

  /// PC1 - SW1 - R1 - R2 - ... - R34 - SW2 - PC2: a legitimate static
  /// path of 36 edges, longer than the service's 32-hop guard. Router i
  /// to router i+1 rides transit subnet 10.0.i.0/30.
  NetworkIntent longChainPlan() {
    const routerCount = 34;
    final nodes = <NetNode>[
      const NetNode(name: 'PC1', type: 'pc'),
      const NetNode(name: 'SW1', type: 'switch'),
      for (var i = 1; i <= routerCount; i++)
        NetNode(name: 'R$i', type: 'router'),
      const NetNode(name: 'SW2', type: 'switch'),
      const NetNode(name: 'PC2', type: 'pc'),
    ];
    final links = <NetLink>[
      const NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/1'),
      const NetLink(a: 'SW1', aIf: 'f0/2', b: 'R1', bIf: 'g0/0'),
      for (var i = 1; i < routerCount; i++)
        NetLink(a: 'R$i', aIf: 'g0/1', b: 'R${i + 1}', bIf: 'g0/0'),
      const NetLink(a: 'R34', aIf: 'g0/1', b: 'SW2', bIf: 'f0/1'),
      const NetLink(a: 'SW2', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
    ];
    final addressing = <InterfaceAddr>[
      const InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      const InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
      for (var i = 1; i < routerCount; i++) ...[
        InterfaceAddr(node: 'R$i', iface: 'g0/1', ipCidr: '10.0.$i.1/30'),
        InterfaceAddr(node: 'R${i + 1}', iface: 'g0/0', ipCidr: '10.0.$i.2/30'),
      ],
      const InterfaceAddr(node: 'R34', iface: 'g0/1', ipCidr: '192.168.2.1/24'),
      const InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
    ];
    return NetworkIntent(
      projectName: 'sim-long-chain',
      nodes: nodes,
      links: links,
      addressing: addressing,
      routing: 'static',
    );
  }

  List<PduKind> kinds(PduTrace trace) => [for (final e in trace.events) e.kind];

  List<PduEvent> ofKind(PduTrace trace, PduKind kind) =>
      trace.events.where((e) => e.kind == kind).toList();

  /// Every TTL=NN value carried by the events of [kind], in walk order.
  List<int> ttlsOf(PduTrace trace, PduKind kind) => [
    for (final e in ofKind(trace, kind))
      int.parse(RegExp(r'TTL=(\d+)').firstMatch(e.detail)!.group(1)!),
  ];

  group('same-subnet ping', () {
    test('PC1 -> PC2 is delivered with ARP and ICMP events, no DNS', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isTrue);
      expect(trace.blockedReason, isNull);
      expect(trace.hopNodes, ['PC1', 'SW1', 'PC2']);
      expect(kinds(trace), [
        PduKind.modeledContext,
        PduKind.arpRequest,
        PduKind.arpReply,
        PduKind.icmpEchoRequest,
        PduKind.delivered,
        PduKind.icmpEchoReply,
        PduKind.icmpEchoReply,
      ]);

      final arpRequest = ofKind(trace, PduKind.arpRequest).single;
      expect(arpRequest.atDevice, 'PC1');
      expect(arpRequest.fromDevice, 'PC1');
      expect(arpRequest.toDevice, 'PC2');
      expect(arpRequest.detail, contains('192.168.1.20'));

      final arpReply = ofKind(trace, PduKind.arpReply).single;
      expect(arpReply.atDevice, 'PC1');
      expect(arpReply.fromDevice, 'PC2');
      expect(arpReply.toDevice, 'PC1');

      // Same subnet: ARP suffices, so no DNS pair and no routed hop.
      expect(ofKind(trace, PduKind.dnsQuery), isEmpty);
      expect(ofKind(trace, PduKind.dnsReply), isEmpty);
      expect(ofKind(trace, PduKind.routedHop), isEmpty);

      expect(ttlsOf(trace, PduKind.icmpEchoRequest), [64]);
      final delivered = ofKind(trace, PduKind.delivered).single;
      expect(delivered.atDevice, 'PC2');
      expect(delivered.detail, contains('TTL=64'));
      expect(ttlsOf(trace, PduKind.icmpEchoReply), [64, 64]);
      expect(trace.events.last.atDevice, 'PC1');
    });

    test('names resolve case-insensitively to the plan spelling', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'pc1',
        'pc2',
      );

      expect(trace.delivered, isTrue);
      expect(trace.events.first.atDevice, 'PC1');
      expect(trace.hopNodes, ['PC1', 'SW1', 'PC2']);
      expect(ofKind(trace, PduKind.dnsQuery), isEmpty);
    });

    test('an owned IP literal target needs no DNS', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PC1',
        '192.168.1.20',
      );

      expect(trace.delivered, isTrue);
      expect(ofKind(trace, PduKind.dnsQuery), isEmpty);
      expect(ofKind(trace, PduKind.delivered).single.atDevice, 'PC2');
    });
  });

  group('routed ping', () {
    test('PC1 -> remote PC2 uses plan name lookup, gateway ARP and TTL drop', () {
      final trace = PacketSimulationService.simulatePing(
        routedPlan(),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isTrue);
      expect(trace.blockedReason, isNull);
      expect(trace.hopNodes, ['PC1', 'SW1', 'R1', 'SW2', 'PC2']);

      // Plan inventory lookup first, then ARP for the gateway. This is not DNS.
      expect(kinds(trace).take(3), [
        PduKind.modeledContext,
        PduKind.arpRequest,
        PduKind.arpReply,
      ]);
      expect(ofKind(trace, PduKind.dnsQuery), isEmpty);
      expect(ofKind(trace, PduKind.dnsReply), isEmpty);
      expect(ofKind(trace, PduKind.modeledContext).single.atDevice, 'PC1');
      expect(
        ofKind(trace, PduKind.modeledContext).single.detail,
        contains('192.168.2.10'),
      );

      final arpRequest = ofKind(trace, PduKind.arpRequest).single;
      expect(arpRequest.toDevice, 'R1');
      expect(arpRequest.detail, contains('192.168.1.1'));
      expect(ofKind(trace, PduKind.arpReply).single.fromDevice, 'R1');

      // One routed hop: TTL 64 at the source, 63 after R1.
      expect(ttlsOf(trace, PduKind.icmpEchoRequest), [64]);
      final routed = ofKind(trace, PduKind.routedHop);
      expect(routed.single.atDevice, 'R1');
      expect(ttlsOf(trace, PduKind.routedHop), [63]);
      expect(
        ofKind(trace, PduKind.delivered).single.detail,
        contains('TTL=63'),
      );

      // Reply is a fresh packet: 64 at PC2, 63 after R1, 63 at PC1.
      expect(ttlsOf(trace, PduKind.icmpEchoReply), [64, 63, 63]);
      expect(
        [for (final e in ofKind(trace, PduKind.icmpEchoReply)) e.atDevice],
        ['PC2', 'R1', 'PC1'],
      );
      expect(trace.events.last.kind, PduKind.icmpEchoReply);
    });

    test('two routers decrement TTL twice, in order', () {
      final trace = PacketSimulationService.simulatePing(
        twoRouterPlan(),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isTrue);
      expect(trace.hopNodes, ['PC1', 'SW1', 'R1', 'R2', 'SW2', 'PC2']);
      expect(
        [for (final e in ofKind(trace, PduKind.routedHop)) e.atDevice],
        ['R1', 'R2'],
      );
      expect(ttlsOf(trace, PduKind.routedHop), [63, 62]);
      expect(
        ofKind(trace, PduKind.delivered).single.detail,
        contains('TTL=62'),
      );
      expect(ttlsOf(trace, PduKind.icmpEchoReply), [64, 63, 62, 62]);
    });

    test('an IP literal cross-subnet target skips DNS but still routes', () {
      final trace = PacketSimulationService.simulatePing(
        routedPlan(),
        'PC1',
        '192.168.2.10',
      );

      expect(trace.delivered, isTrue);
      expect(ofKind(trace, PduKind.dnsQuery), isEmpty);
      expect(ofKind(trace, PduKind.dnsReply), isEmpty);
      expect(ttlsOf(trace, PduKind.routedHop), [63]);
      expect(ofKind(trace, PduKind.delivered).single.atDevice, 'PC2');
    });
  });

  group('bounded RIPv2 route model', () {
    final plan = twoRouterPlan().copyWith(
      routing: 'rip',
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'rip',
          networks: ['192.168.1.0', '10.0.0.0'],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'rip',
          networks: ['192.168.2.0', '10.0.0.0'],
        ),
      ],
    );
    ReachabilityVerdict check(NetworkIntent p) => TopologyReasoner.explain(
      plan: p,
      from: 'PC1',
      to: 'PC2',
      target: 'offline',
    );

    test('packet trace accepts only the modeled two-way RIP path', () {
      expect(
        PacketSimulationService.simulatePing(plan, 'PC1', 'PC2').delivered,
        isTrue,
      );
      expect(check(plan).toText(), contains('RIPv2 forward and return'));
      final noReturn = plan.copyWith(
        routingInstances: [
          plan.routingInstances.first.copyWith(networks: const ['10.0.0.0']),
          plan.routingInstances.last,
        ],
      );
      expect(check(noReturn).reachable, isNull);
      expect(check(noReturn).toText(), contains('return LAN'));
      final lost = replayOfflineLinkLoss(
        plan: plan,
        from: 'PC1',
        to: 'PC2',
        linkIndex: 2,
      );
      expect(lost.baseline.reachable, isTrue);
      expect(lost.replay.reachable, isFalse);
    });

    test(
      'RIP IOS config has bare classful network statements and no wildcard',
      () {
        final r1 = CiscoAdapter.render(plan)['R1']!;
        expect(r1, contains('router rip'));
        expect(r1, contains('version 2'));
        expect(r1, contains('no auto-summary'));
        expect(
          r1,
          contains(RegExp(r'^ network 10\.0\.0\.0$', multiLine: true)),
        );
        expect(
          r1,
          contains(RegExp(r'^ network 192\.168\.1\.0$', multiLine: true)),
        );
        expect(r1, isNot(contains('network 10.0.0.0 0.0.0.3')));
      },
    );
  });

  group('blocked pings', () {
    test("routing 'none' cross-subnet blocks at the router, honestly", () {
      // The reasoner blocks this fixture at its Routing step ("the plan
      // carries no routing... (routing: none)"), so the service must
      // walk only as far as R1 and never claim delivery.
      final trace = PacketSimulationService.simulatePing(
        routedPlan(routing: 'none'),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isFalse);
      expect(trace.blockedReason, isNotNull);
      expect(trace.blockedReason, contains('Routing'));
      expect(trace.blockedReason, contains('R1'));
      expect(trace.blockedReason, contains('routing: none'));
      expect(trace.hopNodes, ['PC1', 'SW1', 'R1', 'SW2', 'PC2']);

      expect(ofKind(trace, PduKind.delivered), isEmpty);
      expect(ofKind(trace, PduKind.icmpEchoReply), isEmpty);

      // Events up to the failure point: plan lookup, gateway ARP, echo out of
      // the source - then the final blocked event at R1 carrying the
      // reasoner's own reason text.
      expect(kinds(trace), [
        PduKind.modeledContext,
        PduKind.arpRequest,
        PduKind.arpReply,
        PduKind.icmpEchoRequest,
        PduKind.blocked,
      ]);
      final blocked = trace.events.last;
      expect(blocked.kind, PduKind.blocked);
      expect(blocked.atDevice, 'R1');
      expect(blocked.detail, contains('Blocked at R1'));
      expect(blocked.detail, contains('no routing the plan declares'));
      expect(blocked.detail, contains('destination host unreachable'));
    });

    test('unknown destination name is one blocked event, no throw', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PC1',
        'PX9',
      );

      expect(trace.delivered, isFalse);
      expect(trace.hopNodes, isEmpty);
      expect(trace.events, hasLength(1));
      expect(trace.events.single.kind, PduKind.blocked);
      expect(trace.events.single.atDevice, 'PC1');
      expect(trace.events.single.detail, contains('PX9'));
      expect(trace.blockedReason, contains('PX9'));
    });

    test('unknown source name is one blocked event, no throw', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PX9',
        'PC2',
      );

      expect(trace.delivered, isFalse);
      expect(trace.events, hasLength(1));
      expect(trace.events.single.kind, PduKind.blocked);
      expect(trace.events.single.atDevice, 'PX9');
      expect(trace.events.single.detail, contains('PX9'));
    });

    test('an unowned IP literal target is one blocked event', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PC1',
        '192.168.1.99',
      );

      expect(trace.delivered, isFalse);
      expect(trace.events, hasLength(1));
      expect(trace.events.single.kind, PduKind.blocked);
      expect(trace.events.single.detail, contains('192.168.1.99'));
    });

    test('an empty plan blocks instead of throwing', () {
      final trace = PacketSimulationService.simulatePing(
        NetworkIntent(projectName: 'empty'),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isFalse);
      expect(trace.events.single.kind, PduKind.blocked);
    });

    test('a path past the hop guard blocks at the guard, never delivered', () {
      final trace = PacketSimulationService.simulatePing(
        longChainPlan(),
        'PC1',
        'PC2',
      );

      expect(trace.delivered, isFalse);
      expect(trace.blockedReason, contains('Hop limit exceeded'));
      expect(trace.blockedReason, contains('32'));
      expect(ofKind(trace, PduKind.delivered), isEmpty);
      expect(trace.events.last.kind, PduKind.blocked);
      // Routers R1..R31 were walked (TTL 63 down to 33) before the guard
      // tripped at R32, and the TTLs strictly decrease.
      final routedTtls = ttlsOf(trace, PduKind.routedHop);
      expect(routedTtls.first, 63);
      expect(routedTtls.last, 33);
      for (var i = 1; i < routedTtls.length; i++) {
        expect(routedTtls[i], routedTtls[i - 1] - 1);
      }
      expect(trace.events.last.atDevice, 'R32');
    });
  });

  group('ping to self', () {
    // Documented choice: a self-ping is delivered trivially on the
    // loopback (the same reading DeviceCliSession._ping applies), with
    // no ARP, DNS, cable or routed hop - the reasoner's same-device
    // network-path refusal is not a loopback verdict.
    test('PC1 -> pc1 is delivered locally with no network events', () {
      final trace = PacketSimulationService.simulatePing(
        sameSubnetPlan(),
        'PC1',
        'pc1',
      );

      expect(trace.delivered, isTrue);
      expect(trace.blockedReason, isNull);
      expect(trace.hopNodes, ['PC1']);
      expect(kinds(trace), [
        PduKind.icmpEchoRequest,
        PduKind.delivered,
        PduKind.icmpEchoReply,
      ]);
      expect(trace.events.every((e) => e.atDevice == 'PC1'), isTrue);
      expect(trace.events.first.detail, contains('loopback'));
      expect(trace.events.first.detail, contains('TTL=64'));
    });
  });
}
