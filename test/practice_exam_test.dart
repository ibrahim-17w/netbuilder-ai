import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/practice_exam_screen.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_show_output.dart';
import 'package:net_builder/services/labs/practice_exam.dart';
import 'package:net_builder/services/labs/study_pack.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _broken = 'assets/labs/starter-trunk-repair.pkt';
final _start = DateTime.utc(2026, 11, 29, 10);

void _useDialogs(FileDialogs dialogs) {
  FileDialogs.instance = dialogs;
  addTearDown(() => FileDialogs.instance = const PluginFileDialogs());
}

class _TestDialogs implements FileDialogs {
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(
    name: 'starter-trunk-repair.pkt',
    path: _broken,
    length: File(_broken).lengthSync(),
  );

  @override
  Future<List<PickedFile>> pickFiles({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    final picked = await pickFile(dialogTitle: dialogTitle, type: type);
    return picked == null ? const [] : [picked];
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) => throw UnimplementedError('pick-only fake');

  @override
  Future<String?> pickDirectoryPath({String? dialogTitle}) =>
      throw UnimplementedError('pick-only fake');
}

/// Returns one queued pick per call, so a replacement can be tested after an
/// accepted submission.
class _QueueDialogs implements FileDialogs {
  final List<({String path, String name})> files;
  _QueueDialogs(this.files);

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    if (files.isEmpty) return null;
    final next = files.removeAt(0);
    return PickedFile.memory(
      name: next.name,
      path: next.path,
      length: File(next.path).lengthSync(),
    );
  }

  @override
  Future<List<PickedFile>> pickFiles({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    final picked = await pickFile(dialogTitle: dialogTitle, type: type);
    return picked == null ? const [] : [picked];
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) => throw UnimplementedError('pick-only fake');

  @override
  Future<String?> pickDirectoryPath({String? dialogTitle}) =>
      throw UnimplementedError('pick-only fake');
}

Future<void> _pumpExam(WidgetTester tester, MemoryService memory) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: memory,
        child: MaterialApp(home: PracticeExamScreen(onReviewLab: (_) {})),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  await tester.pumpAndSettle();
}

Future<void> _pressSubmit(WidgetTester tester, String label) async {
  final button = tester.widget<FilledButton>(
    find.widgetWithText(FilledButton, label),
  );
  await tester.runAsync(() async {
    final dynamic action = button.onPressed;
    await action();
  });
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late MemoryService memory;
  late PracticeExamStore store;

  setUp(() async {
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    await MemoryService.createSchema(db);
    memory = MemoryService(injected: db);
    store = PracticeExamStore(memory);
  });

  tearDown(() async => memory.databaseForTest?.close());

  testWidgets('field assessment shows the real passing rules at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpExam(tester, memory);

    final field = find.byKey(const ValueKey('open-field-assessment'));
    await tester.ensureVisible(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.text('NetBuilder Field Assessment'), findsOneWidget);
    expect(find.textContaining('at least 16 correct answers'), findsOneWidget);
    expect(
      find.textContaining('not a Cisco exam or certification'),
      findsOneWidget,
    );
    final sample = PracticeExam.byId(PracticeExam.fieldId)!.questions.first;
    expect(find.text(sample.explanation), findsNothing);
    expect(find.text(sample.referenceUrl), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'completed Field report opens a short drill on the missed decision',
    (tester) async {
      final form = PracticeExam.byId(PracticeExam.fieldRetakeId)!;
      final wrong = form.questions.singleWhere(
        (q) => q.id == 'b-ospf-two-paths',
      );
      final attempt = PracticeExamAttempt.start(_start, form: form)
          .answer(wrong, (wrong.answer + 1) % wrong.choices.length, _start)
          .finish(_start.add(const Duration(minutes: 3)));
      final drill = PracticeExam.drillSkill(attempt, 'ospf', limit: 3);
      await tester.runAsync(() => store.save(attempt));
      await _pumpExam(tester, memory);

      final action = find.text('Try a short practice drill');
      await tester.ensureVisible(action);
      expect(find.text('Next decision to practice'), findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text(drill.first.prompt), findsOneWidget);
      expect(find.text(wrong.prompt), findsNothing);
    },
  );

  testWidgets(
    'fresh guided practice uses a missed field skill without changing the submitted report',
    (tester) async {
      final form = PracticeExam.byId(PracticeExam.fieldRetakeId)!;
      final q = form.questions.singleWhere((x) => x.id == 'b-ospf-two-paths');
      final attempt = PracticeExamAttempt.start(_start, form: form)
          .answer(q, (q.answer + 1) % q.choices.length, _start)
          .finish(_start.add(const Duration(minutes: 3)));
      await tester.runAsync(() => store.save(attempt));
      await _pumpExam(tester, memory);
      final button = find.byKey(const ValueKey('new-adaptive-exam-scenario'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('OSPF · Scenario'), findsOneWidget);
      expect(find.text(q.prompt), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('adaptive-choice-0')),
      );
      await tester.tap(find.byKey(const ValueKey('adaptive-choice-0')));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        (await tester.runAsync(() => store.load()))!.answers,
        attempt.answers,
      );
    },
  );
  test('the exam uses 12 CCNA questions and two different practical tasks', () {
    expect(PracticeExam.questions, hasLength(12));
    expect(PracticeExam.questions.map((q) => q.id).toSet(), hasLength(12));
    expect(
      PracticeExam.questions.every((q) => q.level == StudyPack.ccna),
      isTrue,
    );
    expect(PracticeExam.labs.map((lab) => lab.hasStarter), [false, true]);
  });

  test(
    'skill results rank the weakest skill and list its missed questions',
    () {
      var attempt = PracticeExamAttempt.start(_start);
      var now = _start;
      for (final q in attempt.form.questions) {
        now = now.add(const Duration(seconds: 5));
        final miss = q.id.contains('ospf') || q.id.contains('trunk');
        final choice = miss ? (q.answer + 1) % q.choices.length : q.answer;
        attempt = attempt.answer(q, choice, now);
      }
      attempt = attempt.finish(now.add(const Duration(seconds: 5)));

      final ospf = attempt.skillResults.singleWhere((r) => r.skill == 'ospf');
      expect(ospf.total, 3);
      expect(ospf.correct, 0);
      expect(ospf.accuracy, 0.0);
      expect(ospf.missed, hasLength(3));
      expect(ospf.missed.every((q) => q.id.contains('ospf')), isTrue);

      // Both missed skills score 0%; OSPF ranks first because it has more
      // missed questions (more evidence).
      expect(attempt.weakestSkill?.skill, 'ospf');
      expect(attempt.skillResults.first.skill, 'ospf');
      expect(attempt.skillResults.last.mastered, isTrue);
      expect(attempt.skillResults.every((r) => r.correct <= r.total), isTrue);
    },
  );

  test('a perfect attempt has no weakest skill', () {
    var attempt = PracticeExamAttempt.start(_start);
    var now = _start;
    for (final q in attempt.form.questions) {
      now = now.add(const Duration(seconds: 5));
      attempt = attempt.answer(q, q.answer, now);
    }
    attempt = attempt.finish(now.add(const Duration(seconds: 5)));
    expect(attempt.weakestSkill, isNull);
    expect(attempt.skillResults.every((r) => r.mastered), isTrue);
  });

  test('skill drill prefers unseen questions and labels skills', () {
    final attempt = PracticeExamAttempt.start(_start).finish(_start);
    final seen = attempt.form.questions.map((q) => q.id).toSet();
    final drill = PracticeExam.drillSkill(attempt, 'ospf');
    expect(drill, isNotEmpty);
    expect(drill.length, lessThanOrEqualTo(6));
    expect(drill.every((q) => !seen.contains(q.id)), isTrue);
    expect(drill.every((q) => PracticeExam.studySkill(q) == 'ospf'), isTrue);

    expect(PracticeExam.skillLabel('ospf'), 'OSPF');
    expect(PracticeExam.skillLabel('Subnetting'), 'Subnetting');
    expect(PracticeExam.skillLabel('dhcp', arabic: true), contains('DHCP'));
    expect(PracticeExam.skillLabel('trunk'), contains('Trunk'));
    expect(PracticeExam.skillLabel('trunk', arabic: true), contains('Trunk'));
  });

  test(
    'versioned forms preserve older reports and retry only missed questions',
    () async {
      final original = PracticeExamAttempt.start(_start).finish(_start);
      await memory.setPref(
        'practice-exam:ccna-network-foundations-1',
        jsonEncode(original.toJson()),
      );
      final form = PracticeExam.forms[2];
      final next = PracticeExamAttempt.start(
        _start.add(const Duration(hours: 2)),
        form: form,
      );
      final question = form.questions.first;
      await store.save(next.answer(question, question.answer, next.startedAt));
      final history = await store.history();
      expect(history.map((attempt) => attempt.form.id), [
        form.id,
        PracticeExam.version,
      ]);
      expect(history.first.retryQuestions, isNot(contains(question)));
      expect(
        history.first.deadline.difference(history.first.startedAt),
        form.duration,
      );
      final oldReview = await store.forReview(
        ExamReviewRequest('labs-trunk-repair@${original.id}', false),
      );
      expect(oldReview.attempt?.id, original.id);
      expect(oldReview.target, 'labs-trunk-repair');
    },
  );

  test(
    'every timed lab generates a locally analyzable starting file',
    () async {
      final labs = {
        for (final form in PracticeExam.forms)
          for (final lab in form.labs) lab.id: lab,
      };
      for (final lab in labs.values) {
        final generated = await LabFileTools.generate(lab);
        expect(generated.evidence.inventoryComplete, isTrue, reason: lab.id);
        expect(generated.evidence.devices, isNotEmpty, reason: lab.id);
        expect(generated.grade(lab).allPassed, isFalse, reason: lab.id);
        if (LabFileTools.canGenerateExample(lab)) {
          final example = await LabFileTools.generate(lab, workedExample: true);
          expect(example.grade(lab).allPassed, isTrue, reason: lab.id);
          expect(example.hash, isNot(generated.hash));
        }
        if (lab.id == 'labs-trunk-repair' ||
            lab.id == 'labs-ospf-repair' ||
            lab.id == 'labs-ospf-multi-area') {
          final repaired = await LabFileTools.repair(lab, generated);
          expect(repaired.file.hash, isNot(generated.hash), reason: lab.id);
          expect(repaired.file.name, endsWith('-repaired.pkt'));
          expect(
            repaired.grade.allPassed,
            isTrue,
            reason:
                '${lab.id}: ${repaired.grade.results.map((row) => row.observed).join('; ')}',
          );
          expect(repaired.changes, isNotEmpty);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'guided DHCP isolates a missing helper and preserves the exam starter',
    () async {
      final lab = PracticeExam.forms[2].labs.first;
      final fault = await LabFileTools.generate(lab, troubleshooting: true);
      final before = fault.grade(lab);
      expect(
        before.results
            .where((row) => !row.earned)
            .map((row) => row.objective.id),
        ['relay-helper'],
      );
      final repaired = await LabFileTools.repair(lab, fault);
      expect(repaired.grade.allPassed, isTrue);
      expect(repaired.changes.single, contains('relay DHCP to 192.168.70.2'));
      expect((await LabFileTools.generate(lab)).hash, isNot(fault.hash));
    },
  );

  test('guided OSPF reproduces and repairs a transit-area mismatch', () async {
    final lab = PracticeExam.forms[1].labs.last;
    final fault = await LabFileTools.generate(lab, troubleshooting: true);
    final original = await LabFileTools.generate(lab);
    expect(fault.hash, isNot(original.hash));
    final transit = fault.evidence.routers.map(
      (router) => router.parsed.ospfNetworks
          .singleWhere((rule) => rule.network == '10.0.0.0')
          .area,
    );
    expect(transit, unorderedEquals([0, 1]));
    final repaired = await LabFileTools.repair(lab, fault);
    expect(repaired.grade.allPassed, isTrue);
    expect(
      repaired.changes.single,
      contains('R2: move 10.0.0.0 from area 1 to 0'),
    );
  });

  test(
    'completed exam links new questions on missed topics and related labs',
    () {
      final form = PracticeExam.forms[1];
      var attempt = PracticeExamAttempt.start(_start, form: form);
      for (final q in form.questions) {
        attempt = attempt.answer(
          q,
          q.id == 'relay-path' ? (q.answer + 1) % q.choices.length : q.answer,
          _start,
        );
      }
      expect(PracticeExam.freshPractice(attempt), isEmpty);
      expect(PracticeExam.recommendedLabs(attempt), isEmpty);
      attempt = attempt.finish(_start);
      final fresh = PracticeExam.freshPractice(attempt);
      expect(fresh, isNotEmpty);
      expect(
        fresh.every(
          (q) => q.topic == 'IP Services' && !form.questions.contains(q),
        ),
        isTrue,
      );
      expect(
        PracticeExam.recommendedLabs(attempt).map((lab) => lab.id),
        contains('labs-dhcp-relay-build'),
      );
    },
  );

  test(
    'pasted show evidence distinguishes trunk permissions and OSPF state',
    () {
      final review = LabShowOutput.review(
        'Port Vlans allowed on trunk\nFa0/24 10,30\n'
        'Port Vlans allowed and active in management domain\nFa0/24 10,20,30\n'
        '10.1.1.1 1 EXSTART/DR 00:00:36 10.0.0.1 Gi0/0',
        requiredVlans: [10, 20],
      );
      expect(review.first, contains('missing VLAN 20'));
      expect(review.last, contains('Compare interface MTU'));
    },
  );

  test('the audited answer key stays stable when choices are reordered', () {
    const answers = {
      'subnet-hosts-27': (1, '30'),
      'subnet-50-hosts': (1, '/26'),
      'subnet-130-25': (1, '192.168.4.128/25'),
      'switch-access-vlan': (
        1,
        'switchport mode access, then switchport access vlan 30',
      ),
      'switch-trunk-allow': (1, 'show interfaces trunk'),
      'switch-untagged': (1, 'Places it in VLAN 20'),
      'ospf-network-statement': (1, 'network 10.1.0.0 0.0.255.255 area 0'),
      'ospf-wrong-area': (
        1,
        'The LAN interface is assigned to area 1 instead of area 0',
      ),
      'ospf-ad': (2, '110'),
      'dhcp-relay-boundary': (
        0,
        'On the Layer 3 interface that receives the client broadcasts',
      ),
      'ipv4-off-subnet-arp': (1, 'The default gateway'),
      'ipv4-longest-match': (1, '10.20.30.0/24'),
      'ospf-cost-100m': (1, '1'),
      'stp-root-ports': (1, 'Designated'),
      'trunk-native-vlan': (
        0,
        'The VLAN used for untagged frames on the trunk',
      ),
    };
    expect(StudyPack.all.map((q) => q.id), containsAll(answers.keys));
    expect(StudyPack.filtered(level: StudyPack.ccna), hasLength(42));
    for (final question in StudyPack.all.where(
      (q) => answers.containsKey(q.id),
    )) {
      final (index, choice) = answers[question.id]!;
      expect(question.answer, index, reason: question.id);
      expect(question.choices[index], choice, reason: question.id);
      expect(question.choicesAr, hasLength(4), reason: question.id);
      expect(
        question.displayedChoiceIndices,
        unorderedEquals([0, 1, 2, 3]),
        reason: question.id,
      );
    }

    final counts = List<int>.filled(4, 0);
    for (final question in PracticeExam.questions) {
      final visibleIndex = question.displayedChoiceIndices.toList().indexOf(
        question.answer,
      );
      counts[visibleIndex]++;
    }
    expect(counts, [3, 3, 3, 3]);
  });

  test('answer progress and the original deadline survive a reload', () async {
    final first = PracticeExam.questions.first;
    final attempt = PracticeExamAttempt.start(
      _start,
    ).answer(first, first.answer, _start.add(const Duration(minutes: 10)));
    await store.save(attempt);
    final restored = (await store.load())!;
    expect(restored.answers[first.id], first.answer);
    expect(
      restored.remaining(_start.add(const Duration(minutes: 20))),
      const Duration(minutes: 25),
    );
    expect(restored.accepts(restored.deadline), isFalse);
    expect(restored.answer(first, 0, restored.deadline), same(restored));
    final expired = restored.finish(
      restored.deadline.add(const Duration(minutes: 5)),
    );
    expect(expired.timedOut, isTrue);
    expect(expired.finishedAt, restored.deadline);
    expect(expired.correct, 1);
  });

  test('locked reports preserve the observed lab evidence', () async {
    final lab = PracticeExam.labs.last;
    final start = PracticeExamAttempt.start(_start);
    final grade = await LabSubmissionService.gradeFile(lab: lab, path: _broken);
    expect(grade.earned, 40);
    expect(start.submit(grade, start.deadline), same(start));
    final active = start.submit(
      grade,
      start.deadline.subtract(const Duration(seconds: 1)),
    );
    expect(active.review('trunk'), contains('Finish the practice exam'));
    final completed = active.finish(start.deadline);
    await store.save(completed);
    final restored = (await store.load())!;
    expect(restored.grades[lab.id]?.fileHash, grade.fileHash);
    expect(restored.review('trunk'), contains('FastEthernet0/24'));
    expect(restored.review('trunk'), contains('Saved evidence'));
    expect(restored.review('trunk'), contains(grade.fileHash.substring(0, 12)));
    expect(restored.submit(grade, _start), same(restored));

    final history = [
      ChatMessage(role: 'user', text: '/review exam ${lab.id}', createdAt: ''),
      ChatMessage(role: 'model', text: restored.review(lab.id), createdAt: ''),
    ];
    final followUp = ExamReviewRequest.read(
      'what do i do to fix it ?',
      history,
    )!;
    expect(followUp.target, lab.id);
    expect(followUp.reviewedHashes, [grade.fileHash.substring(0, 12)]);
    final repair = restored.review(
      followUp.target,
      reviewedHashes: followUp.reviewedHashes,
    );
    expect(repair, contains('On **SW1**'));
    expect(
      repair,
      contains(
        'interface FastEthernet0/24\nswitchport trunk allowed vlan add 20',
      ),
    );
    expect(repair, isNot(contains('On **SW2**')));
    expect(repair, contains('Save the repaired `.pkt` under a new name'));
    expect(
      restored.review(followUp.target, reviewedHashes: ['000000000000']),
      contains('no longer'),
    );
    final arabic = ExamReviewRequest.read('كيف أصلح هذا؟', history)!;
    expect(
      restored.review(
        arabic.target,
        arabic: arabic.arabic,
        reviewedHashes: arabic.reviewedHashes,
      ),
      contains('على **SW1**'),
    );
    expect(
      ExamReviewRequest.read('what do i do to fix it ?', [
        ...history,
        ChatMessage(
          role: 'user',
          text: 'Plan a new wireless network',
          createdAt: '',
        ),
      ]),
      isNull,
    );
  });

  testWidgets('opening an expired attempt finalizes the saved work', (
    tester,
  ) async {
    final attempt = PracticeExamAttempt.start(
      DateTime.now().subtract(
        PracticeExam.duration + const Duration(seconds: 2),
      ),
    );
    await tester.runAsync(() async {
      await store.save(attempt);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: memory,
          child: MaterialApp(home: PracticeExamScreen(onReviewLab: (_) {})),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    expect(find.text('Exam report'), findsOneWidget);
    expect(find.textContaining('Time expired'), findsOneWidget);
    expect(find.text('Finish exam'), findsNothing);
    final saved = await tester.runAsync(store.load);
    expect(saved?.finishedAt, attempt.deadline);
  });

  test(
    'compatibility facts stay bound to the accepted hash across a reload',
    () async {
      final lab = PracticeExam.labs.last;
      final inspection = await LabSubmissionService.inspectFile(
        path: _broken,
        project: lab.id,
      );
      final grade = inspection.grade(lab);
      final compatibility = LabFileCompatibility.fromInspection(inspection);
      expect(compatibility.hash, grade.fileHash);
      expect(compatibility.savedVersion, '9.0.0.0810');
      expect(compatibility.state, PktCompatibilityState.readable);

      final start = PracticeExamAttempt.start(_start);
      final accepted = start.submit(
        grade,
        _start,
        compatibility: compatibility,
      );
      expect(accepted.compatibilityFor(lab.id)?.hash, grade.fileHash);

      final bogus = LabFileCompatibility.fromJson({
        ...compatibility.toJson(),
        'hash': '0'.padRight(64, '0'),
      });
      expect(
        accepted.submit(grade, _start, compatibility: bogus),
        same(accepted),
      );

      await store.save(accepted);
      final restored = (await store.load())!;
      expect(restored.compatibilityFor(lab.id)?.displayVersion, '9.0.0.0810');

      final tampered = restored.toJson();
      (tampered['compatibility'] as Map)[lab.id]['hash'] = '0'.padRight(
        64,
        '0',
      );
      final reloaded = PracticeExamAttempt.fromJson(tampered);
      expect(reloaded.compatibilityFor(lab.id), isNull);
      expect(reloaded.grades[lab.id]?.fileHash, grade.fileHash);
    },
  );

  testWidgets(
    'upload shows compatibility, rejects a replacement and survives reopen',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('nb-exam-reject');
      addTearDown(() => dir.deleteSync(recursive: true));
      final notes = File('${dir.path}/notes.txt')
        ..writeAsStringSync('not a packet tracer save');
      _useDialogs(
        _QueueDialogs([
          (path: _broken, name: 'starter-trunk-repair.pkt'),
          (path: notes.path, name: 'notes.txt'),
        ]),
      );
      final lab = PracticeExam.labs.last;
      final attempt = PracticeExamAttempt.start(DateTime.now());
      await tester.runAsync(() => store.save(attempt));
      await _pumpExam(tester, memory);
      expect(find.byKey(const Key('practice-exam-clock')), findsOneWidget);

      await tester.tap(find.text('Repair lab'));
      await tester.pumpAndSettle();
      await _pressSubmit(tester, 'Submit a saved .pkt');

      expect(find.textContaining('Submission saved'), findsOneWidget);
      expect(find.textContaining('starter-trunk-repair.pkt'), findsWidgets);
      expect(find.textContaining('Packet Tracer 9.0.0.0810'), findsWidgets);
      expect(find.textContaining('Readable'), findsWidgets);
      expect(find.textContaining('40 of 100 points earned'), findsNothing);
      expect(find.text('Review with the assistant'), findsNothing);
      expect(find.textContaining('Create verified repair copy'), findsNothing);
      expect(find.text('Objective results'), findsNothing);

      final accepted = await tester.runAsync(store.load);
      final acceptedHash = accepted!.grades[lab.id]!.fileHash;
      expect(accepted.compatibilityFor(lab.id)?.hash, acceptedHash);

      await _pressSubmit(tester, 'Replace submission');
      expect(find.textContaining('notes.txt'), findsOneWidget);
      expect(find.textContaining('not a Packet Tracer save'), findsOneWidget);
      expect(find.textContaining('starter-trunk-repair.pkt'), findsWidgets);
      final afterReject = await tester.runAsync(store.load);
      expect(afterReject!.grades.length, 1);
      expect(afterReject.grades[lab.id]!.fileHash, acceptedHash);
      expect(afterReject.compatibilityFor(lab.id)?.hash, acceptedHash);

      // Reopen the saved attempt: the same file's facts come back without a
      // second decode or a new submission.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await _pumpExam(tester, memory);
      await tester.tap(find.text('Repair lab'));
      await tester.pumpAndSettle();
      expect(find.textContaining('starter-trunk-repair.pkt'), findsWidgets);
      expect(find.textContaining('Packet Tracer 9.0.0.0810'), findsWidgets);
      expect(find.textContaining('Readable'), findsOneWidget);
      expect(find.textContaining('40 of 100 points earned'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an exam file is gradeable but the screen hides the score until finish',
    (tester) async {
      _useDialogs(_TestDialogs());
      final attempt = PracticeExamAttempt.start(DateTime.now());
      await tester.runAsync(() => store.save(attempt));
      String? review;
      await tester.runAsync(() async {
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: memory,
            child: MaterialApp(
              home: PracticeExamScreen(onReviewLab: (lab) => review = lab),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      expect(find.byKey(const Key('practice-exam-clock')), findsOneWidget);
      await tester.tap(find.text('Repair lab'));
      await tester.pumpAndSettle();
      expect(find.text('Save the starter .pkt'), findsOneWidget);
      final submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Submit a saved .pkt'),
      );
      await tester.runAsync(() async {
        final dynamic action = submit.onPressed;
        await action();
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Submission saved'), findsOneWidget);
      expect(find.textContaining('40 of 100 points earned'), findsNothing);
      expect(find.text('Review with the assistant'), findsNothing);
      await tester.tap(find.text('Finish exam'));
      await tester.pumpAndSettle();
      final confirm = tester.widget<FilledButton>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.runAsync(() async {
        confirm.onPressed!();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      for (
        var i = 0;
        i < 12 && find.text('Exam report').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Exam report'), findsOneWidget);
      expect(find.textContaining('40 of 100 points earned'), findsOneWidget);
      expect(find.text('Review with the assistant'), findsOneWidget);
      expect(review, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
