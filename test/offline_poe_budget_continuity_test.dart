import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

final rows = [
  [
    "power-correction-en",
    "The swtich has 8 powered ports, powers 3 cameras at 9 watts each and 2 access points at 14 watts each, and has a 50-watt budget. Is that enough?",
    "Correction: only the budget is 65 watts. Same devices and same ports. Is it enough now?",
  ],
  [
    "power-correction-ar",
    "السوتش فيه ٨ منافذ بتغذي. عليه ٣ كاميرات كل وحدة ٩ واط ونقطتين وصول كل وحدة ١٤ واط، ميزانيته ٥٠ واط. بكفي؟",
    "تصحيح: بس الميزانية ٦٥ واط، نفس الأجهزة ونفس المنافذ. هلق بكفي؟",
  ],
];
AssistantReply ask(String q, [List<ChatMessage> history = const []]) =>
    OfflineAssistantService.reply(
      rawText: q,
      normalized: CasualEnglish.normalize(q),
      target: 'packet-tracer',
      history: history,
    );
void main() {
  for (final row in rows) {
    test(row.first, () {
      final first = ask(row[1]);
      final arabic = row.first.endsWith('ar');
      expect(
        first.text,
        allOf(
          contains('55'),
          contains('50'),
          contains(arabic ? '5 من 8' : '5 of 8'),
          contains(arabic ? 'لا تكفي' : 'exceeds'),
        ),
      );
      for (final q in [row[2], arabic ? '٦٥ واط، مو ٥٠' : '65 W, not 50']) {
        final after = ask(q, [
          ChatMessage(role: 'user', text: row[1]),
          ChatMessage(role: 'model', text: first.text),
        ]);
        expect(
          after.text,
          allOf(
            contains('55'),
            contains('65'),
            contains('10'),
            contains(arabic ? 'كل منفذ' : 'per-port'),
          ),
        );
        expect(after.repairedPlan, isNull);
      }
    });
  }
  test(
    'no correction without stated load, wrong prior budget, or additional hardware change',
    () {
      final prev = rows.first[1];
      expect(
        ContextualQuantitative.correctedPoeBudget(
          '65 W, not 50',
          arabic: false,
          previousUser: 'A printer works but the internet does not.',
        ),
        isNull,
      );
      expect(
        ContextualQuantitative.correctedPoeBudget(
          '65, not 50',
          arabic: false,
          previousUser: prev,
        ),
        isNull,
      );
      expect(
        ContextualQuantitative.correctedPoeBudget(
          'Build the network now. 65 W, not 50.',
          arabic: false,
          previousUser: prev,
        ),
        isNull,
      );
      expect(
        ContextualQuantitative.correctedPoeBudget(
          '65 W, not 50',
          arabic: false,
          previousUser: null,
        ),
        isNull,
      );
      expect(
        ContextualQuantitative.correctedPoeBudget(
          '65 W, not 40',
          arabic: false,
          previousUser: prev,
        ),
        isNull,
      );
      expect(
        ContextualQuantitative.correctedPoeBudget(
          '65 W, not 50, and add a camera',
          arabic: false,
          previousUser: prev,
        ),
        isNull,
      );
      expect(
        ask(prev.replaceFirst('8 powered', '4 powered')).text,
        contains('not enough powered ports'),
      );
    },
  );
}
