import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/practice_exam.dart';

final _start = DateTime.utc(2026, 12, 28, 16);
final _hash = List.filled(64, 'a').join();

LabGrade _grade(GradedLab lab, {bool leaveOneUnverified = false}) => LabGrade(
  labId: lab.id,
  labTitle: lab.title,
  labTitleAr: lab.titleAr,
  rubricVersion: lab.rubricVersion,
  fileHash: _hash,
  fileName: 'graded-lab.pkt',
  gradedAt: _start.toIso8601String(),
  results: [
    for (final (i, objective) in lab.objectives.indexed)
      LabObjectiveResult(
        objective: objective,
        status: leaveOneUnverified && i == 0
            ? LabObjectiveStatus.notChecked
            : LabObjectiveStatus.passed,
        observed: 'Mock saved-file evidence for the model test.',
        observedAr: 'دليل افتراضي لاختبار منطق التقييم.',
      ),
  ],
);

PracticeExamAttempt _answer(PracticeExamForm form, int count) {
  var attempt = PracticeExamAttempt.start(_start, form: form);
  for (final question in form.questions.take(count)) {
    attempt = attempt.answer(question, question.answer, _start);
  }
  return attempt;
}

void main() {
  test(
    'field feedback prioritizes a wrong decision and excludes the exam banks from drills',
    () {
      final form = PracticeExam.byId(PracticeExam.fieldRetakeId)!;
      final question = form.questions.firstWhere(
        (q) => q.id == 'b-ospf-two-paths',
      );
      final untouched = PracticeExamAttempt.start(_start, form: form);
      expect(PracticeExam.fieldPracticeDecision(untouched), isNull);
      final attempt = untouched.answer(
        question,
        (question.answer + 1) % 4,
        _start,
      );
      final finished = attempt.finish(_start.add(const Duration(minutes: 2)));
      expect(PracticeExam.fieldPracticeDecision(finished)?.id, question.id);
      final drill = PracticeExam.drillSkill(
        finished,
        PracticeExam.studySkill(question),
        limit: 3,
      );
      expect(drill, isNotEmpty);
      final examIds = PracticeExam.forms
          .where((f) => f.isField)
          .expand((f) => f.questions.map((q) => q.id))
          .toSet();
      expect(drill.any((q) => examIds.contains(q.id)), isFalse);
      expect(drill.length, lessThanOrEqualTo(3));
      expect(
        PracticeExam.drillSkill(attempt, PracticeExam.studySkill(question)),
        isEmpty,
      );
    },
  );

  test(
    'retake changes ten cases and both labs, preserving domain counts and timing',
    () {
      final a = PracticeExam.byId(PracticeExam.fieldId)!;
      final b = PracticeExam.alternateFieldForm(a.id)!;
      expect(PracticeExam.alternateFieldForm(b.id), same(a));
      expect(PracticeExam.alternateFieldForm(PracticeExam.version), isNull);
      Map<String, int> topics(PracticeExamForm form) {
        final counts = <String, int>{};
        for (final q in form.questions) {
          counts.update(q.topic, (value) => value + 1, ifAbsent: () => 1);
        }
        return counts;
      }

      expect(topics(b), topics(a));
      expect(b.questions.map((q) => q.id).toSet(), hasLength(20));
      final prior = a.questions.map((q) => q.id).toSet();
      final newCases = b.questions.where((q) => !prior.contains(q.id)).toList();
      expect(newCases, hasLength(10));
      expect(b.duration, a.duration);
      expect(b.minimumCorrect, 16);
      final aIds = a.labs.map((lab) => lab.id).toSet();
      expect(b.labs.map((lab) => lab.id), [
        'labs-blind-booth-riverside',
        'labs-lacp-repair',
      ]);
      expect(b.labs.any((lab) => aIds.contains(lab.id)), isFalse);
      final legacy = PracticeExam.byId(PracticeExam.fieldLegacyRetakeId)!;
      expect(legacy.labs.map((lab) => lab.id), a.labs.map((lab) => lab.id));
      expect(
        PracticeExamAttempt.fromJson(
          PracticeExamAttempt.start(_start, form: legacy).toJson(),
        ).form,
        same(legacy),
      );
      for (final q in newCases) {
        expect(q.choices.toSet(), hasLength(4), reason: q.id);
        expect(q.choicesAr.toSet(), hasLength(4), reason: q.id);
        expect(q.answer, inInclusiveRange(0, 3));
        expect(q.evidenceAr, contains(RegExp(r'[\u0600-\u06ff]')));
        expect(q.explanationAr, contains(RegExp(r'[\u0600-\u06ff]')));
        expect(Uri.tryParse(q.referenceUrl)?.scheme, 'https');
      }
    },
  );

  test('saved original and retake answers still belong to their own forms', () {
    final a = PracticeExam.byId(PracticeExam.fieldId)!;
    final b = PracticeExam.byId(PracticeExam.fieldRetakeId)!;
    final newCase = b.questions.firstWhere(
      (question) => question.id.startsWith('b-'),
    );
    final original = _answer(a, 16);
    final retake = _answer(b, 16);
    final restoredA = PracticeExamAttempt.fromJson(original.toJson());
    final restoredB = PracticeExamAttempt.fromJson(retake.toJson());
    expect(restoredA.form.id, a.id);
    expect(restoredB.form.id, b.id);
    expect(restoredA.correct, 16);
    expect(restoredB.correct, 16);
    expect(restoredA.answer(newCase, newCase.answer, _start), same(restoredA));
    expect(restoredB.answers, retake.answers);

    final completedAt = _start.add(const Duration(minutes: 61));
    var submitted = restoredB;
    for (final lab in b.labs) {
      submitted = submitted.submit(_grade(lab), completedAt);
    }
    expect(submitted.finish(completedAt).practicePass, isTrue);
  });

  test(
    'field assessment bank has complete bilingual cases with four unique answers',
    () {
      final form = PracticeExam.byId(PracticeExam.fieldId)!;
      expect(form.questions.length, 20);
      expect(form.minimumCorrect, 16);
      expect(form.duration, const Duration(minutes: 65));
      expect(form.labs.map((lab) => lab.id), contains(PracticeExam.fieldLabId));
      expect(form.questions.map((q) => q.id).toSet().length, 20);
      expect(form.questions.map((q) => q.topic).toSet(), {
        'Subnetting',
        'Switching',
        'Routing',
        'IP Services',
        'Operations',
      });
      for (final q in form.questions) {
        expect(q.choices.toSet().length, 4, reason: q.id);
        expect(q.choicesAr.toSet().length, 4, reason: q.id);
        expect(q.answer, inInclusiveRange(0, 3));
        expect(q.evidence.trim(), isNotEmpty);
        expect(q.evidenceAr.trim(), isNotEmpty);
        expect(q.explanation.trim(), isNotEmpty);
        expect(q.explanationAr.trim(), isNotEmpty);
        expect(Uri.tryParse(q.referenceUrl)?.scheme, 'https');
      }
    },
  );

  test('16 alone is not a pass and a lab with unchecked work cannot count', () {
    final form = PracticeExam.byId(PracticeExam.fieldId)!;
    final last = _start.add(const Duration(minutes: 50));
    final written = _answer(form, 16);
    expect(written.practicePass, isNull);
    expect(written.finish(last).practicePass, isFalse);
    var pending = written.submit(_grade(form.labs.first), last);
    pending = pending.submit(
      _grade(form.labs.last, leaveOneUnverified: true),
      last,
    );
    expect(pending.fullyPassedLabs, 1);
    expect(pending.finish(last).practicePass, isFalse);
  });

  test(
    'exact threshold and both complete files pass and survive serialization',
    () {
      final form = PracticeExam.byId(PracticeExam.fieldId)!;
      final last = _start.add(const Duration(minutes: 59));
      var pass = _answer(form, 16);
      var fail = _answer(form, 15);
      for (final lab in form.labs) {
        pass = pass.submit(_grade(lab), last);
        fail = fail.submit(_grade(lab), last);
      }
      final submitted = pass.finish(last);
      expect(submitted.practicePass, isTrue);
      expect(fail.finish(last).practicePass, isFalse);
      final restored = PracticeExamAttempt.fromJson(
        jsonDecode(jsonEncode(submitted.toJson())) as Map<String, dynamic>,
      );
      expect(restored.practicePass, isTrue);
      expect(
        restored.displayedChoices(form.questions.first).toList(),
        submitted.displayedChoices(form.questions.first).toList(),
      );
      expect(restored.displayedChoices(form.questions.first).toSet(), {
        0,
        1,
        2,
        3,
      });
      expect(restored.answer(form.questions.first, 0, last), same(restored));
    },
  );

  test(
    'the cutoff refuses late lab submissions and legacy forms keep legacy reporting',
    () {
      final form = PracticeExam.byId(PracticeExam.fieldId)!;
      final attempt = _answer(form, 20);
      expect(
        attempt.submit(_grade(form.labs.first), attempt.deadline),
        same(attempt),
      );
      expect(attempt.finish(attempt.deadline).practicePass, isFalse);
      final old = PracticeExamAttempt.start(_start).finish(_start);
      expect(old.practicePass, isNull);
    },
  );
}
