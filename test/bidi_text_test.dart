import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/bidi_text.dart';

void main() {
  group('BidiText', () {
    test('Arabic and Hebrew are right-to-left', () {
      expect(BidiText.isRtl('مرحبا'), isTrue);
      expect(BidiText.isRtl('שלום'), isTrue);
    });

    test('English and technical values are left-to-right', () {
      expect(BidiText.isRtl('hello'), isFalse);
      expect(BidiText.isRtl('192.168.1.1'), isFalse);
      expect(BidiText.isRtl('R1 g0/0'), isFalse);
    });

    test('the first strong character decides a mixed message', () {
      expect(BidiText.isRtl('Router R1 مرحبا'), isFalse);
      expect(BidiText.isRtl('مرحبا router R1'), isTrue);
      expect(BidiText.isRtl('  "مرحبا"  '), isTrue);
    });

    test('neutral text and Arabic digits stay LTR', () {
      expect(BidiText.isRtl(''), isFalse);
      expect(BidiText.isRtl('٢٠٢٦'), isFalse);
      expect(BidiText.isRtl('...?!'), isFalse);
    });
  });
}
