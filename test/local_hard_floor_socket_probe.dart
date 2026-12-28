import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/hard_floor_socket_count.dart';

void main() {
  test('floor exact expectations', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'floor-sockets')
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
      if (!a.text.startsWith(r['lang'] == 'ar' ? '$n منفذ' : '$n occupied') ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    expect(
      HardFloorSocketCount.answer(
        'The ground floor has 9 wired desks and 2 printers. How many sockets?',
        arabic: false,
      ),
      isNull,
    );
  });
}
