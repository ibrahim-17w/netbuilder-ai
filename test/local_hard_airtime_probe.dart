import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  test('frozen airtime', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'wifi-airtime')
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
            r['lang'] == 'ar'
                ? '$n ملي ثانية متبقية'
                : '$n ms of airtime remains',
          ) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => ReadOnlyNetworkAdvice.authority(s, arabic: false);
    expect(a(p.replaceFirst('100 ms', '45 ms')), startsWith('0 ms'));
    expect(
      a(p.replaceFirst('100 ms', '40 ms')),
      startsWith('5 ms over budget'),
    );
    for (final x in [
      p.replaceFirst('takes 2 ms', 'takes 2 Mbps'),
      p.replaceFirst('in the same window', 'in a later window'),
      '$p Build a new network.',
    ]) {
      expect(a(x), isNull);
    }
  });
}
