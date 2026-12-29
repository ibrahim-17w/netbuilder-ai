import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/modeled_route_decision.dart';
import 'package:net_builder/services/ios_route_pair_evidence.dart';

NetworkIntent parallelPlan() => NetworkIntent(
  projectName: 'parallel lab',
  routing: 'ospf',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'R2', bIf: 'Gi0/0'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/0', ipCidr: '10.0.0.2/30'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.5/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.6/30'),
    InterfaceAddr(node: 'R2', iface: 'Lo0', ipCidr: '192.0.2.1/24'),
  ],
  routingInstances: const [
    RoutingInstanceConfig(
      device: 'R1',
      protocol: 'ospf',
      ospfInterfaceAreas: {'Gi0/0': 0},
    ),
    RoutingInstanceConfig(
      device: 'R2',
      protocol: 'ospf',
      ospfInterfaceAreas: {'Gi0/0': 0, 'Lo0': 0},
    ),
  ],
);
void main() {
  const route = 'ip route 192.0.2.0 255.255.255.0 10.0.0.6 200';
  test(
    'floating static survives OSPF and takes over only while primary is down',
    () {
      final cli = DeviceCliSession(intent: parallelPlan(), deviceName: 'R1')
        ..handle('enable')
        ..handle('conf t');
      final saved = cli.handle(route).updatedIntent!;
      expect(saved.routingInstanceFor('R1')!.protocol, 'ospf');
      final s = DeviceCliSession(
        intent: NetworkIntent.fromJson(saved.toJson()),
        deviceName: 'R1',
      )..handle('enable');
      String table() => s
          .handle('show ip route')
          .lines
          .where((l) => l.contains('192.0.2.0'))
          .join(' ');
      expect(table(), contains('[110/2] via 10.0.0.2'));
      expect(s.handle('show running-config').lines.join(' '), contains(route));
      for (final cmd in ['conf t', 'interface Gi0/0', 'shutdown', 'end']) {
        s.handle(cmd);
      }
      expect(table(), contains('[200/0] via 10.0.0.6'));
      expect(
        ModeledRouteDecision.explain(s.intent, 'R1', '192.0.2.7').egress,
        'gigabitethernet0/1',
      );
      for (final cmd in ['conf t', 'interface Gi0/1', 'shutdown', 'end']) {
        s.handle(cmd);
      }
      expect(table(), isEmpty);
      for (final cmd in ['conf t', 'interface Gi0/0', 'no shutdown', 'end']) {
        s.handle(cmd);
      }
      expect(table(), contains('[110/2] via 10.0.0.2'));
    },
  );
  test('simulated route table retains both modeled equal-cost OSPF hops', () {
    final base = parallelPlan();
    final plan = base.copyWith(
      routingInstances: [
        for (final router in base.routingInstances)
          router.copyWith(
            ospfInterfaceAreas: {...router.ospfInterfaceAreas, 'Gi0/1': 0},
            staticRoutes: router.device == 'R1'
                ? const [
                    StaticRouteConfig(
                      prefix: '192.0.2.0',
                      nextHop: '10.0.0.6',
                      administrativeDistance: 200,
                    ),
                  ]
                : const [],
          ),
      ],
    );
    final cli = DeviceCliSession(intent: plan, deviceName: 'R1')
      ..handle('enable');
    final table = cli
        .handle('show ip route')
        .lines
        .where((line) => line.contains('192.0.2.0'))
        .join(' ');
    expect(table, contains('[110/2] via 10.0.0.2'));
    expect(table, contains('[110/2] via 10.0.0.6'));
    expect(table, isNot(contains('[200/0]')));
    expect(
      ModeledRouteDecision.explain(plan, 'R1', '192.0.2.9').egress,
      isNull,
    );
  });

  test(
    'address-specific CLI lookup chooses longest prefix and names discard',
    () {
      final base = parallelPlan();
      final plan = base.copyWith(
        routingInstances: [
          for (final router in base.routingInstances)
            if (router.device == 'R1')
              router.copyWith(
                staticRoutes: const [
                  StaticRouteConfig(
                    prefix: '192.0.2.7',
                    prefixLength: 32,
                    nextHop: 'Null0',
                  ),
                ],
              )
            else
              router,
        ],
      );
      final cli = DeviceCliSession(intent: plan, deviceName: 'R1')
        ..handle('enable');
      final discarded = cli.handle('sh ip ro 192.0.2.7').lines.join(' ');
      final forwarded = cli.handle('show ip route 192.0.2.8').lines.join(' ');
      final right = DeviceCliSession(intent: plan, deviceName: 'R2')
        ..handle('enable');
      final forwardText = cli
          .handle('show ip route 192.0.2.7')
          .lines
          .join('\n');
      final returnText = right
          .handle('show ip route 10.0.0.1')
          .lines
          .join('\n');
      final compared = IosRoutePairEvidence.reply(
        'Flow: R1 10.0.0.1 -> R2 192.0.2.7\n'
        'R1#show ip route 192.0.2.7\n$forwardText\n'
        'R2#show ip route 10.0.0.1\n$returnText',
        arabic: false,
      );
      expect(compared, contains('forward lookup selects a discard'));
      expect(compared, contains('forwarding is not proved'));
      expect(discarded, contains('Routing entry for 192.0.2.7/32'));
      expect(discarded, contains('via Null0'));
      expect(discarded, contains('live forwarding is not verified'));
      expect(forwarded, contains('Routing entry for 192.0.2.0/24'));
      expect(forwarded, contains('10.0.0.2'));
      expect(forwarded, isNot(contains('Null0')));
      expect(
        cli.handle('show ip route 192.0.2.999').lines.single,
        contains('Expected an IPv4'),
      );
      expect(
        cli.handle('show ip route 203.0.113.9').lines.last,
        contains('No matching route'),
      );
    },
  );

  test('CIDR display survives reload without duplicating a floating route', () {
    const cidrRoute = 'ip route 192.0.2.0/24 10.0.0.6 200';
    final configure = DeviceCliSession(intent: parallelPlan(), deviceName: 'R1')
      ..handle('enable')
      ..handle('conf t')
      ..handle(route)
      ..handle(cidrRoute);
    final s = DeviceCliSession(
      intent: NetworkIntent.fromJson(configure.intent.toJson()),
      deviceName: 'R1',
    )..handle('enable');
    List<String> routesInConfig() => s
        .handle('show running-config')
        .lines
        .where((line) => line.startsWith('ip route '))
        .toList();
    expect(routesInConfig(), [cidrRoute]);
    s.handle('conf t');
    expect(s.handle('no $route').updatedIntent, isNotNull);
    s.handle('end');
    expect(routesInConfig(), isEmpty);
  });

  test('adding the first typed static does not replace legacy OSPF', () {
    final s =
        DeviceCliSession(
            intent: parallelPlan().copyWith(routingInstances: []),
            deviceName: 'R1',
          )
          ..handle('enable')
          ..handle('conf t');
    expect(
      s.handle(route).updatedIntent!.routingInstanceFor('R1')!.protocol,
      'ospf',
    );
    s.handle('end');
    expect(
      s.handle('show ip ospf neighbor').lines.join(' '),
      contains('FULL/'),
    );
  });
  test(
    'same prefix distinct next hops retained; removal is exact; malformed AD rejected',
    () {
      final s = DeviceCliSession(intent: parallelPlan(), deviceName: 'R1')
        ..handle('enable')
        ..handle('conf t');
      s.handle(route);
      s.handle('ip route 192.0.2.0 255.255.255.0 10.0.0.2 9');
      expect(s.intent.routingInstanceFor('R1')!.staticRoutes.length, 2);
      s.handle('no $route');
      expect(
        s.intent.routingInstanceFor('R1')!.staticRoutes.single.nextHop,
        '10.0.0.2',
      );
      expect(
        s
            .handle('ip route 192.0.2.0 255.255.255.0 10.0.0.2 bananas')
            .updatedIntent,
        isNull,
      );
    },
  );
}
