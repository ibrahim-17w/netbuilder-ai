import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_network_advice.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, ar, expected) in [
    (
      'Browsing is fine, but our video calls freeze whenever my laptop is uploading a big file. What can I try now?',
      false,
      ['same video call', 'upload you control'],
    ),
    (
      'Our meeting is on a video call that keeps freezing during file uploding; what can I do without interrupting our tills?',
      false,
      ['after it finishes naturally', 'does not identify'],
    ),
    (
      'مكالمة الفيديو بتعلق لما عم يرفع زميلي ملفات كبيرة. شوو جرب من دون شراء شي؟',
      true,
      ['نفس مكالمة الفيديو', 'انتظر ليخلص'],
    ),
    (
      'My shop has 2 internet connections going through the same router. If the router loses pwoer, what can I check?',
      false,
      ['power light', 'without unplugging', 'separate device'],
    ),
    (
      'جبنا خطين نت بنفس الرواتر، وإذا انقطعت الكهربا بيوقفوا؟ شو السؤال اللي اسأله للي ركبها؟',
      true,
      ['لمبة الكهربا', 'فينا نستخدم واحد'],
    ),
    (
      'We have two ISP links using one box. If it goes offline, what can I see without interrupting the tills?',
      false,
      ['power light', 'while the tills'],
    ),
  ]) {
    test(prompt, () {
      final reply = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto');
      expect(reply.repairedPlan, isNull);
      for (final fragment in expected) {
        expect(reply.text, contains(fragment));
      }
      expect(
        BeginnerNetworkAdvice.connectionTriage(prompt, arabic: ar),
        isNotNull,
      );
    });
  }

  test('leaves explicit builds, generic calls, and independent paths alone', () {
    for (final prompt in [
      'Build a Packet Tracer network with two Internet lines on one box. How does power affect this?',
      'My video call freezes sometimes. What should I buy?',
      'Two internet lines on two independent routers lose power. How do I plan?',
      'Configure upload settings for video calls that freeze when we upload. What commands do I use?',
    ]) {
      expect(
        BeginnerNetworkAdvice.connectionTriage(prompt, arabic: false),
        isNull,
      );
    }
  });
}
