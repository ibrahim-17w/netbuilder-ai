import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/arabizi_bridge.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

int count(NetworkIntent plan, String type) =>
    plan.nodes.where((node) => node.type == type).length;

String reply(String text) => OfflineAssistantService.reply(
  rawText: text,
  normalized: CasualEnglish.normalize(text),
  target: 'packet-tracer',
).text;

/// Gaps found by probing casual phrasings nobody had typed at the app yet:
/// endpoint synonyms, the multiplier cross, a per-site clause swallowing a
/// globally-placed router, Arabizi (Latin-script Arabic), and three
/// questions with no topic of their own.
void main() {
  group('endpoint synonyms count as PCs', () {
    test('"10 end devices" plans ten PCs', () {
      final plan = NetworkIntent.parseSimple(
        'lab',
        '10 end devices and 2 routers',
      );
      expect(count(plan, 'pc'), 10);
      expect(count(plan, 'router'), 2);
    });

    test('"10 desktops" plans ten PCs', () {
      final plan = NetworkIntent.parseSimple(
        'lab',
        '10 desktops, 2 routers, 1 firewall',
      );
      expect(count(plan, 'pc'), 10);
      expect(count(plan, 'firewall'), 1);
    });

    test('a counted generic "devices" is endpoints', () {
      final plan = NetworkIntent.parseSimple(
        'lab',
        'my home network with 4 devices and a router for the family',
      );
      expect(count(plan, 'pc'), 4);
    });

    test('the multiplier cross counts: "5 x pc, 2 x router"', () {
      final plan = NetworkIntent.parseSimple('lab', '5 x pc, 2 x router');
      expect(count(plan, 'pc'), 5);
      expect(count(plan, 'router'), 2);
    });
  });

  test('a globally placed router is not multiplied per floor', () {
    final plan = NetworkIntent.parseSimple(
      'lab',
      '3 floors, each floor 10 pcs, 1 switch per floor, router at top',
    );
    expect(count(plan, 'pc'), 30);
    expect(count(plan, 'switch'), 3);
    expect(count(plan, 'router'), 1);
  });

  group('Arabizi detection is strict', () {
    test('digit-letter Arabizi is detected', () {
      expect(ArabiziBridge.hasArabizi('el net 3andi daeef'), isTrue);
      expect(ArabiziBridge.hasArabizi('mesh 3aref akhd config'), isTrue);
    });

    test('ordinary English and lookalikes are not', () {
      expect(ArabiziBridge.hasArabizi('build a b2b network'), isFalse);
      expect(ArabiziBridge.hasArabizi('802.11 wifi setup'), isFalse);
      expect(ArabiziBridge.hasArabizi('how many hosts in a /26'), isFalse);
      expect(ArabiziBridge.hasArabizi('g0/1 shutdown'), isFalse);
      // The regression that shipped first: "can you make gns3 files?"
      // transliterated before the identity branch could answer it.
      expect(ArabiziBridge.hasArabizi('can you make gns3 files ?'), isFalse);
      // Golden-benchmark lookalikes: trailing digits and digit-inside
      // product names are not transliterated words either.
      expect(
        ArabiziBridge.hasArabizi('how do I test throughput with iperf3?'),
        isFalse,
      );
      expect(
        ArabiziBridge.hasArabizi('SNMPv3 authPriv vs SNMPv2c community'),
        isFalse,
      );
    });

    test('transliteration keeps networking loanwords in Latin', () {
      final ar = ArabiziBridge.toArabic('mesh 3aref akhd config lel router');
      expect(ar, contains('config'));
      expect(ar, contains('مش'));
      expect(ar, contains('لل'));
    });
  });

  group('Arabizi questions reach their topics', () {
    test('weak net / dropping wifi opens the wifi fault path', () {
      final r = reply('el net 3andi daeef w el wifi byefsal kol shwaya');
      expect(r.toLowerCase(), contains('wifi'));
      expect(r, isNot(contains('Networking Context & Key Takeaways')));
    });

    test('"tell me about OSPF step by step" reaches OSPF', () {
      final r = reply('a2ouli 3ala ospf bstep a2adel');
      expect(r, contains('OSPF is a link-state'));
    });

    test('"how do I get the router config" reaches show running-config', () {
      final r = reply('mesh 3aref akhd config lel router');
      expect(r, contains('show running-config'));
    });
  });

  group('questions that had no topic of their own', () {
    test('the OSI model in easy words explains the layers', () {
      final r = reply('osi model in easy words');
      expect(r, contains('seven layers'));
      expect(r, contains('Physical'));
    });

    test('a printer that will not join wifi gets printer checks', () {
      final r = reply('my printer wont connect to wifi');
      expect(r, contains('SSID'));
      expect(r, isNot(contains('Start at the switch port the PC uses')));
    });

    test('"quiz me" quizzes instead of lecturing', () {
      final r = reply('test my ccna prep, quiz me on subnetting');
      expect(r, contains('Quiz - subnetting'));
      expect(r, contains('62 usable hosts'));
    });

    test('whole-house wifi gets a placement answer', () {
      final r = reply('i need wifi in the whole house, 3 floors, no ethernet');
      expect(r, contains('one AP per floor'));
    });
  });
}
