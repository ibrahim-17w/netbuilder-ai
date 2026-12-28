import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:net_builder/services/department_service_matrix.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/offline_project_checks.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:provider/provider.dart';

import 'support/widget_export_consent.dart';

class _Prefs extends MemoryService {
  final values = <String, String>{};
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => values[key];
  @override
  Future<void> setPref(String k, String v) async {
    values[k] = v;
  }
}

final sample = NetworkIntent.fromJson({
  'projectName': 'Department Plan',
  'nodes': [
    {'name': 'P1', 'type': 'pc', 'siteId': 'Admissions'},
    {'name': 'P2', 'type': 'pc'},
    {
      'name': 'Campus Server',
      'type': 'server',
      'services': ['dhcp', 'dns', 'http'],
      'serviceRules': {
        'http': {'on': false},
      },
    },
  ],
  'links': [
    {
      'a': 'P1',
      'aIf': 'Ethernet0',
      'b': 'Campus Server',
      'bIf': 'Ethernet0',
      'exactPorts': true,
    },
  ],
  'addressing': [
    {'node': 'P1', 'iface': 'Ethernet0', 'ipCidr': '192.0.2.1/24'},
    {'node': 'Campus Server', 'iface': 'Ethernet0', 'ipCidr': '192.0.2.2/24'},
  ],
});

void main() {
  test(
    'matrix uses explicit ownership, includes unassigned and bounds path evaluation',
    () {
      final report = DepartmentServiceMatrix.inspect(sample, 'Campus Server');
      expect(report.first.site, 'Admissions');
      expect(report.last.site, isNull);
      expect(report.first.matches, 1);
      expect(report.last.matches, 0);
      final larger = sample.copyWith(
        nodes: [
          ...sample.nodes,
          for (var i = 0; i < 45; i++)
            NetNode(name: 'O$i', type: 'pc', siteId: 'Later'),
        ],
      );
      final bounded = DepartmentServiceMatrix.inspect(larger, 'Campus Server');
      expect(bounded.fold<int>(0, (n, row) => n + row.omitted), 7);
      expect(DepartmentServiceMatrix.inspect(sample, 'missing'), isEmpty);
    },
  );

  test(
    'teacher rubric uses exact current revision and preserves typed unknown',
    () {
      final row = ProjectChecks.create(sample, 'P1', 'Campus Server');
      final model = reviewLocalRubric(sample, [
        row,
        const ProjectCheck(
          id: 'new',
          source: 'P1',
          destination: '??',
          kind: 'future-kind',
        ),
      ]);
      expect(model.revision, sample.revision);
      expect(model.rows.first.outcome, ModeledCheckOutcome.matches);
      expect(model.rows.last.outcome, ModeledCheckOutcome.notEvaluated);
      final detached = sample.copyWith(links: []);
      expect(
        reviewLocalRubric(detached, [row]).revision,
        isNot(model.revision),
      );
      expect(
        reviewLocalRubric(detached, [row]).rows.first.outcome,
        ModeledCheckOutcome.differs,
      );
    },
  );

  testWidgets(
    'Project Checks opens separate read-only matrix and exact rubric',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 850)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final mem = _Prefs();
      final check = ProjectChecks.create(sample, 'P1', 'Campus Server');
      await ProjectChecks(mem, 'department-fixture').save([check]);
      final before = Map.of(mem.values);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: mem,
          child: MaterialApp(
            home: ProjectChecksScreen(
              record: BuildRecord(
                projectName: sample.projectName,
                instruction: '',
                intentJson: jsonEncode(sample.toPlannerJson()),
                target: 'packet-tracer',
                createdAt: DateTime.now(),
                projectKey: 'department-fixture',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final matrix = find.widgetWithText(
        OutlinedButton,
        'Department service matrix',
      );
      await centerAndTap(tester, matrix);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Server to review',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Campus Server').last);
      await tester.pumpAndSettle();
      expect(find.text('Admissions'), findsOneWidget);
      expect(find.text('Unassigned department'), findsOneWidget);
      expect(find.text('HTTP: explicitly disabled'), findsOneWidget);
      expect(find.textContaining('Runtime unverified'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final rubric = find.text('Teacher rubric');
      await tester.ensureVisible(rubric);
      await tester.tap(rubric);
      await tester.pumpAndSettle();
      expect(
        find.text('Evaluated saved revision ${sample.revision}'),
        findsOneWidget,
      );
      expect(find.text('Matches saved expectation'), findsOneWidget);
      expect(mem.values, before);
      expect(tester.takeException(), isNull);
    },
  );
}
