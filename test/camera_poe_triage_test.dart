import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/camera_poe_triage.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, words) in [
    (
      'The cameras keep rebooting when I add one. The camera gets power via Ethernet. What can I check today?',
      ['PoE', 'known-good', 'remaining total power budget'],
    ),
    (
      'My powered camera will not turn on. What question should I ask the installer?',
      ['Ask the installer', 'unsupported PoE type'],
    ),
    (
      'كاميرا ما بتشتغل وهي بتاخد طاقة من الكيبل. شو اسأل الفني اللي ركبها؟',
      ['اسأل', 'ميزانية الواط'],
    ),
    (
      'كاميرتي بتفصل وهي بتاخد كهربا من الكبل. شو بقدر افحص بدون تعديل؟',
      ['بدون تعديل', 'لا تفصل'],
    ),
  ]) {
    test(prompt, () {
      final result = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      for (final word in words) {
        expect(result.text, contains(word));
      }
      expect(result.text, isNot(contains('80%')));
      expect(result.repairedPlan, isNull);
    });
  }

  for (final prompt in [
    'My Wi-Fi camera goes dark and uses mains power. How should I check it?',
    'My powered camera draws 18 W and our PoE switch reports 15 W. What can I check?',
    'Build a switch layout with PoE cameras that turn off. Can you?',
  ]) {
    test('Does not guess scope: $prompt', () {
      expect(CameraPoeTriage.answer(prompt, arabic: false), isNull);
    });
  }
}
