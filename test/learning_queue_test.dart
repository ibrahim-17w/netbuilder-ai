import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/learned_answers_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The learning loop, end to end: a real miss lands in the queue, the user
/// teaches the answer, the queue row leaves, and both offline tiers answer
/// afterwards - the exact wording from replay, a paraphrase from concept
/// knowledge. Nothing here leaves the device.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Future<MemoryService> fresh() async {
    final dir = await Directory.systemTemp.createTemp('nb-learning-queue');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/memory.db');
    await MemoryService.createSchema(db);
    return MemoryService(injected: db);
  }

  late MemoryService mem;
  setUp(() async => mem = await fresh());

  AssistantReply ask(String text, {LearnedAnswer? learnedAnswer}) =>
      OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'packet-tracer',
        learnedAnswer: learnedAnswer,
      );

  test(
    'teaching a queued question answers it offline and clears the row',
    () async {
      await mem.recordOpenQuestion('what is dhcp snooping?');
      expect(await mem.openQuestions(), hasLength(1));

      await mem.teachOpenQuestion(
        question: 'what is dhcp snooping?',
        topic: 'dhcp snooping',
        answer:
            'DHCP snooping is a switch feature that separates trusted from '
            'untrusted ports so a rogue server cannot hand out addresses.',
      );

      expect(
        await mem.openQuestions(),
        isEmpty,
        reason: 'the answered question leaves the learning queue',
      );

      final learned = await mem.bestLearnedAnswer('what is dhcp snooping');
      expect(learned, isNotNull);
      expect(learned!.answer, contains('rogue server'));

      // The exact-question replay tier is what the offline chat reads first.
      final replay = ask('what is dhcp snooping', learnedAnswer: learned);
      expect(replay.text, contains('rogue server'));
      expect(replay.text, contains('not independently verified'));

      // The concept tier answers a different wording of the same thing.
      final concept = await mem.retrieveConcepts('explain dhcp snooping');
      expect(concept, isNotNull);
      expect(concept!.known, isNotEmpty);
      expect(concept.known.first.concept, 'dhcp-snooping');
    },
  );

  test('teaching a custom topic keeps the exact question answerable', () async {
    await mem.recordOpenQuestion('what is our company vpn profile');
    await mem.teachOpenQuestion(
      question: 'what is our company vpn profile',
      topic: 'company vpn profile',
      answer:
          'Use the AnyConnect profile named Contoso-Remote on vpn.contoso.test.',
    );
    final learned = await mem.bestLearnedAnswer(
      'what is our company vpn profile',
    );
    expect(learned, isNotNull);
    expect(learned!.answer, contains('Contoso-Remote'));
    expect(
      learned.confirmed,
      isTrue,
      reason: 'a user-taught answer is an authority, not a one-off guess',
    );
    expect(await mem.openQuestions(), isEmpty);
  });

  test(
    'teaching the same question again replaces the answer, not the row',
    () async {
      await mem.recordOpenQuestion('what is a runt frame');
      await mem.teachOpenQuestion(
        question: 'what is a runt frame',
        topic: 'runt frame',
        answer: 'A runt is an Ethernet frame shorter than 64 bytes.',
      );
      await mem.teachOpenQuestion(
        question: 'what is a runt frame',
        topic: 'runt frame',
        answer:
            'A runt is a frame under 64 bytes, usually a collision fragment.',
      );
      final answers = await mem.allLearnedAnswers();
      expect(answers, hasLength(1));
      expect(answers.single['answer'], contains('collision fragment'));
      expect(answers.single['confirmed'], 1);
    },
  );

  test(
    'different wording with the same trailing punctuation is one queue row',
    () async {
      await mem.recordOpenQuestion('What is VXLAN flooding?');
      await mem.teachOpenQuestion(
        question: 'what is vxlan flooding',
        topic: 'vxlan flooding',
        answer: 'Broadcast, unknown unicast and multicast frames flood a VNI.',
      );
      expect(
        await mem.openQuestions(),
        isEmpty,
        reason: 'the queue key ignores case and trailing punctuation',
      );
    },
  );

  test('a scoped lookup stays a sourced draft for review', () async {
    await mem.saveLookupAnswer(
      question: 'what is a network digital twin',
      topic: 'Digital twin',
      answer:
          'A digital twin is a virtual model of the network used to test a '
          'change before it reaches production.',
      source: 'Wikipedia',
      sourceUrl: 'https://en.wikipedia.org/wiki/Digital_twin',
    );
    final learned = await mem.bestLearnedAnswer(
      'what is a network digital twin',
    );
    expect(learned, isNull, reason: 'a web draft is not an offline fact');
    expect(
      (await mem.allLearnedAnswers()).single['answer'],
      contains('virtual model'),
    );
    final concepts = await mem.allConcepts();
    expect(concepts, hasLength(1));
    expect(concepts.single.origin, 'web');
    expect(concepts.single.source, contains('wikipedia.org'));
    expect(concepts.single.verified, isFalse);
  });

  test(
    'dismissing a queued question removes it without teaching anything',
    () async {
      await mem.recordOpenQuestion('what is an svi');
      await mem.dismissOpenQuestion('what is an svi');
      expect(await mem.openQuestions(), isEmpty);
      expect(await mem.bestLearnedAnswer('what is an svi'), isNull);
      expect(await mem.allConcepts(), isEmpty);
    },
  );
}
