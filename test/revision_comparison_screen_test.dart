import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/home_screen.dart';
import 'package:net_builder/screens/revision_comparison_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('known catalog spare decreases by exactly one for a known cable', () {
    final variant = PacketTracerCatalog.instance
        .device('2960')!
        .variants
        .firstWhere(
          (v) => v.ports.any((p) => !p.inferred && p.medium == 'copper'),
        );
    final port = variant.ports.firstWhere(
      (p) => !p.inferred && p.medium == 'copper',
    );
    final plan = NetworkIntent(
      projectName: 'Wiring',
      nodes: [
        NetNode(
          name: 'SW1',
          type: 'switch',
          model: '2960',
          variantKey: variant.key,
        ),
        const NetNode(name: 'Host', type: 'pc'),
      ],
    );
    final empty = revisionPortHeadroom(plan);
    final linked = revisionPortHeadroom(
      plan.copyWith(
        links: [NetLink(a: 'SW1', aIf: port.name, b: 'Host', bIf: 'Ethernet0')],
      ),
    );
    expect(empty.spare, greaterThan(0));
    expect(linked.spare, empty.spare - 1);
    expect(linked.knownDevices, 1);
    expect(linked.unknownDevices, 1);
  });

  test(
    'ambiguous and unrecognized hardware never masquerades as zero spare',
    () {
      final result = revisionPortHeadroom(
        const NetworkIntent(
          projectName: 'Test',
          nodes: [
            NetNode(name: 'PC1', type: 'pc'),
            NetNode(name: 'R1', type: 'router', model: 'not-catalogued'),
          ],
        ),
      );
      expect(result, (spare: 0, knownDevices: 0, unknownDevices: 2));
    },
  );

  testWidgets('Saved Projects compares two real isolated rows without writes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late MemoryService memory;
    await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await MemoryService.createSchema(db);
      memory = MemoryService(injected: db);
      for (var i = 0; i < 3; i++) {
        final project = i == 2 ? 'Unrelated test project' : 'Classroom Plan';
        final plan = NetworkIntent.parseSimple(
          project,
          '1 router, 1 switch, ${i + 1} pcs',
        );
        await memory.logBuild(
          BuildRecord(
            projectName: project,
            projectKey: i == 2
                ? 'nb-project:unrelated'
                : 'nb-project:classroom',
            instruction: 'An offline classroom brief',
            intentJson: jsonEncode(plan.toJson()),
            target: 'packet-tracer',
            createdAt: DateTime(2026, 1, 10 - i),
          ),
        );
      }
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: MaterialApp(
            home: Scaffold(body: HomeScreen(onOpen: (_) {})),
          ),
        ),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    expect(find.byTooltip('Row actions'), findsWidgets);
    final rowAction = find.byTooltip('Row actions').first;
    await tester.ensureVisible(rowAction);
    await tester.tap(rowAction);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Compare saved revisions'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    expect(find.byType(RevisionComparisonScreen), findsOneWidget);
    expect(find.text('Devices: 3'), findsOneWidget);
    expect(find.text('Devices: 4'), findsOneWidget);
    expect(find.text('Devices: 5'), findsNothing);
    expect(find.textContaining('Spare known wired ports:'), findsNWidgets(2));

    await tester.tap(find.text('Path source'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PC1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Path target'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PC2').last);
    await tester.pumpAndSettle();
    expect(find.text('Endpoint absent'), findsOneWidget);
    expect(find.text('Passes model checks'), findsOneWidget);
    expect(
      find.text('Cannot compare hops without both endpoints'),
      findsOneWidget,
    );
    final list = find.byType(ListView);
    await tester.drag(list, const Offset(0, -390));
    await tester.pumpAndSettle();
    expect(find.text('Changes in the saved plan'), findsOneWidget);
    expect(find.text('Device › PC2 › Present'), findsOneWidget);
    expect(find.text('A: Not set'), findsWidgets);
    expect(find.text('B: Yes'), findsWidgets);
    await tester.runAsync(() async {
      expect(await memory.recentBuilds(), hasLength(3));
    });
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final saved = (await tester.runAsync(() => memory.recentBuilds()))!;
    final classroom = saved
        .where((row) => row.projectName == 'Classroom Plan')
        .toList();
    expect(classroom, hasLength(2));
    final projects = find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(ListView),
        )
        .first;
    final projectsScroll = find
        .descendant(of: projects, matching: find.byType(Scrollable))
        .first;
    await tester.drag(projects, const Offset(0, 950));
    await tester.pumpAndSettle();
    for (final record in classroom) {
      final selection = find.byKey(ValueKey('saved-compare-${record.id}'));
      if (selection.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          selection,
          170,
          scrollable: projectsScroll,
        );
      } else {
        await tester.ensureVisible(selection);
      }
      await tester.pumpAndSettle();
      expect(selection.hitTestable(), findsOneWidget);
      expect(tester.widget<Checkbox>(selection).value, isFalse);
      await tester.tap(selection);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(selection).value, isTrue);
    }
    await tester.drag(projects, const Offset(0, 950));
    await tester.pumpAndSettle();
    final compare = find.text('Compare versions');
    expect(compare.hitTestable(), findsOneWidget);
    await tester.tap(compare);
    await tester.pumpAndSettle();
    expect(find.text('Plan version comparison'), findsOneWidget);
    expect(find.text('Changes in the saved plan'), findsOneWidget);
    expect(find.text('Device › PC2 › Present'), findsOneWidget);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect(await memory.recentBuilds(), hasLength(3));
    });
    await tester.drag(find.byType(ListView).first, const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Row actions').first);
    await tester.tap(find.byTooltip('Row actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive project'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Archive project'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    expect(find.text('Classroom Plan'), findsNothing);
    await tester.ensureVisible(find.byTooltip('More actions').first);
    await tester.tap(find.byTooltip('More actions').first);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Archived projects'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    expect(find.text('Classroom Plan'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Restore'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(await memory.recentBuilds(), hasLength(3));
    });
    expect(find.text('Classroom Plan'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
