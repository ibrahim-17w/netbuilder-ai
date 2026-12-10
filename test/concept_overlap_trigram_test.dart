import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/concept_knowledge.dart';

/// The trigram middle rung: morphological paraphrases ("switched" for
/// "switch") that share no exact token with the stored row still retrieve,
/// at medium confidence and a discounted score - while exact token hits
/// keep outscoring them and unrelated queries still return nothing.
void main() {
  KnowledgeConcept row(int id, String concept, String answer) =>
      KnowledgeConcept(
        id: id,
        concept: concept,
        label: concept,
        answer: answer,
        source: 'test',
        origin: 'user',
        status: 'confirmed',
        createdAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
      );

  final switchRow = row(
    1,
    'switch',
    'A switch forwards Ethernet frames between hosts on a LAN by MAC address.',
  );
  final rows = [switchRow];

  test('a morphological paraphrase retrieves via trigrams', () {
    final result = ConceptKnowledge.retrieve('switched', rows);
    expect(result, isNotNull);
    expect(result!.known.single.id, 1);
    expect(result.confidence, 'medium');
    // 4 of 6 query trigrams shared, discounted: strictly below a token hit.
    expect(result.score, inClosedOpenRange(0.4, 1.0));
  });

  test('exact token hits still outscore the trigram path', () {
    final result = ConceptKnowledge.retrieve('forwards frames', rows);
    expect(result, isNotNull);
    expect(result!.score, 1.0);
  });

  test('unrelated queries still retrieve nothing', () {
    expect(ConceptKnowledge.retrieve('zebraquantum flux', rows), isNull);
  });
}
