import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/offline_project_checks.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:convert';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final plan = NetworkIntent.parseSimple('checks', '1 router 1 switch 2 PCs');
  late MemoryService memory;
  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('nb-checks-');
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
    await MemoryService.createSchema(db);
    memory = MemoryService(injected: db);
    addTearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });
  });
  test(
    'bounded modeled history migrates an old result and keeps real times',
    () async {
      final store = ProjectChecks(memory, 'history-design');
      final key = '${ProjectChecks.storageKey(store.project)}:offline-v1';
      final check = ProjectChecks.create(
        plan,
        plan.nodes.first.name,
        plan.nodes.last.name,
      );
      await memory.setPref(
        key,
        jsonEncode(
          OfflineCheckRun(
            revision: plan.revision,
            outcomes: {check.id: ModeledCheckOutcome.matches},
          ).toJson(),
        ),
      );
      var time = DateTime.utc(2026, 12, 22);
      final service = OfflineProjectChecks(store, clock: () => time);
      expect((await service.history()).single.recordedAt, isNull);
      await service.run(plan, [check]);
      expect((await service.history()).last.recordedAt, isNull);
      for (var i = 1; i <= 24; i++) {
        time = DateTime.utc(2026, 12, 22, 0, i);
        await service.run(plan, [check]);
      }
      final reloaded = await OfflineProjectChecks(store).history();
      expect(reloaded.length, 24);
      expect(reloaded.first.recordedAt, DateTime.utc(2026, 12, 22, 0, 24));
      expect(reloaded.last.recordedAt, DateTime.utc(2026, 12, 22, 0, 1));
      expect(reloaded.first.outcomes.containsKey(check.id), isTrue);
      expect(
        await OfflineProjectChecks(
          ProjectChecks(memory, 'different'),
        ).history(),
        isEmpty,
      );
    },
  );

  test(
    'checks persist across service instances and stay project scoped',
    () async {
      final check = ProjectChecks.create(
        plan,
        plan.nodes.first.name,
        plan.nodes.last.name,
      );
      await ProjectChecks(memory, 'one').save([check]);
      final restored = (await ProjectChecks(memory, 'one').load()).single;
      expect(restored.toJson(), check.toJson());
      expect(await ProjectChecks(memory, 'two').load(), isEmpty);
      expect(
        ProjectChecks.preview(check, plan),
        contains('live result remains unverified'),
      );
    },
  );
  test('only matching live evidence can pass; changed plans become stale', () {
    final check = ProjectChecks.create(
      plan,
      plan.nodes.first.name,
      plan.nodes.last.name,
    );
    final result = ProjectChecks.applyReport(check, plan, {
      'tests': [
        {
          'checkId': check.id,
          'status': 'passed',
          'evidence': 'Replies received',
        },
      ],
    });
    expect(result.statusFor(plan), 'passed');
    expect(result.statusFor(plan.copyWith(routing: 'ospf')), 'stale');
    expect(
      ProjectChecks.applyReport(check, plan, {
        'tests': [
          {'checkId': check.id, 'status': 'passed'},
        ],
      }).status,
      'unverified',
    );
    expect(
      ProjectChecks.applyReport(check, plan, {'tests': []}).status,
      isNot('passed'),
    );
    final deny = ProjectChecks.create(
      plan,
      plan.nodes.first.name,
      plan.nodes.last.name,
      allow: false,
    );
    expect(
      ProjectChecks.applyReport(deny, plan, {
        'tests': [
          {'checkId': deny.id, 'status': 'passed'},
        ],
      }).status,
      'manual',
    );
  });
  testWidgets('project screen displays saved checks and their evidence state', (
    tester,
  ) async {
    final previousOverride = SettingsService.mobileOverrideForTests;
    SettingsService.mobileOverrideForTests = true;
    addTearDown(
      () => SettingsService.mobileOverrideForTests = previousOverride,
    );
    final check = ProjectChecks.create(
      plan,
      plan.nodes.first.name,
      plan.nodes.last.name,
    );
    await tester.runAsync(() => ProjectChecks(memory, 'checks').save([check]));
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: memory,
        child: MaterialApp(
          home: ProjectChecksScreen(
            record: BuildRecord(
              projectName: 'checks',
              instruction: '',
              intentJson: jsonEncode(plan.toPlannerJson()),
              target: 'packet-tracer',
              createdAt: DateTime.now(),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
    expect(find.text(check.label), findsOneWidget);
    expect(find.text('unverified'), findsOneWidget);
    expect(find.text('Add check'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Run in Packet Tracer'),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Live checks require'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'offline matrix compares revisions without changing live results',
    () async {
      final hosts = plan.nodes.where((n) => n.type == 'pc').toList();
      expect(hosts, hasLength(2));
      final store = ProjectChecks(memory, 'matrix');
      final pair = ProjectChecks.create(plan, hosts[0].name, hosts[1].name);
      final notModeled = ProjectCheck(
        id: 'service-row',
        source: hosts[0].name,
        destination: hosts[1].name,
        kind: 'unsupported',
      );
      await store.save([pair, notModeled]);
      final before = await OfflineProjectChecks(
        store,
      ).run(plan, [pair, notModeled]);
      expect(before.outcomes[pair.id], ModeledCheckOutcome.matches);
      expect(before.outcomes[notModeled.id], ModeledCheckOutcome.notEvaluated);
      expect(before.changed, isEmpty);
      final unplugged = plan.copyWith(links: const []);
      final after = await OfflineProjectChecks(
        store,
      ).run(unplugged, [pair, notModeled]);
      expect(after.revision, isNot(before.revision));
      expect(after.outcomes[pair.id], ModeledCheckOutcome.differs);
      expect(after.changed, {pair.id});
      expect(
        (await OfflineProjectChecks(
          store,
        ).run(unplugged, [pair, notModeled])).changed,
        {pair.id},
      );
      expect((await OfflineProjectChecks(store).load())?.changed, {pair.id});
      expect(
        await OfflineProjectChecks(ProjectChecks(memory, 'sibling')).load(),
        isNull,
      );
      expect(
        (await store.load()).every((c) => c.status == 'unverified'),
        isTrue,
      );
    },
  );

  testWidgets('Project checks runs the offline model from the real screen', (
    tester,
  ) async {
    final hosts = plan.nodes.where((n) => n.type == 'pc').toList();
    final row = ProjectChecks.create(plan, hosts[0].name, hosts[1].name);
    await tester.runAsync(
      () => ProjectChecks(memory, 'matrix-widget').save([row]),
    );
    final record = BuildRecord(
      projectName: 'matrix-widget',
      instruction: '',
      intentJson: jsonEncode(plan.toPlannerJson()),
      target: 'packet-tracer',
      createdAt: DateTime.now(),
    );
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: memory,
        child: MaterialApp(home: ProjectChecksScreen(record: record)),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Run offline checks'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.text('Modeled: matches expectation'), findsOneWidget);
    expect(find.text('unverified'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('stale offline project evidence names actual changed fields', (
    tester,
  ) async {
    final pair = ProjectChecks.create(
      plan,
      plan.nodes.first.name,
      plan.nodes.last.name,
    );
    final store = ProjectChecks(memory, 'checks');
    await tester.runAsync(() async {
      await store.save([pair]);
      await OfflineProjectChecks(store).run(plan, [pair]);
    });
    final port = plan.addressing.first;
    final newer = plan.copyWith(
      addressing: [
        InterfaceAddr(
          node: port.node,
          iface: port.iface,
          ipCidr: '172.21.9.1/24',
        ),
        ...plan.addressing.skip(1),
      ],
    );
    await tester.binding.setSurfaceSize(const Size(1400, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: memory,
        child: MaterialApp(
          home: ProjectChecksScreen(
            record: BuildRecord(
              projectName: 'checks',
              instruction: '',
              intentJson: jsonEncode(newer.toPlannerJson()),
              target: 'packet-tracer',
              createdAt: DateTime.now(),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
    final reason = find.textContaining(
      'IP address or prefix: ${port.node} ${port.iface} (changed)',
    );
    expect(reason, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
