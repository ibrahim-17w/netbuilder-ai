import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/arabic_social_words.dart';
import 'package:net_builder/services/scope_gate.dart';

void main() {
  group('ArabicSocialWords', () {
    test('repairs the greeting typos users type', () {
      expect(ArabicSocialWords.normalize('مرجبا'), 'مرحبا');
      expect(ArabicSocialWords.normalize('مرحباً'), 'مرحبا');
      expect(ArabicSocialWords.normalize('مرحبـا'), 'مرحبا');
      expect(ArabicSocialWords.isGreeting('مرجبا'), isTrue);
      expect(ArabicSocialWords.isGreeting('مرحبه'), isTrue);
      expect(ArabicSocialWords.isGreeting('مرحبا'), isTrue);
      expect(ArabicSocialWords.isGreeting('مرحباً'), isTrue);
      expect(ArabicSocialWords.isGreeting('اهلين'), isTrue);
      expect(ArabicSocialWords.isGreeting('السلام عليك'), isTrue);
    });

    test('a table of greeting typos is still a greeting', () {
      const typos = <String>[
        'مرجبا',
        'مرحبه',
        'مرخبا',
        'مرهبا',
        'مرحب',
        'مرحبًا',
        'مرحبـا',
        'مرحباا',
        'أهلاً',
        'اهلن',
        'اهلين',
        'هلاا',
        'هلين',
        'السلام عليك',
        'السلام عليكم ورحمة الله',
        'صباح الخيرر',
        'مساء الخيرر',
        'هاي',
        'هالو',
      ];
      for (final typo in typos) {
        expect(ArabicSocialWords.isGreeting(typo), isTrue, reason: typo);
      }
    });

    test('nonsense is not a greeting', () {
      const noise = <String>[
        'asdf',
        'qwer',
        'blah',
        'hmm',
        'xyzzy',
        'foo bar',
        'lorem ipsum',
        '123',
        '???',
        'خربطة',
        'بلبلبل',
        'سسسس',
      ];
      for (final message in noise) {
        expect(ArabicSocialWords.isGreeting(message), isFalse, reason: message);
      }
    });

    test('does not turn a real word into a greeting', () {
      expect(ArabicSocialWords.isGreeting('شبكة'), isFalse);
      expect(ArabicSocialWords.isGreeting('مرحلة'), isFalse);
      expect(ArabicSocialWords.isGreeting('راوتر'), isFalse);
      expect(ArabicSocialWords.isGreeting('مرحبا، أريد شبكة'), isFalse);
    });

    test('thanks are social but not greetings', () {
      expect(ArabicSocialWords.isThanks('شكرن'), isTrue);
      expect(ArabicSocialWords.isGreeting('شكرن'), isFalse);
      expect(ArabicSocialWords.isSocialOnly('شكرا'), isTrue);
      expect(ArabicSocialWords.isSocialOnly('مرحبا شكرا'), isTrue);
    });
  });

  group('ScopeGate', () {
    test('a misspelled Arabic greeting is small talk', () {
      expect(ScopeGate.isSmallTalk('مرجبا'), isTrue);
      expect(ScopeGate.isSmallTalk('مرحبا'), isTrue);
    });

    test('a greeting with a request is not small talk', () {
      expect(ScopeGate.isSmallTalk('مرحبا، أريد شبكة'), isFalse);
    });
  });
}
