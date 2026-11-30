import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/widgets/pkt_compatibility_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final trunk = GradedLabCatalog.byId('labs-trunk-repair')!;

  Future<LabFileInspection> starter() => LabSubmissionService.inspectFile(
    path: 'assets/labs/starter-trunk-repair.pkt',
    project: trunk.id,
  );

  Widget host(PktCompatibilityReport report, {VoidCallback? onRepair}) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PktCompatibilityPanel(report: report, onRepair: onRepair),
          ),
        ),
      );

  testWidgets('a readable save shows its version and the runtime boundary', (
    tester,
  ) async {
    late PktCompatibilityReport report;
    await tester.runAsync(() async {
      report = PktCompatibilityReport.fromInspection(
        await starter(),
        lab: trunk,
      );
    });
    await tester.pumpWidget(host(report, onRepair: () {}));
    expect(find.textContaining('9.0.0.0810'), findsWidgets);
    expect(find.textContaining('Runtime evidence'), findsOneWidget);
    expect(
      find.textContaining('Not checked · saved configuration only'),
      findsOneWidget,
    );
    expect(find.textContaining('Create verified repair copy'), findsOneWidget);
    expect(find.textContaining('separate copy'), findsOneWidget);
  });

  testWidgets('a timed exam hides scores, objective rows and repair', (
    tester,
  ) async {
    late PktCompatibilityReport report;
    await tester.runAsync(() async {
      report = PktCompatibilityReport.fromInspection(
        await starter(),
        lab: trunk,
        examActive: true,
      );
    });
    await tester.pumpWidget(host(report, onRepair: () {}));
    expect(
      find.textContaining('locked until the timed exam finishes'),
      findsWidgets,
    );
    expect(find.textContaining('Create verified repair copy'), findsNothing);
    expect(find.textContaining('Objective results'), findsNothing);
    for (final objective in trunk.objectives) {
      expect(find.textContaining(objective.title), findsNothing);
    }
  });

  testWidgets('a partly readable file lists what is missing', (tester) async {
    late PktCompatibilityReport report;
    await tester.runAsync(() async {
      final file = await starter();
      report = PktCompatibilityReport.fromInspection(
        LabFileInspection(file.name, file.bytes, file.evidence, {
          ...file.audit,
          'inventoryComplete': false,
        }),
        lab: trunk,
      );
    });
    await tester.pumpWidget(host(report));
    expect(find.text('Partly readable'), findsOneWidget);
    expect(find.text('Limitations'), findsOneWidget);
  });
}
