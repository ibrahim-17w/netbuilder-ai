import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/lan_capacity_question.dart';
import 'package:net_builder/services/net_design_registry.dart';
import 'package:net_builder/services/network_study.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

String reply(String q) => OfflineAssistantService.reply(
  rawText: q,
  normalized: CasualEnglish.normalize(q),
  target: 'packet-tracer',
).text;

void main() {
  test('computes actual ordinary LAN capacity rather than assuming the prompt', () {
    expect(
      reply('Can 12 PCs and 2 routers fit in 198.51.100.17/28?'),
      allOf(
        contains('198.51.100.16/28'),
        contains('14 usable'),
        contains('0 usable addresses remain'),
      ),
    );
    expect(
      reply('Will 13 clients and two gateways fit within 198.51.100.16/28?'),
      allOf(contains('15 addresses'), contains('/27')),
    );
    expect(
      reply(
        'Is there room for 5 clients, one router, and a server in 203.0.113.4/29?',
      ),
      allOf(contains('7 addresses'), contains('/28')),
    );
    expect(
      reply('Can two routers fit on the LAN 203.0.113.8/31?'),
      contains('point-to-point'),
    );
    expect(
      LanCapacityQuestion.answer(
        'Will 29 clients fit without a router in 192.0.2.0/27?',
      ),
      isNull,
    );
    expect(
      reply(
        'Can 999999999 PCs, 999999999 laptops, 999999999 printers, 999999999 clients and 999999999 servers fit in 192.0.2.0/24?',
      ),
      contains('exceeds all assignable addresses'),
    );
    expect(
      reply('Will 1 client fit in 203.0.113.20/32?'),
      contains('single-host'),
    );
    expect(
      LanCapacityQuestion.answer(
        'Will 30 computers and a router fit into 192.168.50.256/27?',
      ),
      isNull,
    );
    expect(
      LanCapacityQuestion.answer(
        'Will 30 devices and gateways fit into 192.0.2.0/27?',
      ),
      isNull,
    );
    expect(
      LanCapacityQuestion.answer(
        'Can 12 PCs per VLAN fit in 198.51.100.16/28?',
      ),
      isNull,
    );
    expect(
      LanCapacityQuestion.answer(
        'Will 30 computers fit in 192.0.2.0/27 or 192.0.2.0/26?',
      ),
      isNull,
    );
  });

  test('meaning stays precise on a second set of English and Arabic prompts', () {
    expect(
      reply('Can a normal PC use the highest address of its subnet?'),
      contains('subnet-directed broadcast'),
    );
    expect(
      reply(
        'My router can ping the website but clients can’t; what does the source address change?',
      ),
      contains('return path'),
    );
    expect(
      reply(
        'If I ping IP successfully but the hostname won’t resolve, what should I inspect?',
      ),
      contains('resolver configured'),
    );
    expect(
      reply('ليش الـ ping شغال على IP بس اسم الخادم ما بيشتغل؟'),
      allOf(contains('DNS'), contains('العنوان المتوقع')),
    );
    expect(
      reply('Does a shared SSID mean a 2.4 GHz-only phone can join on 5 GHz?'),
      contains('cannot associate'),
    );
    expect(
      reply(
        'Should I choose an 80 MHz Wi-Fi channel over 20 MHz in a busy office?',
      ),
      allOf(contains('20 MHz'), contains('interference')),
    );
    expect(
      reply('هل عرض القناة 80 MHz أفضل دائماً لو عندي نقاط وصول كثيرة؟'),
      contains('التداخل'),
    );
    expect(
      reply('Can an unused port alone give me a backup uplink?'),
      contains('independent path'),
    );
  });

  test(
    'official range is not silently conflated with public registry allocation',
    () {
      for (final n in [65280, 65311, 65534]) {
        expect(
          reply('What is DNS record type $n?'),
          allOf(
            contains('$n'),
            contains('65280–65534'),
            contains('reserved for Private Use'),
            contains('does not mean it is free'),
          ),
        );
      }
      expect(
        reply('What is DNS RR type 65535?'),
        isNot(contains('reserved for Private Use')),
      );
      expect(
        NetDesignRegistry.answer('Configure DNS RR type 65532 in this lab.'),
        isNull,
      );
      expect(
        NetDesignRegistry.answer(
          'Why does DNS RR type 65532 fail on this resolver?',
        ),
        isNull,
      );
    },
  );

  test('routing questions do not hijack explicit plan or command requests', () {
    final commands = [
      'Build a LAN 192.0.2.0/27 for 30 computers and a router.',
      'Can you build a Packet Tracer LAN with 30 computers and a router at 192.0.2.0/27?',
      'Configure a backup uplink through the spare port for redundancy.',
      'Create a shared SSID on both bands for the phones.',
      'Set channel width to 20 MHz on every Wi-Fi access point.',
    ];
    for (final q in commands) {
      expect(NetworkStudy.specificOperationalQuestion(q), isNull, reason: q);
      expect(LanCapacityQuestion.answer(q), isNull, reason: q);
    }
  });
}
