import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/plan_offline_reviews_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/department_handout.dart';
import 'package:net_builder/services/outage_impact.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Review fixture',
  nodes: [
    NetNode(name: 'A-PC', type: 'pc', siteId: 'Accounting'),
    NetNode(name: 'A-SW', type: 'switch', siteId: 'Accounting'),
    NetNode(name: 'Remote-GW', type: 'router', siteId: 'Core'),
    NetNode(name: 'Remote-PC', type: 'pc', siteId: 'Core'),
  ],
  links: [
    NetLink(a: 'A-PC', aIf: 'f0', b: 'A-SW', bIf: 'f0/1'),
    NetLink(a: 'A-SW', aIf: 'f0/2', b: 'Remote-GW', bIf: 'g0/1'),
    NetLink(a: 'A-SW', aIf: 'f0/3', b: 'Remote-PC', bIf: 'f0'),
  ],
  addressing: [
    InterfaceAddr(node: 'A-PC', iface: 'f0', ipCidr: '192.168.10.11/24'),
    InterfaceAddr(node: 'Remote-PC', iface: 'f0', ipCidr: '192.168.10.12/24'),
    InterfaceAddr(node: 'Remote-GW', iface: 'g0/1', ipCidr: '192.168.10.1/24'),
  ],
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('only a switch or its uplink is masked; original stays unchanged', () {
    final raw = jsonEncode(plan.toJson());
    final model = OutageImpact(plan);
    expect(model.cases.map((item) => item.linkIndex), [null, 1]);
    final outage = model.cases.first;
    final result = model.evaluate(outage, 'Remote-PC').single;
    expect(result.name, 'A-PC');
    expect(result.site, 'Accounting');
    expect(result.result, OutageDifference.newlyBlocked);
    expect(
      model.evaluate(model.cases.last, 'Remote-PC').single.result,
      OutageDifference.stillReachable,
    );
    expect(jsonEncode(plan.toJson()), raw);
  });

  test(
    'already broken and unknown baseline paths do not count as an outage',
    () {
      final missingEvidence = plan.copyWith(
        addressing: [
          for (final row in plan.addressing)
            if (row.node == 'A-PC')
              const InterfaceAddr(
                node: 'A-PC',
                iface: 'f0',
                ipCidr: '192.168.10.11',
              )
            else
              row,
        ],
      );
      final unknown = OutageImpact(missingEvidence);
      expect(
        unknown.evaluate(unknown.cases.first, 'Remote-PC').single.result,
        OutageDifference.unknown,
      );
      final broken = OutageImpact(
        plan.copyWith(links: plan.links.skip(1).toList()),
      );
      expect(
        broken.evaluate(broken.cases.first, 'Remote-PC').single.result,
        OutageDifference.alreadyBlocked,
      );
    },
  );

  test(
    'department only includes exact owned facts and redacts other uplink end',
    () {
      const handout = DepartmentHandout(plan);
      expect(handout.read('Accounting '), isNull);
      final facts = handout.read('Accounting')!;
      expect(facts.endpoints.single.addresses, ['192.168.10.11/24']);
      expect(facts.endpoints.single.derivedGateway, '192.168.10.1');
      expect(facts.uplinks, ['A-SW f0/2 ↔ …']);
      expect(facts.toString(), isNot(contains('Remote')));
      expect(facts.toString(), isNot(contains('192.168.10.12')));
    },
  );

  testWidgets('real topology menu opens both compact read-only views', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TopologyPreviewScreen(
          intent: plan,
          onIntentSaved: (_) async {
            saves++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('More actions'));
    await tap(tester, find.text('Offline outage impact'));
    expect(find.byType(OutageImpactScreen), findsOneWidget);
    await tap(tester, find.byKey(const Key('outage-choice')));
    await tap(tester, find.text('A-SW').last);
    await tap(tester, find.text('Reference destination'));
    await tap(tester, find.text('Remote-PC').last);
    await tap(tester, find.text('Compare offline'));
    expect(find.textContaining('Newly blocked: 1'), findsWidgets);
    expect(find.textContaining('Not proven: 0'), findsWidgets);
    await tap(tester, find.byType(BackButton));
    await tap(tester, find.byTooltip('More actions'));
    await tap(tester, find.text('Department handout'));
    expect(find.byType(DepartmentHandoutScreen), findsOneWidget);
    await tap(tester, find.byKey(const Key('handout-department')));
    await tap(tester, find.text('Accounting').last);
    expect(find.text('192.168.10.11/24'), findsOneWidget);
    expect(find.text('192.168.10.12/24'), findsNothing);
    expect(find.text('Remote-GW'), findsNothing);
    expect(saves, 0);
  });
}
