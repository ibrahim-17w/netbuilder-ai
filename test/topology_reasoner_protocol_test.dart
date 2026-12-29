// Pins the protocol-aware reachability ladder: typed interface state,
// VLAN/trunk membership, STP, HSRP gateways, typed routing, ACLs and NAT
// evidence. Plans carry typed config where the test needs it; legacy plans
// without typed config keep their old ladder.
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/services/modeled_route_decision.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

NetworkIntent lab() => const NetworkIntent(
  projectName: 'protocol-lab',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
    NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'Fa0/2'),
    NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'R1', bIf: 'Gi0/0'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
    NetLink(a: 'R2', aIf: 'Gi0/0', b: 'SW2', bIf: 'Fa0/1'),
    NetLink(a: 'SW2', aIf: 'Fa0/2', b: 'PC2', bIf: 'f0'),
  ],
  addressing: [
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '192.168.2.1/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.10/24'),
  ],
  routing: 'ospf',
);

ReachabilityVerdict walk(NetworkIntent plan) => TopologyReasoner.explain(
  plan: plan,
  from: 'PC1',
  to: 'PC2',
  target: 'ping test',
);

void main() {
  test('the plain typed lab is reachable', () {
    final v = walk(lab());
    expect(v.reachable, isTrue);
  });

  test('a shutdown interface on the path blocks with a no shutdown fix', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R1', iface: 'Gi0/1', shutdown: true),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isFalse);
    final blocked = v.ladder.firstWhere((s) => s.blocked);
    expect(blocked.check, 'Interface');
    expect(blocked.detail, contains('R1 Gi0/1'));
    expect(blocked.fixes.join(' '), contains('no shutdown'));
  });

  test('an access VLAN missing from a path trunk is blocked', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/2',
          mode: 'access',
          accessVlan: 10,
        ),
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/1',
          mode: 'trunk',
          trunkAllowedVlans: [20],
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isFalse);
    final blocked = v.ladder.firstWhere((s) => s.blocked);
    expect(blocked.check, 'VLAN');
    expect(blocked.detail, contains('VLAN 10'));
    expect(blocked.fixes.join(' '), contains('add 10'));
  });

  test('a trunk that allows the VLAN keeps the path reachable', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/2',
          mode: 'access',
          accessVlan: 10,
        ),
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/1',
          mode: 'trunk',
          trunkAllowedVlans: [10, 20],
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isTrue);
    expect(v.ladder.any((s) => s.check == 'VLAN' && s.blocked), isFalse);
  });

  test(
    'a native VLAN mismatch is reported without blocking tagged traffic',
    () {
      final plan = lab().copyWith(
        interfaces: const [
          InterfaceConfig(
            device: 'SW2',
            iface: 'Fa0/1',
            mode: 'trunk',
            nativeVlan: 1,
          ),
          InterfaceConfig(
            device: 'R2',
            iface: 'Gi0/0',
            mode: 'trunk',
            nativeVlan: 99,
          ),
        ],
      );
      final v = walk(plan);
      expect(v.reachable, isTrue);
      final vlan = v.ladder.firstWhere((s) => s.check == 'VLAN');
      expect(vlan.blocked, isFalse);
      expect(vlan.detail, contains('Native VLAN mismatch'));
      expect(vlan.detail, contains('VLAN 99'));
    },
  );

  test('an HSRP virtual IP is accepted as the host gateway', () {
    final base = lab();
    final plan = base.copyWith(
      addressing: [
        for (final a in base.addressing)
          if (a.node == 'R1' && a.iface == 'Gi0/0')
            const InterfaceAddr(
              node: 'R1',
              iface: 'Gi0/0',
              ipCidr: '192.168.1.2/24',
            )
          else
            a,
      ],
      interfaces: const [
        InterfaceConfig(
          device: 'R1',
          iface: 'Gi0/0',
          standbyGroup: 1,
          standbyVirtualIp: '192.168.1.1',
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isTrue);
    final gw = v.ladder.firstWhere((s) => s.check == 'Gateway');
    expect(gw.detail, contains('192.168.1.1'));
  });

  test('typed static routes must cover the far subnet', () {
    final base = lab().copyWith(routing: 'none');
    final covered = base.copyWith(
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '192.168.2.0',
              prefixLength: 24,
              nextHop: '10.0.0.2',
            ),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '192.168.1.0',
              prefixLength: 24,
              nextHop: '10.0.0.1',
            ),
          ],
        ),
      ],
    );
    final ok = walk(covered);
    expect(ok.reachable, isTrue);
    final routing = ok.ladder.firstWhere((s) => s.check == 'Routing');
    expect(routing.detail, contains('Typed static routes cover both'));

    final missing = base.copyWith(
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '192.168.2.0',
              prefixLength: 24,
              nextHop: '10.0.0.2',
            ),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '172.16.0.0',
              prefixLength: 16,
              nextHop: '10.0.0.1',
            ),
          ],
        ),
      ],
    );
    final v = walk(missing);
    expect(v.reachable, isFalse);
    final blocked = v.ladder.firstWhere((s) => s.blocked);
    expect(blocked.check, 'Routing');
    expect(blocked.detail, contains('R2'));
    expect(blocked.detail, contains('192.168.1.0/24'));
    expect(
      blocked.fixes.join(' '),
      contains('ip route 192.168.1.0 255.255.255.0 10.0.0.1'),
    );
  });

  test('a missing forward route on the first router is blocked', () {
    final plan = lab().copyWith(
      routing: 'none',
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '172.16.0.0',
              prefixLength: 16,
              nextHop: '10.0.0.2',
            ),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(
              prefix: '192.168.1.0',
              prefixLength: 24,
              nextHop: '10.0.0.1',
            ),
          ],
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isFalse);
    final blocked = v.ladder.firstWhere((s) => s.blocked);
    expect(blocked.check, 'Routing');
    expect(blocked.detail, contains('R1'));
    expect(blocked.detail, contains('192.168.2.0/24'));
    expect(
      blocked.fixes.join(' '),
      contains('ip route 192.168.2.0 255.255.255.0 10.0.0.2'),
    );
  });

  test('a more-specific route through the wrong peer forms a modeled loop', () {
    final base = lab();
    final plan = base.copyWith(
      routing: 'none',
      nodes: [
        ...base.nodes,
        const NetNode(name: 'R3', type: 'router', model: '2911'),
      ],
      links: [
        for (final link in base.links)
          if (link.a != 'R2' || link.b != 'SW2') link,
        const NetLink(a: 'R2', aIf: 'Gi0/2', b: 'R3', bIf: 'Gi0/1'),
        const NetLink(a: 'R3', aIf: 'Gi0/0', b: 'SW2', bIf: 'Fa0/1'),
      ],
      addressing: [
        for (final row in base.addressing)
          if (row.node != 'R2' || row.iface != 'Gi0/0') row,
        const InterfaceAddr(node: 'R2', iface: 'Gi0/2', ipCidr: '10.0.0.5/30'),
        const InterfaceAddr(node: 'R3', iface: 'Gi0/1', ipCidr: '10.0.0.6/30'),
        const InterfaceAddr(
          node: 'R3',
          iface: 'Gi0/0',
          ipCidr: '192.168.2.1/24',
        ),
      ],
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(prefix: '192.168.2.0', nextHop: '10.0.0.2'),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R2',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(prefix: '192.168.1.0', nextHop: '10.0.0.1'),
            StaticRouteConfig(prefix: '192.168.2.0', nextHop: '10.0.0.6'),
            StaticRouteConfig(
              prefix: '192.168.2.10',
              prefixLength: 32,
              nextHop: '10.0.0.1',
            ),
          ],
        ),
        RoutingInstanceConfig(
          device: 'R3',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(prefix: '192.168.1.0', nextHop: '10.0.0.5'),
          ],
        ),
      ],
    );
    final verdict = walk(plan);
    expect(verdict.reachable, isFalse);
    final blocked = verdict.ladder.firstWhere((step) => step.blocked);
    expect(blocked.detail, contains('Forward static routing loop'));
    expect(blocked.detail, contains('R1 -> R2 -> R1'));
    expect(blocked.fixes, isEmpty);
    final reverse = TopologyReasoner.explain(
      plan: plan,
      from: 'PC2',
      to: 'PC1',
      target: 'ping test',
    );
    expect(reverse.reachable, isFalse);
    expect(
      reverse.ladder.firstWhere((step) => step.blocked).detail,
      contains('Return static routing loop'),
    );

    final mixed = plan.copyWith(
      routing: 'ospf',
      routingInstances: [
        for (final instance in plan.routingInstances)
          instance.copyWith(protocol: 'ospf'),
      ],
    );
    final mixedVerdict = walk(mixed);
    expect(mixedVerdict.reachable, isFalse);
    final mixedBlock = mixedVerdict.ladder.firstWhere((step) => step.blocked);
    expect(mixedBlock.detail, contains('Forward modeled routing loop'));
    expect(mixedBlock.detail, contains('R1 -> R2 -> R1'));
    final missing = plan.copyWith(
      routingInstances: [
        for (final instance in plan.routingInstances)
          if (instance.device == 'R2')
            instance.copyWith(
              staticRoutes: [
                for (final route in instance.staticRoutes)
                  if (route.prefix == '192.168.1.0') route,
              ],
            )
          else
            instance,
      ],
    );
    final missingStep = walk(missing).ladder.firstWhere((step) => step.blocked);
    expect(missingStep.atDevice, 'R2');
    expect(
      missingStep.fixes.join(' '),
      contains('192.168.2.0 255.255.255.0 10.0.0.6'),
    );
    expect(missingStep.fixes.join(' '), isNot(contains('10.0.0.1')));
  });

  group('paired discard cases with identical opening symptoms', () {
    NetworkIntent scenario(String? discardAt) {
      final base = lab();
      return base.copyWith(
        routing: 'none',
        nodes: [
          ...base.nodes,
          const NetNode(name: 'ControlA', type: 'pc', model: 'PC-PT'),
          const NetNode(name: 'ControlB', type: 'pc', model: 'PC-PT'),
        ],
        links: [
          ...base.links,
          const NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'ControlA', bIf: 'f0'),
          const NetLink(a: 'SW2', aIf: 'Fa0/3', b: 'ControlB', bIf: 'f0'),
        ],
        addressing: [
          ...base.addressing,
          const InterfaceAddr(
            node: 'ControlA',
            iface: 'f0',
            ipCidr: '192.168.1.11/24',
          ),
          const InterfaceAddr(
            node: 'ControlB',
            iface: 'f0',
            ipCidr: '192.168.2.11/24',
          ),
        ],
        routingInstances: [
          for (final (router, remote, hop) in [
            ('R1', '192.168.2', '10.0.0.2'),
            ('R2', '192.168.1', '10.0.0.1'),
          ])
            RoutingInstanceConfig(
              device: router,
              protocol: 'static',
              staticRoutes: [
                StaticRouteConfig(prefix: '$remote.0', nextHop: hop),
                if (discardAt == router)
                  StaticRouteConfig(
                    prefix: '$remote.10',
                    prefixLength: 32,
                    nextHop: 'Null0',
                  ),
              ],
            ),
        ],
      );
    }

    for (final (router, direction, destination) in [
      ('R1', 'Forward', '192.168.2.10'),
      ('R2', 'Return', '192.168.1.10'),
    ]) {
      test(
        '$direction discard chooses the /32 and preserves unaffected flows',
        () {
          final plan = scenario(router);
          final result = walk(plan);
          expect(result.reachable, isFalse);
          final blocked = result.ladder.firstWhere((step) => step.blocked);
          expect(blocked.atDevice, router);
          expect(
            blocked.detail,
            contains('$direction traffic to $destination'),
          );
          expect(blocked.detail, contains('route points to Null0'));
          expect(blocked.fixes, isEmpty);
          final lookup = ModeledRouteDecision.explain(
            plan,
            router,
            destination,
          );
          expect(lookup.discard, isTrue);
          expect(lookup.egress, isNull);
          expect(
            TopologyReasoner.explain(
              plan: plan,
              from: 'ControlA',
              to: 'ControlB',
              target: 'ping test',
            ).reachable,
            isTrue,
          );
        },
      );
    }
    test('the healthy control still forwards with no discard route', () {
      final healthy = scenario(null);
      expect(walk(healthy).reachable, isTrue);
      expect(
        ModeledRouteDecision.explain(healthy, 'R1', '192.168.2.10').discard,
        isFalse,
      );
    });
  });

  test('connected route beats an equal-prefix static discard', () {
    final plan = lab().copyWith(
      routingInstances: const [
        RoutingInstanceConfig(
          device: 'R1',
          protocol: 'static',
          staticRoutes: [
            StaticRouteConfig(prefix: '192.168.1.0', nextHop: 'Null0'),
          ],
        ),
      ],
    );
    final lookup = ModeledRouteDecision.explain(plan, 'R1', '192.168.1.10');
    expect(lookup.discard, isFalse);
    expect(
      NetworkIntent.ifaceKey(lookup.egress!),
      NetworkIntent.ifaceKey('Gi0/0'),
    );
    expect(lookup.explanation, contains('connected route takes precedence'));
  });

  test(
    'equal modeled OSPF next hops keep a single branch fault inconclusive',
    () {
      const links = [
        ('R1', 'Gi0/1', 'R2', 'Gi0/0', '10.0.0.1/30', '10.0.0.2/30'),
        ('R1', 'Gi0/2', 'R3', 'Gi0/0', '10.0.0.5/30', '10.0.0.6/30'),
        ('R2', 'Gi0/1', 'R4', 'Gi0/1', '10.0.0.9/30', '10.0.0.10/30'),
        ('R3', 'Gi0/1', 'R4', 'Gi0/2', '10.0.0.13/30', '10.0.0.14/30'),
        ('R1', 'Gi0/0', 'PC1', 'f0', '192.0.2.1/24', '192.0.2.10/24'),
        ('R4', 'Gi0/0', 'PC2', 'f0', '198.51.100.1/24', '198.51.100.10/24'),
      ];
      final plan = NetworkIntent(
        projectName: 'equal-cost-diamond',
        routing: 'ospf',
        nodes: [
          for (final n in ['R1', 'R2', 'R3', 'R4'])
            NetNode(name: n, type: 'router', model: '2911'),
          const NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
          const NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
        ],
        links: [
          for (final (a, ai, b, bi, _, _) in links)
            NetLink(a: a, aIf: ai, b: b, bIf: bi),
        ],
        addressing: [
          for (final (a, ai, b, bi, left, right) in links) ...[
            InterfaceAddr(node: a, iface: ai, ipCidr: left),
            InterfaceAddr(node: b, iface: bi, ipCidr: right),
          ],
        ],
        routingInstances: const [
          RoutingInstanceConfig(device: 'R1', protocol: 'ospf'),
          RoutingInstanceConfig(
            device: 'R2',
            protocol: 'ospf',
            staticRoutes: [
              StaticRouteConfig(
                prefix: '198.51.100.10',
                prefixLength: 32,
                nextHop: 'Null0',
              ),
            ],
          ),
          RoutingInstanceConfig(device: 'R3', protocol: 'ospf'),
          RoutingInstanceConfig(device: 'R4', protocol: 'ospf'),
        ],
      );
      final decision = ModeledRouteDecision.explain(
        plan,
        'R1',
        '198.51.100.10',
      );
      expect(decision.egress, isNull);
      expect(decision.explanation, contains('equal-cost alternatives'));
      final cli = DeviceCliSession(intent: plan, deviceName: 'R1')
        ..handle('enable');
      final routes = cli
          .handle('show ip route')
          .lines
          .where((line) => line.contains('198.51.100.0'))
          .join(' ');
      expect(routes, contains('via 10.0.0.2'));
      expect(routes, contains('via 10.0.0.6'));
      for (final typed in [true, false]) {
        final candidate = typed
            ? plan
            : plan.copyWith(
                routingInstances: plan.routingInstances
                    .where((r) => r.device == 'R2')
                    .toList(),
              );
        final inheritedDecision = ModeledRouteDecision.explain(
          candidate,
          'R1',
          '198.51.100.10',
        );
        expect(
          inheritedDecision.explanation,
          contains('equal-cost alternatives'),
        );
        final inheritedCli = DeviceCliSession(
          intent: candidate,
          deviceName: 'R1',
        )..handle('enable');
        final inheritedRoutes = inheritedCli
            .handle('show ip route')
            .lines
            .where((line) => line.contains('198.51.100.0'))
            .join(' ');
        expect(inheritedRoutes, contains('via 10.0.0.2'));
        expect(inheritedRoutes, contains('via 10.0.0.6'));
        for (final order in [
          candidate.links,
          candidate.links.reversed.toList(),
        ]) {
          final path = walk(candidate.copyWith(links: order));
          expect(path.reachable, isNull);
          expect(
            path.ladder.any(
              (step) => step.detail.contains('equal-cost alternatives'),
            ),
            isTrue,
          );
        }
      }
    },
  );

  test('an ACL that denies the flow blocks with a permit fix', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R2', iface: 'Gi0/1', aclIn: 'DENY_PC1'),
      ],
      accessLists: const [
        AccessListConfig(
          device: 'R2',
          name: 'DENY_PC1',
          extended: true,
          rules: [
            AclRule(
              action: 'deny',
              protocol: 'icmp',
              source: 'host 192.168.1.10',
              destination: 'host 192.168.2.10',
            ),
            AclRule(
              action: 'permit',
              protocol: 'ip',
              source: 'any',
              destination: 'any',
            ),
          ],
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isFalse);
    final blocked = v.ladder.firstWhere((s) => s.blocked);
    expect(blocked.check, 'ACL');
    expect(blocked.detail, contains('DENY_PC1'));
    expect(blocked.fixes.join(' '), contains('permit icmp'));
  });

  test('an ACL that permits the flow passes and is recorded', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R2', iface: 'Gi0/1', aclIn: 'ALLOW_PING'),
      ],
      accessLists: const [
        AccessListConfig(
          device: 'R2',
          name: 'ALLOW_PING',
          extended: true,
          rules: [
            AclRule(
              action: 'permit',
              protocol: 'icmp',
              source: 'any',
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
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isTrue);
    final acl = v.ladder.firstWhere((s) => s.check == 'ACL');
    expect(acl.blocked, isFalse);
    expect(acl.detail, contains('permits'));
  });

  test('an applied ACL missing from the plan is cannot-tell, not a pass', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R2', iface: 'Gi0/1', aclIn: 'MISSING'),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isNull);
    expect(v.ladder.last.check, 'ACL');
    expect(v.ladder.last.cannotTell, isTrue);
  });

  test('NAT on the path is reported as evidence, not a block', () {
    final plan = lab().copyWith(
      interfaces: const [
        InterfaceConfig(device: 'R1', iface: 'Gi0/0', natSide: 'inside'),
        InterfaceConfig(device: 'R1', iface: 'Gi0/1', natSide: 'outside'),
      ],
      natRules: const [
        NatRuleConfig(
          device: 'R1',
          kind: 'pat',
          inside: 'inside',
          outside: 'outside',
        ),
      ],
    );
    final v = walk(plan);
    expect(v.reachable, isTrue);
    final nat = v.ladder.firstWhere((s) => s.check == 'NAT');
    expect(nat.blocked, isFalse);
    expect(nat.detail, contains('R1'));
    expect(nat.detail, contains('pat NAT'));
  });

  test('a redundant switch triangle routes over the STP-forwarding path', () {
    const plan = NetworkIntent(
      projectName: 'triangle',
      nodes: [
        NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
        NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
        NetNode(name: 'SW3', type: 'switch', model: '2960-24TT'),
        NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
        NetNode(name: 'PC2', type: 'pc', model: 'PC-PT'),
      ],
      links: [
        NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'Fa0/2'),
        NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'SW2', bIf: 'Fa0/1'),
        NetLink(a: 'SW2', aIf: 'Fa0/2', b: 'SW3', bIf: 'Fa0/1'),
        NetLink(a: 'SW3', aIf: 'Fa0/2', b: 'SW1', bIf: 'Fa0/3'),
        NetLink(a: 'SW3', aIf: 'Fa0/3', b: 'PC2', bIf: 'f0'),
      ],
      addressing: [
        InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.5.10/24'),
        InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.5.20/24'),
      ],
    );
    final v = TopologyReasoner.explain(
      plan: plan,
      from: 'PC1',
      to: 'PC2',
      target: 'ping test',
    );
    expect(v.reachable, isTrue);
    expect(v.ladder.any((s) => s.check == 'STP' && s.blocked), isFalse);
    // The forwarding path avoids the STP-blocked SW2-SW3 link.
    expect(v.hopNodes, isNot(contains('SW2')));
  });
}
