import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

/// Regressions found by the 2026-12-08 messy-input probe (see
/// understanding_robustness_probe_test.dart). Each case used to give a
/// confidently wrong answer: noise described the standing lab, a thank-you
/// became a plan prompt, a model-name identity question reached the planner.
void main() {
  final plan = NetworkIntent.parseSimple(
    'office',
    '2 routers, 1 switch, 4 pcs',
  );

  AssistantReply ask(String text, {NetworkIntent? withPlan}) =>
      OfflineAssistantService.reply(
        rawText: text,
        normalized: CasualEnglish.normalize(text),
        target: 'packet-tracer',
        plan: withPlan ?? plan,
        previousPlan: withPlan ?? plan,
      );

  test('noise never describes the standing lab as a build', () {
    for (final text in [
      'can you make coffee?',
      'do you sleep?',
      'are you chatgpt?',
      'sing me a song',
    ]) {
      final reply = ask(text);
      expect(reply.intent, isNot('build'), reason: text);
      expect(reply.text, isNot(contains("Here's the lab")), reason: text);
    }
  });

  test('a bare thank-you is an acknowledgement', () {
    expect(ask('thanks').intent, 'ack');
    expect(ask('thank you').intent, 'ack');
  });

  test('"whats up" is a greeting', () {
    expect(ask('whats up').intent, 'greeting');
  });

  test('model names are identity questions, not plans', () {
    expect(ask('are you chatgpt?').intent, 'identity');
    expect(ask('are you gemini?').intent, 'identity');
  });

  test('limits questions are answered as identity', () {
    expect(ask('what are your limits?').intent, 'identity');
    expect(ask('do you know everything?').intent, 'identity');
  });

  test('a help request gets capabilities, not the scope decline', () {
    expect(ask('can u help me plz').intent, 'identity');
  });

  test('a fault report is not answered with a plan dump', () {
    final reply = ask('my network is not workin');
    expect(reply.intent, isNot('build'));
    expect(reply.text, isNot(contains("Here's the lab")));
  });

  test(
    'a ping fault with unnamed devices opens the troubleshooting ladder',
    () {
      final reply = ask('my pc no ping server why?');
      expect(reply.intent, 'troubleshoot');
      expect(reply.flowState, isNotNull);
      expect(reply.text, isNot(contains('ICMP carries')));
    },
  );

  test('mixed Arabic "no ping" does not invent a lab', () {
    final reply = ask('pc ما في ping');
    expect(reply.intent, isNot('build'));
    expect(reply.text, isNot(contains("Here's the lab")));
  });

  test('Arabic "router does not give IP" reaches the DHCP answer', () {
    final reply = ask('الراوتر ما يعطي IP للكمبيوتر');
    expect(reply.text, contains('DHCP'));
  });

  test('a cable question answers the cable, not the device difference', () {
    final reply = ask('what cable between router and switch');
    expect(reply.text, contains('straight-through'));
    expect(reply.text, contains('Crossover'));
    expect(reply.text, isNot(contains('A switch connects devices')));
  });

  test('common CLI commands get command help', () {
    expect(ask('nslookup google.com').text, contains('nslookup'));
    expect(
      ask('display current-configuration').text,
      contains('running-config'),
    );
  });

  test('common fragments reach their own topic', () {
    expect(ask('area 0').text, contains('backbone'));
    expect(ask('what is ip 192.168.1.1/24').text, contains('192.168.1.0/24'));
    expect(ask('switch port down').intent, 'troubleshoot');
    expect(ask('interface g0/1 down').intent, 'troubleshoot');
    expect(ask('router keeps rebooting').text, contains('reloads or restarts'));
    expect(ask('dhcp pool wrong gateway').text, contains('DHCP'));
    expect(ask('wifi clients not getting ip').text, contains('DHCP path'));
  });

  test('a stale plan contradicting the brief is called out', () {
    final reply = ask('i hav 2 router 1 swtich 10 pc need ospf');
    expect(reply.text, contains('Heads up'));
    expect(reply.text, contains('10 PC asked, 4 in the plan'));
    expect(reply.text, contains('ospf asked'));
  });

  test('a matching brief gets no mismatch warning', () {
    final matching = NetworkIntent.parseSimple(
      'a',
      '2 routers, 1 switch, 4 pcs, ospf',
    );
    final reply = ask(
      '2 routers, 1 switch and 4 pcs with ospf',
      withPlan: matching,
    );
    expect(reply.text, isNot(contains('Heads up')));
  });
}
