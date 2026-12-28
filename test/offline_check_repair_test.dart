import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/plan_version_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/offline_check_repair.dart';
import 'package:net_builder/services/offline_project_checks.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final plan = NetworkIntent.fromJson({
    'nodes': [
      {'name': 'A', 'type': 'pc'},
      {'name': 'B', 'type': 'pc'},
    ],
    'links': [
      {'a': 'A', 'aIf': 'eth0', 'b': 'B', 'bIf': 'eth0', 'exactPorts': true},
    ],
    'addressing': [
      {'node': 'A', 'iface': 'eth0', 'ipCidr': '192.0.2.1/25'},
      {'node': 'B', 'iface': 'eth0', 'ipCidr': '192.0.2.129/24'},
    ],
  });
  final row = ProjectChecks.create(plan, 'A', 'B');
  test('explicit subnet yields a verified mask-only proposal', () {
    expect(
      OfflineProjectChecks.evaluate(row, plan),
      ModeledCheckOutcome.differs,
    );
    final repair = OfflineCheckRepair.propose(plan, [row], row, '192.0.2.0/24');
    expect(repair?.after, '192.0.2.1/24');
    expect(plan.addressing.first.ipCidr, '192.0.2.1/25');
    expect(
      OfflineProjectChecks.evaluate(row, repair!.plan),
      ModeledCheckOutcome.matches,
    );
  });
  test('denied intent and invalid or guessed input are not repaired', () {
    final deny = ProjectChecks.create(plan, 'A', 'B', allow: false);
    expect(
      OfflineCheckRepair.propose(plan, [row, deny], row, '192.0.2.0/24'),
      isNull,
    );
    expect(
      OfflineCheckRepair.propose(plan, [deny], deny, '192.0.2.0/24'),
      isNull,
    );
    expect(OfflineCheckRepair.propose(plan, [row], row, ''), isNull);
    expect(
      OfflineCheckRepair.propose(plan, [row], row, '192.0.2.1/24'),
      isNull,
    );
  });
  testWidgets(
    'real Project Checks preview saves only on confirmation and reruns',
    (tester) async {
      final plan = NetworkIntent.fromJson({
        'nodes': [
          for (final n in ['A', 'B', 'C', 'D']) {'name': n, 'type': 'pc'},
        ],
        'links': [
          for (final p in [('A', 'B'), ('C', 'D')])
            {
              'a': p.$1,
              'aIf': 'eth0',
              'b': p.$2,
              'bIf': 'eth0',
              'exactPorts': true,
            },
        ],
        'addressing': [
          for (final p in [
            ('A', '192.0.2.1/25'),
            ('B', '192.0.2.129/24'),
            ('C', '198.51.100.1/25'),
            ('D', '198.51.100.129/24'),
          ])
            {'node': p.$1, 'iface': 'eth0', 'ipCidr': p.$2},
        ],
      });
      final row = ProjectChecks.create(plan, 'A', 'B');
      final second = ProjectChecks.create(plan, 'C', 'D');
      await tester.binding.setSurfaceSize(const Size(1400, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dir = Directory.systemTemp.createTempSync('nb-repair-checks-');
      final db = (await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
        await MemoryService.createSchema(db);
        return db;
      }))!;
      addTearDown(db.close);
      final memory = MemoryService(injected: db);
      final record = BuildRecord(
        projectName: 'Repair',
        projectKey: 'repair-ui',
        instruction: '',
        intentJson: jsonEncode(plan.toPlannerJson()),
        target: 'packet-tracer',
        createdAt: DateTime.now(),
      );
      final checks = ProjectChecks(memory, 'repair-ui');
      await tester.runAsync(() async {
        await checks.save([row, second]);
        await OfflineProjectChecks(checks).run(plan, [row, second]);
      });
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: memory,
          child: MaterialApp(home: ProjectChecksScreen(record: record)),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 55)),
          );
        }
        await tester.pump();
      }

      await settle();
      final action = find.text('Fix with AI').first;
      await tester.scrollUntilVisible(
        action,
        260,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '192.0.2.0/24');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview proposal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('differs → matches'), findsOneWidget);
      expect(
        find.textContaining('192.0.2.1/25 → 192.0.2.1/24'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Queue step and choose next check'));
      await tester.tap(find.text('Queue step and choose next check'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(second.label).last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Step 1: A eth0'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '198.51.100.0/24');
      await tester.tap(find.text('Preview proposal'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('198.51.100.1/25 → 198.51.100.1/24'),
        findsOneWidget,
      );
      await tester.runAsync(
        () async => await tester.tap(find.text('Save new local revision')),
      );
      await settle();
      expect(find.textContaining('Modeled: matches expectation'), findsWidgets);
      final versions = await tester.runAsync(
        () => PlanVersionService.timeline(memory, projectKey: 'repair-ui'),
      );
      expect(versions, hasLength(1));
      expect(versions!.single.status, 'planned');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
