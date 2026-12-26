import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  AssistantReply ask(String s) => OfflineAssistantService.reply(
    rawText: s,
    normalized: CasualEnglish.normalize(s),
    target: 'packet-tracer',
  );

  test(
    'offline chat routes common networking explanations across chapters',
    () {
      for (final s in [
        'What is a BSSID? How does SSID vs BSSID work?',
        'Why is there a sticky client?',
        'How does signal to noise ratio relate to Wi-Fi?',
        'اشرح تجوال الواي فاي؟',
        'ما الفرق بين واي فاي ٢.٤ و ٥؟',
      ]) {
        final entry = NetworkStudy.find(s);
        expect(entry, isNotNull, reason: s);
        final result = ask(s);
        final arabic = RegExp(r'[\u0621-\u064a]').hasMatch(s);
        expect(result.intent, 'howto', reason: s);
        expect(
          result.text,
          contains(arabic ? entry!.arabic : entry!.english),
          reason: s,
        );
      }
    },
  );

  test(
    'all curated entries are reachable through the actual offline assistant',
    () {
      final arabicLetters = RegExp(r'[\u0621-\u064a]');
      final missing = <String>[];
      for (final entry in NetworkStudy.entries) {
        for (final arabic in [false, true]) {
          final candidates = [...entry.aliases, entry.title, entry.titleAr]
              .where((alias) => arabicLetters.hasMatch(alias) == arabic)
              .map((alias) => arabic ? 'اشرح $alias؟' : 'Explain $alias?');
          final expected = arabic ? entry.arabic : entry.english;
          final reachable = candidates.any(
            (q) => ask(q).text.contains(expected),
          );
          if (!reachable) {
            for (final q in candidates.take(3)) {
              final r = ask(q);
              final first = r.text.split('\n').first;
              debugPrint('${entry.id} | $q | ${r.intent} | $first');
            }
          }
          if (!reachable) missing.add('${entry.id} (${arabic ? 'ar' : 'en'})');
        }
      }
      expect(missing, isEmpty);
    },
  );

  test('school question outside networking stays off-topic', () {
    final result = ask('What is the capital of France?');
    expect(result.intent, 'offtopic');
  });
}
