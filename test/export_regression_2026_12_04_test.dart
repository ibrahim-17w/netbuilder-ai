import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/design_brief.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/clarification_service.dart';
import 'package:net_builder/services/layout_intent.dart';
import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/nlu/slots.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  group('Regression suite for 2026-12-04 training export bugs', () {
    test(
      'Bug 1: "Split into VLANs" and "ospf and split to Vlans" do not trigger split layout and reconcile VLANs',
      () {
        expect(LayoutRequest.read('Split into VLANs'), isNull);
        expect(LayoutRequest.read('ospf and split to Vlans'), isNull);
        expect(LayoutRequest.read('split layout into columns'), isNotNull);

        final plan = NetworkIntent.parseSimple(
          'office',
          '20 pcs, 3 switches, 5 routers, 1 server',
        );
        expect(plan.vlans, isEmpty);

        final segAnswer = ClarificationService.resolveAnswer(
          ClarificationService.segmentationQuestion,
          'ospf and split to Vlans',
        );
        expect(segAnswer?.value, 'vlans');

        final updated = ClarificationService.reconcilePlanWithFact(
          plan: plan,
          questionId: DesignBrief.segmentation,
          fact: segAnswer!,
          previousBrief: '20 pcs, 3 switches, 5 routers, 1 server',
        );
        expect(updated, isNotNull);
        expect(updated!.vlans, isNotEmpty);

        final cleared = ClarificationService.reconcilePlanWithFact(
          plan: updated,
          questionId: DesignBrief.segmentation,
          fact: const BriefFact(value: 'none', display: 'one flat network'),
          previousBrief: '',
        );
        expect(cleared, isNotNull);
        expect(cleared!.vlans, isEmpty);
      },
    );

    test(
      'Bug 2: explainPlanRepair explains open clarification questions instead of "Nothing in this plan blocks the build"',
      () {
        final plan = NetworkIntent.parseSimple(
          'office',
          '2 routers, 2 switches, 10 pcs, 1 server',
        );
        final reply = OfflineAssistantService.explainPlanRepair(
          plan: plan,
          target: 'packet-tracer',
          pendingQuestionIds: const ['routing', 'segmentation'],
        );
        expect(reply.intent, 'clarify');
        expect(reply.text, isNot(contains('Nothing in this plan blocks')));
        expect(
          reply.text.toLowerCase(),
          contains('just build it with defaults'),
        );
        expect(reply.quickReplies, contains('Just build it with defaults'));
      },
    );

    test(
      'Bug 3: password digits, aaaa server, spaced colons, and no "and and" prose',
      () {
        const prompt =
            'an office with 20 pc, 3 switches, 5 routers and an aaaa server '
            'name: admin password :568\ndhcp server, http server, OSPF and '
            'split to Vlans';
        final normalized = CasualEnglish.normalize(prompt);
        final slots = BriefSlotPipeline.extract('office', normalized);
        expect(slots.count('pc'), 20);
        expect(slots.count('switch'), 3);
        expect(slots.count('router'), 5);
        expect(slots.count('server'), 1);

        final plan = NetworkIntent.parseSimple('office', normalized);
        expect(plan.nodes.where((n) => n.type == 'server').length, 1);
        expect(plan.security.aaaUsername, 'admin');
        expect(plan.security.aaaAccountPassword, '568');
        expect(plan.routing, 'ospf');

        final reply = OfflineAssistantService.reply(
          rawText: prompt,
          normalized: normalized,
          target: 'packet-tracer',
          plan: plan,
          history: const [],
        );
        expect(reply.text, isNot(contains('and and')));
      },
    );

    test(
      'Bug 5: "How do I enable port security on a switch" returns config commands instead of fault playbook',
      () {
        const q = 'How do I enable port security on a switch';
        final intellect = NetworkingIntellect.answer(q);
        if (intellect != null) {
          expect(
            intellect.text.toLowerCase(),
            isNot(contains('port security is shutting the port')),
          );
        }
        final reply = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
          history: const [],
        );
        expect(reply.text.toLowerCase(), contains('port-security'));
        expect(
          reply.text.toLowerCase(),
          isNot(contains('port security is shutting the port')),
        );
      },
    );

    test(
      'Bug 6: follow-up adding AAA credentials preserves established OSPF routing',
      () {
        const baseBrief =
            '20 pcs, 3 switches, 5 routers, 1 aaa server with ospf';
        final base = NetworkIntent.parseSimple('office', baseBrief);
        expect(base.routing, 'ospf');

        const followUp = 'for the aaa server client name admin password 568';
        final merged = NetworkIntent.followUp(
          previous: base,
          previousBrief: baseBrief,
          brief: followUp,
          parsed: NetworkIntent.parseSimple('office', followUp),
          project: 'office',
        );
        expect(merged.plan.routing, 'ospf');
        expect(merged.plan.security.aaaUsername, 'admin');
        expect(merged.plan.security.aaaAccountPassword, '568');
      },
    );

    test(
      'Bug 7: contextual follow-ups ("how to fix the lab", "what should i do with it") use the standing plan',
      () {
        final plan = NetworkIntent.parseSimple(
          'office',
          '2 routers 2 switches 4 pcs',
        );
        for (final ask in const [
          'how to fix the lab',
          'what should i do with it',
          'what errors in this lab',
        ]) {
          final reply = OfflineAssistantService.reply(
            rawText: ask,
            normalized: ask,
            target: 'packet-tracer',
            plan: plan,
            history: const [],
          );
          expect(
            reply.text.toLowerCase(),
            isNot(contains('not in my offline material')),
            reason: '"$ask" should answer about the standing plan',
          );
        }
      },
    );
  });
}
