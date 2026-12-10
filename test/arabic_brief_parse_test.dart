import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

/// Arabic build briefs must mean the same counts in every view of the text.
///
/// The planner parses the raw brief with its own Arabic lexicon and was
/// already right; the pipeline's canonical/understood stages used to drop
/// duals (راوترين read as one router), spelled-out numbers (خمسة), and the
/// computer nouns (أجهزة كمبيوتر) entirely - so normalized-text readers
/// (coverage, QA routing) disagreed with the plan. These cases pin the
/// three views to the same device counts.
void main() {
  Map<String, int> countsOf(NetworkIntent plan) {
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts[node.type] = (counts[node.type] ?? 0) + 1;
    }
    return counts;
  }

  final cases = <String, Map<String, int>>{
    'ابن شبكة مكتب فيها راوترين و 5 أجهزة كمبيوتر': {'router': 2, 'pc': 5},
    'ابن شبكة فيها راوترين وخمسة أجهزة كمبيوتر': {'router': 2, 'pc': 5},
    'راوترين وسويتش واحد': {'router': 2, 'switch': 1},
    '4 أجهزة كمبيوتر وسويتشين': {'pc': 4, 'switch': 2},
    'شبكة مكتب فيها ٣ راوترات و سويتشين و عشر أجهزة': {
      'router': 3,
      'switch': 2,
      'pc': 10,
    },
    // Compound spelled numbers + the accusative counted noun (جهازاً after
    // 11-99): the summed digit and the device kind must both survive.
    'ابن شبكة فيها خمسة عشر جهازا': {'pc': 15},
    'ابن شبكة فيها خمسة وعشرين جهازا': {'pc': 25},
    'عندي أحد عشر جهازا': {'pc': 11},
    'جهازين توجيه': {'router': 2},
  };

  cases.forEach((brief, expected) {
    test('counts agree across raw, canonical and understood: $brief', () {
      final turn = TextNormalizationPipeline.run(
        brief,
        mode: NormalizationMode.planning,
      );
      expect(
        countsOf(NetworkIntent.parseSimple('chat', brief)),
        expected,
        reason: 'raw: $brief',
      );
      expect(
        countsOf(NetworkIntent.parseSimple('chat', turn.canonical)),
        expected,
        reason: 'canonical: ${turn.canonical} (from $brief)',
      );
      expect(
        countsOf(NetworkIntent.parseSimple('chat', turn.understood)),
        expected,
        reason: 'understood: ${turn.understood} (from $brief)',
      );
    });
  });

  test('tabs and lists keep their counts', () {
    final turn = TextNormalizationPipeline.run(
      'خمسة\tأجهزة كمبيوتر',
      mode: NormalizationMode.planning,
    );
    expect(
      countsOf(NetworkIntent.parseSimple('chat', turn.canonical)),
      {'pc': 5},
      reason: 'canonical: ${turn.canonical}',
    );
  });

  test('non-count spelled words are left alone', () {
    // Monday, fractions and percents are not quantities of anything.
    expect(
      TextNormalizationPipeline.run('يوم الاثنين').canonical,
      contains('الاثنين'),
    );
    expect(
      TextNormalizationPipeline.run('خمسة في المئة').canonical,
      contains('خمسة'),
    );
    expect(
      TextNormalizationPipeline.run('ثلاثة أرباع الشبكة').canonical,
      contains('أرباع'),
    );
  });

  test('a dual with its mechanism named keeps the mechanism kind', () {
    // جهازين توجيه is two routers in every view, not two PCs: the
    // mechanism compound must beat the generic جهازين -> pcs default.
    const brief = 'جهازين توجيه لربط الفرعين';
    final turn = TextNormalizationPipeline.run(brief);
    expect(turn.canonical, contains('2 routers'));
    expect(countsOf(NetworkIntent.parseSimple('chat', brief)), {
      'router': 2,
    }, reason: 'raw: $brief');
    expect(
      countsOf(NetworkIntent.parseSimple('chat', turn.canonical)),
      {'router': 2},
      reason: 'canonical: ${turn.canonical} (from $brief)',
    );
    expect(
      countsOf(NetworkIntent.parseSimple('chat', turn.understood)),
      {'router': 2},
      reason: 'understood: ${turn.understood} (from $brief)',
    );
  });
}
