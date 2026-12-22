import '../models/build_record.dart';
import 'memory_service.dart';
import 'topology_draft_store.dart';

typedef ArchivedProject = ({String scope, String name, int versions});

class ProjectArchive {
  ProjectArchive(this.memory);
  final MemoryService memory;

  Map<int, String> scopes(List<BuildRecord> history) {
    final rows = {
      for (final row in history)
        if (row.id != null) row.id!: row,
    };
    final result = <int, String>{};
    for (final id in rows.keys) {
      final seen = <int>{};
      var cursor = id;
      String? scope;
      while (seen.add(cursor)) {
        final prior = result[cursor];
        if (prior != null) {
          scope = prior;
          break;
        }
        final row = rows[cursor]!;
        final stable = LocalProjectScope.record(row);
        if (stable?.startsWith('project:') == true) {
          scope = stable;
          break;
        }
        final parent = row.parentVersionId;
        if (parent == null || parent >= cursor || !rows.containsKey(parent)) {
          scope = 'build-row:$cursor';
          break;
        }
        cursor = parent;
      }
      for (final row in seen) {
        result[row] = scope ?? 'build-row:$id';
      }
    }
    return result;
  }

  Future<Set<int>> archivedBuildIds() async {
    final marks = await memory.projectArchiveScopes();
    if (marks.isEmpty) return {};
    final map = scopes(await memory.projectArchiveHeaders());
    return {
      for (final e in map.entries)
        if (marks.contains(e.value)) e.key,
    };
  }

  Future<List<ArchivedProject>> list() async {
    final marks = await memory.projectArchiveScopes();
    final history = await memory.projectArchiveHeaders();
    final map = scopes(history);
    final labels = <String, (String, int)>{};
    for (final row in history) {
      final scope = map[row.id];
      if (scope == null || !marks.contains(scope)) continue;
      final former = labels[scope];
      labels[scope] = (former?.$1 ?? row.projectName, (former?.$2 ?? 0) + 1);
    }
    return [
      for (final e in labels.entries)
        (scope: e.key, name: e.value.$1, versions: e.value.$2),
    ];
  }

  Future<bool> archive(BuildRecord record) async {
    final scope = scopes(await memory.projectArchiveHeaders())[record.id];
    if (scope == null) return false;
    await memory.setProjectArchiveScope(scope, true);
    return true;
  }

  Future<void> restore(String scope) =>
      memory.setProjectArchiveScope(scope, false);
}
