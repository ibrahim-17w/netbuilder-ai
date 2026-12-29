import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:net_builder/widgets/conversation_sidebar.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The perf pass over the memory/knowledge stack, pinned behaviourally:
/// the single-query conversation list, the throttled chat prune, the
/// incremental (single-row) FTS syncs, the cached in-memory index, and the
/// debounced sidebar search. Each test asserts the user-visible contract
/// the optimisation must not change, plus the one observable difference
/// each optimisation is allowed to make (prune timing, debounce timing).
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
    final dir = await Directory.systemTemp.createTemp('nb-perf-test');
    addTearDown(() async {
      UnifiedKnowledgeIndex.clearDynamic();
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/store.db');
    await MemoryService.createSchema(db);
    return MemoryService(injected: db);
  }

  Future<int> chatCount(MemoryService mem) async {
    final rows = await mem.databaseForTest!.rawQuery(
      'SELECT COUNT(*) AS n FROM chat',
    );
    return (rows.single['n'] as num).toInt();
  }

  group('conversations() single query', () {
    test(
      'titles: stored wins, else first non-empty user turn, else New chat',
      () async {
        final mem = await fresh();
        // Model speech and an empty user turn must be skipped: the title
        // is the first thing the USER actually said.
        await mem.logChat(_turn('model', 'a greeting'), conversation: 'a');
        await mem.logChat(_turn('user', ''), conversation: 'a');
        await mem.logChat(
          _turn('user', '  why   is the trunk\ndown? '),
          conversation: 'a',
        );
        await mem.logChat(_turn('user', 'later turn'), conversation: 'a');
        // Only model turns: no user words to title it by.
        await mem.logChat(_turn('model', 'only model'), conversation: 'b');
        // A stored/renamed title beats the first message.
        await mem.logChat(_turn('user', 'first words'), conversation: 'c');
        await mem.renameConversation('c', 'Stored Title');

        final byId = {for (final c in await mem.conversations()) c['id']: c};
        expect(byId['a']!['title'], 'why is the trunk down?');
        expect(byId['a']!['messages'], 4);
        expect(byId['b']!['title'], 'New chat');
        expect(byId['c']!['title'], 'Stored Title');
        // Newest conversation first, as before.
        expect((await mem.conversations()).map((c) => c['id']).toList(), [
          'c',
          'b',
          'a',
        ]);
      },
    );

    test('search and limit still apply over the joined query', () async {
      final mem = await fresh();
      await mem.logChat(_turn('user', 'hello there'), conversation: 'alpha');
      await mem.logChat(
        _turn('user', 'R7 has no route to the core'),
        conversation: 'beta',
      );
      await mem.renameConversation('alpha', 'Office analysis');

      final byText = await mem.conversations(query: 'core');
      expect(byText.map((c) => c['id']).toList(), ['beta']);
      final byTitle = await mem.conversations(query: 'office');
      expect(byTitle.map((c) => c['id']).toList(), ['alpha']);
      expect(await mem.conversations(query: 'nothing-like-this'), isEmpty);
      expect(await mem.conversations(limit: 1), hasLength(1));
    });
  });

  group('_pruneChat is throttled', () {
    test(
      'prunes on the first insert after launch, then at most every 50',
      () async {
        final mem = await fresh();
        final db = mem.databaseForTest!;
        // Seed an already-over-limit store directly (the state a long
        // history is in before the first post-launch insert).
        final stamp = DateTime.now().toIso8601String();
        final batch = db.batch();
        for (var i = 0; i < MemoryService.chatRetention + 100; i++) {
          batch.insert('chat', {
            'conversation': 'seed',
            'role': 'user',
            'text': 'seed $i',
            'createdAt': stamp,
          });
        }
        await batch.commit(noResult: true);
        expect(await chatCount(mem), MemoryService.chatRetention + 100);

        // First insert after launch: the primed counter prunes straight
        // back to the retention limit (never below it).
        await mem.logChat(_turn('user', 'one'), conversation: 'seed');
        expect(await chatCount(mem), MemoryService.chatRetention);

        // The next 49 inserts do not prune: the table drifts over the
        // limit by exactly those rows instead of paying a whole-table
        // delete per message.
        for (var i = 0; i < 49; i++) {
          await mem.logChat(_turn('user', 'filler $i'), conversation: 'seed');
        }
        expect(await chatCount(mem), MemoryService.chatRetention + 49);

        // The 50th insert since the prune runs it again.
        await mem.logChat(_turn('user', 'filler 49'), conversation: 'seed');
        expect(await chatCount(mem), MemoryService.chatRetention);
        // ...and the newest turns are the ones that survive.
        final recent = await mem.recentChat(conversation: 'seed');
        expect(recent.last.text, 'filler 49');
      },
    );

    test('a small store is never pruned below what it holds', () async {
      final mem = await fresh();
      for (var i = 0; i < 60; i++) {
        await mem.logChat(_turn('user', 'm$i'), conversation: 'small');
      }
      expect(await chatCount(mem), 60);
    });
  });

  group('incremental knowledge sync', () {
    test('updateConcept re-indexes only that concept; forget/delete remove '
        'only their own doc', () async {
      final mem = await fresh();
      final db = mem.databaseForTest!;
      await mem.teachOpenQuestion(
        question: 'what is bfd echo mode',
        topic: 'bfd echo',
        answer:
            'BFD echo mode loops packets back contoso-edge-07 style so '
            'sub-second link failure detection stays in hardware.',
      );
      await mem.saveConcept(
        concept: 'zorblax',
        answer: 'Zorblax routing uses alphaquark table lookups.',
      );

      Future<List<UnifiedKnowledgeHit>> fts(String q, String kind) =>
          UnifiedKnowledgeStore.searchFts(db, q, kinds: {kind}, limit: 3);

      expect(await fts('alphaquark table lookups', 'concept'), isNotEmpty);
      expect(await fts('contoso-edge-07', 'learned'), isNotEmpty);

      // Editing the concept replaces its doc: the old words stop matching
      // and the new ones match, without touching the learned tier.
      final zorblax = (await mem.allConcepts()).singleWhere(
        (c) => c.concept == 'zorblax',
      );
      await mem.updateConcept(
        zorblax.id,
        answer: 'Zorblax routing now uses betaquark summarisation.',
      );
      expect(await fts('alphaquark table lookups', 'concept'), isEmpty);
      expect(
        (await fts('betaquark summarisation', 'concept')).single.body,
        contains('betaquark'),
      );
      expect(await fts('contoso-edge-07', 'learned'), isNotEmpty);

      // Forgetting the learned answer removes only the learned doc; the
      // concept filed from the same teaching still answers.
      final learned = await mem.allLearnedAnswers();
      await mem.forgetLearnedAnswer((learned.single['id'] as num).toInt());
      expect(await fts('contoso-edge-07', 'learned'), isEmpty);
      expect(await fts('contoso-edge-07', 'concept'), isNotEmpty);
      expect(
        UnifiedKnowledgeIndex.search(
          'contoso-edge-07',
          kinds: const {'learned'},
        ),
        isEmpty,
      );

      // Deleting the concept removes only its doc.
      final bfd = (await mem.allConcepts()).firstWhere(
        (c) => c.concept == 'bfd echo',
      );
      await mem.deleteConcept(bfd.id);
      expect(await fts('contoso-edge-07', 'concept'), isEmpty);
      expect(
        UnifiedKnowledgeIndex.search(
          'betaquark summarisation',
          kinds: const {'concept'},
        ),
        isNotEmpty,
        reason: 'the unrelated concept survives a single-row delete',
      );
    });

    test('learnAnswer indexes its learned row without a full sync', () async {
      final mem = await fresh();
      final db = mem.databaseForTest!;
      // No syncKnowledgeIndex() call: the write itself must leave the row
      // searchable in both the FTS store and the in-memory mirror.
      await mem.learnAnswer(
        question: 'what is a trunk port',
        answer:
            'A trunk port carries multiple VLANs over one link - tag '
            'frames with 802.1Q on both ends, and configure it with '
            'switchport mode trunk.',
        source: 'gemini',
      );
      final ftsHits = await UnifiedKnowledgeStore.searchFts(
        db,
        'trunk port carries multiple VLANs',
        kinds: const {'learned'},
        limit: 3,
      );
      expect(ftsHits, isNotEmpty);
      expect(
        UnifiedKnowledgeIndex.search(
          'trunk port carries multiple VLANs',
          kinds: const {'learned'},
        ),
        isNotEmpty,
      );

      // An agreeing repeat updates one draft without verifying it.
      await mem.learnAnswer(
        question: 'what is a trunk port',
        answer:
            'A trunk port carries multiple VLANs across a single link - '
            'tag the frames with 802.1Q on both ends, then set switchport '
            'mode trunk.',
        source: 'openai',
      );
      expect(await mem.bestLearnedAnswer('what is a trunk port'), isNull);
      final draft = (await mem.allLearnedAnswers()).single;
      expect(draft['seenCount'], 2);
      expect(draft['confirmed'], 0);
      final learnedDocs = UnifiedKnowledgeIndex.allDocs(
        kinds: const {'learned'},
      ).where((d) => d.docId == 'learned:${draft['id']}');
      expect(learnedDocs, hasLength(1));
      expect(learnedDocs.single.verified, isFalse);
    });
  });

  group('UnifiedKnowledgeIndex cached search', () {
    setUp(() => UnifiedKnowledgeIndex.clearDynamic());

    test('repeated searches are stable and dynamic edits invalidate', () {
      List<String> ids(List<UnifiedKnowledgeHit> hits) => [
        for (final h in hits) h.docId,
      ];

      final first = UnifiedKnowledgeIndex.search('ospf neighbor adjacency');
      expect(first, isNotEmpty);
      // Second search runs entirely off the cached static index.
      final second = UnifiedKnowledgeIndex.search('ospf neighbor adjacency');
      expect(ids(second), ids(first));

      UnifiedKnowledgeIndex.upsertDynamicDoc(
        const UnifiedKnowledgeDoc(
          docId: 'learned:99',
          kind: 'learned',
          title: 'Zorblax field notes',
          body: 'zorblax quixotically routes packets at dawn',
        ),
      );
      expect(
        ids(
          UnifiedKnowledgeIndex.search(
            'zorblax quixotically',
            kinds: const {'learned'},
          ),
        ),
        ['learned:99'],
      );

      // Replacing the same doc must drop the old tokens from the cache.
      // ('quixotically' was body-only; the title still names Zorblax, so
      // that word alone would - correctly - still match.)
      UnifiedKnowledgeIndex.upsertDynamicDoc(
        const UnifiedKnowledgeDoc(
          docId: 'learned:99',
          kind: 'learned',
          title: 'Zorblax field notes',
          body: 'quietly parked for the winter',
        ),
      );
      expect(
        UnifiedKnowledgeIndex.search('quixotically', kinds: const {'learned'}),
        isEmpty,
      );

      UnifiedKnowledgeIndex.removeDynamicDoc('learned:99');
      expect(
        UnifiedKnowledgeIndex.search(
          'zorblax field notes',
          kinds: const {'learned'},
        ),
        isEmpty,
      );
      // Static search is unaffected by the dynamic churn.
      expect(
        ids(UnifiedKnowledgeIndex.search('ospf neighbor adjacency')),
        ids(first),
      );
    });
  });

  group('ConversationSidebar search debounce', () {
    testWidgets('onSearch fires once, ~250ms after typing pauses', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationSidebar(
              conversations: const [],
              activeId: '',
              onNewChat: () {},
              onOpen: (_) {},
              onDelete: (_) {},
              onRename: (_, _) {},
              onSearch: calls.add,
              onCollapse: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('Search'));
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'ospf');
      await tester.pump();
      expect(calls, isEmpty, reason: 'no database hit per keystroke');
      await tester.pump(const Duration(milliseconds: 249));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(calls, ['ospf']);

      // Typing again re-arms the timer; only the settled text is sent.
      await tester.enterText(find.byType(TextField), 'ospf vlan');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'ospf vlan trunk');
      await tester.pump(const Duration(milliseconds: 250));
      expect(calls, ['ospf', 'ospf vlan trunk']);

      // Clearing cancels any pending query and fires immediately.
      await tester.enterText(find.byType(TextField), 'pending query');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(calls, ['ospf', 'ospf vlan trunk', '']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, ['ospf', 'ospf vlan trunk', '']);
    });
  });
}
