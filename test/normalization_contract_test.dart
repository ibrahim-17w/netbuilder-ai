import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

/// The normalization contract, pinned end to end.
///
/// One message crosses several stages (casual English, semantic tokens,
/// knowledge typo correction, language bridging). Each stage owns a part of
/// the rewrite, and the recurring "it did not understand me" bugs came from
/// two stages disagreeing about who owns a word. This table is the shared
/// contract: if a stage starts rewriting something another stage owns, the
/// change fails here instead of surfacing as a wrong answer much later.
void main() {
  test('filler-only social turns normalize to empty, so callers keep raw', () {
    // The offline assistant's social branches read the lightly cleaned raw
    // text for exactly this reason: "thanks" is filler to the planner and a
    // whole turn to a person.
    expect(CasualEnglish.normalize('thanks'), isEmpty);
    expect(CasualEnglish.normalize('thank you'), isEmpty);
  });

  test('network identifiers and addresses survive every stage', () {
    const preserved = [
      '192.168.1.1/24',
      '10.0.0.1/30',
      'R1',
      'SW1',
      'PC10',
      'Gi0/1',
      'Fa0/24',
      'VLAN 10',
      '2001:db8::1/64',
    ];
    for (final token in preserved) {
      final stage = TextNormalizationPipeline.run('device $token');
      expect(
        stage.canonical.toLowerCase(),
        contains(token.toLowerCase()),
        reason: token,
      );
    }
  });

  test('the documented paraphrases fold the same way', () {
    final cases = <(String, String)>[
      ('swtich', 'switch'),
      ('subnt mask', 'subnet mask'),
      ('no ping', 'cannot ping'),
      ('ping no answer', 'cannot ping'),
      ('not ping', 'cannot ping'),
      ('whats up', 'what is up'),
      ('routr', 'router'),
    ];
    for (final (input, expected) in cases) {
      final stage = TextNormalizationPipeline.run(input);
      expect(
        stage.canonical.toLowerCase(),
        contains(expected),
        reason: '$input -> ${stage.canonical}',
      );
    }
  });

  test('spoken subnet prefixes consume the complete number', () {
    for (final (input, prefix) in [
      ('slash twenty six', '/26'),
      ('slash twenty-nine', '/29'),
      ('slash thirty', '/30'),
      ('slash sixty four', '/64'),
      ('slash 29', '/29'),
      ('slash zero', '/0'),
    ]) {
      final turn = TextNormalizationPipeline.run('mask for $input');
      expect(turn.understood, endsWith(prefix), reason: turn.understood);
      expect(
        TextNormalizationPipeline.run(turn.understood).understood,
        turn.understood,
      );
    }
    expect(
      TextNormalizationPipeline.run('mask for 192.168.1.0/26').understood,
      contains('192.168.1.0/26'),
    );
    expect(
      TextNormalizationPipeline.run('slash cables').understood,
      equals('slash cable'),
    );
  });

  test('the pipeline is idempotent on its own output', () {
    for (final input in [
      '2 routers and 4 switches with ospf',
      'no ping from pc to server',
      'whats up',
      'vlan 10 trunk port down',
    ]) {
      final once = TextNormalizationPipeline.run(input).canonical;
      final twice = TextNormalizationPipeline.run(once).canonical;
      expect(twice, once, reason: input);
    }
  });

  test('semantic normalization never rewrites an address as a typo', () {
    expect(SemanticIntentNormalizer.normalize('g0/1'), contains('g0/1'));
    expect(
      SemanticIntentNormalizer.normalize('192.168.1.1/24'),
      contains('192.168.1.1/24'),
    );
  });
}
