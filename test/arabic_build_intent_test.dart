import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

/// A vague Arabic build ("ابني لي شبكة افتراضية" - build me a virtual
/// network) must enter the clarification flow, not the VLAN lecture the
/// bridged "vlan" token used to trigger; a what-is question about the
/// same words must still be answered as a concept; and a counted Arabic
/// brief must keep its counts. The lab lines framing Arabic answers must
/// be Arabic too - no English "For the lab you have planned" opening and
/// no English "Your lab on the table" tail.
void main() {
  AssistantReply askReply(
    String text, {
    NetworkIntent? plan,
    List<ChatMessage> history = const [],
  }) {
    return OfflineAssistantService.reply(
      rawText: text,
      normalized: CasualEnglish.normalize(text),
      target: 'packet-tracer',
      plan: plan,
      previousPlan: plan,
      history: history,
    );
  }

  // The standing lab from the reported export: 1 router and 1 switch,
  // with a turn of history behind the ask (the opening lab line only
  // appears when there is history to continue).
  final standingPlan = NetworkIntent.parseSimple(
    'chat',
    '1 router and 1 switch',
  );
  const history = [
    ChatMessage(role: 'user', text: 'ابني لي شبكة'),
    ChatMessage(role: 'model', text: 'خطة'),
  ];

  test('vague Arabic build asks for devices instead of lecturing on VLANs', () {
    final answer = askReply(
      'ابني لي شبكة افتراضية',
      plan: standingPlan,
      history: history,
    );
    // The Arabic vague-answer markers: clarification, in Arabic.
    expect(
      answer.text,
      contains('أخبرني ماذا تريد أن تبني'),
      reason: answer.text,
    );
    expect(answer.text, contains('استخدم أسماء الأجهزة'), reason: answer.text);
    // Not the VLAN lecture the bridged token used to produce.
    expect(answer.text, isNot(contains('نطاقات بث')), reason: answer.text);
    expect(answer.intent, 'vague', reason: answer.text);
    // No English lab-line leak, opening or tail, despite the standing lab.
    expect(answer.text, isNot(contains('For the lab you have planned')));
    expect(answer.text, isNot(contains('Your lab on the table')));
  });

  test('vague Arabic build without a standing lab also clarifies', () {
    final answer = askReply('ابني لي شبكة افتراضية');
    expect(
      answer.text,
      contains('أخبرني ماذا تريد أن تبني'),
      reason: answer.text,
    );
    expect(answer.text, isNot(contains('نطاقات بث')), reason: answer.text);
    expect(answer.intent, 'vague', reason: answer.text);
  });

  test('what-is virtual network still explains VLAN', () {
    final answer = askReply(
      'ما هي الشبكة الافتراضية VLAN؟',
      plan: standingPlan,
      history: history,
    );
    expect(answer.text, contains('VLAN'), reason: answer.text);
    expect(answer.intent, isNot('vague'), reason: answer.text);
    // The opening lab line is Arabic when the turn is Arabic.
    expect(
      answer.text,
      contains('بالنسبة للمختبر الذي خططته'),
      reason: answer.text,
    );
    expect(answer.text, isNot(contains('For the lab you have planned')));
  });

  test('other Arabic build imperatives clarify, counted forms do not', () {
    for (final text in [
      'اعمل لي شبكة افتراضية',
      'عملي شبكة افتراضية',
      'سوي لي شبكة افتراضية',
      'ابنِ لي شبكة افتراضية',
    ]) {
      final answer = askReply(text, plan: standingPlan, history: history);
      expect(answer.intent, 'vague', reason: '$text -> ${answer.text}');
      expect(answer.text, contains('أخبرني ماذا تريد أن تبني'), reason: text);
    }
    // Spelled-out and dual counts are counts too: these briefs keep
    // their existing route and are not swallowed by the vague guard.
    for (final text in [
      'ابن لي شبكة فيها راوترين وسويتش',
      'ابني شبكة فيها ثلاثة راوترات',
    ]) {
      final answer = askReply(text, plan: standingPlan, history: history);
      expect(
        answer.text,
        isNot(contains('أخبرني ماذا تريد أن تبني')),
        reason: '$text -> ${answer.text}',
      );
      expect(answer.intent, isNot('vague'), reason: text);
    }
  });

  test('counted Arabic brief still records its counts', () {
    const text = 'ابن لي شبكة مكونة من 3 راوترات و2 سويتش و 20 حاسوب';
    final plan = NetworkIntent.parseSimple('chat', text);
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts[node.type] = (counts[node.type] ?? 0) + 1;
    }
    expect(counts, {'router': 3, 'switch': 2, 'pc': 20});

    final answer = askReply(text, plan: plan, history: history);
    // Recorded counts, not the vague clarification.
    expect(answer.text, contains('3 routers'), reason: answer.text);
    expect(answer.text, isNot(contains('أخبرني ماذا تريد أن تبني')));
    expect(answer.intent, isNot('vague'), reason: answer.text);
    // The lab tail names the recorded lab in Arabic prose.
    expect(answer.text, contains('المختبر الحالي'), reason: answer.text);
    expect(answer.text, isNot(contains('Your lab on the table')));
  });
}
