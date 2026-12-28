import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_rate_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (prompt, amount, explanation) in [
    (
      'A connection delivered 0.001 megabits of payload per second for 0.001 seconds. How many decimal megabytes arrived?',
      '0.000000125 decimal MB',
      'stated payload rate',
    ),
    (
      'A connection delivered 13.5 megabits of useful data per second for 3 seconds. How many decimal megabytes made it through?',
      '5.0625 decimal MB',
      'stated payload rate',
    ),
    (
      'Sustained payload throughput was 200 Mbps during 17.5 seconds. How many decimal megabytes arrived?',
      '437.5 decimal MB',
      'stated payload rate',
    ),
    (
      'For 7 seconds we hold an ideal 42 Mbps. How many decimal MB transfer?',
      '36.75 decimal MB',
      'no overhead',
    ),
    (
      'خلال ١٢٫٥ ثانية كان معدل النقل ١٢ ميغابت من بيانات التطبيق في الثانية. كم ميغابايت وصل فعلياً؟',
      '18.75 ميغابايت',
      'البيانات الفعلية',
    ),
    (
      'معدل الوصلة المثالية ٤٨ ميغابت بالثانية لمدة ٧٫٥ ثانية. كم ميغابايت انتقل؟',
      '45 ميغابايت',
      'بافتراض نقل مثالي',
    ),
  ]) {
    test(prompt, () {
      final r = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      expect(r.text, contains(amount));
      expect(r.text, contains(explanation));
      expect(r.intent, isNot('change'));
      expect(r.repairedPlan, isNull);
    });
  }
  for (final (prompt, ar) in [
    (
      'Link speed was 42 Mbps for 7 seconds. How many decimal MB actually arrived?',
      false,
    ),
    (
      'An ideal link advertises up to 42 Mbps for 7 seconds. How many decimal megabytes actually arrived?',
      false,
    ),
    (
      'Link delivered 42 megabits of payload per second for 7 seconds, then stopped for 2 seconds. How many decimal MB?',
      false,
    ),
    (
      'An ideal link sends 42 Mbps for 7 seconds. How many MiB (binary megabytes) arrived?',
      false,
    ),
    (
      'An ideal link sends 42 MB/s for 7 seconds. How many decimal MB arrived?',
      false,
    ),
    (
      'A connection delivered at least 42 megabits of payload per second for 7 seconds. How many decimal megabytes reached the file exactly?',
      false,
    ),
    (
      'وصل البيانات بسرعة متغيرة ٢١ ميغابت بالثانية لمدة ١٠ ثانية. كم ميغابايت وصل؟',
      true,
    ),
  ]) {
    test('No exact payload claim without the right evidence: $prompt', () {
      expect(BeginnerRateBudget.answer(prompt, arabic: ar), isNull);
    });
  }
}
