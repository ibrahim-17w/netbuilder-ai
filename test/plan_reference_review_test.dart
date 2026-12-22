import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/plan_health_review.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/plan_reference_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Reference fixture',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911', exactModel: true),
    NetNode(name: 'S1', type: 'switch', model: '2960'),
    NetNode(
      name: 'D1',
      type: 'server',
      model: 'Server-PT',
      serviceRules: {
        'dhcp': {
          'pools': [
            {'dnsServer': 'FormerDns'},
            {'dnsServer': '192.0.2.53'},
            {'dnsServer': 'resolver.example'},
          ],
        },
      },
    ),
    NetNode(name: 'Custom', type: 'router', model: 'Not in this catalog'),
  ],
  interfaces: [
    InterfaceConfig(
      device: 'R1',
      iface: 'Gi99/99',
      description: 'Keep the setting',
    ),
    InterfaceConfig(device: 'R1', iface: 'Gi0/0.20'),
    InterfaceConfig(device: 'R1', iface: 'Vlan20'),
    InterfaceConfig(device: 'R1', iface: 'Loopback0'),
    InterfaceConfig(device: 'R1', iface: 'Port-channel2'),
    InterfaceConfig(device: 'R1', iface: 'Tunnel3'),
    InterfaceConfig(device: 'Custom', iface: 'Gi99/99'),
    InterfaceConfig(device: 'Gone', iface: 'Gi0/0'),
  ],
  security: SecurityIntent(aaaServer: 'MissingAAA'),
);
const dup = NetworkIntent(
  projectName: 'Duplicates',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'r1', type: 'switch', model: '2960'),
  ],
  interfaces: [InterfaceConfig(device: 'R1', iface: 'Gi0/0')],
);

void main() {
  test(
    'exact modeled absence, logical interfaces, and named service ownership',
    () {
      final serialized = plan.toJson();
      final rows = PlanReferenceReview.inspect(plan);
      expect(rows.map((r) => r.field), [
        'interfaces[0].device/iface',
        'interfaces[7].device/iface',
        'security.aaaServer',
        'nodes[2].serviceRules.dhcp.pools[0].dnsServer',
      ]);
      expect(rows.first.problem, ReferenceProblem.absentInterface);
      expect(rows.first.focusPort, 'Gi99/99');
      expect(rows.last.focusDevice, 'D1');
      expect(
        PlanReferenceReview.inspect(
          plan,
          packetTracerHardware: false,
        ).where((r) => r.problem == ReferenceProblem.absentInterface),
        isEmpty,
      );
      expect(plan.toJson(), serialized);
      final duplicate = PlanReferenceReview.inspect(dup);
      expect(duplicate.map((r) => r.problem), [
        ReferenceProblem.duplicateDevice,
        ReferenceProblem.ambiguousDevice,
      ]);
      expect(duplicate.first.deviceRows, [0, 1]);
      expect(duplicate.last.focusDevice, isNull);
    },
  );

  Future<void> click(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Topology menu resolves a precise orphan port to the existing device panel',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(1400, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var saves = 0;
      await t.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            intent: plan,
            onIntentSaved: (_) async {
              saves++;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await click(t, find.byTooltip('More actions'));
      await click(t, find.text('Connectivity review'));
      await click(t, find.text('Review plan references'));
      await click(t, find.text('Interface absent from modeled hardware'));
      expect(
        find.text('interfaces[0].device/iface: R1 / Gi99/99'),
        findsOneWidget,
      );
      await click(t, find.text('Inspect existing device'));
      expect(find.text('Port rack'), findsOneWidget);
      expect(find.textContaining('Gi99/99'), findsWidgets);
      expect(saves, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Duplicate focus identifies both inventory rows without choosing one',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: PlanHealthReview(plan: dup)));
      await t.pumpAndSettle();
      await click(t, find.text('Review plan references'));
      await click(t, find.text('Duplicate device name'));
      expect(find.text('nodes[0]: R1'), findsOneWidget);
      expect(find.text('nodes[1]: r1'), findsOneWidget);
      expect(find.text('Inspect existing device'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
