import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (p, result) in [
    (
      'Across shifts our 34 employees share the same 8 Ethernet computers and the same 3 USB-only printers. Count the physical sockets excluding uplinks.',
      '8 wired switch ports',
    ),
    (
      'موظفين عورديات بيتشاركوا نفس ٧ كمبوتر بكبل ونفس ٣ طابعات سلكية. احسب الفتحات للأجهزة بدون وصلات الربط.',
      '10 منافذ',
    ),
    (
      'This router leases IPv4 addresses from 10.7.3.18 to 10.7.3.53, including both ends. How many temporary devices can get one before reservations?',
      '36 addresses',
    ),
    (
      'الشبكة بتوزع عناوين من 10.5.0.48 لحد 10.5.0.49 مع الطرفين. قديش جهااز ممكن ياخد عنوان قبل الحجوزات؟',
      '2 عنوان',
    ),
    (
      'A switch provides 93.5 watts in total. 5 security cameras are already drawing 7.5 watts apiece. What is left in the shared power budget before adding sensors?',
      '56 W remain',
    ),
    (
      'سويتش القاعة بيعطي ١٢٠ وات بالمجموع. راكبين عليه ٩ كاميرات وكل وحده عم تسحب ١١ واط. قديش بقي من ميزانية الكهربا قبل إضافة الحساسات؟',
      'بقي 21 واط',
    ),
  ]) {
    test(p, () {
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'Packet Tracer',
      );
      expect(r.text, contains(result));
      expect(r.repairedPlan, isNull);
      expect(r.intent, isNot('change'));
    });
  }

  for (final p in [
    'The router lends IPv4 addresses from 10.7.3.18 through 10.7.3.53, including both ends except for reserved printers. How many devices can get one?',
    'The router lends IPv4 addresses from 10.7.3.18 through 10.7.4.53, including both ends. How many devices can get one before reservations?',
    'The router lends IPv4 addresses from 10.7.3.53 through 10.7.3.18, including both ends. How many devices can get one?',
  ]) {
    test('Do not assume range validity or unknown exclusions: $p', () {
      expect(
        ContextualQuantitative.inclusiveDhcpRange(p, arabic: false),
        isNull,
      );
    });
  }
  test('Cannot count unknown extra loads as zero watts', () {
    const p =
        'A switch provides 93.5 watts in total. 5 security cameras are already drawing 7.5 watts apiece and 2 access points are running. What is left in the shared power budget?';
    expect(BeginnerRemainingBudget.answer(p, arabic: false), isNull);
  });
}
