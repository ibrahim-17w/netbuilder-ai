import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/fuzzy_match.dart';
import 'package:net_builder/services/knowledge_index.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

/// Fuzzy hits, reported - not invented.
///
/// Distance-based correction lives in the two guarded stages
/// (`SemanticIntentNormalizer` for long tokens, `KnowledgeIndex` for the
/// understood view); `CasualEnglish` stays tables-only. These tests pin
/// the reporting contract: a real unseen typo is corrected end to end and
/// recorded on the turn, real words that sit one edit from a term of art
/// (`model`/`modem`, `print`/`point`, `could`/`cloud`) survive untouched,
/// and the sinks never leak past the run that set them.
void main() {
  test('an unseen long typo is corrected and reported on the turn', () {
    final turn = TextNormalizationPipeline.run('my firewoll is down');
    expect(turn.canonical.toLowerCase(), contains('firewall'));
    expect(turn.fuzzyCorrections, contains(('firewoll', 'firewall')));
  });

  test('real words near terms of art survive every stage', () {
    final model = TextNormalizationPipeline.run('R1 model 4331 at the site');
    expect(model.canonical.toLowerCase(), contains('model'));
    expect(model.understood.toLowerCase(), contains('model'));

    final could = TextNormalizationPipeline.run('could not ping the server');
    expect(could.understood.toLowerCase(), contains('could'));
    expect(could.understood.toLowerCase(), isNot(contains('cloud')));

    final print = TextNormalizationPipeline.run(
      'nobody can print since this morning',
    );
    expect(print.canonical.toLowerCase(), contains('print'));
  });

  test('a clean turn reports no fuzzy corrections', () {
    final turn = TextNormalizationPipeline.run('how do i ping the gateway');
    expect(turn.fuzzyCorrections, isEmpty);
  });

  test('the sinks are cleared when the run ends', () {
    TextNormalizationPipeline.run('my firewoll is down');
    expect(SemanticIntentNormalizer.fuzzyCorrectionSink, isNull);
    expect(KnowledgeIndex.fuzzyCorrectionSink, isNull);
    expect(FuzzyMatch.correctionSink, isNull);
  });

  test('the guarded FuzzyMatch backs the planner-stage fallback', () {
    // Real words at the planner stage: none of these may become devices.
    for (final word in [
      'model',
      'models',
      'route',
      'routes',
      'print',
      'firmware',
      'could',
    ]) {
      expect(FuzzyMatch.correct(word), isNull, reason: word);
    }
    // An unseen typo neither table knows still corrects at brief level.
    expect(
      CasualEnglish.normalize('1 gatewaay and 2 routre'),
      '1 gateway and 2 router',
    );
  });

  test('building floors are not rewritten to flood', () {
    expect(FuzzyMatch.correct('floor'), isNull);
    expect(FuzzyMatch.correct('floors'), isNull);
    expect(
      CasualEnglish.normalize('two floors and a switch'),
      contains('floors'),
    );
  });

  test("'foz' is a table-only three-letter typo for 'fix'", () {
    final normalized = CasualEnglish.normalize('foz the issues');
    expect(normalized, contains('fix'));
    expect(normalized, isNot(contains('foz')));
  });

  test('the pipeline understood stage keeps the trap words too', () {
    // Validators found these only pinned at canonical/planner level; the
    // KnowledgeIndex stage (understood) must keep them verbatim as well.
    final cases = <String, String>{
      'nobody can print since this morning': 'print',
      'add two static routes to r1': 'routes',
      'network for 10 employees on two floors': 'floors',
      'ever since the firmware upgrade the phones will not register':
          'firmware',
    };
    cases.forEach((input, word) {
      final understood = TextNormalizationPipeline.run(
        input,
      ).understood.toLowerCase();
      expect(understood, contains(word), reason: '$input -> $understood');
    });
    expect(
      TextNormalizationPipeline.run(
        'network for 10 employees on two floors',
      ).understood.toLowerCase(),
      isNot(contains('flood')),
    );
    expect(
      TextNormalizationPipeline.run(
        'ever since the firmware upgrade the phones will not register',
      ).understood.toLowerCase(),
      isNot(contains('firewall')),
    );
  });

  test('inventory words survive the planner stage untouched', () {
    final intent = NetworkIntent.parseSimple(
      'chat',
      CasualEnglish.normalize(
        '3 routers model 4331 and 2 static routes for the office',
      ),
    );
    expect(intent.nodes.where((n) => n.type == 'router'), hasLength(3));
    expect(intent.nodes.where((n) => n.type == 'modem'), isEmpty);
  });
}
