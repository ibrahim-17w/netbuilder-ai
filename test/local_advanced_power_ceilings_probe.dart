import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const labels = {
    'neither': ['Neither limit fails.', 'ما بينكسر ولا حد.'],
    'per-port': ['Only the per-port limit fails.', 'بس حد المنفذ بينكسر.'],
    'overall': ['Only the total limit fails.', 'بس الحد الإجمالي بينكسر.'],
    'per-port overall': ['Both limits fail.', 'الحدين بينكسروا.'],
  };

  test('decimal exact fit and no inferred ceilings or imperative override', () {
    const exact =
        'Switch says 10.1 W max per powered port and 30.3 W overall. Devices draw 10.1 W, 10.1 W and 10.1 W, separately. Which ceiling fails, per-port, overall, both, or neither? Treat these as actual draws without headroom.';
    final answer = BeginnerRemainingBudget.declaredPowerCeilings(
      exact,
      arabic: false,
    );
    expect(
      answer,
      allOf(startsWith('Neither limit fails.'), contains('Total draw: 30.3 W')),
    );
    expect(
      BeginnerRemainingBudget.declaredPowerCeilings(
        '$exact Configure the switch.',
        arabic: false,
      ),
      isNull,
    );
    expect(
      BeginnerRemainingBudget.declaredPowerCeilings(
        'The switch has 30 W overall. Does our single camera fit?',
        arabic: false,
      ),
      isNull,
    );
    final short = BeginnerRemainingBudget.declaredPowerCeilings(
      exact.replaceFirst('30.3 W overall', '30.299 W overall'),
      arabic: false,
    );
    expect(short, startsWith('Only the total limit fails.'));
  });
  for (final r
      in (jsonDecode(
                File(
                  '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .where((e) => e['family'] == 'power-class-vs-total')) {
    test('power ceilings offline ${r['id']}', () {
      final q = r['prompt'] as String;
      final answer = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final label = labels[r['expected']]![r['lang'] == 'ar' ? 1 : 0];
      expect(answer.text, startsWith(label));
      expect(answer.intent, 'howto');
      expect(answer.repairedPlan, isNull);
    });
  }
}
