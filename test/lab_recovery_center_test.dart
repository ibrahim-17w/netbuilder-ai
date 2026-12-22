import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/topology_draft_store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _source = NetworkIntent(
  projectName: 'Campus autosave',
  nodes: [NetNode(name: 'Classroom PC', type: 'pc')],
  layout: {'Classroom PC': Offset(103, 77)},
);
const _scope = 'project:original-lab';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'lists latest per source across scopes and keeps undated legacy drafts',
    () async {
      final store = TopologyDraftStore();
      final prefs = await SharedPreferences.getInstance();
      const legacy = 'chat:older';
      await prefs.setString(
        'net_builder.topology.v1.draft.${LocalProjectScope.storageKey(legacy)}',
        jsonEncode({
          'v': 1,
          'base': 'older',
          'plan': _source.toJson(includeSecrets: false),
        }),
      );
      await store.write(_scope, _source.buildRevision, _source);
      await store.write(LocalProjectScope.blankCanvas, 'scratch-base', _source);
      final list = await store.listRecovery();
      expect(list.map((row) => row.scope).toSet(), {
        _scope,
        legacy,
        LocalProjectScope.blankCanvas,
      });
      expect(list.last.scope, legacy);
      expect(list.last.savedAt, isNull);
      expect(list.first.savedAt, isNotNull);
    },
  );

  test(
    'copy has unique storage, and reopening retains both source and copy drafts',
    () async {
      final store = TopologyDraftStore();
      final sourceBase = _source.buildRevision;
      await store.write(_scope, sourceBase, _source);
      final source = (await store.listRecovery()).single;
      expect(await store.restoreAsCopy(source, _source.projectName), isNull);
      final copy = (await store.restoreAsCopy(source, 'Campus copy'))!;
      final another = (await store.restoreAsCopy(source, 'Campus copy two'))!;
      expect(copy.scope, isNot(_scope));
      expect(copy.scope, isNot(another.scope));
      expect(copy.plan.layout, _source.layout);
      final revised = copy.plan.copyWith(
        layout: const {'Classroom PC': Offset(200, 120)},
      );
      expect(
        await store.write(copy.scope, copy.base, revised),
        DraftWrite.saved,
      );
      final rows = (await store.listRecovery())
          .where((e) => e.scope == copy.scope)
          .toList();
      expect(rows.map((e) => e.isDraft).toSet(), {true, false});
      expect((await store.read(copy.scope, copy.base))?.layout, revised.layout);
      expect((await store.read(_scope, sourceBase))?.layout, _source.layout);
      expect(
        await store.read(another.scope, another.base, committed: true),
        isNotNull,
      );
      final changedSource = _source.copyWith(
        layout: const {'Classroom PC': Offset(10, 1)},
      );
      await store.write(_scope, sourceBase, changedSource);
      expect(await store.restoreAsCopy(source, 'Outdated copy'), isNull);
    },
  );

  test(
    'rejects secret-bearing legacy blobs and refuses newly entered credential text',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = TopologyDraftStore();
      final secret = _source.copyWith(
        security: const SecurityIntent(
          enableSecret: 'fixture-only-test-secret',
        ),
      );
      expect(
        await store.write(_scope, 'a', secret),
        DraftWrite.sensitiveOrLarge,
      );
      expect(prefs.getKeys(), isEmpty);
      await prefs.setString(
        'net_builder.topology.v1.draft.${LocalProjectScope.storageKey(_scope)}',
        jsonEncode({'v': 1, 'base': 'a', 'plan': secret.toJson()}),
      );
      expect(await store.read(_scope, 'a'), isNull);
      expect(await store.listRecovery(), isEmpty);
      expect(prefs.getKeys(), hasLength(1));
      await store.write('scratch:safe', 'other', _source);
      final safe = (await store.listRecovery()).single;
      expect(
        await store.restoreAsCopy(safe, 'enable secret fixture-name-secret'),
        isNull,
      );
      expect((await store.listRecovery()).single.scope, safe.scope);
    },
  );

  testWidgets(
    'Labs recovery opens named topology copy without mutating original',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(480, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = TopologyDraftStore();
      await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        addTearDown(db.close);
        await MemoryService.createSchema(db);
        final memory = MemoryService(injected: db);
        await store.write(_scope, _source.buildRevision, _source);
        await tester.pumpWidget(
          ChangeNotifierProvider<MemoryService>.value(
            value: memory,
            child: MaterialApp(home: LabsScreen(onUseBrief: (_, _) {})),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-lab-recovery-center')));
      await tester.pumpAndSettle();
      expect(find.text('Lab recovery center'), findsOneWidget);
      expect(find.text('Campus autosave'), findsOneWidget);
      await tester.tap(find.byTooltip('Restore as a copy'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('recovery-copy-name')),
        'Named isolated lab',
      );
      await tester.tap(find.byKey(const Key('confirm-recovery-copy')));
      await tester.pumpAndSettle();
      final canvas = tester.widget<TopologyPreviewScreen>(
        find.byType(TopologyPreviewScreen),
      );
      expect(canvas.intent.projectName, 'Named isolated lab');
      expect(canvas.projectStorageId, startsWith('recovery:'));
      expect(canvas.intent.layout, _source.layout);
      expect(
        (await store.read(_scope, _source.buildRevision))?.projectName,
        _source.projectName,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
