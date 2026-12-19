import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/packet_simulation_service.dart';

/// Base routed plan: PC1 - SW1 - R1 - SW2 - PC2 with static routing.
NetworkIntent basePlan({
  List<NetNode>? nodes,
  List<InterfaceConfig> interfaces = const [],
  List<AccessListConfig> accessLists = const [],
  List<NatRuleConfig> natRules = const [],
}) => NetworkIntent(
  projectName: 'sim-teaching',
  nodes:
      nodes ??
      const [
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
  routing: 'static',
  interfaces: interfaces,
  accessLists: accessLists,
  natRules: natRules,
);

List<PduKind> kindsOf(PduTrace trace) => [for (final e in trace.events) e.kind];

void main() {
  group('DHCP DORA teaching trace', () {
    // A DHCP client with no address row in the plan: the lease exchange is
    // narrated first, then the reasoner blocks on the missing address.
    NetworkIntent dhcpPlan({bool withServer = true}) => basePlan(
      nodes: [
        const NetNode(
          name: 'PC1',
          type: 'pc',
          serviceRules: {
            'addressing': {'mode': 'dhcp'},
          },
        ),
        const NetNode(name: 'SW1', type: 'switch'),
        const NetNode(name: 'R1', type: 'router'),
        const NetNode(name: 'SW2', type: 'switch'),
        const NetNode(name: 'PC2', type: 'pc'),
        if (withServer)
          const NetNode(name: 'SRV1', type: 'server', services: ['dhcp']),
      ],
    );

    test('a DHCP client with a DHCP server starts with Discover/Offer/'
        'Request/Ack', () {
      final trace = PacketSimulationService.simulatePing(
        dhcpPlan(),
        'PC1',
        'PC2',
      );
      final kinds = kindsOf(trace);
      expect(kinds.take(4), [
        PduKind.dhcpDiscover,
        PduKind.dhcpOffer,
        PduKind.dhcpRequest,
        PduKind.dhcpAck,
      ]);

      final discover = trace.events[0];
      expect(discover.atDevice, 'PC1');
      expect(discover.toDevice, 'SRV1');
      expect(discover.detail, contains('DORA 1/4'));
      expect(discover.detail, contains('DHCP client'));

      final offer = trace.events[1];
      expect(offer.atDevice, 'SRV1');
      expect(offer.toDevice, 'PC1');
      expect(offer.detail, contains('DORA 2/4'));
      expect(offer.detail, contains('Lease length'));

      final request = trace.events[2];
      expect(request.atDevice, 'PC1');
      expect(request.detail, contains('DORA 3/4'));

      final ack = trace.events[3];
      expect(ack.atDevice, 'SRV1');
      expect(ack.detail, contains('DORA 4/4'));
      expect(ack.detail, contains('confirms the lease'));
    });

    test('a router with a server-mode DHCP rule counts as the DHCP server', () {
      final plan = basePlan(
        nodes: const [
          NetNode(
            name: 'PC1',
            type: 'pc',
            serviceRules: {
              'addressing': {'mode': 'dhcp'},
            },
          ),
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(
            name: 'R1',
            type: 'router',
            serviceRules: {
              'dhcp': {'mode': 'server'},
            },
          ),
          NetNode(name: 'SW2', type: 'switch'),
          NetNode(name: 'PC2', type: 'pc'),
        ],
      );
      final trace = PacketSimulationService.simulatePing(plan, 'PC1', 'PC2');
      final offer = trace.events.firstWhere((e) => e.kind == PduKind.dhcpOffer);
      expect(offer.atDevice, 'R1');
    });

    test('a DHCP client with no server in the plan emits no DORA events', () {
      final trace = PacketSimulationService.simulatePing(
        dhcpPlan(withServer: false),
        'PC1',
        'PC2',
      );
      expect(
        trace.events.where(
          (e) =>
              e.kind == PduKind.dhcpDiscover ||
              e.kind == PduKind.dhcpOffer ||
              e.kind == PduKind.dhcpRequest ||
              e.kind == PduKind.dhcpAck,
        ),
        isEmpty,
      );
    });

    test('a static host emits no DHCP events', () {
      final trace = PacketSimulationService.simulatePing(
        basePlan(),
        'PC1',
        'PC2',
      );
      expect(trace.delivered, isTrue);
      expect(
        kindsOf(trace).where(
          (k) =>
              k == PduKind.dhcpDiscover ||
              k == PduKind.dhcpOffer ||
              k == PduKind.dhcpRequest ||
              k == PduKind.dhcpAck,
        ),
        isEmpty,
      );
    });
  });

  group('ACL and NAT teaching annotations', () {
    NetworkIntent typedPlan() => basePlan(
      interfaces: const [
        InterfaceConfig(
          device: 'R1',
          iface: 'g0/0',
          natSide: 'inside',
          aclIn: 'LAN_IN',
        ),
        InterfaceConfig(
          device: 'R1',
          iface: 'g0/1',
          natSide: 'outside',
          aclOut: 'WAN_OUT',
        ),
      ],
      accessLists: const [
        AccessListConfig(
          device: 'R1',
          name: 'LAN_IN',
          extended: true,
          rules: [
            AclRule(
              action: 'permit',
              protocol: 'icmp',
              source: '192.168.1.0 0.0.0.255',
              destination: 'any',
            ),
            AclRule(
              action: 'deny',
              protocol: 'ip',
              source: 'any',
              destination: 'any',
            ),
          ],
        ),
        AccessListConfig(
          device: 'R1',
          name: 'WAN_OUT',
          extended: true,
          rules: [
            AclRule(
              action: 'permit',
              protocol: 'ip',
              source: 'any',
              destination: 'any',
            ),
          ],
        ),
      ],
      natRules: const [
        NatRuleConfig(
          device: 'R1',
          kind: 'pat',
          inside: '192.168.1.0/24',
          outside: '0.0.0.0/0',
          overloadInterface: 'g0/1',
        ),
      ],
    );

    test('a permitted ping records ACL checks and the NAT translation on the '
        'request path', () {
      final trace = PacketSimulationService.simulatePing(
        typedPlan(),
        'PC1',
        'PC2',
      );
      expect(trace.delivered, isTrue);

      final aclEvents = trace.events
          .where((e) => e.kind == PduKind.aclCheck)
          .toList();
      final inbound = aclEvents.firstWhere((e) => e.detail.contains('inbound'));
      expect(inbound.atDevice, 'R1');
      expect(inbound.detail, contains('LAN_IN'));
      expect(inbound.detail, contains('rule 1'));
      expect(inbound.detail, contains('permitted'));
      expect(inbound.detail, contains('192.168.1.10 -> 192.168.2.10'));

      final outbound = aclEvents.firstWhere(
        (e) => e.detail.contains('outbound'),
      );
      expect(outbound.detail, contains('WAN_OUT'));
      expect(outbound.detail, contains('permitted'));

      final nat = trace.events
          .where((e) => e.kind == PduKind.natTranslation)
          .firstWhere((e) => e.detail.contains('outbound'));
      expect(nat.atDevice, 'R1');
      expect(nat.detail, contains('inside -> outside'));
      expect(nat.detail, contains('rule pat 192.168.1.0/24'));
      expect(nat.detail, contains('overload g0/1'));
      expect(nat.detail, contains('translates the source 192.168.1.10'));
    });

    test(
      'the request-path order is routedHop, ingress ACL, NAT, egress ACL',
      () {
        final trace = PacketSimulationService.simulatePing(
          typedPlan(),
          'PC1',
          'PC2',
        );
        final atR1 = [
          for (final e in trace.events)
            if (e.atDevice == 'R1' &&
                (e.kind == PduKind.routedHop ||
                    e.kind == PduKind.aclCheck ||
                    (e.kind == PduKind.natTranslation &&
                        e.detail.contains('outbound'))))
              e,
        ];
        expect(
          [for (final e in atR1) e.kind],
          [
            PduKind.routedHop,
            PduKind.aclCheck,
            PduKind.natTranslation,
            PduKind.aclCheck,
          ],
        );
        expect(atR1[1].detail, contains('inbound'));
        expect(atR1[3].detail, contains('outbound'));
      },
    );

    test('an ACL bound but not defined in the plan blocks with the reasoner '
        'reason and no invented ACL verdict', () {
      final plan = basePlan(
        interfaces: const [
          InterfaceConfig(device: 'R1', iface: 'g0/0', aclIn: 'MISSING'),
        ],
      );
      final trace = PacketSimulationService.simulatePing(plan, 'PC1', 'PC2');
      expect(trace.delivered, isFalse);
      expect(trace.blockedReason, contains('ACL'));
      expect(trace.blockedReason, contains('Cannot tell'));
      expect(trace.blockedReason, contains('MISSING'));
      expect(kindsOf(trace), isNot(contains(PduKind.aclCheck)));
      expect(kindsOf(trace).last, PduKind.blocked);
    });

    test('a plan without typed ACL/NAT gets no annotation events', () {
      final trace = PacketSimulationService.simulatePing(
        basePlan(),
        'PC1',
        'PC2',
      );
      expect(trace.delivered, isTrue);
      expect(kindsOf(trace), isNot(contains(PduKind.aclCheck)));
      expect(kindsOf(trace), isNot(contains(PduKind.natTranslation)));
    });

    test('NAT rules on a router without inside/outside interfaces are not '
        'annotated', () {
      final plan = basePlan(
        natRules: const [
          NatRuleConfig(
            device: 'R1',
            kind: 'static',
            inside: '192.168.1.10',
            outside: '203.0.113.5',
          ),
        ],
      );
      final trace = PacketSimulationService.simulatePing(plan, 'PC1', 'PC2');
      expect(trace.delivered, isTrue);
      expect(kindsOf(trace), isNot(contains(PduKind.natTranslation)));
    });
  });
}
