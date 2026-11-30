import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/screens/lab_file_workspace.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/labs/saved_lab_case.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  late Directory support;
  late MemoryService memory;
  late GradedLab lab;
  late LabFileInspection starter;
  late ({LabFileInspection file, List<String> changes, LabGrade grade}) repair;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nb-saved-case-');
    support = await Directory('${dir.path}/support').create();
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
    await MemoryService.createSchema(db);
    memory = MemoryService(injected: db);
    lab = GradedLabCatalog.byId('labs-trunk-repair')!;
    starter = await LabFileTools.generate(lab);
    repair = await LabFileTools.repair(lab, starter);
  });

  tearDown(() async {
    await memory.databaseForTest?.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  SavedLabCaseStore store() => SavedLabCaseStore(memory, root: support);

  test(
    'the broken starter and verified repair compare as the catalog says',
    () async {
      final broken = starter.grade(lab);
      final fixed = repair.file.grade(lab);
      expect(broken.earned, 40);
      expect(broken.assessed, 100);
      expect(fixed.earned, 100);
      expect(fixed.allPassed, isTrue);
      expect(repair.file.hash, isNot(starter.hash));
      expect(
        starter.hash,
        '96fa0cb0ffcfae7d61ae801d96e41b762d10549e1357e9bde819732f280327d5',
      );

      final comparison = LabCaseComparison.between(
        starter,
        repair.file,
        lab: lab,
      );
      final port = comparison.changes.singleWhere(
        (row) => row.device == 'SW1' && row.port == 'FastEthernet0/24',
      );
      expect(port.before, contains('allowed VLANs 10'));
      expect(port.after, contains('10,20'));
      final trunk = comparison.objectives.singleWhere(
        (row) => row.objectiveId == 'trunk',
      );
      expect(trunk.before, 'failed');
      expect(trunk.after, 'passed');
      expect(trunk.summary(), contains('Missed → Passed'));
    },
  );

  test(
    'a saved case reopens both revisions after a fresh app session',
    () async {
      final record = await store().save(
        name: 'Guest VLAN trunk',
        lab: lab,
        original: starter,
        repaired: repair.file,
      );
      expect(record.verification.savedConfig, 'passed');
      expect(record.verification.live, 'pending');
      expect(record.rubricVersion, lab.rubricVersion);
      expect(record.objectives, isNotEmpty);

      // A new database handle and a new store are the app-session boundary:
      // the prefs row and the archived bytes are all that survive.
      await memory.databaseForTest?.close();
      final reopenedDb = await databaseFactoryFfi.openDatabase(
        '${dir.path}/db',
      );
      final reopened = MemoryService(injected: reopenedDb);
      memory = reopened;
      final freshStore = SavedLabCaseStore(reopened, root: support);
      final loaded = await freshStore.byId(record.id);
      expect(loaded, isNotNull);
      final restored = await freshStore.restore(loaded!);

      expect(restored.complete, isTrue);
      expect(restored.original!.hash, starter.hash);
      expect(restored.repaired!.hash, repair.file.hash);
      expect(restored.original!.grade(lab).earned, 40);
      expect(restored.repaired!.grade(lab).earned, 100);
      expect(restored.record.objectives, isNotEmpty);
      expect(
        restored.record.verification.nextStep,
        contains('show interfaces trunk'),
      );
      expect(
        File('${support.path}/lab-files/${starter.hash}.pkt').readAsBytesSync(),
        starter.bytes,
      );
    },
  );

  test(
    'same display names with different bytes remain separate cases',
    () async {
      final recordA = await store().save(
        name: 'Trunk case',
        lab: lab,
        original: starter,
        repaired: repair.file,
      );
      // A different file genuinely named the same as the original revision.
      final otherBytes = File(
        'test/fixtures/labs/trunk-correct.pkt',
      ).readAsBytesSync();
      final other = await LabSubmissionService.inspectBytes(
        otherBytes,
        'trunk-repair.pkt',
        project: lab.id,
      );
      expect(other.name, starter.name);
      expect(other.hash, isNot(starter.hash));

      final recordB = await store().save(
        name: 'Trunk case (other file)',
        lab: lab,
        original: other,
        repaired: starter,
      );
      final loaded = await store().load();
      expect(loaded, hasLength(2));
      expect(
        loaded.where((row) => row.original.name == starter.name),
        hasLength(2),
      );
      expect(loaded.map((row) => row.originalHash).toSet(), hasLength(2));
      expect((await store().byId(recordA.id))!.originalHash, starter.hash);
      expect((await store().byId(recordB.id))!.originalHash, other.hash);
    },
  );

  test(
    'a missing archive keeps the case details and can be reattached',
    () async {
      final record = await store().save(
        name: 'Missing revision case',
        lab: lab,
        original: starter,
        repaired: repair.file,
      );
      final archived = File(
        '${support.path}/lab-files/${repair.file.hash}.pkt',
      );
      expect(archived.existsSync(), isTrue);
      archived.deleteSync();

      final partial = await store().restore(record);
      expect(partial.original, isNotNull);
      expect(partial.repaired, isNull);
      expect(partial.complete, isFalse);
      expect(partial.notes.join(' '), contains('missing'));
      // The stored comparison remains readable without either file.
      expect(partial.record.originalHash, starter.hash);
      expect(partial.record.objectives, isNotEmpty);

      final replacement = File('${dir.path}/trunk-repair-repaired.pkt')
        ..writeAsBytesSync(repair.file.bytes);
      final reattached = await store().locate(
        record: record,
        side: LabCaseSide.repaired,
        path: replacement.path,
        name: replacement.uri.pathSegments.last,
      );
      expect(reattached.hash, repair.file.hash);
      final complete = await store().restore(record);
      expect(complete.complete, isTrue);
    },
  );

  test('a same-named replacement with other bytes is refused', () async {
    final record = await store().save(
      name: 'Mismatch case',
      lab: lab,
      original: starter,
      repaired: repair.file,
    );
    final wrong = File('${dir.path}/trunk-repair-repaired.pkt')
      ..writeAsBytesSync(starter.bytes);
    await expectLater(
      store().locate(
        record: record,
        side: LabCaseSide.repaired,
        path: wrong.path,
        name: wrong.uri.pathSegments.last,
      ),
      throwsA(
        isA<LabSubmitError>().having(
          (error) => error.message,
          'message',
          allOf(contains('not the repaired revision'), contains('same name')),
        ),
      ),
    );
    final restored = await store().restore(record);
    expect(restored.complete, isTrue);
    expect(restored.repaired!.hash, repair.file.hash);
  });

  test('locating a matching copy replaces a corrupt archive', () async {
    final record = await store().save(
      name: 'Corrupt archive',
      lab: lab,
      original: starter,
      repaired: repair.file,
    );
    final archive = (await LabFileArchive.find(
      record.repairedHash,
      root: support,
    ))!;
    await archive.writeAsBytes(starter.bytes, flush: true);
    expect((await store().restore(record)).missing, [LabCaseSide.repaired]);

    final replacement = await File(
      '${dir.path}/matching.pkt',
    ).writeAsBytes(repair.file.bytes);
    await store().locate(
      record: record,
      side: LabCaseSide.repaired,
      path: replacement.path,
    );
    expect((await store().restore(record)).complete, isTrue);
  });

  test('a cancelled save leaves the prior case usable', () async {
    final prior = await store().save(
      name: 'Prior case',
      lab: lab,
      original: starter,
      repaired: repair.file,
    );
    var checks = 0;
    await expectLater(
      store().save(
        name: 'Cancelled case',
        lab: lab,
        original: starter,
        repaired: repair.file,
        isCancelled: () => ++checks >= 3,
      ),
      throwsA(isA<LabCaseSaveCancelled>()),
    );
    final loaded = await store().load();
    expect(loaded, hasLength(1));
    expect(loaded.single.id, prior.id);
    expect((await store().byId(prior.id))!.name, 'Prior case');
  });

  test('chat is bound to the case id and both hashes', () async {
    final record = await store().save(
      name: 'Guest VLAN trunk',
      lab: lab,
      original: starter,
      repaired: repair.file,
    );
    final state = SessionState().withLabCase(
      caseId: record.id,
      originalHash: record.originalHash,
      repairedHash: record.repairedHash,
      comparison: record.comparisonSummary(),
    );
    final reopened = SessionState.decode(state.encode());
    expect(reopened.hasLabCase, isTrue);
    expect(reopened.labCaseId, record.id);
    expect(reopened.labCaseOriginalHash, record.originalHash);
    expect(reopened.labCaseRepairedHash, record.repairedHash);
    expect(reopened.fileComparison, contains(record.repaired.shortHash));
    reopened.withCaptureAnalysis(
      path: 'other.pkt',
      name: record.original.name,
      analysisJson: '{"artifactHash":"different"}',
    );
    expect(reopened.hasLabCase, isFalse);
    expect(reopened.fileComparison, isEmpty);

    final answer = record.chatAnswer();
    expect(answer, contains(record.original.name));
    expect(answer, contains(record.repaired.name));
    expect(answer, contains(record.original.shortHash));
    expect(answer, contains(record.repaired.shortHash));
    expect(answer, contains('40 of 100 points earned'));
    expect(answer, contains('100 of 100 points earned'));
    expect(answer, contains('Missed → Passed'));
    expect(answer, contains('trunk, allowed VLANs 10'));
    expect(answer, contains('10,20'));
    // Saved configuration passed, live forwarding is still pending.
    expect(answer, contains('Live verification · Pending'));
    expect(answer, contains('proves configuration, not live forwarding'));
    expect(answer, contains('show interfaces trunk'));
  });

  test('pasted output is labelled user-provided evidence', () async {
    final record = await store().save(
      name: 'Evidence case',
      lab: lab,
      original: starter,
      repaired: repair.file,
      verification: const LabCaseVerification(
        live: 'evidenceProvided',
        evidence: 'SW1# show interfaces trunk\nFa0/24 10,20',
      ),
    );
    expect(record.verification.live, 'evidenceProvided');
    expect(record.verification.livePending, isFalse);
    final answer = record.chatAnswer();
    expect(answer, contains('User-provided evidence'));
    expect(answer, contains('Fa0/24 10,20'));
  });

  testWidgets('Did that work? answers from the bound case after a reopen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _CasePaths(support.path);
    addTearDown(() => PathProviderPlatform.instance = previousPaths);

    // Widget tests run in a fake-async zone; save the seed through runAsync
    // so the real archive files and SQLite writes can complete.
    final record = (await tester.runAsync(
      () => store().save(
        name: 'Guest VLAN trunk',
        lab: lab,
        original: starter,
        repaired: repair.file,
      ),
    ))!;
    final memory = _ChatCaseMemory(
      stateJson: SessionState()
          .withCaptureAnalysis(
            path: 'another.pkt',
            name: 'another.pkt',
            analysisJson: '{"artifactHash":"unrelated"}',
          )
          .encode(),
      prefs: {
        SavedLabCaseStore.storeKey: jsonEncode([record.toJson()]),
      },
    );
    Widget app() => MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsService>.value(
          value: _ChatCaseSettings(),
        ),
        ChangeNotifierProvider<MemoryService>.value(value: memory),
      ],
      child: const MaterialApp(
        home: Scaffold(body: ChatScreen(initialProject: 'case-chat')),
      ),
    );
    Future<void> drainUntil(bool Function() done) async {
      for (var i = 0; i < 300 && !done(); i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(done(), isTrue);
    }

    final composer = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Message',
    );
    Future<String> send(String message) async {
      final last = memory.logged.length;
      await tester.enterText(composer, message);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await drainUntil(() => memory.logged.skip(last).any((m) => !m.isUser));
      return memory.logged.skip(last).lastWhere((m) => !m.isUser).text;
    }

    await tester.pumpWidget(app());
    await drainUntil(() => composer.evaluate().isNotEmpty);
    final opened = await send('/case 1');
    expect(opened, contains('Opened “Guest VLAN trunk”'));
    expect(opened, contains('What the comparison proved'));
    expect(SessionState.decode(memory.stateJson).capturePath, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    final chip = find.byTooltip('Open saved troubleshooting case');
    await drainUntil(() => chip.evaluate().isNotEmpty);
    final answer = await send('Did that work?');
    expect(answer, contains(record.original.shortHash));
    expect(answer, contains(record.repaired.shortHash));
    expect(answer, contains('Missed → Passed'));
    expect(answer, contains('Live verification · Pending'));

    final persisted = SessionState.decode(memory.stateJson);
    expect(persisted.labCaseId, record.id);
    expect(persisted.labCaseOriginalHash, record.originalHash);
    expect(persisted.labCaseRepairedHash, record.repairedHash);

    await drainUntil(() => chip.hitTestable().evaluate().isNotEmpty);
    await tester.tap(chip);
    final workspace = find.byType(LabFileWorkspace);
    final repaired = find.descendant(
      of: workspace,
      matching: find.textContaining('Repaired revision ·'),
    );
    await drainUntil(() => repaired.evaluate().isNotEmpty);
    expect(find.textContaining(record.repaired.shortHash), findsWidgets);
    expect(find.textContaining(record.original.shortHash), findsWidgets);
    final originalSelector = find.descendant(
      of: workspace,
      matching: find.text('Original'),
    );
    await tester.ensureVisible(originalSelector);
    await tester.tap(originalSelector);
    await tester.pump();
    final askAboutFile = find
        .descendant(
          of: workspace,
          matching: find.widgetWithText(OutlinedButton, 'Ask about this file'),
        )
        .first;
    await tester.ensureVisible(askAboutFile);
    await tester.tap(askAboutFile);
    await drainUntil(
      () =>
          find.byType(ChatScreen).evaluate().length == 1 &&
          find.text('What should I fix in this file?').evaluate().isNotEmpty,
    );
    final revisionAnswer = await send('What should I fix in this file?');
    expect(revisionAnswer, contains(record.original.shortHash));
    expect(revisionAnswer, contains('FastEthernet0/24'));
    expect(revisionAnswer, contains('allow VLAN 20'));
    Navigator.of(tester.element(find.byType(ChatScreen))).pop();
    await drainUntil(() => workspace.evaluate().isNotEmpty);
    Navigator.of(tester.element(workspace)).pop();
    await drainUntil(() => workspace.evaluate().isEmpty);

    await tester.runAsync(() async {
      final archive = await LabFileArchive.find(
        record.repairedHash,
        root: support,
      );
      await archive!.delete();
    });
    final incomplete = await send('Did that work?');
    expect(incomplete, contains('Recorded comparison'));
    expect(incomplete, contains('archived repaired copy is missing'));
    expect(incomplete, isNot(contains('What the comparison proved')));
  });

  testWidgets('the timed exam starter cannot open saved case answers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LabFileWorkspace(lab: lab, starterOnly: true)),
    );
    expect(find.text('Generate starting .pkt'), findsOneWidget);
    expect(find.byTooltip('Saved cases'), findsNothing);
    expect(find.text('Saved cases'), findsNothing);
    expect(find.text('Generate worked example'), findsNothing);
  });

  test('older chat sessions and exam reports still decode', () {
    final legacy = SessionState.fromJson({
      'project': 'trunk-repair',
      'examFile': {'lab': lab.id, 'hash': starter.hash, 'name': starter.name},
      'fileComparison': 'old comparison text',
    });
    expect(legacy.hasLabCase, isFalse);
    expect(legacy.fileComparison, 'old comparison text');
    expect(legacy.examFile['hash'], starter.hash);
    expect(
      SessionState.decode('{"examFile":{"hash":"abc"}}').examFile['hash'],
      'abc',
    );
  });

  test('saved evidence stays scoped to the matching revision hashes', () async {
    final record = await store().save(
      name: 'VLAN test evidence',
      lab: lab,
      original: starter,
      repaired: repair.file,
      verification: LabCaseVerification(
        live: 'evidenceProvided',
        evidenceByHash: {
          starter.hash: 'Guest ping got 0 replies',
          repair.file.hash: 'Guest ping got 4 replies',
          'unrelated': 'This output belongs to a different file',
        },
      ),
    );
    final reopened = (await store().byId(record.id))!;
    expect(
      reopened.verification.evidenceByHash.keys,
      unorderedEquals([starter.hash, repair.file.hash]),
    );
    final answer = reopened.chatAnswer();
    expect(
      answer,
      contains(
        'User-provided evidence · Original revision · `${record.original.shortHash}`\nGuest ping got 0 replies',
      ),
    );
    expect(
      answer,
      contains(
        'User-provided evidence · Repaired revision · `${record.repaired.shortHash}`\nGuest ping got 4 replies',
      ),
    );
  });
}

class _CasePaths extends PathProviderPlatform {
  _CasePaths(this.support);

  final String support;

  @override
  Future<String?> getApplicationSupportPath() async => support;
}

/// A hand-held store for the chat path: the saved-case JSON and the
/// conversation state are the only durable things the command needs.
class _ChatCaseMemory extends MemoryService {
  _ChatCaseMemory({required this.stateJson, required this.prefs});

  String stateJson;
  final Map<String, String> prefs;
  final List<ChatMessage> logged = [];

  @override
  bool get ready => true;

  @override
  Future<String?> readPref(String key) async => prefs[key];

  @override
  Future<void> setPref(String key, String value) async {
    prefs[key] = value;
  }

  @override
  Future<List<ChatMessage>> recentChat({
    int limit = 60,
    String conversation = '',
  }) async => const [];

  @override
  Future<Map<String, dynamic>?> conversationMeta(String id) async => {
    'id': id,
    'title': 'Case chat',
    'project': 'case-chat',
    'summary': '',
    'stateJson': stateJson,
  };

  @override
  Future<List<Map<String, dynamic>>> conversations({
    int limit = 200,
    String query = '',
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> recentChanges({
    String conversation = '',
    String device = '',
    int limit = 50,
  }) async => const [];

  @override
  Future<int> logChat(
    ChatMessage message, {
    String conversation = 'default',
  }) async {
    logged.add(message);
    return logged.length;
  }

  @override
  Future<void> ensureConversation(
    String id, {
    String project = '',
    String title = '',
  }) async {}

  @override
  Future<void> setSessionState(String id, String state) async {
    stateJson = state;
  }

  @override
  Future<void> setConversationSummary(
    String id,
    String summary, {
    int upToId = 0,
  }) async {}
}

class _ChatCaseSettings extends SettingsService {
  @override
  Future<String?> getApiKey() async => '';

  @override
  Future<String?> getOpenAiKey() async => '';
}
