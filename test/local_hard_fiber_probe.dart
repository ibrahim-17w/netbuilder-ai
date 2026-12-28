import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';
import 'package:net_builder/services/hard_fiber_margin.dart';

void main() {
  test('frozen fiber margin', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'fiber-margin')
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
      if (!a.text.startsWith(r['lang'] == 'ar' ? '$n dB فوق' : '$n dB above') ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => HardFiberMargin.answer(s, arabic: false);
    expect(a(p.replaceFirst('-19 dBm', '-23 dBm')), startsWith('0 dB at'));
    expect(a(p.replaceFirst('-19 dBm', '-25 dBm')), startsWith('2 dB below'));
    expect(a(p.replaceFirst('-19 dBm', '-19 dB')), isNull);
    expect(a(p.replaceFirst('rated minimum', 'typical output')), isNull);
    expect(
      ReadOnlyNetworkAdvice.authority('$p Build a new network.', arabic: false),
      isNull,
    );
  });
}
