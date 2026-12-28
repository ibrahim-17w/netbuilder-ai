import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:net_builder/services/wired_failure_knowledge.dart';

typedef Trial = (
  String suffix,
  String en,
  String ar,
  String proof,
  String discriminator,
);

const trials = <Trial>[
  (
    'trunk-one-vlan',
    'My same VLAN works locally but not across switches. What should I inspect first?',
    'الفيلان: VLAN واحدة لا تعبر الترنك. شو افحص؟',
    'show interfaces trunk',
    'show spanning-tree vlan',
  ),
  (
    'dhcp-remote-vlan',
    'DHCP works on the same subnet but not across the router. What should I check?',
    'DHCP يعمل محلياً لكن لا يعمل في الفيلان البعيدة. ماذا افحص؟',
    'ip helper-address',
    'giaddr',
  ),
  (
    'host-gateway-versus-mask',
    'I can ping a local PC but not the default gateway. How do I check the cause?',
    'كيف أعرف إذا المشكلة من القناع أو البوابة؟',
    'ipconfig /all',
    'arp -a',
  ),
  (
    'static-return-path',
    'Our static route is installed but replies do not come back. What should I inspect?',
    'المسار الثابت يعمل باتجاه واحد. كيف أفحص؟',
    'show ip route <original-source-ip>',
    'show ip route <next-hop-ip>',
  ),
];

void main() {
  for (final (suffix, en, ar, proof, discriminator) in trials) {
    final id = 'wired-case-$suffix';
    test(
      '$suffix has a single bilingual corpus entry, discoverable by symptom',
      () {
        final records = UnifiedKnowledgeIndex.staticDocs
            .where((d) => d.docId == 'offline_kb:$id')
            .toList();
        expect(records, hasLength(1));
        expect(records.single.source, startsWith('https://'));
        for (final text in [en, ar]) {
          expect(WiredFailureKnowledge.find(text)?.id, id);
          final hits = UnifiedKnowledgeIndex.search(text, limit: 4);
          expect(hits.map((h) => h.docId), contains('offline_kb:$id'));
        }
      },
    );
    test(
      '$suffix reaches keyless chat, separating observed facts from example',
      () {
        for (final (text, arabic) in [(en, false), (ar, true)]) {
          final a = OfflineAssistantService.reply(
            rawText: text,
            normalized: text,
            target: 'packet-tracer',
          );
          expect(a.intent, 'troubleshoot', reason: a.text);
          expect(a.repairedPlan, isNull);
          expect(a.flowState, isNull);
          expect(a.text, contains(proof));
          expect(a.text, contains(discriminator));
          expect(
            a.text,
            contains(
              arabic
                  ? 'ليس نتيجة فحص شبكتك'
                  : 'not a finding about your network',
            ),
          );
          expect(
            a.text,
            contains(
              arabic ? 'بعد تأكيد السبب' : 'only after confirming the cause',
            ),
          );
        }
      },
    );
  }

  test(
    'keeps generic questions, explicit work, multi-issue reports and CLI evidence out',
    () {
      for (final q in [
        'What is a static route?',
        'Explain DHCP',
        'My PC cannot ping',
        'what is the difference when wrong gateway or wrong mask',
        "Build a lab where DHCP works locally but not on the remote VLAN",
        'أضف شبكة بحيث يعمل DHCP محليا لكن لا يعمل في الفيلان البعيدة',
        'one vlan fails across the trunk and static route works one way only',
        '```\nshow interfaces trunk\none vlan not crossing the trunk\n```',
      ]) {
        expect(WiredFailureKnowledge.find(q), isNull, reason: q);
      }
      expect(
        WiredFailureKnowledge.find("Only VLAN 204 doesn't cross the trunk")?.id,
        'wired-case-trunk-one-vlan',
      );
      expect(WiredFailureKnowledge.cases, hasLength(4));
    },
  );

  test('static route guidance disclaims an imported-file edit', () {
    final body = WiredFailureKnowledge.find(
      trials.last.$2,
    )!.answer(arabic: false);
    expect(
      body,
      contains('does not apply static route changes to an imported .pkt'),
    );
    expect(body, isNot(contains('configuration was changed')));
  });
}
