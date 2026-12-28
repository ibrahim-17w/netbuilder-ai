import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/measured_network_math.dart';

void main() {
  const labels = {
    'RPO': ['RPO missed; RTO met.', 'هدف RPO ما تحقق، وهدف RTO تحقق.'],
    'RTO': ['RPO met; RTO missed.', 'هدف RPO تحقق، وهدف RTO ما تحقق.'],
    'RPO RTO': ['Both objectives missed.', 'ولا هدف تحقق.'],
    'neither': ['Both objectives met.', 'الهدفين تحققوا.'],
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
              'backup-change-window',
              'recovery-goal-diagnosis',
            }.contains(r['family']),
          )
          .toList();
  test(
    '80 frozen maintenance and recovery prompts included',
    () => expect(rows, hasLength(80)),
  );
  test('maintenance/recovery refuses ambiguous timing and action requests', () {
    final a =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'backup-change-window' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    final b =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'recovery-goal-diagnosis' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    expect(
      MeasuredNetworkMath.maintenanceReview(
        a.replaceFirst('sequentially', 'possibly overlapping'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.maintenanceReview(
        a.replaceFirst('verification 12', 'verification 12 hours'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.maintenanceReview(
        a.replaceFirst('reserved rollback 17', 'unknown rollback time'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.maintenanceReview(
        '$a Run the change.',
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.maintenanceReview(
        b.replaceFirst('20 minutes', '20 hours'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.maintenanceReview(
        b.replaceFirst(
          'Last usable backup was 11 minutes before incident',
          'No usable backup yet',
        ),
        arabic: false,
      ),
      isNull,
    );
  });
  for (final r in rows) {
    test('maintenance recovery offline ${r['id']}', () {
      final q = r['prompt'] as String,
          n = r['expected'],
          ar = r['lang'] == 'ar';
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      if (r['family'] == 'backup-change-window') {
        expect(
          a.text,
          startsWith(
            ar ? 'النقص المخطّط: $n دقيقة.' : 'Planned shortfall: $n minutes.',
          ),
        );
        expect(a.text, contains(ar ? 'مو ضمان' : 'not a guarantee'));
      } else {
        expect(a.text, startsWith(labels[n]![ar ? 1 : 0]));
        expect(
          a.text,
          contains(
            ar ? 'مو قياس لفقد البيانات الفعلي' : 'not measured data loss',
          ),
        );
      }
      expect(a.intent, 'howto');
      expect(a.repairedPlan, isNull);
    });
  }
}
