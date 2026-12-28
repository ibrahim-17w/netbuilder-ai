import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const prompts = <String>[
  "عندي سويتشين كل واحد ٢٤ منفذ. ربطتن ببعض بمنفذ من كل سويتش، ومنفذ إضافي للراوتر. قديش ضل للمكاتب؟",
  "Our DHCP range is .100 to .150 inclusive. The boss says it holds 50 laptops. Is that right if no addresses are excluded?",
  "مجال DHCP من ‎.100 لـ ‎.150 شامل الطرفين وبلا استثناءات. المدير قال بيساع ٥٠ لابتوب، صح؟",
];
String ask(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
).text;
void main() {
  test(
    'Arabic physical switch port question accounts for interlink and router',
    () {
      expect(ask(prompts[0]), contains('45 منفذ'));
      expect(ask(prompts[0].replaceFirst('٢٤', '٤٨')), contains('93 منفذ'));
    },
  );
  test('explicit inclusive DHCP ranges count both valid endpoints', () {
    for (final q in prompts.skip(1)) {
      expect(ask(q), contains('51'));
      expect(ask(q.replaceFirst('.150', '.122')), contains('23'));
      expect(ask(q.replaceFirst('.150', '.999')), isNot(contains('900')));
    }
  });
}
