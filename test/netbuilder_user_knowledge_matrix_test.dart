// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:net_builder/services/network_study.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  final profile = Platform.environment['NETBUILDER_KNOWLEDGE_PROFILE'];
  test(
    'local knowledge latency profile',
    () {
      final questions = _cases
          .trim()
          .split('\n')
          .map((row) => row.split('~')[1])
          .toList();
      String resolve(String q) => switch (profile) {
        'baseline-selector' =>
          (NetworkStudy.exactEntry(q) ?? NetworkStudy.find(q))?.id ?? '',
        'current-selector' =>
          (NetworkStudy.exactEntry(q) ??
                      NetworkStudy.specificOperationalQuestion(q) ??
                      NetworkStudy.find(q))
                  ?.id ??
              '',
        _ => OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
        ).text,
      };
      final clock = Stopwatch()..start();
      var observed = resolve(questions.first).length;
      final coldUs = clock.elapsedMicroseconds;
      for (final q in questions) {
        observed += resolve(q).length;
      }
      final warm = <int>[];
      for (var i = 0; i < 5; i++) {
        for (final q in questions) {
          clock.reset();
          observed += resolve(q).length;
          warm.add(clock.elapsedMicroseconds);
        }
      }
      warm.sort();
      expect(observed, greaterThan(0));
      print(
        'NETBUILDER_KNOWLEDGE_PROFILE ${jsonEncode({'mode': profile, 'firstQueryUs': coldUs, 'warmSamples': warm.length, 'warmMedianUs': warm[warm.length ~/ 2], 'warmP95Us': warm[(warm.length * 0.95).ceil() - 1]})}',
      );
    },
    skip: !const {
      'baseline-selector',
      'current-selector',
      'offline-reply',
    }.contains(profile),
  );

  test(
    'operational answers do not intercept build, config or ambiguous questions',
    () {
      for (final q in [
        'Can you build a Packet Tracer lab and simulate offline ping?',
        'Configure OSPF passive-interface on GigabitEthernet0/1.',
        'Create a project with static IPs, same IP tests, DNS and the default gateway.',
        'What does NXDOMAIN vs NODATA mean, and why is the OSPF uplink passive?',
      ]) {
        expect(NetworkStudy.specificOperationalQuestion(q), isNull, reason: q);
      }
    },
  );

  test(
    '100 realistic English and Arabic questions through the keyless assistant',
    () {
      final failures = <String>[];
      final gapIds = <int>{};
      final cases = _cases.trim().split('\n');
      expect(cases, hasLength(100));
      expect(cases.map((row) => row.split('~')[1]).toSet(), hasLength(100));
      for (var i = 0; i < cases.length; i++) {
        final fields = cases[i].split('~');
        final reply = OfflineAssistantService.reply(
          rawText: fields[1],
          normalized: CasualEnglish.normalize(fields[1]),
          target: 'packet-tracer',
        );
        final text = reply.text.toLowerCase();
        final normalized = text
            .replaceAll(RegExp(r'[\u064b-\u065f\u0640]'), '')
            .replaceAll(RegExp(r'[أإآ]'), 'ا');
        final missing = fields[2]
            .split(';')
            .where(
              (group) => !group
                  .split('|')
                  .any(
                    (part) =>
                        text.contains(part.toLowerCase()) ||
                        normalized.contains(
                          part.toLowerCase().replaceAll(RegExp(r'[أإآ]'), 'ا'),
                        ),
                  ),
            )
            .toList();
        if (missing.isNotEmpty ||
            ['offtopic', 'unknown', 'plan', 'build'].contains(reply.intent)) {
          final head = reply.text.replaceAll(RegExp(r'\s+'), ' ');
          final finding =
              '${i + 1} ${fields[0]} ${reply.intent}: ${fields[1]} [${missing.join(';')}]';
          failures.add(finding);
          gapIds.add(i + 1);
          print(
            'CASE_GAP ${jsonEncode([i + 1, fields[0], fields[1], reply.intent, missing, head.length > 460 ? head.substring(0, 460) : head])}',
          );
        }
      }
      print(
        'OFFLINE_USER_CASES ${cases.length - failures.length}/${cases.length} relevance/evidence checks passed',
      );
      expect(gapIds, _knownGaps, reason: failures.join('; '));
    },
  );
}

// These prompts are deliberately kept in the run and counted as gaps.
// The assertion fails on any new gap or unexpected pass so the published
// baseline cannot silently drift in either direction.
const _knownGaps = <int>{};

const _cases = r'''
Ports/VLANs~My VLAN 20 PCs reach their own gateway but not VLAN 30. What do I check first?~routing|inter-vlan;trunk|subinterface|gateway
Ports/VLANs~Why do two PCs on different switches fail to ping even when both ports say VLAN 10?~trunk|uplink;vlan
Ports/VLANs~What does a native VLAN mismatch actually mean?~native;untagged|different
Ports/VLANs~Can my access port be in more than one data VLAN?~access;single|one
Ports/VLANs~What is the difference between an access port and a trunk port?~access;trunk;one|single
Ports/VLANs~Why can a switch port say up while its VLAN traffic is blocked?~stp|spanning|vlan;block|forward|allow
Ports/VLANs~Why is one EtherChannel port suspended?~lacp|etherchannel;match|compatib|config
Ports/VLANs~Is an EtherChannel with four 1 gigabit links 4 Gbps for one file transfer?~hash|flow;single|one
Ports/VLANs~ليش VLAN 20 ما بتمر مع إنو الترنك شغّال؟~vlan;trunk|ترنك|وصلة|وسم
Ports/VLANs~شو الفرق بين access port و trunk port؟~access;trunk
DHCP and address planning~My computer suddenly shows 169.254.50.4. Is that an address my DHCP server gave us?~169.254;link-local|apipa|dhcp
DHCP and address planning~I gave a server 192.168.1.50 manually. Can I leave that address inside the DHCP pool?~exclu|reserv;dhcp
DHCP and address planning~Will 30 computers and a router fit into 192.168.50.0/27?~30;/26|does not|not fit
DHCP and address planning~Why can't a normal computer use the last IP in a /24 subnet?~broadcast;/24
DHCP and address planning~How do I test DHCP relay across VLANs in Packet Tracer without assuming it's working?~relay|helper;pool|discover|offer
DHCP and address planning~What should an ip helper-address point to?~dhcp;server
DHCP and address planning~What does a static address splits one DHCP range mean for a Packet Tracer Server-PT pool?~contiguous|consecutive;exclu|static
DHCP and address planning~Why are two machines getting the same address when one has a manual static IP?~static|reservation;duplicate|conflict|excluded
DHCP and address planning~ليش الحاسوب أخذ IP بيبدأ بـ 169.254؟~169.254;dhcp|رابط|محلي
DHCP and address planning~إذا عندي أكتر من VLAN، بحط ip helper-address على أي واجهة؟~helper|مرحل|dhcp;واجهة|vlan
DNS~I can ping the IP but the website's name never resolves. Where do I look?~dns;resolver|nslookup|lookup
DNS~What is the difference between NXDOMAIN and NODATA?~nxdomain;nodata;name
DNS~Why might an address record I just created remain missing on one resolver?~cache|ttl;negative|resolver
DNS~I requested IXFR. Why did my DNS server send the full zone?~ixfr;delta|journal|full
DNS~What does it mean if the SRV points to a CNAME?~srv;cname;target|alias
DNS~Does a DNS CNAME make my web browser send a new hostname to the server?~cname|alias;host
DNS~DNS works with 8.8.8.8 but not my internal host names. Why?~dns;internal|split|private
DNS~What does unknown DNS RR type 65532 mean? Can my app assume it’s free?~offline;free
DNS~شو الفرق بين NXDOMAIN و NODATA؟~nxdomain;nodata
DNS~ليش الـ ping شغّال بالـ IP بس اسم السيرفر ما بيفتح؟~dns|اسم|النطاق
Routing~Why do I see OSPF stuck in EXSTART?~ospf;mtu
Routing~Should I configure OSPF passive-interface on the uplink between two routers?~passive;neighbor|adjacency
Routing~I have a /24 and /26 route for the same destination. Which one is used?~/26;longest|specific
Routing~If the router can ping outbound but clients cannot, what does that prove?~source|router;return|gateway|nat|routing
Routing~Does a default route override a more specific network route?~specific|longest;default
Routing~Can a route exist in the routing table but be unavailable in the forwarding table?~rib|routing;fib|forwarding
Routing~What is the difference between an OSPF router ID and its interface IP?~router id;interface|unique
Routing~BGP restarted. Why are stale routes still showing?~stale;forward
Routing~ليش جيرة OSPF بتعلق بـ EXSTART؟~ospf;mtu
Routing~شو يعني administrative distance إذا المسار موجود من OSPF و static؟~distance|إدارية;ospf|مسار
IPv6~My IPv6 host has a link local address but not a global address. Does that mean IPv6 is fully working?~link-local|fe80;global|slaac|prefix
IPv6~Can DHCPv6 give my device the default IPv6 gateway?~dhcpv6;router advertisement|ra
IPv6~What does it mean when the fe80 next hop repeats on two links?~fe80|link-local;interface|scope
IPv6~Do I need to allow ICMPv6 Packet Too Big if small packets are working?~too big;mtu
IPv6~What should I check if I have IPv6 traffic before DAD finishes?~optimistic;duplicate|unique|dad
IPv6~How can my laptop learn a specific IPv6 route from RIO if the router lifetime is zero?~route information|rio;default
IPv6~How are IPv6 SLAAC and DHCPv6 different?~slaac;dhcpv6
IPv6~Why doesn't the IPv6 MTU in my RA match the path MTU?~link;downstream|path
IPv6~من وين بياخد الجهاز بوابة IPv6 إذا DHCPv6 شغّال؟~dhcpv6;ra|الموج|إعلان
IPv6~عنوان fe80 يعني الجهاز معه إنترنت IPv6 ولا بس على الوصلة؟~fe80|محلي;وصلة|محلي|link
Wi-Fi~What is a BSSID and how is it different from my Wi-Fi network name?~bssid;ssid
Wi-Fi~Why does my phone cling to the far access point even if I stand right next to another one?~roam|sticky;client|access point
Wi-Fi~What are the non-overlapping channels for 2.4 GHz Wi-Fi?~1;6;11
Wi-Fi~Should I use a wider Wi-Fi channel just because I can?~channel;overlap|interference|contention
Wi-Fi~Why does SNR matter if my signal bar already looks full?~snr;noise
Wi-Fi~Can access points use the same SSID without being on the same channel?~ssid;channel
Wi-Fi~Will Wi-Fi use both bands for every old phone when I give them the same SSID?~band|dual;client|compatible
Wi-Fi~Can I prove my problem is interference from signal strength alone?~noise|interference;snr|retry|strength
Wi-Fi~ليش الموبايل بيضل ماسك بأبعد access point؟~roam|انتقال|عميل|نقطة
Wi-Fi~هل قناة 80 MHz أحسن من 20 MHz بكل الحالات؟~80|قناة;تداخل|عرض|mhz
Layer 1 and LACP~Why do two Gigabit ports connect at 100 megabit instead of 1 gigabit?~speed|100;pair|duplex|cable|negotiation
Layer 1 and LACP~Can a damaged receive strand make fiber fail only in one direction?~fiber|optical;rx|receive|direction
Layer 1 and LACP~Is the cable to a router from another router a crossover in a Cisco Packet Tracer Ethernet lab?~cross;router
Layer 1 and LACP~In my lab, which end clocks the serial cable?~dce;dte;clock
Layer 1 and LACP~What should I check when PPP LCP up but IPCP down on the lab router?~lcp;ipcp;ipv4
Layer 1 and LACP~Does a lowercase up/up guarantee that there's no frame loss?~up;error|loss|crc
Layer 1 and LACP~Why are CRC errors rising on only the receiving switch?~crc;receive|link|physical
Layer 1 and LACP~One LACP link went down but the bundle is still up. What does that tell me?~lacp|bundle|active member;member|bandwidth|capacity
Layer 1 and LACP~ليش ويندوز بيقول الكابل شابك بسرعة 100 مش 1000؟~100;سرعة|تفاوض|سلك|زوج
Layer 1 and LACP~أي طرف يضبط توقيت كابل تسلسلي ضمن المختبر؟~dce;dte
Ping/Packet Tracer~Why did I get a silent hop followed by replies on traceroute?~hop;silent|reply|replies|icmp
Ping/Packet Tracer~Can my ping to the gateway prove two PCs in different networks can talk?~gateway;remote|different|end-to-end|not
Ping/Packet Tracer~Why does a switch show up in LLDP but not in traceroute?~arp|neighbor
Ping/Packet Tracer~Can a NetBuilder offline ping result prove Packet Tracer sent packets?~offline|saved;not|does not|no actual
Ping/Packet Tracer~Why does an LLDP switch missing in traceroute not prove a broken path?~lldp;layer|rout|switch
Ping/Packet Tracer~Can an ACL block ping while the web page still works?~icmp;tcp|http|acl
Ping/Packet Tracer~What if Wireshark capture does not show FCS?~fcs;driver|capture|interface
Ping/Packet Tracer~Is it still a network outage if ping works by IP and DNS works but the server refuses TCP 443?~443|tcp;refus|service|listen
Ping/Packet Tracer~إذا الـ ping على البوابة ناجح، معناتا الجهاز بيوصل لأي شبكة تانية؟~بوابة|gateway;مسار|شبكة|طرف
Ping/Packet Tracer~ليش أول ping بيفشل بباكيت تريسر وبعدها كله بيرد؟~arp|جار
Resiliency and monitoring~What does NTP stratum mean, and does a small value guarantee the clock is accurate?~stratum;accuracy|distance|source
Resiliency and monitoring~Why does ntpq reach 377 octal appear but my server is not selected?~377;octal|eight
Resiliency and monitoring~Can a ping stay green even if TCP is very slow due to loss?~ping|icmp;tcp|loss|throughput
Resiliency and monitoring~What is the difference between SNMP polling and a trap?~poll;trap;push|unsolicited|notify
Resiliency and monitoring~My VRRP gateway forwards traffic but won't reply to a ping to its virtual IP. Is failover broken?~vrrp;accept|owner
Resiliency and monitoring~Can resetting switch counters hide the start of an outage?~counter;delta|time|baseline
Resiliency and monitoring~Does taking up a spare port make failed link redundancy safe?~redundan|failover;path|capacity
Resiliency and monitoring~If an NTP server's ping is fine, why is the client still not syncing?~ntp;123|offset|udp|reach
Resiliency and monitoring~شو يعني فرق SNMP polling و trap؟~poll;trap
Resiliency and monitoring~ما معنى 377 في ntpq إذا الخادم مش مختار؟~377;ثماني
Transport and services~Why does TCP show zero-window probes if the link is not congested?~zero;receiver|receiv|window
Transport and services~Why can UDP DNS start using TCP for a large answer?~dns;tcp;trunc|tc|large
Transport and services~What's the difference between TCP window size and MTU?~tcp;mtu;bytes|packet|flow
Transport and services~What is a DHCPv4 server doing when it sends an ACK?~ack;lease|config|address
Transport and services~Who initiates FTP passive mode's data connection?~client;passive|data
Transport and services~What does a TCP retransmission tell me? Does it always mean one Ethernet cable is bad?~retransmi;loss|timeout|ack
Transport and services~Why do we get big-packet stalls only inside a VPN while small ping replies work?~mtu|fragment;packet|mss
Transport and services~Is the DNS server address the same thing as the default gateway?~dns;gateway;name|route
Transport and services~شو الفرق بين DNS و default gateway للجهاز؟~dns;بوابة|gateway
Transport and services~ليش UDP أسرع بس ما بضمن التسليم مثل TCP؟~udp;tcp;تسليم|موثوق|ضمان
''';
