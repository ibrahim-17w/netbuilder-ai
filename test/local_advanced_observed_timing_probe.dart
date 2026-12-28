import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/measured_network_math.dart';

void main() {
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .where(
            (r) => const {
              'observed-uptime',
              'propagation-half',
            }.contains(r['family']),
          )
          .toList();
  test('80 frozen timing prompts included', () => expect(rows, hasLength(80)));
  test('timing guards and exact half milliseconds', () {
    final a =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'observed-uptime' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    final b =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'propagation-half' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    expect(
      MeasuredNetworkMath.observedTiming(
        a.replaceFirst('13 minutes', '481 minutes'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.observedTiming(
        '$a Export availability.',
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.observedTiming(
        b.replaceFirst('symmetric', 'asymmetric'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.observedTiming(
        b.replaceFirst('12 ms', '41 ms'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.observedTiming(
        b.replaceFirst('40 ms', '41 ms'),
        arabic: false,
      ),
      startsWith('One-way propagation: 14.5 ms.'),
    );
  });
  for (final r in rows) {
    test('observed timing offline ${r['id']}', () {
      final q = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final ar = r['lang'] == 'ar', n = r['expected'];
      final uptime = r['family'] == 'observed-uptime';
      expect(
        a.text,
        startsWith(
          uptime
              ? (ar
                    ? 'وقت التشغيل المرصود: $n دقيقة.'
                    : 'Observed uptime: $n minutes.')
              : (ar
                    ? 'زمن الانتشار باتجاه واحد: $n ملي ثانية.'
                    : 'One-way propagation: $n ms.'),
        ),
      );
      expect(
        a.text,
        contains(
          uptime
              ? (ar ? 'خلال فترة الرصد فقط' : 'only the observed window')
              : (ar ? 'بافتراض التناظر' : 'under the stated symmetry'),
        ),
      );
      expect(a.intent, 'howto');
      expect(a.repairedPlan, isNull);
    });
  }
}
