import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/assistant_pipeline.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/config_auditor_service.dart';
import 'package:net_builder/services/diagnosis_case.dart';
import 'package:net_builder/services/dialogue_followup.dart';
import 'package:net_builder/services/labs/break_fix_scenarios.dart';
import 'package:net_builder/services/labs/dynamic_break_fix_generator.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/scope_gate.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/services/unified_cli_analyzer.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

const List<String> _bannedCoverageWalls = [
  'offline material',
  'not in my',
  'not covered',
  'no saved knowledge',
  'cannot determine',
  'outside what',
  'could not answer',
  "i don't know",
  'خارج ما لدي',
  'لا أعرف',
];

bool _hasArabicScript(String s) => RegExp(r'[\u0600-\u06FF]').hasMatch(s);

String? _findBannedPhrase(String text) {
  final lower = text.toLowerCase();
  for (final phrase in _bannedCoverageWalls) {
    if (lower.contains(phrase.toLowerCase())) return phrase;
  }
  return null;
}

class _EvalOutcome {
  final String category;
  final String label;
  final bool passed;
  final String reason;

  const _EvalOutcome({
    required this.category,
    required this.label,
    required this.passed,
    this.reason = '',
  });
}

void main() {
  test('200-prompt Golden EN + AR + Multi-Vendor Understanding Benchmark', () async {
    final outcomes = <_EvalOutcome>[];
    final coverageWallHits = <String>[];

    void recordAsk({
      required String category,
      required String prompt,
      required List<RegExp> anyExpected,
      bool requireArabic = false,
      List<ChatMessage> history = const [],
      DiagnosisCase? diagnosisCase,
    }) {
      final isValidFollowUp =
          history.isNotEmpty && DialogueFollowup.isFollowUp(prompt);
      final inScope = isValidFollowUp
          ? !ScopeGate.isOffTopic(prompt)
          : ScopeGate.isNetworking(prompt);
      final reply = OfflineAssistantService.reply(
        rawText: prompt,
        normalized: CasualEnglish.normalize(prompt),
        target: 'packet-tracer',
        history: history,
        diagnosisCase: diagnosisCase,
      );
      final banned = _findBannedPhrase(reply.text);
      if (banned != null) {
        coverageWallHits.add('$category | "$prompt" -> "$banned"');
      }
      final hasExpected = anyExpected.isEmpty
          ? true
          : anyExpected.any((re) => re.hasMatch(reply.text));
      final arOk = !requireArabic || _hasArabicScript(reply.text);
      final lenOk = reply.text.trim().length >= 30;
      final scopeOk = inScope;
      final passed = scopeOk && banned == null && hasExpected && arOk && lenOk;

      final reasons = <String>[
        if (!scopeOk) 'out_of_scope',
        if (banned != null) 'banned="$banned"',
        if (!arOk) 'missing_arabic',
        if (!lenOk) 'too_short(${reply.text.trim().length})',
        if (!hasExpected)
          'missing_expected(${anyExpected.map((e) => e.pattern).join(' | ')})',
      ];
      outcomes.add(
        _EvalOutcome(
          category: category,
          label: prompt,
          passed: passed,
          reason: reasons.join(', '),
        ),
      );
    }

    // =========================================================================
    // Category 1: English Concepts & Comparisons (15)
    // =========================================================================
    const c1 = '1. EN Concepts & Comparisons';
    final cat1 = <(String, List<RegExp>)>[
      (
        'What is the difference between a VLAN and a subnet?',
        [
          RegExp(r'vlan|layer\s*2', caseSensitive: false),
          RegExp(r'subnet|broadcast', caseSensitive: false),
        ],
      ),
      (
        'OSPF vs EIGRP which should I choose?',
        [
          RegExp(r'ospf', caseSensitive: false),
          RegExp(r'eigrp', caseSensitive: false),
        ],
      ),
      (
        'Compare TCP vs UDP',
        [
          RegExp(r'\btcp\b', caseSensitive: false),
          RegExp(r'\budp\b', caseSensitive: false),
        ],
      ),
      (
        'What is NAT vs PAT?',
        [RegExp(r'\bnat\b|port|overload|translate', caseSensitive: false)],
      ),
      (
        'RSTP vs STP convergence difference',
        [RegExp(r'rstp|802\.1w|spanning|converg', caseSensitive: false)],
      ),
      (
        'What is an SVI on a Layer 3 switch?',
        [RegExp(r'svi|interface\s+vlan|layer\s*3', caseSensitive: false)],
      ),
      (
        'Explain VXLAN overlay networking',
        [RegExp(r'vxlan|vtep|vni|overlay', caseSensitive: false)],
      ),
      (
        'How does BGP path selection work?',
        [
          RegExp(
            r'\bbgp\b|as[ -]?path|local.pref|weight',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'What is MPLS label switching?',
        [RegExp(r'\bmpls\b|label|l3vpn|ldp', caseSensitive: false)],
      ),
      (
        'Explain the DHCP DORA process',
        [RegExp(r'discover|offer|request|ack|dora|dhcp', caseSensitive: false)],
      ),
      (
        'How does ARP resolve MAC addresses?',
        [RegExp(r'\barp\b|mac|broadcast', caseSensitive: false)],
      ),
      (
        'How does DNS resolution work?',
        [RegExp(r'\bdns\b|record|name|resolver', caseSensitive: false)],
      ),
      (
        'What is QoS DSCP marking?',
        [RegExp(r'qos|dscp|traffic|queue|priorit', caseSensitive: false)],
      ),
      (
        'Explain MTU vs TCP MSS clamping',
        [RegExp(r'\bmtu\b|\bmss\b|fragment', caseSensitive: false)],
      ),
      (
        'IPsec vs WireGuard for site-to-site VPN',
        [RegExp(r'ipsec|wireguard|vpn|tunnel', caseSensitive: false)],
      ),
    ];
    for (final (q, rx) in cat1) {
      recordAsk(category: c1, prompt: q, anyExpected: rx);
    }

    // =========================================================================
    // Category 2: Messy / Typo / Symptom-Driven EN Troubleshooting (15)
    // =========================================================================
    const c2 = '2. Messy EN Troubleshooting';
    final cat2 = <(String, List<RegExp>)>[
      (
        'vln trunking not workng between two switches',
        [RegExp(r'trunk|vlan|native|allowed', caseSensitive: false)],
      ),
      (
        'pc gets 169.254.10.5 no internet',
        [RegExp(r'apipa|169\.254|dhcp', caseSensitive: false)],
      ),
      (
        'video calls freeze when someone downloads a huge file',
        [
          RegExp(
            r'qos|queue|congestion|buffer|traffic|bandwidth',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'ospf stuck in exstart state',
        [RegExp(r'mtu|exstart|ospf', caseSensitive: false)],
      ),
      (
        'can ping ip address but cannot open websites',
        [RegExp(r'\bdns\b|name|resolve', caseSensitive: false)],
      ),
      (
        'inter vlan routing failing on router on a stick',
        [
          RegExp(
            r'subinterface|dot1q|encapsulation|trunk|gateway|vlan',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'switch port amber orange blinking light',
        [RegExp(r'stp|spanning|amber|duplex|port', caseSensitive: false)],
      ),
      (
        'bgp neighbor stuck in active state',
        [RegExp(r'tcp\s*179|bgp|active|reachab|asn', caseSensitive: false)],
      ),
      (
        'high ping jitter and packet loss on wifi',
        [
          RegExp(
            r'wifi|channel|interference|snr|jitter|wireless',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'nat overload not translating inside hosts',
        [
          RegExp(
            r'ip nat inside|outside|acl|overload|nat',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'ssh connection refused on cisco router',
        [
          RegExp(
            r'crypto key|transport input ssh|vty|ssh',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'duplicate ip address detected on lan',
        [RegExp(r'duplicate|arp|conflict|dhcp', caseSensitive: false)],
      ),
      (
        'etherchannel port channel member suspended',
        [
          RegExp(
            r'lacp|etherchannel|port-channel|speed|duplex|trunk',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'port security err-disabled a switch interface',
        [
          RegExp(
            r'err-?disabled|port-security|shutdown|mac',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'dhcp relay ip helper address not forwarding',
        [RegExp(r'helper|relay|dhcp|broadcast|udp', caseSensitive: false)],
      ),
    ];
    for (final (q, rx) in cat2) {
      recordAsk(category: c2, prompt: q, anyExpected: rx);
    }

    // =========================================================================
    // Category 3: Modern NetOps, Security & Tools (15)
    // =========================================================================
    const c3 = '3. Modern NetOps & Tools';
    final cat3 = <(String, List<RegExp>)>[
      (
        'how do I filter TLS handshakes in Wireshark?',
        [RegExp(r'tls|ssl|wireshark|handshake|filter', caseSensitive: false)],
      ),
      (
        'how do I capture traffic on eth0 port 443 with tcpdump?',
        [RegExp(r'tcpdump|eth0|443|capture', caseSensitive: false)],
      ),
      (
        'how do I test throughput and jitter with iperf3?',
        [RegExp(r'iperf|throughput|jitter|bandwidth', caseSensitive: false)],
      ),
      (
        'explain Kubernetes CNI networking and pod CIDRs',
        [RegExp(r'cni|pod|kube|overlay|cidr', caseSensitive: false)],
      ),
      (
        'how does WireGuard key exchange and AllowedIPs work?',
        [RegExp(r'wireguard|allowedips|key|tunnel|udp', caseSensitive: false)],
      ),
      (
        'what is SD-WAN underlay vs overlay?',
        [RegExp(r'sd-?wan|underlay|overlay|tunnel|wan', caseSensitive: false)],
      ),
      (
        'how does NetFlow export flow telemetry?',
        [RegExp(r'netflow|flow|collector|telemetry|udp', caseSensitive: false)],
      ),
      (
        'SNMPv3 authPriv vs SNMPv2c community strings',
        [RegExp(r'snmp|authpriv|community|encrypt', caseSensitive: false)],
      ),
      (
        'what is VRF lite isolation?',
        [RegExp(r'\bvrf\b|routing table|isolat', caseSensitive: false)],
      ),
      (
        'how does BFD speed up routing failover?',
        [RegExp(r'\bbfd\b|detect|failover|timer|ms', caseSensitive: false)],
      ),
      (
        'explain EVPN VXLAN leaf spine fabric',
        [RegExp(r'evpn|vxlan|spine|leaf|bgp', caseSensitive: false)],
      ),
      (
        'how do you mitigate SYN flood DDoS attacks?',
        [RegExp(r'ddos|syn|rate|scrub|mitigat|acl', caseSensitive: false)],
      ),
      (
        'configure static IP in Linux netplan vs iptables NAT',
        [
          RegExp(
            r'netplan|iptables|masquerade|yaml|linux|ip',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'compare CDP vs LLDP neighbor discovery',
        [RegExp(r'cdp|lldp|neighbor|discovery', caseSensitive: false)],
      ),
      (
        'automate Cisco CLI show commands with Netmiko',
        [RegExp(r'netmiko|ssh|automat|python|cli', caseSensitive: false)],
      ),
    ];
    for (final (q, rx) in cat3) {
      recordAsk(category: c3, prompt: q, anyExpected: rx);
    }

    // =========================================================================
    // Category 4: Subnetting & IP Math (15)
    // =========================================================================
    const c4 = '4. Subnetting & IP Math';
    final cat4 = <(String, List<RegExp>)>[
      ('how many usable hosts in /26?', [RegExp(r'\b62\b')]),
      (
        'subnet 192.168.1.0/24 into 4 equal subnets',
        [RegExp(r'/26|255\.255\.255\.192|62|64')],
      ),
      (
        'VLSM subnetting for 50 hosts, 20 hosts, and /30 link',
        [RegExp(r'/26|/27|/30|vlsm')],
      ),
      ('what is the wildcard mask for /27?', [RegExp(r'0\.0\.0\.31')]),
      (
        'what is the broadcast address of 192.168.10.70/26?',
        [RegExp(r'192\.168\.10\.127')],
      ),
      (
        'what is the network address of 10.1.5.200/22?',
        [RegExp(r'10\.1\.4\.0')],
      ),
      (
        'how many usable host IPs in a /30 point-to-point link?',
        [RegExp(r'\b2\b|two|point', caseSensitive: false)],
      ),
      (
        'what prefix is IPv6 link-local addressing?',
        [RegExp(r'fe80::|link-local')],
      ),
      (
        'list the RFC1918 private IPv4 ranges',
        [RegExp(r'10\.0\.0\.0|172\.16\.|192\.168\.')],
      ),
      (
        'summarize 192.168.0.0/24 and 192.168.1.0/24',
        [
          RegExp(
            r'192\.168\.0\.0/23|/23|summary|summariz',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'usable host range for 172.16.4.0/23',
        [RegExp(r'172\.16\.4\.1.*172\.16\.5\.254|510|4\.0')],
      ),
      (
        'what subnet mask supports at least 50 hosts?',
        [RegExp(r'255\.255\.255\.192|/26|62')],
      ),
      ('how many usable hosts in /28?', [RegExp(r'\b14\b')]),
      (
        'why use /32 for a router loopback interface?',
        [RegExp(r'/32|loopback|host|router-id', caseSensitive: false)],
      ),
      ('كم عنوان صالح في /26', [RegExp(r'\b62\b')]),
    ];
    for (final (q, rx) in cat4) {
      recordAsk(
        category: c4,
        prompt: q,
        anyExpected: rx,
        requireArabic: _hasArabicScript(q),
      );
    }

    // =========================================================================
    // Category 5: Native Arabic Concepts & Design (15)
    // =========================================================================
    const c5 = '5. Native Arabic Concepts';
    final cat5 = <(String, List<RegExp>)>[
      (
        'ما هو VLAN ولماذا نستخدمه؟',
        [RegExp(r'vlan|بث|عزل|طبقة|سويتش', caseSensitive: false)],
      ),
      (
        'ما الفرق بين OSPF و EIGRP؟',
        [
          RegExp(r'ospf', caseSensitive: false),
          RegExp(r'eigrp', caseSensitive: false),
        ],
      ),
      (
        'كيف يعمل بروتوكول DHCP؟',
        [RegExp(r'dhcp|عنوان|تلقائي|discover|آي بي', caseSensitive: false)],
      ),
      (
        'ما هو BGP وأين يُستخدم؟',
        [RegExp(r'bgp|أنظمة|توجيه|مزود|إنترنت', caseSensitive: false)],
      ),
      (
        'اشرح NAT و PAT في الشبكات',
        [RegExp(r'nat|pat|ترجمة|عام|خاص', caseSensitive: false)],
      ),
      (
        'ما هي واجهة SVI على سويتش الطبقة الثالثة؟',
        [RegExp(r'svi|interface vlan|طبقة ثالثة|بوابة', caseSensitive: false)],
      ),
      (
        'كيف يمنع STP الحلقات في السويتشات؟',
        [RegExp(r'stp|حلق|شجرة|مسار|spanning', caseSensitive: false)],
      ),
      (
        'ما هي قوائم التحكم ACL وكيف تُطبق؟',
        [RegExp(r'acl|سماح|حظر|تصفية|جدار', caseSensitive: false)],
      ),
      (
        'ما هو VPN IPsec وكيف يؤمّن الربط؟',
        [RegExp(r'vpn|ipsec|نفق|تشفير', caseSensitive: false)],
      ),
      (
        'ما وظيفة DNS في الشبكة؟',
        [RegExp(r'dns|نطاق|أسماء|تحويل', caseSensitive: false)],
      ),
      (
        'قارن بين TCP و UDP',
        [RegExp(r'tcp|udp|موثوق|اتصال', caseSensitive: false)],
      ),
      (
        'كيف نقسم الشبكة Subnetting؟',
        [RegExp(r'subnet|تقسيم|قناع|شبكة', caseSensitive: false)],
      ),
      (
        'ما فائدة EtherChannel و LACP؟',
        [RegExp(r'etherchannel|lacp|دمج|روابط|تجميع', caseSensitive: false)],
      ),
      (
        'ما هو Port Security في سيسكو؟',
        [RegExp(r'port.security|mac|منفذ|حماية', caseSensitive: false)],
      ),
      (
        'ما هي جودة الخدمة QoS ولماذا تهم الصوت؟',
        [RegExp(r'qos|أولوية|صوت|تأخير|زمن', caseSensitive: false)],
      ),
    ];
    for (final (q, rx) in cat5) {
      recordAsk(category: c5, prompt: q, anyExpected: rx, requireArabic: true);
    }

    // =========================================================================
    // Category 6: Dialectal, Transliterated & Mixed Arabic/English (15)
    // =========================================================================
    const c6 = '6. Dialectal & Mixed AR';
    final cat6 = <(String, List<RegExp>)>[
      (
        'شلون اسوي في لان على السويتش؟',
        [RegExp(r'vlan|switchport|منفذ', caseSensitive: false)],
      ),
      (
        'ازاي اضبط سبنت لشبكة مكتب؟',
        [RegExp(r'subnet|قناع|عنوان|تقسيم|شبك', caseSensitive: false)],
      ),
      (
        'الجهاز ياخذ 169.254 وما يشبك بالنت',
        [RegExp(r'169\.254|apipa|dhcp', caseSensitive: false)],
      ),
      (
        'لماذا يظهر مثلث أحمر على الكابل؟',
        [RegExp(r'أحمر|إيقاف|no shutdown|منفذ|كابل', caseSensitive: false)],
      ),
      (
        'لمبة السويتش برتقالية ولا تمرر بيانات',
        [RegExp(r'stp|برتقالي|spanning|انتظار|منفذ', caseSensitive: false)],
      ),
      (
        'بنج عالي وتقطيع في المكالمات الصوتية',
        [RegExp(r'qos|زمن|تأخير|ازدحام|صوت|بث', caseSensitive: false)],
      ),
      (
        'الراوتر ما يأخذ آي بي من DHCP',
        [RegExp(r'dhcp|منفذ|خادم|عنوان|helper', caseSensitive: false)],
      ),
      (
        'بورت سكيورتي قفل المنفذ err-disabled',
        [
          RegExp(
            r'err-?disabled|port-security|shutdown|mac',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'مشكلة في ترنك VLAN بين سويتشين',
        [RegExp(r'trunk|vlan|native|allowed|ترنك', caseSensitive: false)],
      ),
      (
        'او اس بي اف ما يطلع جيران',
        [RegExp(r'ospf|area|جيران|hello|شبكة', caseSensitive: false)],
      ),
      (
        'نات مش شغال على الراوتر والانترنت مقطوع',
        [RegExp(r'nat|inside|outside|ترجمة|acl', caseSensitive: false)],
      ),
      (
        'اقدر ابنج الاي بي بس المواقع ما تفتح',
        [RegExp(r'dns|أسماء|تحويل|خادم', caseSensitive: false)],
      ),
      (
        'كيف اعمل راوتنج بين الفيلانات؟',
        [RegExp(r'vlan|توجيه|subinterface|svi|راوتر', caseSensitive: false)],
      ),
      (
        'كروس اوفر ولا ستريت ثرو بين سويتش وراوتر؟',
        [
          RegExp(
            r'كابل|straight|crossover|مستقيم|متقاطع|mdi',
            caseSensitive: false,
          ),
        ],
      ),
      (
        'كيف افعل SSH بدل Telnet؟',
        [RegExp(r'ssh|crypto|vty|تشفير', caseSensitive: false)],
      ),
    ];
    for (final (q, rx) in cat6) {
      recordAsk(category: c6, prompt: q, anyExpected: rx, requireArabic: true);
    }

    // =========================================================================
    // Category 7: Multi-Vendor CLI Show-Output Diagnosis (15)
    // =========================================================================
    const c7 = '7. CLI Show-Output Diagnosis';
    final cat7 = <(String, String, RegExp)>[
      (
        'Cisco show ip interface brief (admin down)',
        '''R1# show ip interface brief
Interface              IP-Address      OK? Method Status                Protocol
GigabitEthernet0/0     192.168.1.1     YES manual up                    up
GigabitEthernet0/1     10.0.0.1        YES manual administratively down down''',
        RegExp(r'down|no shutdown|administratively', caseSensitive: false),
      ),
      (
        'Cisco show ip ospf neighbor (EXSTART)',
        '''Neighbor ID     Pri   State           Dead Time   Address         Interface
2.2.2.2           1   EXSTART/DR      00:00:34    10.0.0.2        GigabitEthernet0/0''',
        RegExp(r'exstart|mtu', caseSensitive: false),
      ),
      (
        'Cisco show interfaces trunk',
        '''Port        Mode             Encapsulation  Status        Native vlan
Gi0/1       on               802.1q         trunking      99

Port        Vlans allowed on trunk
Gi0/1       1,10''',
        RegExp(r'trunk|native|vlan', caseSensitive: false),
      ),
      (
        'Cisco show vlan brief',
        '''VLAN Name                             Status    Ports
---- -------------------------------- --------- -------------------------------
1    default                          active    Fa0/1, Fa0/2
10   SALES                            active    Fa0/3''',
        RegExp(r'vlan|port|sales|default', caseSensitive: false),
      ),
      (
        'Cisco show ip route (missing default)',
        '''Codes: L - local, C - connected, S - static, O - OSPF
Gateway of last resort is not set
C    192.168.1.0/24 is directly connected, GigabitEthernet0/0''',
        RegExp(r'default|last resort|0\.0\.0\.0', caseSensitive: false),
      ),
      (
        'Cisco show ip nat translations (0 active)',
        '''Pro Inside global      Inside local       Outside local      Outside global
Total active translations: 0''',
        RegExp(r'0 active|nat|inside|outside', caseSensitive: false),
      ),
      (
        'Cisco show ip bgp summary (Active peer)',
        '''BGP router identifier 1.1.1.1, local AS number 65001
Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd
10.0.0.2        4 65002      10      12        1    0    0 00:01:20 Active''',
        RegExp(r'active|bgp|tcp\s*179|not established', caseSensitive: false),
      ),
      (
        'Cisco show etherchannel summary (suspended)',
        '''Group  Port-channel  Protocol    Ports
------+-------------+-----------+-----------------------------------------------
1      Po1(SD)         LACP      Gi0/1(s)   Gi0/2(D)''',
        RegExp(r'suspend|etherchannel|lacp', caseSensitive: false),
      ),
      (
        'Cisco show port-security (err-disabled)',
        '''Port Security              : Enabled
Port Status                : Secure-shutdown
Violation Mode             : Shutdown
Security Violation Count   : 3''',
        RegExp(
          r'err-?disabled|violation|shutdown|port.?security',
          caseSensitive: false,
        ),
      ),
      (
        'Windows ipconfig APIPA',
        '''Ethernet adapter Ethernet0:
   Autoconfiguration IPv4 Address. . : 169.254.22.14
   Subnet Mask . . . . . . . . . . . : 255.255.0.0
   Default Gateway . . . . . . . . . :''',
        RegExp(r'169\.254|apipa|dhcp', caseSensitive: false),
      ),
      (
        'Windows ping 100% loss',
        '''Pinging 8.8.8.8 with 32 bytes of data:
Request timed out.
Request timed out.
Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)''',
        RegExp(r'100%|loss|timeout|timed out', caseSensitive: false),
      ),
      (
        'Windows tracert failing at hop 2',
        '''Tracing route to 10.20.30.40 over a maximum of 30 hops
  1     1 ms     1 ms     1 ms  192.168.1.1
  2     *        *        *     Request timed out.''',
        RegExp(
          r'hop|timed out|route|tracert|192\.168\.1\.1',
          caseSensitive: false,
        ),
      ),
      (
        'MikroTik /ip route print (missing default)',
        '''/ip route print
Flags: X - disabled, A - active, D - dynamic
 #      DST-ADDRESS        GATEWAY         DISTANCE
 0 ADC  192.168.88.0/24    bridge1         0''',
        RegExp(r'mikrotik|0\.0\.0\.0/0|default', caseSensitive: false),
      ),
      (
        'FortiGate routing table missing default',
        '''get router info routing-table all
Codes: K - kernel, C - connected, S - static
C    192.168.10.0/24 is directly connected, port1''',
        RegExp(r'fortigate|0\.0\.0\.0/0|default', caseSensitive: false),
      ),
      (
        'Junos show interfaces terse (down port)',
        '''Interface               Admin Link Proto    Local                 Remote
ge-0/0/0                up    up
ge-0/0/1                up    down''',
        RegExp(r'junos|down|ge-0/0/1', caseSensitive: false),
      ),
    ];
    for (final (label, snippet, rx) in cat7) {
      final report = UnifiedCliAnalyzer.analyze(snippet);
      final text = report?.toText() ?? '';
      final banned = _findBannedPhrase(text);
      if (banned != null) coverageWallHits.add('$c7 | $label -> "$banned"');
      final ok = report != null && banned == null && rx.hasMatch(text);
      outcomes.add(
        _EvalOutcome(
          category: c7,
          label: label,
          passed: ok,
          reason: report == null
              ? 'null_report'
              : (!rx.hasMatch(text)
                    ? 'missing_${rx.pattern} | GOT(${report.vendor}/${report.command}): ${text.replaceAll('\n', ' ').substring(0, text.length > 120 ? 120 : text.length)}'
                    : ''),
        ),
      );
    }

    // =========================================================================
    // Category 8: Multi-Vendor Running-Config Security & Cross-Device Audits (15)
    // =========================================================================
    const c8 = '8. Config Audits & Security';
    void checkAudit(
      String label,
      String raw, {
      ConfigVendor? vendor,
      List<String> expectedFindingIds = const [],
      int? maxFindings,
      bool? shouldLookLikeConfig,
      List<String> mustContainInScript = const [],
      List<String> mustNotContainInScript = const [],
      bool viaAssistantReply = false,
    }) {
      if (shouldLookLikeConfig != null) {
        final got = ConfigAuditorService.looksLikeRunningConfig(raw);
        outcomes.add(
          _EvalOutcome(
            category: c8,
            label: label,
            passed: got == shouldLookLikeConfig,
            reason:
                'looksLikeRunningConfig=$got (expected $shouldLookLikeConfig)',
          ),
        );
        return;
      }

      final report = ConfigAuditorService.audit(raw);
      final md = report.toMarkdown();
      final banned = _findBannedPhrase(md);
      if (banned != null) coverageWallHits.add('$c8 | $label -> "$banned"');

      var passed = banned == null;
      final reasons = <String>[];
      if (vendor != null && report.vendor != vendor) {
        passed = false;
        reasons.add('vendor=${report.vendor}');
      }
      final ids = report.findings.map((f) => f.id).toSet();
      for (final need in expectedFindingIds) {
        if (!ids.any((id) => id == need || id.startsWith(need))) {
          passed = false;
          reasons.add('missing_id=$need(got=$ids)');
        }
      }
      if (maxFindings != null && report.findings.length > maxFindings) {
        passed = false;
        reasons.add('too_many_findings=${report.findings.length}');
      }
      for (final s in mustContainInScript) {
        if (!report.remediationScript.contains(s)) {
          passed = false;
          reasons.add('script_missing=$s');
        }
      }
      for (final s in mustNotContainInScript) {
        if (report.remediationScript.contains(s) || md.contains(s)) {
          passed = false;
          reasons.add('leaked_secret=$s');
        }
      }
      if (viaAssistantReply) {
        final reply = OfflineAssistantService.reply(
          rawText: raw,
          normalized: CasualEnglish.normalize(raw),
          target: 'packet-tracer',
        );
        final rBanned = _findBannedPhrase(reply.text);
        if (rBanned != null) coverageWallHits.add('$c8 | $label -> "$rBanned"');
        if (rBanned != null ||
            !reply.text.contains('Audit') ||
            reply.text.contains('secretpass99')) {
          passed = false;
          reasons.add('assistant_route_failed');
        }
      }

      outcomes.add(
        _EvalOutcome(
          category: c8,
          label: label,
          passed: passed,
          reason: reasons.join(', '),
        ),
      );
    }

    const iosInsecure = '''hostname Edge-SW1
enable password mysecretpass
ip http server
snmp-server community public RO
snmp-server community private RW
interface FastEthernet0/1
 switchport mode access
line vty 0 4
 transport input telnet''';
    checkAudit(
      'Cisco IOS insecure config flags weak secret/telnet/http/snmp/L2',
      iosInsecure,
      vendor: ConfigVendor.ciscoIos,
      expectedFindingIds: [
        'cisco-enable-password',
        'cisco-password-encryption',
        'cisco-http-server',
        'cisco-snmp-community',
        'cisco-vty-telnet',
        'cisco-dhcp-snooping',
      ],
    );
    checkAudit(
      'Cisco IOS secret redaction preserves <STRONG-SECRET> & zero secret leak',
      iosInsecure,
      mustContainInScript: ['<STRONG-SECRET>'],
      mustNotContainInScript: ['mysecretpass'],
    );
    checkAudit(
      'Cisco IOS hardened config scores clean',
      '''hostname Core-SW
service password-encryption
enable secret 5 \$1\$abc\$hash
no ip http server
ip dhcp snooping
ip dhcp snooping vlan 10
interface GigabitEthernet0/1
 description Uplink
 switchport mode access
 switchport access vlan 10
 spanning-tree portfast
 spanning-tree bpduguard enable
 switchport port-security
line vty 0 4
 access-class ADMIN-SSH in
 login local
 transport input ssh''',
      vendor: ConfigVendor.ciscoIos,
      maxFindings: 0,
    );
    checkAudit(
      'Cross-device duplicate IP detection',
      '''hostname R1
interface Gi0/0
 ip address 172.16.1.1 255.255.255.0
!
hostname R2
interface Gi0/0
 ip address 172.16.1.1 255.255.255.0''',
      expectedFindingIds: ['cross-dup-ip-172.16.1.1'],
    );
    checkAudit(
      'Cross-device subnet mask mismatch detection',
      '''hostname R1
interface Gi0/0
 ip address 10.0.0.1 255.255.255.252
!
hostname R2
interface Gi0/0
 ip address 10.0.0.2 255.255.255.0''',
      expectedFindingIds: ['cross-mask-'],
    );
    checkAudit(
      'Cross-device OSPF area mismatch detection',
      '''hostname R1
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
!
hostname R2
router ospf 1
 network 10.0.0.0 0.0.0.3 area 1''',
      expectedFindingIds: ['cross-ospf-area-'],
    );
    checkAudit(
      'Cross-device trunk native VLAN mismatch',
      '''hostname SW1
interface Gi0/1
 switchport mode trunk
 switchport trunk native vlan 10
!
hostname SW2
interface Gi0/1
 switchport mode trunk
 switchport trunk native vlan 99''',
      expectedFindingIds: ['cross-native-vlan'],
    );
    checkAudit(
      'MikroTik insecure service + open input firewall',
      '''/system identity
set name=MT-1
/ip service
set telnet disabled=no port=23
/ip firewall filter
add chain=forward action=accept''',
      vendor: ConfigVendor.mikrotik,
      expectedFindingIds: ['mikrotik-svc-telnet', 'mikrotik-input-drop'],
    );
    checkAudit(
      'MikroTik hardened config',
      '''/system identity
set name=MT-Hardened
/ip service
set telnet disabled=yes
set www disabled=yes
set ftp disabled=yes
set api disabled=yes
/ip firewall filter
add chain=input action=drop''',
      vendor: ConfigVendor.mikrotik,
      maxFindings: 0,
    );
    checkAudit(
      'FortiGate insecure allowaccess + any/any policy',
      '''config system global
 set hostname "FG1"
config system interface
 set allowaccess ping https telnet
config firewall policy
 edit 1
  set srcaddr "all"
  set dstaddr "all"
  set service "ALL"
  set action accept
 next
end''',
      vendor: ConfigVendor.fortigate,
      expectedFindingIds: ['fg-allowaccess', 'fg-any-any-accept'],
    );
    checkAudit(
      'FortiGate hardened config',
      '''config system global
 set hostname "FG-Safe"
config system interface
 set allowaccess https ssh ping
config firewall policy
 edit 1
  set srcaddr "LAN_SUBNET"
  set dstaddr "DNS_SERVERS"
  set service "DNS"
  set action accept
 next
end''',
      vendor: ConfigVendor.fortigate,
      maxFindings: 0,
    );
    checkAudit(
      'Junos insecure telnet + ssh root-login',
      '''set system host-name SRX1
set system services telnet
set system services ssh root-login allow''',
      vendor: ConfigVendor.junos,
      expectedFindingIds: ['junos-plaintext-svc', 'junos-ssh-root'],
    );
    checkAudit(
      'Junos hardened config',
      '''set system host-name SRX-Safe
set system services ssh root-login deny''',
      vendor: ConfigVendor.junos,
      maxFindings: 0,
    );
    checkAudit(
      'looksLikeRunningConfig rejects show outputs',
      '''R1# show ip route
Gateway of last resort is not set
C    192.168.1.0/24 is directly connected, GigabitEthernet0/0''',
      shouldLookLikeConfig: false,
    );
    checkAudit(
      'OfflineAssistantService routes pasted running-config directly',
      '''hostname Core-R1
service password-encryption
enable password secretpass99
interface Gi0/0
 description WAN
 ip address 192.168.1.1 255.255.255.0
line vty 0 4
 transport input telnet''',
      viaAssistantReply: true,
    );

    // =========================================================================
    // Category 9: Multi-Turn Follow-Ups (EN+AR) & Evidence Correlation (15)
    // =========================================================================
    const c9 = '9. Follow-Ups & Correlation';
    final ospfHistory = <ChatMessage>[
      const ChatMessage(role: 'user', text: 'What is OSPF?'),
      const ChatMessage(
        role: 'model',
        text:
            'OSPF is a link-state IGP routing protocol using areas and Dijkstra SPF.',
      ),
    ];
    for (final (q, rx) in [
      (
        'why?',
        [RegExp(r'ospf|area|route|link|cost|shortest', caseSensitive: false)],
      ),
      (
        'show me the commands',
        [
          RegExp(
            r'router ospf|network|area|show ip ospf',
            caseSensitive: false,
          ),
        ],
      ),
      ('shorter', [RegExp(r'ospf|link-state|route', caseSensitive: false)]),
      (
        'give an example',
        [RegExp(r'ospf|router|10\.|area', caseSensitive: false)],
      ),
      (
        'how do I verify it?',
        [RegExp(r'show ip ospf|show ip route|verify', caseSensitive: false)],
      ),
      ('compare with EIGRP', [RegExp(r'ospf|eigrp', caseSensitive: false)]),
    ]) {
      recordAsk(category: c9, prompt: q, anyExpected: rx, history: ospfHistory);
    }

    final arVlanHistory = <ChatMessage>[
      const ChatMessage(role: 'user', text: 'ما هو VLAN؟'),
      const ChatMessage(
        role: 'model',
        text:
            'تقسم VLAN السويتش منطقياً إلى نطاقات بث مستقلة في الطبقة الثانية.',
      ),
    ];
    for (final (q, rx) in [
      ('أوامر', [RegExp(r'vlan|switchport', caseSensitive: false)]),
      ('لماذا', [RegExp(r'vlan|بث|عزل|شبك|أمان', caseSensitive: false)]),
      ('أقصر', [RegExp(r'vlan|عزل|بث|شبك', caseSensitive: false)]),
      ('مثال', [RegExp(r'vlan|10|20|switchport|مثال', caseSensitive: false)]),
      (
        'كيف أتحقق؟',
        [RegExp(r'show vlan|show interfaces|تحقق|vlan', caseSensitive: false)],
      ),
    ]) {
      recordAsk(
        category: c9,
        prompt: q,
        anyExpected: rx,
        requireArabic: true,
        history: arVlanHistory,
      );
    }

    // 4 DiagnosisCase multi-turn evidence correlations
    void checkCorrelation(
      String label,
      List<Set<String>> turns,
      String expectedTitleSubstring,
    ) {
      var dCase = const DiagnosisCase();
      for (var i = 0; i < turns.length; i++) {
        dCase = dCase.add(
          DiagnosisCheck(
            command: 'cmd_$i',
            findings: const ['finding'],
            nextCommands: const [],
            facts: turns[i].toList(),
          ),
        );
      }
      final corr = dCase.correlate();
      final hit = corr.any(
        (c) => c.title.toLowerCase().contains(
          expectedTitleSubstring.toLowerCase(),
        ),
      );
      outcomes.add(
        _EvalOutcome(
          category: c9,
          label: label,
          passed: hit,
          reason: hit ? '' : 'titles=${corr.map((e) => e.title).toList()}',
        ),
      );
    }

    checkCorrelation('Correlate APIPA + missing trunk VLAN', [
      {'apipa_169'},
      {'trunk_missing_vlan'},
    ], 'missing VLAN on trunk');
    checkCorrelation('Correlate APIPA + err-disabled port', [
      {'apipa_169'},
      {'err_disabled'},
    ], 'down or err-disabled');
    checkCorrelation(
      'Correlate ping timeout + missing default route',
      [
        {'ping_timeout'},
        {'no_default_route'},
      ],
      'missing default/return route',
    );
    checkCorrelation('Correlate OSPF EXSTART + MTU mismatch', [
      {'ospf_stuck_exstart'},
      {'mtu_mismatch'},
    ], 'MTU mismatch');

    // =========================================================================
    // Category 10: Scope-Gate Precision (8 Reject + 7 Accept = 15)
    // =========================================================================
    const c10 = '10. Scope-Gate Precision';
    final rejectPrompts = [
      'Give me a chocolate cake recipe',
      'How do I merge two pandas dataframes in Python?',
      'Who won the Champions League final last year?',
      'Teach me guitar fingerpicking chords',
      'What is the recommended dosage of ibuprofen?',
      'Write a short movie review of Inception',
      'How do I file quarterly self-employment taxes?',
      'Write a four-line poem about autumn rain',
    ];
    for (final q in rejectPrompts) {
      final inScope = ScopeGate.isNetworking(q);
      outcomes.add(
        _EvalOutcome(
          category: c10,
          label: 'REJECT: $q',
          passed: !inScope,
          reason: inScope ? 'false_accept' : '',
        ),
      );
    }

    final acceptPrompts = [
      'how do I filter TLS in tcpdump',
      'explain Kubernetes CNI',
      'wireguard vs ipsec',
      'iperf3 jitter test',
      'vxlan evpn fabric',
      'كم عنوان صالح في /26',
      'bgp communities and local preference',
    ];
    for (final q in acceptPrompts) {
      final inScope = ScopeGate.isNetworking(q);
      outcomes.add(
        _EvalOutcome(
          category: c10,
          label: 'ACCEPT: $q',
          passed: inScope,
          reason: inScope ? '' : 'false_decline',
        ),
      );
    }

    // =========================================================================
    // Category 11: Zero-Keyword Semantic Paraphrases & Bilingual CLI/Audit (25)
    // =========================================================================
    const c11 = '11. Semantic & Bilingual CLI';

    void recordOutcome(
      String category,
      String label,
      bool passed,
      String reason,
    ) {
      outcomes.add(
        _EvalOutcome(
          category: category,
          label: label,
          passed: passed,
          reason: passed ? '' : reason,
        ),
      );
    }

    bool cleanOutput(String text, String label) {
      final banned = _findBannedPhrase(text);
      if (banned != null) coverageWallHits.add('$label -> "$banned"');
      return banned == null;
    }

    final semanticDoc = UnifiedKnowledgeHit(
      docId: 'golden-semantic-segmentation',
      kind: 'topic',
      title: 'Segmented broadcast domains',
      body:
          'Devices that must not hear each other belong in separate VLANs '
          'joined by a trunk and an inter-VLAN router or Layer 3 switch.',
      source: 'semantic',
      score: 0.72,
      verified: true,
      named: false,
    );

    Future<void> semanticCase(
      String label,
      String prompt, {
      required bool arabic,
    }) async {
      final decision = await AssistantPipeline.evaluate(
        rawText: prompt,
        target: 'packet-tracer',
        semanticSearch: (_) async => [semanticDoc],
      );
      final reply = decision.offlineReply;
      final text = reply?.text ?? '';
      final promoted = text.contains('Segmented broadcast domains');
      final arOk = !arabic || _hasArabicScript(text);
      final clean = cleanOutput(text, 'c11 $label');
      recordOutcome(
        c11,
        label,
        reply != null && promoted && arOk && clean,
        'promoted=$promoted arabic=$arOk clean=$clean intent=${reply?.intent}',
      );
    }

    const paraphraseEn = [
      'R1 zwibble flurb quorum reading with the analyzer attached',
      'R2 keeps a silent wibble state for the front desk ports',
      'R3 brindle wump reads collide when the interns share a socket',
      'R4 flim transfer stops at the lobby distribution switch',
      'R5 womp packets mingle between the two lab benches',
    ];
    for (final p in paraphraseEn) {
      await semanticCase('EN: $p', p, arabic: false);
    }

    const paraphraseAr = [
      'كيف أفصل شبكة المكتب عن شبكة الضيوف دون أن تتسرب الحزم؟',
      'يمتزج بث الشبكتين على نفس السويتش فكيف أعزلهما؟',
      'ما الطريقة الصحيحة لعزل شبكة المختبر عن شبكة الزوار؟',
      'أريد منع الأجهزة في شبكة التدريب من رؤية شبكة الإنتاج.',
      'كيف أقسم شبكة المكتب إلى نطاقات بث مستقلة؟',
    ];
    for (final p in paraphraseAr) {
      await semanticCase('AR: $p', p, arabic: true);
    }

    void cliCase(String label, String raw, List<RegExp> expected) {
      final reply = OfflineAssistantService.reply(
        rawText: raw,
        normalized: CasualEnglish.normalize(raw),
        target: 'packet-tracer',
      );
      final clean = cleanOutput(reply.text, 'c11 $label');
      final hit = expected.any((re) => re.hasMatch(reply.text));
      recordOutcome(
        c11,
        label,
        reply.intent == 'howto' && hit && clean,
        'intent=${reply.intent} expected=$hit clean=$clean',
      );
    }

    const bgpOutput = '''BGP router identifier 1.1.1.1, local AS number 65001
Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd
203.0.113.2     4 65002       0       0        1    0    0 never    Active
198.51.100.2    4 65003     120     118        4    0    0 01:12:00 12''';
    const natOutput =
        '''Pro Inside global      Inside local       Outside local      Outside global
Total active translations: 0
misses: 14''';
    const etherChannelOutput = '''Number of channel-groups in use: 1
Group  Port-channel  Protocol    Ports
------+-------------+-----------+-----------------------------------------------
1      Po1(SD)         LACP      Gi0/1(I)    Gi0/2(s)''';
    const portSecurityOutput =
        '''Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action
---------------------------------------------------------------------------
  Fa0/1                  1            1                  3         Shutdown
%PORT_SECURITY-2-PSECURE_VIOLATION: Security violation occurred on Fa0/1''';
    const mikrotikOutput = '''[admin@MT-Edge] > /ip route print
Flags: X - disabled, A - active, D - dynamic, C - connect, S - static
 #      DST-ADDRESS        PREF-SRC        GATEWAY            DISTANCE
 0 ADC  192.168.88.0/24    192.168.88.1    ether2                    0''';
    const fortigateOutput = '''FG-Core # get router info routing-table all
S*    0.0.0.0/0 [10/0] via 203.0.113.1, wan1
C     192.168.1.0/24 is directly connected, internal''';
    const junosOutput = '''user@SRX1> show interfaces terse
Interface               Admin Link Proto    Local                 Remote
ge-0/0/0                up    up
ge-0/0/0.0              up    up   inet     10.0.0.1/30
lo0.0                   up    up   inet     10.255.255.1''';

    cliCase('Cisco BGP summary', bgpOutput, [
      RegExp(r'show ip bgp summary|NOT Established|Active'),
    ]);
    cliCase('Cisco NAT table', natOutput, [
      RegExp(r'show ip nat translations|0 active translations'),
    ]);
    cliCase('Cisco EtherChannel', etherChannelOutput, [
      RegExp(r'show etherchannel summary|suspended', caseSensitive: false),
    ]);
    cliCase('Cisco Port-Security', portSecurityOutput, [
      RegExp(r'show port-security|violation', caseSensitive: false),
    ]);
    cliCase('MikroTik route table', mikrotikOutput, [
      RegExp(r'/ip route print|MikroTik'),
    ]);
    cliCase('FortiGate routing table', fortigateOutput, [
      RegExp(r'get router info routing-table|FortiGate'),
    ]);
    cliCase('Junos interfaces terse', junosOutput, [
      RegExp(r'show interfaces terse|Junos'),
    ]);

    final bgpReport = UnifiedCliAnalyzer.analyze(bgpOutput);
    final bgpArabic = bgpReport?.toText(priorChecks: 1, arabic: true) ?? '';
    recordOutcome(
      c11,
      'Arabic-framed Cisco CLI',
      bgpArabic.contains('نتائج تحليل مخرجات الأمر') &&
          bgpArabic.contains('`show ip bgp summary`') &&
          bgpArabic.contains('Active') &&
          cleanOutput(bgpArabic, 'c11 Arabic CLI'),
      'arabicReport=${bgpArabic.length}',
    );

    void auditCase(String label, String config, {String? forbidden}) {
      final report = ConfigAuditorService.audit(config);
      final ar = report.toMarkdown(arabic: true);
      final clean = cleanOutput(ar, 'c11 $label');
      final leak = forbidden != null && ar.contains(forbidden);
      final passed =
          ar.contains('تدقيق أمان وتطابق إعدادات الشبكة') &&
          (forbidden == null || ar.contains('<STRONG-SECRET>')) &&
          report.findings.isNotEmpty &&
          !leak &&
          clean;
      recordOutcome(
        c11,
        label,
        passed,
        'score=${report.score} findings=${report.findings.length} '
        'leak=$leak clean=$clean',
      );
    }

    const ciscoTelnet = '''hostname Golden-R1
enable password GoldenSecret123
ip http server
interface GigabitEthernet0/0
 ip address 10.9.0.1 255.255.255.0
line vty 0 4
 transport input telnet''';
    auditCase(
      'AR audit: Cisco telnet/vty',
      ciscoTelnet,
      forbidden: 'GoldenSecret123',
    );
    auditCase(
      'AR audit: Cisco SNMP communities',
      'hostname Snmp-R1\nsnmp-server community public RO\n'
          'snmp-server community private RW\n',
    );
    auditCase(
      'AR audit: MikroTik services',
      '/system identity\nset name=MT-AR\n/ip service\n'
          'set telnet disabled=no port=23\nset www disabled=no port=80\n',
    );
    auditCase(
      'AR audit: FortiGate access',
      'config system interface\n set allowaccess ping https telnet\n'
          'config firewall policy\n edit 1\n  set srcaddr "all"\n'
          '  set dstaddr "all"\n  set service "ALL"\n  set action accept\n next\nend',
    );
    auditCase(
      'AR audit: Junos services',
      'set system host-name SRX-AR\nset system services telnet\n'
          'set system services ssh root-login allow',
    );

    final arabicConfig = OfflineAssistantService.reply(
      rawText:
          'hostname AR-Core\nservice password-encryption\n'
          'enable password ArabicSecret9\ninterface GigabitEthernet0/0\n'
          ' description وصلة الإنترنت الرئيسية\n'
          ' ip address 192.168.10.1 255.255.255.0\nline vty 0 4\n'
          ' transport input telnet',
      normalized: CasualEnglish.normalize('arabic config audit'),
      target: 'packet-tracer',
    );
    recordOutcome(
      c11,
      'AR chat audit routes to Arabic report',
      arabicConfig.text.contains('تدقيق أمان وتطابق إعدادات الشبكة') &&
          arabicConfig.text.contains('<STRONG-SECRET>') &&
          !arabicConfig.text.contains('ArabicSecret9') &&
          cleanOutput(arabicConfig.text, 'c11 AR chat audit'),
      'intent=${arabicConfig.intent} len=${arabicConfig.text.length}',
    );

    LabDevice goldenDevice({
      required String name,
      required String type,
      required String config,
      List<Map<String, dynamic>> ports = const [],
    }) => LabDevice(
      name: name,
      type: type,
      model: '',
      config: config,
      configObserved: config.trim().isNotEmpty,
      parsed: LabConfig.parse(config),
      vlanIds: const [10, 20],
      dhcpPools: const [],
      ports: ports,
      serviceStates: const {},
    );

    final goldenPkt = LabFileInspection(
      'golden.pkt',
      Uint8List(0),
      LabEvidence(
        decoded: true,
        inventoryComplete: true,
        artifactHash: 'golden-hash',
        devices: [
          goldenDevice(
            name: 'R1',
            type: 'router',
            config:
                'hostname R1\nenable password PktSecret77\n'
                'interface GigabitEthernet0/0\n'
                ' ip address 10.9.0.1 255.255.255.0\n'
                'line vty 0 4\n transport input telnet',
          ),
          goldenDevice(
            name: 'SW1',
            type: 'switch',
            config:
                'hostname SW1\ninterface FastEthernet0/1\n'
                ' switchport mode trunk\n switchport trunk native vlan 10',
          ),
          goldenDevice(
            name: 'SW2',
            type: 'switch',
            config:
                'hostname SW2\ninterface FastEthernet0/1\n'
                ' switchport mode trunk\n switchport trunk native vlan 20',
          ),
          goldenDevice(
            name: 'PC1',
            type: 'pc',
            config: '',
            ports: const [
              {'name': 'Fa0', 'ip': '10.9.0.1', 'mask': '255.255.255.0'},
            ],
          ),
        ],
        links: const [],
      ),
      const {},
    );
    final pktReport = ConfigAuditorService.auditPktInspection(goldenPkt);
    final pktArabic = pktReport.toMarkdown(arabic: true);
    recordOutcome(
      c11,
      'AR .pkt multi-device audit',
      pktReport.findings.any((f) => f.id == 'cross-dup-ip-10.9.0.1') &&
          pktReport.score < 100 &&
          pktArabic.contains('تدقيق أمان وتطابق إعدادات الشبكة') &&
          !pktArabic.contains('PktSecret77') &&
          cleanOutput(pktArabic, 'c11 pkt audit'),
      'score=${pktReport.score} findings=${pktReport.findings.length}',
    );

    // =========================================================================
    // Category 12: Interactive Break-Fix & Dynamic Fault Coverage (25)
    // =========================================================================
    const c12 = '12. Break-Fix & Dynamic Faults';

    for (final s in BreakFixScenarios.all) {
      final broken = s.evaluateTrace(fixed: false);
      final fixed = s.evaluateTrace(fixed: true);
      final correct = s.fixOptions.firstWhere((o) => o.isCorrect);
      final graded = s.gradeFix(correct.cliCommand);
      final arOk =
          s.titleAr.trim().isNotEmpty &&
          s.symptomAr.trim().isNotEmpty &&
          graded.feedbackAr.trim().isNotEmpty;
      recordOutcome(
        c12,
        'Scenario ${s.id}',
        broken.reachable == false &&
            fixed.reachable == true &&
            graded.passed &&
            arOk,
        'broken=${broken.reachable} fixed=${fixed.reachable} '
            'graded=${graded.passed} arabic=$arOk',
      );
    }

    for (final s in BreakFixScenarios.all.take(8)) {
      final wrong = s.fixOptions.firstWhere((o) => !o.isCorrect);
      final byOption = s.gradeFix(wrong.id);
      final byCli = s.gradeFix(wrong.cliCommand);
      recordOutcome(
        c12,
        'Rejects wrong fix ${s.id}',
        !byOption.passed && !byCli.passed,
        'option=${byOption.passed} cli=${byCli.passed}',
      );
    }

    NetworkIntent practicePlan({
      required String name,
      required bool vlans,
      required String routing,
    }) => NetworkIntent(
      projectName: name,
      nodes: vlans
          ? const [
              NetNode(name: 'SW-A', type: 'switch'),
              NetNode(name: 'SW-B', type: 'switch'),
              NetNode(name: 'PC-A', type: 'pc'),
              NetNode(name: 'PC-B', type: 'pc'),
            ]
          : const [
              NetNode(name: 'Core-R1', type: 'router'),
              NetNode(name: 'Edge-R2', type: 'router'),
              NetNode(name: 'Desk-PC1', type: 'pc'),
              NetNode(name: 'Srv-PC2', type: 'pc'),
            ],
      links: vlans
          ? const [
              NetLink(a: 'PC-A', aIf: 'Fa0', b: 'SW-A', bIf: 'Fa0/1'),
              NetLink(a: 'SW-A', aIf: 'Gi0/1', b: 'SW-B', bIf: 'Gi0/1'),
              NetLink(a: 'SW-B', aIf: 'Fa0/1', b: 'PC-B', bIf: 'Fa0'),
            ]
          : const [
              NetLink(a: 'Core-R1', aIf: 'Gi0/1', b: 'Edge-R2', bIf: 'Gi0/0'),
              NetLink(a: 'Core-R1', aIf: 'Gi0/0', b: 'Desk-PC1', bIf: 'Fa0'),
              NetLink(a: 'Edge-R2', aIf: 'Gi0/1', b: 'Srv-PC2', bIf: 'Fa0'),
            ],
      vlans: vlans ? const [10, 20] : const [],
      routing: routing,
      addressing: vlans
          ? const [
              InterfaceAddr(
                node: 'PC-A',
                iface: 'Fa0',
                ipCidr: '10.20.0.10/24',
              ),
              InterfaceAddr(
                node: 'PC-B',
                iface: 'Fa0',
                ipCidr: '10.10.0.10/24',
              ),
            ]
          : const [
              InterfaceAddr(
                node: 'Core-R1',
                iface: 'Gi0/1',
                ipCidr: '10.0.0.1/30',
              ),
              InterfaceAddr(
                node: 'Edge-R2',
                iface: 'Gi0/0',
                ipCidr: '10.0.0.2/30',
              ),
              InterfaceAddr(
                node: 'Desk-PC1',
                iface: 'Fa0',
                ipCidr: '192.168.1.10/24',
              ),
              InterfaceAddr(
                node: 'Srv-PC2',
                iface: 'Fa0',
                ipCidr: '192.168.2.10/24',
              ),
            ],
    );

    final ospfPractice = practicePlan(
      name: 'Golden OSPF Practice',
      vlans: false,
      routing: 'ospf',
    );
    final ospfScenario = DynamicBreakFixGenerator.fromPlan(ospfPractice);
    recordOutcome(
      c12,
      'Dynamic OSPF fault from the plan',
      ospfScenario != null &&
          ospfScenario.evaluateTrace(fixed: false).reachable == false &&
          ospfScenario.evaluateTrace(fixed: true).reachable == true &&
          ospfScenario
              .gradeFix(
                ospfScenario.fixOptions
                    .firstWhere((o) => o.isCorrect)
                    .cliCommand,
              )
              .passed &&
          ospfScenario.titleAr.trim().isNotEmpty,
      'scenario=${ospfScenario?.id}',
    );

    final ospfWalk = TopologyReasoner.explain(
      plan: ospfPractice,
      from: 'Desk-PC1',
      to: 'Srv-PC2',
      target: 'can Desk-PC1 ping Srv-PC2',
    );
    recordOutcome(
      c12,
      'OSPF plan reachability walk',
      ospfWalk.ladder.isNotEmpty &&
          ospfWalk.hopNodes.length >= 2 &&
          ospfWalk.reachable != null,
      'reachable=${ospfWalk.reachable} hops=${ospfWalk.hopNodes}',
    );

    final vlanPractice = practicePlan(
      name: 'Golden VLAN Practice',
      vlans: true,
      routing: 'static',
    );
    final vlanScenario = DynamicBreakFixGenerator.fromPlan(vlanPractice);
    recordOutcome(
      c12,
      'Dynamic VLAN trunk fault from the plan',
      vlanScenario != null &&
          vlanScenario.id == 'bf-dynamic-trunk' &&
          vlanScenario.evaluateTrace(fixed: false).reachable == false &&
          vlanScenario.evaluateTrace(fixed: true).reachable == true &&
          vlanScenario.titleAr.trim().isNotEmpty,
      'scenario=${vlanScenario?.id}',
    );

    final vlanWalk = TopologyReasoner.explain(
      plan: vlanPractice,
      from: 'PC-A',
      to: 'PC-B',
      target: 'can PC-A ping PC-B',
    );
    recordOutcome(
      c12,
      'VLAN plan reachability walk',
      vlanWalk.ladder.isNotEmpty &&
          vlanWalk.hopNodes.length >= 2 &&
          vlanWalk.reachable != null,
      'reachable=${vlanWalk.reachable} hops=${vlanWalk.hopNodes}',
    );

    final uplinkPractice = NetworkIntent(
      projectName: 'Golden Uplink Practice',
      nodes: const [
        NetNode(name: 'Branch-R1', type: 'router'),
        NetNode(name: 'Desk-PC9', type: 'pc'),
      ],
      links: const [
        NetLink(a: 'Branch-R1', aIf: 'Gi0/0', b: 'Desk-PC9', bIf: 'Fa0'),
      ],
      addressing: const [
        InterfaceAddr(
          node: 'Branch-R1',
          iface: 'Gi0/0',
          ipCidr: '10.77.0.1/24',
        ),
        InterfaceAddr(node: 'Desk-PC9', iface: 'Fa0', ipCidr: '10.77.0.10/24'),
      ],
    );
    final uplinkScenario = DynamicBreakFixGenerator.fromPlan(uplinkPractice);
    recordOutcome(
      c12,
      'Dynamic shut-uplink fault from the plan',
      uplinkScenario != null &&
          uplinkScenario.id == 'bf-dynamic-uplink' &&
          uplinkScenario.evaluateTrace(fixed: false).reachable == false &&
          uplinkScenario.evaluateTrace(fixed: true).reachable == true,
      'scenario=${uplinkScenario?.id}',
    );

    // =========================================================================
    // Print Category-by-Category Score Summary
    // =========================================================================
    final byCategory = <String, List<_EvalOutcome>>{};
    for (final o in outcomes) {
      byCategory.putIfAbsent(o.category, () => []).add(o);
    }

    final report = StringBuffer()
      ..writeln('')
      ..writeln('=== NetBuilder 200-Prompt Golden Benchmark ===');
    var totalPassed = 0;
    for (final entry in byCategory.entries) {
      final p = entry.value.where((o) => o.passed).length;
      final t = entry.value.length;
      totalPassed += p;
      final pct = (100 * p / t).toStringAsFixed(1);
      report.writeln('  ${entry.key.padRight(34)} : $p / $t ($pct%)');
      for (final f in entry.value.where((o) => !o.passed)) {
        report.writeln('     MISS [${f.label}] -> ${f.reason}');
      }
    }
    final total = outcomes.length;
    final overallPct = 100.0 * totalPassed / total;
    report.writeln('----------------------------------------------');
    report.writeln(
      '  OVERALL: $totalPassed / $total (${overallPct.toStringAsFixed(1)}%) | '
      'Banned coverage walls: ${coverageWallHits.length}',
    );
    stdout.writeln(report.toString());
    final reportFile = File('build/golden-benchmark.txt');
    reportFile.parent.createSync(recursive: true);
    reportFile.writeAsStringSync(report.toString());

    expect(total, 200);
    expect(
      coverageWallHits,
      isEmpty,
      reason: 'Zero banned coverage-wall strings allowed across all outputs.',
    );
    final c10Outcomes = byCategory[c10]!;
    expect(
      c10Outcomes.where((o) => o.passed).length,
      c10Outcomes.length,
      reason: 'Scope-Gate precision must be 15/15 (100%).',
    );
    expect(
      totalPassed,
      greaterThanOrEqualTo(192),
      reason: 'Golden benchmark must score >= 96% (192/200).',
    );
    // Per-category floor: the overall bar alone would let one category rot
    // while the others carry it. No category may fall below 90% - a drop
    // here names the exact skill that regressed instead of hiding inside
    // a still-passing total.
    for (final entry in byCategory.entries) {
      final passed = entry.value.where((o) => o.passed).length;
      final totalInCategory = entry.value.length;
      expect(
        passed / totalInCategory,
        greaterThanOrEqualTo(0.90),
        reason:
            'Category "${entry.key}" fell below the 90% floor: '
            '$passed/$totalInCategory. See the MISS lines above.',
      );
    }
  });
}
