import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/network_study_operational_edges.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String raw) => OfflineAssistantService.reply(
  rawText: raw,
  normalized: CasualEnglish.normalize(raw),
  target: 'packet-tracer',
);

void main() {
  test(
    '58 new references have a stable ID and natural bilingual retrieval',
    () {
      expect(networkStudyOperationalEdges, hasLength(58));
      for (final entry in networkStudyOperationalEdges) {
        expect(NetworkStudy.byId(entry.id), same(entry));
        expect(entry.aliases, hasLength(2));
        for (var i = 0; i < 2; i++) {
          final arabic = i == 1;
          final prompt = '${arabic ? 'اشرح' : 'Explain'} ${entry.aliases[i]}?';
          expect(NetworkStudy.find(prompt)?.id, entry.id, reason: prompt);
          final reply = ask(prompt);
          expect(reply.intent, 'howto', reason: prompt);
          expect(
            reply.text,
            contains(arabic ? entry.arabic : entry.english),
            reason: prompt,
          );
          expect(reply.text, contains(entry.sourceLabel!), reason: prompt);
        }
      }
    },
  );

  test('natural questions retrieve scoped evidence and numerical examples', () {
    final cases = [
      (
        'Why do I see the SOA serial goes back to zero after wrap?',
        'op-edge-dns-soa-serial-wraparound',
        '4294967295 to 0',
      ),
      (
        'كيف أختار إذا كان عندي عنوان ثابت يقسم مجال DHCP؟',
        'op-edge-dhcp-pool-explicit-static-spacing',
        'مجالاً متصلاً',
      ),
      (
        'What should I check when PPP LCP up but IPCP down on the lab router?',
        'op-edge-serial-ppp-ipcp-vs-lcp',
        'does not prove IPv4 IPCP',
      ),
      (
        'Why does ntpq reach 377 octal appear for this peer?',
        'op-edge-time-ntp-reach-mask-octal',
        '377 is octal',
      ),
    ];
    for (final (question, id, answer) in cases) {
      expect(NetworkStudy.find(question)?.id, id, reason: question);
      expect(ask(question).text, contains(answer), reason: question);
    }
  });
}
