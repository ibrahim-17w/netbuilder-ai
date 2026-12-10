import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/assistant_pipeline.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

const List<String> _bannedCoverageWalls = [
  'offline material',
  'not in my',
  'not covered',
  'no saved knowledge',
  'cannot determine',
  'outside what',
  'could not answer',
  "i don't know",
  'خارج ما لدي',
  'لا أعرف',
];

String? _bannedPhrase(String text) {
  final lower = text.toLowerCase();
  for (final phrase in _bannedCoverageWalls) {
    if (lower.contains(phrase.toLowerCase())) return phrase;
  }
  return null;
}

UnifiedKnowledgeHit _semanticHit({
  required String docId,
  required String title,
  required String body,
  required double score,
}) => UnifiedKnowledgeHit(
  docId: docId,
  kind: 'topic',
  title: title,
  body: body,
  source: 'semantic',
  score: score,
  verified: true,
  named: false,
);

Future<List<UnifiedKnowledgeHit>> Function(String) _searchReturns(
  List<UnifiedKnowledgeHit> hits,
) =>
    (_) async => hits;

void main() {
  test(
    'a confident semantic hit answers a zero-keyword English paraphrase',
    () async {
      final decision = await AssistantPipeline.evaluate(
        rawText: 'R1 zwibble flurb quorum reading with the analyzer attached',
        target: 'packet-tracer',
        semanticSearch: _searchReturns([
          _semanticHit(
            docId: 'sem-broadcast-segmentation',
            title: 'Broadcast domain segmentation',
            body:
                'Two office segments that keep leaking frames into each other '
                'need separate VLANs, a trunk that carries both VLAN IDs, and '
                'an inter-VLAN router or Layer 3 switch.',
            score: 0.72,
          ),
        ]),
      );
      final reply = decision.offlineReply;
      expect(reply, isNotNull);
      expect(
        reply!.text,
        contains('Broadcast domain segmentation'),
        reason: 'the confident semantic hit should become the answer',
      );
      expect(reply.text, contains('separate VLANs'));
      expect(reply.quickReplies, contains('Give me the commands'));
      expect(reply.intent, 'howto');
      expect(_bannedPhrase(reply.text), isNull);
    },
  );

  test(
    'a confident semantic hit answers a zero-keyword Arabic paraphrase in Arabic',
    () async {
      final decision = await AssistantPipeline.evaluate(
        rawText:
            'كيف أفصل شبكة المكتب عن شبكة الضيوف دون أن تتسرب الحزم بينهما؟',
        target: 'packet-tracer',
        semanticSearch: _searchReturns([
          _semanticHit(
            docId: 'sem-guest-isolation',
            title: 'Guest network isolation',
            body:
                'Put guest devices in their own VLAN, deny guest-to-LAN '
                'traffic with an ACL, and NAT the guest VLAN out separately.',
            score: 0.81,
          ),
        ]),
      );
      final reply = decision.offlineReply;
      expect(reply, isNotNull);
      expect(reply!.text, contains('Guest network isolation'));
      expect(reply.text, contains('guest-to-LAN'));
      expect(
        reply.text,
        matches(RegExp(r'[\u0600-\u06FF]')),
        reason: 'an Arabic question must be framed in Arabic',
      );
      expect(reply.quickReplies, contains('أوامر'));
      expect(reply.intent, 'howto');
      expect(_bannedPhrase(reply.text), isNull);
    },
  );

  test('a low-confidence semantic hit is never promoted', () async {
    final decision = await AssistantPipeline.evaluate(
      rawText: 'R2 zwibble flurb quorum reading on the analyzer port',
      target: 'packet-tracer',
      semanticSearch: _searchReturns([
        _semanticHit(
          docId: 'sem-weak',
          title: 'LOW-CONFIDENCE-SENTINEL',
          body:
              'A weak near-match that must never be promoted into an answer '
              'body, however plausible it reads.',
          score: 0.20,
        ),
      ]),
    );
    final reply = decision.offlineReply;
    expect(reply, isNotNull);
    expect(reply!.text, isNot(contains('LOW-CONFIDENCE-SENTINEL')));
    expect(reply.text.trim().length, greaterThan(20));
    expect(_bannedPhrase(reply.text), isNull);
  });
}
