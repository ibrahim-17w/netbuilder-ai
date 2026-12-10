import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/knowledge_index.dart';
import 'package:net_builder/services/networking_lookup_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/scope_gate.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';

void main() {
  test('ScopeGate accepts modern networking, NetOps, and capture tools', () {
    for (final q in const [
      'how do i filter TLS traffic in tcpdump',
      'explain Kubernetes CNI networking',
      'how does WireGuard NAT traversal work',
      'what is VXLAN EVPN',
      'how do i measure jitter with iperf3',
      'what is the difference between SD-WAN and MPLS',
      'how do i document rack elevation',
      'كيف أخطط شبكة لمستشفى صغير',
      'الراوتر لا يعمل',
    ]) {
      expect(ScopeGate.isNetworking(q), isTrue, reason: q);
      expect(ScopeGate.isOffTopic(q), isFalse, reason: q);
      expect(NetworkingLookupService.canLookUp(q), isTrue, reason: q);
    }
  });

  test('ScopeGate still rejects clearly off-topic queries', () {
    for (final q in const [
      'write me a python function',
      'what is the capital of france',
      'explain recursion in javascript',
      'write an essay about history',
    ]) {
      expect(ScopeGate.isOffTopic(q), isTrue, reason: q);
    }
    const marketing = 'how do I set up an email marketing campaign';
    expect(ScopeGate.isNetworking(marketing), isFalse);
    expect(
      OfflineAssistantService.reply(
        rawText: marketing,
        normalized: CasualEnglish.normalize(marketing),
        target: 'packet-tracer',
      ).intent,
      'offtopic',
    );
  });

  test(
    'KnowledgeIndex auto-built typo dictionary corrects domain typos safely',
    () {
      expect(KnowledgeIndex.correctTypos('what is cdir'), 'what is cidr');
      expect(
        KnowledgeIndex.correctTypos('how does wiregaurd work'),
        'how does wireguard work',
      );
      expect(
        KnowledgeIndex.correctTypos('capture with wireshrak'),
        'capture with wireshark',
      );
      // Real ordinary words must stay intact.
      expect(
        KnowledgeIndex.correctTypos('plan a network with ospfv3'),
        'plan a network with ospfv3',
      );
    },
  );

  test(
    'greetings, off-topic scripts, rate units, and spoofing stay uncorrupted',
    () {
      expect(ScopeGate.isSmallTalk('hello'), isTrue);
      expect(ScopeGate.isSmallTalk('who are you'), isTrue);
      expect(
        ScopeGate.isOffTopic('write a Python script to rename my photos'),
        isTrue,
      );

      final rateNorm = CasualEnglish.normalize(
        'how many megabytes per second is 1 gbps',
      );
      expect(rateNorm, contains('gbps'));
      expect(rateNorm, isNot(contains('bgps')));

      final spoofNorm = SemanticIntentNormalizer.normalize(
        'how do i stop mac spoofing on access ports',
      );
      expect(spoofNorm, contains('spoofing'));
      expect(spoofNorm, isNot(contains('snooping')));
    },
  );
}
