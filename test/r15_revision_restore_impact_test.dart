import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/revision_restore_impact_dialog.dart';
import 'package:net_builder/services/offline_project_checks.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/revision_restore_impact.dart';

void main() {
  const selected = NetworkIntent(projectName: 'Lab', notes: ['original']);
  final current = selected.copyWith(
    notes: ['current'],
    nodes: const [NetNode(name: 'CurrentPC', type: 'pc')],
  );
  BuildRecord record(NetworkIntent intent, int id) => BuildRecord(
    id: id,
    projectName: 'Lab',
    projectKey: 'fixture-project',
    intentJson: jsonEncode(intent.toPlannerJson()),
    instruction: 'saved',
    target: 'packet-tracer',
    createdAt: DateTime.utc(2026, 1, id),
  );
  final original = record(selected, 1);
  final latest = record(current, 2);
  final checks = [
    ProjectCheck(
      id: '1',
      source: 'A',
      destination: 'B',
      testedRevision: current.revision,
      status: 'verified',
    ),
    ProjectCheck(
      id: '2',
      source: 'A',
      destination: 'C',
      testedRevision: selected.revision,
      status: 'verified',
    ),
    const ProjectCheck(id: '3', source: 'B', destination: 'C'),
  ];
  final impact = RevisionRestoreImpact.describe(
    original: original,
    latest: latest,
    checks: checks,
    lastModeledRun: OfflineCheckRun(
      revision: current.revision,
      outcomes: const {},
    ),
  );

  test(
    'summary marks exact revision evidence stale without changing history',
    () {
      expect(impact.restoredNotes, 1);
      expect(impact.latestOnlyNotes, 1);
      expect(impact.staleChecks, 1);
      expect(impact.savedChecks, 3);
      expect(impact.modeledRunStale, isTrue);
      expect(checks.first.status, 'verified');
      expect(jsonDecode(original.intentJson)['notes'], ['original']);
      expect(jsonDecode(latest.intentJson)['notes'], ['current']);
    },
  );

  testWidgets('restore impact review is explicit and can be canceled', (
    t,
  ) async {
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await confirmRevisionRestore(
                context,
                original,
                impact,
              ),
              child: const Text('Review'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Review'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Stale results for the restored plan: 1'),
      findsOneWidget,
    );
    expect(find.textContaining('.pkt files are not changed'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(result, false);
    await t.tap(find.text('Review'));
    await t.pumpAndSettle();
    await t.tap(find.text('Restore as new plan'));
    await t.pumpAndSettle();
    expect(result, true);
  });
}
