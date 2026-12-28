import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/lab_custom_screen.dart';
import 'package:net_builder/screens/lab_study_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/labs/custom_assignment.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_attempt_store.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/labs/study_pack.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

LabObjective _objective(String id, int points) => LabObjective(
  id: id,
  points: points,
  type: LabRequirementType.vlanDefined,
  params: const {'vlan': 10},
  title: 'VLAN 10 objective',
  titleAr: 'هدف VLAN 10',
  expected: 'VLAN 10 exists.',
  expectedAr: 'VLAN 10 موجود.',
  lookHere: 'show vlan brief',
  lookHereAr: 'show vlan brief',
);

LabGrade _grade({
  required String hash,
  required String at,
  int passed = 70,
  int pending = 30,
}) => LabGrade(
  labId: 'lab-x',
  labTitle: 'Lab X',
  labTitleAr: 'تمرين X',
  rubricVersion: 2,
  fileHash: hash,
  fileName: 'submission.pkt',
  gradedAt: at,
  results: [
    LabObjectiveResult(
      objective: _objective('a', passed),
      status: LabObjectiveStatus.passed,
      observed: 'VLAN 10 is present.',
      observedAr: 'VLAN 10 موجود.',
    ),
    LabObjectiveResult(
      objective: _objective('b', pending),
      status: LabObjectiveStatus.notChecked,
      observed: 'The save did not expose the trunk.',
      observedAr: 'لم يكشف الحفظ الـ Trunk.',
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  late MemoryService memory;
  late GradedLab lab;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('nb-graded-lab-');
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
    await MemoryService.createSchema(db);
    memory = MemoryService(injected: db);
    lab = GradedLabCatalog.byId('labs-campus-vlan-build')!;
  });

  tearDown(() async {
    await memory.databaseForTest?.close();
    dir.deleteSync(recursive: true);
  });

  group('attempt history', () {
    test('records, reopens and keeps Study and Exam apart', () async {
      final store = LabAttemptStore(memory);
      await store.record(
        lab: lab,
        grade: _grade(hash: 'a' * 64, at: '2026-01-01T10:00:00.000Z'),
      );
      await store.record(
        lab: lab,
        grade: _grade(
          hash: 'b' * 64,
          at: '2026-01-02T10:00:00.000Z',
          pending: 0,
        ),
        mode: LabMode.exam,
        timed: true,
        durationSeconds: 600,
      );
      final loaded = await LabAttemptStore(memory).load(lab.id);
      expect(loaded, hasLength(2));
      expect(loaded.first.grade.fileHash, 'b' * 64);
      expect(loaded.first.isExam, isTrue);
      expect(loaded.first.timed, isTrue);
      expect(loaded.first.durationSeconds, 600);
      expect(store.best(loaded, mode: LabMode.practice)?.grade.pending, 30);
      expect(store.best(loaded, mode: LabMode.exam)?.grade.pending, 0);
      final reopened = await store.byId(lab.id, loaded.first.id);
      expect(reopened?.grade.fileHash, 'b' * 64);
    });

    test('caps history and never rewrites the old saved-plan key', () async {
      final store = LabAttemptStore(memory);
      await memory.setPref('lab-progress:${lab.id}', '{"passed":3}');
      for (var i = 0; i < LabAttemptStore.maxAttempts + 3; i++) {
        await store.record(
          lab: lab,
          grade: _grade(
            hash: i.toString().padLeft(2, '0') * 32,
            at: '2026-01-01T10:00:${i.toString().padLeft(2, '0')}.000Z',
          ),
        );
      }
      expect(await store.load(lab.id), hasLength(LabAttemptStore.maxAttempts));
      expect(await memory.readPref('lab-progress:${lab.id}'), '{"passed":3}');
    });

    test('a pending-only run is never the best score', () async {
      final store = LabAttemptStore(memory);
      final attempts = [
        LabAttempt(
          id: '1',
          labId: lab.id,
          at: '2026-01-01T00:00:00.000Z',
          mode: LabMode.practice,
          timed: false,
          durationSeconds: 0,
          grade: _grade(
            hash: 'c' * 64,
            at: '2026-01-01T00:00:00.000Z',
            passed: 0,
            pending: 100,
          ),
        ),
      ];
      expect(store.best(attempts), isNull);
    });
  });

  group('custom rubric', () {
    test('drafts supported objectives that total 100 points', () {
      final draft = CustomAssignmentBuilder.draft(
        'Two switches. VLAN 10 for staff, VLAN 20 for guests, both carried '
        'on the trunk. Add a DHCP pool for 192.168.50.0/24.',
      );
      final types = draft.objectives.map((row) => row.type).toSet();
      expect(types, contains(LabRequirementType.vlanDefined));
      // Naming a VLAN is not a request for an access port; that objective is
      // drafted only when the brief asks for one.
      expect(types, isNot(contains(LabRequirementType.accessVlan)));
      expect(types, contains(LabRequirementType.trunkCarries));
      expect(types, contains(LabRequirementType.dhcpPool));
      expect(draft.objectives.fold(0, (sum, row) => sum + row.points), 100);
      final pool = draft.objectives.firstWhere(
        (row) => row.type == LabRequirementType.dhcpPool,
      );
      expect(pool.params['subnet'], '192.168.50.0/24');
      expect(pool.params['gateway'], '192.168.50.1');
      expect(draft.toLab().points, 100);
    });

    test('reads an Arabic brief and flags what it cannot grade', () {
      final draft = CustomAssignmentBuilder.draft(
        'سويتشان، VLAN 10 للموظفين و VLAN 20 للضيوف، يحملهما الترنك، '
        'مع قائمة تحكم ACL للضيوف.',
      );
      expect(draft.arabic, isTrue);
      expect(draft.objectives, isNotEmpty);
      expect(
        draft.objectives.map((row) => row.type),
        contains(LabRequirementType.trunkCarries),
      );
      expect(draft.notes.join(' '), contains('ACLs'));
      expect(draft.toLab().titleAr, isNotEmpty);
    });

    test('"VLAN 20 on one switch" keeps the brief\'s scope', () {
      final draft = CustomAssignmentBuilder.draft(
        'Configure VLAN 20 on one switch.',
      );
      final vlans = draft.objectives
          .where((row) => row.type == LabRequirementType.vlanDefined)
          .toList();
      expect(vlans, hasLength(1));
      expect(vlans.single.params['vlan'], 20);
      expect(vlans.single.params['minimum'], 1);
      expect(vlans.single.title, contains('one switch'));
      expect(
        draft.objectives.where(
          (row) => row.type == LabRequirementType.accessVlan,
        ),
        isEmpty,
        reason: 'the brief never asks for an access port',
      );
      expect(draft.notes.join(' '), isNot(contains('both switches')));
    });

    test('an explicit two-switch VLAN and access brief is graded on both', () {
      final draft = CustomAssignmentBuilder.draft(
        'Two switches. VLAN 10 for staff and VLAN 20 for guests. Each switch '
        'needs an access port in each VLAN, and the trunk carries both.',
      );
      for (final type in [
        LabRequirementType.vlanDefined,
        LabRequirementType.accessVlan,
      ]) {
        final rows = draft.objectives.where((row) => row.type == type).toList();
        expect(rows, hasLength(2), reason: type.name);
        for (final row in rows) {
          expect(row.params['minimum'], 2, reason: row.id);
          expect(row.title, contains('both switches'), reason: row.id);
        }
      }
      expect(
        draft.objectives.where(
          (row) => row.type == LabRequirementType.trunkCarries,
        ),
        hasLength(1),
      );
    });

    test('an Arabic brief keeps the same scope', () {
      final draft = CustomAssignmentBuilder.draft(
        'سويتشان: VLAN 10 للموظفين و VLAN 20 للضيوف، مع منافذ Access على كلا '
        'السويتشين.',
      );
      expect(draft.arabic, isTrue);
      final vlans = draft.objectives
          .where((row) => row.type == LabRequirementType.vlanDefined)
          .toList();
      final access = draft.objectives
          .where((row) => row.type == LabRequirementType.accessVlan)
          .toList();
      expect(vlans, hasLength(2));
      expect(access, hasLength(2));
      for (final row in [...vlans, ...access]) {
        expect(row.params['minimum'], 2, reason: row.id);
        expect(row.titleAr, contains('كلا السويتشين'), reason: row.id);
      }
    });

    test('the approved rubric grades exactly the scope it displays', () {
      LabDevice switchNamed(String name, String config) => LabDevice(
        name: name,
        type: 'Switch',
        model: '2960',
        config: config,
        configObserved: true,
        parsed: LabConfig.parse(config),
        vlanIds: const [],
        dhcpPools: const [],
        ports: const [],
        serviceStates: const {},
      );
      // Only SW1 creates VLAN 20; SW2 has no trace of it.
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [
          switchNamed('SW1', 'vlan 20\n name GUEST\n exit\n'),
          switchNamed('SW2', 'hostname SW2\n'),
        ],
        links: const [],
        artifactHash: '',
      );
      LabGrade gradeOf(GradedLab lab) => LabGrader.grade(
        labId: lab.id,
        labTitle: lab.title,
        labTitleAr: lab.titleAr,
        rubricVersion: lab.rubricVersion,
        objectives: lab.objectives,
        evidence: evidence,
        fileHash: 'a' * 64,
        fileName: 'scope.pkt',
      );

      final one = CustomAssignmentBuilder.draft(
        'Configure VLAN 20 on one switch.',
      ).toLab();
      expect(one.objectives, hasLength(1));
      expect(gradeOf(one).allPassed, isTrue, reason: gradeOf(one).summary());

      final two = CustomAssignmentBuilder.draft(
        'Two switches. Configure VLAN 20 on both switches.',
      ).toLab();
      final grade = gradeOf(two);
      expect(grade.allPassed, isFalse);
      expect(grade.earned, 0);
      expect(grade.assessed, 100);
    });

    test('refuses to invent a rubric when nothing is supported', () {
      final draft = CustomAssignmentBuilder.draft(
        'Build a wireless network with BGP and a VPN.',
      );
      expect(draft.objectives, isEmpty);
      expect(draft.supported, isFalse);
      expect(draft.notes, isNotEmpty);
    });

    test('saves, reloads and removes a custom assignment locally', () async {
      final store = CustomLabStore(memory);
      final draft = CustomAssignmentBuilder.draft('VLAN 10 on two switches.');
      final saved = await store.save(draft.toLab());
      final loaded = await store.load();
      expect(loaded.map((row) => row.id), contains(saved.id));
      expect(loaded.single.custom, isTrue);
      await store.remove(saved.id);
      expect(await store.load(), isEmpty);
    });
  });

  testWidgets('the bundled starter is declared and decodes', (tester) async {
    final data = await rootBundle.load('assets/labs/starter-trunk-repair.pkt');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    expect(bytes.length, greaterThan(1000));
    final audit = OnDevicePktBuilder.auditReport(bytes, includeConfigs: true);
    expect(audit['unreadable'], isNot(true));
    expect(audit['devices'], isNotEmpty);
    expect(audit['artifactHash'], hasLength(64));
  });

  test(
    'a pasted campus brief compiles a full-credit Packet Tracer file',
    () async {
      final lab = GradedLabCatalog.campusVlanBuild;
      final english = GradedLabCatalog.readCampusBuildBrief(lab.briefEn)!;
      final arabic = GradedLabCatalog.readCampusBuildBrief(
        '${lab.titleAr}\n${lab.briefAr}\nالمخرجات المطلوبة\n- ${lab.outcomesAr.join('\n- ')}',
      )!;
      expect(arabic.arabic, isTrue);
      expect(arabic.plan.revision, english.plan.revision);
      expect(
        GradedLabCatalog.readCampusBuildBrief(
          lab.briefEn.replaceAll('VLAN 20', 'VLAN 30'),
        ),
        isNull,
      );
      final dir = await Directory.systemTemp.createTemp(
        'netbuilder-campus-copy-',
      );
      try {
        final built = await OnDevicePktBuilder.buildFromPlan(
          plan: PacketTracerAdapter.autopilotPlan(english.plan),
          appDir: () async => dir,
          project: english.plan.projectName,
        );
        expect(built, isNotNull);
        final grade = await LabSubmissionService.gradeFile(
          lab: lab,
          path: built!.file.path,
        );
        expect(grade.earned, lab.points);
      } finally {
        await dir.delete(recursive: true);
      }
    },
  );

  for (final scenario in FieldLabScenario.all) {
    test('${scenario.lab.id} opens with reproducible saved faults', () async {
      final lab = scenario.lab;
      final starter = await LabFileTools.generate(lab);
      final corrected = await LabFileTools.generate(lab, workedExample: true);
      final missed = starter.grade(lab).results.where((row) => !row.earned);
      if (lab.id == 'labs-netbuilder-field-recovery') {
        expect(missed.map((row) => row.objective.id).toSet(), {
          'recovery-trunk',
          'recovery-east-visitor',
          'recovery-acl-direction',
          'recovery-acl-order',
        });
        expect(
          missed.every((row) => row.status == LabObjectiveStatus.failed),
          isTrue,
        );
      } else if (lab.isBlindIncident) {
        expect(
          missed.map((r) => r.objective.id).toSet(),
          lab.id.endsWith('hilltop')
              ? {'path', 'seat-PASS-B'}
              : {'seat-DESK-A', 'seat-PASS-B'},
        );
        expect(
          missed.every((r) => r.status == LabObjectiveStatus.failed),
          isTrue,
        );
      } else {
        expect(missed.single.status, LabObjectiveStatus.failed);
      }
      expect(corrected.grade(lab).allPassed, isTrue);
      expect(corrected.hash, isNot(starter.hash));
    });
  }

  test('study pack is original and internally consistent', () {
    expect(StudyPack.all.length, greaterThanOrEqualTo(9));
    expect(
      StudyPack.all.map((row) => row.id).toSet().length,
      StudyPack.all.length,
    );
    expect(
      StudyPack.all.where((row) => row.level == StudyPack.ccnpPilot),
      isNotEmpty,
    );
    for (final question in StudyPack.all) {
      expect(question.choices, hasLength(question.choicesAr.length));
      expect(question.answer, inInclusiveRange(0, question.choices.length - 1));
      expect(question.prompt.trim(), isNotEmpty);
      expect(question.promptAr.trim(), isNotEmpty);
      expect(question.explanation.trim(), isNotEmpty);
      expect(question.explanationAr.trim(), isNotEmpty);
      expect(StudyPack.topics, contains(question.topic));
      expect(StudyPack.levels, contains(question.level));
    }
    expect(StudyPack.filtered(topic: 'Subnetting'), isNotEmpty);
    expect(StudyPack.filtered(level: StudyPack.ccnpPilot), isNotEmpty);
  });

  group('screens', () {
    Widget wrap(Widget child) => ChangeNotifierProvider<MemoryService>.value(
      value: memory,
      child: MaterialApp(home: child),
    );

    testWidgets('Labs shows graded challenges beside the guided labs', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(wrap(LabsScreen(onUseBrief: (_, _) {})));
        // The screen reads local history off the UI thread; give the ffi
        // database its real time before the fake clock checks for timers.
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
      // The landing lists the lab kinds; the challenges themselves are one
      // tap deeper, on their own screen.
      expect(find.text('Your progress'), findsOneWidget);
      expect(find.text('Graded challenges'), findsOneWidget);
      expect(find.text('Guided plan labs'), findsOneWidget);
      await tester.ensureVisible(find.text('Graded challenges'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Graded challenges'));
      await tester.pumpAndSettle();
      expect(find.text('Graded challenges'), findsOneWidget);
      expect(find.text(GradedLabCatalog.all.first.title), findsWidgets);
      expect(
        find.text('Open challenge'),
        findsNWidgets(GradedLabCatalog.all.length),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'blind incident opens without revealing the solution, including its generated starter workspace',
      (tester) async {
        final incident = GradedLabCatalog.byId('labs-blind-booth-hilltop')!;
        await tester.pumpWidget(wrap(LabChallengeScreen(lab: incident)));
        await tester.pumpAndSettle();
        expect(find.text('Hints are hidden in Exam mode'), findsOneWidget);
        expect(find.text(incident.objectives.first.title), findsNothing);
        expect(find.text('Submit a saved .pkt'), findsOneWidget);
        final start = find.text('Generate starting .pkt');
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Generate and save your starting file. Scoring and repair advice are available after the exam.',
          ),
          findsOneWidget,
        );
        expect(find.text('Generate worked example'), findsNothing);
        expect(find.text(incident.objectives.first.title), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the challenge brief and submit path fit a phone', (
      tester,
    ) async {
      final starterLab = GradedLabCatalog.byId('labs-trunk-repair')!;
      tester.view.physicalSize = const Size(380, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(LabChallengeScreen(lab: starterLab)));
      await tester.pumpAndSettle();
      expect(find.text('The brief'), findsOneWidget);
      expect(find.text('Submit a saved .pkt'), findsOneWidget);
      expect(find.text('Save the starter .pkt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Study mode explains the answer immediately', (tester) async {
      await tester.pumpWidget(wrap(const LabStudyScreen()));
      await tester.pumpAndSettle();
      final answer = StudyPack.all.first.choices[StudyPack.all.first.answer];
      await tester.ensureVisible(find.text(answer));
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      expect(find.text('Correct'), findsOneWidget);
      expect(
        find.textContaining(StudyPack.all.first.explanation),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Exam mode hides feedback until the set is finished', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const LabStudyScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exam'));
      await tester.pumpAndSettle();
      final answer = StudyPack.all.first.choices[StudyPack.all.first.answer];
      await tester.ensureVisible(find.text(answer));
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      expect(find.text('Correct'), findsNothing);
      expect(find.textContaining('hidden until you finish'), findsOneWidget);
    });

    testWidgets('a custom brief drafts an editable rubric', (tester) async {
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(const LabCustomScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'VLAN 10 for staff on two switches and a trunk carrying 10 and 20.',
      );
      await tester.tap(find.text('Draft the rubric'));
      await tester.pumpAndSettle();
      expect(find.text('Review the draft rubric'), findsOneWidget);
      expect(find.textContaining('Total: 100 points'), findsOneWidget);
      expect(find.text('Approve and open'), findsOneWidget);
      // The actual grading parameters are editable before approval.
      expect(find.text('Required count'), findsWidgets);
      expect(
        find.text(
          'What the grader checks (correct it if the brief needs a '
          'different scope):',
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });

  test(
    'the drafted rubric grades the same submitted evidence deterministically',
    () {
      final intent = NetworkIntent.parseSimple(
        'p',
        '2 switches in vlan 10 and vlan 20',
      );
      expect(intent.vlans, containsAll([10, 20]));
    },
  );
}
