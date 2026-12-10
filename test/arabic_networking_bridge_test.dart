import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/dialogue_followup.dart';
import 'package:net_builder/services/fault_report.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test('ArabicNetworkingBridge translates idioms and is idempotent', () {
    const input = 'الراوتر لا يبنق والسويتش بطيء';
    final once = ArabicNetworkingBridge.bridge(input);
    final twice = ArabicNetworkingBridge.bridge(once);
    expect(once, contains('router'));
    expect(once, contains('cannot'));
    expect(once, contains('ping'));
    expect(once, contains('switch'));
    expect(once, contains('slow'));
    expect(twice, equals(once));
  });

  test(
    'Arabic follow-ups map into DialogueFollowup and resume last answer',
    () {
      expect(DialogueFollowup.read('لماذا؟').kind, FollowUpKind.why);
      expect(DialogueFollowup.read('أقصر').kind, FollowUpKind.shorter);
      expect(DialogueFollowup.read('أبسط').kind, FollowUpKind.simpler);
      expect(
        DialogueFollowup.read('اعطني الأوامر').kind,
        FollowUpKind.commands,
      );
      expect(DialogueFollowup.read('كيف أتحقق').kind, FollowUpKind.verify);
      expect(DialogueFollowup.read('لسه مش شغال').kind, FollowUpKind.retry);

      final first = OfflineAssistantService.reply(
        rawText: 'ما هو OSPF؟',
        normalized: CasualEnglish.normalize('ما هو OSPF؟'),
        target: 'packet-tracer',
      );
      expect(first.text, isNotEmpty);

      final whyReply = OfflineAssistantService.reply(
        rawText: 'لماذا؟',
        normalized: CasualEnglish.normalize('لماذا؟'),
        target: 'packet-tracer',
        history: [
          const ChatMessage(role: 'user', text: 'ما هو OSPF؟'),
          ChatMessage(role: 'model', text: first.text),
        ],
      );
      expect(whyReply.intent, 'howto');
      expect(whyReply.text, isNot(equals(first.text)));
    },
  );

  test(
    'Arabic fault reports route to troubleshooting instead of vague prompt',
    () {
      expect(FaultReport.isReport('الجهاز مش شغال ومفيش نت'), isTrue);
      final reply = OfflineAssistantService.reply(
        rawText: 'الجهاز مش شغال ومفيش نت',
        normalized: CasualEnglish.normalize('الجهاز مش شغال ومفيش نت'),
        target: 'packet-tracer',
      );
      expect(reply.intent, isNot('vague'));
      expect(reply.intent, isNot('build'));
      expect(reply.text.length, greaterThan(60));
    },
  );
}
