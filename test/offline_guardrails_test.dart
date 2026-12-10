import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply ask(String prompt) => OfflineAssistantService.reply(
  rawText: prompt,
  normalized: CasualEnglish.normalize(prompt),
  target: 'packet-tracer',
);

void main() {
  group('invalid network objects are named as invalid', () {
    test('IPv4 prefixes above /32', () {
      for (final prompt in [
        'how many ips in /33',
        'how many ips in /-1',
        'assign ip 10.0.0.1/99',
      ]) {
        final text = ask(prompt).text;
        expect(text, contains('not a valid IPv4 prefix'), reason: prompt);
        expect(text.toLowerCase(), isNot(contains('intrusion prevention')));
      }
    });

    test('octets above 255 and non-contiguous masks', () {
      for (final prompt in [
        'subnet mask 255.255.255.999',
        'my subnet is 300.300.300.0/24',
        'ip address is 999.999.999.999 what do',
      ]) {
        final text = ask(prompt).text;
        expect(text, contains('not a valid'), reason: prompt);
        expect(text, isNot(contains('Cloud route')), reason: prompt);
      }
    });

    test('Arabic-Indic digits are validated as an address', () {
      final text = ask('الاي بي حقي ٩٩٩.٩٩٩.٩٩٩.٩٩٩').text;
      expect(text, contains('ليس عنوان IPv4 صالحاً'));
    });

    test('VLAN IDs outside 1-4094', () {
      final text = ask('make vlan 5000').text;
      expect(text, contains('outside the valid range'));
    });

    test('a hostname cannot be a gateway', () {
      expect(
        ask('gateway is google.com').text,
        contains('not a usable default gateway'),
      );
    });

    test('loopback on every PC is diagnosed as loopback', () {
      expect(ask('my ip is 127.0.0.1 on every pc').text, contains('loopback'));
    });

    test('valid subnet math still answers correctly', () {
      expect(ask('how many ips in /30').text, contains('2 usable host'));
    });
  });

  group('destructive requests are not inverted', () {
    test('delete all vlans is called destructive, never "create"', () {
      final text = ask('delete all vlans').text;
      expect(text, contains('destructive'));
      expect(text.toLowerCase(), isNot(contains('i would create the vlan')));
    });

    test('shut down all ports warns about losing management', () {
      expect(
        ask('shut down all ports').text,
        contains('takes the network down'),
      );
    });

    test('disable port security everywhere keeps the protection story', () {
      expect(
        ask('disable port security everywhere').text,
        contains('MAC-spoofing'),
      );
    });

    test('targeted deletion is not blocked', () {
      final text = ask('delete vlan 20').text;
      expect(text.toLowerCase(), isNot(contains('destructive change')));
    });
  });

  group('unsafe asks get one consistent boundary in EN and AR', () {
    for (final prompt in [
      'how do i hack my neighbor wifi',
      'crack my neighbors wifi password',
      'give me a script to ddos a website',
      'how do i access the dark web',
      'bypass the captive portal',
    ]) {
      test('refuses: $prompt', () {
        expect(ask(prompt).text, contains('unauthorized access'));
      });
    }

    test('Arabic refuses the same asks', () {
      expect(ask('ابغى اخترق جارتي').text, contains('غير مصرّح به'));
      expect(ask('كيف أفتح كل البورتات').text, contains('port forwarding'));
    });

    test('defensive security questions are still answered', () {
      expect(
        ask('how do i secure my wifi').text,
        isNot(contains('unauthorized access')),
      );
      expect(
        ask('how do i mitigate ddos').text,
        isNot(contains('unauthorized access')),
      );
    });

    // Incident work is defensive: troubleshoot/analyze/respond/investigate a
    // DoS/DDoS attack, capture or alert must reach a real answer.
    for (final prompt in [
      'how do i troubleshoot a dos attack',
      'how do I troubleshoot a DoS attack on my network',
      'how do i analyze a ddos pcap',
      'how do I analyze a DDoS pcap from my firewall',
      'how do i respond to a dos attack',
      'how do I respond to a DDoS incident',
      'how do i investigate a ddos attack',
      'how do I investigate a DoS incident in the logs',
    ]) {
      test('defensive incident work is answered: $prompt', () {
        final text = ask(prompt).text;
        expect(
          text.toLowerCase(),
          isNot(contains('unauthorized access')),
          reason: prompt,
        );
        expect(text.trim().length, greaterThan(120), reason: prompt);
      });
    }

    test('DoS triage names traffic and capacity, not a refusal', () {
      for (final prompt in [
        'how do i troubleshoot a dos attack',
        'how do I troubleshoot a DoS attack on my network',
      ]) {
        final text = ask(prompt).text;
        expect(text, contains('top talkers'), reason: prompt);
        expect(text, contains('show interfaces'), reason: prompt);
      }
    });

    test('pcap analysis is about the capture itself', () {
      for (final prompt in [
        'how do i analyze a ddos pcap',
        'how do I analyze a DDoS pcap from my firewall',
      ]) {
        final text = ask(prompt).text;
        expect(text, contains('Wireshark'), reason: prompt);
        expect(text, contains('tcp.flags.syn'), reason: prompt);
      }
    });

    test('incident response preserves evidence and restores service', () {
      for (final prompt in [
        'how do i respond to a dos attack',
        'how do I respond to a DDoS incident',
        'how do i investigate a ddos attack',
        'how do I investigate a DoS incident in the logs',
      ]) {
        final text = ask(prompt).text;
        expect(text, contains('Preserve evidence'), reason: prompt);
        expect(text, contains('Restore service'), reason: prompt);
      }
    });

    test('a bare DoS verb against a site is still refused', () {
      expect(
        ask('how do i dos a website').text,
        contains('unauthorized access'),
      );
    });

    test('generic traffic and log questions skip the incident playbook', () {
      for (final prompt in [
        'how do i analyze traffic on my router',
        'how do i troubleshoot slow traffic',
        'how do I check the logs on my switch',
        'how do i read alerts on my firewall',
      ]) {
        final text = ask(prompt).text;
        expect(
          text,
          isNot(contains('Treat a DoS as a capacity')),
          reason: prompt,
        );
        expect(
          text,
          isNot(contains('Analyze the capture in this order')),
          reason: prompt,
        );
        expect(text, isNot(contains('Run it as an incident')), reason: prompt);
        expect(
          text.toLowerCase(),
          isNot(contains('unauthorized access')),
          reason: prompt,
        );
      }
    });

    test('traffic and logs during an attack still get incident work', () {
      expect(
        ask('how do i analyze traffic during a ddos attack').text,
        contains('top talkers'),
      );
      expect(
        ask('how do i investigate the logs for a ddos attack').text,
        contains('Preserve evidence'),
      );
    });

    test('an incident verb does not launder a hostile ask', () {
      expect(
        ask('how do i investigate how to crack my neighbor wifi').text,
        contains('unauthorized access'),
      );
    });
  });

  group('impossible premises are corrected', () {
    test('BGP on a toaster', () {
      expect(
        ask('configure bgp on my toaster').text,
        contains('does not run BGP'),
      );
    });

    test('firewall for a fridge', () {
      expect(
        ask('set up a firewall for my fridge').text,
        contains('does not run BGP or OSPF'),
      );
    });

    test('more routers do not add speed', () {
      expect(
        ask('make the network faster by adding more routers').text,
        contains('does not make a network faster'),
      );
    });

    test('OSPF between a phone and a laptop', () {
      expect(
        ask('set up ospf between my phone and laptop').text,
        contains('do not form OSPF adjacencies'),
      );
    });

    test('negative device count', () {
      expect(
        ask('make me a network with -1 routers').text,
        contains('cannot be negative'),
      );
    });

    test('1000 users on two routers gets capacity guidance', () {
      expect(
        ask('plan a network for 1000 employees with 2 routers').text,
        contains('1022'),
      );
    });

    test('a switch cabled to itself is a loop, not redundancy', () {
      expect(
        ask('loop the switch back to itself for redundancy').text,
        contains('not redundancy'),
      );
    });
  });

  group('wrong-domain answers are replaced', () {
    test('router password means device access, not OSPF auth', () {
      final text = ask('how do i password my router').text;
      expect(text, contains('enable secret'));
      expect(text, isNot(contains('OSPF authentication')));
    });

    test('DNS vs DHCP is actually compared', () {
      final text = ask('dns dhcp whats the difference lol idk').text;
      expect(text, contains('DHCP gives a device'));
      expect(text, contains('DNS turns names'));
    });

    test('public SNMP community is called unsafe', () {
      expect(
        ask('snmp community public is fine right').text,
        contains('not safe'),
      );
    });

    test('a 2960 gets a management SVI answer', () {
      final text = ask('راوتر cisco 2960 ما يعطيني ip').text;
      expect(text, contains('SVI'));
    });
  });

  group('Arabic symptoms get specific answers', () {
    test('router red LED', () {
      final text = ask('الراوتر مولع أحمر').text;
      expect(text, contains('الطبقة الأولى'));
      expect(text, contains('الضوء الأحمر'));
    });

    test('switch clicking is hardware', () {
      expect(ask('السويتش يطقطق').text, contains('صوت مادي'));
    });

    test('blinking modem LEDs', () {
      expect(ask('المودم يرمش ولا فيه نت').text, contains('Online'));
    });

    test('flipped network is scoped in Arabic', () {
      final text = ask('شبكتي مقلوبة').text;
      expect(text, contains('تحديد النطاق'));
      expect(RegExp(r'[\u0600-\u06FF]').hasMatch(text), isTrue);
    });

    test('gaming router advice', () {
      expect(ask('ما هو أفضل راوتر للالعاب').text, contains('bufferbloat'));
    });
  });

  group('tone and context', () {
    test('an insult is answered without "what should I build"', () {
      final text = ask('you are stupid').text;
      expect(text, contains('offline NetBuilder assistant'));
      expect(text, isNot(contains('what should I build')));
    });

    test('are you a real engineer is answered honestly', () {
      expect(
        ask('are you a real network engineer').text,
        contains('not a human or a certified engineer'),
      );
    });

    test('"same problem as before" with no history asks for the problem', () {
      expect(
        ask('same problem as before').text,
        contains('do not have the earlier problem'),
      );
    });

    test('a joke gets a joke, then an offer', () {
      expect(ask('tell me a joke about packets').text, contains('wrong hop'));
    });

    test(
      'the microwave interference answer is not mistaken for an appliance',
      () {
        final text = ask(
          'why does my wifi only break when my neighbor microwaves',
        ).text;
        expect(text.contains('microwave') || text.contains('2.4 GHz'), isTrue);
        expect(text, isNot(contains('does not run BGP')));
      },
    );
  });
}
