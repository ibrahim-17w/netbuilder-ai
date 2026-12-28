import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

final prompts = <String>[
  "Our 8-port PoE switch powers four 15-watt cameras and two 20-watt access points. It says 65 watts total. Is having spare ports enough?",
  "السويتش ٨ منافذ PoE وميزانيته ٦٥ واط. عليه ٤ كاميرات كل وحدة ١٥ واط ونقطتين وصول كل وحدة ٢٠. كافي مادام في منافذ فاضية؟",
];
String ask(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
).text;
void main() {
  test(
    'novice PoE question uses stated power instead of spare ports in both languages',
    () {
      for (final q in prompts) {
        final a = ask(q);
        expect(
          a,
          allOf(
            contains('100'),
            contains('65'),
            anyOf(contains('exceeds'), contains('لا تكفي')),
          ),
        );
      }
    },
  );
  test('PoE arithmetic is derived from supplied ratings', () {
    final a = ask(
      prompts.first
          .replaceFirst('four 15', 'three 10')
          .replaceFirst('65 watts', '90 watts'),
    );
    expect(
      a,
      allOf(contains('70 W'), contains('90 W'), contains('fits on paper')),
    );
  });
}
