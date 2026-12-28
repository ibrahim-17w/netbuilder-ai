// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'package:net_builder/services/network_study.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/net_design_knowledge.dart';
import 'package:net_builder/services/net_design_registry.dart';
import 'package:net_builder/services/offline_knowledge.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

void main() {
  test(
    'unique authored bilingual decisions and assigned-number facts enter real index',
    () {
      final ls = NetDesignKnowledge.lessons;
      expect(ls.length, greaterThanOrEqualTo(100));
      expect(ls.map((l) => l.id).toSet().length, ls.length);
      for (final l in ls) {
        expect(l.advice.length, greaterThan(49));
        expect(l.adviceAr.length, greaterThan(40));
        expect(l.source, startsWith('https://'));
      }
      final refs = NetDesignRegistry.entries;
      expect(refs.length, 590);
      expect(refs.map((r) => r.id).toSet().length, refs.length);
      final docs = UnifiedKnowledgeIndex.staticDocs;
      final old = docs
          .where(
            (d) =>
                !d.docId.startsWith('design:') && !d.docId.startsWith('iana:'),
          )
          .map((d) => d.docId)
          .toSet()
          .length;
      final all = docs.map((d) => d.docId).toSet().length;
      final study = NetworkStudy.entries.map((l) => l.id).toSet();
      expect(study.length, NetworkStudy.entries.length);
      expect(study.where((id) => id.startsWith('design:')).length, ls.length);
      print('Study lessons: ${study.length - ls.length} -> ${study.length}');
      expect(all - old, refs.length + ls.length);
      print(
        'Corpus unique docs: $old -> $all; authored=${ls.length} assigned=${refs.length}',
      );
    },
  );
  test(
    'every authored English and Arabic lesson anchor retrieves its own decision',
    () {
      for (final l in NetDesignKnowledge.lessons) {
        expect(NetDesignKnowledge.match(l.title)?.id, l.id, reason: l.title);
        expect(
          NetDesignKnowledge.match(l.titleAr)?.id,
          l.id,
          reason: l.titleAr,
        );
      }
    },
  );
  for (final e in <(String, String)>[
    ('How do I plan for future hosts?', 'growth-headroom'),
    (
      'Why does my DNS server give noerror but empty answer?',
      'dns-nxdomain-nodata',
    ),
    ('كيف نتعامل مع رد الخادم لا يصل للمرحل؟', 'dhcp-relay-return'),
    ('Why do I get a silent hop followed by replies?', 'trace-silent-router'),
    ('لماذا تظهر نجمة ثم قفزة تجيب؟', 'trace-silent-router'),
  ]) {
    test('keyless chat: ${e.$1}', () {
      final l = NetDesignKnowledge.byId(e.$2)!;
      final result = OfflineAssistantService.reply(
        rawText: e.$1,
        normalized: e.$1,
        target: 'Packet Tracer',
      );
      expect(result.text, contains(l.source));
      expect(
        result.text,
        contains(
          RegExp(r'[\u0621-\u064a]').hasMatch(e.$1) ? l.adviceAr : l.advice,
        ),
      );
    });
  }
  for (final c in [
    ('What is IP protocol number 89?', '89 = OSPF'),
    ('ما هو نوع سجل DNS رقم ٢٨؟', 'AAAA'),
    ('What is DHCPv4 option 3?', 'Router'),
    ('What is DHCPv6 option 3?', 'IA_NA'),
    ('What is ICMPv6 type 2?', 'Packet Too Big'),
    ('What is ICMPv4 type 8?', 'Echo'),
    ('What is DNS RR type 65532?', 'does not mean'),
  ]) {
    test('qualified numeric chat: ${c.$1}', () {
      final result = OfflineAssistantService.reply(
        rawText: c.$1,
        normalized: c.$1,
        target: 'Packet Tracer',
      );
      expect(result.text.toLowerCase(), contains(c.$2.toLowerCase()));
    });
  }
  test(
    'never invent unqualified or ambiguous numbers and do not steal builds',
    () {
      expect(NetDesignRegistry.answer('what is 89?'), isNull);
      expect(
        NetDesignRegistry.answer(
          'Why is DHCPv4 option 3 ignored on my branch clients?',
        ),
        isNull,
      );
      expect(
        NetDesignRegistry.answer('كيف اشخص مشكلة مع نوع سجل DNS رقم ٢٨؟'),
        isNull,
      );
      expect(
        NetDesignRegistry.answer(
          'which is DHCPv4 option 3 or DHCPv6 option 3?',
        ),
        isNull,
      );
      expect(
        NetDesignRegistry.answer('create a lab with DHCPv4 option 3'),
        isNull,
      );
      expect(
        OfflineKnowledge.answerFor(
          'build a network with 20 PCs and a DHCP server',
        ),
        isNull,
      );
    },
  );
}
