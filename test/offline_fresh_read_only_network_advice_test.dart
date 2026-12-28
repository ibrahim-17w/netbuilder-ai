import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  for (final (p, pattern) in [
    (
      'Our factory hands out 168 IPv4 addresses. 8 different ones are reserved for badge readers and time clocks. What’s the maximum left for temporary devices?',
      r'160|no network change',
    ),
    (
      'Our factory hands out IPv4 addresses and some are reserved for badge readers. What is the maximum left for temporary devices?',
      r'no network change',
    ),
    (
      'The stadium recorder receives 17 security cameras, each sending 2 Mbps at the same time. Add up only their incoming video rates.',
      r'34|[Nn]o network change',
    ),
    (
      "I'm visiting a client and brought a small swtich for three laptops. Their wall socket looks unused. Can I connect it? Nobody gave permission to log into the network equipment, and work can't be interrupted. What can I do from my own device or ask its owner to check?",
      r'without permission from the network owner',
    ),
    (
      'One netwrok outlet has a label, but two patch panel cables have an identical label. How do I identify the correct one while people work? We can look at information but must not change any settings while staff use it.',
      r'Don’t patch or unplug',
    ),
    (
      'عند ازبون في بريزة نت فاضية وجبت سويتش صغير لثلاث لابتوبات. بوصّله عادي؟ ما حدا عطاني إذن فوت عأجهزة الشبكه وما فينا نوقف الشغل.',
      r'موافقة مسؤول الشبكة',
    ),
    (
      'بريزة الشبكة عليها اسم بس بالباتش بانل في كبلين مكتوب عليهن نفس الاسم. كيف بعرف الصح والناس عم تشتغل؟',
      r'مسؤول الشبكة',
    ),
    (
      'Our restaurant can download menus fast, but uploading the day’s takings takes forever from a wired computer. We can look at information but must not change any setings while staff use it.',
      r'(?:[Ss]ettings unchanged|upload|compare)',
    ),
  ]) {
    test(p, () {
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(a.repairedPlan, isNull);
      expect(a.intent, isNot('change'));
      expect(a.text, matches(RegExp(pattern)));
      expect(
        a.text,
        isNot(
          matches(
            RegExp(
              r'\b(?:erase|wipe|reload)\b|apply the change|^Connect that panel',
              caseSensitive: false,
            ),
          ),
        ),
      );
    });
  }
  test(
    'explicit lab design does not get silently converted to read-only advice',
    () {
      const explicit =
          'Build a Packet Tracer lab for our factory with a switch and 6 PCs. How many DHCP addresses remain?';
      expect(
        ReadOnlyNetworkAdvice.uncertainCalculation(explicit, arabic: false),
        isNull,
      );
      expect(ReadOnlyNetworkAdvice.authority(explicit, arabic: false), isNull);
    },
  );
}
