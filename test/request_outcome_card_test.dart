import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/request_coverage.dart';
import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/widgets/request_outcome_card.dart';

RequestOutcome _outcome(RequirementOrigin origin) => RequestOutcome(
  interpretation: RequestInterpretation(
    turnId: 'turn-1',
    conversationId: 'c1',
    projectId: 'P1',
    basePlanRevision: 'rev-1',
    mode: RequestMode.create,
    requirements: [
      Requirement(
        id: 'req-1',
        subject: 'pc',
        property: 'device_count',
        value: 10,
        scope: RequirementScope.project('P1'),
        origin: origin,
        sourceSpans: [
          SourceSpan(messageId: 'turn-1', start: 0, end: 5, excerpt: '10 pc'),
        ],
      ),
    ],
  ),
  coverage: CoverageReport(
    requirements: [
      RequirementCoverage(
        requirementId: 'req-1',
        planning: PlanningStatus.satisfied,
      ),
    ],
  ),
  disposition: RequestDisposition.commit,
);

Future<void> _pump(WidgetTester tester, RequestOutcome outcome) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RequestOutcomeCard(outcome: outcome),
          ),
        ),
      ),
    );

void main() {
  testWidgets('a defaulted requirement is shown as an assumption', (
    tester,
  ) async {
    await _pump(tester, _outcome(RequirementOrigin.derivedDefault));
    expect(find.text('Assumed:'), findsOneWidget);
    expect(find.textContaining('assumed default'), findsWidgets);
  });

  testWidgets('an explicit requirement is not called an assumption', (
    tester,
  ) async {
    await _pump(tester, _outcome(RequirementOrigin.currentExplicit));
    expect(find.text('Assumed:'), findsNothing);
    expect(find.textContaining('your request'), findsWidgets);
  });
}
