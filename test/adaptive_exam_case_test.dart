import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/adaptive_exam_drill_screen.dart';
import 'package:net_builder/services/labs/adaptive_exam_case.dart';
import 'package:net_builder/services/labs/practice_exam.dart';

/// Independent oracle reads the printed EN evidence, not the generation seed.
String solve(AdaptiveExamCase c) {
  final t = c.evidence.en, lines = t.split('\n');
  switch (c.skill) {
    case 'ospf':
      int cost(String l) => l
          .split(': ')
          .last
          .split(' + ')
          .map(int.parse)
          .reduce((a, b) => a + b);
      return (cost(lines[1]) < cost(lines[2]) ? lines[1] : lines[2])
          .split(': ')
          .first;
    case 'dhcp':
      final client = RegExp(r'→ (Gi0/\d+) \(').firstMatch(t)![1]!;
      return '$client → ${lines.last.split(': ').last}';
    case 'trunk':
      Set<String> allowed(String l) => l.split(': ').last.split(', ').toSet();
      return 'VLAN ${allowed(lines[1]).intersection(allowed(lines[2])).single}';
    case 'Subnetting':
      final count = int.parse(RegExp(r'exactly (\d+)').firstMatch(t)![1]!);
      for (var hosts = 2; hosts <= 24; hosts++) {
        if ((1 << hosts) - 2 >= count) return '/${32 - hosts}';
      }
      throw StateError('Stem out of range');
    case 'Switching':
      final vlan = RegExp(r'Ingress: .*?VLAN (\d+)').firstMatch(t)![1];
      return lines
          .singleWhere((l) => l.startsWith('VLAN $vlan '))
          .split(' → ')
          .last;
    case 'Routing':
      final host = int.parse(RegExp(r'\.(\d+)\?').firstMatch(c.prompt.en)![1]!);
      final base = int.parse(RegExp(r'\.(\d+)/26').firstMatch(t)![1]!);
      return lines[host >> 6 == base >> 6 ? 3 : 2].split(' → ').last;
    case 'IP Services':
      final m = RegExp(r'TTL (\d+) seconds.*?now (\d+) seconds').firstMatch(t)!;
      return '${int.parse(m[1]!) - int.parse(m[2]!)}';
    case 'Operations':
      final permitted = RegExp(r'only (Gi0/\d+)').firstMatch(t)![1];
      return lines
          .skip(1)
          .map((l) => RegExp(r'^(Gi0/\d+): (\d+) → (\d+)').firstMatch(l)!)
          .singleWhere((m) => m[1] != permitted && m[2] != m[3])[1]!;
    default:
      throw StateError(c.skill);
  }
}

void main() {
  test(
    '2,008 scenario variants have one defensible answer derived from printed evidence',
    () {
      final examStems = PracticeExam.forms
          .expand((f) => f.questions.map((q) => q.prompt))
          .toSet();
      for (final skill in AdaptiveExamCase.supported) {
        for (var n = 0; n < 251; n++) {
          final c = AdaptiveExamCase.generate(skill, n)!;
          expect(c.choices.toSet(), hasLength(c.choices.length));
          expect(c.choices[c.answer], solve(c), reason: '$skill $n');
          expect(c.evidence.ar, isNot(c.evidence.en));
          expect(c.hint.ar, isNotEmpty);
          expect(c.solution.ar, isNotEmpty);
          expect(examStems, isNot(contains(c.prompt.en)));
          expect(
            c.evidence.en,
            isNot(AdaptiveExamCase.generate(skill, n + 1)!.evidence.en),
          );
        }
      }
      expect(AdaptiveExamCase.generate('not in this curriculum', 0), isNull);
    },
  );
  testWidgets(
    'a hint does not reveal the worked answer; next variation clears feedback',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AdaptiveExamDrillScreen(
            skill: 'Routing',
            label: 'Routing',
            seed: 3,
            arabic: false,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('adaptive-solution')), findsNothing);
      await tester.tap(find.text('Show a hint'));
      await tester.pump();
      expect(find.byKey(const ValueKey('adaptive-hint')), findsOneWidget);
      expect(find.byKey(const ValueKey('adaptive-solution')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('adaptive-choice-0')));
      await tester.pump();
      expect(find.byKey(const ValueKey('adaptive-solution')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Try another variation'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Try another variation'));
      await tester.pump();
      expect(find.textContaining('Scenario 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('adaptive-hint')), findsNothing);
      expect(find.byKey(const ValueKey('adaptive-solution')), findsNothing);
    },
  );
}
