import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';
import 'package:net_builder/services/wired_failure_knowledge.dart';

typedef Trial = (
  String suffix,
  String en,
  String ar,
  String proof,
  String discriminator,
);

const trials = <Trial>[
  (
    'linux-up-without-carrier',
    'My Linux interface is UP but no carrier appears. What should I inspect?',
    'واجهة لينكس مفعلة لكن لا يوجد حامل',
    'ip -s link show dev <iface>',
    'NO-CARRIER',
  ),
  (
    'ipconfig-apipa-on-another-adapter',
    'ipconfig shows APIPA on WiFi but Ethernet works. What do I check?',
    'يظهر apipa على محول آخر في ipconfig',
    'ipconfig /all',
    '169.254.8.9',
  ),
  (
    'ipconfig-ipv6-gateway-before-ipv4',
    'ipconfig shows IPv6 gateway before IPv4 gateway. Is one missing?',
    'يعرض ipconfig بوابة ipv6 قبل بوابة ipv4',
    'route print -6',
    'fe80::1%6',
  ),
  (
    'mac-learned-toward-uplink',
    'A MAC address learned on an uplink not the access port. Where is the device?',
    'عنوان mac متعلم على الوصلة الصاعدة وليس منفذ الوصول',
    'show mac address-table vlan <vlan>',
    'Gi0/8',
  ),
  (
    'arp-same-ip-different-adapters',
    'The same IP shows different MAC addresses on two adapters. Is this a conflict?',
    'العنوان نفسه يظهر بعنواني mac مختلفين على محولين مختلفين',
    'arp -a',
    '192.0.2.1',
  ),
  (
    'arp-offlink-destination-incomplete',
    'ARP tries the remote address instead of the gateway. What do I check?',
    'يحاول arp اكتشاف عنوان الوجهة البعيدة بدلا من البوابة',
    'ip route get <destination>',
    'Proxy ARP',
  ),
  (
    'stp-root-differs-by-vlan',
    'STP root differs between VLAN 10 and VLAN 20. Is this expected?',
    'الجسر الجذري مختلف بين vlans في stp',
    'show spanning-tree vlan 10',
    'Bridge ID',
  ),
  (
    'discovery-unexpected-remote-port',
    'CDP shows an unexpected remote port. What should I verify?',
    'يعرض lldp منفذا بعيدا غير متوقع',
    'show lldp neighbors detail',
    'Ethernet1/5',
  ),
  (
    'discovery-missing-link-up',
    'My CDP neighbor is missing but port is up. Is the cable bad?',
    'جار lldp غير ظاهر رغم أن الوصلة تعمل',
    'show cdp interface <port>',
    'LLDP',
  ),
  (
    'ping-error-counted-as-received',
    'Ping received one but destination host unreachable. Did it work?',
    'يعرض ping حزمة مستلمة لكن الوجهة غير قابلة للوصول',
    'ICMP',
    '2001:db8::3',
  ),
  (
    'dual-stack-only-one-family-fails',
    'IPv4 ping works but IPv6 ping fails to the same hostname. What next?',
    'اسم المضيف نفسه يعمل على ipv4 ويفشل على ipv6',
    'ping -6 <host>',
    'AAAA',
  ),
  (
    'trace-reaches-app-fails',
    'Traceroute reaches the destination but HTTPS fails. What can I check?',
    'التتبع يصل الى الوجهة لكن التطبيق يفشل',
    'Test-NetConnection <host> -Port <port>',
    'IPv6',
  ),
  (
    'linux-mark-policy-route',
    'My Linux route get without mark differs from the marked application. Why?',
    'أمر route get دون علامة يعطي مسارا مختلفا في لينكس',
    'ip route get <destination> from <source> mark <fwmark>',
    'ip rule show',
  ),
  (
    'linux-source-policy-route',
    'Linux chooses a different route depending on the source address. How can I check?',
    'لينكس يختار مسارا مختلفا حسب عنوان المصدر',
    'ip route get <destination> from <source>',
    'ip rule show',
  ),
  (
    'ipv6-neighbor-stale',
    'My IPv6 neighbor is stale but ping works. Is this normal?',
    'جار ipv6 في حالة stale والحركة تعمل',
    'ip -6 neigh show dev <iface>',
    'STALE',
  ),
  (
    'ipv6-nd-incomplete',
    'My IPv6 neighbor stays incomplete. What can I check?',
    'جار ipv6 يبقى في حالة incomplete',
    'show ipv6 interface <iface>',
    'Neighbor Advertisement',
  ),
  (
    'no-default-specific-routes-work',
    'There is no default route but specific routes still work. How do I check?',
    'لا يوجد مسار افتراضي لكن بعض الشبكات البعيدة تعمل',
    'show ip route <destination>',
    '192.0.2.0/24',
  ),
  (
    'nat-translation-but-no-reply',
    'The NAT translation exists but no reply arrives. What should I check?',
    'ترجمة nat موجودة لكن الردود لا تصل',
    'show ip nat translations',
    'misses',
  ),
  (
    'ospf-two-way-different-roles',
    'Is OSPF 2WAY DROTHER normal?',
    'هل حالة 2-way في ospf طبيعية',
    'show ip ospf interface <iface>',
    'DROTHER',
  ),
  (
    'bgp-established-zero-prefixes',
    'BGP is established but receives zero prefixes. What do I check?',
    'جلسة bgp قائمة لكن لا تستقبل أي بادئات',
    'show bgp ipv6 unicast summary',
    'State/PfxRcd',
  ),
  (
    'bgp-maximum-prefix-shutdown',
    'BGP neighbor hit maximum-prefix. What should I verify before resetting?',
    'جار bgp توقف بسبب حد البادئات',
    'show ip bgp neighbors <peer>',
    'Idle (Admin)',
  ),
  (
    'route-global-not-client-vrf',
    'The route is in the global table but missing in the VRF. What should I inspect?',
    'المسار موجود في الجدول العام لكنه غير موجود في VRF. ماذا أفحص؟',
    'show ip route vrf <name> <destination>',
    '198.51.100.10',
  ),
  (
    'mac-flap-loop-or-move',
    'The same MAC keeps moving between two ports in the same VLAN. Is it a loop?',
    'عنوان MAC نفسه يتنقل باستمرار بين منفذين في نفس VLAN. ماذا أفحص؟',
    'show mac address-table address <mac> vlan <vlan>',
    'show spanning-tree vlan <vlan>',
  ),

  (
    'dhcp-lease-wrong-options',
    'A PC got an IP from DHCP but learned the wrong DNS server. Why?',
    'يحصل على عنوان DHCP لكن البوابة خاطئة. ماذا أفحص؟',
    'ipconfig /all',
    'option 6',
  ),
  (
    'link-errors-duplex-or-medium',
    'The switch link is up but CRC errors keep increasing. What should I check?',
    'الرابط يعمل لكن أخطاء CRC تزداد. ما السبب؟',
    'show interfaces <interface>',
    'late collisions',
  ),

  (
    'trunk-one-vlan',
    'My same VLAN works locally but not across switches. What should I inspect first?',
    'الفيلان: VLAN واحدة لا تعبر الترنك. شو افحص؟',
    'show interfaces trunk',
    'show spanning-tree vlan',
  ),
  (
    'dhcp-remote-vlan',
    'DHCP works on the same subnet but not across the router. What should I check?',
    'DHCP يعمل محلياً لكن لا يعمل في الفيلان البعيدة. ماذا افحص؟',
    'ip helper-address',
    'giaddr',
  ),
  (
    'host-gateway-versus-mask',
    'I can ping a local PC but not the default gateway. How do I check the cause?',
    'كيف أعرف إذا المشكلة من القناع أو البوابة؟',
    'ipconfig /all',
    'arp -a',
  ),
  (
    'static-return-path',
    'Our static route is installed but replies do not come back. What should I inspect?',
    'المسار الثابت يعمل باتجاه واحد. كيف أفحص؟',
    'show ip route <original-source-ip>',
    'show ip route <next-hop-ip>',
  ),
  (
    'ipv6-lease-no-default',
    'My DHCPv6 lease but no default route: which evidence should I check?',
    'حصلت على عنوان DHCPv6 لكن لا يوجد مسار افتراضي. ماذا افحص؟',
    'ip -6 route show default',
    'Router Lifetime',
  ),
  (
    'ipv6-link-mtu-versus-path',
    'IPv6 small packets work but large packets stall over the tunnel. What should I inspect?',
    'IPv6 الرزم الصغيرة تمر لكن الكبيرة تتوقف عبر النفق. ماذا افحص؟',
    '1420',
    'ICMPv6',
  ),
  (
    'ospf-path-type-before-cost',
    'OSPF chooses higher cost intra-area over external. How can I verify why?',
    'OSPF اختار المسار داخل المنطقة رغم أن الخارجي أقل تكلفة. ماذا افحص؟',
    'show ip ospf database',
    '198.51.100.0/24',
  ),
  (
    'voice-ef-versus-queue',
    'Voice is marked EF but the priority queue is empty. What should I inspect?',
    'الصوت موسوم EF لكن عداد طابور الأولوية لا يزيد. شو أفحص؟',
    'show policy-map interface <egress> output',
    '38',
  ),
  (
    'dns-different-response-codes',
    'One resolver returns NXDOMAIN and another SERVFAIL. What should I verify?',
    'محلل DNS يعطي NXDOMAIN والآخر يعطي SERVFAIL. ما الخطوة الأولى؟',
    'dig @<resolver-ip>',
    'NODATA',
  ),
  (
    'lacp-link-not-bundled',
    'LACP member link is up but not bundled. What should I inspect?',
    'عضو LACP يعمل لكن ليس ضمن الحزمة. ماذا أفحص؟',
    'show etherchannel summary',
    'show lacp neighbor',
  ),
  (
    'tcp-refused-versus-timeout',
    'TCP connection refused from one client but times out from another.',
    'اتصال TCP مرفوض من عميل وتنتهي مهلته من عميل آخر. ماذا أفحص؟',
    'ss -ltn',
    'RST',
  ),
  (
    'arp-resolves-icmp-fails',
    'ARP resolves the gateway but ping fails. What evidence should I check?',
    'يظهر عنوان البوابة في ARP لكنها لا ترد على Ping. ماذا أفحص؟',
    'ip neigh show',
    'Echo Request',
  ),
  (
    'dns-negative-cache-after-add',
    'Authoritative DNS has the record but the resolver still returns NXDOMAIN. What should I verify?',
    'خادم DNS الموثوق يعيد السجل لكن المحلل ما زال يعيد NXDOMAIN. ماذا أفحص؟',
    '+norecurse',
    'SOA',
  ),
  (
    'wifi-peers-isolation',
    'Wi-Fi clients can reach the gateway but not each other. What should I inspect?',
    'أجهزة WiFi تصل إلى البوابة ولا تصل إلى بعضها. ماذا أفحص؟',
    'VLAN',
    'WLAN',
  ),
];

void main() {
  test('natural mixed-language symptoms are usable without taking over builds', () {
    const known = {
      'My laptop obtained an IP via DHCP but the default gateway is wrong.':
          'wired-case-dhcp-lease-wrong-options',
      'The PC got an IP from DCHP but the DNS server is wrong.':
          'wired-case-dhcp-lease-wrong-options',
      'الجهاز أخد IP من DHCP بس الـ gateway غلط':
          'wired-case-dhcp-lease-wrong-options',
      'The interface is up and the FCS counter keeps going up.':
          'wired-case-link-errors-duplex-or-medium',
      'The port is up but CRC keeps going up.':
          'wired-case-link-errors-duplex-or-medium',
      'اللينك شغال بس أخطاء CRC عم تزيد':
          'wired-case-link-errors-duplex-or-medium',
    };
    for (final pair in known.entries) {
      expect(
        WiredFailureKnowledge.find(pair.key)?.id,
        pair.value,
        reason: pair.key,
      );
      final reply = OfflineAssistantService.reply(
        rawText: pair.key,
        normalized: pair.key,
        target: 'packet-tracer',
      );
      expect(reply.intent, 'troubleshoot', reason: pair.key);
      expect(reply.readOnlyDiagnostics, isTrue, reason: pair.key);
      expect(reply.repairedPlan, isNull, reason: pair.key);
    }
    for (final text in [
      'Build a lab where the interface is up and the FCS counter keeps going up',
      'What is FCS when the interface is up and the FCS counter keeps going up?',
      'The port is up and its old CRC count is high',
      'The PC got an IP from DHCP but I do not know the settings',
      'Create a sample where the PC got an IP from DHCP but the gateway is wrong',
    ]) {
      expect(WiredFailureKnowledge.find(text), isNull, reason: text);
    }
  });

  test('TCP symptom facts can arrive in a different order without guessing', () {
    expect(
      WiredFailureKnowledge.find(
        'Another client gets a timeout; the first reports connection refused on the same TCP port.',
      )?.id,
      'wired-case-tcp-refused-versus-timeout',
    );
    for (final prompt in [
      'TCP connection refused on one client',
      'Another client reaches a TCP timeout',
      'What is the difference between TCP connection refused and timeout on another client?',
    ]) {
      expect(WiredFailureKnowledge.find(prompt), isNull, reason: prompt);
    }
  });

  test(
    'multiple symptoms keep their checks separate without proposing changes',
    () {
      const prompt =
          'Only VLAN ٢٠٤ fails across the trunk, and one resolver returns NXDOMAIN and another SERVFAIL.';
      final answer = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: prompt,
        target: 'packet-tracer',
      );
      expect(WiredFailureKnowledge.find(prompt), isNull);
      expect(answer.intent, 'troubleshoot');
      expect(answer.repairedPlan, isNull);
      expect(answer.flowState, isNull);
      expect(answer.text, contains('show interfaces trunk'));
      expect(answer.text, contains('dig @<resolver-ip>'));
      expect(answer.text, contains('Do not assume a shared cause'));
      expect(answer.text, isNot(contains('switchport trunk allowed vlan add')));
      expect(answer.text, isNot(contains('Worked example')));
    },
  );

  test('multiple Arabic symptoms get separate read-only checks', () {
    const prompt =
        'VLAN ۲۰۴ لا يعبر وصلة ترنك، ومحلل DNS يعطي NXDOMAIN والآخر يعطي SERVFAIL.';
    final caseList = WiredFailureKnowledge.matchSymptoms(prompt);
    expect(
      caseList.map((c) => c.id),
      contains('wired-case-dns-different-response-codes'),
    );
    final answer = WiredFailureKnowledge.triage(prompt, arabic: true);
    expect(answer, contains('محلل'));
  });

  test('uses Arabic and Persian VLAN numerals without confusing long IDs', () {
    for (final id in ['٢٠٤', '۲۰۴', '204']) {
      expect(
        WiredFailureKnowledge.find('Only VLAN $id fails across the trunk')?.id,
        'wired-case-trunk-one-vlan',
      );
    }
    expect(
      WiredFailureKnowledge.find('Only VLAN ٢٠٤٣٥ fails across the trunk'),
      isNull,
    );
  });

  for (final (suffix, en, ar, proof, discriminator) in trials) {
    final id = 'wired-case-$suffix';
    test(
      '$suffix has a single bilingual corpus entry, discoverable by symptom',
      () {
        final records = UnifiedKnowledgeIndex.staticDocs
            .where((d) => d.docId == 'offline_kb:$id')
            .toList();
        expect(records, hasLength(1));
        expect(records.single.source, startsWith('https://'));
        for (final text in [en, ar]) {
          expect(WiredFailureKnowledge.find(text)?.id, id);
          final hits = UnifiedKnowledgeIndex.search(text, limit: 4);
          expect(hits.map((h) => h.docId), contains('offline_kb:$id'));
        }
      },
    );
    test(
      '$suffix reaches keyless chat, separating observed facts from example',
      () {
        for (final (text, arabic) in [(en, false), (ar, true)]) {
          final a = OfflineAssistantService.reply(
            rawText: text,
            normalized: text,
            target: 'packet-tracer',
          );
          expect(a.intent, 'troubleshoot', reason: a.text);
          expect(a.repairedPlan, isNull);
          expect(a.flowState, isNull);
          expect(a.text, contains(proof));
          expect(a.text, contains(discriminator));
          expect(
            a.text,
            contains(
              arabic
                  ? 'ليس نتيجة فحص شبكتك'
                  : 'not a finding about your network',
            ),
          );
          expect(
            a.text,
            contains(
              arabic ? 'بعد تأكيد السبب' : 'only after confirming the cause',
            ),
          );
        }
      },
    );
  }

  test(
    'keeps generic questions, explicit work, multi-issue reports and CLI evidence out',
    () {
      for (final q in [
        'What is a static route?',
        'Explain DHCP',
        'My PC cannot ping',
        'Can you edit the project where OSPF chooses higher cost intra area over external',
        'Please configure a setup where voice is marked ef but the priority queue is empty',
        'IPv6 small packets work but large packets stall over the tunnel and DHCPv6 lease but no default route',
        'What is DHCPv6?',
        'what is the difference when wrong gateway or wrong mask',
        "Build a lab where DHCP works locally but not on the remote VLAN",
        'أضف شبكة بحيث يعمل DHCP محليا لكن لا يعمل في الفيلان البعيدة',
        'one vlan fails across the trunk and static route works one way only',
        '```\nshow interfaces trunk\none vlan not crossing the trunk\n```',
      ]) {
        expect(WiredFailureKnowledge.find(q), isNull, reason: q);
      }
      expect(
        WiredFailureKnowledge.find("Only VLAN 204 doesn't cross the trunk")?.id,
        'wired-case-trunk-one-vlan',
      );
      expect(WiredFailureKnowledge.cases, hasLength(39));
    },
  );

  test('static route guidance disclaims an imported-file edit', () {
    final body = WiredFailureKnowledge.find(
      trials.firstWhere((c) => c.$1 == 'static-return-path').$2,
    )!.answer(arabic: false);
    expect(
      body,
      contains('does not apply static route changes to an imported .pkt'),
    );
    expect(body, isNot(contains('configuration was changed')));
  });
}
