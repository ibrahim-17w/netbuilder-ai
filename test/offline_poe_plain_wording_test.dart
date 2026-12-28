import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const en =
      'The switch powers 2 cameras at 8 watts each and 2 access points at 12 watts each. It says 31 watts total. Is having spare ports enough?';
  const ar =
      'السويتش بيغذي ٢ كاميرات كل وحدة ٨ واط ونقطتين وصول كل وحدة ١٢ واط، ميزانيته ٣١ واط. بكفي إذا في منافذ فاضية؟';
  String ask(String q) => OfflineAssistantService.reply(
    rawText: q,
    normalized: CasualEnglish.normalize(q),
    target: 'packet-tracer',
  ).text;
  test(
    'novice shorthand without PoE acronym earns the actual watts budget',
    () {
      expect(
        ask(en),
        allOf(contains('40 W'), contains('31 W'), contains('exceeds')),
      );
      expect(
        ask(ar),
        allOf(contains('40 واط'), contains('31 واط'), contains('لا تكفي')),
      );
    },
  );
  test('network data links alone do not imply switch power', () {
    expect(
      ContextualQuantitative.statedPoeBudget(
        en.replaceFirst('switch powers', 'switch connects'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      ContextualQuantitative.statedPoeBudget(
        en.replaceFirst('8 watts each', '8 watts total'),
        arabic: false,
      ),
      isNull,
    );
  });
}
