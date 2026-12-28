import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/student_ethernet_ring.dart';

void main() {
  test(
    'ring advice reports the real link map without claiming a save or convergence',
    () {
      final rows =
          (jsonDecode(
                    File(
                      '.dart_tool/netbuilder_hard_1000/fixture.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .cast<Map>();
      final rings = rows.where((r) => r['family'] == 'ring').toList();
      expect(rings.length, 40);
      final failures = <String>[];
      for (final r in rings) {
        final prompt = r['prompt'] as String;
        final reply = OfflineAssistantService.reply(
          rawText: prompt,
          normalized: CasualEnglish.normalize(prompt),
          target: 'packet-tracer',
        );
        final count = 3 + (r['i'] as int);
        final ar = r['lang'] == 'ar';
        final cycle = [
          for (var i = 1; i <= count; i++) 'SW$i',
          'SW1',
        ].join(' → ');
        final evidence = [
          cycle,
          ar ? '$count سويتش' : '$count switches',
          ar ? '${count + 2} حاسوب' : '${count + 2} PCs',
          ar ? '${count * 2 + 2} كابلاً' : '${count * 2 + 2} cables',
          ar ? 'لم تُقَس' : 'not measured',
          ar ? 'لم يُحفظ' : 'not saved',
          'STP',
          'SW1',
          'VLAN 1',
        ];
        if (reply.repairedPlan != null ||
            evidence.any((e) => !reply.text.contains(e))) {
          failures.add(r['id'] as String);
        }
      }
      expect(failures, isEmpty, reason: '${40 - failures.length}/40 matched');
    },
  );
  test('unsupported ring requests do not silently invent a draft', () {
    for (final p in [
      'Sketch a generic ring',
      'Can I create a WAN ring with 3 routers?',
      'Draft an isolated Ethernet ring with no spanning-tree support',
    ]) {
      expect(StudentEthernetRing.draft('local', p), isNull);
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(r.text, isNot(contains('SW1 → SW2 → SW3 → SW1')));
      expect(r.repairedPlan, isNull);
    }
  });
}
