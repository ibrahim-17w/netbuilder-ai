import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/brief_evidence_screen.dart';
import 'package:net_builder/screens/topology_outline_screen.dart';
import 'package:net_builder/services/brief_evidence_review.dart';

const plan = NetworkIntent(
  projectName: 'Campus',
  nodes: [
    NetNode(name: 'PC1', type: 'pc', siteId: 'Engineering'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(
      name: 'R1',
      type: 'router',
      services: ['dhcp'],
      serviceRules: {
        'dhcp': {
          'pools': [
            {
              'poolName': 'Lab',
              'gateway': '10.20.0.1',
              'mask': '255.255.255.0',
            },
          ],
        },
      },
    ),
    NetNode(name: 'SRV1', type: 'server', services: ['dns']),
  ],
  vlans: [20],
  links: [NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/1')],
  interfaces: [
    InterfaceConfig(
      device: 'SW1',
      iface: 'f0/1',
      mode: 'access',
      accessVlan: 20,
    ),
  ],
);

void main() {
  test(
    'evidence requires modeled objects and does not prove central delivery',
    () {
      final rows = BriefEvidenceReview.check(
        plan,
        'Department Engineering uses VLAN 20\nDHCP pool Lab on R1\nCentral DNS on SRV1\nDNS on SRV1\nDHCP pool Nonexistent on R1\nDepartment Unknown uses VLAN 20',
      );
      expect(rows.map((r) => r.state), [
        BriefEvidenceState.modeled,
        BriefEvidenceState.modeled,
        BriefEvidenceState.unproven,
        BriefEvidenceState.modeled,
        BriefEvidenceState.unproven,
        BriefEvidenceState.unproven,
      ]);
      expect(rows[0].objects.single, contains('SW1:f0/1'));
      expect(rows[1].objects.single, contains('10.20.0.1'));
      expect(rows[2].objects.single, contains('SRV1'));
      expect(
        BriefEvidenceReview.check(plan, 'Build a lab with 1 PC').any(
          (r) =>
              r.state == BriefEvidenceState.modeled &&
              r.objects.contains('PC1'),
        ),
        isTrue,
      );
      expect(
        BriefEvidenceReview.check(
          plan,
          'Build a lab with 2 PCs',
        ).any((r) => r.state == BriefEvidenceState.mismatch),
        isTrue,
      );
    },
  );

  testWidgets(
    '360px actual outline entry checks the frozen model without saving',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: TopologyOutlineScreen(plan: plan)),
      );
      await tester.tap(find.byTooltip('Inventory and printing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Requirement coverage'));
      await tester.pumpAndSettle();
      expect(find.byType(BriefEvidenceScreen), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('evidence-brief-input')),
        'DNS on SRV1\nCentral DNS on SRV1',
      );
      await tester.ensureVisible(
        find.byKey(const Key('review-brief-evidence')),
      );
      await tester.tap(find.byKey(const Key('review-brief-evidence')));
      await tester.pumpAndSettle();
      expect(find.text('Modeled'), findsOneWidget);
      expect(find.text('Not proven'), findsOneWidget);
      expect(find.text('SRV1 · DNS'), findsNWidgets(2));
      expect(plan.nodes, hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );
}
