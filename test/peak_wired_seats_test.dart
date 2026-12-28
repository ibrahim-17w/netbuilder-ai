import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/peak_wired_seats.dart';

void main() {
  for (final (prompt, expected, direction) in [
    (
      'Our lab has 78 people over different shifts, but at peak 17 workers each use a dedicated wired workstation. Peak demand will rise by 12.5%. How many wired seats, rounded up?',
      '20 concurrent',
      '17 at peak',
    ),
    (
      'عنا ٤٤ موظف موزعين عورديات، بس وقت الذروة ١٩ شخص وكل واحد بدو مكتب سلكي لحاله. العدد بنفس الوقت رح يزيد ٢١ بالمية. كم مكتب مع التقريب لفوق؟',
      '23 مقعد',
      '19 وقت الذروة',
    ),
    (
      'This is for the floor plan only. We currently need 17 cabled desks and want 30% growth. Every desk gets its own network jack. What whole desk count goes on the drawing?',
      '23 wired desks',
      'not switch selection',
    ),
    (
      'هاد رسم هندسي. عنا ١١ مكتب سلكي ومنحتاج زيادة ١٢٫٥ بالمية. كل مكتب جديد بده كبل شبكة واحد. كم مكتب كعدد صحيح عالمخطط؟',
      '13 مكتب',
      'مو اختيار سويتش',
    ),
    (
      'We expect 11% more people. On different shifts they share wired desk positions. How many wired seats? Only the workforce count is known.',
      'How many physical wired desks',
      'same time',
    ),
    (
      'عنا ٦١ شخص عورديات ومتوقعين زيادة ١٥ بالمية. قديش مكاتب سلكية؟ ما بعرف غير العدد الكلي.',
      'كم مكتب سلكي فعلي',
      'بنفس الوقت',
    ),
  ]) {
    test(prompt, () {
      final r = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'Packet Tracer',
      );
      expect(r.text, allOf(contains(expected), contains(direction)));
      expect(r.intent, 'howto');
      expect(r.repairedPlan, isNull);
    });
  }
  for (final q in [
    'Build and export a wired network for a drawing. We need 17 wired desks now with 30% growth. Every desk gets its own Ethernet socket. What whole desk count?',
    'For the drawing, we need 17 wired desks now and expect 30% more power. Every desk gets its own Ethernet socket. What whole desk count?',
    'For the drawing, we need 17 or 21 wired desks now with 30% growth. Every desk gets its own Ethernet socket. What whole desk count?',
    'We have 86 people across shifts, but only 29 are in the building at peak. Expected growth 25%. How many wired seats, rounded up?',
  ]) {
    test('Not an exact seat forecast: $q', () {
      expect(PeakWiredSeats.answer(q, arabic: false), isNull);
    });
  }
}
