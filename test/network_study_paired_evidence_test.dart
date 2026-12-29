import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/network_study_paired_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const entries = networkStudyPairedEvidence;
  test('fourteen separately indexed, sourced worked comparisons', () {
    expect(entries, hasLength(14));
    for (final e in entries) {
      expect(NetworkStudy.byId(e.id), same(e));
      expect(Uri.parse(e.sourceLabel!).scheme, 'https');
    }
  });
  for (final entry in entries) {
    for (final arabic in [false, true]) {
      test(
        '${entry.id} answers its real ${arabic ? "Arabic" : "English"} question without a repair',
        () {
          final topic = entry.aliases[arabic ? 1 : 0];
          final question = arabic
              ? '\u0627\u0634\u0631\u062d $topic'
              : 'Explain $topic';
          expect(NetworkStudy.exactEntry(question)?.id, entry.id);
          final reply = OfflineAssistantService.reply(
            rawText: question,
            normalized: CasualEnglish.normalize(question),
            target: 'packet-tracer',
          );
          expect(reply.text, contains(arabic ? entry.arabic : entry.english));
          expect(reply.repairedPlan, isNull);
          expect(reply.repairedFixes, isEmpty);
        },
      );
    }
  }
  test('unseen phrasings reach the paired lesson without matching a single clue', () {
    const rows = <(String, String, String)>[
      (
        "paired-trunk-two-ends",
        "Why do both switches say allowed on the trunk but only SW1 says forwarding for VLAN 42?",
        "كيف أقارن حالة VLAN على طرفي الوصلة عندما تكون مسموحة على وصلة الجذع ولا أرى التمرير في أحد الطرفين؟",
      ),
      (
        "paired-reverse-selected-source",
        "Does a route get on both hosts establish the return path if I omitted the source address?",
        "هل ناتج ip route get على المضيفين كاف للتحقق من مسار العودة إذا لم أحدد عنوان المصدر في الاستعلام؟",
      ),
      (
        "paired-dhcp-relay-pair",
        "How do I compare an offer across the relay captures when xid matches but giaddr is different?",
        "كيف أتأكد أن العرض في نقطتي التقاط DHCP يعود إلى العميل نفسه إذا بقي xid وتغير giaddr عند المرحل؟",
      ),
      (
        "paired-paired-gap-delay",
        "Can packet spacing at the sender and receiver show a change in delay if there is a constant clock offset?",
        "هل يدل اختلاف الفاصل الزمني بين الحزمتين عند المرسل والمستقبل على تغير التأخير إذا وُجد فرق ثابت بين الساعتين؟",
      ),
    ];
    for (final (id, en, ar) in rows) {
      for (final q in [en, ar]) {
        expect(NetworkStudy.specificContextualQuestion(q)?.id, id, reason: q);
      }
    }
    expect(
      NetworkStudy.specificContextualQuestion(
        'Configure the trunk on both switches so the allowed VLAN is forwarding on both ends.',
      ),
      isNull,
    );
    expect(
      NetworkStudy.specificContextualQuestion(
        'How should I interpret a single switch forwarding some VLANs on a trunk in this lab?',
      )?.id,
      isNot('paired-trunk-two-ends'),
    );
  });
}
