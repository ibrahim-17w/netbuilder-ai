import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/local_plan_diff.dart';
import 'package:net_builder/services/plan_change_review.dart';
import 'package:net_builder/widgets/plan_change_review_body.dart';

const before = NetworkIntent(
  projectName: 'revision review',
  nodes: [
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
  ],
  links: [NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0')],
  addressing: [InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.0.2.8/24')],
  interfaces: [InterfaceConfig(device: 'SW1', iface: 'Fa0/2', accessVlan: 10)],
);
final after = before.copyWith(
  addressing: const [
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.0.2.9/24'),
  ],
  interfaces: const [
    InterfaceConfig(device: 'SW1', iface: 'Fa0/2', accessVlan: 20),
  ],
);
void main() {
  test('roadmap exact review names ports, values and preserves the base', () {
    final review = PlanChangeReview.between(before, after);
    expect(review.unchangedLinks, 1);
    final ip = review.rows.singleWhere((r) => r.field == 'IPv4 address');
    expect(
      (ip.object, ip.before, ip.after),
      ('PC1 f0', '192.0.2.8/24', '192.0.2.9/24'),
    );
    final vlan = review.rows.singleWhere((r) => r.field == 'Access VLAN');
    expect((vlan.object, vlan.before, vlan.after), ('SW1 Fa0/2', '10', '20'));
    expect(before.interfaces.single.accessVlan, 10);
  });
  test('roadmap exact review never exposes service credentials', () {
    final a = before.copyWith(
      nodes: const [
        NetNode(
          name: 'R',
          type: 'server',
          serviceRules: {
            'aaa': {'password': 'old-value'},
          },
        ),
      ],
    );
    final b = before.copyWith(
      nodes: const [
        NetNode(
          name: 'R',
          type: 'server',
          serviceRules: {
            'aaa': {'password': 'new-value'},
          },
        ),
      ],
    );
    expect(PlanChangeReview.between(a, b).rows, isEmpty);
    expect(
      LocalPlanDiff.between(a, b).lines.join(' '),
      isNot(contains('new-value')),
    );
  });
  testWidgets('roadmap exact review at phone width', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlanChangeReviewBody(
            diff: LocalPlanDiff.between(before, after),
          ),
        ),
      ),
    );
    expect(find.text('Before: 10'), findsOneWidget);
    expect(find.text('After: 20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
