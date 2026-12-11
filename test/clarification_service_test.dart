import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:net_builder/models/design_brief.dart';
import 'package:net_builder/models/environment_profile.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/clarification_service.dart';
import 'package:net_builder/services/memory_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<MemoryService> fresh() async {
    final dir = await Directory.systemTemp.createTemp('nb-clarify-test');
    addTearDown(() async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/c.db');
    await MemoryService.createSchema(db);
    return MemoryService(injected: db);
  }

  NetworkIntent plan({int routers = 0, int servers = 0}) {
    final nodes = <NetNode>[
      for (var i = 0; i < routers; i++)
        NetNode(name: 'R${i + 1}', type: 'router'),
      for (var i = 0; i < servers; i++)
        NetNode(name: 'SRV${i + 1}', type: 'server'),
    ];
    return NetworkIntent(projectName: 'lab', nodes: nodes);
  }

  group('neededFor', () {
    test('scale is always asked while it is missing', () {
      final qs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        rememberedQuestionIds: const {},
      );
      expect(qs.map((q) => q.id), contains('scale'));
    });

    test('routing is asked only with 2+ routers in the plan', () {
      final one = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: plan(routers: 1),
        rememberedQuestionIds: const {},
      );
      expect(one.map((q) => q.id), isNot(contains('routing')));

      final two = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: plan(routers: 2),
        rememberedQuestionIds: const {},
      );
      expect(two.map((q) => q.id), contains('routing'));
    });

    test('segmentation is asked with a server or a separating venue', () {
      final withServer = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: plan(servers: 1),
        rememberedQuestionIds: const {},
      );
      expect(withServer.map((q) => q.id), contains('segmentation'));

      final officeVenue = ClarificationService.neededFor(
        brief: const DesignBrief(),
        profile: const EnvironmentProfile(venue: 'office'),
        rememberedQuestionIds: const {},
      );
      expect(officeVenue.map((q) => q.id), contains('segmentation'));

      final homeNoServer = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: plan(),
        profile: const EnvironmentProfile(venue: 'home'),
        rememberedQuestionIds: const {},
      );
      expect(homeNoServer.map((q) => q.id), isNot(contains('segmentation')));
    });

    test('filled slots and remembered ids are never asked again', () {
      final brief = const DesignBrief().withFact(
        DesignBrief.scale,
        const BriefFact(value: '40', display: '40 users'),
      );
      final qs = ClarificationService.neededFor(
        brief: brief,
        plan: plan(routers: 2),
        rememberedQuestionIds: const {'routing'},
      );
      expect(qs.map((q) => q.id), isNot(contains('scale')));
      expect(qs.map((q) => q.id), isNot(contains('routing')));
    });

    test('at most two questions, critical ones first', () {
      final qs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: plan(routers: 2, servers: 1),
        profile: const EnvironmentProfile(venue: 'office'),
        rememberedQuestionIds: const {},
      );
      expect(qs.length, 2);
      expect(qs.first.id, 'scale');
      expect(qs.last.id, 'routing');
    });

    test(
      'explicit PC inventory in the parsed (Arabic) plan does not re-ask scale',
      () {
        const instruction =
            'ابن لي شبكة مكونة من 3 راوترات و2 سويتش و 20 حاسوب';
        final parsed = NetworkIntent.parseSimple('lab', instruction);
        expect(parsed.nodes.where((n) => n.type == 'pc').length, 20);
        final qs = ClarificationService.neededFor(
          brief: const DesignBrief(),
          plan: parsed,
          rememberedQuestionIds: const {},
          instruction: instruction,
        );
        expect(qs.map((q) => q.id), isNot(contains('scale')));
        // Routing was never stated, so it is still legitimately open.
        expect(qs.map((q) => q.id), contains('routing'));
      },
    );

    test('explicit PC inventory on the plan alone does not re-ask scale', () {
      // No instruction text at all: the plan carried in the session is
      // the evidence, whatever language stated the inventory.
      final parsed = NetworkIntent.parseSimple(
        'lab',
        '3 routers, 2 switches, 20 PCs',
      );
      final qs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: parsed,
        rememberedQuestionIds: const {},
      );
      expect(qs.map((q) => q.id), isNot(contains('scale')));
      expect(qs.map((q) => q.id), contains('routing'));

      // Infrastructure alone does NOT settle scale: routers/switches
      // describe the lab, not how many clients it must serve.
      final infraOnly = NetworkIntent.parseSimple(
        'lab',
        '2 routers and 4 switches',
      );
      final infraQs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: infraOnly,
        rememberedQuestionIds: const {},
      );
      expect(infraQs.map((q) => q.id), contains('scale'));
    });

    test('a plan carrying a dynamic protocol does not re-ask routing', () {
      final planned = NetworkIntent(
        projectName: 'lab',
        nodes: const [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'R2', type: 'router'),
        ],
        routing: 'ospf',
      );
      final qs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: planned,
        rememberedQuestionIds: const {},
      );
      expect(qs.map((q) => q.id), isNot(contains('routing')));
    });

    test('a plan that already has VLANs does not re-ask segmentation', () {
      final planned = NetworkIntent(
        projectName: 'lab',
        nodes: const [
          NetNode(name: 'SRV1', type: 'server'),
          NetNode(name: 'SW1', type: 'switch'),
        ],
        vlans: const [10, 20],
      );
      final qs = ClarificationService.neededFor(
        brief: const DesignBrief(),
        plan: planned,
        profile: const EnvironmentProfile(venue: 'office'),
        rememberedQuestionIds: const {},
      );
      expect(qs.map((q) => q.id), isNot(contains('segmentation')));
    });
  });

  group('total scale answers', () {
    test('total phrasing is marked, plain device counts are not', () {
      for (final value in [
        'make them 40 devices',
        'make them 50 devices then',
        '40 devices total',
        'make it 40 devices in total',
        'a total of 40 devices',
      ]) {
        final fact = ClarificationService.resolveAnswer(
          ClarificationService.scaleQuestion,
          value,
        );
        expect(fact, isNotNull, reason: value);
        expect(
          ClarificationService.isTotalScaleFact(fact!),
          isTrue,
          reason: value,
        );
        expect(fact.display, contains('total'), reason: value);
      }

      final plain = ClarificationService.resolveAnswer(
        ClarificationService.scaleQuestion,
        '40 devices',
      )!;
      expect(ClarificationService.isTotalScaleFact(plain), isFalse);
      expect(plain.display, '40 devices');
    });

    test('a total answer recomputes PCs so the whole plan hits the total', () {
      const original = '3 routers, 2 switches, 20 PCs';
      final base = NetworkIntent.parseSimple('office', original);
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.scaleQuestion,
        'make them 40 devices',
      )!;
      final resized = ClarificationService.reconcilePlanWithFact(
        plan: base,
        questionId: DesignBrief.scale,
        fact: fact,
        previousBrief: original,
      );
      expect(resized, isNotNull);
      expect(resized!.nodes.length, 40);
      expect(resized.nodes.where((n) => n.type == 'pc').length, 35);
      expect(resized.nodes.where((n) => n.type == 'router').length, 3);
      expect(resized.nodes.where((n) => n.type == 'switch').length, 2);
    });

    test('a plain scale answer keeps its PC-count semantics', () {
      const original = '3 routers, 2 switches, 20 PCs';
      final base = NetworkIntent.parseSimple('office', original);
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.scaleQuestion,
        '40 devices',
      )!;
      final resized = ClarificationService.reconcilePlanWithFact(
        plan: base,
        questionId: DesignBrief.scale,
        fact: fact,
        previousBrief: original,
      );
      expect(resized!.nodes.where((n) => n.type == 'pc').length, 40);
      expect(resized.nodes.length, 45);
    });

    test('a total at or below the infrastructure count clamps PCs to zero', () {
      const original = '3 routers, 2 switches, 20 PCs';
      final base = NetworkIntent.parseSimple('office', original);
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.scaleQuestion,
        '5 devices total',
      )!;
      final resized = ClarificationService.reconcilePlanWithFact(
        plan: base,
        questionId: DesignBrief.scale,
        fact: fact,
        previousBrief: original,
      );
      expect(resized, isNotNull);
      expect(resized!.nodes.where((n) => n.type == 'pc').length, 0);
      expect(resized.nodes.where((n) => n.type == 'router').length, 3);
      expect(resized.nodes.where((n) => n.type == 'switch').length, 2);
    });
  });

  group('misparse ledger corrections', () {
    test('a changed slot yields a readable ledger entry', () async {
      const original = '3 routers, 2 switches, 20 PCs';
      final base = NetworkIntent.parseSimple('office', original);
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.scaleQuestion,
        'make them 40 devices',
      )!;
      final candidate = ClarificationService.reconcilePlanWithFact(
        plan: base,
        questionId: DesignBrief.scale,
        fact: fact,
        previousBrief: original,
      )!;
      final corrections = ClarificationService.misparseCorrections(
        priorBrief: original,
        basePlan: base,
        candidatePlan: candidate,
        appliedQuestionIds: const ['scale'],
      );
      expect(corrections, hasLength(1));
      expect(corrections.single.slot, 'count:pc');
      expect(corrections.single.original, original);
      expect(corrections.single.understood, contains('20 PCs'));
      expect(corrections.single.corrected, contains('35 PCs'));

      final mem = await fresh();
      for (final correction in corrections) {
        await mem.recordMisparse(
          original: correction.original,
          understood: correction.understood,
          corrected: correction.corrected,
          slot: correction.slot,
          source: correction.source,
        );
      }
      final entries = await mem.misparseLedger();
      expect(entries, hasLength(1));
      expect(entries.single.slot, 'count:pc');
      expect(entries.single.original, original);
      expect(entries.single.corrected, contains('35 PCs'));
    });

    test('an unchanged slot records nothing', () {
      const original = '3 routers, 2 switches, 20 PCs';
      final base = NetworkIntent.parseSimple('office', original);
      final corrections = ClarificationService.misparseCorrections(
        priorBrief: original,
        basePlan: base,
        candidatePlan: base,
        appliedQuestionIds: const ['scale', 'routing', 'segmentation'],
      );
      expect(corrections, isEmpty);
    });

    test(
      'one message answering several slots records one row per slot',
      () async {
        const original = '3 routers, 2 switches, 20 PCs';
        final base = NetworkIntent.parseSimple('office', original);
        var candidate = ClarificationService.reconcilePlanWithFact(
          plan: base,
          questionId: DesignBrief.scale,
          fact: ClarificationService.resolveAnswer(
            ClarificationService.scaleQuestion,
            'make them 40 devices',
          )!,
          previousBrief: original,
        )!;
        candidate = ClarificationService.reconcilePlanWithFact(
          plan: candidate,
          questionId: DesignBrief.routing,
          fact: ClarificationService.resolveAnswer(
            ClarificationService.routingQuestion,
            'OSPF',
          )!,
          previousBrief: original,
        )!;
        candidate = ClarificationService.reconcilePlanWithFact(
          plan: candidate,
          questionId: DesignBrief.segmentation,
          fact: ClarificationService.resolveAnswer(
            ClarificationService.segmentationQuestion,
            'Split into VLANs',
          )!,
          previousBrief: original,
        )!;
        final corrections = ClarificationService.misparseCorrections(
          priorBrief: original,
          basePlan: base,
          candidatePlan: candidate,
          appliedQuestionIds: const ['scale', 'routing', 'segmentation'],
        );
        expect(corrections.map((c) => c.slot), [
          'count:pc',
          'routing',
          'vlan:10',
        ]);
        // Each row's corrected brief carries ONLY its own slot's change,
        // so recording them cannot collapse into a single ledger row.
        final bySlot = {for (final c in corrections) c.slot: c};
        expect(bySlot['count:pc']!.corrected, contains('35 PCs'));
        expect(bySlot['count:pc']!.corrected, contains('routing static'));
        expect(bySlot['routing']!.corrected, contains('routing ospf'));
        expect(bySlot['routing']!.corrected, contains('20 PCs'));
        expect(bySlot['vlan:10']!.corrected, contains('vlan 10'));
        expect(bySlot['vlan:10']!.corrected, contains('20 PCs'));

        final mem = await fresh();
        for (final correction in corrections) {
          await mem.recordMisparse(
            original: correction.original,
            understood: correction.understood,
            corrected: correction.corrected,
            slot: correction.slot,
            source: correction.source,
          );
        }
        final entries = await mem.misparseLedger();
        expect(
          entries.map((e) => e.slot),
          containsAll(['count:pc', 'routing', 'vlan:10']),
        );
        expect(entries, hasLength(3));
      },
    );
  });

  group('resolveAnswer', () {
    test('quick replies map exactly, case-insensitively', () {
      final fact = ClarificationService.resolveAnswer(
        ClarificationService.routingQuestion,
        'ospf',
      );
      expect(fact!.value, 'ospf');
      expect(fact.display, 'OSPF');

      final titled = ClarificationService.resolveAnswer(
        ClarificationService.routingQuestion,
        'Static routes',
      );
      expect(titled!.value, 'static');
    });

    test('free text resolves by keyword', () {
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.scaleQuestion,
          'about 40 users',
        )!.value,
        '40',
      );
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.segmentationQuestion,
          'just one flat network',
        )!.value,
        'none',
      );
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.segmentationQuestion,
          'split into VLANs',
        )!.value,
        'vlans',
      );
    });

    test('negations and gibberish are rejected, not guessed', () {
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.routingQuestion,
          'not static',
        ),
        isNull,
      );
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.scaleQuestion,
          'lots',
        ),
        isNull,
      );
      expect(
        ClarificationService.resolveAnswer(
          ClarificationService.routingQuestion,
          '',
        ),
        isNull,
      );
    });
  });

  group('remembered answers through the store', () {
    test('venue-specific answer wins over a global one', () async {
      final mem = await fresh();
      await mem.rememberClarification('routing', 'static');
      await mem.rememberClarification(
        'routing',
        'ospf',
        venue: 'office',
        scale: 40,
      );
      final office = await ClarificationService.rememberedAnswer(
        questionId: 'routing',
        profile: const EnvironmentProfile(venue: 'office', scale: 40),
        mem: mem,
      );
      expect(office!.value, 'ospf');
      expect(office.origin, BriefSource.remembered);
      expect(office.source, 'remembered from an earlier answer');

      final home = await ClarificationService.rememberedAnswer(
        questionId: 'routing',
        profile: const EnvironmentProfile(venue: 'home'),
        mem: mem,
      );
      expect(
        home!.value,
        'static',
        reason: 'no home answer exists, so the global one applies',
      );
    });

    test('a different venue with no global answer applies nothing', () async {
      final mem = await fresh();
      await mem.rememberClarification('routing', 'ospf', venue: 'office');
      final home = await ClarificationService.rememberedAnswer(
        questionId: 'routing',
        profile: const EnvironmentProfile(venue: 'home'),
        mem: mem,
      );
      expect(home, isNull);
    });

    test('an unresolvable stored answer is not replayed', () async {
      final mem = await fresh();
      await dbInsert(mem, questionId: 'routing', answer: 'the fast one');
      final answer = await ClarificationService.rememberedAnswer(
        questionId: 'routing',
        profile: const EnvironmentProfile(venue: 'office'),
        mem: mem,
      );
      expect(answer, isNull);
    });

    test('forget removes the answer', () async {
      final mem = await fresh();
      await mem.rememberClarification('routing', 'ospf');
      final rows = await mem.clarificationAnswers();
      expect(rows, isNotEmpty);
      await mem.forgetClarification((rows.first['id'] as num).toInt());
      expect(await mem.answerForClarification('routing', null), isNull);
    });
  });

  group('export and clearAll', () {
    test(
      'export carries clarification answers with the current schema version',
      () async {
        final mem = await fresh();
        await mem.rememberClarification('scale', '40', venue: 'office');
        final doc = jsonDecode(await mem.exportJson()) as Map<String, dynamic>;
        expect(doc['schemaVersion'], MemoryService.exportSchemaVersion);
        final rows = (doc['clarificationAnswers'] as List)
            .cast<Map<String, dynamic>>();
        expect(rows, hasLength(1));
        expect(rows.first['question_id'], 'scale');
        expect(rows.first['venue'], 'office');
      },
    );

    test('clearAll forgets clarifications too', () async {
      final mem = await fresh();
      await mem.rememberClarification('scale', '40');
      await mem.clearAll();
      expect(await mem.clarificationAnswers(), isEmpty);
    });
  });
}

/// The store's insert is exposed through [MemoryService.rememberClarification];
/// a raw insert is needed only for the unresolvable-answer case.
Future<void> dbInsert(
  MemoryService mem, {
  required String questionId,
  required String answer,
}) async {
  await (mem.injected!).insert('clarification_answer', {
    'question_id': questionId,
    'answer': answer,
    'venue': '',
    'scale': 0,
    'created_at': DateTime.now().toIso8601String(),
  });
}
