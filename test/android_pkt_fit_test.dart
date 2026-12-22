import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/plan_operation.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/request_understanding/operation_applier.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/android_pkt_fit.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/validator_service.dart';

NetworkIntent fixture(int count, {bool wired = true}) => NetworkIntent(
  projectName: 'Classroom',
  nodes: [
    for (var site = 0; site < 3; site++)
      NetNode(name: 'Switch$site', type: 'switch', siteId: 'site$site'),
    for (var i = 3; i < count; i++)
      NetNode(name: 'PC$i', type: 'pc', siteId: 'site${i % 3}'),
  ],
  links: [
    if (wired)
      for (var i = 3; i < count; i++)
        NetLink(
          a: 'Switch${i % 3}',
          aIf: 'FastEthernet0/${i ~/ 3}',
          b: 'PC$i',
          bIf: 'FastEthernet0',
        ),
  ],
);

void main() {
  test('local inventory edit allows 241 within the working-data budget', () {
    final seed = NetworkIntent.parseSimple(
      'Capacity benchmark',
      '1 router, 12 switches, 227 PCs',
    );
    final original = seed.copyWith(
      nodes: [
        for (final node in seed.nodes)
          NetNode.fromJson({...node.toJson(), 'siteId': 'hq'}),
      ],
    );
    OperationApplicationResult grow(int clients) => OperationApplier.apply(
      base: original,
      projectId: original.projectName,
      baseRevision: original.revision,
      operations: [
        PlanOperation(
          operationId: 'local-count',
          kind: PlanOperationKind.setDeviceCount,
          requirementIds: const ['req-count'],
          projectId: original.projectName,
          baseRevision: original.revision,
          scope: const RequirementScope(
            kind: RequirementScopeKind.site,
            scopeId: 'hq',
          ),
          payload: {'kind': 'pc', 'total': clients},
        ),
      ],
      target: 'packet-tracer',
    );
    final result = grow(228);
    expect(
      result.candidate?.nodes.length,
      241,
      reason: result.issues.map((i) => i.message).join("; "),
    );
    expect(grow(100000000).candidate, isNull);
    expect(original.nodes.length, 240);
  });
  test(
    '241 devices is not rejected for count by offline validation or payload',
    () {
      final plan = fixture(241);
      final offline = ValidatorService.validate(
        plan,
        target: 'packet-tracer',
        offlineBuild: true,
      );
      expect(
        offline.any((issue) => issue.message.contains('more than 50 devices')),
        isFalse,
      );
      final live = ValidatorService.validate(
        plan,
        target: 'packet-tracer',
        offlineBuild: false,
      );
      expect(
        live.any(
          (issue) => issue.blocks && issue.message.contains('live autopilot'),
        ),
        isTrue,
      );
      final payload = PacketTracerAdapter.autopilotPlan(plan);
      final steps = payload['steps'] as List;
      expect((steps.first['nodes'] as List).length, 241);
    },
  );
  test(
    'a copied companion retains each site and all infrastructure; original is byte-identical',
    () {
      final original = fixture(129);
      final before = jsonEncode(original.toJson());
      final result = makeAndroidSample(original, targetCount: 120);
      expect(result.blocker, isNull);
      expect(result.omitted, hasLength(9));
      final plan = result.plan!;
      expect(plan.nodes, hasLength(120));
      expect(plan.nodes.where((n) => n.type == 'switch'), hasLength(3));
      expect(
        plan.nodes.where((n) => n.type == 'pc').map((n) => n.siteId).toSet(),
        {'site0', 'site1', 'site2'},
      );
      final retained = plan.nodes.map((n) => n.name).toSet();
      expect(
        plan.links.every(
          (l) => retained.contains(l.a) && retained.contains(l.b),
        ),
        isTrue,
      );
      expect(jsonEncode(original.toJson()), before);
      expect(
        makeAndroidSample(fixture(121, wired: false), targetCount: 120).blocker,
        'protected-endpoints',
      );
      expect(
        makeAndroidSample(fixture(241), targetCount: 240).plan?.nodes.length,
        240,
      );
    },
  );

  testWidgets(
    'More opens size review and a separate companion only after opt-in',
    (tester) async {
      final original = fixture(121);
      await tester.pumpWidget(
        MaterialApp(home: TopologyPreviewScreen(intent: original)),
      );
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Android .pkt capacity'));
      await tester.pumpAndSettle();
      expect(find.text('121 modeled devices'), findsOneWidget);
      Future<void> generateSample() async {
        final count = find.byKey(const Key('android-sample-size'));
        final preview = find.byKey(const Key('preview-android-sample'));
        await tester.ensureVisible(count);
        await tester.enterText(count, '120');
        await tester.ensureVisible(preview);
        await tester.tap(preview);
        await tester.pumpAndSettle();
      }

      await generateSample();
      expect(find.textContaining('Omitted clients (1)'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(TopologyPreviewScreen), findsOneWidget);
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Android .pkt capacity'));
      await tester.pumpAndSettle();
      await generateSample();
      await tester.tap(find.byKey(const Key('review-android-sample')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TopologyPreviewScreen>(find.byType(TopologyPreviewScreen))
            .intent
            .nodes
            .length,
        120,
      );
      expect(original.nodes.length, 121);
    },
  );
}
