import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/arabic_social_words.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/scope_gate.dart';

String answer(String text) => OfflineAssistantService.reply(
  rawText: text,
  normalized: CasualEnglish.normalize(text),
  target: 'packet-tracer',
).text;

/// The three answers a social message must never get.
void expectNotCold(String reply, String message) {
  expect(
    reply,
    isNot(contains('أساعد في تخطيط')),
    reason: 'scope decline for "$message"',
  );
  expect(
    reply,
    isNot(contains("I'm the networking side")),
    reason: 'scope decline for "$message"',
  );
  expect(
    reply,
    isNot(contains('Tell me the devices and routing you want')),
    reason: 'vague prompt for "$message"',
  );
}

void main() {
  group('an Arabic greeting stays a greeting', () {
    const greetings = <String>[
      'مرحبا',
      'مرحباً',
      'مرجبا',
      'مرحبه',
      'مرخبا',
      'مرهبا',
      'مرحب',
      'مرحبآ',
      'مرحبى',
      'مرحبا؟',
      'مرحبا!',
      'مرحبا,,,',
      'مرحباا',
      'مرحباااا',
      'مرحبتين',
      'اهلا',
      'أهلاً',
      'اهلن',
      'اهلين',
      'هلا',
      'هلاا',
      'هلين',
      'هلاو',
      'هاي',
      'هالو',
      'السلام عليكم',
      'السلام عليك',
      'السلام عليكم ورحمة الله',
      'السلام عليكم جميعا',
      'السلام عليكم يا شباب',
      'صباح الخير',
      'صباح الخيرر',
      'صباح الخير يا مدير',
      'صباح النور',
      'مساء الخير',
      'مساء الخيرر',
      'مساء الخير جميعا',
      'مساء النور',
      'اهلا وسهلا',
      'أهلا بك',
      'هلا بيك',
      'هلا والله',
      'يا هلا',
      'تحياتي',
      'مرحبا يا شباب',
      'مرحبًا جميعًا',
    ];
    for (final message in greetings) {
      test('greeting: $message', () {
        expect(ArabicSocialWords.isGreeting(message), isTrue);
        expect(ScopeGate.isSmallTalk(message), isTrue);
        final reply = answer(message);
        expect(
          RegExp(r'مرحباً|أهلاً').hasMatch(reply),
          isTrue,
          reason: message,
        );
        expectNotCold(reply, message);
      });
    }
  });

  group('Arabic thanks and acknowledgements get a thanks answer', () {
    const thanks = <String>[
      'شكرا',
      'شكرًا',
      'شكرن',
      'شكرا لك',
      'شكرا جزيلا',
      'مشكور',
      'مشكور يا خوي',
      'تسلم',
      'تسلم يا غالي',
      'يعطيك العافية',
      'الله يعافيك',
      'تمام',
      'تمام التمام',
      'اوكي',
    ];
    for (final message in thanks) {
      test('thanks: $message', () {
        expect(ArabicSocialWords.isThanks(message), isTrue);
        final reply = answer(message);
        expect(reply, contains('الرحب'), reason: message);
        expectNotCold(reply, message);
      });
    }
  });

  test('a greeting with a how-are-you stays conversation', () {
    for (final message in ['مرحبا كيفك', 'اهلا كيف الحال']) {
      expect(ScopeGate.isSmallTalk(message), isTrue, reason: message);
      expectNotCold(answer(message), message);
    }
  });

  group('an English greeting typo still greets', () {
    const greetings = <String>[
      'hi',
      'hii',
      'hiii',
      'hello',
      'helo',
      'helloo',
      'hey',
      'heyy',
      'hiya',
      'hiiya',
      'howdy',
      'yo',
      'yo yo',
      'good morning',
      'good moning',
      'gday',
      'gm',
      'morning',
      'good day',
      'hi again',
      'hello everyone',
      'hey there',
    ];
    for (final message in greetings) {
      test('greeting: $message', () {
        expect(ScopeGate.isSmallTalk(message), isTrue);
        final reply = answer(message);
        expect(
          RegExp(r'^(Hi!|Hello!|Hey!)').hasMatch(reply),
          isTrue,
          reason: message,
        );
        expectNotCold(reply, message);
      });
    }
  });

  group('an English thanks typo still thanks', () {
    const thanks = <String>[
      'thanks',
      'thank you',
      'thx',
      'ty',
      'thnaks',
      'thanx',
      'thnx',
      'thnks',
      'thankss',
      'tyvm',
      'cheers',
    ];
    for (final message in thanks) {
      test('thanks: $message', () {
        final reply = answer(message);
        expect(reply, contains('Any time'), reason: message);
        expectNotCold(reply, message);
      });
    }
  });

  group('a social phrase is never read as a brief', () {
    const briefs = <String>[
      'شبكة صغيرة',
      'أريد شبكة',
      '2 راوتر',
      'ثلاثة سويتشات',
      'شبكة منزلية',
      '2 routers',
      'one router',
      'three switches',
      '5 users',
      '10 employees',
      'small office network',
      'home lab',
      'star topology',
      'dmz network',
    ];
    for (final brief in briefs) {
      test('brief is not social: $brief', () {
        expect(ScopeGate.isSmallTalk(brief), isFalse, reason: brief);
        expect(ArabicSocialWords.isSocialOnly(brief), isFalse, reason: brief);
      });
    }
  });
}
