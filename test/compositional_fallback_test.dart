import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  AssistantReply ask(String text) => OfflineAssistantService.reply(
    rawText: text,
    normalized: CasualEnglish.normalize(text),
    target: 'packet-tracer',
  );

  test(
    'uncovered networking questions get compositional engineering substance',
    () {
      final probes = <String, String>{
        'what is a network digital twin': 'digital twin',
        'how do i measure jitter on a wan link': 'iperf3',
        'what is a brownfield migration': 'brownfield',
        'how do i document rack elevation': 'u-positions',
        'what is a passive optical lan': 'olt',
        'how do i run a post-change review': 'baseline',
        'what is intent-based networking': 'intent',
        'what is a network source of truth': 'source of truth',
        'how do i test failover without an outage': 'failover',
        'ما هو الفرق بين SD-WAN و MPLS': 'mpls',
        'كيف أخطط شبكة لمستشفى صغير': 'vlan',
      };

      for (final entry in probes.entries) {
        final reply = ask(entry.key);
        expect(
          reply.text.toLowerCase(),
          contains(entry.value),
          reason: '${entry.key} -> ${reply.text}',
        );
        if (reply.intent == 'missing') {
          expect(reply.quickReplies, isNotEmpty, reason: entry.key);
        }
        expect(
          reply.text.toLowerCase(),
          isNot(contains('offline material')),
          reason: entry.key,
        );
      }

      // Arabic comparison routes via ArabicNetworkingBridge into head-to-head
      // NetworkingIntellect comparison (`howto`).
      final arCompare = ask('ما هو الفرق بين SD-WAN و MPLS');
      expect(arCompare.intent, 'howto');
      expect(arCompare.text.toLowerCase(), contains('mpls'));

      for (final fallbackProbe in const [
        'how do i run a post-change review',
        'how do i document rack elevation',
      ]) {
        final reply = ask(fallbackProbe);
        expect(reply.intent, 'missing', reason: fallbackProbe);
        expect(reply.quickReplies, isNotEmpty, reason: fallbackProbe);
      }
    },
  );
}
