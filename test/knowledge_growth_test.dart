import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/concept_knowledge.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Learning from examples: one taught example answers a different wording,
/// the same thing taught under two spellings stays one concept, and a device
/// named in the standing plan is linked to its own facts.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late MemoryService mem;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('nb-knowledge-growth');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
    await MemoryService.createSchema(db);
    mem = MemoryService(injected: db);
  });

  AssistantReply ask(
    String text, {
    NetworkIntent? plan,
    ConceptRetrieval? concept,
  }) => OfflineAssistantService.reply(
    rawText: text,
    normalized: CasualEnglish.normalize(text),
    target: 'packet-tracer',
    plan: plan,
    conceptKnowledge: concept,
  );

  test('one taught example answers a paraphrase with its provenance', () async {
    await mem.teachOpenQuestion(
      question: 'what is the atlas tunnel profile',
      topic: 'atlas tunnel profile',
      answer:
          'The Atlas tunnel profile is our internal GRE profile; it renews '
          'every 30 days and carries only management traffic.',
    );

    for (final wording in const [
      'explain the atlas tunnel profile',
      'what is the atlas tunnel profile',
      'describe the atlas tunnel profile',
    ]) {
      final concept = await mem.retrieveConcepts(wording);
      expect(concept, isNotNull, reason: wording);
      final reply = ask(wording, concept: concept);
      expect(reply.text, contains('renews every 30 days'), reason: wording);
      expect(
        reply.text,
        contains('From your saved notes (not independently verified).'),
        reason: wording,
      );
    }
  });

  test('two spellings of the same topic stay one concept', () async {
    await mem.teachOpenQuestion(
      question: 'what is dhcp snooping?',
      topic: 'DHCP Snooping',
      answer: 'It separates trusted ports from untrusted ports.',
    );
    await mem.teachOpenQuestion(
      question: 'explain dhcp-snooping',
      topic: 'dhcp-snooping',
      answer: 'It separates trusted ports from untrusted ports.',
    );

    final rows = await mem.allConcepts();
    final matches = rows.where((row) => row.concept == 'dhcp-snooping');
    expect(
      matches,
      hasLength(1),
      reason: 'the canonical name folds the two spellings together',
    );
    expect(
      matches.single.seenCount,
      2,
      reason: 'the second spelling reinforced it',
    );
  });

  test('a plan device is answered by the name it has in the plan', () async {
    final plan = NetworkIntent.parseSimple('chat', '2 routers and 4 pcs');
    expect(plan.nodes, isNotEmpty);
    final name = plan.nodes.first.name;

    final reply = ask('explain $name', plan: plan);
    expect(reply.text, contains(name));
    expect(reply.text.toLowerCase(), contains('plan'));
    expect(reply.text, isNot(contains('not covered')));
  });
}
