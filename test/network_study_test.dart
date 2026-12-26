import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_study.dart';

void main() {
  bool isArabic(String value) => RegExp(r'[\u0621-\u064a]').hasMatch(value);

  test(
    'every entry can be answered with a scoped English and Arabic question',
    () {
      final ids = <String>{};
      for (final entry in NetworkStudy.entries) {
        expect(ids.add(entry.id), isTrue, reason: 'duplicate: ${entry.id}');
        for (final arabic in [false, true]) {
          final phrases = [
            ...entry.aliases,
            entry.title,
            entry.titleAr,
          ].where((phrase) => isArabic(phrase) == arabic);
          final prompts = phrases.map(
            (p) => arabic ? 'اشرح $p؟' : 'Explain $p?',
          );
          final found = prompts
              .where((p) => NetworkStudy.find(p)?.id == entry.id)
              .toList();
          expect(found, isNotEmpty, reason: '${entry.id} (Arabic: $arabic)');
          expect(
            NetworkStudy.answer(found.first, arabic: arabic),
            arabic ? entry.arabic : entry.english,
          );
        }
      }
      expect(ids.length, greaterThanOrEqualTo(1090));
    },
  );

  test(
    'network-only, no action, and no guesses on unrelated or tied subjects',
    () {
      for (final prompt in [
        'Why does banana bread fall apart?',
        'Who won the football match?',
        'How can I bypass Wi-Fi channel width controls?',
        'Tell me how to exploit a device with a weak Wi-Fi signal',
        'Build a cafe with three switches and wireless access points',
        'اعمل شبكة فيها أربعة سويتشات وراوتر',
        'Why do wifi bands and channel width matter?',
      ]) {
        expect(NetworkStudy.find(prompt), isNull, reason: prompt);
      }
    },
  );

  test(
    'mixed-digit input and Arabic presentation preserve exact source answer',
    () {
      final result = NetworkStudy.find('ما الفرق بين واي فاي ٢.٤ و ٥؟');
      expect(result?.id, 'rf-bands');
      expect(
        NetworkStudy.answer('كيف أَفهمُ تَجوال الواي فاي؟', arabic: true),
        NetworkStudy.entries
            .firstWhere((entry) => entry.id == 'rf-roam')
            .arabic,
      );
    },
  );
}
