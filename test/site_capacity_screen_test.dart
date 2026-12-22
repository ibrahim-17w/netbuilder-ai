import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/home_screen.dart';
import 'package:net_builder/screens/site_capacity_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/site_capacity_budget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'subtract commitments and reserves once; blank is unknown and overbooked remains negative',
    () {
      final date = DateTime(2026, 4, 15);
      final spare = SiteCapacityBudget('HQ', CapacityResource.ports, [
        24,
        15,
        2,
        3,
        5,
      ], date);
      expect(spare.result, (now: 7, afterGrowth: 4, margin: -1));
      final over = SiteCapacityBudget('HQ', CapacityResource.addresses, [
        12,
        12,
        1,
        0,
        0,
      ], date);
      expect(over.result, (now: -1, afterGrowth: -1, margin: -1));
      final unknown = SiteCapacityBudget('Branch', CapacityResource.ports, [
        12,
        null,
        0,
        0,
        0,
      ], date);
      expect(unknown.result, isNull);
      expect(SiteCapacityBudget.fromJson(spare.toJson()).reviewed, date);
    },
  );

  test(
    'capacity scope, sites and resource units stay independent on disk',
    () async {
      final date = DateTime(2026, 4, 15);
      final budgets = [
        SiteCapacityBudget('HQ', CapacityResource.ports, [
          12,
          2,
          0,
          0,
          4,
        ], date),
        SiteCapacityBudget('HQ', CapacityResource.addresses, [
          25,
          4,
          2,
          4,
          10,
        ], date),
        SiteCapacityBudget('West', CapacityResource.ports, [
          12,
          12,
          1,
          0,
          0,
        ], date),
      ];
      await SiteCapacityStore.save('project:first', budgets);
      final stored = await SiteCapacityStore.read('project:first');
      expect(stored.map((b) => b.identity), [
        'hq:ports',
        'hq:addresses',
        'west:ports',
      ]);
      expect(stored.map((b) => b.result!.margin), [6, 5, -1]);
      expect(await SiteCapacityStore.read('project:second'), isEmpty);
    },
  );

  testWidgets(
    'Saved project row opens capability; explicit save and reopen preserve exact counts and original plan',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late MemoryService memory;
      const scope = 'project:nb-project:site-capacity';
      final plan = NetworkIntent.parseSimple(
        'Classroom',
        '1 router, 1 switch, 2 pcs',
      );
      final encoded = jsonEncode(plan.toJson());
      Future<void> tick() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }

      await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        addTearDown(db.close);
        await MemoryService.createSchema(db);
        memory = MemoryService(injected: db);
        await memory.logBuild(
          BuildRecord(
            projectName: 'Classroom',
            projectKey: 'nb-project:site-capacity',
            instruction: 'Offline lab',
            intentJson: encoded,
            target: 'packet-tracer',
            createdAt: DateTime(2026, 4, 15),
          ),
        );
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: memory,
            child: MaterialApp(
              home: Scaffold(body: HomeScreen(onOpen: (_) {})),
            ),
          ),
        );
        await tick();
      });
      Future<void> openCapacity() async {
        await tester.tap(find.byTooltip('Row actions').first);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.text('Site capacity'));
          await tick();
        });
        expect(find.byType(SiteCapacityScreen), findsOneWidget);
      }

      await openCapacity();
      final add = find.byKey(const Key('site-capacity-add'));
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('site-capacity-name')),
        'West',
      );
      for (final (i, value) in ['٢٤', '15', '2', '3', '5'].indexed) {
        final field = find.byKey(Key('site-capacity-count-$i'));
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }
      final confirm = find.byKey(const Key('site-capacity-confirm'));
      await tester.ensureVisible(confirm);
      await tester.runAsync(() async {
        await tester.tap(confirm);
        await tick();
        expect((await SiteCapacityStore.read(scope)).single.counts, [
          24,
          15,
          2,
          3,
          5,
        ]);
        expect((await memory.recentBuilds()).single.intentJson, encoded);
      });
      expect(find.text('Projected shortfall'), findsOneWidget);
      expect(find.text('Free now: 7'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openCapacity();
      expect(find.text('Margin vs target: -1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
