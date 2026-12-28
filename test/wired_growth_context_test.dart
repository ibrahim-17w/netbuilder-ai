import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/wired_growth_context.dart';

const english =
    'Please help me estimate wired seats for a media room. We have 38 dedicated wired desks now and want a percentage growth cushion, but the board has not picked the percentage. What number do you still need?';
const arabic =
    'عنا ٣٨ مكتب سلكي بالغرفة وهلأ بدنا هامش نمو بس لسا ما حددنا النسبة. شو الرقم الناقص؟';
const follow =
    'They just approved a 21% cushion. Apply that to the earlier baseline and give me only the rounded seat count.';
const followAr = 'زيد ٢١ بالمية احتياط. قديش مقعد سلكي نحتاج؟ عطيني العدد بس.';
ChatMessage say(String text, [String time = '']) =>
    ChatMessage(role: 'user', text: text, createdAt: time);
ChatMessage reply(String text) => ChatMessage(role: 'model', text: text);
AssistantReply run(String prompt, List<ChatMessage> past) =>
    OfflineAssistantService.reply(
      rawText: prompt,
      normalized: CasualEnglish.normalize(prompt),
      target: 'Packet Tracer',
      history: past,
    );

void main() {
  for (final (prior, ask, promptEvidence) in [
    (english, follow, 'percentage growth cushion'),
    (arabic, followAr, 'نسبة النمو'),
  ]) {
    test(
      'Actual history calculates exactly and asks for the missing percentage first: $ask',
      () {
        final initial = run(prior, []);
        expect(initial.text, contains(promptEvidence));
        expect(initial.repairedPlan, isNull);
        final answer = run(ask, [say(prior), reply(initial.text)]);
        expect(answer.text, '46');
        expect(answer.intent, 'howto');
        expect(answer.repairedPlan, isNull);
      },
    );
  }
  test('Uses only last actual user baseline and supports bare percentage', () {
    final answer = run('Add 12.5%', [
      say('We have 90 wired desks.'),
      reply('90 observed.'),
      say('We currently have 17 wired desks.'),
      reply('For some reason I suggested 150.'),
    ]);
    expect(answer.text, contains('20 wired seats'));
    expect(answer.repairedPlan, isNull);
  });
  test('Skips only one terminal appended current message if present', () {
    final answer = run(follow, [
      say(english),
      reply('What cushion?'),
      say(follow),
    ]);
    expect(answer.text, '46');
  });
  test('A repeated ask does not resurrect an older baseline', () {
    final answer = run(follow, [
      say(english),
      reply('What cushion?'),
      say(follow),
      reply('46'),
    ]);
    expect(answer.text, contains('What current wired-seat count'));
  });
  test('No plan or assistant number used as a baseline', () {
    expect(
      run(follow, [reply('Set aside 17 wired desks')]).text,
      contains('What current wired-seat count'),
    );
  });
  test('Old dated baseline requires confirmation, even when adjacent', () {
    final now = DateTime.utc(2026, 12, 24, 21);
    final result = WiredGrowthContext.answer(
      follow,
      arabic: false,
      history: [
        say(english, now.subtract(const Duration(hours: 1)).toIso8601String()),
      ],
      now: now,
    );
    expect(result, contains('What current wired-seat count'));
  });
  test('Conflicting counts and intervening topic switches never bind', () {
    for (final h in [
      [say('Our site held 86 total and now we have 29 wired desks.')],
      [
        say(english),
        reply('What cushion?'),
        say('Do these Wi-Fi cameras need external power?'),
      ],
      [say('We have 38 or 41 wired desks.')],
    ]) {
      final answer = run(follow, h);
      expect(answer.text, contains('What current wired-seat count'));
      expect(answer.repairedPlan, isNull);
    }
  });
  test('Syrian cushion term is not negation and answer-only order is flexible', () {
    const first =
        'ساعدني قدر المقاعد السلكية لغرفة الإعلام. هلأ في ٣٨ مكتب بكيبل. بدنا هامش نمو بس لسا ما قررنا النسبة. شو الرقم الناقص؟';
    final question = run(first, []);
    expect(question.text, contains('نسبة النمو'));
    for (final next in [
      'هلأ وافقوا على هامش 21 بالمية. طبّقها عالعدد اللي قلتلك ياه وعطيني عدد المقاعد مقرب لفوق بس.',
      'هلأ وافقو على هامش ٢١ بالمية. طبّقها عالعدد اللي قلتلك ياه وعطيني عدد المقاعد مقرب لفوق بس.',
      'قرروا هامش ٢١٪ للعدد الحالي، احسب المقاعد وعطيني فقط عدد المقاعد.',
    ]) {
      final r = run(next, [say(first), reply(question.text)]);
      expect(r.text, '46');
      expect(r.intent, 'howto');
      expect(r.repairedPlan, isNull);
    }
  });

  test(
    'Natural Syrian negation remains explicit with a cushion word nearby',
    () {
      const prior = 'عنا ٣٨ مكتب سلكي.';
      for (final next in [
        'مش موافقين على هامش ٢١ بالمية. قديش مقعد؟',
        'ما وافقو على هامش ٢١ بالمية. قديش مقعد؟',
        'لا تحسب هامش ٢١ بالمية. قديش مقعد؟',
        'مو بدنا هامش ٢١ بالمية. قديش مقعد؟',
      ]) {
        expect(
          WiredGrowthContext.answer(next, arabic: true, history: [say(prior)]),
          isNull,
        );
      }
    },
  );

  for (final q in [
    'Do not add a 12% cushion. Give me the seat count instead.',
    'Add 12% growth, then build a topology for these seats.',
    'Apply this 13% cushion and estimate the seats for the kiosk.',
    'A different office approved 10% growth. Give me the rounded seat count.',
    'Add 10% extra power to the switch.',
  ]) {
    test('Unrelated or explicit action is not intercepted: $q', () {
      expect(
        WiredGrowthContext.answer(q, arabic: false, history: [say(english)]),
        isNull,
      );
    });
  }
}
