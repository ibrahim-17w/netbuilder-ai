part of 'networking_facts.dart';

/// The ground a first-year student stands on, and the tool itself.
///
/// Two kinds of entry live here, and both were missing from a corpus written
/// for engineers:
///
/// * **Reference facts** a beginner asks in one breath - "what is CIDR",
///   "is OSPF on by default", "what are the port roles" - which belong in the
///   fact book because the answer is a number or a short list, not a lesson.
///   The defaults matter twice over: a follow-up turn ("is it on by default?")
///   is answered by the same fact.
///
/// * **Packet Tracer guides.** "How do I open the CLI", "where do I set a
///   PC's IP", "how do I watch the packet" are the most common questions in
///   the tool this app builds for, and none of them is about networking
///   theory. Each guide needs a Packet Tracer or screen word (grouped with
///   the GUI vocabulary), so a question about the technology itself still
///   reaches the technology entry.
///
/// Phrases in every group are ORed, the groups are ANDed; see
/// [NetworkingFactBook].
const _foundationFacts = <NetworkingFact>[
  // --- reference: the beginner's numbers and defaults ----------------------
  NetworkingFact(
    id: 'cidr-notation',
    title: 'CIDR notation',
    sample: 'what is cidr notation',
    requires: [
      ['cidr', 'prefix length', 'slash notation', 'prefix notation'],
    ],
    excludes: [
      'summarization',
      'summary',
      'supernet',
      'aggregate',
      'wildcard',
      'route',
    ],
    priority: 2,
    answer:
        'CIDR (classless inter-domain routing) writes a network as its '
        'address, a slash, and the number of bits that are network bits. '
        '192.168.10.0/24 is the address 192.168.10.0 with the mask '
        '255.255.255.0, because 24 ones followed by 8 zeros is that mask.\n'
        'The prefix length is all you need to know:\n'
        '- /24 = 256 addresses, 254 usable hosts - 255.255.255.0\n'
        '- /25 = 128 addresses, 126 hosts - 255.255.255.128\n'
        '- /26 = 64 addresses, 62 hosts - 255.255.255.192\n'
        '- /27 = 32 addresses, 30 hosts - 255.255.255.224\n'
        '- /28 = 16 addresses, 14 hosts - 255.255.255.240\n'
        '- /30 = 4 addresses, 2 hosts - 255.255.255.252 (a point-to-point '
        'link)\n'
        '- /31 and /32 are special: /32 is one address (a host route or a '
        'loopback), /31 is a two-address link per RFC 3021.\n'
        'To turn a prefix into a mask: write that many 1-bits, then 0-bits, '
        'and read it as four octets. In IPv6 it is the same idea with bigger '
        'numbers: 2001:db8::/64 is one subnet.\n'
        'Give an address and a prefix, for example 10.0.0.1/26, and the '
        'network, broadcast and host range are computed for you.',
  ),

  NetworkingFact(
    id: 'ip-ttl',
    title: 'TTL and the IP header',
    sample: 'what does the ttl field do',
    requires: [
      ['ttl', 'time to live', 'hop limit', 'ip header', 'ip packet header'],
    ],
    excludes: [
      'dns',
      'record',
      'zone',
      'cache',
      'caching',
      'soa',
      'bgp',
      'gtsm',
      'security',
    ],
    priority: 2,
    answer:
        'TTL (time to live) is a counter in every IP packet header. The '
        'sender sets it, and every router that forwards the packet subtracts '
        'one. A router that would take it to zero drops the packet and sends '
        'back ICMP Time Exceeded - which is what stops a mis-routed packet '
        'from circling for ever, and what traceroute uses to list the hops.\n'
        'Typical starting values: 64 on Linux and macOS, 128 on Windows, 255 '
        'on many routers and network devices. Subtract the TTL in a ping '
        "reply from the sender's start value and you have the hop count.\n"
        'The rest of the 20-byte IPv4 header around it: version, header '
        'length, ToS/DSCP byte, total length, identification, flags and '
        'fragment offset, protocol (1 ICMP, 6 TCP, 17 UDP, 89 OSPF), header '
        'checksum, source address, destination address.\n'
        "Do not confuse it with a DNS record's TTL, which is a cache time in "
        'seconds - same name, unrelated job.',
  ),

  NetworkingFact(
    id: 'stp-port-roles',
    title: 'Spanning tree port roles',
    sample: 'what are the spanning tree port roles',
    requires: [
      ['spanning tree', 'stp', '802.1d', 'root bridge'],
      [
        'port role',
        'port roles',
        'roles',
        'role',
        'root port',
        'designated',
        'alternate',
        'backup port',
        'blocked port',
      ],
    ],
    // RSTP and MST have their own, stricter table in the principal facts.
    excludes: [
      'eigrp',
      'ospf',
      'bgp',
      'rstp',
      '802.1w',
      'rapid',
      'mstp',
      'mst',
      '802.1s',
    ],
    priority: 8,
    answer:
        'Spanning tree gives every switch port one role, per VLAN:\n'
        '- **Root port** - on every switch except the root, the one port with '
        'the best path to the root bridge. It forwards.\n'
        '- **Designated port** - on every segment, the one port that forwards '
        'toward the root. Every port on the root bridge is designated, and it '
        'forwards.\n'
        '- **Alternate port** - a port with another path to the root that '
        'lost the election. It blocks, and in RSTP it becomes the new root '
        'port within seconds when the root port fails.\n'
        '- **Backup port** - a blocking port on the switch that is itself '
        "designated for the segment. It only appears where a hub or a direct "
        'cable joins two ports of the same switch.\n'
        '- **Disabled** - the port is shut down.\n'
        'Classic STP simply calls the losing ports blocking; RSTP names them '
        'alternate and backup and gives them a quick way to take over.\n'
        'How they are chosen: the root is the switch with the lowest bridge '
        'ID (priority, then MAC). The root port is the one with the lowest '
        'root path cost, then the lowest sender bridge ID, then the lowest '
        'sender port ID.\n'
        'See them with `show spanning-tree` - the Role column.',
  ),

  NetworkingFact(
    id: 'ospf-defaults',
    title: 'OSPF defaults',
    sample: 'is ospf on by default',
    requires: [
      ['ospf'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: [
      'cost',
      'hello',
      'timer',
      'timers',
      'dead',
      'priority',
      'reference',
      'metric',
    ],
    answer:
        'OSPF is off until you configure it: `router ospf <process>` and at '
        'least one `network` statement (or `ip ospf <process> area <n>` on '
        'the interface). What you then start with, unless you change it:\n'
        '- Reference bandwidth 100 Mbps, so every link of 100 Mbps or faster '
        'has cost 1.\n'
        '- Hello 10 s and dead 40 s on broadcast and point-to-point links.\n'
        '- No authentication.\n'
        '- DR election by interface priority 1, then highest router ID.\n'
        '- No passive interfaces: every network you listed forms '
        'adjacencies.\n'
        '- Administrative distance 110.',
  ),

  NetworkingFact(
    id: 'ospf-authentication',
    title: 'OSPF authentication',
    sample: 'how do i enable ospf authentication',
    requires: [
      ['ospf'],
      [
        'authentication',
        'authenticate',
        'secure',
        'security',
        'password',
        'md5',
      ],
    ],
    excludes: ['bgp', 'eigrp'],
    priority: 3,
    answer:
        'OSPF has no authentication until you turn it on, and both '
        'neighbours must agree on it or the adjacency never forms. Two '
        'ways:\n'
        '- **MD5, per area** - under `router ospf 1`: `area 0 authentication '
        'message-digest`; and on every interface in that area: `ip ospf '
        'message-digest-key 1 md5 <key>`.\n'
        '- **MD5, per interface** - on the interface: `ip ospf authentication '
        'message-digest` plus the same `message-digest-key` line.\n'
        'Plain-text authentication (`area 0 authentication`, or `ip ospf '
        'authentication` on the interface) sends the key in the clear, so it '
        'belongs in a lab only.\n'
        'The key number and the key must match on both neighbours. Verify '
        'with `show ip ospf neighbor` (the adjacency must reach FULL) and '
        '`show ip interface <iface>` (it says "Message digest authentication '
        'enabled").\n'
        'A mismatch looks like hellos arriving and no adjacency forming: '
        '`debug ip ospf adj` then prints a mismatched authentication type.',
  ),

  NetworkingFact(
    id: 'eigrp-defaults',
    title: 'EIGRP defaults',
    sample: 'is eigrp on by default',
    requires: [
      ['eigrp'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: ['metric', 'hello', 'timer', 'timers', 'hold', 'k values'],
    answer:
        'EIGRP is off until `router eigrp <as>`. Defaults after that:\n'
        '- The metric uses bandwidth and delay only (K1 = K3 = 1, K2 = K4 = '
        'K5 = 0).\n'
        '- Hello 5 s and hold 15 s on most links.\n'
        '- Equal-cost load sharing across up to 4 paths; `variance` is 1, so '
        'no unequal-cost paths.\n'
        '- Automatic summarisation is off (named mode and current IOS).\n'
        '- Administrative distance 90 for routes inside the AS, 170 for '
        'routes redistributed in.',
  ),

  NetworkingFact(
    id: 'bgp-defaults',
    title: 'BGP defaults',
    sample: 'is bgp on by default',
    requires: [
      ['bgp', 'ebgp', 'ibgp'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: [
      'path selection',
      'local pref',
      'local preference',
      'med',
      'weight',
      'timer',
      'timers',
      'keepalive',
    ],
    answer:
        'BGP runs nothing until `router bgp <as>` and at least one '
        '`neighbor <ip> remote-as <as>`. Defaults after that:\n'
        "- Keepalive every 60 s, hold time 180 s; the lower of the two "
        "neighbours' hold times is used.\n"
        '- eBGP neighbours must be directly connected (one hop) unless '
        '`ebgp-multihop` says otherwise. iBGP has no hop limit and does not '
        'change the next hop.\n'
        '- Local preference 100; weight 0 (32768 for routes injected on this '
        'router).\n'
        '- Only the best path to each prefix is advertised, and there is no '
        'automatic summarisation.\n'
        '- Administrative distance 20 for eBGP, 200 for iBGP.',
  ),

  NetworkingFact(
    id: 'stp-defaults',
    title: 'Spanning tree defaults',
    sample: 'is spanning tree on by default',
    requires: [
      ['spanning tree', 'stp', 'pvst'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: ['timer', 'timers', 'cost', 'priority', 'root bridge'],
    priority: 2,
    answer:
        'Spanning tree is on before you touch anything: a Cisco switch boots '
        'with PVST+ running on every VLAN, so a redundant link is already '
        'blocking. What is NOT on by default:\n'
        '- Rapid PVST+ - the default mode is PVST+; '
        '`spanning-tree mode rapid-pvst` changes it.\n'
        '- PortFast on access ports - `spanning-tree portfast default`, or '
        'per interface.\n'
        '- BPDU Guard and Root Guard - both need enabling.\n'
        '- A chosen root bridge - the priority is 32768 everywhere, so the '
        'lowest MAC wins.\n'
        '- BPDU Filter, Loop Guard and UplinkFast - all off.',
  ),

  NetworkingFact(
    id: 'dhcp-defaults',
    title: 'DHCP defaults',
    sample: 'is dhcp on by default',
    requires: [
      ['dhcp'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: ['snooping', 'relay', 'helper', 'v6', 'ipv6', 'router'],
    answer:
        'DHCP on a router or switch is off until you create a pool '
        '(`ip dhcp pool <name>`). Defaults after that:\n'
        '- Lease 1 day.\n'
        '- The pool hands out no default gateway and no DNS server until you '
        'set `default-router` and `dns-server` inside it.\n'
        '- No excluded addresses: add `ip dhcp excluded-address` for the '
        'gateway and any static devices, or the pool may offer an address '
        'that is already in use.\n'
        '- A router does not relay DHCP between networks: the client '
        "broadcasts are dropped until `ip helper-address <server>` is set on "
        'the client-side interface.\n'
        'On a Packet Tracer Server-PT the DHCP service starts Off and comes '
        'with a sample pool in 192.168.0.0/24 that you are expected to edit.',
  ),

  NetworkingFact(
    id: 'vlan-defaults',
    title: 'Default VLAN',
    sample: 'what is the default vlan',
    requires: [
      ['vlan', 'vlans'],
      ['default', 'defaults', 'by default', 'native'],
    ],
    excludes: ['voice', 'allowed', 'pruning'],
    priority: 2,
    answer:
        'Every access port starts in VLAN 1, VLAN 1 is the native VLAN on '
        'every trunk, and no configuration is needed to use it.\n'
        '- VLAN 1 and VLANs 1002-1005 exist on every switch and cannot be '
        'deleted.\n'
        '- To use another VLAN: `vlan <n>` in global configuration (that one '
        'line creates it), then `switchport access vlan <n>` on the port.\n'
        '- The native VLAN is untagged on an 802.1Q trunk; change it with '
        '`switchport trunk native vlan <n>`, and make it the same on both '
        'ends - a mismatch is a well-known loop and security problem.\n'
        '- In Packet Tracer only the VLANs you create beyond 1 and 1002-1005 '
        'exist; `show vlan brief` lists them.',
  ),

  NetworkingFact(
    id: 'ssh-defaults',
    title: 'SSH defaults',
    sample: 'is ssh on by default',
    requires: [
      ['ssh'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: ['certificate', 'version 2', 'port', 'timeout'],
    answer:
        'No. A new router or switch accepts Telnet on its vty lines and has '
        'no RSA key, so SSH is not possible yet.\n'
        'SSH becomes available once there is a hostname, a domain name, at '
        'least one `username`, and an RSA key from `crypto key generate rsa` '
        '(1024 bits or more). Telnet stays allowed until the vty lines say '
        '`transport input ssh`. Then `ip ssh version 2` restricts the server '
        'to version 2 only.\n'
        'Check with `show ip ssh`: it says Disabled until the key exists, '
        'and then shows the version that is running.',
  ),

  NetworkingFact(
    id: 'port-security-basics',
    title: 'Port security defaults',
    sample: 'what are the port security defaults',
    requires: [
      ['port security', 'port-security', 'portsecurity'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled'],
    ],
    excludes: ['violation mode', 'sticky'],
    answer:
        'Port security is off until you turn it on per interface '
        '(`switchport port-security` on an access port). Once on, the '
        'defaults are:\n'
        '- Maximum 1 MAC address.\n'
        '- Violation mode **shutdown**: a second MAC address puts the port '
        'into err-disabled.\n'
        '- No sticky learning; learned addresses are not saved.\n'
        '- Aging disabled.\n'
        '- A statically configured MAC address counts toward the maximum.\n'
        'So `switchport port-security` on its own means "one device, and '
        'anything else shuts the port". Change it with `switchport '
        'port-security maximum <n>`, `violation restrict` or `violation '
        'protect`, and `mac-address sticky`.',
  ),

  NetworkingFact(
    id: 'cdp-defaults',
    title: 'CDP defaults',
    sample: 'is cdp enabled by default',
    requires: [
      ['cdp', 'cisco discovery protocol'],
      ['default', 'defaults', 'by default', 'out of the box', 'enabled', 'on'],
    ],
    answer:
        'Yes. CDP is enabled by default on every Cisco router and switch, on '
        'every interface, and sends an announcement every 60 s with a '
        'hold time of 180 s.\n'
        'LLDP is the multi-vendor equivalent and is off until `lldp run`.\n'
        'See the neighbours with `show cdp neighbors` (device ID, local and '
        'remote port, and the platform) and `show cdp neighbors detail` '
        '(addresses, software version).\n'
        'It is usually turned off toward untrusted networks: `no cdp run` '
        'globally, or `no cdp enable` on one interface. In Packet Tracer, '
        'CDP runs on routers and switches and not between a switch and a PC.',
  ),

  NetworkingFact(
    id: 'pt-2960-ports',
    title: 'Ports on a 2960 switch',
    sample: 'how many ports does a 2960 have',
    requires: [
      ['2960'],
      [
        'port',
        'ports',
        'interface',
        'interfaces',
        'uplink',
        'uplinks',
        'specification',
        'how many',
      ],
      // A question about the model, not a configuration that names it.
      ['what', 'which', 'how many', 'does', 'do', 'did', 'comes with'],
    ],
    // "configure a trunk port on a 2960" names the model as the setting;
    // the subject is the trunk, and its own entry answers.
    excludes: [
      'trunk',
      'configure',
      'config',
      'vlan',
      'vlans',
      'ospf',
      'eigrp',
      'etherchannel',
      'channel',
      'spanning',
      'stp',
      'ssh',
      'security',
      'password',
      'gateway',
      'inter-vlan',
      'intervlan',
      'dhcp',
      'acl',
      'static route',
      'ip address',
    ],
    answer:
        'The **2960-24TT** in Packet Tracer has 24 FastEthernet ports '
        '(Fa0/1 to Fa0/24, 10/100) and 2 GigabitEthernet uplinks (Gi0/1 and '
        'Gi0/2). It is a layer-2 switch: no `ip routing`, so no routing '
        'between VLANs.\n'
        'Check with `show ip interface brief`, or the Config tab > Interface '
        'list.\n'
        'The other switches in the tool:\n'
        '- **3560-24PS**: 24 x 10/100/1000 with PoE + 2 x 1G uplinks - layer '
        '3, supports `ip routing`.\n'
        '- **3650-24PS**: 24 x 1G PoE + uplink slots - layer 3.\n'
        '- **Switch-PT**: a generic switch whose port modules you choose in '
        'the Physical tab; it has no CLI tab.',
  ),

  NetworkingFact(
    id: 'pt-router-ports',
    title: 'Ports on Packet Tracer routers',
    sample: 'what interfaces does a 2911 have',
    requires: [
      ['1941', '2911', '4321', '4331', '2811', '2901', '2921'],
      [
        'port',
        'ports',
        'interface',
        'interfaces',
        'specification',
        'how many',
        'have',
        'has',
      ],
      // A question about the model, not a configuration that names it.
      ['what', 'which', 'how many', 'does', 'do', 'did', 'comes with'],
    ],
    excludes: [
      'configure',
      'config',
      'ospf',
      'eigrp',
      'bgp',
      'nat',
      'dhcp',
      'vlan',
      'trunk',
      'ssh',
      'static route',
      'ip address',
      'serial',
    ],
    answer:
        'The common Packet Tracer routers and what is on them before you add '
        'anything:\n'
        '- **1941**: 2 x GigabitEthernet (Gi0/0, Gi0/1), 2 HWIC slots.\n'
        '- **2911**: 3 x GigabitEthernet (Gi0/0, Gi0/1, Gi0/2), HWIC slots.\n'
        '- **2901**: 2 x GigabitEthernet (Gi0/0, Gi0/1), HWIC slots.\n'
        '- **2921**: 3 x GigabitEthernet (Gi0/0, Gi0/1, Gi0/2), HWIC slots.\n'
        '- **2811**: 2 x FastEthernet (Fa0/0, Fa0/1), WIC slots.\n'
        '- **4321 / 4331** (ISR 4000): 2 x GigabitEthernet (Gi0/0/0 and '
        'Gi0/1/0) plus NIM slots.\n'
        'None of them has a serial port until you add a module (HWIC-2T or '
        'NIM-2T). Check with `show ip interface brief`.',
  ),

  // --- Packet Tracer guides -----------------------------------------------
  NetworkingFact(
    id: 'pt-open-cli',
    title: 'Open the CLI in Packet Tracer',
    sample: 'how do i open the cli in packet tracer',
    requires: [
      [
        'cli',
        'command line',
        'command prompt',
        'terminal',
        'console',
        'commands',
      ],
      [
        'open',
        'access',
        'get to',
        'find',
        'where',
        'go into',
        'enter',
        'use',
        'show me',
        'type',
      ],
      [
        'packet tracer',
        'in pt',
        'click',
        'tab',
        'icon',
        'desktop',
        'workspace',
        'window',
        'drag',
        'button',
        'device',
      ],
    ],
    excludes: [
      'configure',
      'ospf',
      'eigrp',
      'bgp',
      'vlan',
      'dhcp',
      'static route',
      'console cable',
      'console port',
    ],
    priority: 3,
    answer:
        'In Packet Tracer every network device has its own command line:\n'
        '- **Router or switch**: click the device, open the **CLI** tab. '
        'Press Enter if the screen is blank, and type **no** if it asks '
        'whether to enter the initial configuration dialog.\n'
        '- **PC or laptop**: click the device, open **Desktop > Command '
        'Prompt**.\n'
        'The three modes are the same as on real IOS: user EXEC (`Switch>`), '
        'privileged EXEC (`Switch#`, after `enable`) and global '
        'configuration (`Switch(config)#`, after `configure terminal`).\n'
        'A device that is still booting shows nothing in the CLI tab for a '
        'moment; it is ready when the green light on the device stops '
        'blinking.',
  ),

  NetworkingFact(
    id: 'pt-pc-ip',
    title: "Give a PC an IP address",
    sample: 'how do i set a static ip on a pc in packet tracer',
    requires: [
      ['pc', 'laptop', 'computer', 'host', 'end device'],
      ['ip address', 'address', 'ipv4', 'ip config', 'static ip', 'dhcp', 'ip'],
      ['set', 'change', 'give', 'assign', 'put', 'configure', 'enter', 'add'],
      ['packet tracer', 'in pt', 'click', 'desktop', 'tab', 'icon', 'window'],
    ],
    excludes: ['helper', 'relay', 'snooping'],
    priority: 3,
    answer:
        'Click the PC, open **Desktop > IP Configuration**, and either:\n'
        '- **Static**: type the IP address, subnet mask and default gateway. '
        'Packet Tracer fills the mask in from the first octet of the address '
        '(255.0.0.0, 255.255.0.0 or 255.255.255.0) - check it, and change it '
        'if your network uses a different mask.\n'
        '- **DHCP**: select DHCP and the PC asks the server on its network '
        'for an address. That needs a DHCP server on the same network, or a '
        'relay (`ip helper-address`) on the router.\n'
        'The gateway must be the router interface in the PC\'s own subnet, or '
        'the PC can reach its own network and nothing else. To check it, '
        'open Desktop > Command Prompt and run `ipconfig`.',
  ),

  NetworkingFact(
    id: 'pt-simulation',
    title: 'Watch a packet travel',
    sample: 'how do i use simulation mode in packet tracer',
    requires: [
      [
        'simulation',
        'simulate',
        'watch the packet',
        'follow the packet',
        'see the packet',
        'packet travel',
        'packet travels',
        'event list',
        'animation',
        'real-time',
        'realtime',
        'slow motion',
      ],
    ],
    priority: 3,
    answer:
        'Simulation mode shows each packet as it moves:\n'
        '1. Click **Simulation** in the bottom-right corner (beside '
        '**Realtime**). If the window is narrow the buttons hide behind a '
        'small triangle there.\n'
        '2. In the Simulation Panel click **Show All/None**, then tick only '
        'the protocols you want to follow - ICMP for a ping, ARP and HTTP '
        'for a web page. Fewer protocols means fewer events.\n'
        '3. Start the traffic from a PC: Desktop > **Web Browser**, or '
        '**Command Prompt** for ping.\n'
        '4. Click **Capture / Forward** to move one step at a time. Each '
        'event appears in the Event List; click one, then the **Inbound PDU '
        'Details** and **Outbound PDU Details** tabs, to see the headers at '
        'that hop.\n'
        '5. **Auto Capture / Play** runs the steps by itself and **Back** '
        'replays the last one. Click **Realtime** when you are done.\n'
        'A packet that stops at one device is the device to troubleshoot: '
        'open its event and read why it was dropped.',
  ),

  NetworkingFact(
    id: 'pt-add-module',
    title: 'Add a module to a router',
    sample: 'how do i add a module to a router in packet tracer',
    requires: [
      [
        'module',
        'hwic',
        'wic',
        'nim',
        'expansion slot',
        'interface card',
        'network module',
      ],
      ['add', 'insert', 'install', 'attach', 'put', 'fit', 'remove', 'extra'],
    ],
    priority: 3,
    answer:
        'A router in Packet Tracer takes only the modules that fit its slot '
        'type:\n'
        '1. Click the router and open the **Physical** tab.\n'
        '2. Click the power switch to turn the device **off** - a module '
        'cannot be inserted while it is on.\n'
        '3. Drag the module from the list on the left into an empty slot on '
        'the picture.\n'
        '4. Turn the power back **on**. The new interfaces appear in the '
        '**Config** tab and in `show ip interface brief`.\n'
        '5. To remove a module: power off, then drag it back to the left '
        'panel.\n'
        'A module that will not fit needs a slot the router does not have: '
        'the 1941, 2901 and 2911 take HWIC modules (serial, a small Ethernet '
        'switch, a T1 card); the ISR 4321 and 4331 take NIM modules instead.',
  ),

  NetworkingFact(
    id: 'pt-wireless',
    title: 'Set up Wi-Fi in Packet Tracer',
    sample: 'how do i set up wifi in packet tracer',
    requires: [
      [
        'wireless',
        'wi-fi',
        'wifi',
        'ssid',
        'access point',
        'wpa2',
        'wpa2-psk',
        'wrt300n',
        'wpc300n',
        'ap',
      ],
      [
        'packet tracer',
        'in pt',
        'set up',
        'setup',
        'configure',
        'connect',
        'add',
        'join',
      ],
    ],
    excludes: [
      'fail',
      'fails',
      'failed',
      'not working',
      'cannot',
      "can't",
      'cant',
      'slow',
      'drop',
      'range',
      'channel',
      'roam',
      // Controller-based enterprise wireless is its own topic.
      'wlc',
      'controller',
      'lightweight',
      'capwap',
      'flexconnect',
      '9800',
      '3504',
      'survey',
      'coverage',
      'throughput',
      'radius',
      '802.1x',
      'wpa3',
      'enterprise',
    ],
    priority: 3,
    answer:
        'Three pieces, all inside Packet Tracer:\n'
        '1. **The access point.** Use Access Point-PT for a plain AP or a '
        'Linksys WRT300N for a home router. Cable its wired port to the '
        'switch or router.\n'
        '2. **The wireless settings.** Access Point-PT: Config tab > Port 0 '
        '- set the **SSID**, then **WPA2-PSK** and a passphrase of 8 to 63 '
        'characters. WRT300N: GUI tab > **Wireless** (SSID) and **Wireless '
        'Security** (WPA2 Personal, AES, the passphrase).\n'
        '3. **The PC.** Click the PC > **Physical** tab > power it off > drag '
        'the **WPC300N** wireless module into its slot > power on. Then '
        'Desktop > **PC Wireless** > Connect tab: choose the network, type '
        'the passphrase, and the PC gets an address by DHCP.\n'
        'If the PC does not see the network, either the PC has no wireless '
        'module or it is outside the circle drawn around the access point '
        'when the access point is selected - move it closer.',
  ),
  NetworkingFact(
    id: 'pt-ping',
    title: 'Test with ping in Packet Tracer',
    sample: 'how do i ping in packet tracer',
    requires: [
      ['ping', 'simple pdu', 'pdu tool', 'add pdu', 'send a pdu', 'envelope'],
      ['packet tracer', 'in pt', 'tool', 'icon', 'test'],
    ],
    excludes: [
      'fail',
      'fails',
      'failed',
      'failure',
      'not working',
      'cannot',
      "can't",
      'cant',
      'timed out',
      'timeout',
      'unreachable',
      'why',
    ],
    priority: 3,
    answer:
        'Two ways to test reachability:\n'
        '- **Command Prompt**: click a PC > **Desktop > Command Prompt**, '
        'then `ping <address>`. The first request may time out while ARP '
        'resolves - that is normal; ping again.\n'
        '- **Simple PDU**: click the **Add Simple PDU** icon (the closed '
        'envelope in the toolbar on the right), click the source device, '
        'then the destination. The panel in the bottom-right corner shows '
        '**Successful** (green) or **Failed** (red); remove the test with '
        'the red X beside it.\n'
        'In Simulation mode the same PDU shows exactly where it stops. On a '
        'real router or switch the ping is typed in the CLI instead.',
  ),

  NetworkingFact(
    id: 'pt-save',
    title: 'Save in Packet Tracer',
    sample: 'how do i save my work in packet tracer',
    requires: [
      [
        'save',
        'saving',
        'saved',
        'persist',
        'not saved',
        "doesn't remember",
        'does not remember',
        'lost the config',
        'lost my config',
        'lose the config',
        'lost the configuration',
        'forgets the config',
      ],
      [
        'packet tracer',
        'config',
        'configuration',
        'file',
        'lab',
        'work',
        'running',
        'startup',
        'changes',
        'pkt',
      ],
    ],
    priority: 3,
    answer:
        'A lab has two halves, and each is saved separately:\n'
        '- **The topology** (devices and cables): **File > Save** (Ctrl+S) '
        'into a `.pkt` file.\n'
        '- **The configuration typed on each device**: on every router and '
        'switch run `copy running-config startup-config`. Without it the '
        'device keeps its configuration only until Packet Tracer closes or '
        'it is reloaded, and the lab reopens with the cables in place and '
        'the configuration gone. `write memory` (`wr`) does the same.\n'
        'Check with `show startup-config`. An asterisk beside the file name '
        'in the title bar means the .pkt has unsaved changes.\n'
        '`reload` restarts a device, which then loads whatever is in the '
        'startup configuration.',
  ),
  NetworkingFact(
    id: 'pt-reset',
    title: 'Reset a device',
    sample: 'how do i reset a switch to factory defaults',
    requires: [
      [
        'reset',
        'erase',
        'restore',
        'factory reset',
        'factory defaults',
        'wipe',
        'start over',
        'from scratch',
        'back to default',
        'default configuration',
        'clean config',
      ],
      [
        'switch',
        'router',
        'device',
        'config',
        'configuration',
        'packet tracer',
        'lab',
        'ios',
      ],
    ],
    // "Reset the OSPF process" or "clear the ARP cache" resets one thing,
    // not the device.
    excludes: [
      'password recovery',
      'ospf',
      'eigrp',
      'bgp',
      'process',
      'tcp',
      'statistics',
      'counters',
      'crc',
      'interface',
      'configuration register',
      'rommon',
      'ip route',
      'arp',
    ],
    priority: 2,
    answer:
        'To take a switch or router back to an empty configuration:\n'
        '1. `erase startup-config`. On a switch, `delete vlan.dat` as well, '
        'because the VLAN file is stored separately and survives '
        'otherwise.\n'
        '2. `reload`, confirm, and answer the setup question with **no**.\n'
        'The device comes back with hostname `Switch` or `Router`, every '
        'port in VLAN 1, no passwords, and the initial configuration dialog '
        'waiting.\n'
        'In Packet Tracer the quickest way is to delete the device and drag '
        'in a fresh one, or to open the file again without saving.',
  ),

  NetworkingFact(
    id: 'pt-dhcp-server',
    title: 'DHCP server in Packet Tracer',
    sample: 'how do i set up a dhcp server in packet tracer',
    requires: [
      ['dhcp'],
      ['server'],
      // "Add a DHCP server" with no tool named is a change to the plan; the
      // guide is for building one in Packet Tracer.
      ['packet tracer', 'set up', 'setup', 'server-pt', 'services tab'],
    ],
    excludes: [
      'snooping',
      'relay',
      'helper',
      'v6',
      'ipv6',
      'on a router',
      'on the router',
      'router',
    ],
    priority: 4,
    answer:
        'Use a **Server-PT** device:\n'
        '1. Give the server a static address on the clients\' network '
        '(Desktop > IP Configuration).\n'
        '2. Click the server, open **Services > DHCP**.\n'
        '3. Fill the pool: **Default Gateway**, **DNS Server**, **Start IP '
        'Address**, **Subnet Mask**, **Maximum Users**. Then set **Service** '
        'to **On**.\n'
        '4. To serve a second network, change the pool name, click **Add**, '
        'and fill that network\'s values.\n'
        '5. On each PC: Desktop > IP Configuration > **DHCP**. The PC gets '
        'an address within a few seconds.\n'
        'Clients on another network need the router to relay: on the '
        'client-facing interface, `ip helper-address <server>`.\n'
        'The default pool is called **serverPool** and is usually the one '
        'to edit. If clients stay on 0.0.0.0, the service is still Off or '
        'the pool does not match the clients\' network.',
  ),

  NetworkingFact(
    id: 'pt-server-services',
    title: 'Web, DNS and email servers in Packet Tracer',
    sample: 'how do i make a web server in packet tracer',
    requires: [
      ['server'],
      ['http', 'https', 'web', 'dns', 'email', 'ftp', 'services'],
      ['packet tracer', 'set up', 'setup', 'server-pt', 'services tab'],
    ],
    excludes: ['dhcp', 'router', 'dhcp server'],
    priority: 3,
    answer:
        'A **Server-PT** runs several services at once, all under the '
        '**Services** tab:\n'
        '- **HTTP/HTTPS**: set Service to **On**. The page is the server\'s '
        'index.html, edited in Desktop > Text Editor. From a PC, open '
        'Desktop > **Web Browser** and type the server\'s address or name.\n'
        '- **DNS**: set Service **On**, type a **Name** and an **Address**, '
        'and click **Add**. PCs need the server\'s address as their DNS '
        'server - by hand, or from the DHCP pool.\n'
        '- **EMAIL**: create the user accounts on the Email service tab, and '
        'put the same server address and those accounts into each PC '
        '(Desktop > Email Client).\n'
        'Test from a PC: `nslookup <name>` and `ping <address>` in the '
        'Command Prompt, or the Web Browser for HTTP.',
  ),

  NetworkingFact(
    id: 'pt-initial-dialog',
    title: 'The initial configuration dialog',
    sample:
        'what do i type when a router asks about the initial '
        'configuration dialog',
    requires: [
      [
        'initial configuration dialog',
        'would you like to enter the initial',
        'setup dialog',
        'configuration dialog',
        'initial setup',
        'guided setup',
      ],
    ],
    priority: 4,
    answer:
        'Type **no** and press Enter. That question is IOS asking whether '
        'to run its guided setup script, and it appears on a router with no '
        'startup configuration:\n'
        '- **yes** walks through a questionnaire and writes a basic '
        'configuration; useful once, never in a lab you want to build by '
        'commands.\n'
        '- **no** drops you at the `Router>` prompt, where `enable` then '
        '`configure terminal` starts real configuration.\n'
        'In Packet Tracer it appears the first time a router is opened and '
        'after `erase startup-config` + `reload`. Switches do not ask.',
  ),

  NetworkingFact(
    id: 'pt-serial',
    title: 'Connect two routers with serial',
    sample: 'how do i connect two routers with a serial cable in packet tracer',
    requires: [
      ['serial'],
      [
        'connect',
        'cable',
        'clock rate',
        'dce',
        'dte',
        'module',
        'wic',
        'hwic',
        'two routers',
        'between routers',
      ],
    ],
    excludes: [
      'fail',
      'fails',
      'failed',
      'not working',
      'down',
      'cannot',
      "can't",
      'cant',
    ],
    priority: 4,
    answer:
        'A serial link needs the right module and the right cable:\n'
        '1. The Packet Tracer routers have no serial port by default. On '
        'each router: **Physical** tab > power off > drag in an **HWIC-2T** '
        '> power on.\n'
        '2. Choose the **Serial DCE** cable (the lightning-bolt icon with '
        'the small clock), click one router and pick **Serial0/x/x**, then '
        'click the other router.\n'
        '3. The end with the clock symbol is DCE. On that interface: '
        '`ip address <address> <mask>`, `clock rate 64000`, `no shutdown`. '
        'On the other end: the address and `no shutdown`.\n'
        '4. Check with `show controllers serial0/x/x` (it says DCE or DTE) '
        'and `show ip interface brief`. The line protocol comes up only '
        'when both ends are configured.\n'
        'Without the clock rate the interface shows up/down.',
  ),

  NetworkingFact(
    id: 'pt-notes',
    title: 'Add notes and labels',
    sample: 'how do i add a note in packet tracer',
    requires: [
      [
        'note',
        'notes',
        'text',
        'label',
        'labels',
        'annotation',
        'annotate',
        'rename',
        'name a device',
        'name devices',
        'comment',
      ],
      [
        'add',
        'put',
        'insert',
        'write',
        'place',
        'display',
        'show',
        'hide',
        'change',
        'packet tracer',
      ],
    ],
    priority: 3,
    answer:
        'Packet Tracer has three ways to write on the workspace:\n'
        '- **A note**: click the **Place Note** icon in the top toolbar (a '
        'note symbol) or press **N**, then click on the background and type. '
        'Press Esc to finish.\n'
        '- **A device name**: click the name under a device with the Select '
        'tool and type. That changes the label only; `hostname` in the CLI '
        'changes the name the device itself uses.\n'
        '- **Port labels** (the interface under each cable end): click a '
        'device > **Config** tab > tick **Show Port Labels**; Options > '
        'Preferences has a box to show them everywhere.\n'
        'Notes are saved in the `.pkt` file, not in the device '
        'configuration.',
  ),

  NetworkingFact(
    id: 'pt-delete',
    title: 'Delete a cable or device',
    sample: 'how do i delete a cable in packet tracer',
    requires: [
      ['cable', 'connection', 'wire', 'link'],
      ['delete', 'remove', 'undo', 'disconnect', 'erase'],
      ['packet tracer', 'in pt', 'tool', 'icon'],
    ],
    priority: 3,
    answer:
        'Click the **Delete** tool (the red **X** in the top toolbar), then '
        'click the cable or the device. **Ctrl+Z** undoes the last action. '
        'Click the **Select** tool (the arrow) to stop deleting.\n'
        'Deleting a device removes its cables and its configuration; '
        'deleting a cable leaves both configurations in place, so the '
        'interfaces go down but keep their addresses.',
  ),

  NetworkingFact(
    id: 'pt-workspaces',
    title: 'Logical and Physical workspaces',
    sample:
        'what is the difference between the logical and physical '
        'workspace in packet tracer',
    requires: [
      [
        'logical',
        'physical workspace',
        'physical view',
        'physical window',
        'workspaces',
        'workspace',
      ],
      [
        'difference',
        'what is',
        'mean',
        'vs',
        'between',
        'workspace',
        'view',
        'use',
      ],
    ],
    excludes: ['logical address', 'physical address', 'mac address'],
    priority: 3,
    answer:
        'Packet Tracer has two workspaces, switched by the **Logical** and '
        '**Physical** buttons at the top of the workspace:\n'
        '- **Logical**: the default. Devices as icons with every cable, '
        'address and configuration visible - where a lab is built and '
        'tested.\n'
        '- **Physical**: the same network laid out as a building with wiring '
        'closets and racks. It is where devices are moved into racks and '
        'where distances between them are set, which matter for wireless '
        'range.\n'
        'Inside a device window the **Physical** tab is a third thing: it '
        'shows the chassis and its slots, where modules are added or '
        'removed. The **Config** tab and the **CLI** tab are where the '
        'configuration lives.',
  ),
];
