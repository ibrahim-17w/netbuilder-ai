import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/design_comparison_screen.dart';
import 'package:net_builder/services/design_comparison.dart';
import 'package:shared_preferences/shared_preferences.dart';

NetworkIntent _working({String name = 'Oak classroom'}) =>
    NetworkIntent.parseSimple(name, '1 switch and 2 PCs');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'A/B snapshots save independently and contain no transcript metadata',
    () async {
      final p = _working();
      final active = NetworkIntent(
        projectName: p.projectName,
        nodes: p.nodes,
        links: p.links,
        addressing: p.addressing,
        notes: const ['private-transcript-needle'],
        assumptions: const ['private-assumption-needle'],
        questions: const ['private-question-needle'],
      );
      final store = DesignComparisonStore();
      await store.save(
        DesignSlot.a,
        DesignSnapshot.capture(active, now: DateTime.utc(2026, 6, 1)),
      );
      await store.save(
        DesignSlot.b,
        DesignSnapshot.capture(_working(name: 'Pine classroom')),
      );
      final stored = await DesignComparisonStore().read(DesignSlot.a);
      expect(stored!.plan.projectName, 'Oak classroom');
      expect(stored.plan.notes, isEmpty);
      expect(stored.plan.questions, isEmpty);
      expect(stored.capturedAt, DateTime.utc(2026, 6, 1));
      expect(stored.encode(), isNot(contains('needle')));
      expect(active.notes, isNotEmpty);
      expect(
        (await store.read(DesignSlot.b))!.plan.projectName,
        'Pine classroom',
      );
      await store.clear(DesignSlot.a);
      expect(await store.read(DesignSlot.a), isNull);
      expect(await store.read(DesignSlot.b), isNotNull);
    },
  );

  test(
    'metrics count exact rows and prefixes, not guessed network capacity',
    () {
      const testPlan = NetworkIntent(
        projectName: 'Example',
        addressing: [
          InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.0.2.10/26'),
          InterfaceAddr(node: 'PC2', iface: 'Fa0', ipCidr: '192.0.2.10/26'),
          InterfaceAddr(node: 'PC3', iface: 'Fa0', ipCidr: '192.0.2.72/26'),
          InterfaceAddr(node: 'PC4', iface: 'Fa0', ipCidr: 'invalid'),
          InterfaceAddr(node: 'PC5', iface: 'Fa0', ipCidr: ''),
        ],
      );
      final m = DesignMetrics.read(testPlan);
      expect(m.ipv4Rows, 4);
      expect(m.uniqueIpv4Addresses, 2);
      expect(m.uniqueIpv4Subnets, 2);
      expect(m.ipv4RowsNotParsed, 1);
    },
  );

  test(
    'same named endpoints compare blocked vs pass; no fuzzy substitutions',
    () {
      final a = _working();
      final b = NetworkIntent(
        projectName: 'No cables',
        nodes: a.nodes,
        addressing: a.addressing,
      );
      expect(
        DesignComparison.path(a, 'PC1', 'PC2').status,
        DesignPathStatus.modeledPass,
      );
      expect(
        DesignComparison.path(b, 'PC1', 'PC2').status,
        DesignPathStatus.modeledBlock,
      );
      expect(
        DesignComparison.path(a, 'PC1', 'PC7').status,
        DesignPathStatus.missingEndpoint,
      );
    },
  );

  testWidgets('user saves active design to A then B and cancels overwrite', (
    tester,
  ) async {
    Future<void> open(NetworkIntent plan) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DesignComparisonScreen(
            key: ValueKey(plan.projectName),
            currentPlan: plan,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open(_working());
    await tester.tap(find.byKey(const ValueKey('compare-save-a')));
    await tester.pumpAndSettle();
    await open(_working(name: 'Pine classroom'));
    expect(find.text('Oak classroom'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('compare-save-b')));
    await tester.pumpAndSettle();
    expect(find.text('Pine classroom'), findsOneWidget);
    expect(find.text('Total devices'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('compare-save-a')));
    await tester.pumpAndSettle();
    expect(find.text('Replace design A?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Oak classroom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact RTL has both snapshots and no layout errors', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(330, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = DesignComparisonStore();
    final plan = _working();
    await store.save(DesignSlot.a, DesignSnapshot.capture(plan));
    await store.save(DesignSlot.b, DesignSnapshot.capture(plan));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: DesignComparisonScreen(currentPlan: plan),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('مقارنة التصاميم'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('compare-from')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });
}
