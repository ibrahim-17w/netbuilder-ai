import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/contextual_quantitative.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

String answer(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
).text;

void main() {
  test('context survives irrelevant office details without assuming a fix', () {
    const q =
        'We moved the sales team onto new desks while painting the hallway, '
        'and their lead says the screens and power strips all work. Now one old lease '
        'persists on a green jack with link up. The users were not moved to a new subnet '
        'on purpose and the cable labels were never updated. What should we verify '
        'about the actual switch access port and VLAN before blaming the DHCP server?';
    expect(q.length, greaterThan(280));
    expect(
      answer(q),
      allOf(
        contains('access VLAN'),
        anyOf(contains('old lease'), contains('retained DHCP lease')),
        contains('trunks'),
      ),
    );
  });

  test('held-out PoE budget distinguishes supply from endpoint load', () {
    final fits = answer(
      'A camera draws 9 W and the switch budget is 46 W. Can it run three cameras and an 11 W access point on PoE, is that enough?',
    );
    expect(
      fits,
      allOf(contains('at least 38 W'), contains('46 W'), contains('per-port')),
    );
    final short = answer(
      'Camera uses 14 W. The switch budget is 45 W. Is that enough for three cameras and a 12 W AP using PoE?',
    );
    expect(
      short,
      allOf(contains('54 W'), contains('45 W'), contains('not enough')),
    );
    expect(
      ContextualQuantitative.answer(
        'Configure a network with PoE power for an access point.',
      ),
      isNull,
    );
  });

  test('held-out address and failure labels distinguish inference from proof', () {
    expect(
      answer(
        'Is 198.51.100.31 the last usable host on our /29 subnet, or reserved?',
      ),
      allOf(contains('broadcast address'), contains('198.51.100.30')),
    );
    expect(
      answer(
        'The router delegated a /60 downstream but its WAN looks link-local. Is IA_PD evidence of the separate downstream prefix?',
      ),
      contains('IA_PD'),
    );
    expect(
      answer(
        'The branch resolver gave SERVFAIL for my internal name. Does that prove the name cannot exist in this DNS view?',
      ),
      allOf(
        contains('SERVFAIL'),
        contains('NXDOMAIN'),
        contains('does not establish'),
      ),
    );
  });

  test('held-out Syrian wording and change controls do not steal plan tasks', () {
    expect(
      answer(
        'المحلل أعطاني SERVFAIL والاسم قديم، هل هالشي بيثبت إنه محذوف من DNS؟',
      ),
      allOf(contains('SERVFAIL'), contains('NXDOMAIN')),
    );
    for (final q in [
      'Can you configure the redundant trunks and enable Spanning Tree where one port was blocked?',
      'Build a Packet Tracer WAN with failover, and keep all their old SIP calls.',
      'Apply the new static IPv4 address and change the DHCP lease on the office router.',
      'Enable a checksum offload on the desktop and disable the old switch mirror capture.',
    ]) {
      expect(NetworkStudy.specificContextualQuestion(q), isNull, reason: q);
    }
  });
}
