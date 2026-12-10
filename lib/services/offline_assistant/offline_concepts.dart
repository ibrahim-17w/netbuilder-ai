part of 'package:net_builder/services/offline_assistant_service.dart';

// Concept detection, the concept answers and their follow-up map, the catalog
// id map, and the grounded lab section shared with plan answers.

final RegExp _modelNumber = RegExp(
  r'\b(4331|4321|2911|2901|1941|2960|2950|3560|829)\b',
);

final RegExp _cidrPrefix = RegExp(r'\b(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})\b');

final Map<String, RegExp> _routingWords = {
  for (final p in const ['ospf', 'eigrp', 'bgp', 'static'])
    p: RegExp('\\b$p\\b'),
};

String _describeChange(String t) {
  final bits = <String>[];
  final model = _modelNumber.firstMatch(t);
  if (model != null && t.contains('router')) {
    bits.add('use the ${model.group(1)} model for the routers');
  } else if (model != null && t.contains('switch')) {
    bits.add('use the ${model.group(1)} model for the switches');
  } else if (model != null) {
    bits.add('use model ${model.group(1)}');
  }
  final cidr = _cidrPrefix.firstMatch(t);
  if (cidr != null) bits.add('move the LANs onto ${cidr.group(1)}');
  if (t.contains('vlan')) {
    bits.add('create the VLAN on the switches and put its ports in it');
  }
  for (final p in const ['ospf', 'eigrp', 'bgp', 'static']) {
    if (_routingWords[p]!.hasMatch(t)) {
      bits.add('use $p for routing');
      break;
    }
  }
  if (bits.isEmpty) {
    bits.add('apply the change you described to the current plan');
  }
  return 'Got it - I would ${bits.join(', and ')}.';
}

/// A plan-composed "Your lab:" section for [topic], or null. Null when
/// there is no plan, the topic is not one the composer can ground, or the
/// plan cannot support the topic - in all three the generic answer stands
/// alone, which is exactly the fail-closed contract.
String? _groundedSection(String? topic, NetworkIntent? plan, String target) {
  if (topic == null || plan == null) return null;
  if (!PlanConfigComposer.topics.contains(topic)) return null;
  return PlanConfigComposer.compose(plan: plan, topic: topic, target: target);
}

final RegExp _ipv4Address = RegExp(r'\d{1,3}(?:\.\d{1,3}){3}');

final RegExp _stpWord = RegExp(r'\bstp\b');

final RegExp _loopWord = RegExp(r'\bloops?\b');

final RegExp _ipv6Prefix = RegExp(r'[0-9a-f:]{3,}\s*/\s*\d{1,3}');

final Map<String, RegExp> _conceptWords = {
  for (final w in const [
    'ospf',
    'eigrp',
    'bgp',
    'static',
    'vs',
    'difference',
    'which',
    'trunk',
    'dhcp',
    'dns',
    'vlan',
    'vlans',
    'router',
    'routers',
    'nat',
    'acl',
    'acls',
    'nd',
    'dr',
  ])
    w: RegExp('\\b$w\\b'),
};

/// Tappable follow-ups for a concept answer, keyed by the concept key
/// [_concept] returns. Every chip is a sample from [_topicCatalog] - the
/// questions documented as ones the offline path REALLY answers - for a
/// topic adjacent to the concept just explained, so a tap is never a dead
/// end. A test walks this whole map and asserts each chip routes to a
/// real answer, the same guarantee the advice chips carry.
const Map<String, List<String>> _conceptFollowUps = {
  'routing': ['how do I verify OSPF neighbors', 'static route syntax'],
  'trunk': [
    'what is the difference between a trunk and an access port',
    'how do VLANs work',
  ],
  'dhcp': ['how does DHCP work', 'how do I point the PCs at a DNS server'],
  'dns': ['how do I point the PCs at a DNS server', 'how does DHCP work'],
  'vlan': ['how do VLANs work', 'what is router-on-a-stick'],
  'two_routers': ['how do I verify OSPF neighbors', 'static route syntax'],
  'internet': ['how do I configure PAT overload', 'what is an ACL'],
  'acl': ['what is an ACL', 'how do I enable port security on a switch'],
  'subnet': [
    'how many hosts does a /28 subnet support',
    'what is the wildcard mask for /27',
  ],
  'stp': ['how does spanning tree work', 'how does EtherChannel work'],
  'etherchannel': ['how does EtherChannel work', 'how does spanning tree work'],
  'mtu': ['request timed out when pinging across routers'],
  'tcp': ['request timed out when pinging across routers'],
  'wireless': ['how to secure wifi with WPA2'],
  'ipv6': ['how does IPv6 addressing work'],
  'ospf_internals': ['how do I verify OSPF neighbors'],
  'eigrp': ['how does EIGRP work'],
  'bgp': ['how does BGP work'],
  'default_route': ['static route syntax'],
};

/// [_conceptFollowUps] as data, for tests: the guarantee under test is
/// that every chip routes to a real answer, which only a walk over the
/// whole map can prove.
Map<String, List<String>> get conceptFollowUpsView => _conceptFollowUps;

String? _concept(String rawText) {
  // Full names and fault phrasings are canonicalized to the short forms
  // this chain matches on ("border gateway protocol" reaches the bgp
  // explainer, "network address translation" the NAT one). The knowledge
  // table applies the same canonicalization to its own input, so a
  // paraphrase that has no concept hook still reaches its corpus entry.
  final t = CasualEnglish.canonical(rawText);
  // A device COUNT means a build request, not a concept question. A model
  // number inside a how-to ("...a 2960 switch") is not a count, so a
  // question still gets its answer. (The battery test caught the old
  // behaviour: "how do I configure a trunk port on a 2960 switch" fell
  // through to the vague reply because of the 2960.)
  final howtoShaped =
      t.startsWith('how ') ||
      t.startsWith('what ') ||
      t.startsWith('where ') ||
      t.startsWith('which ') ||
      t.startsWith('why ') ||
      t.endsWith('?');
  if (!howtoShaped && _deviceCount.hasMatch(t)) return null;
  // A recommendation request ("what is your recommendations?", "what
  // would you do?") is answered by [AdvisorService] BEFORE this reader is
  // consulted, so the old 'enterprise' shortcut that turned every
  // "recommend" into one canned blueprint is gone: the advisor's answer
  // is grounded in the request and the plan instead of always naming a
  // two-site company network.
  bool has(String w) => _conceptWords[w]!.hasMatch(t);
  if ((has('ospf') || has('eigrp') || has('bgp')) &&
      (has('static') ||
          has('vs') ||
          has('difference') ||
          has('which') ||
          t.contains('better') ||
          t.contains(' or '))) {
    return 'routing';
  }
  if (has('trunk') || t.contains('access port')) return 'trunk';
  if (has('dhcp') &&
      // DHCPv6 is its own topic (RA flags, M/O bits), so a dhcpv6
      // question - even a mixed "dhcpv6 vs dhcp" one, or phrased as
      // "dhcp for ipv6" - falls through to the knowledge table instead
      // of getting the DHCPv4 answer.
      !t.contains('dhcpv6') &&
      !t.contains('ipv6') &&
      !t.contains('snoop') &&
      !t.contains('relay') &&
      !t.contains('helper')) {
    return 'dhcp';
  }
  if (has('dns') && !t.contains('reverse') && !t.contains('ptr')) {
    return 'dns';
  }
  // "can pc from vlan 10 ping pc vlan 20": two VLANs are two subnets, so the
  // answer is routing between them - not how to create a VLAN.
  if ((has('vlan') || has('vlans')) &&
      RegExp(r'vlan\s*\d+').allMatches(t).length >= 2 &&
      RegExp(
        r'\b(?:ping|talk|reach|communicat\w*|across|between)\b',
      ).hasMatch(t)) {
    return 'inter_vlan';
  }
  // "and vlans?" gets the VLAN answer, but a message that is really
  // about DHCP relay or snooping on a VLAN belongs to that topic's
  // answer (the knowledge table below owns them).
  if ((has('vlan') || has('vlans')) &&
      !t.contains('relay') &&
      !t.contains('helper') &&
      !t.contains('snoop')) {
    return 'vlan';
  }
  // A cable question that names a router ("which cable connects a router
  // to a switch") is the cabling answer, not the two-router lesson.
  if (!t.contains('cable') &&
      !RegExp(r'\b(?:ssh|telnet|refused)\b').hasMatch(t) &&
      !has('ospf') &&
      !has('bgp') &&
      !has('eigrp') &&
      (t.contains('connect') || t.contains('link') || t.contains('between')) &&
      (has('router') || has('routers'))) {
    return 'two_routers';
  }
  if (has('nat') || t.contains('internet')) return 'internet';
  // "acls", plural, is the same entry: the exact-word test used to miss it,
  // and "how do acls work" then had no route at all.
  if (has('acl') || has('acls') || t.contains('access list')) return 'acl';
  // A subnet question carrying a real address/prefix is computed by the
  // offline knowledge table (network, broadcast, usable hosts); the
  // generic explainer only answers the "what is a subnet mask" style
  // question.
  if ((t.contains('subnet') || t.contains('mask')) &&
      !t.contains('/') &&
      !_ipv4Address.hasMatch(t)) {
    return 'subnet';
  }
  // The wider expert set: routing, switching, services, transport,
  // security, wireless and IPv6.
  // Whole-word 'stp' only: 'rstp' is rapid spanning tree - a different
  // mode with its own commands - and the old substring test swallowed it
  // into the classic STP answer.
  if (_stpWord.hasMatch(t) || t.contains('spanning') || _loopWord.hasMatch(t)) {
    return 'stp';
  }
  if (t.contains('etherchannel') ||
      t.contains('port-channel') ||
      // Whole-word 'lag' only: 'flag' and 'flags' are ordinary words in
      // troubleshooting questions and must not become EtherChannel.
      RegExp(r'\blag\b').hasMatch(t)) {
    return 'etherchannel';
  }
  if (t.contains('mtu') || t.contains('mss') || t.contains('fragment')) {
    return 'mtu';
  }
  if (t.contains('retransmit') ||
      t.contains('tcp') ||
      t.contains('window') ||
      t.contains('handshake')) {
    return 'tcp';
  }
  // Whole-word 'pat' only: 'path' ("bgp path selection") contains the
  // letters p-a-t and used to be answered as NAT.
  if (t.contains('nat') || RegExp(r'\bpat\b').hasMatch(t)) return 'internet';
  if (t.contains('qos') || t.contains('priority queue') || t.contains('dscp')) {
    return 'qos';
  }
  if (t.contains('roam') ||
      t.contains('channel') ||
      t.contains('802.11') ||
      t.contains('rssi')) {
    return 'wireless';
  }
  // A concrete IPv6 address/prefix is computed by the knowledge table;
  // the generic explainer answers the concept question. An ask that is
  // really about DHCP on IPv6 ("set up dhcp for ipv6") falls through to
  // the DHCPv6 corpus entry - the address plan, not the concept.
  if ((t.contains('ipv6') || t.contains('slaac') || has('nd')) &&
      !has('dhcp') &&
      !_ipv6Prefix.hasMatch(t)) {
    return 'ipv6';
  }
  if (t.contains('ospf area') || has('dr') || t.contains('lsa')) {
    return 'ospf_internals';
  }
  if (t.contains('eigrp')) return 'eigrp';
  if (t.contains('bgp')) return 'bgp';
  if (t.contains('default route') || t.contains('gateway of last')) {
    return 'default_route';
  }
  return null;
}

String _conceptAnswer(String key) {
  switch (key) {
    case 'routing':
      return 'Static routes are fine for one router or a single path - simple '
          'and predictable. OSPF is better once you have two or more routers: '
          'it learns the paths, converges around a failed link, and you stop '
          'hand-writing every network. For a graded lab with 2+ routers I '
          'would pick OSPF (single area 0).';
    case 'trunk':
      return 'An access port belongs to a single VLAN and faces an end device '
          '(PC, printer). A trunk carries several VLANs at once and faces '
          'another switch or a router. So: access ports for the PCs, a trunk '
          'between the switches.';
    case 'dhcp':
      return 'If DHCP is not handing out addresses, check three things: the '
          'pool network/mask matches the interface, the pool default gateway '
          'is the router LAN IP, and for a remote LAN you need "ip '
          'helper-address <server>" on that router interface.';
    case 'dns':
      return 'Point every client at the DNS server IP (set it on the DHCP pool '
          'or statically on the PC), then add A records on the server for the '
          'names you want to resolve.';
    case 'vlan':
      return 'Create the VLAN on the switch, put the user ports in it as access '
          'ports, and trunk the uplink so the VLAN reaches the rest of the '
          'network. Hosts in different VLANs need a router or an L3 switch to '
          'talk to each other.';
    case 'inter_vlan':
      return 'Two VLANs are separate broadcast domains and separate subnets, '
          'so they only talk through a router or a layer-3 switch. Give each '
          'VLAN its own gateway (a router sub-interface with `encapsulation '
          'dot1q <id>`, or an SVI `interface vlan <id>` with `ip routing`), '
          'make sure each PC uses the gateway of its own VLAN, and allow the '
          'traffic in any ACL. Access ports on one switch never route between '
          'them; verify with `show ip route` and a ping from each side.';
    case 'two_routers':
      return 'Connect two routers either with a serial link (s0/0/0 on both '
          'ends, clock rate on the DCE side) or with an Ethernet /30 transit '
          'link. Give each LAN its own subnet, then either add static routes '
          'or run OSPF.';
    case 'internet':
      return 'For internet access put a Cloud-PT or a firewall at the edge '
          'and give the router a default route toward it. The NAT itself '
          'is PAT overload on the WAN interface:\n'
          '1. Name the two sides: `ip nat inside` on the LAN interface, '
          '`ip nat outside` on the WAN one.\n'
          '2. Define the inside addresses that may go out: `access-list '
          '100 permit ip 192.168.1.0 0.0.0.255 any`.\n'
          '3. Tie them together: `ip nat inside source list 100 interface '
          'g0/1 overload`.\n'
          'One inside server that must stay reachable from the outside '
          'gets a static mapping instead: `ip nat inside source static '
          'tcp 192.168.1.10 80 interface g0/1 80`.\n'
          'Verify with `show ip nat translations` and `show ip nat '
          'statistics` - translations piling up on the outside interface '
          'means it is working.';
    case 'acl':
      return 'Standard ACLs filter by source only - place them near the '
          'destination. Extended ACLs filter by source, destination, protocol '
          'and port - place them near the source. Remember the implicit "deny '
          'any" at the end.';
    case 'subnet':
      return 'Give each LAN its own subnet with the router holding the first '
          'usable address (.1) as the gateway. A /24 gives 254 hosts; a /30 is '
          'the usual choice for a point-to-point link between two routers.';
    case 'stp':
      return 'Spanning tree breaks Layer-2 loops by blocking redundant '
          'ports. One root bridge is elected (lowest bridge ID), then every '
          'other switch keeps one root port and each segment one designated '
          'port. Check with `show spanning-tree` and find the blocked port by '
          'walking the topology towards the root.';
    case 'etherchannel':
      return 'EtherChannel bundles up to 8 same-speed links into one logical '
          'link. Match the settings on both ends (mode, allowed VLANs, speed) '
          'or the bundle stays down: `channel-group 1 mode active` with LACP '
          'on both sides, then verify with `show etherchannel summary` (flag '
          'SU = in use).';
    case 'mtu':
      return 'TCP MSS is the payload size that fits the path MTU minus the '
          'IP+TCP headers. A tunnel adds overhead, so set the inside MSS with '
          '`ip tcp adjust-mss 1360` on the tunnel interface when MTU 1500 '
          'breaks. Symptoms of an MSS/MTU problem: small pings work, large '
          'pings and logins hang.';
    case 'tcp':
      return 'A TCP session is SYN, SYN-ACK, ACK. Retransmissions mean an '
          'unacknowledged segment was resent (loss, congestion or a broken '
          'return path); duplicate ACKs hint at one dropped segment, while a '
          'zero-window says the receiver is full. Check RTT and window '
          'scaling before blaming the application.';
    case 'qos':
      return 'Classify first, then queue: mark at the edge (DSCP EF for '
          'voice, AF41 for video), trust DSCP on the uplinks, and give the '
          'latency-sensitive classes a priority queue while everything else '
          'shares a weighted queue. Policing drops, shaping delays - choose '
          'per direction.';
    case 'wireless':
      return 'Roaming is the client\'s decision: it moves when the new AP is '
          'better by about 10-15 dBm. Make sure the same SSID and security '
          'exist on every AP, keep 2.4 GHz on channels 1/6/11 and use 5 GHz '
          'for throughput. Sticky clients usually mean the coverage overlap is '
          'too small.';
    case 'ipv6':
      return 'IPv6 has no broadcast and no NAT. A router advertises prefixes '
          'with RA, and hosts can self-configure with SLAAC; if you want a '
          'managed DHCPv6 address, set the RA flags M/O. Verify with `show '
          'ipv6 interface brief` and `show ipv6 route`.';
    case 'ospf_internals':
      return 'In a broadcast segment OSPF elects a DR and BDR to cut the '
          'number of adjacencies; everyone else stays in 2-WAY with them. Set '
          'the router-id and interface priorities deliberately. `show ip ospf '
          'neighbor` shows the state, `show ip ospf database` the LSAs.';
    case 'eigrp':
      return 'EIGRP picks routes by composite metric (bandwidth and delay '
          'by default) and keeps a feasible successor for instant '
          'failover. Configuring it (classic mode - the AS number must '
          'match on every router):\n'
          '1. `router eigrp 100`.\n'
          '2. `network 10.1.0.0 0.0.0.255` - the wildcard mask, not the '
          'subnet mask.\n'
          '3. `passive-interface g0/0` on interfaces with no EIGRP '
          'neighbour (or `passive-interface default`, then `no '
          'passive-interface s0/0/0` for the WAN link).\n'
          'Verify with `show ip eigrp neighbors` and `show ip route '
          'eigrp` - the neighbour must be up before any route appears.';
    case 'bgp':
      return 'BGP chooses by weight, then local preference, then AS-path '
          'length, then origin, then MED. Basic eBGP between two '
          'routers:\n'
          '1. `router bgp 65001` - your AS number.\n'
          '2. `neighbor 10.0.0.2 remote-as 65002` - the peer address and '
          'its AS; the two routers must be able to ping each other '
          'first.\n'
          '3. `network 192.168.1.0 mask 255.255.255.0` - only prefixes '
          'already in the routing table get advertised.\n'
          'Verify with `show ip bgp summary`: State/PfxRcd should show a '
          'prefix count, not Idle or Active. Packet Tracer supports this '
          'basic eBGP session.';
    case 'default_route':
      return 'A default route (0.0.0.0/0) is the gateway of last resort. '
          'Static: `ip route 0.0.0.0 0.0.0.0 <next-hop>`. In OSPF inject it '
          'with `default-information originate`; in EIGRP or BGP redistribute '
          'it. Nothing more specific may exist, or that wins instead.';
    default:
      return 'Tell me the platform and the symptom and I\'ll pin it '
          'down. Useful shape for any networking problem: (1) what changed '
          'last, (2) what is the exact symptom and scope (one host, one '
          'VLAN, one direction?), (3) work up the stack - link, addressing, '
          'routing, then service - and check each with one command before '
          'moving on.';
  }
}

// --- answers ------------------------------------------------------------

/// True when [text] names a kind of device a lab is made of.
final RegExp _deviceKind = RegExp(
  r'\b(?:routers?|switches?|pcs?|servers?|firewalls?|access\s+points?)\b',
);

/// The catalog entry behind each concept-layer key that has one.
const Map<String, String> _conceptCatalogIds = {
  'internet': 'nat',
  'ospf_internals': 'ospf',
  'wireless': 'wifi',
  'stp': 'stp',
  'etherchannel': 'lacp',
  'qos': 'qos',
  'tcp': 'tcp',
  'mtu': 'mtu',
  'eigrp': 'eigrp',
  'bgp': 'bgp',
  'vlan': 'vlan-plan',
  'dhcp': 'dhcp',
  'dns': 'dns',
  'routing': 'ospf',
  'ipv6': 'ipv6-transition',
};
