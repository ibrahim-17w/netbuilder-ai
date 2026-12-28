import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/department_canvas_screen.dart';
import 'package:net_builder/screens/lab_review_screen.dart';
import 'package:net_builder/services/labs/lab_review_kit.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/saved_lab_case.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:net_builder/widgets/export_confidence_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'pre-export checklist distinguishes untested runtime, warnings, and separate keep/continue actions',
    (tester) async {
      bool? decision;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                child: const Text('Open'),
                onPressed: () async {
                  decision = await showExportConfidenceDialog(
                    ctx,
                    arabic: false,
                    isBound: false,
                    verified: false,
                    reviewFindings: ['Overlap needs review'],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not tested here'), findsOneWidget);
      expect(find.textContaining('Overlap needs review'), findsOneWidget);
      await tester.tap(find.text('Keep local'));
      await tester.pumpAndSettle();
      expect(decision, isFalse);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue to export'));
      await tester.pumpAndSettle();
      expect(decision, isTrue);
    },
  );
  const pair = LabPairIntent('Private-host', 'Secret-address', allow: false);
  test(
    'directional expectations are saved only on their original baseline',
    () async {
      final a = 'a' * 64, b = 'b' * 64;
      expect(await LabReviewKit.save('', [pair]), isFalse);
      expect(await LabReviewKit.load(''), isEmpty);
      await LabReviewKit.save(a, [pair]);
      expect((await LabReviewKit.load(a)).single.json, pair.json);
      expect(await LabReviewKit.load(b), isEmpty);
      await LabReviewKit.save(a, []);
      expect(await LabReviewKit.load(a), isEmpty);
    },
  );
  test('missing or duplicate endpoints never count as correctly isolated', () {
    expect(LabReviewKit.evaluate({}, pair), LabPairOutcome.unknown);
    expect(
      LabReviewKit.evaluate({
        'devices': [
          {'name': pair.from},
          {'name': pair.from},
          {'name': pair.to},
        ],
      }, pair),
      LabPairOutcome.unknown,
    );
  });
  test('redacted handoff never emits untrusted input or asserts runtime', () {
    final output = LabReviewKit.handoff(
      hash: 'private-path',
      devices: 2,
      links: 1,
      pairs: [pair],
      outcomes: [],
      arabic: false,
    );
    for (final secret in [pair.from, pair.to, 'private-path']) {
      expect(output, isNot(contains(secret)));
    }
    expect(output, contains('E1 -> E2: expected isolated / not established'));
    expect(output, contains('Runtime: not checked'));
  });
  LabFileInspection sample(String ip, String digest) {
    final audit = <String, dynamic>{
      'artifactHash': digest,
      'devices': [
        {
          'name': 'PC1',
          'type': 'pc',
          'ports': [
            {'name': 'eth0', 'ip': ip},
          ],
        },
      ],
      'links': [],
    };
    return LabFileInspection(
      'private.pkt',
      Uint8List(0),
      LabEvidence.fromAudit(audit),
      audit,
    );
  }

  test('host IP change appears even with identical router CLI', () {
    expect(
      LabCaseComparison.between(
        sample('10.0.0.1', 'a'),
        sample('10.0.0.2', 'b'),
      ).changes.any((e) => e.device == 'PC1' && e.port == 'eth0'),
      isTrue,
    );
  });
  testWidgets('loaded revision opens named changes and redacted handoff', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LabReviewScreen(
          original: sample('10.0.0.1', 'a'),
          revised: sample('10.0.0.2', 'b'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revision comparison'), findsOneWidget);
    await tester.tap(find.text('Named changes'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('saved port addressing changed'),
      findsOneWidget,
    );
    expect(find.text('Save redacted handoff'), findsOneWidget);
  });
  testWidgets(
    'department groups are initially collapsed and filtering never alters plan',
    (tester) async {
      const plan = NetworkIntent(
        projectName: 'campus',
        nodes: [
          NetNode(name: 'First', type: 'pc', siteId: 'west'),
          NetNode(name: 'Second', type: 'pc', siteId: 'east'),
          NetNode(name: 'Other', type: 'pc'),
        ],
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: DepartmentCanvasScreen(plan: plan, arabic: false),
        ),
      );
      expect(find.text('Unassigned'), findsOneWidget);
      expect(find.byType(TopologyCanvas), findsNothing);
      await tester.tap(find.text('west'));
      await tester.pump();
      expect(
        tester
            .widget<TopologyCanvas>(find.byType(TopologyCanvas))
            .intent
            .nodes
            .map((n) => n.name),
        ['First'],
      );
      expect(plan.nodes.length, 3);
      await tester.tap(find.byTooltip('Collapse groups'));
      await tester.pump();
      expect(find.byType(TopologyCanvas), findsNothing);
    },
  );
}
