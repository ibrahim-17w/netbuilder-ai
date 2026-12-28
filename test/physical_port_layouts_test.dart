import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/physical_port_layouts.dart';

void main() {
  for (final (p, expected) in [
    (
      'Our lab has an 18-port switch and a 14-port switch connected by a single Ethernet link using a socket at each end. We use 6 ports for router connections. How many physical sockets remain?',
      '24 physical switch ports',
    ),
    (
      'في سويتش فيه ١٣ منفذ وسويتش فيه ١٥ منفذ، موصولين بكيبل بياخد فتحة على كل طرف. مستخدمين ٣ منافذ كمان للراوتر. كم فتحة باقي؟',
      'بقي 23 منافذ',
    ),
    (
      'The desk has 7 free Ethernet ports after the uplink is counted. We will connect 3 kiosks; by how many sockets are we short?',
      '0 additional',
    ),
    (
      'بالمكتب بقي ٤ منافذ فاضية بعد حساب وصلة الراوتر. بدنا نشبك ٩ أجهزة دفع بكبل. كم فتحة ناقصنا؟',
      'ناقصك 5 منافذ',
    ),
    (
      '15 phones are Wi-Fi-only, 6 desk computers use Ethernet, and 3 access points have Ethernet backhaul. Count only those endpoint sockets.',
      '9 wired switch sockets',
    ),
    (
      '١٥ موبايل عالوايفاي بس و٦ كمبيوتر موصول بكيبل و٣ نقاط وصول موصولة بكيبل شبكة. كم فتحة بدها الأجهزة لحالها؟',
      'بدك 9 منافذ',
    ),
    (
      'Cable 5 rooms with 2 wired desks in each, plus 3 wired payment terminals outside. Count device cables before any uplinks.',
      '13 device cables',
    ),
    (
      'بدنا نمد كبل لـ ٤ غرف، بكل غرفة ٣ مكاتب سلكية، وخارجها ٥ أجهزة دفع بكبل. احسب كبلات الأجهزة بدون وصلات الربط.',
      'بدك 17 كبل',
    ),
  ]) {
    test(p, () {
      final r = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'Packet Tracer',
      );
      expect(r.text, contains(expected));
      expect(r.repairedPlan, isNull);
      expect(r.intent, isNot('change'));
    });
  }
  for (final p in [
    'Two ordinary switches: 16-port switch and 24-port switch joined by one Ethernet cable using a port at each end, but those sockets are dedicated stacking. We already use 2 more ports for router links. How many sockets remain?',
    'Build and export a network. Cable 5 rooms with 2 wired desks in each, plus 3 wired payment terminals outside. Count device cables before any uplinks.',
    'Cable 5 rooms with 2 wired desks in each, plus 3 wired payment terminals and 4 wired cameras outside. Count device cables before any uplinks.',
    'A ticket counter has 8 free ports. We will connect 16 kiosks. How many sockets are we short after reserving an uplink?',
    '24 phones use only wireless, 4 desk computers need Ethernet and 2 access points are on wireless mesh. Count the switch sockets for endpoints only.',
  ]) {
    test('No exact ledger from ambiguous topology: $p', () {
      expect(PhysicalPortLayouts.answer(p, arabic: false), isNull);
    });
  }
}
