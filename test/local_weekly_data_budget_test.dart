import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

import 'package:net_builder/services/weekly_data_budget.dart';

void main() {
  test(
    'weekly quota handles alternate wording, exact fractional usage and overages',
    () {
      const q =
          'My weekly data cap is 40.5 decimal GB. Backups used 20.25 GB and streaming used 15.125 GB, counted separately. How much is left in GB?';
      expect(
        WeeklyDataBudget.answer(q, arabic: false),
        startsWith('5.125 GB remaining.'),
      );
      const ar =
          'سقف اشتراكنا ٤٠٫٥ غيغابايت عشري بالأسبوع. النسخ الاحتياطي استهلك ٢٠٫٢٥ غيغابايت والبث استهلك ١٥٫١٢٥ غيغابايت، بدون تداخل. كم غيغابايت يبقى؟';
      expect(
        WeeklyDataBudget.answer(ar, arabic: true),
        startsWith('المتبقي: 5.125 غيغابايت.'),
      );
      final over = q.replaceFirst('40.5', '35');
      expect(
        WeeklyDataBudget.answer(over, arabic: false),
        allOf(startsWith('0 GB remaining.'), contains('0.375 GB over')),
      );
      for (final ambiguous in [
        q.replaceFirst('20.25 GB', '20.25 GiB'),
        q.replaceFirst('counted separately', 'overlap unknown'),
        q.replaceFirst('streaming', 'backups'),
        'Build a network: $q',
        '$q Export it.',
      ]) {
        expect(
          WeeklyDataBudget.answer(ambiguous, arabic: false),
          isNull,
          reason: ambiguous,
        );
      }
    },
  );

  test(
    '40 frozen weekly data quota questions use the stated non-overlapping totals',
    () {
      final rows =
          (jsonDecode(
                    File(
                      '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .where((r) => r['family'] == 'weekly-usage-cap')
              .toList();
      expect(rows, hasLength(40));
      final misses = <String>[];
      for (final r in rows) {
        final q = r['prompt'] as String;
        final a = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
        );
        final n = r['expected'];
        final expected = r['lang'] == 'en'
            ? '$n GB remaining.'
            : 'المتبقي: $n غيغابايت.';
        if (!a.text.startsWith(expected) ||
            a.intent != 'howto' ||
            a.repairedPlan != null) {
          misses.add(
            "${r['id']}: direct=${WeeklyDataBudget.answer(q, arabic: r['lang'] == 'ar') != null}; intent=${a.intent}; reply=${a.text}",
          );
        }
      }
      expect(misses, isEmpty, reason: '${40 - misses.length}/40 passed');
    },
  );
}
