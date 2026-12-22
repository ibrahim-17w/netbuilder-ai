import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/local_plan_preflight.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const base = NetworkIntent(
  projectName: 'Offline preflight',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'Gi0/0',
      b: 'PC1',
      bIf: 'f0',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '10.20.0.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '10.20.0.2/24'),
  ],
  vlans: [20],
);
Future<void> open(WidgetTester t, NetworkIntent plan, String label) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: TopologyPreviewScreen(intent: plan)));
  await t.pumpAndSettle();
  await menu(t, label);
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
  test(
    'reservations check canonical IPv6 and VLAN ranges without modifying design',
    () {
      const ip = PlanReservation('ip', '2001:db8::/64', 'Future site');
      const vlan = PlanReservation('vlan', '19-24', 'Future site');
      expect(ip.warnings(base, []).single, contains('R1 Gi0/0'));
      expect(vlan.warnings(base, []).single, contains('VLAN 20'));
      expect(
        const PlanReservation('ip', '10.2.0.1/24', 'Host not subnet').bounds,
        isNull,
      );
      expect(const PlanReservation('vlan', '25-19', 'Reversed').bounds, isNull);
      expect(
        vlan.overlaps(const PlanReservation('vlan', '22-23', 'Other')),
        isTrue,
      );
    },
  );
  testWidgets('offline preflight can open exact port for incompatible cable', (
    t,
  ) async {
    final check = base.copyWith(
      links: const [
        NetLink(
          a: 'R1',
          aIf: 'Gi0/0',
          b: 'PC1',
          bIf: 'f0',
          cable: 'serial',
          exactPorts: true,
        ),
      ],
    );
    await open(t, check, 'Offline hardware preflight');
    final row = find.text('Inspect R1 Gi0/0');
    expect(row, findsOneWidget);
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.text('Port rack'), findsOneWidget);
    expect(
      t.widgetList<ListTile>(find.byType(ListTile)).where((r) => r.selected),
      hasLength(1),
    );
  });
  testWidgets(
    'reserve range warns on actual overlaps, saves metadata and one Undo restores it',
    (t) async {
      await open(t, base, 'Reserve IP / VLAN ranges');
      await t.enterText(
        find.widgetWithText(TextField, 'Reservation range'),
        '10.20.0.0/24',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Purpose'),
        'Future floor',
      );
      await t.pumpAndSettle();
      expect(find.textContaining('PC1 f0 already uses'), findsOneWidget);
      await t.tap(find.text('Add with warnings'));
      await t.pumpAndSettle();
      expect(PlanReservation.of(current(t)), isEmpty);
      await t.tap(find.text('Apply reservations'));
      await t.pumpAndSettle();
      expect(PlanReservation.of(current(t)).single.label, 'Future floor');
      expect(current(t).addressing, base.addressing);
      expect(current(t).vlans, base.vlans);
      await t.tap(find.byTooltip('Undo'));
      await t.pumpAndSettle();
      expect(PlanReservation.of(current(t)), isEmpty);
    },
  );
}
