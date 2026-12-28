import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

import 'package:net_builder/services/transfer_budget_math.dart';

void main() {
  test(
    'alternate phrasing and read-only boundary controls do not infer unstated units',
    () {
      const answer = TransferBudgetMath.answer;
      const disk =
          'Two simultaneous transfers send 5 and 2 megabytes per second; the shared drive can write 20 megabytes per second total. How many megabytes are written in 3 seconds?';
      expect(answer(disk, arabic: false), startsWith('21 MB reach disk.'));
      const queue =
          'The queue holds 9 MB. Traffic arrives at 2 MB/s while the link serves 6 MB/s. How long until the queue empties if rates stay constant?';
      expect(
        answer(queue, arabic: false),
        startsWith('The queue empties in 9/4 seconds.'),
      );
      expect(
        answer(queue.replaceFirst('6 MB/s', '2 MB/s'), arabic: false),
        startsWith('The queue does not empty'),
      );
      expect(
        answer(queue.replaceFirst('9 MB', '0 MB'), arabic: false),
        startsWith('The queue empties in 0 seconds.'),
      );
      const frame =
          'The link transmits 100 frames per second and adds 0 overhead bytes per frame. What is the overhead alone in bytes per second?';
      expect(
        answer(frame, arabic: false),
        startsWith('0 overhead bytes per second.'),
      );
      for (final q in [
        queue.replaceFirst('2 MB/s', '2 Mb/s'),
        queue.replaceFirst('9 MB', '9 MiB'),
        queue.replaceFirst('rates stay constant', 'rates keep changing'),
        disk.replaceFirst('shared drive', 'separate drive'),
        frame.replaceFirst('bytes per frame', 'bits per frame'),
        'Build a lab. $queue',
        '$frame Export the settings.',
      ]) {
        expect(answer(q, arabic: false), isNull, reason: q);
      }
    },
  );

  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  for (final family in [
    'parallel-disk-cap',
    'frame-overhead-rate',
    'uplink-payback',
  ]) {
    test('40 frozen $family questions have the right calculation and scope', () {
      final familyRows = rows.where((r) => r['family'] == family).toList();
      expect(familyRows, hasLength(40));
      final misses = <String>[];
      for (final r in familyRows) {
        final q = r['prompt'] as String;
        final n = r['expected'];
        final a = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
        );
        final (head, scope) = switch ((family, r['lang'] == 'ar')) {
          ('parallel-disk-cap', false) => ('$n MB reach disk.', 'shared disk'),
          ('parallel-disk-cap', true) => (
            'يصل للقرص: $n ميغابايت.',
            'القرص المشترك',
          ),
          ('frame-overhead-rate', false) => (
            '$n overhead bytes per second.',
            'payload is excluded',
          ),
          ('frame-overhead-rate', true) => (
            'الترويسات: $n بايت بالثانية.',
            'بدون الحمولة',
          ),
          ('uplink-payback', false) => (
            'The queue empties in $n seconds.',
            'net drain',
          ),
          _ => ('الصف بيفضى خلال $n ثانية.', 'التصريف الصافي'),
        };
        if (!a.text.startsWith(head) ||
            !a.text.contains(scope) ||
            a.intent != 'howto' ||
            a.repairedPlan != null) {
          misses.add('${r['id']}: ${a.intent}; ${a.text.split('\n').first}');
        }
      }
      expect(
        misses,
        isEmpty,
        reason:
            '${40 - misses.length}/40 passed; first 4 misses: ${misses.take(4).join(' | ')}',
      );
    });
  }
}
