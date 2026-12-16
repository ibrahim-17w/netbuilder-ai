import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';

/// Briefs populate the typed per-device config the brief actually
/// states, and the Cisco adapter renders it in preference to the
/// global derivations.
void main() {
  group('typed config from a brief', () {
    test('shutdown and access vlan scoped by the named device', () {
      final plan = NetworkIntent.parseSimple(
        'typed-brief',
        '1 router 2 switches 4 pcs, shutdown Fa0/3 on SW1 and put SW1 '
            'Fa0/2 in vlan 20',
      );
      final shutdown = plan.interfaces.where(
        (c) => c.device == 'SW1' && c.shutdown == true,
      );
      expect(shutdown, isNotEmpty);
      expect(shutdown.first.iface.toLowerCase(), contains('fa0/3'));
      final access = plan.interfaces.where(
        (c) => c.device == 'SW1' && c.accessVlan == 20,
      );
      expect(access, isNotEmpty);
      expect(access.first.mode, 'access');

      final rendered = CiscoAdapter.render(plan)['SW1'] ?? '';
      expect(rendered, contains('switchport access vlan 20'));
    });

    test('ospf area from the brief reaches every router instance', () {
      final plan = NetworkIntent.parseSimple(
        'typed-brief',
        '2 routers 1 switch 2 pcs, ospf area 2',
      );
      expect(plan.routing, 'ospf');
      expect(plan.routingInstances, hasLength(2));
      expect(
        plan.routingInstances.every((r) => r.ospfAreas.contains(2)),
        isTrue,
      );
      final rendered = CiscoAdapter.render(plan);
      expect(rendered['R1'], contains('area 2'));
      expect(rendered['R2'], contains('area 2'));
    });

    test('bgp autonomous system from the brief', () {
      final plan = NetworkIntent.parseSimple(
        'typed-brief',
        '2 routers 1 switch 2 pcs, bgp as 65010',
      );
      expect(plan.routingInstances, hasLength(2));
      expect(
        plan.routingInstances.every((r) => r.autonomousSystem == 65010),
        isTrue,
      );
      expect(CiscoAdapter.render(plan)['R1'], contains('router bgp 65010'));
    });

    test('a named static route lands on that router only', () {
      final plan = NetworkIntent.parseSimple(
        'typed-brief',
        'static route 192.168.9.0/24 via 10.0.0.2 on R1, '
            '2 routers 1 switch 2 pcs',
      );
      final r1 = plan.routingInstanceFor('R1');
      expect(r1, isNotNull);
      expect(r1!.staticRoutes.single.prefix, '192.168.9.0');
      expect(r1.staticRoutes.single.nextHop, '10.0.0.2');
      expect(plan.routingInstanceFor('R2')?.staticRoutes ?? const [], isEmpty);
      expect(
        CiscoAdapter.render(plan)['R1'],
        contains('ip route 192.168.9.0 255.255.255.0 10.0.0.2'),
      );
    });

    test('an action with no device named is not guessed at', () {
      final plan = NetworkIntent.parseSimple(
        'typed-brief',
        '1 router 1 switch 2 pcs, shutdown Fa0/3',
      );
      expect(plan.interfaces, isEmpty);
    });
  });
}
