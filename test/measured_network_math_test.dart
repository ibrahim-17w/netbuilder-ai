import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/measured_network_math.dart';

void main() {
  for (final (p, ar, wanted) in [
    (
      'The link averages 27.125 Mbps upstream and 27 Mbps downstream. Is upstream demand higher than downstream?',
      false,
      'Yes.',
    ),
    (
      'The link averages 19 Mbps upstream and 19 Mbps downstream. Is upstream demand larger than downstream?',
      false,
      'No. Upstream and downstream are equal',
    ),
    (
      'بالمستودع عم يطلع ٣٢ ميغابت بالثانية وعم ينزل ٣٣٫٥ ميغابت بالثانية. هل الطلب عالرفع أكبر من التنزيل؟',
      true,
      'لا، الرفع 32',
    ),
    (
      'بالمكتب عم يطلع ٨١ ميغابت بالثانية وعم ينزل ٤٠ ميغابت بالثانية. هل الطلب عالرفع أكبر من التنزيل؟',
      true,
      'نعم، الرفع 81',
    ),
    (
      'Network gear runs for 1.125 hours at a constant 7.125 watts. How many watt-hours does it consume?',
      false,
      '8.015625 watt-hours',
    ),
    (
      'خزانة الشبكه بتشتغل ٣٫٥ ساعات وبتسحب ١١٫٥ وات بشكل ثابت. قديش واط ساعة بتستهلك؟',
      true,
      '40.25 واط ساعة',
    ),
  ]) {
    test(p, () {
      expect(MeasuredNetworkMath.answer(p, arabic: ar), contains(wanted));
    });
  }
  for (final p in [
    'Upstream is 27 MBps and downstream 27 Mbps. Is upstream larger than downstream?',
    'We average 27 Mbps upstream and 27 Mbps downstream. Which package should we purchase?',
    'The switch cabinet runs for 3 hours at a variable 20 watts. How many watt-hours does it consume?',
    'My microwave runs for 2 hours at a constant 30 watts. How many watt-hours does it use?',
    'The switch runs for 3 hours at a steady 20 watts. What battery capacity guarantees that?',
    'The network runs for 3 hours at 20 watts followed by 2 hours at 15 watts. How many watt-hours?',
  ]) {
    test('Do not quietly change units, assumptions, or task: $p', () {
      expect(MeasuredNetworkMath.answer(p, arabic: false), isNull);
    });
  }
}
