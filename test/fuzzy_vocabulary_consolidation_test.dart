import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/knowledge_index.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';

/// One vocabulary, three stages: terms the shared `FuzzyMatch` guard knows
/// must be correctable (or guarded) in the SemanticIntentNormalizer and
/// KnowledgeIndex stages too, or the lists drift and the next
/// `model`->`modem` class of bug arrives by inconsistency.
void main() {
  test('a FuzzyMatch-only term corrects in the normalizer stage', () {
    // 'smartphone' is a FuzzyMatch term the normalizer's own list never
    // carried; the union seeding must make its typo correctable there.
    final out = SemanticIntentNormalizer.normalize(
      'my smartpone battery died',
      keepQuestionMark: true,
    );
    expect(out.toLowerCase(), contains('smartphone'));
  });

  test('a FuzzyMatch term corrects in the knowledge stage', () {
    // 'smartphone' is a FuzzyMatch term the corpus vocabulary never
    // carried; the knowledge stage's candidate set now seeds from the
    // same source. ('smartphons' - the stemmer drops the s, leaving a
    // one-edit insert for the candidate.)
    final out = KnowledgeIndex.correctTypos('my smartphons battery died');
    expect(out, contains('smartphone'));
  });

  test('seeded terms themselves are never rewritten', () {
    expect(
      SemanticIntentNormalizer.normalize(
        'the crossover cable is orange',
        keepQuestionMark: true,
      ),
      contains('crossover'),
    );
    expect(
      KnowledgeIndex.correctTypos('the crossover cable is orange'),
      contains('crossover'),
    );
  });
}
