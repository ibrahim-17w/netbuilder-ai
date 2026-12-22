import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

void main() {
  test('saved startup stays unchanged until save and reload restores it', () {
    final session = DeviceCliSession(intent: _planForStart(), deviceName: 'R1');
    session.handle('enable');
    session.handle('configure terminal');
    session.handle('hostname SavedRouter');
    session.handle('end');
    session.handle('copy running-config startup-config');
    session.handle('configure terminal');
    session.handle('hostname DraftRouter');
    session.handle('end');
    expect(
      session.handle('show running-config').lines.join('\n'),
      contains('hostname DraftRouter'),
    );
    expect(
      session.handle('show startup-config').lines.join('\n'),
      contains('hostname SavedRouter'),
    );
    session.handle('reload');
    expect(session.prompt, 'SavedRouter>');
  });

  test('configured IPv6 and native VLAN appear in normal diagnostics', () {
    final plan = NetworkIntent(
      projectName: 'diagnostics',
      nodes: const [
        NetNode(name: 'SW1', type: 'switch', model: '2960'),
        NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
      ],
      links: const [NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'PC1', bIf: 'f0')],
      addressing: const [
        InterfaceAddr(
          node: 'PC1',
          iface: 'f0',
          ipCidr: '192.168.20.10/24',
          ip6Cidr: '2001:db8:20::10/64',
        ),
      ],
      routing: 'none',
      interfaces: const [
        InterfaceConfig(
          device: 'SW1',
          iface: 'Fa0/1',
          mode: 'trunk',
          nativeVlan: 20,
        ),
      ],
    );
    final sw = DeviceCliSession(intent: plan, deviceName: 'SW1');
    sw.handle('enable');
    expect(
      sw.handle('show interfaces trunk').lines,
      contains(matches(r'trunking\s+20$')),
    );
    expect(
      sw.handle('show interfaces switchport').lines,
      contains(matches(r'Trunking Native Mode VLAN: 20\b')),
    );
    final host = DeviceCliSession(intent: plan, deviceName: 'PC1');
    expect(
      host.handle('ipconfig /all').lines,
      contains(matches(r'^\s+IPv6 Address\.+: 2001:db8:20::10$')),
    );
  });

  test(
    'router DHCP picks the matching pool, allocates unique leases and reports release',
    () {
      const dhcp = {
        'addressing': {'mode': 'dhcp'},
      };
      final plan = NetworkIntent(
        projectName: 'two-lan',
        nodes: const [
          NetNode(
            name: 'R1',
            type: 'router',
            model: '2911',
            serviceRules: {
              'dhcp': {'mode': 'server'},
            },
          ),
          NetNode(name: 'PC1', type: 'pc', serviceRules: dhcp),
          NetNode(name: 'PC2', type: 'pc', serviceRules: dhcp),
          NetNode(name: 'STATIC', type: 'pc'),
        ],
        links: const [],
        addressing: const [
          InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
          InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '192.168.2.1/24'),
          InterfaceAddr(node: 'STATIC', iface: 'f0', ipCidr: '192.168.2.2/24'),
          InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.2.17/24'),
          InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.2.18/24'),
        ],
        routing: 'none',
      );
      final pc1 = DeviceCliSession(intent: plan, deviceName: 'PC1');
      final pc2 = DeviceCliSession(intent: plan, deviceName: 'PC2');
      final router = DeviceCliSession(intent: plan, deviceName: 'R1');
      router.handle('enable');
      expect(pc1.handle('ipconfig /renew').lines, isEmpty);
      expect(pc2.handle('ipconfig /renew').lines, isEmpty);
      expect(pc1.handle('ipconfig').lines.join('\n'), contains('192.168.2.3'));
      expect(pc2.handle('ipconfig').lines.join('\n'), contains('192.168.2.4'));
      final first = router.handle('show ip dhcp binding').lines.join('\n');
      expect(first, contains('192.168.2.3'));
      expect(first, contains('192.168.2.4'));
      expect(
        router.handle('show ip dhcp pool').lines.join('\n'),
        contains('Leased addresses               : 2'),
      );
      pc1.handle('ipconfig /release');
      final second = router.handle('show ip dhcp binding').lines.join('\n');
      expect(second, isNot(contains('192.168.2.3')));
      expect(second, contains('192.168.2.4'));
    },
  );

  test('OSPF explicit interface areas round-trip and do not collapse', () {
    const config = RoutingInstanceConfig(
      device: 'R1',
      protocol: 'ospf',
      processId: 10,
      ospfAreas: [0, 12],
      ospfInterfaceAreas: {'GigabitEthernet0/0': 0, 'Gi0/1': 12},
    );
    expect(RoutingInstanceConfig.fromJson(config.toJson()), config);
    final plan = NetworkIntent(
      projectName: 'multi-area',
      nodes: const [NetNode(name: 'R1', type: 'router', model: '2911')],
      links: const [],
      addressing: const [
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
        InterfaceAddr(node: 'R1', iface: 'Gi0/1', ipCidr: '192.168.2.1/24'),
      ],
      routing: 'ospf',
      routingInstances: const [config],
    );
    final console = DeviceCliSession(intent: plan, deviceName: 'R1');
    console.handle('enable');
    final interfaces = console
        .handle('show ip ospf interface')
        .lines
        .join('\n');
    expect(interfaces, contains('192.168.1.1/24, Area 0'));
    expect(interfaces, contains('192.168.2.1/24, Area 12'));
    final rendered = CiscoAdapter.render(plan)['R1']!;
    expect(rendered, contains('network 192.168.1.1 0.0.0.0 area 0'));
    expect(rendered, contains('network 192.168.2.1 0.0.0.0 area 12'));
    final ambiguous = CiscoAdapter.render(
      plan.copyWith(
        routingInstances: [config.copyWith(ospfInterfaceAreas: const {})],
      ),
    )['R1']!;
    expect(ambiguous, contains('assign an OSPF area explicitly'));
    expect(ambiguous, isNot(contains('network 192.168.2.0 0.0.0.255 area 0')));
  });
}

NetworkIntent _planForStart() => NetworkIntent(
  projectName: 'Startup',
  routing: 'none',
  links: const [],
  addressing: const [],
  nodes: const [NetNode(name: 'R1', type: 'router', model: '2911')],
);
