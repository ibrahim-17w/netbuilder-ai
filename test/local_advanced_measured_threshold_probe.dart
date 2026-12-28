import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/measured_network_math.dart';

void main() {
  const path = {
    'A': ['Only path A meets both limits.', 'المسار A فقط بيحقق الشرطين.'],
    'B': ['Only path B meets both limits.', 'المسار B فقط بيحقق الشرطين.'],
    'AB': ['Both paths meet both limits.', 'المسارين بيحققوا الشرطين.'],
    'neither': ['Neither path meets both limits.', 'ولا مسار بيحقق الشرطين.'],
  };
  const loss = {
    'wired': ['Only wired is above the cutoff.', 'السلك بس فوق العتبة.'],
    'wireless': ['Only Wi-Fi is above the cutoff.', 'الواي فاي بس فوق العتبة.'],
    'wired wireless': ['Both are above the cutoff.', 'القياسين فوق العتبة.'],
    'neither': ['Neither is above the cutoff.', 'ولا قياس فوق العتبة.'],
  };
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .where(
            (r) => const {
              'asymmetric-budget',
              'loss-threshold-evidence',
            }.contains(r['family']),
          )
          .toList();
  test(
    '80 frozen threshold prompts included',
    () => expect(rows, hasLength(80)),
  );
  test('threshold specialist rejects invalid or modified premises', () {
    final p =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'asymmetric-budget' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    final l =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'loss-threshold-evidence' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    expect(
      MeasuredNetworkMath.measuredThresholds(
        p.replaceFirst('1 %.', '101 %.'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.measuredThresholds(
        l.replaceFirst('0 of 100', '101 of 100'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.measuredThresholds(
        l.replaceFirst('2 of 100', '2 of 50'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.measuredThresholds(
        '$l Reconfigure Wi-Fi.',
        arabic: false,
      ),
      isNull,
    );
  });
  for (final r in rows) {
    test('threshold offline ${r['id']}', () {
      final q = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final ar = r['lang'] == 'ar';
      final comparison = r['family'] == 'asymmetric-budget';
      expect(
        a.text,
        startsWith((comparison ? path : loss)[r['expected']]![ar ? 1 : 0]),
      );
      if (!comparison) {
        expect(
          a.text,
          contains(ar ? 'ما بيثبت السبب' : 'does not establish a cause'),
        );
      }
      expect(a.intent, 'howto');
      expect(a.repairedPlan, isNull);
    });
  }
}
