import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/site_capacity_screen.dart';
import 'package:net_builder/services/site_capacity_budget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'reviewed local budgets forecast independent ports and addresses without writing',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime.utc(2026);
      const scope = 'project:reviewed class';
      await SiteCapacityStore.save(scope, [
        SiteCapacityBudget('Lab switch', CapacityResource.ports, [
          24,
          14,
          2,
          4,
          2,
        ], now),
        SiteCapacityBudget('East', CapacityResource.addresses, [
          32,
          18,
          1,
          3,
          4,
        ], now),
        SiteCapacityBudget('West', CapacityResource.ports, [
          null,
          4,
          1,
          3,
          4,
        ], now),
      ]);
      await tester.binding.setSurfaceSize(const Size(640, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(
          home: SiteCapacityScreen(scope: scope, projectName: 'Fixture'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Site growth forecast'));
      await tester.pumpAndSettle();
      expect(find.text('Unassessed budgets: 3'), findsOneWidget);
      expect(
        find.text('Reviewed budget incomplete; cannot forecast.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('growth-extra-lab switch:ports')),
        '6',
      );
      await tester.enterText(
        find.byKey(const ValueKey('growth-extra-east:addresses')),
        '7',
      );
      await tester.pump();
      expect(find.text('At capacity or short'), findsOneWidget);
      expect(find.text('Forecast shortage: 2'), findsOneWidget);
      expect(find.text('Forecast spare: 3'), findsOneWidget);
      expect(find.text('Unassessed budgets: 1'), findsOneWidget);
      final rows = await SiteCapacityStore.read(scope);
      expect(rows[0].counts, [24, 14, 2, 4, 2]);
      expect(rows[1].counts, [32, 18, 1, 3, 4]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Site growth forecast'));
      await tester.pumpAndSettle();
      expect(find.text('Unassessed budgets: 3'), findsOneWidget);
    },
  );
}
