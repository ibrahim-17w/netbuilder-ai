import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/break_fix_lab_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/practice_skill_map_screen.dart';
import 'package:net_builder/services/lab_progress_service.dart';
import 'package:net_builder/services/labs/lab_attempt_store.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/practice_exam.dart';
import 'package:net_builder/services/labs/practice_skill_map.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Prefs extends MemoryService {
  final Map<String, String> prefs = {};
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => prefs[key];
  @override
  Future<void> setPref(String key, String value) async {
    prefs[key] = value;
  }
}

final _time = DateTime.utc(2026, 9, 1, 12);
final _question = PracticeExam.forms.first.questions.firstWhere(
  (q) => PracticeSkillMap.forQuestion(q) == PracticeSkill.addressing,
);
int get _wrong => (_question.answer + 1) % _question.choices.length;
PracticeSkillScore _score(PracticeSkillReport report, PracticeSkill skill) =>
    report.scores.singleWhere((s) => s.skill == skill);

LabObjective _objective(String id, LabRequirementType kind) => LabObjective(
  id: id,
  points: 25,
  type: kind,
  title: id,
  titleAr: id,
  expected: id,
  expectedAr: id,
  lookHere: id,
  lookHereAr: id,
);

LabGrade _grade(String labId, int version, DateTime time) => LabGrade(
  labId: labId,
  labTitle: 'Example classroom rubric',
  labTitleAr: 'تمرين',
  rubricVersion: version,
  fileHash: 'invented-fixture',
  fileName: 'fixture.pkt',
  gradedAt: time.toIso8601String(),
  results: [
    LabObjectiveResult(
      objective: _objective('vlan', LabRequirementType.accessVlan),
      status: LabObjectiveStatus.passed,
      observed: 'observable',
      observedAr: '',
    ),
    LabObjectiveResult(
      objective: _objective('trunk', LabRequirementType.trunkCarries),
      status: LabObjectiveStatus.failed,
      observed: 'observable',
      observedAr: '',
    ),
    LabObjectiveResult(
      objective: _objective('ospf', LabRequirementType.ospfProcesses),
      status: LabObjectiveStatus.notChecked,
      observed: 'no data',
      observedAr: '',
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test(
    'not assessed is distinct from an assessed zero and unfinished work',
    () {
      final ongoing = PracticeExamAttempt.start(
        _time,
      ).answer(_question, _wrong, _time);
      final early = PracticeSkillMap.aggregate(exams: [ongoing]);
      expect(_score(early, PracticeSkill.addressing).accuracy, isNull);
      final report = PracticeSkillMap.aggregate(exams: [ongoing.finish(_time)]);
      final addressed = _score(report, PracticeSkill.addressing);
      expect(addressed.assessed, 1);
      expect(addressed.passed, 0);
      expect(addressed.accuracy, 0);
      expect(addressed.notChecked, greaterThan(0));
      expect(_score(report, PracticeSkill.bgp).accuracy, isNull);
      expect(report.recommended?.skill, PracticeSkill.addressing);
    },
  );

  test(
    'latest completed answer replaces the older result without inflation',
    () {
      final old = PracticeExamAttempt.start(
        _time,
      ).answer(_question, _wrong, _time).finish(_time);
      final late = _time.add(const Duration(days: 1));
      final newAnswer = PracticeExamAttempt.start(
        late,
      ).answer(_question, _question.answer, late).finish(late);
      final laterBlank = PracticeExamAttempt.start(
        late.add(const Duration(days: 1)),
      ).finish(late.add(const Duration(days: 1)));
      final s = _score(
        PracticeSkillMap.aggregate(exams: [old, newAnswer, laterBlank]),
        PracticeSkill.addressing,
      );
      expect(s.assessed, 1);
      expect(s.passed, 1);
    },
  );

  test(
    'actual SQLite histories combine independently and duplicate file grades count once',
    () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await MemoryService.createSchema(db);
      final memory = MemoryService(injected: db);
      final catalog = PracticeExam.forms.first;
      final lab = catalog.labs.first;
      final grade = _grade(lab.id, lab.rubricVersion, _time);
      final exam = PracticeExamAttempt.start(
        _time,
      ).answer(_question, _wrong, _time).submit(grade, _time).finish(_time);
      await PracticeExamStore(memory).save(exam);
      await LabAttemptStore(memory).record(lab: lab, grade: grade);
      await LabProgressService(
        memory,
      ).record(labId: 'breakfix:bf-dhcp-relay', passed: 1, total: 1);
      await memory.setPref(
        'lab-progress:breakfix:bf-bgp-active',
        '{"passed":1,"total":1}',
      );
      final report = await PracticeSkillMap.load(MemoryService(injected: db));
      expect(
        _score(report, PracticeSkill.vlan).from(SkillSource.gradedFile),
        1,
      );
      expect(_score(report, PracticeSkill.vlan).passed, 1);
      expect(_score(report, PracticeSkill.trunk).assessed, 1);
      expect(_score(report, PracticeSkill.trunk).passed, 0);
      expect(_score(report, PracticeSkill.ospf).accuracy, isNull);
      expect(
        _score(report, PracticeSkill.dhcp).from(SkillSource.interactiveRepair),
        1,
      );
      expect(_score(report, PracticeSkill.bgp).assessed, 0);
      expect((await PracticeExamStore(memory).history()).single.id, exam.id);
    },
  );

  testWidgets(
    'Practice screen opens the skill map and a relevant existing lesson',
    (tester) async {
      final memory = _Prefs();
      addTearDown(memory.dispose);
      tester.view.physicalSize = const Size(850, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await PracticeExamStore(memory).save(
        PracticeExamAttempt.start(
          _time,
        ).answer(_question, _wrong, _time).finish(_time),
      );
      final before = Map<String, String>.of(memory.prefs);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: MaterialApp(
            home: Scaffold(body: LabsScreen(onUseBrief: (_, __) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final prediction = find.text('Predict before reveal');
      await tester.ensureVisible(prediction);
      await tester.tap(prediction);
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsWidgets);
      expect(find.text('Reveal answer'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final entry = find.text('Practice skill map');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(PracticeSkillMapScreen), findsOneWidget);
      expect(find.textContaining('0% · 0 of 1'), findsOneWidget);
      expect(find.text('Not assessed'), findsWidgets);
      expect(memory.prefs, before);
      await tester.tap(find.byKey(const ValueKey('skills-next-lesson')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BreakFixLabScreen>(find.byType(BreakFixLabScreen))
            .scenario
            .id,
        'bf-gateway-mask',
      );
    },
  );

  testWidgets('compact Arabic map retains explicit unassessed status', (
    tester,
  ) async {
    final memory = _Prefs();
    addTearDown(memory.dispose);
    await tester.binding.setSurfaceSize(const Size(330, 570));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: const MaterialApp(home: PracticeSkillMapScreen(arabic: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('خريطة المهارات'), findsOneWidget);
    expect(find.text('لم تُقيّم'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
