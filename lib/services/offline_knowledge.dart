import 'net_design_knowledge.dart';
import 'net_design_registry.dart';
import 'casual_english.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'networking_intellect.dart';

/// The offline brain: what this app can answer with NO model and NO API key.
///
/// The keyless chat used to cover only the planner plus a short concept list.
/// This table is the other half: the networking corpus people actually ask
/// about - concepts, configuration steps, verification, and the classic
/// faults - answered deterministically, with real IOS commands.
///
/// Two rules keep it honest:
///
/// * computed answers are really computed. Subnet facts, wildcard masks,
///   route summaries and reverse DNS come out of the same
///   [NetworkTools]/[NetworkMath] services the rest of the app trusts, so
///   the keyless answer and the offline tools can never disagree.
/// * a build request is never swallowed. Anything with device counts or a
///   build/setup ask is left to the planner ([answerFor] returns null).
///
/// Every topic is walked by `test/offline_intelligence_test.dart`, so
/// "answers everything offline" stays a measured claim: one entry in the
/// table plus its battery line.
class OfflineKnowledge {
  const OfflineKnowledge._();

  /// Representative entries from this table for unified FTS5/BM25 search.
  static const List<({String id, String title, String aliases, String body})>
  corpusDocs = [
    (
      id: 'okb-ping-troubleshoot',
      title: 'Ping & Connectivity Troubleshooting Ladder',
      aliases:
          'cannot ping unreachable request timed out destination host unreachable',
      body:
          'Work up the stack: L1 link/VLAN, L2 ARP/cable, L3 IP/mask/default gateway and return routes, L4 ACL filtering, and WAN NAT.',
    ),
    (
      id: 'okb-traceroute',
      title: 'Traceroute & Tracert Path Interpretation',
      aliases: 'traceroute tracert trace route stars hop timeout',
      body:
          'Reads hop-by-hop RTTs to locate where forwarding or return routing breaks; * * * alone can mean control-plane ICMP suppression.',
    ),
    (
      id: 'okb-arp',
      title: 'ARP Resolution & Cache Verification',
      aliases: 'arp show arp clear arp-cache mac mapping',
      body:
          'ARP resolves IPv4 to MAC addresses on a local broadcast domain; failures indicate VLAN mismatch, link down, or duplicate IPs.',
    ),
    (
      id: 'okb-mac-ip-basics',
      title: 'MAC Address vs IP Address Basics',
      aliases: 'mac address hardware address ip address logical address',
      body:
          'A MAC address is a 48-bit Layer 2 hardware identifier local to a broadcast domain; an IP address is a 32-bit Layer 3 logical address routed across subnets.',
    ),
    (
      id: 'okb-routing-choice',
      title: 'Choosing Static, OSPF, EIGRP, or BGP Routing',
      aliases: 'static vs ospf eigrp bgp routing protocol choice',
      body:
          'Use static routes for small stable stubs, OSPF for open multi-router interiors, EIGRP for Cisco-only campuses, and BGP across autonomous systems.',
    ),
  ];

  /// The cabling cheat sheet, in one place.
  ///
  /// Exposed because a question can name two device kinds ("what cable
  /// between router and switch"): the device comparison would otherwise claim
  /// it before the cabling topic is reached, and the answer would be about
  /// routers instead of the cable that was asked for.
  static String cableCheatSheet() =>
      'Cable cheat sheet: **straight-through** between unlike '
      'devices (PC/switch, switch/router). **Crossover** between like '
      'devices (switch-switch, PC-PC, router-router). **Console '
      '(rollover)** from a PC to the console port for out-of-band CLI. '
      'Automatic MDI/MDIX on modern switches hides a wrong choice, but '
      'Packet Tracer will show the link red if you pick badly - use '
      'crossover between switches.';

  /// The answer for a question, or null when this table does not know it.
  static String? answerFor(String text) {
    // Canonicalized before anything reads the text: the triggers below are
    // short forms and fixed phrases ("bgp", "dhcp relay", "red link"), while
    // people type "border gateway protocol" and "my pc never gets an ip".
    // canonical only rewrites onto tokens an entry already matches, and its
    // outputs carry no device count and no build verb, so the two guards
    // keep their exact shape - and an already-short ask ("dhcp for ipv6")
    // is not a key, so it passes through byte for byte and the
    // question-shaped bypass below still reaches the DHCPv6 entry.
    final t = CasualEnglish.canonical(text.trim().toLowerCase());
    if (t.isEmpty) return null;
    // A build request is the planner's job, not a knowledge answer.
    if (_deviceCount.hasMatch(t)) return null;
    // Same for an imperative setup ask ("build a network with a dhcp
    // server"). A how-to question that merely uses the words ("how do I
    // set up dhcp for ipv6") is a knowledge ask and must reach the table.
    final questionShaped =
        t.contains('?') ||
        RegExp(r'^(how|what|why|when|which|where)\b').hasMatch(t) ||
        RegExp(r'\bhow\s+(do|to|can|should|i)\b').hasMatch(t);
    if (!questionShaped && _buildAsk.hasMatch(t)) return null;
    final designAnswer =
        NetDesignRegistry.answer(text) ?? NetDesignKnowledge.answer(text);
    if (designAnswer != null) return designAnswer;
    // The senior layer answers what this table does not: computed route
    // selection and VLSM, technology comparisons, and the deeper corpus.
    // It runs after the two guards above so a build brief still reaches the
    // planner, and its own gates keep advice and purchases out.
    final intellect = NetworkingIntellect.answer(t);
    if (intellect != null) return intellect.text;
    for (final topic in _topics) {
      if (topic.match(t)) {
        final answer = topic.answer(t);
        if (answer != null && answer.trim().isNotEmpty) {
          return answer.trim();
        }
      }
    }
    // Last, the definition of an entry the senior layer steps aside for
    // because the concept layer "owns" it - when the concept layer has no
    // answer of its own. "what is ospf" used to end as a question here.
    return NetworkingIntellect.definition(t)?.text;
  }

  // --- helpers -------------------------------------------------------------

  static bool _w(String t, String word) =>
      RegExp('\\b${RegExp.escape(word)}\\b').hasMatch(t);

  static bool _has(String t, String phrase) => t.contains(phrase);

  static bool _any(String t, List<String> phrases) =>
      phrases.any((p) => t.contains(p));

  static bool _anyw(String t, List<String> words) => words.any((w) => _w(t, w));

  static final RegExp _deviceCount = RegExp(
    r'\b\d{1,3}\s*(?:routers?|switches|switch|pcs?|servers?|laptops?|'
    r'printers?|phones?|firewalls?|tablets?)\b',
  );

  static final RegExp _buildAsk = RegExp(
    r'\b(?:build|set\s+up|setup|create|design|plan|make\s+me)\b',
  );

  static final RegExp _cidr = RegExp(
    r'\b\d{1,3}(?:\.\d{1,3}){3}\s*/\s*\d{1,2}\b',
  );

  static final RegExp _ip = RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}\b');

  static final RegExp _mask = RegExp(
    r'\b(?:255|254|252|248|240|224|192|128|0)(?:\.(?:255|254|252|248|240|224|'
    r'192|128|0)){3}\b',
  );

  static final RegExp _prefixOnly = RegExp(r'/\s*\d{1,2}\b');

  static List<String> _cidrs(String t) =>
      _cidr.allMatches(t).map((m) => m.group(0)!).toList();

  /// An IPv6 address with a prefix (contains colons - the v4 matchers above
  /// cannot produce a false positive here).
  static final RegExp _ipv6Cidr = RegExp(r'[0-9a-fA-F:]{3,45}\s*/\s*\d{1,3}\b');

  /// The first "address/prefix" in the text, tightened to plain form.
  static String? _firstCidr(String t) {
    final m = _cidr.firstMatch(t);
    if (m == null) return null;
    final parts = m.group(0)!.split('/');
    return '${parts[0].trim()}/${parts[1].trim()}';
  }

  static int? _firstPrefix(String t) {
    final m = _prefixOnly.firstMatch(t);
    if (m == null) return null;
    final p = int.tryParse(m.group(0)!.substring(1).trim());
    return p == null || p < 0 || p > 32 ? null : p;
  }

  static String _maskFor(int prefix) => NetworkTools.prefixToMask(prefix);

  // --- topics --------------------------------------------------------------

  /// Narrow topics first: a message that mentions both a switchport mode and
  /// a VLAN should get the switchport answer, and so on.
  static final List<
    ({bool Function(String) match, String? Function(String) answer})
  >
  _topics = [
    // IPv6 address facts - computed on the same deterministic pattern as the
    // IPv4 side: "what is the network of 2001:db8::1/64".
    (
      match: (t) => _ipv6Cidr.hasMatch(t),
      answer: (t) {
        final m = _ipv6Cidr.firstMatch(t);
        if (m == null || !m.group(0)!.contains(':')) return null;
        final facts = NetworkMath.ipv6Facts(m.group(0)!);
        if (facts == null) return null;
        return 'For ${m.group(0)}:\n'
            '- Network: ${facts.$1}\n'
            '- First address: ${facts.$2}\n'
            '- Last address: ${facts.$3}\n'
            '- Addresses: ${facts.$4}';
      },
    ),
    // Computed subnet facts: "broadcast address of 192.168.10.5/26".
    (
      match: (t) =>
          _cidr.hasMatch(t) &&
          _anyw(t, const [
            'broadcast',
            'subnet',
            'mask',
            'network',
            'first',
            'last',
            'usable',
            'hosts',
            'range',
            'gateway',
            'belong',
            'addresses',
          ]) &&
          !_any(t, const ['add ', 'assign', 'configure', 'create']),
      answer: (t) {
        final cidr = _firstCidr(t);
        if (cidr == null) return null;
        final info = NetworkTools.subnet(cidr);
        if (info == null) return null;
        final b = StringBuffer('For $cidr:');
        b.write('\n- Network address: ${info.network}/${info.prefix}');
        b.write(
          '\n- Subnet mask: ${_maskFor(info.prefix)}'
          '${info.prefix >= 31 ? '' : ''}',
        );
        b.write('\n- Broadcast address: ${info.broadcast}');
        if (info.prefix >= 31) {
          b.write(
            '\n- Both addresses are usable on a /${info.prefix} '
            'point-to-point link.',
          );
        } else {
          b.write(
            '\n- First usable: ${info.firstHost}  -  last usable: '
            '${info.lastHost}',
          );
          b.write(
            '\n- Usable hosts: ${info.usableHosts} '
            '(of ${info.totalAddresses} addresses)',
          );
        }
        return b.toString();
      },
    ),
    // "how many hosts does a /28 have" - count only.
    (
      match: (t) =>
          RegExp(r'\bhow\s+many\b').hasMatch(t) &&
          _prefixOnly.hasMatch(t) &&
          _anyw(t, const ['hosts', 'addresses', 'usable', 'ips']),
      answer: (t) {
        final p = _firstPrefix(t);
        if (p == null) return null;
        final total = p >= 31 ? 1 << (32 - p) : 1 << (32 - p);
        final usable = p >= 31 ? total : total - 2;
        return 'A /$p has $total addresses and $usable usable host(s) '
            '(network and broadcast are reserved${p >= 31 ? ' - not on a /$p' : ''}). '
            'Mask: ${_maskFor(p)}.';
      },
    ),
    // "wildcard mask for 255.255.255.224" / "wildcard for /27".
    (
      match: (t) => _has(t, 'wildcard'),
      answer: (t) {
        var prefix = _firstPrefix(t);
        if (prefix == null) {
          final m = _mask.firstMatch(t);
          if (m != null) prefix = NetworkMath.prefixFromMask(m.group(0)!);
        }
        if (prefix == null) {
          return 'A wildcard mask is an inverted subnet mask: where the '
              'subnet mask has 1s, the wildcard has 0s and must match, and '
              'where it has 0s the wildcard can be anything. 0.0.0.255 means '
              '"any host in this /24" - the classic ACL line '
              '`permit 192.168.10.0 0.0.0.255`. Ask me for "wildcard for '
              '/27" or "wildcard for 255.255.255.224" and I will compute it.';
        }
        final wildcard = NetworkMath.wildcardFromPrefix(prefix);
        return 'For /$prefix (mask ${_maskFor(prefix)}) the wildcard mask is '
            '$wildcard - e.g. `permit any host ... $wildcard` in an ACL.';
      },
    ),
    // "summarize 10.10.0.0/25 and 10.10.0.128/25".
    (
      match: (t) =>
          _any(t, const ['summari', 'aggregat', 'supernet', 'summary route']),
      answer: (t) {
        final cidrs = _cidrs(t);
        if (cidrs.length >= 2) {
          final summary = NetworkMath.summarize(cidrs);
          return 'Summarized: ${summary.join(', ')}\n'
              'Check it covers every original network before you use it in a '
              '`network` statement or a static summary route.';
        }
        return 'Route summarization replaces several contiguous networks with '
            'one that covers them all: 10.10.0.0/25 + 10.10.0.128/25 can be '
            'advertised as 10.10.0.0/24. Size it by finding the number of '
            'matching leading bits. Give me two networks ("summarize '
            '10.10.0.0/25 and 10.10.0.128/25") and I will compute it.';
      },
    ),
    // "reverse dns for 192.168.1.10".
    (
      match: (t) =>
          _any(t, const ['reverse dns', 'in-addr', 'ptr record', 'ptr ']),
      answer: (t) {
        final m = _ip.firstMatch(t);
        if (m == null) {
          return 'Reverse DNS maps an address back to a name through the '
              'in-addr.arpa zone: 192.168.1.10 becomes '
              '10.1.168.192.in-addr.arpa (octets reversed). Give me an '
              'address and I will build the name.';
        }
        final ip = m.group(0)!;
        return '${NetworkMath.reverseDnsName(ip)} - that is the PTR name for '
            '$ip. In Packet Tracer, add it on the DNS server as a record of '
            'type A with the host\'s name so lookups resolve.';
      },
    ),
    // Printer cannot join the wifi. Specific before the generic
    // connectivity ladder below, which would otherwise claim it.
    (
      match: (t) =>
          _has(t, 'printer') &&
          (_has(t, 'wifi') ||
              _has(t, 'wi-fi') ||
              _has(t, 'wireless') ||
              _has(t, 'connect') ||
              _has(t, 'join')),
      answer: (t) =>
          'A printer that will not join the wifi is usually failing '
          'one of three checks, in this order: (1) security match - '
          'the printer must use the same SSID and the same WPA2 '
          'passphrase (or WEP key) as the AP; older printers silently '
          'fail on WPA3-only networks, so enable WPA2/WPA3 mixed mode '
          'on the AP if it offers it. (2) an address: after joining it '
          'needs a DHCP lease - check it did not fall back to '
          '169.254.x.x, and if the printer keeps losing its address, '
          'give it a static IP (or a DHCP reservation) outside the '
          'pool. (3) range: printers are often tucked behind metal '
          'desks; move it within sight of the AP, or its 2.4 GHz '
          'radio (most printers have no 5 GHz) sees a weak signal. '
          'In Packet Tracer: device > Config > Wireless - set the '
          'SSID, port state on, and the security mode to match the AP.',
    ),
    // Connectivity faults: "cannot ping", "request timed out".
    (
      match: (t) => _any(t, const [
        'cannot ping',
        "can't ping",
        'cant ping',
        'cannot reach',
        "can't reach",
        'ping fails',
        'ping failed',
        'not pinging',
        'request timed out',
        'destination host unreachable',
        'no connectivity',
        'unreachable',
        'connection timed out',
        'not connecting',
        'does not connect',
        'cannot connect',
      ]),
      answer: (t) =>
          'Work up the stack, one check per layer:\n'
          '1. Link: interface up and up (`show ip interface brief`), correct '
          'cable (straight to switch, crossover between like devices), both '
          'ends in the same VLAN.\n'
          '2. Addressing: IP, mask and gateway on both ends - a wrong mask '
          'sends echo requests to the wrong place. Ping your own gateway '
          'first, then the far host.\n'
          '3. Routing: if the ping crosses a router, both sides need routes '
          '(`show ip route`). No route = "destination host unreachable" from '
          'the last router.\n'
          '4. Filtering: an ACL in the path drops silently ("request timed '
          'out") unless it is set to log. Check both directions.\n'
          '5. NAT/edge: inside addresses do not cross a WAN without NAT.\n'
          'Tell me the exact command, the error text and where you ran it and '
          'I will narrow it down.',
    ),
    // "how do I ping" / "test connectivity".
    (
      match: (t) => _any(t, const [
        'how do i ping',
        'how to ping',
        'ping test',
        'test connectivity',
        'check connectivity',
        'use ping',
      ]),
      answer: (t) =>
          'On a PC in Packet Tracer: Desktop > Command Prompt, then '
          '`ping <address>`. Ping your own address (proves the stack), then '
          'the default gateway (proves the LAN), then the far side (proves '
          'routing). On a router: `ping 192.168.10.10` and use the extended '
          'form (source interface) when testing a specific path. First ping '
          'may time out while ARP resolves - run it twice.',
    ),
    // traceroute.
    (
      match: (t) => _any(t, const ['traceroute', 'tracert', 'trace route']),
      answer: (t) =>
          '`traceroute` (tracert on Windows) lists every router a '
          'packet crosses: each line is one hop with three round-trip times. '
          'Read it as a map: where replies start failing is where the path '
          'breaks - the last responding router is usually the one that has no '
          'route back. `* * *` alone can just mean that router does not reply '
          'to probes while still forwarding traffic.',
    ),
    // ARP.
    (
      match: (t) => _w(t, 'arp') || _has(t, 'show arp'),
      answer: (t) =>
          'ARP maps an IP to the MAC on the local segment: the '
          'sender broadcasts "who has 192.168.1.1?" and the owner answers. If '
          'ARP fails, nothing on the LAN can talk - check `show arp` for the '
          'entry, that both devices share a VLAN, and clear a stale entry with '
          '`clear arp-cache`. A MAC that keeps flapping is a loop or a '
          'duplicate address; check with `show mac address-table`.',
    ),
    // CDP / LLDP neighbor discovery.
    (
      match: (t) =>
          _anyw(t, const ['cdp', 'lldp']) ||
          _has(t, 'discover neighbors') ||
          _has(t, 'discover neighbours'),
      answer: (t) =>
          'CDP and LLDP tell a device what is plugged into each '
          'port - layer-2 neighbor discovery:\n'
          '- CDP (Cisco-only) is on by default: `cdp run` globally, and `no '
          'cdp enable` on any port facing an untrusted network so it stops '
          'advertising your platform and addresses.\n'
          '- LLDP is the standards-based equivalent: `lldp run`.\n'
          'Verify with `show cdp neighbors` (add `detail` for the IP and '
          'platform) or `show lldp neighbors`.',
    ),
    // SNMP.
    (
      match: (t) => _w(t, 'snmp'),
      answer: (t) =>
          'SNMP lets a management station (NMS) poll the device:\n'
          '1. `snmp-server community <community> ro` - read-only access\n'
          '2. Optional traps to the NMS: `snmp-server host <nms-ip> '
          '<community>`\n'
          'Verify with `show snmp`. v2c is what Packet Tracer models; on '
          'real gear SNMPv3 is the secure choice because it authenticates '
          'and encrypts instead of sending the community string in clear.',
    ),
    // RSTP / rapid PVST+.
    (
      match: (t) =>
          _anyw(t, const ['rstp']) ||
          _any(t, const ['rapid pvst', 'rapid-pvst', 'rapid spanning tree']),
      answer: (t) =>
          'RSTP (rapid PVST+) is classic STP with much faster '
          'convergence: instead of waiting on timers, ports get roles - '
          'root, designated and alternate (the backup path that unblocks in '
          'seconds) - and an edge port to a host behaves like PortFast. '
          'Enable it with `spanning-tree mode rapid-pvst` and put '
          '`spanning-tree portfast` on access ports. Verify with `show '
          'spanning-tree` - the mode line reads "Rapid PVST+" and edge '
          'ports show "P2p Edge".',
    ),
    // DHCPv6 (stateless + stateful).
    (
      match: (t) =>
          _any(t, const ['dhcpv6', 'dhcp for ipv6', 'ipv6 dhcp']) &&
          !_has(t, 'relay'),
      answer: (t) =>
          'Three ways IPv6 hosts get addressing: SLAAC (the '
          'router advertisement alone gives prefix + gateway), stateless '
          'DHCPv6 (SLAAC for the address, DHCPv6 only for the extras: DNS, '
          'domain) and stateful DHCPv6 (the server hands out addresses like '
          'DHCPv4).\n'
          '1. `ipv6 dhcp pool <name>` > `dns-server <address>` > '
          '`domain-name <name>`\n'
          '2. Stateless: on the interface `ipv6 nd other-config-flag` + '
          '`ipv6 dhcp server <pool>`\n'
          '3. Stateful: `ipv6 nd managed-config-flag` instead\n'
          'Verify with `show ipv6 dhcp binding`.',
    ),
    // PPP + CHAP/PAP on serial links.
    (
      match: (t) => _anyw(t, const ['ppp', 'chap', 'pap']),
      answer: (t) =>
          'PPP on a serial link, both ends:\n'
          '1. `interface s0/0/0` > `encapsulation ppp` (must match on both '
          'routers or the link stays down)\n'
          '2. `ppp authentication chap`\n'
          '3. `username <other-router-hostname> password <same-on-both>` - '
          'each router needs the OTHER one\'s name, case-sensitive\n'
          'CHAP never sends the password over the link (it answers a '
          'challenge); PAP sends it in clear text - avoid it. Verify with '
          '`show interfaces serial0/0/0`: line protocol up and `LCP Open`.',
    ),
    // Serial / clocking.
    (
      match: (t) => _any(t, const [
        'clock rate',
        'dce',
        'dte',
        'back-to-back',
        'back to back',
        'serial link',
        'serial cable',
        'lease line',
        'leased line',
      ]),
      answer: (t) =>
          'A serial link needs the cable\'s DCE end to supply '
          'clocking: on that side the interface gets `clock rate 64000` '
          '(DTE side gets none). Check the end with `show controllers '
          'serial0/0/0` - it names DCE or DTE. If both ends are right but the '
          'line stays down, the cable must be serial DCE-to-DTE, not '
          'DCE-to-DCE. In this app, say "serial WAN" in the request and the '
          'plan fits the module and sets the clocking end itself.',
    ),
    // OSPF areas.
    (
      match: (t) =>
          _has(t, 'area 0') ||
          _has(t, 'area zero') ||
          _has(t, 'stub area') ||
          _has(t, 'backbone area') ||
          (_w(t, 'ospf') && _w(t, 'area')),
      answer: (t) =>
          'OSPF areas group routers so a topology change floods inside one '
          'area instead of the whole domain. Area 0 is the backbone: it must '
          'exist, and every other area connects to it directly, through an '
          'ABR, or by a virtual link. Routers in one area share a link-state '
          'database; an ABR keeps one per area and summarizes between them. '
          'For a Packet Tracer lab a single area 0 is the right choice - '
          'multi-area is for scale and for keeping an unstable branch from '
          'flapping the core.',
    ),
    // Cabling.
    (
      match: (t) => _any(t, const [
        'which cable',
        'what cable',
        'crossover',
        'straight-through',
        'straight through',
        'rollover',
        'roll-over',
        'console cable',
        'cable type',
      ]),
      answer: (t) => cableCheatSheet(),
    ),
    // SSH.
    (
      match: (t) => _w(t, 'ssh') || _has(t, 'secure shell'),
      answer: (t) =>
          'SSH on a Cisco device, in order:\n'
          '1. `hostname R1` and `ip domain-name lab.local`\n'
          '2. `crypto key generate rsa` (1024 or 2048 bits)\n'
          '3. `username admin secret <password>`\n'
          '4. `line vty 0 4` > `transport input ssh` > `login local`\n'
          '5. Verify: `show ip ssh`. SSH beats Telnet because the whole '
          'session is encrypted - keep Telnet off unless a lab requires it.',
    ),
    // Port security.
    (
      match: (t) =>
          _has(t, 'port security') ||
          _has(t, 'port-security') ||
          _has(t, 'sticky mac'),
      answer: (t) =>
          'Port security on an access port:\n'
          '1. `interface f0/2` > `switchport mode access`\n'
          '2. `switchport port-security`\n'
          '3. `switchport port-security maximum 1`\n'
          '4. `switchport port-security mac-address sticky`\n'
          '5. `switchport port-security violation shutdown` (or restrict)\n'
          'Verify with `show port-security interface f0/2`. Once the port is '
          'down from a violation, `shutdown` + `no shutdown` brings it back.',
    ),
    // DHCP snooping.
    (
      match: (t) => _has(t, 'snooping'),
      answer: (t) =>
          'DHCP snooping blocks rogue DHCP servers:\n'
          '1. `ip dhcp snooping` (global)\n'
          '2. `ip dhcp snooping vlan 10`\n'
          '3. On all UPLINK/trusted ports: `ip dhcp snooping trust`\n'
          'User ports stay untrusted and drop server replies. Verify with '
          '`show ip dhcp snooping`. The trust goes on the port toward the '
          'real DHCP server or router - put it on user ports and the '
          'protection is gone.',
    ),
    // HSRP / VRRP.
    (
      match: (t) =>
          _anyw(t, const ['hsrp', 'vrrp', 'glbp']) ||
          _has(t, 'gateway redundancy') ||
          _has(t, 'first hop redundancy'),
      answer: (t) =>
          'HSRP gives hosts one virtual gateway held by two '
          'routers: `interface g0/1` > `standby 10 ip 192.168.10.254` on both '
          'routers, `standby 10 priority 150` + `standby 10 preempt` on the '
          'preferred one. Hosts point at .254 and never see the failover. '
          'VRRP is the same idea with `vrrp 10 ip` and is multi-vendor.',
    ),
    // Static routes.
    (
      match: (t) => _has(t, 'static route') || _has(t, 'ip route'),
      answer: (t) =>
          'Static route syntax: `ip route <network> <mask> '
          '<next-hop|exit-interface>`. Example: `ip route 192.168.20.0 '
          '255.255.255.0 10.0.0.2`. The default route is `ip route 0.0.0.0 '
          '0.0.0.0 <next-hop>`. Verify with `show ip route` (S = static, '
          '* = candidate default); ping the far network to prove it works.',
    ),
    // Gateway reachability faults come before the definition: someone who
    // says the gateway does not answer wants the ladder, not what a gateway is.
    (
      match: (t) =>
          (_w(t, 'gateway') &&
              RegExp(
                r"\b(?:cannot|can'?t|not|no)\b[^.]{0,24}\bping",
              ).hasMatch(t)) ||
          _has(t, 'gateway not pingable') ||
          _has(t, 'gateway unreachable') ||
          _has(t, 'no ping to gateway'),
      answer: (t) =>
          'A gateway that does not answer is usually one of five things, '
          'cheapest first:\n'
          '1. The PC is in the wrong subnet or mask for that gateway - '
          '`ipconfig /all`, and compare with the router interface address.\n'
          '2. The PC has no link or the wrong VLAN - `show ip interface '
          'brief` on the switch, and the access VLAN on that port.\n'
          '3. The router interface is shut or unaddressed - `show ip '
          'interface brief` on the router, then `no shutdown`.\n'
          '4. ARP is not resolving - `arp -a` on the PC; a wrong or duplicate '
          'MAC points at an address conflict.\n'
          '5. An ACL or firewall is dropping it - `show ip access-lists` and '
          'the interface ACLs.\n'
          'Ping the gateway from the router itself first: if that works, the '
          'problem is on the path or the host, not the gateway.',
    ),
    // Gateway basics.
    (
      match: (t) =>
          (_w(t, 'gateway') || _has(t, 'default gateway')) &&
          !_has(t, 'last resort') &&
          !_has(t, 'gateway of last'),
      answer: (t) =>
          'The default gateway is the router address a host sends '
          'non-local traffic to. On a PC it is set with the IP (Desktop > IP '
          'Configuration in Packet Tracer, or DHCP hands it out); on the '
          'router it is the default route `ip route 0.0.0.0 0.0.0.0 '
          '<next-hop>`. If a host can ping its own subnet but nothing else, '
          'the gateway is the first thing to check.',
    ),
    // Saving config.
    (
      match: (t) =>
          _any(t, const [
            'write memory',
            'copy running',
            'copy run',
            'startup-config',
            'save configuration',
            'save the config',
            'save my config',
          ]) ||
          (_w(t, 'save') && _w(t, 'config')),
      answer: (t) =>
          'Make the config survive a reload: `copy running-config '
          'startup-config` (older IOS: `write memory`). Short form on exams: '
          '`copy run start`. Check with `show startup-config`. In the app, '
          'the executor performs the analogous save of the .pkt file - and a '
          'saved file beats a running-only one every time.',
    ),
    // PT file saving.
    (
      match: (t) =>
          _w(t, 'save') &&
          (_has(t, 'my work') ||
              _has(t, 'my file') ||
              _has(t, 'packet tracer') ||
              _has(t, 'the file')),
      answer: (t) =>
          'To keep your Packet Tracer work: Ctrl+S (or File > '
          'Save As) writes the .pkt - save it with a name you will recognise. '
          'In this app you can also press "Build the .pkt": it compiles the '
          'plan you discussed into a real file offline, and you can reopen or '
          'audit it later.',
    ),
    // Show / verify commands.
    (
      match: (t) => _any(t, const [
        'show commands',
        'which command',
        'what command',
        'commands to check',
        'commands to verify',
        'how do i verify',
        'how to verify',
        'check the config',
        'verify the config',
        'commands list',
      ]),
      answer: (t) =>
          'Verification cheat sheet:\n'
          '- Interfaces: `show ip interface brief` (`up/up` is the goal)\n'
          '- MAC/VLAN: `show mac address-table`, `show vlan brief`\n'
          '- Routing: `show ip route`, `show ip protocols`\n'
          '- OSPF: `show ip ospf neighbor` (want FULL)\n'
          '- Switch security: `show port-security`, `show ip dhcp snooping`\n'
          '- Save state: `show startup-config`\n'
          'Run one command per layer and move up only when the layer below '
          'is proven.',
    ),
    // Duplex / speed.
    (
      match: (t) =>
          _anyw(t, const ['duplex', 'half-duplex']) ||
          _has(t, 'speed mismatch') ||
          _has(t, 'auto-negotiat'),
      answer: (t) =>
          'A duplex mismatch looks like bad ping numbers: some '
          'pings fine, throughput terrible, late collisions on one side '
          '(`show interfaces` - FCS/CRC and late collision counters climb). '
          'Fix: leave both ends on auto, or set both ends to the same fixed '
          'speed and duplex - never one fixed, one auto.',
    ),
    // Red link in Packet Tracer.
    (
      match: (t) => _any(t, const [
        'red link',
        'red triangle',
        'link is red',
        'link light',
        'no link',
        'link down',
        'link is down',
        'circle is red',
      ]),
      answer: (t) =>
          'A red link in Packet Tracer means the physical layer '
          'never came up:\n'
          '1. Wrong cable - crossover for like devices (switch-switch, '
          'router-router), straight for unlike.\n'
          '2. Right port type - Serial needs serial ports (fit the HWIC-2T '
          'with the router powered off first).\n'
          '3. Port shut or line protocol down - `no shutdown` on both ends; '
          'serial also needs clocking on the DCE end.\n'
          '4. Speed/duplex fixed on one side only.\n'
          'Right-click the link to check what it is, and hover the red '
          'marker - it names the reason.',
    ),
    // Switchport modes / DTP.
    (
      match: (t) => _any(t, const [
        'switchport mode',
        'dtp',
        'dynamic auto',
        'dynamic desirable',
        'switchport access',
      ]),
      answer: (t) =>
          'Port modes: `switchport mode access` pins a port to one '
          'VLAN (use `switchport access vlan 10` to choose it); `switchport '
          'mode trunk` carries many. Leaving ports on dynamic (DTP) lets '
          'switch-to-switch links negotiate and is the root of many lab '
          'surprises - set both ends explicitly, and `switchport nonegotiate` '
          'disables DTP on a trunk.',
    ),
    // MAC table.
    (
      match: (t) => _any(t, const [
        'mac address-table',
        'mac address table',
        'mac table',
        'mac learning',
        'show mac',
      ]),
      answer: (t) =>
          'Switches learn source MACs per port: `show mac '
          'address-table` lists MAC -> port -> VLAN. Use it to find where a '
          'device hangs, to spot a MAC appearing on two ports (loop or '
          'duplicate), and - with port security - to see a violated port. A '
          'stale entry ages out in 300 seconds by default.',
    ),
    // Wireless security.
    (
      match: (t) =>
          _anyw(t, const ['wpa', 'wpa2', 'wep']) ||
          _has(t, 'wireless security') ||
          _has(t, 'secure the wifi') ||
          _has(t, 'secure wi-fi'),
      answer: (t) =>
          'On the AP in Packet Tracer: Config tab > Port 1 > set '
          'the SSID, then Wireless Security: WPA2-Personal with a passphrase '
          'is the normal choice (WEP is what old labs ask for but it is '
          'broken by design). Clients then pick the SSID and type the same '
          'passphrase. If the client will not associate, the passphrase and '
          'the security mode must match exactly on both sides.',
    ),
    // WLC.
    (
      match: (t) =>
          _has(t, 'wireless controller') ||
          _has(t, 'wireless lan controller') ||
          _w(t, 'wlc'),
      answer: (t) =>
          'A WLC centralises the wireless: APs join it (lightweight '
          'mode) and every SSID/WLAN lives on the controller. In Packet '
          'Tracer: give the WLC its management address, create the WLAN with '
          'the SSID and security, then let APs register. If an AP shows '
          'standalone, it never joined - check the management VLAN and the '
          'link between AP and controller.',
    ),
    // Server panels.
    (
      match: (t) =>
          (_anyw(t, const [
                'http',
                'https',
                'ftp',
                'email',
                'smtp',
                'tftp',
                'iot',
              ]) &&
              _w(t, 'server')) ||
          // NTP and syslog have a device-side entry right below. The panels
          // answer is for setting the SERVER up; "configure syslog to a
          // server on my switch" is the switch's command, and used to be
          // answered with the server's panel.
          (_anyw(t, const ['ntp', 'syslog']) &&
              _w(t, 'server') &&
              !_anyw(t, const [
                'switch',
                'switches',
                'router',
                'routers',
                'logging',
                'client',
                'clients',
                'send',
                'point',
              ])),
      answer: (t) =>
          'Server services live on the Server-PT Services tab - '
          'enable the service, then fill its panel:\n'
          '- HTTP/HTTPS: enable, edit the index page to your text.\n'
          '- FTP: add users (user/password) and permissions.\n'
          '- Email: set the domain, add users; mail clients then use that '
          'server as both SMTP and POP3.\n'
          '- NTP/TFTP/Syslog: enable, then point clients/devices at this '
          'server\'s address.\n'
          'Remember to give the server a static address on the right VLAN '
          'first - services with a 0.0.0.0 address never answer.',
    ),
    // NTP client on a router. Placed AFTER the server-panels entry on
    // purpose: "enable ntp on the server" must keep hitting the panels
    // answer, and this one catches the router-side asks it leaves behind
    // ("configure ntp on my router" names no server).
    (
      match: (t) => _w(t, 'ntp') || _has(t, 'network time'),
      answer: (t) =>
          'Make the router sync its clock - correct timestamps '
          'are what make logs and certificates trustworthy:\n'
          '1. `ntp server <server-ip>` - the time source (a server-PT box '
          'with its NTP service on, or an upstream router).\n'
          '2. `clock timezone <name> <offset>` - so displayed times match '
          'your wall clock.\n'
          '3. `clock set` is a stopgap only - it drifts, NTP does not.\n'
          'Verify with `show ntp status` and `show ntp associations` - the '
          'source should show a reach count climbing and a sync.',
    ),
    // Syslog on a router/switch.
    (
      match: (t) =>
          _w(t, 'syslog') || _has(t, 'logging host') || _w(t, 'logging'),
      answer: (t) =>
          'Ship the device\'s logs to one place so you can see '
          'events across devices:\n'
          '1. `logging host <server-ip>` - the syslog server (a Server-PT '
          'with the Syslog service on).\n'
          '2. `logging trap informational` - how much detail to send '
          '(debugging floods, informational is a sane default).\n'
          '3. `service timestamps log datetime msec` - readable, '
          'correlatable times (needs NTP to mean anything).\n'
          'Verify with `show logging` on the device - and the Syslog panel '
          'on the server fills up as events fire.',
    ),
    // Banner + local line passwords (enable secret has its own entry).
    (
      match: (t) =>
          _w(t, 'banner') ||
          _has(t, 'motd') ||
          _has(t, 'console password') ||
          _has(t, 'line password') ||
          _has(t, 'vty password') ||
          _has(t, 'password encryption'),
      answer: (t) =>
          'Local access hardening, in the order a config '
          'usually gets it:\n'
          '1. `banner motd #Authorized access only#` - the legal/notices '
          'banner shown before login.\n'
          '2. Console: `line console 0` > `password <pw>` > `login`.\n'
          '3. Remote: `line vty 0 4` > `password <pw>` > `login` (until '
          'SSH replaces it).\n'
          '4. `service password-encryption` - scrambles the line passwords '
          'in the config. It is weak (type 7, reversible) - use it, but do '
          'not call it security; `enable secret` (hashed) stays the real '
          'gate.\n'
          'Verify with `show run` - the passwords read as encrypted strings, '
          'and a new console session asks for one.',
    ),
    // PortFast / BPDUGuard.
    (
      match: (t) =>
          _w(t, 'portfast') || _w(t, 'bpduguard') || _has(t, 'edge port'),
      answer: (t) =>
          'Access ports waiting through STP\'s listening/'
          'learning states is why a PC "takes 30 seconds" to get network - '
          'and why DHCP sometimes times out on boot:\n'
          '1. On each ACCESS port: `spanning-tree portfast` - the port '
          'goes straight to forwarding (edge devices only, never on trunks '
          'or switch-to-switch links).\n'
          '2. Guard it: `spanning-tree bpduguard enable` - if someone '
          'plugs a switch in and it starts sending BPDUs, the port shuts '
          'instead of looping the network.\n'
          '3. Globally, `spanning-tree portfast default` covers every '
          'access port - the explicit per-port line is clearer for labs.\n'
          'Verify with `show spanning-tree` - edge ports show "P2p Edge".',
    ),
    // Login block-for (brute-force lockout).
    (
      match: (t) =>
          _has(t, 'block-for') ||
          _has(t, 'login block') ||
          _has(t, 'lock out') ||
          _has(t, 'lockout') ||
          _has(t, 'failed logins') ||
          _has(t, 'brute force'),
      answer: (t) =>
          'Lock out repeated failed logins (brute-force '
          'protection on vty/line access):\n'
          '1. `login block-for 120 attempts 3 within 60` - 3 failures in '
          '60s silences login for 120s.\n'
          '2. Keep yourself out of the lockout: `login quiet-mode '
          'access-class <acl>` - an ACL of management addresses that can '
          'always reach the login prompt.\n'
          '3. `show login` - the current state and failures seen.\n'
          'Verify with `show login failures` after a deliberate wrong '
          'password. (Real IOS behaviour - Packet Tracer support varies by '
          'version, so prove it in your PT build before relying on it.)',
    ),
    // Protected port (host isolation on one switch).
    (
      match: (t) =>
          _has(t, 'switchport protected') ||
          _has(t, 'protected port') ||
          _has(t, 'seeing each other') ||
          _has(t, 'from each other') ||
          _has(t, 'isolate hosts'),
      answer: (t) =>
          'Keep hosts on the SAME switch from talking to each '
          'other while they all still reach the router:\n'
          '1. On each isolated port: `switchport protected`.\n'
          '2. Protected-to-protected traffic is dropped at layer 2; '
          'protected to unprotected flows normally - so guests reach the '
          'internet but not each other.\n'
          '3. It is per-switch only: isolation does not cross a trunk to '
          'another switch (that is a private-VLAN job).\n'
          'Verify with `show interfaces <port> switchport` - "Protected: '
          'true" - then a ping between two protected PCs that must fail.',
    ),
    // Packet Tracer basics.
    (
      match: (t) => _any(t, const [
        'add a device',
        'place a device',
        'add devices',
        'place devices',
        'connect two devices',
        'how do i connect devices',
        'start in packet tracer',
        'new to packet tracer',
        'how do i add',
      ]),
      answer: (t) =>
          'Packet Tracer in five moves: pick the device group at '
          'the bottom-left (Routers/Switches/End Devices), drag the model to '
          'the canvas, choose Connections for the cable (straight for '
          'unlike, crossover for like, console for CLI-from-PC), click the '
          'two ends, then click the device and use the CLI or Desktop tabs. '
          'Hover any red marker for the failure reason. Or just tell me the '
          'lab - I plan and compile all of this into a .pkt offline.',
    ),
    // Wifi for a whole house/building, floor by floor.
    (
      match: (t) =>
          (_has(t, 'whole house') ||
              _has(t, 'whole home') ||
              _has(t, 'every room') ||
              _has(t, 'all floors') ||
              _has(t, 'every floor')) &&
          (_has(t, 'wifi') ||
              _has(t, 'wi-fi') ||
              _has(t, 'wireless') ||
              _has(t, 'internet')),
      answer: (t) =>
          'Whole-house wifi is a placement problem, not a router '
          'problem: one AP per floor, near the middle of that floor '
          '(ceiling-mounted beats corner-mounted), and where you can, '
          'run ethernet back to each AP - a wired backhaul is faster '
          'and steadier than a mesh hop. Without cables, a mesh '
          'system works, but each wireless hop roughly halves the '
          'speed, so put the nodes where the signal is still strong. '
          'Use the 5 GHz band for the room you are in and let 2.4 GHz '
          'carry the far corners; give every AP the same SSID and '
          'passphrase so devices roam. In Packet Tracer, model it as '
          'one AP-PT per floor wired (or linked) back to the router '
          'and switch - the coverage shape is the design lesson.',
    ),
    // Wireless client.
    (
      match: (t) => _any(t, const [
        'join the wifi',
        'join wi-fi',
        'connect to the wifi',
        'connect to wi-fi',
        'wireless client',
        'laptop to wifi',
        'pc to wifi',
        'tablet to wifi',
      ]),
      answer: (t) =>
          'To join a wireless client in Packet Tracer: click the '
          'device > Desktop > PC Wireless > Connect tab, pick the SSID, enter '
          'the passphrase for WPA2 (or the WEP key). The AP must be powered '
          'and its wireless port configured first; a client that never '
          'appears in the AP\'s association list is out of range or using '
          'the wrong security mode.',
    ),
    // A bare ping command: what the tool proves and how to read it.
    (
      match: (t) =>
          RegExp(r'^ping\s+[a-z0-9.:_-]+$').hasMatch(t.trim()) &&
          !_w(t, 'from'),
      answer: (t) =>
          '`ping` sends an ICMP echo request and waits for the echo reply. '
          'It proves the destination is reachable and that the return path '
          'works - nothing more. Read it in order: did the name resolve to an '
          'IP (a DNS failure reads differently from a timeout), did the first '
          'replies come back, and is the loss steady or in bursts. On a Cisco '
          'device the same test is `ping <ip>` (`!!!!!` is success, `.` is a '
          'timeout); on a PC, `ping -t` keeps it running and `ping -n 10` sends '
          'ten.',
    ),
    // ipconfig / finding a PC's IP.
    (
      match: (t) => _any(t, const [
        'ipconfig',
        'ip config',
        'check my ip',
        'what is my ip',
        'find my ip',
        'ip address of',
        'mac address of',
        'find the mac',
        '169.254',
      ]),
      answer: (t) =>
          'On a PC in Packet Tracer: Desktop > Command Prompt > '
          '`ipconfig` (or `ipconfig /all` for the MAC and DNS). The same '
          'values are editable under Desktop > IP Configuration - static '
          'address + mask + gateway, or switch it to DHCP and let the pool '
          'answer. A 169.254.x.x address means DHCP never answered.',
    ),
    // nslookup / dig - testing name resolution from the client.
    (
      match: (t) => _any(t, const [
        'nslookup',
        'dig ',
        'dns lookup',
        'lookup google',
        'resolve google',
      ]),
      answer: (t) =>
          'To test name resolution from a client: on a PC use '
          '`nslookup <name>` (or `nslookup <name> <dns-server>` to force one '
          'server); on IOS enable `ip domain lookup` and set '
          '`ip name-server <dns-ip>`, then `ping <name>`. A timeout means the '
          'client cannot reach the DNS server; a "server failed" answer means '
          'the server answered but has no record; a wrong address means the A '
          'record is wrong. Check the PC\'s DNS server in `ipconfig /all` '
          'first.',
    ),
    // Reading a device's running configuration.
    (
      match: (t) => _any(t, const [
        'display current-configuration',
        'show running-config',
        'show running config',
        'show run',
        'running config',
        'current configuration',
      ]),
      answer: (t) =>
          '`show running-config` (Cisco) / `display current-configuration` '
          '(Huawei/H3C) prints what the device is using right now, not what '
          'is saved. Read it top-down: hostname, interfaces (IP, '
          'shutdown/no shutdown, switchport mode/access/trunk, allowed '
          'VLANs), routing, then services. Useful filters: '
          '`show run | section interface` (Cisco) or '
          '`display current-configuration | include vlan` (Huawei). '
          '`show startup-config` is what survives a reload; '
          '`copy run start` saves the current one.',
    ),
    // Loopback.
    (
      match: (t) =>
          _w(t, 'loopback') || _has(t, 'loopback0') || _has(t, 'loopback 0'),
      answer: (t) =>
          'A loopback is a virtual interface that never goes '
          'down: `interface loopback0` > `ip address 10.255.255.1 '
          '255.255.255.255`. Routers use one as the OSPF/BGP router-id, for '
          'management reachability, and to keep a stable anchor when physical '
          'links flap.',
    ),
    // VPN / IPsec.
    (
      match: (t) => _w(t, 'vpn') || _has(t, 'ipsec') || _has(t, 'site-to-site'),
      answer: (t) =>
          'A site-to-site IPsec VPN joins two LANs across an '
          'untrusted link: interesting traffic triggers IKE (isakmp policy + '
          'pre-shared key), then IPsec (transform-set aes/sha) protects it, '
          'and a crypto map applies it to the WAN interface. Both routers '
          'need mirror settings and each other\'s subnets. One Packet Tracer '
          'caveat: a stock ISR image rejects crypto commands until the '
          'Security Technology package is licensed - the app\'s validator '
          'reports that block as skipped instead of pretending it worked.',
    ),
    // VLSM.
    (
      match: (t) => _has(t, 'vlsm'),
      answer: (t) =>
          'VLSM sizes each subnet to its need instead of forcing '
          'all /24s: sort requirements largest-first, allocate from the top '
          'of the block, and each next subnet starts where the last one '
          'ends. Example in 192.168.10.0/24: 100 hosts -> /25 (.0-.127), 50 '
          '-> /26 (.128-.191), 20 -> /27 (.192-.223), point-to-point -> /30. '
          'The tool in this app (Network toolkit > VLSM) does the allocation '
          'for you.',
    ),
    // OSI model, in plain words.
    (
      match: (t) =>
          _w(t, 'osi') ||
          _any(t, const [
            'seven layers',
            '7 layers',
            'open systems interconnection',
          ]),
      answer: (t) =>
          'The OSI model is seven layers, bottom to top - Physical, '
          'Data Link, Network, Transport, Session, Presentation, '
          'Application ("Please Do Not Throw Sausage Pizza Away"). In '
          'plain words: Physical moves bits over the cable or radio; '
          'Data Link frames them for one local hop (switches, MAC '
          'addresses, VLANs); Network routes packets between networks '
          '(IP addresses, routers, OSPF); Transport splits data into '
          'segments and adds ports (TCP/UDP); the top three are mostly '
          'the application\'s own business (Session opens the '
          'conversation, Presentation formats/encrypts it, Application '
          'is HTTP, DNS, DHCP...). Every day you work in layers 1-4; '
          'when something breaks, name the lowest layer that looks '
          'wrong and start checking there.',
    ),
    // Subnetting method.
    (
      match: (t) =>
          _w(t, 'subnetting') ||
          _has(t, 'how to subnet') ||
          _has(t, 'split a /24') ||
          _has(t, 'split a /16'),
      answer: (t) =>
          'Subnetting is borrowing host bits: each borrowed bit '
          'doubles the subnets and halves the hosts. From /24: /25 = 2 '
          'subnets of 126 hosts, /26 = 4 of 62, /27 = 8 of 30, /28 = 16 of '
          '14, /30 = 64 point-to-point links of 2. The block size of the '
          'interesting octet is 256 minus the mask value (mask 192 -> blocks '
          'of 64), and subnets step by that number. Ask me "broadcast of '
          '192.168.10.5/26" or "wildcard for /27" and I will compute it.',
    ),
    // Router-on-a-stick.
    (
      match: (t) => _any(t, const [
        'router-on-a-stick',
        'router on a stick',
        'subinterface',
        'sub-interface',
      ]),
      answer: (t) =>
          'Router-on-a-stick: one router uplink carries all VLANs '
          'as a trunk; the router uses a sub-interface per VLAN: `interface '
          'g0/1.10` > `encapsulation dot1q 10` > `ip address 192.168.10.1 '
          '255.255.255.0`. The switch port toward the router is `switchport '
          'mode trunk`. Each VLAN\'s PCs use their sub-interface address as '
          'the gateway.',
    ),
    // Inter-VLAN routing.
    (
      match: (t) =>
          _has(t, 'inter-vlan') ||
          _has(t, 'intervlan') ||
          _has(t, 'vlan routing'),
      answer: (t) =>
          'Two ways to route between VLANs: router-on-a-stick (a '
          'trunk to a router with a dot1Q sub-interface per VLAN) or a '
          'layer-3 switch (SVIs: create `interface vlan 10`, give it an '
          '`ip address`, then enable `ip routing`). Router-on-a-stick is the '
          'classic Packet Tracer answer; an L3 switch is the campus answer. '
          'Either way every VLAN needs its own subnet, and each host\'s '
          'gateway is the router or SVI address on its own VLAN.',
    ),
    // OSPF authentication.
    (
      match: (t) => _any(t, const [
        'ospf authentication',
        'ospf auth',
        'message-digest',
        'md5 auth',
      ]),
      answer: (t) =>
          'OSPF MD5 authentication: `interface g0/0` > `ip ospf '
          'message-digest-key 1 md5 <key>`, then under `router ospf 1` > '
          '`area 0 authentication message-digest`. Both neighbors must use '
          'the same key id and key or the adjacency never leaves INIT. '
          'Verify with `show ip ospf interface g0/0`.',
    ),
    // OSPF adjacency faults.
    (
      match: (t) => _any(t, const [
        'ospf neighbor',
        'adjacency',
        'stuck in',
        'two-way state',
        'exstart',
        'ospf not forming',
        'ospf is not forming',
        'neighbor state',
      ]),
      answer: (t) =>
          'OSPF adjacency states and what they mean: DOWN/INIT = '
          'hellos not heard or one-way (area/Hello/authentication mismatch, '
          'ACL, NBMA); 2-WAY = normal on broadcast between non-DRs, a fault '
          'on point-to-point; EXSTART/EXCHANGE stuck = MTU mismatch; '
          'LOADING = dropped LSAs. `show ip ospf neighbor` shows the state '
          'and the dead timer - a dead timer climbing to 40s with no FULL '
          'means hellos are lost, not that OSPF dislikes you.',
    ),
    // Access security basics.
    (
      match: (t) => _any(t, const [
        'enable secret',
        'enable password',
        'console password',
        'vty password',
        'set a password',
        'set passwords',
        'telnet password',
        'secure the router',
        'secure the switch',
      ]),
      answer: (t) =>
          'Locking down device access:\n'
          '1. `enable secret <password>` (hashed; prefer over `enable '
          'password`)\n'
          '2. `line console 0` > `password <password>` > `login`\n'
          '3. `line vty 0 4` > `password <password>` > `login` - or better, '
          '`transport input ssh` + `login local` with a `username`.\n'
          '4. `service password-encryption` hides the plaintext lines.\n'
          'And a banner: `banner motd #Authorised access only#`.',
    ),
    // Hostname.
    (
      match: (t) => _any(t, const [
        'change the hostname',
        'set the hostname',
        'rename the router',
        'rename the switch',
      ]),
      answer: (t) =>
          'From privileged mode: `configure terminal`, then '
          '`hostname R1` (applies immediately), then `end`. The prompt '
          'changes with it. For domain-dependent features (SSH), also set '
          '`ip domain-name lab.local`.',
    ),
    // STP root selection.
    (
      match: (t) =>
          _any(t, const ['root bridge', 'root primary', 'root secondary']) ||
          _has(t, 'stp root'),
      answer: (t) =>
          'Spanning tree picks the root by lowest priority then '
          'lowest MAC. To choose it yourself: `spanning-tree vlan 10 root '
          'primary` on the intended core switch (and `root secondary` on the '
          'backup). Verify with `show spanning-tree vlan 10` - "This bridge '
          'is the root" should appear exactly where you want it.',
    ),
    // DHCP relay.
    (
      match: (t) =>
          _has(t, 'ip helper-address') ||
          _has(t, 'dhcp relay') ||
          _has(t, 'relay agent'),
      answer: (t) =>
          'A router does not forward broadcasts, so a DHCP server '
          'on another subnet is reached with a relay: on the LAN interface '
          'facing the clients, `ip helper-address <server-address>`. The '
          'request is unicast to the server, which replies to the giaddr. '
          'Verify with `show ip interface` (helper listed) and the pool\'s '
          'scope - the pool must match the interface\'s subnet.',
    ),
    // --- design judgment: why, not just how -----------------------------
    // A seasoned engineer gives a recommendation WITH its trade-off.  These
    // answers are opinions grounded in how the protocols actually behave, so
    // they stay honest: each names when the choice is wrong, not only when it
    // is right.
    (
      match: (t) =>
          (_has(t, 'ospf') &&
              _any(t, ['or ', 'versus', ' vs ', 'instead']) &&
              _has(t, 'eigrp')) ||
          _has(t, 'ospf or eigrp') ||
          _has(t, 'eigrp or ospf'),
      answer: (t) =>
          'OSPF or EIGRP - both are link-state-ish, both converge '
          'fast, so neither is "better" in the abstract. Choose OSPF when you '
          'need standards-based, multi-vendor, hierarchical areas, or an '
          'open protocol some auditor will ask about. Choose EIGRP when the '
          'whole network is Cisco and you want simpler summarisation and '
          'unequal-cost load balancing, and you accept the vendor lock-in. '
          'For a Packet Tracer lab: OSPF area 0 is the safer teaching choice '
          'because it transcribes to almost any vendor you meet later.',
    ),
    (
      match: (t) =>
          _anyw(t, ['transit', 'wan']) &&
          (_has(t, '/30') ||
              _has(t, '/31') ||
              _anyw(t, ['point-to-point', 'p2p'])),
      answer: (t) =>
          'Point-to-point transit links: use a /31 rather than a /30 '
          'when both ends support it (RFC 3021, IOS 12.2+). A /31 wastes zero '
          'addresses - both addresses are usable - where a /30 burns two of '
          'its four on network and broadcast. The catch: a /31 only works on '
          'a true point-to-point link, so on an Ethernet segment with more '
          'than two devices you must fall back to a /30 or larger. Many '
          'judges and old blueprints still expect /30, so know both.',
    ),
    (
      match: (t) =>
          _has(t, 'management') &&
          (_has(t, 'vlan') || _has(t, 'vlans')) &&
          _anyw(t, ['why', 'should', 'best', 'separate', 'dedicated', 'own']),
      answer: (t) =>
          'Put management in its own VLAN, never VLAN 1 and never '
          'a user VLAN. Three concrete reasons: (1) VLAN 1 carries CDP, '
          'VTP, DTP and STP for the whole switch - putting SVI management '
          'traffic there mixes control-plane and management-plane traffic; '
          '(2) a user VLAN means a user can become the management gateway, '
          'so an ACL that protects one VLAN cannot protect the other; '
          '(3) an out-of-band or dedicated management VLAN lets you shut a '
          'user VLAN entirely without losing the ability to reach the device '
          'and fix it. Use a high, unused VLAN (e.g. 99) and an ACL that '
          'permits only the management hosts.',
    ),
    (
      match: (t) =>
          _has(t, 'vlan 1') &&
          _anyw(t, ['why', 'not', 'avoid', 'bad', 'shouldn']),
      answer: (t) =>
          'Avoid carrying user traffic on VLAN 1 because it is the '
          'default and cannot be deleted: a new, unconfigured port lands in '
          'it automatically, so an unnoticed patch can bridge a user into '
          'it; it is the default native VLAN, so untagged frames leak across '
          'a trunk; and it carries control protocols (CDP/VTP/DTP/STP). '
          'Best practice: move user traffic to a real VLAN, set a dedicated '
          'native VLAN (e.g. 999), and shut any unused ports into it.',
    ),
    (
      match: (t) =>
          _has(t, 'adjust-mss') ||
          _has(t, 'tcp adjust mss') ||
          (_has(t, 'gre') && _has(t, 'mss')) ||
          _has(t, 'packet too big'),
      answer: (t) =>
          'Tunnel overhead breaks TCP: a GRE tunnel adds 24 bytes '
          '(IP+GRE) so a 1500-byte frame no longer fits the underlying MTU, '
          'and a host that cannot fragment a large TCP segment hangs on big '
          'transfers (small pings work, the web page does not). The fix is on '
          'the LAN interface or the tunnel: `ip tcp adjust-mss 1400`, which '
          'rewrites the MSS in the SYN so both ends size their segments to '
          'fit. Use 1400 for GRE+IPsec, 1436 for plain GRE, always padding '
          'for the tunnel header you actually use.',
    ),
    (
      match: (t) =>
          _anyw(t, ['eigrp', 'ospf', 'bgp', 'static']) &&
          _anyw(t, ['when', 'which', 'choose', 'pick', 'recommend', 'best']),
      answer: (t) =>
          'Routing protocol, in one line each: STATIC when the '
          'topology is small and stable and you want zero protocol overhead '
          '(but every change is manual and a typo black-holes a subnet); OSPF '
          'when you want open, standards-based, hierarchical scaling with '
          'areas and fast convergence; EIGRP when it is all Cisco and you '
          'want the simplest large-network convergence; BGP only where you '
          'must - between autonomous systems or where policy, not just '
          'reachability, is the point. For labs, static for two routers and '
          'OSPF the moment a third path appears.',
    ),
    // Definitions people ask first and the corpus did not carry: what a MAC
    // address is, what an IP address is, and what an API key is. Answering a
    // first-term definition with "not in my offline material" was the worst
    // answer the keyless path could give, and the training log shows it
    // happened.
    (
      match: (t) =>
          RegExp(r'\b(mac|hardware|physical)\s+address(es)?\b').hasMatch(t) &&
          !_anyw(t, const [
            'table',
            'filter',
            'flap',
            'flapping',
            'security',
            'spoof',
            'clone',
            'duplicate',
          ]) &&
          (_has(t, 'what') ||
              _has(t, 'meaning') ||
              _has(t, 'mean') ||
              _has(t, 'define') ||
              _has(t, 'explain') ||
              _has(t, 'why') ||
              _has(t, 'difference') ||
              _has(t, 'versus') ||
              _has(t, ' vs ')),
      answer: (t) =>
          'A MAC address is the 48-bit hardware address built into a network '
          'interface: 12 hex digits in six pairs, for example '
          '00:1A:2B:3C:4D:5E. The first 24 bits are the vendor (the OUI) and '
          'the last 24 belong to the card, which is why the prefix tells you '
          'who made it.\n\n'
          '- It is burned in, not configured: the same laptop keeps its MAC '
          'on every network, and a virtual adapter has its own.\n'
          '- A switch learns it from the SOURCE address of each frame and '
          'stores it against the port it arrived on: show mac '
          'address-table.\n'
          '- A frame must carry one to be delivered on the local segment, '
          'and ARP is what supplies it: a host asks "who has 192.168.1.1?" '
          'and gets the MAC back.\n'
          '- It is never routed. A router rewrites it at every hop, so a MAC '
          'only means anything inside one broadcast domain.\n\n'
          'Short version: the IP address says WHERE a host is logically, the '
          'MAC says WHICH interface it is on this cable.',
    ),
    (
      match: (t) {
        // "what's an ip" is the same first-term definition as "what is an IP
        // address"; a bare "IP" question was logged as unanswered. Only the
        // whole question, so "what is an IP helper-address" is not swallowed.
        final bareIp = RegExp(
          r"^(what'?s|what is|what are)\s+(an?\s+|the\s+)?(ip|ipv4)\s*[?.!]*$",
        ).hasMatch(t.trim());
        return (bareIp || RegExp(r'\bip\s+address(es)?\b').hasMatch(t)) &&
            RegExp(r'\b(what|define|meaning|explain|why)\b').hasMatch(t) &&
            !_anyw(t, const [
              'configure',
              'assign',
              'change',
              'dhcp',
              'duplicate',
              'conflict',
            ]) &&
            !_cidr.hasMatch(t) &&
            !_ip.hasMatch(t);
      },
      answer: (t) =>
          'An IP address is the logical address of an interface: 32 bits for '
          'IPv4, written as four octets such as 192.168.1.10. It has two '
          'parts, and the subnet mask (or /prefix) decides where the split '
          'falls: the network part identifies the segment, the host part '
          'identifies this interface on it.\n\n'
          '- On ordinary IPv4 LANs the network and broadcast addresses are '
          'reserved. A /31 point-to-point link can use both addresses; '
          'a /32 identifies one address. IPv6 uses 128 bits and no broadcast.\n'
          '- A host needs three things to reach beyond its own segment: an '
          'address, a mask, and a default gateway.\n'
          '- Private ranges are 10.0.0.0/8, 172.16.0.0/12 and '
          '192.168.0.0/16. Other special ranges, such as loopback and link-local, are not public either.\n'
          '- Unlike a MAC, it is logical: DHCP can hand it out, one interface '
          'can hold several, and it may change when the host moves networks.\n\n'
          'To see one: "ipconfig /all" on a PC, "show ip interface brief" on '
          'a router or switch.',
    ),
    (
      match: (t) =>
          RegExp(r'\bapi[\s-]?key\b|\bapikey\b').hasMatch(t) &&
          RegExp(r'\b(what|why|need|use|required|add|set|mean)\b').hasMatch(t),
      answer: (t) =>
          'An API key is a password-like token that identifies your account '
          'to a hosted AI provider: the app sends it with the request so the '
          'provider knows who is asking and bills them.\n\n'
          '- This app does not need one. Planning, building the .pkt, subnet '
          'math and the offline answers are all computed on this device.\n'
          '- Add one in Settings under API key when you want hosted-model '
          'answers in addition to the built-in ones.\n'
          '- With a key, the message you send (plus the plan and context the '
          'app attaches) goes to that provider over HTTPS. Without one, '
          'nothing you type leaves the device.\n'
          '- The key itself is kept in this device secure storage, not in the '
          'plan or the .pkt file.',
    ),
  ];
}
