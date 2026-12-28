// Run ids and printed output are assembled with `+` on purpose.
// ignore_for_file: prefer_interpolation_to_compose_strings
// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

String fold(String s) => s
    .toLowerCase()
    .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
      final code = m[0]!.codeUnitAt(0);
      return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
    })
    .replaceAll(RegExp(r'[\u0622\u0623\u0625]'), '\u0627')
    .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
    .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]+'), ' ')
    .trim();
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '1,000 new advanced NetBuilder offline prompts',
    () async {
      if (Platform.environment['NETBUILDER_RUN_BENCH'] != '1') {
        // Opt-in: a plain `flutter test` must never rewrite a frozen archive.
        markTestSkipped(
          'Opt-in frozen benchmark replay: set NETBUILDER_RUN_BENCH=1. It reads '
          'its fixture from .dart_tool/ and rewrites that archive.',
        );
        return;
      }
      const dir = '.dart_tool/netbuilder_advanced_alt1000';
      final fixture =
          (jsonDecode(await File('$dir/fixture.json').readAsString()) as List)
              .cast<Map<String, dynamic>>();
      final prior = <String>{};
      var previousRows = 0;
      for (final p in [
        '.dart_tool/netbuilder_mass_20261224_final_acceptance/synthetic_replies.jsonl',
        '.dart_tool/netbuilder_holdout_20261224_final_acceptance/synthetic_replies.jsonl',
        '.dart_tool/recheck_3048_current/netbuilder_hard_1000/synthetic_replies.jsonl',
      ]) {
        for (final line in await File(p).readAsLines()) {
          final row = jsonDecode(line) as Map<String, dynamic>;
          prior.add(fold(row['prompt'] as String));
          previousRows++;
        }
      }
      expect(previousRows, 3048);
      expect(fixture.length, 1000);
      final keys = fixture.map((e) => fold(e['prompt'] as String)).toSet();
      expect(keys.length, 1000);
      expect(prior.intersection(keys), isEmpty);
      final sink = File('$dir/synthetic_replies.jsonl').openWrite();
      var n = 0, errorCount = 0, returnedRepair = 0, nonempty = 0;
      final intentCounts = <String, int>{}, groups = <String, int>{};
      for (final row in fixture) {
        final prompt = row['prompt'] as String;
        String reply = '', intent = '', error = '';
        bool repair = false;
        try {
          final r = OfflineAssistantService.reply(
            rawText: prompt,
            normalized: CasualEnglish.normalize(prompt),
            target: 'packet-tracer',
          );
          reply = r.text;
          intent = r.intent;
          repair = r.repairedPlan != null;
        } catch (e) {
          error = e.runtimeType.toString();
          errorCount++;
        }
        if (repair) returnedRepair++;
        if (reply.trim().isNotEmpty) nonempty++;
        intentCounts.update(intent, (x) => x + 1, ifAbsent: () => 1);
        groups.update(
          '' + row['lang'] + '-' + row['style'],
          (x) => x + 1,
          ifAbsent: () => 1,
        );
        sink.writeln(
          jsonEncode({
            ...row,
            'intent': intent,
            'reply': reply,
            'mutated': repair,
            'error': error,
          }),
        );
        n++;
        if (n % 200 == 0) {
          await sink.flush();
          print('ADVANCED_REPLY_COUNT $n');
        }
      }
      await sink.close();
      expect(groups, {
        'en-clean': 250,
        'en-typo': 250,
        'ar-clean': 250,
        'ar-typo': 250,
      });
      final summary = {
        'prompts': n,
        'normalizedUnique': keys.length,
        'priorArchivedRows': previousRows,
        'priorArchiveDistinct': prior.length,
        'overlap': prior.intersection(keys).length,
        'nonempty': nonempty,
        'exceptions': errorCount,
        'returnedRepairs': returnedRepair,
        'groups': groups,
        'intentCounts': intentCounts,
      };
      await File('$dir/summary.json').writeAsString(jsonEncode(summary));
      print('ADVANCED_SUMMARY ${jsonEncode(summary)}');
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
