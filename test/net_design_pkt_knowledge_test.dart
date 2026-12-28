import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/net_design_knowledge.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/offline_knowledge.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

void main() {
  test('20 unique packet-lab decisions join Study and offline search', () {
    final lessons = NetDesignKnowledge.lessons
        .where((lesson) => lesson.id.startsWith('pkt-'))
        .toList();
    expect(lessons, hasLength(20));
    expect(lessons.map((l) => l.id).toSet(), hasLength(20));
    expect(lessons.map((l) => l.advice).toSet(), hasLength(20));
    expect(lessons.map((l) => l.adviceAr).toSet(), hasLength(20));
    final study = NetworkStudy.entries.map((e) => e.id).toSet();
    final unified = UnifiedKnowledgeIndex.staticDocs
        .map((e) => e.docId)
        .toSet();
    for (final lesson in lessons) {
      final id = 'design:${lesson.id}';
      expect(study, contains(id));
      expect(unified, contains(id));
    }
    expect(
      NetDesignKnowledge.byId('pkt-unsupported-layer3-profile')!.advice,
      contains('design-only'),
    );
    expect(
      NetDesignKnowledge.byId('pkt-export-evidence')!.advice,
      contains('not an active simulator test'),
    );
  });

  for (final example in [
    (
      'When does a host have a gateway outside the exported host subnet?',
      'pkt-gateway-on-subnet',
      false,
    ),
    ('كيف يتم ربط مجموعة التأجير ببادئة العميل؟', 'pkt-dhcp-pool-bind', true),
    (
      'Why do I see ospf green links without neighbors?',
      'pkt-ospf-transit',
      false,
    ),
    (
      'ما سبب أن كل بوابة ترد ولكن الاتصال بين الشبكتين يفشل؟',
      'pkt-route-return',
      true,
    ),
    (
      'Why does an exported pc dns without a working record fail?',
      'pkt-dns-client-server',
      false,
    ),
    (
      'ما معنى أن إعادة فتح الملف ليست اختبار تشغيل؟',
      'pkt-export-evidence',
      true,
    ),
  ]) {
    test('offline help retrieves ${example.$2}', () {
      final prompt = example.$1;
      final lesson = NetDesignKnowledge.byId(example.$2)!;
      final actual = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: prompt,
        target: 'Packet Tracer',
      );
      expect(
        actual.text,
        contains(example.$3 ? lesson.adviceAr : lesson.advice),
      );
      expect(actual.text, contains(lesson.source));
    });
  }

  test('a knowledge phrase cannot capture a real build request', () {
    expect(
      OfflineKnowledge.answerFor(
        'build a network with 20 PCs and a DHCP server, map dhcp pools to exact exported subnet',
      ),
      isNull,
    );
  });
}
