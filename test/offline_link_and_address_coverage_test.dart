import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/interface_address_coverage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Offline plan',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'g0/0',
      b: 'SW1',
      bIf: 'f0/1',
      cable: 'copper',
      exactPorts: true,
    ),
    NetLink(
      a: 'R1',
      aIf: 'g0/1',
      b: 'SW1',
      bIf: 'f0/2',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.0.2.1/24'),
    InterfaceAddr(
      node: 'R1',
      iface: 'GigabitEthernet0/0',
      ipCidr: '',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(node: 'SW1', iface: 'f0/1', ipCidr: '192.0.2.2/24'),
    InterfaceAddr(
      node: 'PC1',
      iface: 'Fa0',
      ipCidr: '',
      ip6Cidr: '2001:db8::2/64',
    ),
    InterfaceAddr(
      node: 'SW1',
      iface: 'f0/2',
      ipCidr: 'unknown',
      ip6Cidr: '2001:db8::3/149',
    ),
  ],
  interfaces: [
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/5',
      mode: 'access',
      accessVlan: 10,
    ),
  ],
);

Future<void> pump(WidgetTester t) async {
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

void main() {
  test(
    'coverage is per logical interface, deduplicates aliases, and never counts invalid addresses',
    () {
      final rows = InterfaceAddressCoverage.fromPlan(plan);
      expect(rows.where((r) => r.device == 'R1').length, 2);
      expect(
        rows
            .where((r) => r.family == InterfaceFamilies.dualStack)
            .single
            .device,
        'R1',
      );
      expect(
        rows.where((r) => r.family == InterfaceFamilies.ipv4Only).single.device,
        'SW1',
      );
      expect(
        rows.where((r) => r.family == InterfaceFamilies.ipv6Only).single.device,
        'PC1',
      );
      expect(
        rows.where((r) => r.family == InterfaceFamilies.unaddressed).length,
        3,
      );
      expect(rows.singleWhere((r) => r.invalid > 0).invalid, 2);
    },
  );

  testWidgets('actual outline menu opens read-only address coverage', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byTooltip('More actions'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Topology outline'));
    await t.tap(find.text('Topology outline'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Inventory and printing'));
    await t.pumpAndSettle();
    await t.tap(find.text('Interface address coverage'));
    await t.pumpAndSettle();
    expect(find.text('Dual-stack'), findsOneWidget);
    expect(find.text('IPv4 only'), findsOneWidget);
    expect(find.text('IPv6 only'), findsOneWidget);
    expect(find.text('Unaddressed'), findsWidgets);
    expect(find.text('Invalid address entries omitted: 2'), findsOneWidget);
  });

  testWidgets(
    'occupied exact port jumps to the consuming link, not its parallel sibling',
    (t) async {
      await pump(t);
      await t.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyC);
      await t.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await t.pumpAndSettle();
      expect(find.text('Connect devices by keyboard'), findsOneWidget);
      final picker = find.byType(DropdownButtonFormField<String>);
      await t.tap(picker.at(0));
      await t.pumpAndSettle();
      await t.tap(find.text('R1').last);
      await t.pumpAndSettle();
      await t.tap(picker.at(1));
      await t.pumpAndSettle();
      await t.tap(find.text('PC1').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Choose cable and ports'));
      await t.pumpAndSettle();
      var input = find.widgetWithText(TextField, 'R1 port');
      await t.ensureVisible(input);
      await t.enterText(input, 'GigabitEthernet0/0');
      await t.pumpAndSettle();
      final holder = find.text('R1 / g0/0 → SW1 / f0/1');
      expect(holder, findsOneWidget);
      expect(find.text('R1 / g0/1 → SW1 / f0/2'), findsNothing);
      await t.ensureVisible(holder);
      await t.tap(holder);
      await t.pumpAndSettle();
      expect(find.text('Edit ports or cable type'), findsOneWidget);
      expect(find.textContaining('R1 g0/0'), findsOneWidget);
      expect(find.text('Add connection'), findsNothing);
    },
  );
}
