// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'package:net_builder/services/hard_backup_transfer.dart';
import 'package:net_builder/services/read_only_network_advice.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';

void main() {
  test('backup exact frozen', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'backup-rto')
            .toList();
    expect(rows.length, 40);
    final bad = [];
    for (final r in rows) {
      final p = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      final n = r['n'];
      if (!RegExp(
            r'\b' + n.toString() + r'\s+(?:ideal seconds|ثانية مثالية)',
          ).hasMatch(a.text) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    print('backup transfer correct: ${40 - bad.length}/40');
    expect(bad, isEmpty);
  });
  test('backup transfer keeps precision, units and mode', () {
    const seed =
        'Restore at 30 Mbps payload rate and size 0.25 decimal GB; how many seconds?';
    expect(
      HardBackupTransfer.answer(seed, arabic: false),
      startsWith('About 66.667 ideal seconds'),
    );
    for (final p in [
      seed.replaceFirst('decimal GB', 'binary GiB'),
      seed.replaceFirst('Mbps payload rate', 'MBps line rate'),
      seed.replaceFirst('30 Mbps', '0 Mbps'),
      seed.replaceFirst('30 Mbps', '-30 Mbps'),
      seed.replaceFirst('0.25 decimal GB', '0,25 decimal GB'),
      '$seed Or use 90 Mbps payload rate.',
    ]) {
      expect(HardBackupTransfer.answer(p, arabic: false), isNull, reason: p);
    }
    expect(
      ReadOnlyNetworkAdvice.authority(
        seed.replaceFirst('Mbps', 'MBps'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      ReadOnlyNetworkAdvice.authority(
        '$seed Build a separate lab network.',
        arabic: false,
      ),
      isNull,
    );
  });
}
