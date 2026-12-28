import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test('two routed branches state both local networks and both next hops', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>();
    final branches = rows.where((r) => r['family'] == 'vlan-site').toList();
    expect(branches.length, 40);
    final bad = <String>[];
    for (final row in branches) {
      final p = row['prompt'] as String;
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      final i = row['i'] as int;
      final ar = row['lang'] == 'ar';
      final base = '172.20.${40 + i}';
      final block = i < 3 ? 64 : 128;
      final transit = block + 32;
      final must = [
        'VLAN ${110 + i}',
        '$base.0/24',
        '$base.0/${i < 3 ? 26 : 25}',
        '$base.$block/27',
        '$base.$transit/30',
        '$base.${transit + 1}',
        '$base.${transit + 2}',
        '$base.1',
        '$base.${block + 1}',
        '${57 + 2 * i}',
        '${20 + i}',
        ar ? 'لم يُحفظ' : 'not saved',
      ];
      if (r.repairedPlan != null || must.any((v) => !r.text.contains(v))) {
        bad.add(row['id'] as String);
      }
    }
    expect(bad, isEmpty, reason: '${40 - bad.length}/40 matched');
  });
}
