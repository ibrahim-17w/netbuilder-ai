import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<({MemoryService mem, Database db})> freshDb() async {
    final dir = await Directory.systemTemp.createTemp('nb-fts-test');
    addTearDown(() async {
      UnifiedKnowledgeIndex.clearDynamic();
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
    await MemoryService.createSchema(db);
    final mem = MemoryService(injected: db);
    await mem.syncKnowledgeIndex();
    return (mem: mem, db: db);
  }

  test(
    'FTS5 creates and indexes topic, playbook, fact, offline_kb, and advisor corpora',
    () async {
      final env = await freshDb();
      expect(
        UnifiedKnowledgeStore.fts5Available,
        isTrue,
        reason: 'sqflite_common_ffi must support SQLite FTS5',
      );

      final kinds = <String>{
        for (final doc in UnifiedKnowledgeIndex.staticDocs) doc.kind,
      };
      expect(
        kinds,
        containsAll(['topic', 'playbook', 'fact', 'offline_kb', 'advisor']),
      );

      final ospfHits = await UnifiedKnowledgeStore.searchFts(
        env.db,
        'ospf neighbor adjacency',
        limit: 5,
      );
      expect(ospfHits, isNotEmpty);

      final kbHits = await UnifiedKnowledgeStore.searchFts(
        env.db,
        'vlan trunk allowed',
        kinds: const {'offline_kb', 'topic', 'playbook'},
        limit: 5,
      );
      expect(kbHits, isNotEmpty);
    },
  );

  test(
    'teachOpenQuestion & saveLookupAnswer sync to FTS5, remove queue row, and answer paraphrases offline',
    () async {
      final env = await freshDb();
      await env.mem.recordOpenQuestion(
        'what is our contoso branch naming convention',
      );
      expect(await env.mem.openQuestions(), hasLength(1));

      await env.mem.teachOpenQuestion(
        question: 'what is our contoso branch naming convention',
        topic: 'contoso branch naming convention',
        answer:
            'Contoso branch appliances follow identifier contoso-edge-07 '
            'paired with building floor codes.',
      );

      expect(await env.mem.openQuestions(), isEmpty);

      // Search via SQLite FTS5
      final ftsHits = await UnifiedKnowledgeStore.searchFts(
        env.db,
        'contoso branch appliances building floor naming',
        kinds: const {'learned', 'concept'},
        limit: 3,
      );
      expect(ftsHits, isNotEmpty);
      expect(ftsHits.first.body, contains('contoso-edge-07'));

      // Production Chat passes a source-scoped user note to the responder.
      const paraphrase =
          'how are contoso branch appliances named by building floor';
      final concept = await env.mem.retrieveConcepts(paraphrase);
      expect(concept?.known.single.origin, 'user');
      final reply = OfflineAssistantService.reply(
        rawText: paraphrase,
        normalized: CasualEnglish.normalize(paraphrase),
        target: 'packet-tracer',
        conceptKnowledge: concept,
      );
      expect(reply.text, contains('contoso-edge-07'));
      expect(reply.text, contains('not independently verified'));
      expect(reply.intent, 'learned');

      // Web lookup saves answer, removes queue item, and becomes searchable
      await env.mem.recordOpenQuestion('what is srv6 network programming');
      expect(await env.mem.openQuestions(), hasLength(1));
      await env.mem.saveLookupAnswer(
        question: 'what is srv6 network programming',
        topic: 'SRv6 network programming',
        answer:
            'SRv6 encodes segment routing instructions directly in IPv6 128-bit '
            'addresses using the Segment Routing Header (SRH).',
        source: 'IETF Datatracker',
        sourceUrl: 'https://datatracker.ietf.org/doc/rfc8986/',
      );
      expect(
        await env.mem.openQuestions(),
        isEmpty,
        reason: 'saving a lookup answer clears the matching open_question row',
      );

      final srv6Hits = await UnifiedKnowledgeStore.searchFts(
        env.db,
        'segment routing header ipv6 srh srv6',
        kinds: const {'learned', 'concept'},
        limit: 3,
      );
      expect(srv6Hits, isNotEmpty);
      expect(srv6Hits.first.body, contains('Segment Routing Header'));
      const webParaphrase =
          'explain the SRv6 network programming segment routing header';
      expect(await env.mem.bestLearnedAnswer(webParaphrase), isNull);
      final grounded = await env.mem.retrieveConcepts(webParaphrase);
      expect(
        grounded?.known.where((note) => note.origin == 'web') ?? [],
        isEmpty,
        reason: 'a searchable web result does not become trusted grounding',
      );
    },
  );

  test(
    'deleteConcept, forgetLearnedAnswer, and clearConcepts remove entries from FTS5 and mirror',
    () async {
      final env = await freshDb();
      await env.mem.teachOpenQuestion(
        question: 'what is bfd echo mode',
        topic: 'bfd echo',
        answer:
            'BFD echo mode loops packets back through the remote forwarding plane '
            'so sub-second link failure detection stays in hardware.',
      );

      expect(
        UnifiedKnowledgeIndex.search(
          'bfd echo mode loops',
          kinds: const {'learned', 'concept'},
        ),
        isNotEmpty,
      );

      final learned = await env.mem.allLearnedAnswers();
      for (final row in learned) {
        await env.mem.forgetLearnedAnswer((row['id'] as num).toInt());
      }
      await env.mem.clearConcepts();

      expect(
        UnifiedKnowledgeIndex.search(
          'bfd echo mode loops',
          kinds: const {'learned', 'concept'},
        ),
        isEmpty,
      );
      final ftsAfter = await UnifiedKnowledgeStore.searchFts(
        env.db,
        'bfd echo mode loops',
        kinds: const {'learned', 'concept'},
      );
      expect(ftsAfter, isEmpty);
    },
  );
}
