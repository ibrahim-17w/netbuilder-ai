import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_rate_budget.dart';

void main() {
  test('all actual offline router variants are quantitative and read-only', () {
    final rows =
        jsonDecode(
              File(
                'test/fixtures/single_flow_ideal_ceiling.json',
              ).readAsStringSync(),
            )
            as List;
    for (final r in rows) {
      final prompt = r['prompt'] as String;
      final reply = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto', reason: r['id'] as String);
      expect(reply.repairedPlan, isNull);
      expect(
        reply.text,
        contains(
          '**${r['expected']} ${r['lang'] == 'ar' ? 'ميغابت/ثانية' : 'Mbps'}**',
        ),
        reason: r['id'] as String,
      );
    }
  });

  test('all 40 actual bilingual single-flow prompt variants', () {
    final rows =
        (jsonDecode(
              File(
                'test/fixtures/single_flow_ideal_ceiling.json',
              ).readAsStringSync(),
            )
            as List);
    expect(rows.length, 40);
    for (final r in rows) {
      final arabic = r['lang'] == 'ar';
      final reply = BeginnerRateBudget.singleFlowIdealCeiling(
        r['prompt'] as String,
        arabic: arabic,
      );
      expect(
        reply,
        contains('**${r['expected']} ${arabic ? 'ميغابت/ثانية' : 'Mbps'}**'),
        reason: r['id'] as String,
      );
    }
  });
  test('holdout decimal windows, no action or unsupported assumption', () {
    const q =
        'A single connection can keep 18.75 decimal kB in flight, and its round trip is 10 ms. Ignoring headers and all other caps, what is its ideal ceiling in Mbps?';
    String? compute(String text) =>
        BeginnerRateBudget.singleFlowIdealCeiling(text, arabic: false);
    expect(compute(q), contains('**15 Mbps**'));
    expect(compute(q), contains('bottleneck'));
    for (final surface in [
      q.replaceFirst('10 ms', '0 ms'),
      q.replaceFirst('kB', 'KiB'),
      q.replaceFirst('10 ms', '10 ms and a 12 Mbps access cap'),
      'Build this. $q',
      'Write a script. $q',
      'Why is my website slow?',
    ]) {
      expect(compute(surface), isNull, reason: surface);
    }
  });
}
