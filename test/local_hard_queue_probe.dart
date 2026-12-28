import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  test('exact buffer and unit guards', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'buffer')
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
      if (!a.text.startsWith(
            r['lang'] == 'ar' ? '$n ميغابايت عشري' : '$n decimal MB',
          ) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => ReadOnlyNetworkAdvice.authority(s, arabic: false);
    expect(
      a(p.replaceFirst('input is 48', 'input is 24')),
      startsWith('0 decimal MB'),
    );
    expect(
      a(p.replaceFirst('input is 48', 'input is 33')),
      startsWith('0.625 decimal MB'),
    );
    for (final x in [
      p.replaceFirst('Mbps', 'MBps'),
      p.replaceFirst('starting empty', 'starting nearly full'),
      '$p Build a new network.',
    ]) {
      expect(a(x), isNull);
    }
  });
}
