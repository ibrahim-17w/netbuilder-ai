import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

NetworkIntent topology() => NetworkIntent(
  projectName: 'two LAN teaching lab',
  routing: 'none',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(
      name: 'A',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
    NetNode(
      name: 'B',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
    NetNode(
      name: 'C',
      type: 'pc',
      serviceRules: {
        'addressing': {'mode': 'dhcp'},
      },
    ),
  ],
  links: const [
    NetLink(a: 'A', aIf: 'f0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'B', aIf: 'f0', b: 'SW1', bIf: 'Fa0/2'),
    NetLink(a: 'C', aIf: 'f0', b: 'SW1', bIf: 'Fa0/5'),
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/3'),
    NetLink(a: 'R1', aIf: 'Gi0/1', b: 'SW1', bIf: 'Fa0/4'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.10.1/29'),
    InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '10.0.20.1/29'),
  ],
  interfaces: const [
    InterfaceConfig(device: 'SW1', iface: 'Fa0/1', accessVlan: 10),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/2', accessVlan: 20),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/3', accessVlan: 10),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/4', accessVlan: 20),
    InterfaceConfig(device: 'SW1', iface: 'Fa0/5', accessVlan: 30),
  ],
);
String result(DeviceCliSession s, String cmd) => s.handle(cmd).lines.join('\n');
void main() {
  test(
    'MAC filters match actual access VLAN and one port, not every dynamic entry',
    () {
      final s = DeviceCliSession(intent: topology(), deviceName: 'SW1')
        ..handle('enable');
      expect(
        result(s, 'show mac address-table static'),
        isNot(contains('DYNAMIC')),
      );
      expect(
        result(
          s,
          'show mac address-table interface FastEthernet0/2',
        ).split('\n').where((l) => l.contains('DYNAMIC')).length,
        1,
      );
      final rows = result(
        s,
        'show mac address-table vlan 20',
      ).split('\n').where((l) => l.contains('DYNAMIC')).toList();
      final address = rows
          .firstWhere((row) => row.contains('Fa0/2'))
          .trim()
          .split(RegExp(r'\s+'))[1];
      final exact = result(s, 'show mac address-table address $address');
      expect(exact, contains('Fa0/2'));
      expect(exact, isNot(contains('Fa0/1')));
      expect(
        result(s, 'show mac address-table address not-a-mac'),
        contains('Invalid'),
      );
      expect(rows.length, 2);
      expect(rows.every((l) => l.startsWith('20')), isTrue);
    },
  );
  test(
    'STP filters return one participating port or an explicit modeling limit',
    () {
      final s = DeviceCliSession(intent: topology(), deviceName: 'SW1')
        ..handle('enable');
      final p = result(s, 'show spanning-tree interface Fa0/2');
      expect(p, contains('Fa0/2'));
      expect(p, isNot(contains('Fa0/1')));
      expect(result(s, 'show spanning-tree vlan 20'), contains('Fa0/2'));
      expect(result(s, 'show spanning-tree vlan 20'), isNot(contains('Fa0/1')));
      expect(
        result(s, 'show spanning-tree vlan 999'),
        contains('not configured'),
      );
      expect(result(s, 'show spanning-tree vlan 20'), contains('No separate'));
      expect(result(s, 'show spanning-tree summary'), contains('Forwarding'));
      expect(
        result(s, 'show spanning-tree inconsistentports'),
        contains('not modeled'),
      );
    },
  );
  test(
    'two typed pools survive a saved lab round trip and really drive leases across VLANs',
    () {
      final r = DeviceCliSession(intent: topology(), deviceName: 'R1')
        ..handle('enable')
        ..handle('configure terminal');
      for (final cmd in [
        'ip dhcp pool USERS',
        'network 10.0.10.0 255.255.255.248',
        'default-router 10.0.10.1',
        'dns-server 10.0.10.6',
        'domain-name staff.lab',
        'lease 0 1',
        'exit',
        'ip dhcp pool GUEST',
        'network 10.0.20.0 255.255.255.248',
        'default-router 10.0.20.1',
        'dns-server 10.0.20.6',
        'exit',
        'ip dhcp pool USERS',
        'dns-server 10.0.10.5',
      ]) {
        expect(result(r, cmd), isEmpty, reason: cmd);
      }
      expect(
        result(r, 'network 10.0.10.0 255.0.255.0'),
        contains('contiguous'),
      );
      expect(result(r, 'end'), isEmpty);
      final restored = NetworkIntent.fromJson(r.intent.toJson());
      final router = DeviceCliSession(intent: restored, deviceName: 'R1')
        ..handle('enable');
      final both = result(router, 'show ip dhcp pool');
      expect(both, contains('Pool USERS'));
      expect(both, contains('Pool GUEST'));
      expect(
        result(router, 'show ip dhcp pool GUEST'),
        isNot(contains('staff.lab')),
      );
      final pcA = DeviceCliSession(intent: restored, deviceName: 'A'),
          pcB = DeviceCliSession(intent: restored, deviceName: 'B'),
          pcC = DeviceCliSession(intent: restored, deviceName: 'C');
      expect(result(pcA, 'ipconfig /renew'), isEmpty);
      expect(result(pcB, 'ipconfig /renew'), isEmpty);
      expect(result(pcC, 'ipconfig /renew'), contains('no DHCP pool'));
      final a = result(pcA, 'ipconfig /all'), b = result(pcB, 'ipconfig');
      for (final field in [
        '10.0.10.2',
        '10.0.10.1',
        '10.0.10.5',
        'staff.lab',
      ]) {
        expect(a, contains(field));
      }
      expect(b, contains('10.0.20.2'));
      expect(b, contains('10.0.20.6'));
      expect(result(router, 'show ip dhcp binding'), contains('10.0.10.2'));
      expect(result(router, 'show ip dhcp binding'), contains('10.0.20.2'));
      expect(result(pcA, 'ipconfig /release'), isEmpty);
      expect(
        result(router, 'show ip dhcp binding'),
        isNot(contains('10.0.10.2')),
      );
      expect(
        result(router, 'show running-config'),
        contains('ip dhcp pool GUEST'),
      );
    },
  );
}
