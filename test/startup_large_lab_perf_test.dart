import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/app/destinations.dart';
import 'package:net_builder/services/foreground_status_poller.dart';
import 'package:net_builder/services/last_workspace.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test(
    'restores only a durable destination without storing a file or plan',
    () async {
      SharedPreferences.setMockInitialValues({
        LastWorkspace.preferenceKey: 'execution',
      });
      expect(await LastWorkspace.load(), AppDestination.chat);
      await LastWorkspace.save(AppDestination.labs);
      expect(await LastWorkspace.load(), AppDestination.labs);
      await LastWorkspace.save(AppDestination.execution);
      await LastWorkspace.save(AppDestination.settings);
      expect(await LastWorkspace.load(), AppDestination.labs);
    },
  );

  test(
    'new store has no static FTS rows before requested knowledge lookup',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      final service = MemoryService(injected: db);
      await MemoryService.createSchema(db);
      Future<int> builtIns() async =>
          (await db.rawQuery(
                "SELECT COUNT(*) AS n FROM knowledge_fts WHERE kind = 'offline_kb'",
              )).single['n']!
              as int;
      expect(await builtIns(), 0);
      expect(service.knowledgeDb, same(db));
      await Future.wait([
        UnifiedKnowledgeStore.syncStaticCorpus(db),
        service.syncKnowledgeIndex(),
      ]);
      final expected = UnifiedKnowledgeIndex.staticDocs
          .where((d) => d.kind == 'offline_kb')
          .length;
      expect(await builtIns(), expected);
      expect(UnifiedKnowledgeStore.isStaticCorpusCached(db), isTrue);
    },
  );

  testWidgets(
    'status polling is idle until visible and invalidates in-flight reschedules',
    (tester) async {
      var calls = 0;
      final first = Completer<Duration>();
      final poller = ForegroundStatusPoller(() async {
        calls++;
        if (calls == 1) return first.future;
        return const Duration(seconds: 8);
      });
      addTearDown(poller.dispose);

      await tester.pump(const Duration(seconds: 25));
      expect(calls, 0);
      poller.setActive(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, 1);
      poller.setActive(false);
      first.complete(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 30));
      expect(calls, 1);
      poller.setActive(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, 2);
      await tester.pump(const Duration(seconds: 7));
      expect(calls, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 3);
      poller.dispose();
      await tester.pump(const Duration(seconds: 60));
      expect(calls, 3);
    },
  );
}
