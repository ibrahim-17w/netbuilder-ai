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
              'post-failure-cap',
              'parallel-failover-proposal',
            }.contains(r['family']),
          )
          .toList();
  test('frozen continuity scope count', () => expect(rows, hasLength(80)));
  test('continuity specialist does not assume units, shares, or consent', () {
    final wan =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'post-failure-cap' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    final conduit =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'parallel-failover-proposal' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    expect(
      MeasuredNetworkMath.continuity(
        wan.replaceFirst('100 Mbps', '100 MB/s'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.continuity(
        wan.replaceFirst('are independent', 'share one path'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      MeasuredNetworkMath.continuity('$conduit Apply changes.', arabic: false),
      isNull,
    );
    expect(
      MeasuredNetworkMath.continuity(
        conduit.replaceFirst('One conduit failure', 'Two conduit failures'),
        arabic: false,
      ),
      isNull,
    );
  });
  for (final r in rows) {
    test('continuity offline ${r['id']}', () {
      final q = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final ar = r['lang'] == 'ar',
          n = r['expected'],
          fit = r['condition'] == 'feasible';
      final wan = r['family'] == 'post-failure-cap';
      final expected = wan
          ? (ar ? 'التأجيل المطلوب: $n ميغابت' : 'Defer $n Mbps.')
          : (ar ? 'بأسوأ حالة بيضل $n خط' : 'Worst case: $n links survive.');
      expect(a.text, startsWith(expected));
      if (!wan) {
        expect(
          a.text,
          contains(
            ar
                ? (fit ? 'الشرط متحقق.' : 'الشرط مو متحقق.')
                : (fit ? 'Requirement met.' : 'Requirement not met.'),
          ),
        );
      }
      expect(a.intent, 'howto');
      expect(a.repairedPlan, isNull);
    });
  }
}
