import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/screens/modeled_link_focus_screen.dart';
import 'package:net_builder/widgets/pkt_review_profile_card.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const wires = [
  NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'SW2', bIf: 'Fa0/1'),
  NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'SW2', bIf: 'Fa0/2'),
  NetLink(a: 'SW1', aIf: 'Fa0/3', b: 'Host', bIf: 'Ethernet0'),
];

const plan = NetworkIntent(
  projectName: 'Local review',
  nodes: [
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'SW2', type: 'switch'),
    NetNode(name: 'Host', type: 'pc'),
  ],
  links: wires,
  interfaces: [
    InterfaceConfig(
      device: 'SW1',
      iface: 'FastEthernet0/1',
      mode: 'trunk',
      nativeVlan: 90,
    ),
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/2',
      mode: 'access',
      accessVlan: 25,
    ),
    InterfaceConfig(
      device: 'SW2',
      iface: 'Fa0/2',
      description: 'West classroom peer',
    ),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'actual link focus distinguishes parallel ports and dims everything unrelated',
    (tester) async {
      final snapshot = jsonEncode(plan.toJson());
      await tester.pumpWidget(
        const MaterialApp(home: TopologyPreviewScreen(intent: plan)),
      );
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link focus'));
      await tester.pumpAndSettle();
      final canvas = find.byKey(const Key('modeled-link-canvas'));
      expect(
        tester.widget<TopologyCanvas>(canvas).focusedCable,
        same(wires[0]),
      );
      expect(tester.widget<TopologyCanvas>(canvas).scopeNodes, {'SW1', 'SW2'});
      expect(find.text('Native VLAN: 90'), findsOneWidget);
      await tester.tap(find.byKey(const Key('modeled-link-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SW1 Fa0/2 ↔ SW2 Fa0/2').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TopologyCanvas>(canvas).focusedCable,
        same(wires[1]),
      );
      expect(find.text('Native VLAN: 90'), findsNothing);
      expect(find.text('Access VLAN: 25'), findsOneWidget);
      final peer = find.text('West classroom peer');
      await tester.scrollUntilVisible(
        peer,
        120,
        scrollable: find
            .descendant(
              of: find.byType(ModeledLinkFocusScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(peer, findsOneWidget);
      expect(jsonEncode(plan.toJson()), snapshot);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Android preflight flags only explicit saved mismatch and retains scope on reopen',
    (tester) async {
      const scope = 'project:profile-case';
      await tester.pumpWidget(
        const MaterialApp(
          home: TopologyPreviewScreen(
            projectStorageId: scope,
            intent: plan,
            artifactTarget: 'packet-tracer',
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.byTooltip('More actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Android .pkt capacity'));
        await tester.pumpAndSettle();
      }

      final tile = find.byKey(const Key('pkt-target-profile'));
      final mismatch = find.byKey(const Key('pkt-target-mismatch'));
      await open();
      expect(mismatch, findsNothing);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final choice = find.byKey(const Key('pkt-target-choice'));
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desktop Packet Tracer').last);
      await tester.pumpAndSettle();
      expect(mismatch, findsOneWidget);
      expect(await PktReviewProfiles.read(scope), PktReviewProfile.desktop);
      expect(await PktReviewProfiles.read('project:other'), isNull);
      final close = find.text('Close');
      await tester.tap(close);
      await tester.pumpAndSettle();
      await open();
      expect(mismatch, findsOneWidget);
      expect(find.text('3 modeled devices'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
