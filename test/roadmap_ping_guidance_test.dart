import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const lab = NetworkIntent(
  projectName: 'Local ping lab',
  nodes: [
    NetNode(name: 'Desk', type: 'pc'),
    NetNode(name: 'Core', type: 'switch'),
    NetNode(name: 'File', type: 'server'),
  ],
  links: [
    NetLink(a: 'Desk', aIf: 'Fa0', b: 'Core', bIf: 'Fa0/1'),
    NetLink(a: 'Core', aIf: 'Fa0/2', b: 'File', bIf: 'Fa0'),
  ],
  addressing: [
    InterfaceAddr(node: 'Desk', iface: 'Fa0', ipCidr: '192.0.2.2/24'),
    InterfaceAddr(node: 'File', iface: 'Fa0', ipCidr: '192.0.2.3/24'),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'real canvas simulator stops at shut port, opens exact port, and reruns original pair after picker changes',
    (t) async {
      t.view.physicalSize = const Size(1100, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final plan = lab.copyWith(
        interfaces: const [
          InterfaceConfig(device: 'Core', iface: 'Fa0/1', shutdown: true),
        ],
      );
      await t.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: plan)),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('More actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Simulate packet path'));
      await t.pumpAndSettle();
      Future<void> pick(int i, String name) async {
        await t.tap(find.byType(DropdownButton<String>).at(i));
        await t.pumpAndSettle();
        await t.tap(find.text(name).last);
        await t.pumpAndSettle();
      }

      await pick(0, 'Desk');
      await pick(1, 'File');
      await t.tap(find.text('Trace'));
      await t.pumpAndSettle();
      expect(find.text('Desk → File: Blocked'), findsOneWidget);
      expect(find.textContaining('Interface · Core Fa0/1'), findsOneWidget);
      expect(find.textContaining('Try: Run `no shutdown`'), findsOneWidget);
      expect(t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).traceNodes, [
        'Desk',
        'Core',
      ]);
      await t.tap(find.text('Inspect Core'));
      await t.pumpAndSettle();
      final rack = find.byKey(const ValueKey('device-port-rack'));
      expect(t.widget<ExpansionTile>(rack).initiallyExpanded, isTrue);
      Navigator.of(t.element(rack)).pop();
      await t.pumpAndSettle();
      await pick(1, 'Core');
      await t.tap(find.text('Rerun this ping'));
      await t.pumpAndSettle();
      expect(
        t
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).last,
            )
            .value,
        'File',
      );
      expect(t.takeException(), isNull);
    },
  );
  for (final disconnected in [true, false]) {
    testWidgets(
      disconnected
          ? 'no cable still shows guidance without invented hops'
          : 'inconclusive switch source never marked blocked',
      (t) async {
        final plan = disconnected ? lab.copyWith(links: []) : lab;
        final from = disconnected ? 'Desk' : 'Core';
        const to = 'File';
        final verdict = TopologyReasoner.explain(
          plan: plan,
          from: from,
          to: to,
          target: 'ping',
        );
        await t.pumpWidget(
          MaterialApp(
            home: TopologyPreviewScreen(intent: plan, initialTrace: verdict),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.textContaining(
            disconnected
                ? 'Desk → File: Blocked'
                : 'Core → File: Not enough evidence',
          ),
          findsOneWidget,
        );
        expect(find.text('Rerun this ping'), findsOneWidget);
        expect(
          t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).traceNodes,
          isEmpty,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
