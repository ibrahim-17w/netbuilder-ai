// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

void main() {
  final report = PktAnalysisChat.snapshot(
    {
      'devices': [
        for (final i in [1, 2])
          {
            'name': 'PC$i',
            'type': 'PC',
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'ip': '192.168.7.${19 + i}',
                'mask': '255.255.255.0',
                'gateway': '192.168.7.1',
                'dhcp': i == 1,
              },
            ],
          },
        {
          'name': 'SW0',
          'type': 'Switch',
          'vlans': [10, 20],
          'switchports': [
            {
              'interface': 'GigabitEthernet0/1',
              'mode': 'trunk',
              'nativeVlan': 1,
              'allowedVlans': [10, 20],
            },
          ],
        },
        {
          'name': 'SRV1',
          'type': 'Server',
          'services': ['DNS', 'HTTP'],
        },
      ],
      'links': [
        for (final i in [1, 2])
          {
            'a': 'PC$i',
            'aIf': 'FastEthernet0',
            'b': 'SW0',
            'bIf': 'FastEthernet0/$i',
          },
      ],
    },
    path: 'office.pkt',
    name: 'office.pkt',
  );
  final cases =
      jsonDecode(
            r'''[["devices","What devices are already in my office file?",["PC1","SW0","SRV1"]],["devices","What equipment did I end up with?",["PC1","SW0","SRV1"]],["devices","Can you list the boxes we have?",["PC1","SW0","SRV1"]],["devices","How many devices are in here altogether?",["PC1","SW0","SRV1"]],["devices","Which machines did you put in the lab?",["PC1","SW0","SRV1"]],["devices","Give me an equipment list please",["PC1","SW0","SRV1"]],["devices","شو الأجهزة الموجودة بالملف؟",["PC1","SW0","SRV1"]],["devices","كم جهاز عندي بهالشبكة؟",["PC1","SW0","SRV1"]],["devices","list the devcies in the file plz",["PC1","SW0","SRV1"]],["devices","كم device عندي بالملف؟",["PC1","SW0","SRV1"]],["links","Show links in the saved office",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","What is plugged into what?",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","Which boxes are wired together?",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","Can I see a list of cables?",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","Where do my wires go?",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","Who plugs into who in this file?",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","شو موصول بشو بهالشبكة؟",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","فرجيني التوصيلات الموجودة",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","show the cabls in my file",["FastEthernet0/1","FastEthernet0/2","PC1"]],["links","وين ال cables تبع الشبكة؟",["FastEthernet0/1","FastEthernet0/2","PC1"]],["addresses","Show IPs in my file",["192.168.7.20","192.168.7.21"]],["addresses","What addresses did the computers get?",["192.168.7.20","192.168.7.21"]],["addresses","Can I have the list of IP addresses?",["192.168.7.20","192.168.7.21"]],["addresses","Which box has which address?",["192.168.7.20","192.168.7.21"]],["addresses","What are the numbers assigned to each PC?",["192.168.7.20","192.168.7.21"]],["addresses","Where can I see all the IPs?",["192.168.7.20","192.168.7.21"]],["addresses","شو عناوين الأجهزة عندي؟",["192.168.7.20","192.168.7.21"]],["addresses","اعرض عناوين الآي بي بالملف",["192.168.7.20","192.168.7.21"]],["addresses","list the ip adress for each computer",["192.168.7.20","192.168.7.21"]],["addresses","فرجيني ال IPs للأجهزة",["192.168.7.20","192.168.7.21"]],["details","Tell me about PC1",["PC1","192.168.7.20","192.168.7.1"]],["details","What do we know about PC1 in this file?",["PC1","192.168.7.20","192.168.7.1"]],["details","Can I see the details for the box called PC1?",["PC1","192.168.7.20","192.168.7.1"]],["details","What's on PC1 right now?",["PC1","192.168.7.20","192.168.7.1"]],["details","Show me PC1's settings please",["PC1","192.168.7.20","192.168.7.1"]],["details","What's written down for PC1?",["PC1","192.168.7.20","192.168.7.1"]],["details","شو إعدادات PC1 عندي؟",["PC1","192.168.7.20","192.168.7.1"]],["details","احكيلي عن جهاز PC1",["PC1","192.168.7.20","192.168.7.1"]],["details","pc1 detials please",["PC1","192.168.7.20","192.168.7.1"]],["details","فرجيني settings تبع PC1",["PC1","192.168.7.20","192.168.7.1"]],["limits","What can this scan prove?",["cannot verify","Packet Tracer"]],["limits","Did you actually send packets?",["cannot verify","Packet Tracer"]],["limits","Is that a real ping or a guess?",["cannot verify","Packet Tracer"]],["limits","Does this tell me if the real PCs replied?",["cannot verify","Packet Tracer"]],["limits","Did Packet Tracer actually run?",["cannot verify","Packet Tracer"]],["limits","Does a green result mean this was tested live?",["cannot verify","Packet Tracer"]],["limits","يعني فعلا بعتت باكيتات؟",["cannot verify","Packet Tracer"]],["limits","هالفحص من الملف ولا من الشبكة الحقيقية؟",["cannot verify","Packet Tracer"]],["limits","did u send a real pign?",["cannot verify","Packet Tracer"]],["limits","ال ping حقيقي ولا تقدير؟",["cannot verify","Packet Tracer"]],["diff","What changed?",["No earlier snapshot"]],["diff","Is this different from the last save?",["No earlier snapshot"]],["diff","What changed since I last saved it?",["No earlier snapshot"]],["diff","How is this copy different?",["No earlier snapshot"]],["diff","Can you compare my two versions?",["No earlier snapshot"]],["diff","Show the difference from before please",["No earlier snapshot"]],["diff","شو تغير عن النسخة الماضية؟",["No earlier snapshot"]],["diff","قارنلي النسخة الحالية مع القديمة",["No earlier snapshot"]],["diff","what chagned from my last copy",["No earlier snapshot"]],["diff","في فرق عن آخر save؟",["No earlier snapshot"]],["ports","Show switchports on SW0",["GigabitEthernet0/1","trunk"]],["ports","Which ports are trunks on SW0?",["GigabitEthernet0/1","trunk"]],["ports","List the trunk ports on SW0 please",["GigabitEthernet0/1","trunk"]],["ports","Which holes on SW0 carry more than one VLAN?",["GigabitEthernet0/1","trunk"]],["ports","What's the uplink port on SW0 set to?",["GigabitEthernet0/1","trunk"]],["ports","Which plugs on SW0 are for trunks?",["GigabitEthernet0/1","trunk"]],["ports","أي منفذ ترنك على SW0؟",["GigabitEthernet0/1","trunk"]],["ports","فرجيني منافذ الترنك على SW0",["GigabitEthernet0/1","trunk"]],["ports","show sw0 trnuk ports",["GigabitEthernet0/1","trunk"]],["ports","وين ال trunk port على SW0؟",["GigabitEthernet0/1","trunk"]],["modes","Which PCs use DHCP?",["DHCP clients","PC1","PC2"]],["modes","Which PCs get their addresses automatically?",["DHCP clients","PC1","PC2"]],["modes","Who gets an address without typing it in?",["DHCP clients","PC1","PC2"]],["modes","Which computers need a manually set IP?",["DHCP clients","PC1","PC2"]],["modes","Which computers use fixed addresses instead of automatic ones?",["DHCP clients","PC1","PC2"]],["modes","Can you tell which PCs are set to automatic?",["DHCP clients","PC1","PC2"]],["modes","مين بياخد عنوان تلقائي؟",["DHCP clients","PC1","PC2"]],["modes","مين عنده عنوان ثابت ومين تلقائي؟",["DHCP clients","PC1","PC2"]],["modes","which pcs have automtic IPs?",["DHCP clients","PC1","PC2"]],["modes","مين بياخد ال IP لحاله؟",["DHCP clients","PC1","PC2"]],["services","Which services are enabled?",["SRV1","DNS","HTTP"]],["services","What is the server offering?",["SRV1","DNS","HTTP"]],["services","What's turned on on the server?",["SRV1","DNS","HTTP"]],["services","Can you list the server's services?",["SRV1","DNS","HTTP"]],["services","Which services did we enable on our servers?",["SRV1","DNS","HTTP"]],["services","What is my server set up to provide?",["SRV1","DNS","HTTP"]],["services","شو الخدمات المفعلة عالسيرفر؟",["SRV1","DNS","HTTP"]],["services","شو شغال على السيرفر عندي؟",["SRV1","DNS","HTTP"]],["services","wat services r on in my file?",["SRV1","DNS","HTTP"]],["services","شو ال services المفعلة؟",["SRV1","DNS","HTTP"]],["vlans","What VLANs exist in my file?",["SW0","10","20"]],["vlans","How many VLANs did we set up?",["SW0","10","20"]],["vlans","List the VLAN numbers please",["SW0","10","20"]],["vlans","What groups are already defined on the switches?",["SW0","10","20"]],["vlans","Which VLAN IDs are there?",["SW0","10","20"]],["vlans","How have we numbered the VLANs?",["SW0","10","20"]],["vlans","أي شبكات افتراضية موجودة بالملف؟",["SW0","10","20"]],["vlans","شو أرقام الفيلانات عندي؟",["SW0","10","20"]],["vlans","show the vlnas for this lab",["SW0","10","20"]],["vlans","اعرض أرقام ال VLANs",["SW0","10","20"]]]''',
          )
          as List;
  test('100 distinct beginner saved-file questions', () {
    expect(cases.map((c) => c[1]).toSet(), hasLength(100));
    final failures = <String>[];
    final counts = <String, int>{};
    for (final c in cases) {
      final before = jsonEncode(report);
      final reply = PktAnalysisChat.answer(c[1], report);
      final missing = (c[2] as List)
          .where(
            (s) =>
                !(reply?.text.toLowerCase().contains(
                      s.toString().toLowerCase(),
                    ) ??
                    false),
          )
          .toList();
      if (reply == null ||
          reply.fixes.isNotEmpty ||
          missing.isNotEmpty ||
          before != jsonEncode(report)) {
        failures.add(
          '${c[0]}: ${c[1]} | missing=$missing | ${reply?.text.split("\n").first}',
        );
      } else {
        counts[c[0]] = (counts[c[0]] ?? 0) + 1;
      }
    }
    print(
      'Novice saved-file baseline/results ${100 - failures.length}/100: $counts',
    );
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
