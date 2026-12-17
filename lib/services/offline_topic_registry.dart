/// One topic the offline assistant must keep answering as itself.
///
/// The offline answer path is a chain of matchers (concepts, advisor,
/// playbooks, corpus, troubleshooting flows). Adding an entry for one topic
/// can silently steal another topic's question - a cable question answered by
/// the router-vs-switch entry, a reload answered by the PoE playbook. This
/// registry is the contract: one row per topic, with the question a user
/// actually types and the answer it must produce.
class OfflineTopic {
  final String id;

  /// A short grouping for docs and for reading a failure: routing, switching,
  /// services, commands, faults, design.
  final String area;

  /// The probe question. It should read like a person, not like the matcher.
  final String question;

  /// The intent the reply must carry.
  final String expectedIntent;

  /// A phrase the correct answer must contain. It is deliberately a fact of
  /// the right answer, not a sentence template, so wording can improve
  /// without breaking the contract.
  final String mustMention;

  const OfflineTopic({
    required this.id,
    required this.area,
    required this.question,
    required this.expectedIntent,
    required this.mustMention,
  });
}

/// The owned topics, in the order the routing test exercises them.
class OfflineTopicRegistry {
  const OfflineTopicRegistry._();

  static const List<OfflineTopic> topics = [
    // Routing
    OfflineTopic(
      id: 'ospf-basics',
      area: 'routing',
      question: 'what is ospf',
      expectedIntent: 'howto',
      mustMention: 'OSPF',
    ),
    OfflineTopic(
      id: 'ospf-area',
      area: 'routing',
      question: 'area 0',
      expectedIntent: 'howto',
      mustMention: 'backbone',
    ),
    OfflineTopic(
      id: 'ospf-exstart',
      area: 'routing',
      question: 'ospf neighbor stuck in exstart',
      expectedIntent: 'howto',
      mustMention: 'MTU',
    ),
    OfflineTopic(
      id: 'eigrp-basics',
      area: 'routing',
      question: 'what is eigrp',
      expectedIntent: 'howto',
      mustMention: 'EIGRP',
    ),
    OfflineTopic(
      id: 'bgp-basics',
      area: 'routing',
      question: 'what is bgp',
      expectedIntent: 'howto',
      mustMention: 'BGP',
    ),
    // Switching
    OfflineTopic(
      id: 'vlan-basics',
      area: 'switching',
      question: 'what is vlan',
      expectedIntent: 'howto',
      mustMention: 'VLAN',
    ),
    OfflineTopic(
      id: 'trunk-basics',
      area: 'switching',
      question: 'what is a trunk port',
      expectedIntent: 'howto',
      mustMention: 'trunk',
    ),
    OfflineTopic(
      id: 'stp-basics',
      area: 'switching',
      question: 'what is spanning tree',
      expectedIntent: 'howto',
      mustMention: 'Spanning tree',
    ),
    OfflineTopic(
      id: 'inter-vlan-ping',
      area: 'switching',
      question: 'can pc from vlan 10 ping pc vlan 20',
      expectedIntent: 'howto',
      mustMention: 'router or a layer-3 switch',
    ),
    // Services
    OfflineTopic(
      id: 'dhcp-fault',
      area: 'services',
      question: 'dhcp not working',
      expectedIntent: 'troubleshoot',
      mustMention: 'DHCP server',
    ),
    OfflineTopic(
      id: 'dns-fault',
      area: 'services',
      question: 'dns not resolving',
      expectedIntent: 'howto',
      mustMention: 'DNS',
    ),
    OfflineTopic(
      id: 'aaa-basics',
      area: 'services',
      question: 'what is aaa',
      expectedIntent: 'howto',
      mustMention: 'AAA',
    ),
    OfflineTopic(
      id: 'firewall-basics',
      area: 'services',
      question: 'what is a firewall',
      expectedIntent: 'howto',
      mustMention: 'firewall',
    ),
    // Addressing and math
    OfflineTopic(
      id: 'wildcard-mask',
      area: 'addressing',
      question: 'what is a wildcard mask',
      expectedIntent: 'howto',
      mustMention: 'wildcard',
    ),
    OfflineTopic(
      id: 'gateway-basics',
      area: 'addressing',
      question: 'what is a default gateway',
      expectedIntent: 'howto',
      mustMention: 'gateway',
    ),
    OfflineTopic(
      id: 'gateway-fault',
      area: 'addressing',
      question: 'gateway not pingable',
      expectedIntent: 'howto',
      mustMention: 'gateway',
    ),
    OfflineTopic(
      id: 'hosts-in-slash-30',
      area: 'addressing',
      question: 'how many hosts does a /30 support',
      expectedIntent: 'howto',
      mustMention: '2 usable',
    ),
    OfflineTopic(
      id: 'subnet-facts',
      area: 'addressing',
      question: 'what is ip 192.168.1.1/24',
      expectedIntent: 'howto',
      mustMention: '192.168.1.0/24',
    ),
    OfflineTopic(
      id: 'osi-basics',
      area: 'addressing',
      question: 'what is the osi model in easy words',
      expectedIntent: 'howto',
      mustMention: 'Physical',
    ),
    OfflineTopic(
      id: 'printer-wifi',
      area: 'addressing',
      question: 'my printer wont connect to wifi',
      expectedIntent: 'howto',
      mustMention: 'SSID',
    ),
    // Commands
    OfflineTopic(
      id: 'ipconfig-command',
      area: 'commands',
      question: 'ipconfig',
      expectedIntent: 'howto',
      mustMention: 'ipconfig',
    ),
    OfflineTopic(
      id: 'ipconfig-typo',
      area: 'commands',
      question: 'ip confg',
      expectedIntent: 'howto',
      mustMention: 'ipconfig',
    ),
    OfflineTopic(
      id: 'nslookup-command',
      area: 'commands',
      question: 'nslookup google.com',
      expectedIntent: 'howto',
      mustMention: 'nslookup',
    ),
    OfflineTopic(
      id: 'running-config-command',
      area: 'commands',
      question: 'display current-configuration',
      expectedIntent: 'howto',
      mustMention: 'running-config',
    ),
    OfflineTopic(
      id: 'ping-command',
      area: 'commands',
      question: 'ping 8.8.8.8',
      expectedIntent: 'howto',
      mustMention: 'ICMP',
    ),
    // Faults
    OfflineTopic(
      id: 'ping-fault',
      area: 'faults',
      question: 'ping no answer',
      expectedIntent: 'troubleshoot',
      mustMention: 'show ip interface brief',
    ),
    OfflineTopic(
      id: 'port-down',
      area: 'faults',
      question: 'switch port down',
      expectedIntent: 'troubleshoot',
      mustMention: 'show ip interface brief',
    ),
    OfflineTopic(
      id: 'reload',
      area: 'faults',
      question: 'router keeps rebooting',
      expectedIntent: 'howto',
      mustMention: 'reloads or restarts',
    ),
    OfflineTopic(
      id: 'serial-clocking',
      area: 'faults',
      question: 'serial link down clock rate',
      expectedIntent: 'howto',
      mustMention: 'clock rate',
    ),
    OfflineTopic(
      id: 'bgp-dampening-suppressed',
      area: 'faults',
      question: 'bgp route suppressed by dampening after repeated peer resets',
      expectedIntent: 'howto',
      mustMention: 'show ip bgp dampening flap-statistics',
    ),
    OfflineTopic(
      id: 'etherchannel-protocol-mismatch',
      area: 'faults',
      question: 'etherchannel pagp on one side lacp on the other not bundling',
      expectedIntent: 'howto',
      mustMention: 'show pagp neighbor',
    ),
    OfflineTopic(
      id: 'ip-sla-track-not-triggering',
      area: 'faults',
      question: 'ip sla track not triggering failover when the wan dies',
      expectedIntent: 'howto',
      mustMention: 'show track',
    ),
    OfflineTopic(
      id: 'serial-keepalive-failure',
      area: 'faults',
      question: 'serial keepalive failures line protocol down every 30 seconds',
      expectedIntent: 'howto',
      mustMention: 'show controllers serial',
    ),
    OfflineTopic(
      id: 'storm-control-drops',
      area: 'faults',
      question: 'storm control drops traffic on the switch port',
      expectedIntent: 'howto',
      mustMention: 'show storm-control',
    ),
    OfflineTopic(
      id: 'pvlan-promiscuous-misconfig',
      area: 'faults',
      question:
          'private vlan promiscuous port misconfigured isolated hosts cannot reach gateway',
      expectedIntent: 'howto',
      mustMention: 'switchport private-vlan mapping',
    ),
    OfflineTopic(
      id: 'bgp-private-as-still-advertised',
      area: 'faults',
      question:
          'bgp routes rejected because private as still in the advertised as path',
      expectedIntent: 'howto',
      mustMention: 'show ip bgp neighbors <peer> advertised-routes',
    ),
    OfflineTopic(
      id: 'pppoe-discovery-failure',
      area: 'faults',
      question: 'pppoe session discovery timeout waiting for pado response',
      expectedIntent: 'howto',
      mustMention: 'show pppoe session',
    ),
    OfflineTopic(
      id: 'ospf-authentication-mismatch',
      area: 'faults',
      question:
          'ospf neighbor stuck in init authentication mismatch bad password',
      expectedIntent: 'howto',
      mustMention: 'show ip ospf interface <intf> | include Authentication',
    ),
    OfflineTopic(
      id: 'stp-bpdu-filter-enabled',
      area: 'faults',
      question:
          'spanning tree port forwards immediately because bpdu filter is enabled on the uplink',
      expectedIntent: 'howto',
      mustMention: 'show spanning-tree interface <intf> detail',
    ),
    OfflineTopic(
      id: 'dot1x-guest-vlan-fallback-loop',
      area: 'faults',
      question:
          '802.1x guest vlan fallback loop after mab authentication fails',
      expectedIntent: 'howto',
      mustMention: 'show authentication sessions interface <intf> details',
    ),
    OfflineTopic(
      id: 'ra-guard-drops-legitimate-ra',
      area: 'faults',
      question:
          'ipv6 hosts lose their default route after ra guard drops legitimate router advertisements',
      expectedIntent: 'howto',
      mustMention:
          'show running-config interface <intf> | include raguard|dhcp guard',
    ),
    // Design and comparison
    OfflineTopic(
      id: 'cable-choice',
      area: 'design',
      question: 'what cable between router and switch',
      expectedIntent: 'howto',
      mustMention: 'Crossover',
    ),
    OfflineTopic(
      id: 'wifi-basics',
      area: 'design',
      question: 'how does wifi work',
      expectedIntent: 'howto',
      mustMention: 'Wi-Fi',
    ),
    OfflineTopic(
      id: 'poe-basics',
      area: 'design',
      question: 'what is poe',
      expectedIntent: 'howto',
      mustMention: 'PoE',
    ),
    OfflineTopic(
      id: 'ipv6-basics',
      area: 'design',
      question: 'ipv6 basics',
      expectedIntent: 'howto',
      mustMention: 'IPv6',
    ),
    OfflineTopic(
      id: 'hub-switch-router',
      area: 'design',
      question: 'what the diff between hub switch router',
      expectedIntent: 'howto',
      mustMention: 'hub',
    ),
  ];

  /// The topics in one area, for a focused run.
  static List<OfflineTopic> inArea(String area) => [
    for (final topic in topics)
      if (topic.area == area) topic,
  ];
}
