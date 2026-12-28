import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/novice_layout_advice.dart';

void main() {
  for (final q in [
    'Build a network for staff phones on Wi-Fi with a switch port per desk.',
    'Upstairs Wi-Fi drops, no drilling: export a Packet Tracer lab.',
    'صمم شبكة للطوابق بدون حفر في الواي فاي',
    'We are buying wired desk phones, one port per phone plus Wi-Fi for visitors.',
    'Why are Wi-Fi passwords different on every phone?',
    'Our upstairs dishwasher is broken, no drilling allowed.',
    'Wire every desk PC into an Ethernet socket. Phones use mobile data.',
    'Explain OSPF neighbors and IP routing between floors.',
  ]) {
    test(
      'does not intercept: $q',
      () => expect(NoviceLayoutAdvice.answer(q, arabic: false), isNull),
    );
  }
  for (final q in [
    'Do we need an Ethernet jack for each wireless mobile?',
    'Can’t drill between floors: how can I check upstairs Wi-Fi coverage?',
    'بدون حفر بين الطوابق الواي فاي فوق عم يقطع، شو بجرب؟',
  ]) {
    test(
      'held out: $q',
      () => expect(
        NoviceLayoutAdvice.answer(q, arabic: q.contains('حفر')),
        isNotNull,
      ),
    );
  }
}
