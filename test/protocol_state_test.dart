import 'package:net_builder/models/typed_plan_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/protocol_state.dart';

/// Three routers for the OSPF adjacency tests: R1-R2 addressed in one /24,
/// R2-R3 with R3's end unaddressed, and R1-FW1 addressed in one /24 (a
/// firewall link, which must never enter the OSPF map).
NetworkIntent _threeRouterIntent(String routing) => NetworkIntent(
  projectName: 'ospf-test',
  routing: routing,
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'R2', type: 'router'),
    NetNode(name: 'R3', type: 'router'),
    NetNode(name: 'FW1', type: 'firewall'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'R2', bIf: 'g0/0'),
    NetLink(a: 'R2', aIf: 'g0/1', b: 'R3', bIf: 'g0/0'),
    NetLink(a: 'R1', aIf: 'g0/2', b: 'FW1', bIf: 'g0/0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/24'),
    InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.0.2/24'),
    InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.1.2/24'),
    // R3's g0/0 is deliberately unaddressed.
    InterfaceAddr(node: 'R1', iface: 'g0/2', ipCidr: '10.0.2.1/24'),
    InterfaceAddr(node: 'FW1', iface: 'g0/0', ipCidr: '10.0.2.2/24'),
  ],
);

/// DR-election intent: a full mesh of three routers (so every router's
/// election pool - itself plus its full-adjacency neighbours - is all
/// three). Loopbacks in 20.0.0.0/24 sit above every link address, making
/// them the router-ids and ranking R3 > R2 > R1 deterministically.
NetworkIntent _drIntent([String routing = 'ospf']) => NetworkIntent(
  projectName: 'ospf-dr-test',
  routing: routing,
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'R2', type: 'router'),
    NetNode(name: 'R3', type: 'router'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'R2', bIf: 'g0/0'),
    NetLink(a: 'R2', aIf: 'g0/1', b: 'R3', bIf: 'g0/1'),
    NetLink(a: 'R1', aIf: 'g0/1', b: 'R3', bIf: 'g0/0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/24'),
    InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.0.2/24'),
    InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.1.2/24'),
    InterfaceAddr(node: 'R3', iface: 'g0/1', ipCidr: '10.0.1.3/24'),
    InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.2.1/24'),
    InterfaceAddr(node: 'R3', iface: 'g0/0', ipCidr: '10.0.2.3/24'),
    InterfaceAddr(node: 'R1', iface: 'lo0', ipCidr: '20.0.0.1/32'),
    InterfaceAddr(node: 'R2', iface: 'lo0', ipCidr: '20.0.0.2/32'),
    InterfaceAddr(node: 'R3', iface: 'lo0', ipCidr: '20.0.0.3/32'),
  ],
);

void main() {
  group('computeStpRoles', () {
    test('triangle: lowest name is root, redundant link is alternate', () {
      const intent = NetworkIntent(
        projectName: 'stp-triangle',
        nodes: [
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
          NetNode(name: 'SW3', type: 'switch'),
          NetNode(name: 'PC1', type: 'pc'),
        ],
        links: [
          NetLink(a: 'SW1', aIf: 'f0/1', b: 'SW2', bIf: 'f0/1'),
          NetLink(a: 'SW1', aIf: 'f0/2', b: 'SW3', bIf: 'f0/2'),
          NetLink(a: 'SW2', aIf: 'f0/2', b: 'SW3', bIf: 'f0/1'),
          NetLink(a: 'SW1', aIf: 'f0/3', b: 'PC1', bIf: 'f0'),
        ],
        addressing: [
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
        ],
      );

      final roles = computeStpRoles(intent);

      // SW1 is the root (lowest name); BFS visits SW2 then SW3 from it, so
      // both of SW1's links are tree edges and SW2-SW3 is the redundant one.
      expect(roles[('SW1', 'f0/1')], StpPortRole.designated);
      expect(roles[('SW2', 'f0/1')], StpPortRole.root);
      expect(roles[('SW1', 'f0/2')], StpPortRole.designated);
      expect(roles[('SW3', 'f0/2')], StpPortRole.root);
      expect(roles[('SW2', 'f0/2')], StpPortRole.alternate);
      expect(roles[('SW3', 'f0/1')], StpPortRole.alternate);
      // The host link and its switch end carry no STP role at all.
      expect(roles.containsKey(('PC1', 'f0')), isFalse);
      expect(roles.containsKey(('SW1', 'f0/3')), isFalse);
      expect(roles.length, 6);
    });

    test('line: root ports toward the root, designated away, no alternate', () {
      const intent = NetworkIntent(
        projectName: 'stp-line',
        nodes: [
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
          NetNode(name: 'SW3', type: 'switch'),
        ],
        links: [
          NetLink(a: 'SW1', aIf: 'f0/1', b: 'SW2', bIf: 'f0/1'),
          NetLink(a: 'SW2', aIf: 'f0/2', b: 'SW3', bIf: 'f0/1'),
        ],
      );

      final roles = computeStpRoles(intent);

      expect(roles[('SW1', 'f0/1')], StpPortRole.designated);
      expect(roles[('SW2', 'f0/1')], StpPortRole.root);
      expect(roles[('SW2', 'f0/2')], StpPortRole.designated);
      expect(roles[('SW3', 'f0/1')], StpPortRole.root);
      expect(roles.values, isNot(contains(StpPortRole.alternate)));
      expect(roles.length, 4);
    });

    test('router links and self-loops carry no STP role', () {
      const intent = NetworkIntent(
        projectName: 'stp-router-links',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
        ],
        links: [
          NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
          NetLink(a: 'SW1', aIf: 'f0/2', b: 'SW2', bIf: 'f0/1'),
          NetLink(a: 'SW1', aIf: 'f0/9', b: 'SW1', bIf: 'f0/9'),
        ],
      );

      final roles = computeStpRoles(intent);

      expect(roles[('SW1', 'f0/2')], StpPortRole.designated);
      expect(roles[('SW2', 'f0/1')], StpPortRole.root);
      expect(roles.keys, isNot(contains(('R1', 'g0/0'))));
      expect(roles.keys, isNot(contains(('SW1', 'f0/1'))));
      expect(roles.keys, isNot(contains(('SW1', 'f0/9'))));
      expect(roles.length, 2);
    });

    test('disconnected islands each elect their own lowest-name root', () {
      const intent = NetworkIntent(
        projectName: 'stp-islands',
        nodes: [
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
          NetNode(name: 'SW3', type: 'switch'),
          NetNode(name: 'SW4', type: 'switch'),
        ],
        links: [
          NetLink(a: 'SW1', aIf: 'f0/1', b: 'SW2', bIf: 'f0/1'),
          NetLink(a: 'SW4', aIf: 'f0/1', b: 'SW3', bIf: 'f0/1'),
        ],
      );

      final roles = computeStpRoles(intent);

      expect(roles[('SW1', 'f0/1')], StpPortRole.designated);
      expect(roles[('SW2', 'f0/1')], StpPortRole.root);
      // SW3, not SW4, is the second island's root even though the link
      // lists SW4 first.
      expect(roles[('SW3', 'f0/1')], StpPortRole.designated);
      expect(roles[('SW4', 'f0/1')], StpPortRole.root);
      expect(roles.length, 4);
    });
  });

  group('computeOspfAdjacency', () {
    test(
      'compatible plan creates only a candidate; missing address is unknown',
      () {
        final states = computeOspfAdjacency(_threeRouterIntent('ospf'));

        expect(states[('R1', 'g0/0')], OspfAdjacency.candidate);
        expect(states[('R2', 'g0/0')], OspfAdjacency.candidate);
        expect(states[('R2', 'g0/1')], OspfAdjacency.unknown);
        expect(states[('R3', 'g0/0')], OspfAdjacency.unknown);
        // The firewall link is excluded even though both ends are addressed
        // in one subnet.
        expect(states.containsKey(('R1', 'g0/2')), isFalse);
        expect(states.containsKey(('FW1', 'g0/0')), isFalse);
        expect(states.length, 4);
      },
    );

    test('routing is matched case-insensitively, static yields empty', () {
      expect(
        computeOspfAdjacency(_threeRouterIntent('OSPF'))[('R1', 'g0/0')],
        OspfAdjacency.candidate,
      );
      expect(computeOspfAdjacency(_threeRouterIntent('static')), isEmpty);
      expect(computeOspfAdjacency(_threeRouterIntent('none')), isEmpty);
    });

    test('addressing matches by canonical interface spelling', () {
      const intent = NetworkIntent(
        projectName: 'ospf-canon',
        routing: 'ospf',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'R2', type: 'router'),
        ],
        links: [
          NetLink(
            a: 'R1',
            aIf: 'GigabitEthernet0/0',
            b: 'R2',
            bIf: 'FastEthernet0/1',
          ),
        ],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.0.1/24'),
          InterfaceAddr(node: 'R2', iface: 'fa0/1', ipCidr: '10.0.0.2/24'),
        ],
      );

      final states = computeOspfAdjacency(intent);

      // The canon helper is internal: it is exercised here through its
      // matching behaviour (long form on the link, short form in the
      // addressing rows), not imported.
      expect(states[('R1', 'GigabitEthernet0/0')], OspfAdjacency.candidate);
      expect(states[('R2', 'FastEthernet0/1')], OspfAdjacency.candidate);
    });

    test('typed area, passive override and power are honored', () {
      final base = _threeRouterIntent('ospf');
      final plan = base.copyWith(
        routingInstances: const [
          RoutingInstanceConfig(
            device: 'R1',
            protocol: 'ospf',
            processId: 1,
            networks: ['network 10.0.0.0 0.0.0.255 area 0'],
          ),
          RoutingInstanceConfig(
            device: 'R2',
            protocol: 'ospf',
            processId: 40,
            ospfInterfaceAreas: {'g0/0': 2},
          ),
        ],
      );
      expect(modeledOspfArea(plan, 'R1', 'g0/0'), 0);
      expect(computeOspfAdjacency(plan)[('R1', 'g0/0')], OspfAdjacency.down);
      final compatible = plan.copyWith(
        routingInstances: [
          plan.routingInstances.first,
          const RoutingInstanceConfig(
            device: 'R2',
            protocol: 'ospf',
            processId: 40,
            ospfInterfaceAreas: {'g0/0': 0},
          ),
        ],
      );
      expect(
        computeOspfAdjacency(compatible)[('R1', 'g0/0')],
        OspfAdjacency.candidate,
      );
      final passive = compatible.copyWith(
        routingInstances: [
          compatible.routingInstances.first,
          compatible.routingInstances.last.copyWith(
            ospfPassive: {'default': true},
          ),
        ],
      );
      expect(computeOspfAdjacency(passive)[('R1', 'g0/0')], OspfAdjacency.down);
      expect(
        computeOspfAdjacency(compatible.copyWith(notes: ['pt-power-off:R2']))[(
          'R1',
          'g0/0',
        )],
        OspfAdjacency.down,
      );
    });

    test('different subnets, and mismatched masks, stay down', () {
      const intent = NetworkIntent(
        projectName: 'ospf-subnets',
        routing: 'ospf',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'R2', type: 'router'),
          NetNode(name: 'R3', type: 'router'),
        ],
        links: [
          NetLink(a: 'R1', aIf: 'g0/0', b: 'R2', bIf: 'g0/0'),
          NetLink(a: 'R1', aIf: 'g0/1', b: 'R3', bIf: 'g0/0'),
        ],
        addressing: [
          InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/24'),
          InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.1.2/24'),
          InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.2.1/24'),
          InterfaceAddr(node: 'R3', iface: 'g0/0', ipCidr: '10.0.2.2/25'),
        ],
      );

      final states = computeOspfAdjacency(intent);

      expect(states[('R1', 'g0/0')], OspfAdjacency.down);
      expect(states[('R2', 'g0/0')], OspfAdjacency.down);
      // Overlapping ranges with different masks are not one subnet.
      expect(states[('R1', 'g0/1')], OspfAdjacency.down);
      expect(states[('R3', 'g0/0')], OspfAdjacency.down);
    });
  });

  group('ospfRouterRole', () {
    test('no elected role is inferred from router IDs or direct links', () {
      for (final router in ['R1', 'R2', 'R3']) {
        expect(ospfRouterRole(_drIntent(), router), isEmpty);
      }
    });

    test('no role without OSPF, a real router, or a full adjacency', () {
      expect(ospfRouterRole(_drIntent('static'), 'R2'), '');
      expect(ospfRouterRole(_drIntent(), 'R9'), '');
      expect(ospfRouterRole(_drIntent(), 'SW1'), '');

      // R3 in this intent has no full adjacency, so no segment elects it.
      expect(ospfRouterRole(_threeRouterIntent('ospf'), 'R3'), '');
      // FW1 is addressed and linked, but firewalls hold no OSPF role here.
      expect(ospfRouterRole(_threeRouterIntent('ospf'), 'FW1'), '');
    });
  });

  group('power-off notes', () {
    test('parses pt-power-off entries and strips the rest away', () {
      const intent = NetworkIntent(
        projectName: 'power-notes',
        notes: [
          'pt-power-off:SW1',
          'a note the preview must keep',
          'pt-power-off:R2',
          'pt-power-off:',
          '  pt-power-off:PC1  ',
          'pt-power-off:SW:colon-name',
        ],
      );

      expect(poweredOffByNote(intent), {'SW1', 'R2', 'PC1', 'SW:colon-name'});
    });

    test('generated notes parse back to the same set', () {
      final off = {'SW2', 'SW1', 'R1'};
      final notes = powerOffNotes(off);

      // Sorted, so the persisted notes are stable for a given set.
      expect(notes, [
        'pt-power-off:R1',
        'pt-power-off:SW1',
        'pt-power-off:SW2',
      ]);

      final intent = NetworkIntent(
        projectName: 'power-roundtrip',
        notes: ['keep me', ...notes],
      );
      expect(poweredOffByNote(intent), off);
      expect(powerOffNotes(<String>{}), isEmpty);
      expect(powerOffNotes({'', '  '}), isEmpty);
    });
  });
}
