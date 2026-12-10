import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

/// Pins the convertibility invariant of
/// `ArabicNetworkingBridge._expandArabicCounts` through the public
/// pipeline: spelled Arabic numbers and dual nouns become digits/English
/// counts ONLY as whole tokens, so lexical lookalikes that merely contain
/// a number word as a substring (مستشفى 'hospital' contains ست 'six',
/// السبت Saturday, الاثنين Monday, الست 'the lady', وست 'west') must stay
/// intact — no spurious digit tokens may appear in the canonical text.
///
/// مستشفى is also a `_phraseMap` key: expansion runs before phrase
/// replacement, and the audit found no phrase currently contains a
/// convertible token. These cases pin that invariant behaviorally so a
/// future phrase containing ست/خمسة/... as a substring fails loudly here
/// instead of silently minting counts.
void main() {
  String canonicalOf(String raw) =>
      TextNormalizationPipeline.run(raw).canonical;

  bool hasStandaloneToken(String text, String token) =>
      text.split(RegExp(r'\s+')).contains(token);

  bool hasDigitToken(String text) =>
      text.split(RegExp(r'\s+')).any((t) => RegExp(r'^\d+$').hasMatch(t));

  Map<String, int> countsOf(String text) {
    final counts = <String, int>{};
    for (final node in NetworkIntent.parseSimple('chat', text).nodes) {
      counts[node.type] = (counts[node.type] ?? 0) + 1;
    }
    return counts;
  }

  group('lexical lookalikes stay intact (no spurious digits)', () {
    test('مستشفى (hospital, contains ست) mints no standalone 6', () {
      final canonical = canonicalOf('مستشفى فيها سويتش');
      expect(canonical, contains('hospital'), reason: canonical);
      expect(
        hasStandaloneToken(canonical, '6'),
        isFalse,
        reason: 'مستشفى must not become 6: $canonical',
      );
      expect(
        countsOf(canonical)['switch'],
        1,
        reason: 'one switch in: $canonical',
      );
      // The append bridge must be digit-free on this word too.
      final bridged = ArabicNetworkingBridge.bridge('مستشفى فيها سويتش');
      expect(hasStandaloneToken(bridged, '6'), isFalse, reason: bridged);
    });

    test('يوم السبت (Saturday) is unchanged re digits', () {
      final canonical = canonicalOf('يوم السبت عندنا اجتماع');
      expect(canonical, contains('السبت'), reason: canonical);
      expect(hasDigitToken(canonical), isFalse, reason: canonical);
    });

    test('يوم الاثنين (Monday) is unchanged re digits', () {
      final canonical = canonicalOf('يوم الاثنين');
      expect(canonical, contains('الاثنين'), reason: canonical);
      expect(hasDigitToken(canonical), isFalse, reason: canonical);
      expect(hasStandaloneToken(canonical, '2'), isFalse, reason: canonical);
    });

    test('الست (the lady) is unchanged re digits', () {
      final canonical = canonicalOf('الست صاحبة المكتب');
      expect(canonical, contains('الست'), reason: canonical);
      expect(
        hasStandaloneToken(canonical, '6'),
        isFalse,
        reason: 'الست must not become 6: $canonical',
      );
      expect(hasDigitToken(canonical), isFalse, reason: canonical);
    });

    test('فرع وست (west branch) counts one switch, never six', () {
      final canonical = canonicalOf('فرع وست فيه سويتش');
      expect(canonical, contains('وست'), reason: canonical);
      expect(
        canonical.contains(' 6 '),
        isFalse,
        reason: 'وست must not mint a 6 token: $canonical',
      );
      expect(hasStandaloneToken(canonical, '6'), isFalse, reason: canonical);
      final counts = countsOf(canonical);
      expect(counts['switch'], 1, reason: 'canonical: $canonical');
      expect(counts['switch'], isNot(6), reason: 'canonical: $canonical');
      // Both public bridge entry points keep وست digit-free.
      final replaced = ArabicNetworkingBridge.bridgeReplace(
        'فرع وست فيه سويتش',
      );
      expect(replaced, contains('وست'), reason: replaced);
      expect(replaced.contains(' 6 '), isFalse, reason: replaced);
      final appended = ArabicNetworkingBridge.bridge('فرع وست فيه سويتش');
      expect(appended, contains('وست'), reason: appended);
      expect(appended.contains(' 6 '), isFalse, reason: appended);
    });
  });

  group('genuine counts still convert', () {
    test('خمسة أجهزة (five devices) converts to 5', () {
      final canonical = canonicalOf('خمسة أجهزة');
      expect(canonical, contains('5'), reason: canonical);
      expect(hasStandaloneToken(canonical, '5'), isTrue, reason: canonical);
      expect(countsOf(canonical)['pc'], 5, reason: 'canonical: $canonical');
    });

    test('راوترين (dual) converts to 2 routers', () {
      final canonical = canonicalOf('راوترين');
      expect(canonical, contains('2 routers'), reason: canonical);
      expect(countsOf(canonical)['router'], 2, reason: 'canonical: $canonical');
    });
  });

  group('definite dual behavior pinned as-is (documented acceptance)', () {
    // Duals match on the folded body after the ال article is peeled, with
    // no definiteness gate (unlike bare spelled numbers): الراوترين read
    // as "the two routers" still canonicalizes to the count 2 routers.
    test('بين الراوترين كابل contains 2 routers', () {
      final canonical = canonicalOf('بين الراوترين كابل');
      expect(canonical, contains('2 routers'), reason: canonical);
      expect(countsOf(canonical)['router'], 2, reason: 'canonical: $canonical');
    });
  });

  group('non-count spelled uses stay words', () {
    test('ثلاثة أرباع (three quarters) is not a count', () {
      final canonical = canonicalOf('ثلاثة أرباع الشبكة');
      expect(canonical, contains('أرباع'), reason: canonical);
      expect(canonical, contains('ثلاثة'), reason: canonical);
      expect(
        RegExp(r'\d+\s+أرباع').hasMatch(canonical),
        isFalse,
        reason: 'no digit may precede أرباع: $canonical',
      );
      expect(hasStandaloneToken(canonical, '3'), isFalse, reason: canonical);
    });

    test('خمسة في المئة (five percent) is not a count', () {
      final canonical = canonicalOf('خمسة في المئة');
      expect(canonical, contains('خمسة'), reason: canonical);
      expect(hasStandaloneToken(canonical, '5'), isFalse, reason: canonical);
      expect(hasDigitToken(canonical), isFalse, reason: canonical);
    });
  });
}
