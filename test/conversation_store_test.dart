import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/chat_export_service.dart';
import 'package:net_builder/services/conversation_titles.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Layer 3 of the memory: what survives a restart.
///
/// The store drives the real schema, not a stand-in, because the thing being
/// tested IS the storage: a title that is only in widget state, a summary that
/// is re-derived on every request, or a change log the chat cannot query are
/// exactly how "the assistant forgot" happens again.

ChatMessage _turn(String role, String text) => ChatMessage(
  role: role,
  text: text,
  createdAt: DateTime.now().toIso8601String(),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<MemoryService> fresh() async {
    final dir = await Directory.systemTemp.createTemp('nb-store-test');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/store.db');
    await MemoryService.createSchema(db);
    return MemoryService(injected: db);
  }

  test(
    'revision audit survives later turns, binds committed edits, and exports no checkpoint',
    () async {
      final mem = await fresh();
      final docs = await Directory.systemTemp.createTemp('nb-audit-output');
      addTearDown(() async => docs.delete(recursive: true));
      final old = NetworkIntent.parseSimple(
        'revision-lab',
        '3 routers, 2 switches and 4 PCs',
      );
      final next = NetworkIntent.parseSimple(
        'revision-lab',
        '1 router, 2 switches and 6 PCs',
      );
      final got = <String, int>{};
      Future<void> run(
        String project,
        String text,
        NetworkIntent candidate, {
        List<String> ops = const [],
        bool late = false,
        String disposition = 'commit',
      }) async {
        final turn = _turn('user', text);
        final id = await mem.logChat(turn, conversation: project);
        final pre = SessionState(
          project: project,
          intentJson: jsonEncode(old.toPlannerJson()),
        ).encode();
        if (!late) await mem.saveChatPlanCheckpoint(project, id, pre);
        await mem.setSessionState(
          project,
          SessionState(
            project: project,
            intentJson: jsonEncode(next.toPlannerJson()),
            requestOutcomeTurnCreatedAt: turn.createdAt,
            requestOutcomeJson: jsonEncode({
              if (ops.isNotEmpty)
                'interpretation': {
                  'operations': [
                    for (final op in ops) {'kind': op},
                  ],
                },
              'disposition': disposition,
              'candidatePlan': candidate.toPlannerJson(),
            }),
          ).encode(),
        );
        if (late) await mem.saveChatPlanCheckpoint(project, id, pre);
        await mem.logChat(_turn('model', 'Done.'), conversation: project);
        await mem.logChat(
          _turn('user', 'Another question'),
          conversation: project,
        );
        got[project] = id;
      }

      await run('ar', '\u0623\u0636\u0641 \u0662 PCs', next, late: true);
      await run('en', 'ad 2 PCs', next);
      await run(
        'grouped',
        'Confirm these two edits',
        next,
        ops: ['addDevices', 'addDevices'],
      );
      await run(
        'mixed',
        'Confirm mixed edit',
        next,
        ops: ['addDevices', 'removeDevices'],
      );
      await run('pending', 'add 2 PCs', next, disposition: 'ask');
      await run('stale', 'add 2 PCs', old);
      await run('removal', 'remove 2 routers', next);
      final raw = await mem.exportJson();
      expect(raw, isNot(contains('chat_plan_checkpoint')));
      final bundle = ChatExportService.buildBundle(
        documents: docs,
        memory: jsonDecode(raw),
      );
      final doc = jsonDecode(utf8.decode(bundle.bytes)) as Map;
      final flags = (doc['findings'] as List)
          .cast<Map>()
          .where((m) => m['evidence'] == 'committed-revisions')
          .toList();
      expect(
        flags.map((m) => m['conversation']),
        unorderedEquals(['ar', 'en', 'grouped']),
      );
      expect(
        flags.every(
          (m) => m['removedCount'] == 2 && m['userMessageIndex'] == 0,
        ),
        isTrue,
      );
      expect(
        flags.every((m) => m.length == 6),
        isTrue,
        reason:
            'Only count, kind, evidence and turn location, never device/configuration names.',
      );
      await mem.databaseForTest!.delete(
        'chat',
        where: 'id=?',
        whereArgs: [got['ar']],
      );
      final orphans = await mem.databaseForTest!.query(
        'chat_inventory_audit',
        where: 'messageId=?',
        whereArgs: [got['ar']],
      );
      expect(orphans, isEmpty);
    },
  );

  test(
    'checkpoint forks atomically, stays in its chat, and survives reopening',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-checkpoint');
      addTearDown(() async => dir.delete(recursive: true));
      final path = '${dir.path}/reopen.db';
      var db = await databaseFactoryFfi.openDatabase(path);
      await MemoryService.createSchema(db);
      var mem = MemoryService(injected: db);
      await mem.ensureConversation('A', title: 'Office');
      final prior = await mem.logChat(
        _turn('user', 'a prior turn'),
        conversation: 'A',
      );
      await mem.logChat(_turn('model', 'previous answer'), conversation: 'A');
      final anchor = await mem.logChat(
        _turn('user', 'add 12 PC'),
        conversation: 'A',
      );
      await mem.logChat(_turn('model', 'later answer'), conversation: 'A');
      await mem.logChat(_turn('user', 'another chat'), conversation: 'B');
      final plan = NetworkIntent.parseSimple('A', '1 router, 1 switch, 4 PCs');
      await mem.saveChatPlanCheckpoint(
        'A',
        anchor,
        SessionState(
          project: 'A',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          lastBrief: '1 router, 1 switch, 4 PCs',
        ).encode(),
      );
      expect(
        await mem.hasChatPlanCheckpoint('A', prior),
        isFalse,
        reason: 'No invented checkpoint for a legacy turn',
      );
      await db.close();
      db = await databaseFactoryFfi.openDatabase(path);
      addTearDown(db.close);
      mem = MemoryService(injected: db);
      expect(await mem.hasChatPlanCheckpoint('A', anchor), isTrue);
      expect(await mem.forkBeforeChatMessage('B', anchor, 'wrong'), isFalse);
      expect(await mem.conversationMeta('wrong'), isNull);
      expect(await mem.forkBeforeChatMessage('A', anchor, 'A'), isFalse);
      expect(await mem.forkBeforeChatMessage('A', anchor, 'branch'), isTrue);
      expect((await mem.recentChat(conversation: 'A')).map((m) => m.text), [
        'a prior turn',
        'previous answer',
        'add 12 PC',
        'later answer',
      ]);
      expect(
        (await mem.recentChat(conversation: 'B')).single.text,
        'another chat',
      );
      final fork = await mem.recentChat(conversation: 'branch');
      expect(fork.take(2).map((m) => m.text), [
        'a prior turn',
        'previous answer',
      ]);
      expect(fork.last.text, contains('Simulator changes'));
      final current = SessionState.decode(await mem.sessionStateJson('branch'));
      final restored = NetworkIntent.fromJson(
        jsonDecode(current.intentJson) as Map<String, dynamic>,
      );
      expect(current.project, 'branch');
      expect(current.artifactPath, isEmpty);
      expect(current.requestOutcomeJson, isEmpty);
      expect(restored.nodes.where((n) => n.type == 'pc'), hasLength(4));
      expect(restored.projectName, 'branch');
      await expectLater(
        mem.forkBeforeChatMessage('A', anchor, 'branch'),
        throwsA(anything),
      );
      expect((await mem.recentChat(conversation: 'branch')), hasLength(3));
      await mem.clearChat(conversation: 'A');
      expect(await mem.hasChatPlanCheckpoint('A', anchor), isFalse);
      expect((await mem.recentChat(conversation: 'branch')), hasLength(3));
    },
  );

  test(
    'existing production schema opens without fabricated checkpoints',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-old-no-checkpoint');
      addTearDown(() async => dir.delete(recursive: true));
      final path = '${dir.path}/legacy.db';
      final old = await MemoryService.openStoreForTest(path);
      await old.execute('DROP TRIGGER delete_chat_plan_checkpoint');
      await old.execute('DROP TABLE chat_plan_checkpoint');
      final id = await MemoryService(
        injected: old,
      ).logChat(_turn('user', 'legacy request'), conversation: 'legacy');
      await old.close();

      final db = await MemoryService.openStoreForTest(path);
      addTearDown(db.close);
      final mem = MemoryService(injected: db);
      expect((await mem.recentChat(conversation: 'legacy')).single.id, id);
      expect(await mem.hasChatPlanCheckpoint('legacy', id), isFalse);
      final freshId = await mem.logChat(
        _turn('user', 'new request'),
        conversation: 'legacy',
      );
      await mem.saveChatPlanCheckpoint(
        'legacy',
        freshId,
        SessionState().encode(),
      );
      expect(await mem.hasChatPlanCheckpoint('legacy', freshId), isTrue);
    },
  );

  test('checkpoint retention prunes snapshots without pruning chat', () async {
    final mem = await fresh();
    final ids = <int>[];
    for (var i = 0; i < 42; i++) {
      final id = await mem.logChat(
        _turn('user', 'request $i'),
        conversation: 'lots',
      );
      ids.add(id);
      await mem.saveChatPlanCheckpoint('lots', id, SessionState().encode());
    }
    expect(await mem.hasChatPlanCheckpoint('lots', ids[1]), isFalse);
    expect(await mem.hasChatPlanCheckpoint('lots', ids[2]), isTrue);
    expect(await mem.hasChatPlanCheckpoint('lots', ids.last), isTrue);
    expect(await mem.recentChat(conversation: 'lots'), hasLength(42));
  });

  test(
    'local undo is scoped, rejects stale previews and keeps all messages on reopen',
    () async {
      final mem = await fresh();
      const project = 'edited';
      final old = NetworkIntent.parseSimple(
        project,
        '1 router, 1 switch and 4 PCs',
      );
      final next = NetworkIntent.parseSimple(
        project,
        '1 router, 1 switch and 6 PCs',
      );
      NetworkIntent stale = NetworkIntent.parseSimple(
        project,
        '1 router, 1 switch and 8 PCs',
      );
      final turn = _turn('user', 'add 2 PCs');
      final id = await mem.logChat(turn, conversation: project);
      await mem.logChat(
        _turn('model', 'Two new endpoints'),
        conversation: project,
      );
      await mem.saveChatPlanCheckpoint(
        project,
        id,
        SessionState(
          project: project,
          intentJson: jsonEncode(old.toPlannerJson()),
          lastBrief: 'before',
        ).encode(),
      );
      Future<void> save(
        NetworkIntent current,
        NetworkIntent candidate, {
        String disposition = 'commit',
      }) => mem.setSessionState(
        project,
        SessionState(
          project: project,
          intentJson: jsonEncode(current.toPlannerJson()),
          requestOutcomeTurnCreatedAt: turn.createdAt,
          requestOutcomeJson: jsonEncode({
            'candidatePlan': candidate.toPlannerJson(),
            'disposition': disposition,
          }),
          artifactPath: 'never-touch.pkt',
        ).encode(),
      );

      await save(next, next, disposition: 'ask');
      expect(
        await mem.latestLocalPlanDiff(project, id),
        isNull,
        reason: 'a pending candidate is not an applied edit',
      );
      await save(next, next);
      final diff = (await mem.latestLocalPlanDiff(project, id))!;
      expect(diff.lines.join('\n'), contains('Devices added (2): PC5, PC6'));
      expect(diff.lines.join('\n'), contains('Links added (2)'));
      expect(diff.lines, contains('IP addresses updated'));
      expect(await mem.latestLocalPlanDiff('elsewhere', id), isNull);
      expect(await mem.undoLatestLocalChatPlan('elsewhere', id, diff), isFalse);
      await save(stale, next);
      expect(
        await mem.undoLatestLocalChatPlan(project, id, diff),
        isFalse,
        reason: 'newer external/manual plan is not the reviewed local edit',
      );
      await save(next, next);

      final db = mem.databaseForTest!;
      await db.execute(
        "CREATE TRIGGER fail_undo_receipt BEFORE INSERT ON chat WHEN NEW.role = 'system' BEGIN SELECT RAISE(ABORT, 'synthetic receipt failure'); END",
      );
      await expectLater(
        mem.undoLatestLocalChatPlan(project, id, diff),
        throwsA(anything),
      );
      await db.execute('DROP TRIGGER fail_undo_receipt');
      expect(
        SessionState.decode(await mem.sessionStateJson(project)).artifactPath,
        'never-touch.pkt',
        reason: 'failed receipt rolls back local state too',
      );

      expect(await mem.undoLatestLocalChatPlan(project, id, diff), isTrue);
      final reopened = MemoryService(injected: db);
      final saved = SessionState.decode(
        await reopened.sessionStateJson(project),
      );
      expect(saved.intentJson, jsonEncode(old.toPlannerJson()));
      expect(
        saved.artifactPath,
        isEmpty,
        reason: 'old runnable file evidence is not restored',
      );
      expect(saved.requestOutcomeJson, isEmpty);
      final log = await reopened.recentChat(conversation: project);
      expect(log.map((m) => m.role), ['user', 'model', 'system']);
      expect(log.last.text, contains('external files'));
      expect(
        await reopened.undoLatestLocalChatPlan(project, id, diff),
        isFalse,
        reason: 'one-level undo cannot apply twice',
      );
      expect(
        await reopened.hasChatPlanCheckpoint(project, id),
        isTrue,
        reason: 'fork-revert remains available',
      );
    },
  );

  test('undo refuses a prior edit once a newer user turn arrives', () async {
    final mem = await fresh();
    final turn = _turn('user', 'start a network');
    final id = await mem.logChat(turn, conversation: 'network');
    final current = NetworkIntent.parseSimple(
      'network',
      '1 router, 1 switch and 1 PC',
    );
    await mem.saveChatPlanCheckpoint(
      'network',
      id,
      SessionState(project: 'network').encode(),
    );
    await mem.setSessionState(
      'network',
      SessionState(
        project: 'network',
        intentJson: jsonEncode(current.toPlannerJson()),
        requestOutcomeJson: jsonEncode({
          'candidatePlan': current.toPlannerJson(),
          'disposition': 'commit',
        }),
        requestOutcomeTurnCreatedAt: turn.createdAt,
      ).encode(),
    );
    final review = (await mem.latestLocalPlanDiff('network', id))!;
    await mem.logChat(
      _turn('user', 'what is an IP address?'),
      conversation: 'network',
    );
    expect(await mem.undoLatestLocalChatPlan('network', id, review), isFalse);
  });

  group('conversation records', () {
    test('a conversation keeps its title, project and summary', () async {
      final mem = await fresh();
      await mem.logChat(
        _turn('user', 'can PC1 reach Server0?'),
        conversation: 'chi',
      );
      await mem.ensureConversation('chi', project: 'office-network.pkt');
      await mem.renameConversation('chi', 'PC1 Gateway Problem');
      await mem.setConversationSummary('chi', 'the user asked about PC1');

      final listed = (await mem.conversations()).single;
      expect(listed['id'], 'chi');
      expect(listed['title'], 'PC1 Gateway Problem');
      expect(listed['project'], 'office-network.pkt');
      expect(listed['summary'], 'the user asked about PC1');

      final meta = await mem.conversationMeta('chi');
      expect(meta!['title'], 'PC1 Gateway Problem');
      expect(await mem.conversationSummary('chi'), 'the user asked about PC1');
    });

    test('without a stored title the first thing said is the title', () async {
      final mem = await fresh();
      await mem.logChat(
        _turn('user', 'why is the trunk down?'),
        conversation: 'beta',
      );
      expect(
        (await mem.conversations()).single['title'],
        'why is the trunk down?',
      );
    });

    test('a rename is not overwritten by a later automatic title', () async {
      final mem = await fresh();
      await mem.ensureConversation('chi', title: '');
      await mem.renameConversation('chi', 'My own name');
      await mem.ensureConversation('chi', title: 'Generated Title');
      expect((await mem.conversationMeta('chi'))!['title'], 'My own name');
    });

    test('search finds a chat by a device named mid-conversation', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'hello there'), conversation: 'alpha');
      await mem.logChat(
        _turn('user', 'R7 has no route to the core'),
        conversation: 'beta',
      );

      final hits = await mem.conversations(query: 'R7');
      expect(hits.map((c) => c['id']).toList(), ['beta']);
      expect(await mem.conversations(query: 'nothing-like-this'), isEmpty);
      // A title search works too, without any message text matching.
      await mem.renameConversation('alpha', 'Office analysis');
      final byTitle = await mem.conversations(query: 'office');
      expect(byTitle.map((c) => c['id']).toList(), ['alpha']);
    });

    test('the sidebar can group by time', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'a question'), conversation: 'alpha');
      final chat = (await mem.conversations()).single;
      expect(chat['at'], isA<int>());
      expect(chat['at'], greaterThan(0));
    });

    test(
      'deleting a conversation takes its state and its change log',
      () async {
        final mem = await fresh();
        await mem.logChat(_turn('user', 'x'), conversation: 'alpha');
        await mem.setSessionState('alpha', '{"project":"lab"}');
        await mem.logChange(
          conversation: 'alpha',
          device: 'R1',
          interface: 'g0/0',
          field: 'ipAddress',
          oldValue: '10.0.0.1/30',
          newValue: '10.0.0.9/30',
        );

        await mem.clearChat(conversation: 'alpha');
        expect(await mem.recentChat(conversation: 'alpha'), isEmpty);
        expect(await mem.conversationMeta('alpha'), isNull);
        expect(await mem.recentChanges(conversation: 'alpha'), isEmpty);
        expect(await mem.conversations(), isEmpty);
      },
    );

    test('a corrupt state blob reads as an empty state, not a crash', () async {
      final mem = await fresh();
      await mem.setSessionState('alpha', '{not json');
      expect(await mem.sessionStateJson('alpha'), '{not json');
    });

    test('a store with no database is inert instead of throwing', () async {
      final mem = MemoryService();
      expect(await mem.conversationMeta('x'), isNull);
      expect(await mem.recentChanges(), isEmpty);
      expect(await mem.lastChange(), isNull);
      await mem.setSessionState('x', '{}');
      expect(await mem.conversations(), isEmpty);
    });
  });

  group('truncation rewrites history in place', () {
    // The store side of "Answer again" / "Edit and resend": the turn a
    // rewrite starts from and everything after it must be gone from SQLite,
    // or the next reload grows the abandoned branch straight back.
    test(
      'cuts a turn and everything after it, in that conversation only',
      () async {
        final mem = await fresh();
        final first = await mem.logChat(
          _turn('user', 'why is the trunk down?'),
          conversation: 'chi',
        );
        await mem.logChat(
          _turn('model', 'SW1 f0/1 is not trunking.'),
          conversation: 'chi',
        );
        await mem.logChat(
          _turn('user', 'a different chat'),
          conversation: 'other',
        );

        final removed = await mem.deleteChatFrom('chi', fromId: first);
        expect(removed, 2);
        expect(await mem.recentChat(conversation: 'chi'), isEmpty);
        expect(
          (await mem.recentChat(conversation: 'other')).single.text,
          'a different chat',
        );
      },
    );

    test('a mid-transcript cut keeps the turns before it', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'kept'), conversation: 'chi');
      final second = await mem.logChat(
        _turn('user', 'cut from here'),
        conversation: 'chi',
      );
      await mem.logChat(_turn('model', 'and its answer'), conversation: 'chi');

      final removed = await mem.deleteChatFrom('chi', fromId: second);
      expect(removed, 2);
      expect((await mem.recentChat(conversation: 'chi')).map((m) => m.text), [
        'kept',
      ]);
    });

    test(
      'a fromId that is not a row of this conversation deletes nothing',
      () async {
        final mem = await fresh();
        final foreign = await mem.logChat(
          _turn('user', 'mine'),
          conversation: 'other',
        );
        await mem.logChat(_turn('user', 'a'), conversation: 'chi');
        await mem.logChat(_turn('model', 'b'), conversation: 'chi');

        // id >= ? across conversations would cut into whatever was logged
        // after it; a foreign id must be a no-op, not a wipe.
        expect(await mem.deleteChatFrom('chi', fromId: foreign), 0);
        expect(await mem.recentChat(conversation: 'chi'), hasLength(2));
        expect(await mem.recentChat(conversation: 'other'), hasLength(1));
      },
    );

    test(
      'a turn created this session (no row id) is cut by what was written',
      () async {
        final mem = await fresh();
        await mem.logChat(_turn('user', 'kept'), conversation: 'chi');
        final stamp = DateTime.now().toIso8601String();
        await mem.logChat(
          ChatMessage(role: 'user', text: 'edited turn', createdAt: stamp),
          conversation: 'chi',
        );
        await mem.logChat(
          ChatMessage(role: 'model', text: 'answer', createdAt: stamp),
          conversation: 'chi',
        );

        final removed = await mem.deleteChatFrom(
          'chi',
          fromCreatedAt: stamp,
          fromRole: 'user',
          fromText: 'edited turn',
        );
        expect(removed, 2);
        expect((await mem.recentChat(conversation: 'chi')).single.text, 'kept');
      },
    );

    test('an empty conversation name deletes nothing at all', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'a'), conversation: 'chi');

      // An unnamed cut once meant "every transcript"; an empty name must
      // never delete anything.
      expect(await mem.deleteChatFrom(''), 0);
      expect(await mem.deleteChatFrom('   '), 0);
      expect(await mem.recentChat(conversation: 'chi'), hasLength(1));
    });

    test('an anchor that matches no row deletes nothing', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'a'), conversation: 'chi');
      await mem.logChat(_turn('model', 'b'), conversation: 'chi');

      expect(
        await mem.deleteChatFrom(
          'chi',
          fromCreatedAt: '2020-01-01T00:00:00.000',
          fromRole: 'user',
          fromText: 'never said',
        ),
        0,
      );
      expect(await mem.deleteChatFrom('chi', fromId: 99999), 0);
      expect(await mem.recentChat(conversation: 'chi'), hasLength(2));
    });
  });

  group('the change log makes undo a lookup', () {
    test(
      'TEST 5: the newest change to a named device is found exactly',
      () async {
        final mem = await fresh();
        await mem.logChange(
          conversation: 'chi',
          device: 'R1',
          interface: 'g0/0',
          field: 'ipAddress',
          oldValue: '10.0.0.1/30',
          newValue: '10.0.0.2/30',
        );
        final id = await mem.logChange(
          conversation: 'chi',
          device: 'R1',
          interface: 'g0/0',
          field: 'ipAddress',
          oldValue: '10.0.0.2/30',
          newValue: '10.0.0.254/24',
        );
        await mem.logChange(
          conversation: 'chi',
          device: 'R2',
          interface: 'g0/0',
          field: 'ipAddress',
          oldValue: '10.0.1.1/30',
          newValue: '10.0.1.2/30',
        );

        final aboutR1 = await mem.lastChange(conversation: 'chi', device: 'R1');
        expect(
          aboutR1!['actionId'],
          id,
          reason: 'the newest change to R1, not the newest change overall',
        );
        expect(aboutR1['oldValue'], '10.0.0.2/30');
        expect(aboutR1['newValue'], '10.0.0.254/24');
        expect(aboutR1['interface'], 'g0/0');

        // "undo that" with no device named means the most recent change.
        final last = await mem.lastChange(conversation: 'chi');
        expect(last!['device'], 'R2');
      },
    );

    test('an undone change is not offered again', () async {
      final mem = await fresh();
      final first = await mem.logChange(
        conversation: 'chi',
        device: 'R1',
        field: 'ipAddress',
        oldValue: 'a',
        newValue: 'b',
      );
      await mem.logChange(
        conversation: 'chi',
        device: 'R1',
        field: 'ipAddress',
        oldValue: 'b',
        newValue: 'c',
      );
      await mem.markChangeUndone(first);
      final next = await mem.lastChange(conversation: 'chi', device: 'R1');
      expect(next!['newValue'], 'c');
      final restored = await mem.recentChanges(
        conversation: 'chi',
        device: 'R1',
      );
      expect((restored.last['undoneAt'] ?? '').toString(), isNotEmpty);
    });

    test('changes are scoped to their conversation', () async {
      final mem = await fresh();
      await mem.logChange(
        conversation: 'alpha',
        device: 'R1',
        field: 'ipAddress',
        oldValue: 'a',
        newValue: 'b',
      );
      expect(await mem.lastChange(conversation: 'beta'), isNull);
      expect((await mem.lastChange(conversation: 'alpha'))!['device'], 'R1');
    });
  });

  group('generated titles say what the chat is about', () {
    test('a topic dominates', () {
      expect(
        ConversationTitles.generate('why is OSPF not forming?'),
        'OSPF Troubleshooting',
      );
      expect(
        ConversationTitles.generate('the VLAN trunk is down'),
        'VLAN Troubleshooting',
      );
    });

    test('a device and a topic together read like a problem', () {
      expect(
        ConversationTitles.generate('PC1 has the wrong default gateway'),
        'PC1 Gateway Problem',
      );
    });

    test('a named project is the subject', () {
      expect(
        ConversationTitles.generate('analyze office-network.pkt please'),
        contains('Network Analysis'),
      );
    });

    test('otherwise the user words are used, cut on a word boundary', () {
      final title = ConversationTitles.generate(
        'please explain how the branch router forwards traffic to the '
        'internet in this lab',
      );
      expect(title.length, lessThanOrEqualTo(60));
      expect(title, isNot(startsWith('please')));
      expect(title.endsWith('...'), isTrue);
    });

    test('a greeting does not become a title', () {
      expect(ConversationTitles.generate(''), 'New chat');
    });
  });
}
