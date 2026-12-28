import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/hard_plan_feasibility.dart';

void main() {
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_hard_1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map>();
  for (final family in ['campus', 'ospf', 'serial']) {
    test(
      '$family keeps the stated constraint and reports an exact conditional plan',
      () {
        final selected = rows.where((r) => r['family'] == family).toList();
        expect(selected.length, 40);
        final bad = <String>[];
        for (final row in selected) {
          final p = row['prompt'] as String;
          final r = OfflineAssistantService.reply(
            rawText: p,
            normalized: CasualEnglish.normalize(p),
            target: 'packet-tracer',
          );
          final i = row['i'] as int;
          final ar = row['lang'] == 'ar';
          final a = 57 + 2 * i, b = 20 + i, c = 12 + i;
          final proof = <String>[];
          if (family == 'campus') {
            final base = '10.64.${8 + 2 * i}';
            final grown = (a * (120 + 3 * i) + 99) ~/ 100;
            final extra = grown - a;
            proof.addAll([
              'VLAN ${110 + i}',
              'VLAN ${120 + i}',
              'VLAN ${130 + i}',
              '$base.0/25',
              '$base.128/27',
              '$base.160/${c < 14 ? 28 : 27}',
              '$base.2–$base.126',
              '$base.130–$base.158',
              '$base.162–$base.${c < 14 ? 174 : 190}',
              '$base.${c < 14 ? 176 : 192}/30',
              '$grown',
              '$extra',
              '${grown + b + c}',
              ar ? 'أي مبنى' : 'Which building',
            ]);
          }
          if (family == 'ospf') {
            final base = '10.${40 + i}.0';
            final firstSize = a + 4 <= 64 ? 64 : 128;
            final thirdSize = c + 3 <= 16 ? 16 : 32;
            final transit = firstSize + 32 + thirdSize;
            proof.addAll([
              'OSPF area 0',
              'R1-R2',
              'R2-R3',
              'R3-R1',
              '$base.0/${firstSize == 64 ? 26 : 25}',
              '$base.$firstSize/27',
              '$base.${firstSize + 32}/${thirdSize == 16 ? 28 : 27}',
              '$base.$transit/30',
              '$base.${transit + 4}/30',
              '$base.${transit + 8}/30',
              '$base.2',
              '$base.3',
              'DHCP relay',
              '${a + 2}',
              '${b + 1}',
              '${c + 1}',
              ar ? 'ما حفظت' : 'No draft was saved',
            ]);
          }
          if (family == 'serial') {
            final base = '10.${40 + i}.240';
            proof.addAll([
              '$base.0/30',
              '$base.4/30',
              '$base.1',
              '$base.2',
              '$base.5',
              '$base.6',
              'R1-R2',
              'R2-R3',
              'DCE: R1',
              'DCE: R2',
              'DTE: R2',
              'DTE: R3',
              'RIPv2',
              'auto-summary',
              '${a + 1} / ${b + 1} / ${c + 1}',
              ar ? 'واجهات Serial' : 'Serial interfaces',
            ]);
          }
          if (r.repairedPlan != null ||
              proof.any(
                (v) => !r.text
                    .replaceAll('–', '-')
                    .contains(v.replaceAll('–', '-')),
              )) {
            bad.add(
              '${row['id']}: ${proof.where((v) => !r.text.replaceAll('–', '-').contains(v.replaceAll('–', '-'))).join(", ")}',
            );
          }
        }
        expect(bad, isEmpty, reason: '${40 - bad.length}/40 matched');
      },
    );
  }
  test('campus invalid or too-small parents are not allocated', () {
    final sample =
        rows.firstWhere((r) => r['id'] == 'campus-0-en-clean')['prompt']
            as String;
    for (final cidr in ['10.64.9.0/23', '10.64.8.0/26', '10.64.999.0/23']) {
      final reply = HardPlanFeasibility.unsupportedCampus(
        sample.replaceFirst('10.64.8.0/23', cidr),
        arabic: false,
      )!;
      expect(reply, isNot(contains('DHCP range')));
    }
  });
}
