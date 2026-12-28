import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';
import 'package:net_builder/services/hard_mtu_payload.dart';

void main() {
  test('frozen MTU payload', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'mtu')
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
      if (!a.text.startsWith(r['lang'] == 'ar' ? '$n بايت' : '$n bytes') ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => HardMtuPayload.answer(s, arabic: false);
    expect(a(p.replaceFirst('1500 bytes', '28 bytes')), startsWith('0 bytes'));
    expect(
      a(p.replaceFirst('1500 bytes', '27 bytes')),
      startsWith('Even the overhead'),
    );
    expect(a(p.replaceFirst('1500 bytes', '1500 bits')), isNull);
    expect(a(p.replaceFirst('L3 MTU', 'Ethernet frame size')), isNull);
    expect(
      ReadOnlyNetworkAdvice.authority('$p Build a new network.', arabic: false),
      isNull,
    );
  });
}
