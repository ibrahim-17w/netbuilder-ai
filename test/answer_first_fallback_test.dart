import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

/// The answer-first contract: a networking question the corpus does not match
/// still gets the ground that fits best and one question that moves it
/// forward. It never turns the reply into a coverage report about "offline
/// material" or what the app does not know.
void main() {
  AssistantReply ask(String text) => OfflineAssistantService.reply(
    rawText: text,
    normalized: CasualEnglish.normalize(text),
    target: 'packet-tracer',
  );

  const banned = [
    'offline material',
    'not in my',
    'not covered',
    'no saved knowledge',
    'cannot determine',
    'outside what',
    'could not answer',
    "i don't know",
    'خارج ما لدي',
    'لا أعرف',
  ];

  String? violation(String text, String label) {
    final lower = text.toLowerCase();
    for (final phrase in banned) {
      if (lower.contains(phrase)) return '$label contains "$phrase"';
    }
    return null;
  }

  test('uncovered wording never appears in an answer', () {
    final questions = [
      'what is a network digital twin',
      'how do i measure jitter on a wan link',
      'what is a brownfield migration',
      'how do i document rack elevation',
      'what is a passive optical lan',
      'how do i run a post-change review',
      'what is intent-based networking',
      'how do i validate a change before a window',
      'what is a network source of truth',
      'how do i test failover without an outage',
      'كيف أخطط شبكة لمستشفى صغير',
      'ما هو الفرق بين SD-WAN و MPLS',
      'كيف أوثق الشبكة بعد التركيب',
    ];
    final failures = <String>[];
    for (final question in questions) {
      final reply = ask(question);
      final bad = violation(reply.text, question);
      if (bad != null) failures.add(bad);
      expect(
        reply.text.trim().isEmpty,
        isFalse,
        reason: '$question returned an empty answer',
      );
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('identity and limits answers do not confess a coverage gap', () {
    for (final question in [
      'who are you',
      'what are your limits',
      'are you an ai',
      'ما هي حدودك',
    ]) {
      final reply = ask(question);
      final bad = violation(reply.text, question);
      expect(bad, isNull, reason: bad);
    }
  });

  test('a near miss leads with an answer and one way forward', () {
    // Questions chosen to reach the nearest-ground branch rather than an
    // exact entry: the reply must still open with substance, not a list of
    // what the app lacks.
    final probes = [
      'what is a network digital twin',
      'how do i run a post-change review',
      'what is a network source of truth',
      'how do i test failover without an outage',
    ];
    var sawMissing = false;
    for (final question in probes) {
      final reply = ask(question);
      if (reply.intent != 'missing') continue;
      sawMissing = true;
      expect(
        reply.quickReplies,
        isNotEmpty,
        reason: '$question must leave a way forward',
      );
      expect(
        reply.text,
        anyOf(contains('**'), contains('?')),
        reason: '$question must lead with an answer or a narrowing question',
      );
    }
    expect(
      sawMissing,
      isTrue,
      reason: 'the probes must exercise the near-miss branch',
    );
  });
}
