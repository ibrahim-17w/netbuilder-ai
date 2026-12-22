import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:net_builder/widgets/packet_tracer_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Batch editor lab',
  vlans: [10, 20],
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'Gi0/0',
      b: 'SW1',
      bIf: 'Gi0/1',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '192.168.1.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(
      node: 'PC1',
      iface: 'f0',
      ipCidr: '192.168.1.1/24',
      ip6Cidr: '2001:db8:0:0::1/64',
    ),
  ],
  interfaces: [
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/1',
      mode: 'access',
      accessVlan: 10,
      description: 'Keep',
    ),
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/2',
      mode: 'access',
      accessVlan: 10,
    ),
    InterfaceConfig(
      device: 'SW1',
      iface: 'Gi0/1',
      mode: 'trunk',
      trunkAllowedVlans: [10, 20],
    ),
    InterfaceConfig(device: 'R1', iface: 'Gi0/0', mode: 'routed'),
  ],
);
Future<void> start(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
  );
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String label) async {
  await t.tap(find.byTooltip('More actions'));
  await t.pumpAndSettle();
  final action = find.text(label);
  await t.ensureVisible(action);
  await t.tap(action);
  await t.pumpAndSettle();
}

NetworkIntent current(WidgetTester t) =>
    t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).intent;

void main() {
  testWidgets(
    'Add & Wire previews two actual free ports; Cancel and Undo are atomic',
    (t) async {
      await start(t);
      Future<void> preview() async {
        await menu(t, 'Add & Wire');
        await t.tap(
          find.descendant(
            of: find.byType(SimpleDialog),
            matching: find.text('R1'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Choose a device'), findsOneWidget);
        final catalog = find.byType(PacketTracerCatalogSheet);
        await t.enterText(
          find.descendant(of: catalog, matching: find.byType(TextField)),
          'PC-PT',
        );
        await t.pumpAndSettle();
        await t.tap(
          find.descendant(
            of: catalog,
            matching: find.widgetWithText(ListTile, 'PC-PT'),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Use device'));
        await t.pumpAndSettle();
        expect(find.text('Review Add & Wire'), findsOneWidget);
        expect(find.textContaining('Preview: R1'), findsOneWidget);
        expect(current(t).nodes, hasLength(3));
      }

      await preview();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(current(t).links, hasLength(1));
      await preview();
      await t.tap(find.text('Add device and wire'));
      await t.pumpAndSettle();
      expect(current(t).nodes, hasLength(4));
      final link = current(t).links.last;
      expect(link.a, 'R1');
      expect(link.aIf.toLowerCase().endsWith('0/0'), isFalse);
      expect(link.b, 'PC2');
      expect(link.exactPorts, isTrue);
      await t.tap(find.byTooltip('Undo'));
      await t.pumpAndSettle();
      expect(current(t).links, hasLength(1));
      expect(current(t).nodes, hasLength(3));
    },
  );

  testWidgets('Address clashes opens exact rack port and targeted edit', (
    t,
  ) async {
    await start(t);
    await menu(t, 'Address clashes');
    expect(find.text('192.168.1.1'), findsOneWidget);
    expect(find.text('2001:db8::1'), findsOneWidget);
    await t.tap(find.text('R1 Gi0/0').first);
    await t.pumpAndSettle();
    expect(find.text('Port rack'), findsOneWidget);
    expect(
      t.widgetList<ListTile>(find.byType(ListTile)).where((t) => t.selected),
      hasLength(1),
    );
    Navigator.of(t.element(find.text('Port rack'))).pop();
    await t.pumpAndSettle();
    await menu(t, 'Address clashes');
    await t.tap(find.byTooltip('Edit address on PC1 f0').last);
    await t.pumpAndSettle();
    expect(find.text('IP renumber preview'), findsOneWidget);
    expect(
      t
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'IPv6'))
          .value,
      isTrue,
    );
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '2001:db8::7/64',
    );
    await t.tap(find.text('Review renumbering'));
    await t.pumpAndSettle();
    await t.tap(find.text('Apply interface change'));
    await t.pumpAndSettle();
    expect(current(t).addressing.last.ip6Cidr, '2001:db8::7/64');
    expect(current(t).addressing.first.ip6Cidr, '2001:db8::1/64');
    expect(current(t).addressing.last.ipCidr, plan.addressing.last.ipCidr);
  });

  testWidgets('Bulk VLAN shows old/new; one trunk blocks all, then one Undo', (
    t,
  ) async {
    await start(t);
    await menu(t, 'Bulk access VLAN');
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('VLAN 20').last);
    await t.pumpAndSettle();
    Future<void> toggle(String text) async {
      final row = find.widgetWithText(CheckboxListTile, text);
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pumpAndSettle();
    }

    await toggle('SW1 Fa0/1');
    await toggle('SW1 Fa0/2');
    await toggle('SW1 Gi0/1');
    await t.tap(find.text('Preview VLAN changes'));
    await t.pumpAndSettle();
    final apply = find.widgetWithText(FilledButton, 'Apply VLAN changes');
    expect(t.widget<FilledButton>(apply).onPressed, isNull);
    expect(find.text('Batch blocked'), findsOneWidget);
    expect(current(t).interfaces.first.accessVlan, 10);
    await toggle('SW1 Gi0/1');
    await t.tap(find.text('Preview VLAN changes'));
    await t.pumpAndSettle();
    expect(find.text('SW1 Fa0/1: VLAN 10 → VLAN 20'), findsOneWidget);
    expect(find.text('SW1 Fa0/2: VLAN 10 → VLAN 20'), findsOneWidget);
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(current(t).interfaces.map((r) => r.accessVlan), [
      20,
      20,
      null,
      null,
    ]);
    expect(current(t).interfaces.first.description, 'Keep');
    await t.tap(find.byTooltip('Undo'));
    await t.pumpAndSettle();
    expect(current(t).interfaces.first.accessVlan, 10);
    expect(current(t).interfaces[1].accessVlan, 10);
  });
}
