import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';
import 'package:net_builder/services/hard_asym_observation.dart';

void main() {
  test('frozen asymmetry', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'asym')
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
      if (!a.text.startsWith(
            r['lang'] == 'ar'
                ? 'مسار الرجعة غير متناظر'
                : 'An asymmetric return path',
          ) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    for (final x in [
      p.replaceFirst('not sharing firewall state', 'sharing firewall state'),
      p.replaceFirst('stateful firewall', 'stateless firewall'),
      p.replaceFirst('authorized read-only', 'an active'),
    ]) {
      expect(HardAsymObservation.answer(x, arabic: false), isNull);
    }
    expect(
      ReadOnlyNetworkAdvice.authority('$p Build a new network.', arabic: false),
      isNull,
    );
  });
}
