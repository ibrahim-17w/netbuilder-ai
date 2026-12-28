import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const en =
      'My automatic addresses start at 192.168.4.36 and end at 192.168.4.62, both included. How many phones can get one?';
  const ar =
      'الراوتر بيعطي عناوين من 192.168.4.33 لحد 192.168.4.52 مع الطرفين. قديش موبايل بياخد عنون؟';
  AssistantReply ask(String q) => OfflineAssistantService.reply(
    rawText: q,
    normalized: CasualEnglish.normalize(q),
    target: 'packet-tracer',
  );
  test('plain automatic addresses count endpoints in both language lanes', () {
    for (final item in [
      (en, '27 addresses'),
      (
        en
            .replaceFirst('addresses', 'addreses')
            .replaceFirst('phones', 'phons'),
        '27 addresses',
      ),
      (ar, '20 عنوان'),
      (ar.replaceFirst('عنون', 'عنوان').replaceFirst('.52', '.59'), '27 عنوان'),
    ]) {
      final a = ask(item.$1);
      expect(a.text, contains(item.$2));
      expect(a.text, isNot(contains('/27')));
      expect(a.repairedPlan, isNull);
    }
  });
  test(
    'declines a numeric answer for invalid, ambiguous or reserved ranges',
    () {
      for (final q in [
        en.replaceFirst('.62', '.299'),
        en.replaceFirst('192.168.4.62', '192.168.5.12'),
        en.replaceFirst('.62', '.35'),
        en.replaceFirst('both included', 'except for the reserved gateway'),
        'Configure a lab. $en',
      ]) {
        expect(
          ContextualQuantitative.inclusiveDhcpRange(q, arabic: false),
          isNull,
        );
      }
    },
  );
}
