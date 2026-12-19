import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

NetworkIntent buildIntent() => NetworkIntent(
  projectName: 'cli-persistence',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'R2', bIf: 'Gi0/1'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
    InterfaceAddr(node: 'R2', iface: 'Gi0/1', ipCidr: '10.0.0.2/30'),
  ],
  routing: 'none',
);

DeviceCliSession session(String device) =>
    DeviceCliSession(intent: buildIntent(), deviceName: device);

String joined(CliReply reply) => reply.lines.join('\n');

void main() {
  group('VLAN commands persist into the plan', () {
    test('vlan adds the id to plan.vlans and no vlan removes it', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('vlan 10');
      s.handle('name SALES');
      s.handle('exit');
      final added = s.handle('vlan 20');
      expect(added.lines, isEmpty);
      expect(s.intent.vlans, [10, 20]);

      s.handle('exit');
      final again = s.handle('vlan 20');
      expect(again.updatedIntent, isNull);
      s.handle('exit');

      final removed = s.handle('no vlan 10');
      expect(removed.updatedIntent, isNotNull);
      expect(removed.updatedIntent!.vlans, [20]);
      expect(s.intent.vlans, [20]);
    });
  });

  group('static routes persist into typed routing instances', () {
    test('ip route adds a StaticRouteConfig and no ip route removes it', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip route 192.168.2.0 255.255.255.0 10.0.0.2');
      s.handle('ip route 172.16.0.0 255.255.0.0 10.0.0.2 5');

      final inst = s.intent.routingInstanceFor('R1');
      expect(inst, isNotNull);
      expect(inst!.protocol, 'static');
      expect(inst.staticRoutes, hasLength(2));
      final first = inst.staticRoutes.firstWhere(
        (r) => r.prefix == '192.168.2.0',
      );
      expect(first.prefixLength, 24);
      expect(first.nextHop, '10.0.0.2');
      final second = inst.staticRoutes.firstWhere(
        (r) => r.prefix == '172.16.0.0',
      );
      expect(second.prefixLength, 16);
      expect(second.administrativeDistance, 5);

      final removed = s.handle(
        'no ip route 192.168.2.0 255.255.255.0 10.0.0.2',
      );
      expect(removed.updatedIntent, isNotNull);
      final after = s.intent.routingInstanceFor('R1')!;
      expect(after.staticRoutes.map((r) => r.prefix), ['172.16.0.0']);
    });

    test('CIDR form is accepted and the session still shows the line', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      final reply = s.handle('ip route 192.168.3.0/24 10.0.0.2');
      expect(reply.updatedIntent, isNotNull);
      final route = s.intent.routingInstanceFor('R1')!.staticRoutes.single;
      expect(route.prefix, '192.168.3.0');
      expect(route.prefixLength, 24);
      expect(route.nextHop, '10.0.0.2');

      s.handle('end');
      final run = s.handle('show running-config').lines;
      expect(run, contains('ip route 192.168.3.0/24 10.0.0.2'));
    });
  });

  group('routing process commands persist into typed instances', () {
    test('router ospf and network build an OSPF instance with areas', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('router ospf 1');
      expect(s.prompt, 'R1(config-router)#');
      final net = s.handle('network 10.0.0.0 0.0.0.3 area 0');
      expect(net.updatedIntent, isNotNull);
      s.handle('network 192.168.1.0 0.0.0.255 area 0');

      final inst = s.intent.routingInstanceFor('R1')!;
      expect(inst.protocol, 'ospf');
      expect(inst.processId, 1);
      expect(inst.networks, [
        '10.0.0.0 0.0.0.3 area 0',
        '192.168.1.0 0.0.0.255 area 0',
      ]);
      expect(inst.ospfAreas, [0]);
    });

    test('router eigrp records the autonomous system and networks', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('router eigrp 100');
      s.handle('network 192.168.1.0');

      final inst = s.intent.routingInstanceFor('R1')!;
      expect(inst.protocol, 'eigrp');
      expect(inst.autonomousSystem, 100);
      expect(inst.networks, ['192.168.1.0']);
    });
  });

  group('ACL commands persist into typed access lists', () {
    test('numbered standard ACL becomes an AccessListConfig', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      final reply = s.handle('access-list 10 permit 192.168.1.0 0.0.0.255');
      expect(reply.updatedIntent, isNotNull);

      final acl = s.intent.accessLists.single;
      expect(acl.device, 'R1');
      expect(acl.name, '10');
      expect(acl.extended, isFalse);
      expect(acl.rules, hasLength(1));
      final rule = acl.rules.single;
      expect(rule.action, 'permit');
      expect(rule.source, '192.168.1.0 0.0.0.255');
      expect(rule.destination, 'any');
    });

    test('named extended ACL rules are parsed, deduped and removable', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      final open = s.handle('ip access-list extended LAB');
      expect(open.updatedIntent, isNotNull);
      expect(s.prompt, 'R1(config-acl)#');

      s.handle('permit tcp any any eq 80');
      s.handle('permit tcp any any eq 80');
      s.handle('deny ip any any');

      var acl = s.intent.accessLists.single;
      expect(acl.name, 'LAB');
      expect(acl.extended, isTrue);
      expect(acl.rules, hasLength(2));
      final tcp = acl.rules.first;
      expect(tcp.action, 'permit');
      expect(tcp.protocol, 'tcp');
      expect(tcp.source, 'any');
      expect(tcp.destination, 'any');
      expect(tcp.eqPort, '80');
      final deny = acl.rules.last;
      expect(deny.action, 'deny');
      expect(deny.protocol, 'ip');

      final removed = s.handle('no permit tcp any any eq 80');
      expect(removed.updatedIntent, isNotNull);
      acl = s.intent.accessLists.single;
      expect(acl.rules, hasLength(1));
      expect(acl.rules.single.action, 'deny');
    });
  });

  group('wrong commands and suggestions stay intact', () {
    test('wrong command still gets an error and a suggested fix', () {
      final s = session('R1');
      final wrong = s.assess('show ip rute');
      expect(
        wrong.suggestions.map((fix) => fix.command),
        contains('show ip route'),
      );
      final reply = s.handle('show ip rute');
      expect(joined(reply), contains('Invalid input'));
    });

    test('wrong config command stays rejected without changing the plan', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      final before = s.intent;
      final reply = s.handle('ip adress 10.0.0.1 255.255.255.0');
      expect(joined(reply), contains('Invalid input'));
      expect(reply.updatedIntent, isNull);
      expect(identical(s.intent, before), isTrue);
      expect(
        s.assess('ip adress 10.0.0.1 255.255.255.0').suggestions,
        isNotEmpty,
      );
    });
  });
}
