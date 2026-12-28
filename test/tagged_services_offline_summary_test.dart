import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/tagged_services_lab.dart';

void main() {
  test(
    'tagged lab advice gives exact three gateways, scopes and guest boundary',
    () {
      final rows =
          (jsonDecode(
                    File(
                      '.dart_tool/netbuilder_hard_1000/fixture.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .cast<Map>();
      final cases = rows.where((r) => r['family'] == 'services').toList();
      expect(cases.length, 40);
      final bad = <String>[];
      for (final row in cases) {
        final p = row['prompt'] as String;
        final r = OfflineAssistantService.reply(
          rawText: p,
          normalized: CasualEnglish.normalize(p),
          target: 'packet-tracer',
        );
        final i = row['i'] as int;
        final ar = row['lang'] == 'ar';
        final base = '192.168.${40 + i}';
        final block = i < 3 ? 64 : 128;
        final server = '$base.${block + 34}';
        final evidence = [
          'VLAN ${110 + i}',
          'VLAN ${120 + i}',
          'VLAN ${130 + i}',
          '$base.1/${i < 3 ? 26 : 25}',
          '$base.${block + 1}/27',
          '$base.${block + 33}/30',
          '$base.2',
          '$base.${block - 2}',
          '$base.${block + 2}',
          '$base.${block + 30}',
          server,
          ar ? 'لم يُحفظ' : 'not saved',
          ar ? 'يُمنع HTTP' : 'deny HTTP',
          'DHCP',
          'DNS',
          '802.1Q',
        ];
        if (r.repairedPlan != null ||
            evidence.any((e) => !r.text.contains(e))) {
          bad.add(row['id'] as String);
        }
      }
      expect(bad, isEmpty, reason: '${40 - bad.length}/40 matched');
    },
  );
  test('nonmatching generic/service questions keep their handlers', () {
    for (final p in [
      'What is a VLAN?',
      'Explain DHCP discovery',
      'What is DNS?',
    ]) {
      expect(TaggedServicesLab.draft('local', p), isNull);
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(r.text, isNot(contains('SW-Core')));
      expect(r.repairedPlan, isNull);
    }
  });
}
