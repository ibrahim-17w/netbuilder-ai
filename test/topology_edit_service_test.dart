import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/topology_edit_service.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  NetworkIntent plan() => NetworkIntent(
    projectName: 'multi-interface',
    nodes: const [
      NetNode(name: 'R1', type: 'router', model: '2911'),
      NetNode(name: 'SW1', type: 'switch'),
    ],
    links: const [
      NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1', dce: 'R1'),
    ],
    addressing: const [
      InterfaceAddr(
        node: 'R1',
        iface: 'g0/0',
        ipCidr: '192.168.1.1/24',
        ip6Cidr: '2001:db8:1::1/64',
      ),
      InterfaceAddr(node: 'R1', iface: 'g0/1', ipCidr: '10.0.0.1/30'),
      InterfaceAddr(node: 'SW1', iface: 'vlan1', ipCidr: '192.168.1.2/24'),
    ],
    security: const SecurityIntent(
      aaa: true,
      aaaServer: 'R1',
      aaaRouter: 'R1',
      vpnPeerA: 'R1',
    ),
    layout: const {'R1': Offset(20, 30), 'SW1': Offset(200, 30)},
    interfaces: const [
      InterfaceConfig(device: 'R1', iface: 'g0/1', shutdown: true),
      InterfaceConfig(device: 'SW1', iface: 'f0/1', mode: 'trunk'),
    ],
    routingInstances: const [
      RoutingInstanceConfig(device: 'R1', protocol: 'ospf', processId: 10),
    ],
    accessLists: const [AccessListConfig(device: 'R1', name: 'LAN')],
    natRules: const [
      NatRuleConfig(
        device: 'R1',
        kind: 'overload',
        inside: 'g0/0',
        outside: 'g0/1',
      ),
    ],
    wirelessProfiles: const [WirelessProfileConfig(device: 'R1', ssid: 'Lab')],
  );

  test('rename and primary address edit retain every other interface', () {
    final edited = TopologyEditService.editDevice(
      intent: plan(),
      oldName: 'R1',
      newName: 'Core',
      primaryIpv4: '192.168.1.254/24',
      fallbackInterface: 'g0/0',
    );

    expect(edited.addressing.map((a) => a.toJson()).toList(), [
      {
        'node': 'Core',
        'iface': 'g0/0',
        'ipCidr': '192.168.1.254/24',
        'ip6Cidr': '2001:db8:1::1/64',
      },
      {'node': 'Core', 'iface': 'g0/1', 'ipCidr': '10.0.0.1/30'},
      {'node': 'SW1', 'iface': 'vlan1', 'ipCidr': '192.168.1.2/24'},
    ]);
    expect(edited.links.single.a, 'Core');
    expect(edited.links.single.dce, 'Core');
    expect(edited.layout['Core'], const Offset(20, 30));
    expect(edited.layout.containsKey('R1'), isFalse);
    expect(edited.security.aaaServer, 'Core');
    expect(edited.security.aaaRouter, 'Core');
    expect(edited.security.vpnPeerA, 'Core');
    expect(edited.interfaces.first.device, 'Core');
    expect(edited.interfaces.first.shutdown, isTrue);
    expect(edited.interfaces.last.device, 'SW1');
    expect(edited.routingInstances.single.device, 'Core');
    expect(edited.routingInstances.single.processId, 10);
    expect(edited.accessLists.single.device, 'Core');
    expect(edited.natRules.single.device, 'Core');
    expect(edited.wirelessProfiles.single.device, 'Core');
  });

  test('clearing primary IPv4 keeps secondary IPv4 and IPv6 data', () {
    final edited = TopologyEditService.editDevice(
      intent: plan(),
      oldName: 'R1',
      newName: 'R1',
      primaryIpv4: '',
      fallbackInterface: 'g0/0',
    );

    expect(edited.addressing.map((a) => a.toJson()).toList(), [
      {
        'node': 'R1',
        'iface': 'g0/0',
        'ipCidr': '',
        'ip6Cidr': '2001:db8:1::1/64',
      },
      {'node': 'R1', 'iface': 'g0/1', 'ipCidr': '10.0.0.1/30'},
      {'node': 'SW1', 'iface': 'vlan1', 'ipCidr': '192.168.1.2/24'},
    ]);
  });

  test(
    'editing a chosen WAN interface retains /30 and leaves LAN untouched',
    () {
      final edited = TopologyEditService.editDevice(
        intent: plan(),
        oldName: 'R1',
        newName: 'R1',
        primaryIpv4: '10.0.0.2',
        interfaceName: 'g0/1',
        fallbackInterface: 'g0/0',
      );
      expect(edited.addressing[0].ipCidr, '192.168.1.1/24');
      expect(edited.addressing[1].ipCidr, '10.0.0.2/30');
      expect(TopologyEditService.resolveIpv4Edit('10.0.0.2', ''), isNull);
    },
  );

  test('auto-wire counts an existing connected selection without changes', () {
    final initial = plan();
    final result = TopologyEditService.autoWire(initial, {'R1', 'SW1'});
    expect(result.intent, same(initial));
    expect(result.notConnected, isEmpty);
    expect(result.added, isEmpty);
  });

  test('auto-wire joins two wired components with just one new cable', () {
    final initial = plan().copyWith(
      nodes: const [
        NetNode(name: 'R1', type: 'router', model: '2911'),
        NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
        NetNode(name: 'R2', type: 'router', model: '2911'),
        NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
      ],
      links: const [
        NetLink(
          a: 'R1',
          aIf: 'GigabitEthernet0/0',
          b: 'SW1',
          bIf: 'FastEthernet0/1',
        ),
        NetLink(
          a: 'R2',
          aIf: 'GigabitEthernet0/0',
          b: 'SW2',
          bIf: 'FastEthernet0/1',
        ),
      ],
    );
    final result = TopologyEditService.autoWire(initial, {
      'R1',
      'SW1',
      'R2',
      'SW2',
    });
    expect(result.notConnected, isEmpty);
    expect(result.added, hasLength(1));
    expect(result.intent.links.take(2), initial.links);
  });

  testWidgets(
    'device panel edits only the chosen interface and keeps its mask',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      NetworkIntent? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            intent: plan(),
            onIntentSaved: (intent) async => saved = intent,
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).onNodeTap!(
        'R1',
      );
      await tester.pumpAndSettle();
      expect(find.text('Review OSPF on R1'), findsOneWidget);
      expect(find.text('Enable OSPF'), findsNothing);
      expect(find.text('Review g0/1 on R1'), findsOneWidget);

      await tester.tap(find.text('Edit device'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('g0/1').last);
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'IPv4 address / CIDR',
      );
      expect(tester.widget<TextField>(field).controller!.text, '10.0.0.1/30');
      await tester.enterText(field, '10.0.0.2');
      await tester.tap(find.text('Save device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved?.addressing[0].ipCidr, '192.168.1.1/24');
      expect(saved?.addressing[1].ipCidr, '10.0.0.2/30');
    },
  );

  test('adds a primary address when the device had none', () {
    final edited = TopologyEditService.editDevice(
      intent: plan().copyWith(addressing: const []),
      oldName: 'R1',
      newName: 'R1',
      primaryIpv4: '192.168.1.1/24',
      fallbackInterface: 'g0/0',
    );
    expect(edited.addressing.single.iface, 'g0/0');
    expect(edited.addressing.single.ipCidr, '192.168.1.1/24');
  });
}
