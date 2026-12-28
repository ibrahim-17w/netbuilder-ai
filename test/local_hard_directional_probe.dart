import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  test('directional hard cases', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'cross-link')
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
      if (!a.text.contains(
            r['lang'] == 'ar'
                ? 'الأدنى $n'
                : 'shortfall in that direction is $n',
          ) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    expect(
      ReadOnlyNetworkAdvice.authority(
        'Build a network with switches A and B and 2 security cameras',
        arabic: false,
      ),
      isNull,
    );
  });
}
