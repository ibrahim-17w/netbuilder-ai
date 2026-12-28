import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';
import 'package:net_builder/services/hard_exact_summary.dart';

void main() {
  test('frozen exact summaries', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'summarize')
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
      final d = 40 + (r['i'] as int);
      final routes = RegExp(
        r'\d+\.\d+\.\d+\.\d+/\d+',
      ).allMatches(a.text).map((x) => x[0]).toList();
      if (routes.join(',') != '10.$d.0.0/23,10.$d.2.0/24' ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => HardExactSummary.answer(s, arabic: false);
    expect(
      a(p.replaceFirst('10.40.2.0/24', '10.40.1.0/24')),
      contains('One exact CIDR route: 10.40.0.0/23'),
    );
    expect(
      a(p.replaceFirst('10.40.1.0/24', '10.40.4.0/24')),
      contains('10.40.0.0/24, 10.40.2.0/24, 10.40.4.0/24'),
    );
    expect(a(p.replaceFirst('10.40.1.0/24', '10.40.1.1/24')), isNull);
    expect(a(p.replaceFirst('10.40.1.0/24', '10.40.1.0/240')), isNull);
    expect(
      ReadOnlyNetworkAdvice.authority('$p Build a new network.', arabic: false),
      isNull,
    );
  });
}
