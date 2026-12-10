import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

/// Arabic fault reports must reach the same readers as English ones.
///
/// The bridge appends canonical English tokens to the Arabic text; these
/// cases pin that the appended tokens are the ones the offline matchers
/// actually key on, and that a clear fault never comes back as a plan dump.
void main() {
  final plan = NetworkIntent.parseSimple(
    'office',
    '2 routers, 1 switch, 4 pcs',
  );

  test('Arabic fault phrases bridge onto canonical English', () {
    final cases = <String, String>{
      'الخط كله احمر': 'link down',
      'جهازي ما يحصل على عنوان': 'no ip dhcp not working',
      'مافي اتصال بالانترنت': 'no connectivity',
      'السويتش ما يوزع عناوين': 'dhcp not working',
      'pc ما في ping': 'cannot',
      'البينج ما يشتغل': 'not working',
      'الراوتر يفصل كل شوي': 'keeps disconnecting',
      'ما اقدر اشبك على السويتش': 'cannot connect',
    };
    for (final entry in cases.entries) {
      final bridged = ArabicNetworkingBridge.bridge(entry.key).toLowerCase();
      expect(
        bridged,
        contains(entry.value),
        reason: '${entry.key} bridged to "$bridged"',
      );
    }
  });

  test('a clear Arabic fault is answered, never turned into a lab', () {
    for (final text in [
      'الخط كله احمر',
      'جهازي ما يحصل على عنوان',
      'مافي اتصال بالانترنت',
      'السويتش ما يوزع عناوين',
      'الراوتر يفصل كل شوي',
      'ما اقدر اشبك على السويتش',
    ]) {
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'packet-tracer',
        plan: plan,
        previousPlan: plan,
      );
      expect(reply.text.trim(), isNotEmpty, reason: text);
      expect(
        reply.intent,
        isNot('build'),
        reason: '$text -> ${reply.intent}: ${reply.text}',
      );
      expect(reply.text, isNot(contains("Here's the lab")), reason: text);
    }
  });
}
