// Run ids and printed output are assembled with `+` on purpose.
// ignore_for_file: prefer_interpolation_to_compose_strings
// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

String typo(String s, List<dynamic> dict, int seed, bool ar) {
  final hits = <List<dynamic>>[];
  for (final t in dict) {
    if (s.toLowerCase().contains((t[0] as String).toLowerCase())) hits.add(t);
  }
  var result = s;
  for (var i = 0; i < (seed.isEven ? 1 : 2) && i < hits.length; i++) {
    final h = hits[(seed * 3 + i) % hits.length];
    result = result.replaceFirst(
      RegExp(RegExp.escape(h[0]), caseSensitive: false),
      h[1],
    );
  }
  if (result == s) {
    final m = RegExp(
      ar ? r'[\u0621-\u064A]{4,}' : r'[A-Za-z]{5,}',
    ).firstMatch(s)!;
    final word = m.group(0)!;
    result = s.replaceRange(
      m.start,
      m.end,
      word.substring(0, 1) + word.substring(2),
    );
  }
  if (ar && seed % 3 == 1) {
    result = result.replaceAllMapped(
      RegExp('[0-9]'),
      (m) => String.fromCharCode(0x660 + int.parse(m[0]!)),
    );
  }
  return result;
}

String normalizeDigits(String s) => s.replaceAllMapped(
  RegExp(r'[\u0660-\u0669]'),
  (m) => (m[0]!.codeUnitAt(0) - 0x660).toString(),
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '1,000 independent holdout prompts through offline chat',
    () async {
      if (Platform.environment['NETBUILDER_RUN_BENCH'] != '1') {
        // Opt-in: a plain `flutter test` must never rewrite a frozen archive.
        markTestSkipped(
          'Opt-in frozen benchmark replay: set NETBUILDER_RUN_BENCH=1. It reads '
          'its fixture from .dart_tool/ and rewrites that archive.',
        );
        return;
      }
      final data = jsonDecode(
        await File(
          'test/fixtures/netbuilder_holdout_20261224.json',
        ).readAsString(),
      );
      final old = jsonDecode(
        await File(
          'test/fixtures/netbuilder_mass_20261224.json',
        ).readAsString(),
      );
      String fold(String input) => normalizeDigits(input.toLowerCase())
          .replaceAll(RegExp(r'[أإآ]'), 'ا')
          .replaceAll('ة', 'ه')
          .replaceAll('ى', 'ي')
          .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
          .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]+'), ' ')
          .trim();
      final oldFold = <String>{};
      for (final d in old['defs']) {
        for (final lang in ['en', 'ar']) {
          final clean = d[lang] as String;
          oldFold.add(fold(clean));
          oldFold.add(
            fold(
              typo(
                clean,
                old['typos'][lang],
                d['i'] + d['f'].length,
                lang == 'ar',
              ),
            ),
          );
        }
      }
      final newFold = <String>{};
      final dir = Directory('.dart_tool/netbuilder_holdout_20261224')
        ..createSync(recursive: true);
      final sink = File('${dir.path}/synthetic_replies.jsonl').openWrite();
      final seen = <String>{},
          buckets = <String, List<int>>{},
          byFamily = <String, List<int>>{};
      var count = 0, errors = 0, mutations = 0;
      final elapsed = Stopwatch()..start();
      for (final d in data['defs']) {
        for (final lang in ['en', 'ar']) {
          final clean = d[lang] as String;
          for (final style in ['clean', 'typo']) {
            var q = style == 'clean'
                ? clean
                : typo(
                    clean,
                    data['typos'][lang],
                    d['i'] + d['f'].length,
                    lang == 'ar',
                  );
            if (style == 'typo' && fold(q) == fold(clean)) {
              final w = RegExp(
                lang == 'ar' ? r'[ء-ي]{4,}' : r'[A-Za-z]{5,}',
              ).firstMatch(q)!;
              q = q.replaceRange(w.start + 1, w.start + 2, '');
            }
            expect(seen.add(q), true, reason: 'duplicate $q');
            expect(
              newFold.add(fold(q)),
              true,
              reason: 'normalized duplicate $q',
            );
            expect(
              oldFold.contains(fold(q)),
              false,
              reason: 'overlap with original cohort $q',
            );
            count++;
            var answer = '', intent = '', mutation = false, err = '';
            final clock = Stopwatch()..start();
            try {
              final r = OfflineAssistantService.reply(
                rawText: q,
                normalized: CasualEnglish.normalize(q),
                target: 'packet-tracer',
              );
              answer = r.text;
              intent = r.intent;
              mutation = r.repairedPlan != null;
            } catch (e) {
              err = e.runtimeType.toString();
              errors++;
            }
            clock.stop();
            if (mutation) mutations++;
            final normal = normalizeDigits(answer);
            final groups = (d['groups'] as List).cast<String>();
            final missing = groups
                .where((p) => !RegExp(p, caseSensitive: false).hasMatch(normal))
                .toList();
            final n = d['n'];
            final isNum = n != null;
            final hit =
                !isNum || RegExp('(?<![0-9])$n(?![0-9])').hasMatch(normal);
            final good = err.isEmpty && !mutation && hit && missing.isEmpty;
            final key = '$lang-$style';
            void inc(Map<String, List<int>> tally, String k) {
              final b = tally.putIfAbsent(k, () => [0, 0, 0, 0]);
              b[0]++;
              if (good) b[1]++;
              if (isNum) {
                b[2]++;
                if (hit) b[3]++;
              }
            }

            inc(buckets, key);
            inc(byFamily, d['f']);
            sink.writeln(
              jsonEncode({
                'id': d['f'] + '-' + d['i'].toString() + '-' + key,
                'family': d['f'],
                'i': d['i'],
                'lang': lang,
                'style': style,
                'prompt': q,
                'expected': n,
                'numberHit': hit,
                'missing': missing,
                'legacy_number_mention': isNum && hit,
                'goal': d['goal'],
                'operands': d['operands'],
                'intent': intent,
                'mutated': mutation,
                'error': err,
                'us': clock.elapsedMicroseconds,
                'reply': answer,
              }),
            );
            if (count % 200 == 0) {
              await sink.flush();
              print('BENCH_REPLY_COUNT $count');
            }
          }
        }
      }
      await sink.close();
      elapsed.stop();
      final summary = {
        'total': count,
        'unique': seen.length,
        'normalized_unique': newFold.length,
        'overlap': 0,
        'errors': errors,
        'mutations': mutations,
        'milliseconds': elapsed.elapsedMilliseconds,
        'legend': [
          'count',
          'execution_evidence_not_quality',
          'expected_number_cases',
          'expected_number_mentioned',
        ],
        'groups': buckets,
        'families': byFamily,
      };
      await File(
        '${dir.path}/summary.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(summary));
      print('BENCH_SUMMARY ${jsonEncode(summary)}');
      expect(count, 1000);
      expect(errors, 0);
      expect(mutations, 0);
    },
    timeout: const Timeout(Duration(minutes: 18)),
  );
}
