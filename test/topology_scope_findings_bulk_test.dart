import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/topology_scope.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'subnet_worksheet_outline_test.dart' as sample;

final lab = sample.plan.copyWith(
  interfaces: const [
    InterfaceConfig(
      device: 'R1',
      iface: 'Gi0/0',
      mode: 'access',
      accessVlan: 20,
      shutdown: true,
    ),
  ],
);
Future<void> start(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: TopologyPreviewScreen(intent: lab)));
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String name) async {
  await t.tap(find.byTooltip('More actions'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(name));
  await t.tap(find.text(name));
  await t.pumpAndSettle();
}

Future<void> filter(WidgetTester t) async {
  await t.tap(find.byType(DropdownButtonFormField<int>));
  await t.pumpAndSettle();
  await t.tap(find.text('VLAN 20').last);
  await t.pumpAndSettle();
  await t.tap(find.text('Apply filters'));
  await t.pumpAndSettle();
}

void main() {
  test(
    'site intersects VLAN; physical neighbor never becomes assumed member',
    () {
      final siteLab = lab.copyWith(
        nodes: const [
          NetNode(name: 'R1', type: 'router', model: '2911', siteId: 'West'),
          NetNode(name: 'PC1', type: 'pc', model: 'PC-PT', siteId: 'East'),
        ],
      );
      final index = TopologyScopeIndex(siteLab);
      expect(index.matching((site: 'East', vlan: 20)), isEmpty);
      expect(index.matching((site: 'West', vlan: 20)), {'R1'});
      expect(index.matching((site: null, vlan: 1)), isEmpty);
    },
  );
  testWidgets('canvas and outline expose only explicit VLAN scope', (t) async {
    await start(t);
    await menu(t, 'Filter canvas by VLAN or site');
    await filter(t);
    expect(t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).scopeNodes, {
      'R1',
    });
    final scope = t.widget<Text>(
      find.byKey(const ValueKey('canvas-project-scope')),
    );
    expect(scope.data, contains('VLAN 20'));
    expect(scope.data, contains('1/${lab.nodes.length} highlighted'));
    expect(scope.data, contains(lab.revision));
    await t.tap(find.byKey(const ValueKey('canvas-clear-scope')));
    await t.pumpAndSettle();
    expect(
      t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).scopeNodes,
      isNull,
    );
    expect(find.byKey(const ValueKey('canvas-clear-scope')), findsNothing);
    await menu(t, 'Topology outline');
    await t.tap(find.byTooltip('Filter outline by VLAN or site'));
    await t.pumpAndSettle();
    await filter(t);
    expect(find.text('R1'), findsOneWidget);
    expect(find.text('PC1'), findsNothing);
  });
  testWidgets('modeled admin-down finding opens actual selected port', (
    t,
  ) async {
    await start(t);
    await menu(t, 'Connectivity review');
    await t.tap(find.text('Explain IPv4 ping'));
    await t.pumpAndSettle();
    final inspect = find.text('Inspect Gi0/0');
    await t.ensureVisible(inspect);
    await t.tap(inspect);
    await t.pumpAndSettle();
    expect(find.text('Port rack'), findsOneWidget);
    expect(
      t
          .widgetList<ListTile>(find.byType(ListTile))
          .where((tile) => tile.selected),
      hasLength(1),
    );
  });
  testWidgets('bulk labels reject collisions and apply through one Undo', (
    t,
  ) async {
    await start(t);
    await menu(t, 'Bulk port descriptions');
    final modal = find.byType(AlertDialog);
    final portRows = find.descendant(
      of: modal,
      matching: find.byType(CheckboxListTile),
    );
    expect(portRows, findsNWidgets(2));
    await t.tap(portRows.at(0));
    await t.pumpAndSettle();
    await t.tap(portRows.at(1));
    await t.pumpAndSettle();
    final pattern = find.descendant(
      of: modal,
      matching: find.byType(TextField),
    );
    await t.enterText(pattern, 'duplicate');
    await t.tap(find.text('Preview descriptions'));
    await t.pumpAndSettle();
    final apply = find.widgetWithText(FilledButton, 'Apply descriptions');
    expect(t.widget<FilledButton>(apply).onPressed, isNull);
    await t.enterText(pattern, '{device} class {n}');
    await t.tap(find.text('Preview descriptions'));
    await t.pumpAndSettle();
    expect(find.text('2 port descriptions to change'), findsOneWidget);
    await t.tap(apply);
    await t.pumpAndSettle();
    NetworkIntent current() =>
        t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).intent;
    expect(
      current().interfaces.map((row) => row.description),
      everyElement(contains(' class ')),
    );
    expect(
      current().interfaces.firstWhere((row) => row.device == 'R1').shutdown,
      isTrue,
    );
    await t.tap(find.byTooltip('Undo'));
    await t.pumpAndSettle();
    expect(current().interfaces, hasLength(1));
    expect(current().interfaces.single.description, isNull);
  });
}
