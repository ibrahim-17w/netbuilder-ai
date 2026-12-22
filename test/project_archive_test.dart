import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/project_archive.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test(
    'archive retains exact history and evidence without matching display names',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await MemoryService.createSchema(db);
      final memory = MemoryService(injected: db);
      Future<int> add(String key, {int? parent}) => memory.logBuild(
        BuildRecord(
          projectName: 'Same name',
          projectKey: key,
          parentVersionId: parent,
          instruction: 'draft',
          intentJson: '{}',
          target: 'packet-tracer',
          createdAt: DateTime(2026),
        ),
      );
      final old = await add('nb-project:first');
      final newer = await add('nb-project:first', parent: old);
      final other = await add('nb-project:second');
      final legacy = await add('');
      final child = await add('', parent: legacy);
      final separateLegacy = await add('');
      await memory.setPref('project-checks-demo', 'kept');
      final archive = ProjectArchive(memory);
      final originals = await memory.recentBuilds();
      BuildRecord record(int id) => originals.firstWhere((r) => r.id == id);
      expect(await archive.archive(record(newer)), isTrue);
      expect(await archive.archive(record(child)), isTrue);
      final reopened = ProjectArchive(MemoryService(injected: db));
      final archived = await reopened.archivedBuildIds();
      expect(archived, {old, newer, legacy, child});
      expect((await memory.recentBuilds(skipIds: archived)).map((r) => r.id), [
        separateLegacy,
        other,
      ]);
      final list = await reopened.list();
      expect(list.map((p) => p.versions), [2, 2]);
      expect(await memory.readPref('project-checks-demo'), 'kept');
      await reopened.restore('project:nb-project:first');
      expect(await archive.archivedBuildIds(), {legacy, child});
      expect(
        (await memory.recentBuilds()).map((r) => r.toMap()),
        originals.map((r) => r.toMap()),
      );
    },
  );
}
