import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/concept_knowledge.dart';

/// The semantic rerank is a pure decision over dense hits: it may rescue a
/// paraphrase the token tiers missed, and it may overrule a weak token
/// overlap - but an alias-anchored answer is never overridden, and
/// agreement with the token answer keeps the token answer's own score.
void main() {
  KnowledgeConcept row(int id, String concept) => KnowledgeConcept(
    id: id,
    concept: concept,
    label: concept,
    answer: 'answer about $concept',
    source: 'test',
    origin: 'user',
    status: 'confirmed',
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-01-01T00:00:00Z',
  );

  final stp = row(1, 'spanning-tree');
  final ospf = row(2, 'ospf');
  final rows = [stp, ospf];

  ConceptRetrieval medium(KnowledgeConcept known, double score) =>
      ConceptRetrieval(
        known: [known],
        missing: const [],
        score: score,
        confidence: 'medium',
        style: ExplanationStyle.full,
      );

  test('a paraphrase the tokens missed is rescued by semantics', () {
    // "the thing that stops loops" shares no tokens with either row's
    // terms, so the sync tiers returned null; the embedding hit is the
    // only signal, and at 0.8 it clears the rescue bar.
    final result = ConceptKnowledge.semanticRerank(
      query: 'the thing that stops loops',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.8)],
      sync: null,
    );
    expect(result, isNotNull);
    expect(result!.known.single.id, 1);
    expect(result.confidence, 'medium');
    expect(result.score, 0.8);
  });

  test('below the rescue bar, semantics stays silent', () {
    final result = ConceptKnowledge.semanticRerank(
      query: 'the thing that stops loops',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.5)],
      sync: null,
    );
    expect(result, isNull);
  });

  test('semantics overrules a weak token overlap only past the higher bar', () {
    final weak = medium(ospf, 0.45);
    final overruled = ConceptKnowledge.semanticRerank(
      query: 'loop prevention protocol',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.7)],
      sync: weak,
    );
    expect(overruled!.known.single.id, 1);

    final kept = ConceptKnowledge.semanticRerank(
      query: 'loop prevention protocol',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.6)],
      sync: weak,
    );
    expect(kept, same(weak));
  });

  test('agreement with the token answer keeps that answer untouched', () {
    final weak = medium(ospf, 0.45);
    final result = ConceptKnowledge.semanticRerank(
      query: 'ospf please',
      rows: rows,
      hits: [(conceptId: 2, similarity: 0.95)],
      sync: weak,
    );
    expect(result, same(weak));
  });

  test('an alias-anchored high answer is never overridden', () {
    final high = ConceptRetrieval(
      known: [ospf],
      missing: const [],
      score: 1.0,
      confidence: 'high',
      style: ExplanationStyle.full,
    );
    final result = ConceptKnowledge.semanticRerank(
      query: 'what is ospf',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.99)],
      sync: high,
    );
    expect(result, same(high));
  });

  test('a partial alias answer (named-but-missing) is never overridden', () {
    final partial = ConceptRetrieval(
      known: [ospf],
      missing: const [
        ConceptSpec(
          concept: 'bgp',
          label: 'BGP',
          category: 'routing',
          related: [],
          aliases: ['bgp'],
        ),
      ],
      score: 0.9,
      confidence: 'medium',
      style: ExplanationStyle.full,
    );
    final result = ConceptKnowledge.semanticRerank(
      query: 'ospf versus bgp',
      rows: rows,
      hits: [(conceptId: 1, similarity: 0.99)],
      sync: partial,
    );
    expect(result, same(partial));
  });

  test('unknown ids and empty hits leave the sync answer alone', () {
    final weak = medium(ospf, 0.45);
    expect(
      ConceptKnowledge.semanticRerank(
        query: 'ospf please',
        rows: rows,
        hits: [(conceptId: 99, similarity: 0.9)],
        sync: weak,
      ),
      same(weak),
    );
    expect(
      ConceptKnowledge.semanticRerank(
        query: 'ospf please',
        rows: rows,
        hits: const [],
        sync: weak,
      ),
      same(weak),
    );
    expect(
      ConceptKnowledge.semanticRerank(
        query: 'ospf please',
        rows: rows,
        hits: const [],
        sync: null,
      ),
      isNull,
    );
  });

  test('equal similarities resolve deterministically to the lower id', () {
    final result = ConceptKnowledge.semanticRerank(
      query: 'paraphrase',
      rows: rows,
      hits: [(conceptId: 2, similarity: 0.8), (conceptId: 1, similarity: 0.8)],
      sync: null,
    );
    expect(result!.known.single.id, 1);
  });
}
