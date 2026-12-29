part of 'networking_catalog.dart';

/// The devices themselves.
///
/// The rest of the corpus is written for engineers: it assumes a router, a
/// switch and a hub are understood and goes on from there. The first
/// questions a student asks are exactly about those - "what are routers",
/// "difference between a hub and a switch", "is a switch layer 2 or 3" - and
/// none of them could reach an entry, because "router" and "switch" are
/// words every other entry uses.
///
/// So these entries are not selected by their aliases. [DevicePrimer] reads
/// the shape of the question (a definition or a comparison about devices and
/// nothing technical) and names the entry; the aliases exist for the
/// retrieval index and for the comparison layer. The names are deliberately
/// not the bare device noun: a bare "router" alias would win the
/// longest-alias contest in thousands of questions that are about something
/// else.
const _foundationTopics = <NetworkTech>[
  NetworkTech(
    id: 'router-basics',
    name: 'Router basics',
    aliases: [
      'router basics',
      'what is a router',
      'what is router',
      'routers explained',
      'router definition',
      'function of a router',
    ],
    summary:
        'A router connects different networks and forwards packets between '
        'them by destination IP address, choosing the best route from its '
        'routing table for every packet.',
    mechanism:
        'Each router interface sits in its own network with its own address, '
        'and that address is the default gateway for the hosts there. A '
        'packet arrives; the router drops the incoming Ethernet frame, looks '
        'the destination IP up in the routing table (the longest matching '
        'prefix wins), decrements the TTL by one and discards the packet at '
        'zero, then builds a fresh frame for the next hop - ARP finds that '
        'next hop\'s MAC address. Every router that forwards the packet '
        'repeats the decision, which is why one missing return route '
        'anywhere breaks the conversation in one direction.',
    whenToUse:
        'Whenever two networks with different address ranges must talk: LAN '
        'to WAN, VLAN to VLAN, site to internet. One router with two '
        'interfaces, or a layer-3 switch, is enough for a small lab.',
    tradeoffs:
        'A router does not forward broadcasts. That keeps each network\'s '
        'chatter to itself, but it also means services that rely on '
        'broadcasts - DHCP, neighbour discovery - need a relay or a gateway '
        'to cross it. Every hop adds a little delay and one more place for a '
        'route to be missing.',
    commands:
        'interface g0/0\n'
        ' ip address 192.168.1.1 255.255.255.0\n'
        ' no shutdown\n'
        '!\n'
        'interface g0/1\n'
        ' ip address 10.0.0.1 255.255.255.252\n'
        ' no shutdown\n'
        '!\n'
        'ip route 0.0.0.0 0.0.0.0 10.0.0.2',
    verify:
        'show ip interface brief (addresses and up/down), show ip route (the '
        'table being used), show ip protocols (which routing protocols run).',
    pitfalls:
        'An interface left in shutdown shows administratively down. Hosts with '
        'no default gateway reach their own subnet and nothing else. A route '
        'to the remote network on one router and no route back on the other, '
        'so pings go out and never return.',
    facts: {
      'Layer': '3 (network layer)',
      'Decision per packet': 'destination IP address',
      'Breaks up': 'broadcast domains',
      'Route installation':
          'prefer the winning route source for each exact prefix',
      'Forwarding lookup': 'longest installed matching prefix',
    },
  ),
  NetworkTech(
    id: 'switch-basics',
    name: 'Switch basics',
    aliases: [
      'switch basics',
      'what is a switch',
      'switches explained',
      'switch definition',
      'function of a switch',
      'how does a switch work',
    ],
    summary:
        'A switch connects devices inside one network and forwards Ethernet '
        'frames by MAC address, sending each frame only out of the port where '
        'that destination MAC address lives.',
    mechanism:
        'The switch learns. Every frame that arrives carries a source MAC, '
        'and the switch records that MAC with the incoming port in its MAC '
        'address table. A frame to a MAC already in the table leaves through '
        'that one port only. A frame to a MAC not learned yet - and every '
        'broadcast or multicast - is flooded out of every other port in the '
        'same VLAN. Learned entries age out after 5 minutes without being '
        'seen. Each port is its own collision domain, so devices can send at '
        'the same time; all ports in a VLAN still share one broadcast domain.',
    whenToUse:
        'Anywhere several devices share one LAN: PCs, printers, servers, '
        'access points, and the uplink to a router or another switch.',
    tradeoffs:
        'A switch forwards frames, not packets: it cannot move traffic '
        'between two IP networks - that is a router\'s or a layer-3 switch\'s '
        'job. And without loop protection such as spanning tree, two cables '
        'between the same two switches will bring the network down.',
    commands:
        'enable\n'
        'show mac address-table\n'
        '!\n'
        'interface fa0/1\n'
        ' switchport mode access\n'
        ' switchport access vlan 10\n'
        '!\n'
        'spanning-tree mode rapid-pvst',
    verify:
        'show mac address-table (learned MACs and their ports), show '
        'interfaces status (state, speed, duplex, VLAN), show vlan brief '
        '(which ports are in which VLAN).',
    pitfalls:
        'Two switches joined by two cables without spanning tree or an '
        'EtherChannel: a broadcast loop. A PC in a different access VLAN '
        'from its gateway, so the gateway is never reachable. Speed or '
        'duplex forced on one end only.',
    facts: {
      'Layer': '2 (data link layer)',
      'Decision per frame': 'destination MAC address',
      'Breaks up': 'collision domains - one per port',
      'Keeps together': 'one broadcast domain per VLAN',
      'MAC table timeout': '300 s',
    },
  ),
  NetworkTech(
    id: 'hub-vs-switch',
    name: 'Hub, bridge and switch',
    aliases: [
      'hub vs switch',
      'hub and switch',
      'hub and a switch',
      'difference between a hub and a switch',
      'what is a hub',
      'what is a bridge',
    ],
    summary:
        'A hub repeats everything it hears out of every other port; a bridge '
        'and a switch forward by MAC address, only to the port that needs it. '
        'A switch is a multi-port bridge with one collision domain per port.',
    mechanism:
        'A hub is electrical: it repeats the signal, so all devices share one '
        'collision domain, must take turns (CSMA/CD), and see each other\'s '
        'traffic. A bridge learns which MAC addresses live on each of its few '
        'ports and forwards frames only where needed, in software. A switch '
        'does the same in hardware across many ports at once: every port is '
        'its own collision domain with full duplex, while broadcasts still '
        'reach every port. All three keep devices in one broadcast domain; '
        'only a router separates those.',
    whenToUse:
        'Hubs exist for teaching and for old listening labs; bridges are '
        'history. Use a switch for any shared LAN, and a router or a layer-3 '
        'switch when traffic has to leave that LAN.',
    tradeoffs:
        'Moving from a hub to a switch removes collisions and stops hosts '
        'seeing one another\'s unicast traffic, but broadcasts and the loop '
        'danger remain. Moving from a switch to a router removes broadcasts '
        'and adds configuration.',
    commands: '',
    verify:
        'On a switch: show mac address-table to watch it learn, and show '
        'interfaces counters errors to see a hub-style collision problem '
        'disappear.',
    pitfalls:
        'Calling a home "router" a router: it is a switch, a router, a '
        'wireless access point and often a modem in one box. Expecting a '
        'switch to block broadcasts - that needs a VLAN or a router.',
    facts: {
      'Hub': 'layer 1, one collision domain, one broadcast domain',
      'Bridge / switch':
          'layer 2, one collision domain per port, one broadcast domain',
      'Router': 'layer 3, one collision and one broadcast domain per interface',
      'Privacy':
          'a switch hides unicast between other hosts; a hub hides '
          'nothing',
    },
  ),
  NetworkTech(
    id: 'router-vs-switch',
    name: 'Router vs switch',
    aliases: [
      'router vs switch',
      'router and switch',
      'routers and switches',
      'difference between a router and a switch',
      'router and a switch',
      'hub switch router',
      'hub vs switch vs router',
      'hub and switch and router',
    ],
    summary:
        'A hub repeats every frame to every port (one collision domain); a '
        'switch connects devices that belong to the same network and '
        'forwards by MAC address; a router connects different networks and '
        'forwards by IP address.',
    mechanism:
        'A switch reads the frame: source MAC to learn, destination MAC to '
        'choose a port, VLAN to decide who is in the same broadcast domain. '
        'It does not touch the IP packet inside, and it does not ask whether '
        'the destination is local, because everything it forwards to is. A '
        'router receives the whole frame addressed to its own MAC, reads the '
        'destination IP, chooses a route, and builds a new frame to the next '
        'hop. The switch works at layer 2, the router at layer 3; a layer-3 '
        'switch does both - switching inside a VLAN and routing between '
        'VLANs.',
    whenToUse:
        'A switch for every group of devices in one subnet; a router or a '
        'layer-3 switch for every boundary between subnets, and for the edge '
        'to the internet.',
    tradeoffs:
        'Switches are simple and fast and need almost no configuration, but '
        'cannot separate networks. Routers separate networks, contain '
        'broadcasts and can filter with ACLs, but every interface needs an '
        'address and every destination needs a route.',
    commands:
        '! Switch port to a host\n'
        'interface fa0/1\n'
        ' switchport mode access\n'
        '!\n'
        '! Router interface to that LAN\n'
        'interface g0/0\n'
        ' ip address 192.168.1.1 255.255.255.0\n'
        ' no shutdown',
    verify:
        'On a switch: show mac address-table. On a router: show ip route. The '
        'first lists MACs and ports, the second lists networks and next hops '
        '- that difference is the whole distinction.',
    pitfalls:
        'Plugging two subnets into one switch with no router and expecting '
        'them to talk: same broadcast domain, different networks, ARP still '
        'works but nothing routes. Giving a host a gateway address that is '
        'on a different subnet.',
    facts: {
      'Switch': 'layer 2, forwards frames by MAC address',
      'Router': 'layer 3, forwards packets by IP address',
      'Switch connects': 'devices in one network',
      'Router connects': 'two or more networks',
      'Layer-3 switch': 'does both',
    },
  ),
  NetworkTech(
    id: 'modem-vs-router',
    name: 'Modem vs router',
    aliases: [
      'modem vs router',
      'modem and router',
      'what is a modem',
      'difference between a modem and a router',
      'modem definition',
    ],
    summary:
        'A modem speaks the ISP\'s line - cable, DSL, fibre - and turns it '
        'into Ethernet; a router connects networks, and in a home it shares '
        'one public address among many devices with NAT.',
    mechanism:
        'The line into a building carries a signal the ISP understands '
        '(DOCSIS, DSL, PON), not Ethernet. The modem terminates that signal '
        'and presents one Ethernet connection, usually with one public '
        'address. The router takes it from there: a WAN address on one side, '
        'a private LAN such as 192.168.1.0/24 on the other, DHCP for the '
        'hosts, and NAT so all of them share the WAN address. Many devices '
        'sold as routers combine all of this, plus a wireless access point '
        'and a switch, in one box.',
    whenToUse:
        'A modem wherever the ISP\'s line has to become Ethernet; a router '
        'wherever more than one device, or more than one network, uses that '
        'connection. A lab has no modem: in Packet Tracer the Cloud or the '
        'ISP router plays that role.',
    tradeoffs:
        'A modem alone gives one device one address and no protection. A '
        'router adds addressing, NAT and a basic firewall, but adds another '
        'layer to troubleshoot: "no internet" has to be split into modem '
        'line, router WAN, and LAN.',
    commands: '',
    verify:
        'Home network: check the modem\'s lights for line/sync, then the '
        'router\'s WAN address and its default route. In a lab: show ip '
        'interface brief on the router, then ping from the ISP side inward.',
    pitfalls:
        'Two devices doing NAT one behind the other (double NAT), which '
        'breaks port forwarding and some games and VPNs. A router with a '
        'private WAN address it should not have, because the modem is really '
        'a modem-router.',
    facts: {
      'Modem': 'layer 1 - the ISP line',
      'Router': 'layer 3 - between the WAN and the LAN',
      'Home "router"': 'router + switch + access point, sometimes a modem too',
      'Modem-router in bridge mode': 'acts as a plain modem',
    },
  ),
  NetworkTech(
    id: 'switch-l2-l3',
    name: 'Layer 2 and layer 3 switches',
    aliases: [
      'layer 2 switch',
      'layer 3 switch',
      'layer-3 switch',
      'layer 2 vs layer 3 switch',
      'is a switch layer 2 or layer 3',
    ],
    summary:
        'A layer-2 switch forwards frames by MAC address inside a VLAN; a '
        'layer-3 switch can also route between VLANs, because its VLAN '
        'interfaces have IP addresses and it keeps a routing table.',
    mechanism:
        'On a layer-2 switch, hosts in VLAN 10 and VLAN 20 can only talk '
        'through a router: a trunk to a router-on-a-stick, or one router '
        'interface per VLAN. On a layer-3 switch, `ip routing` turns on '
        'routing, each `interface vlan <n>` gets an IP address and becomes '
        'that VLAN\'s gateway, and the switch routes between them without '
        'the traffic leaving the box. Most managed access switches are layer '
        '2; most distribution and core switches are layer 3.',
    whenToUse:
        'Layer 2 at the access layer where hosts connect. Layer 3 wherever '
        'VLANs meet, and for inter-VLAN routing in a lab that would '
        'otherwise need a router.',
    tradeoffs:
        'A layer-3 switch routes far faster than a router-on-a-stick and '
        'saves a device, but it brings routing configuration into the '
        'switch: addressing, `ip routing`, and sometimes a routing protocol. '
        'In Packet Tracer a 2960 is layer 2 only; a 3560 or 3650 does both.',
    commands:
        'ip routing\n'
        '!\n'
        'interface vlan 10\n'
        ' ip address 10.0.10.1 255.255.255.0\n'
        ' no shutdown\n'
        '!\n'
        'interface vlan 20\n'
        ' ip address 10.0.20.1 255.255.255.0\n'
        ' no shutdown',
    verify:
        'show ip route (connected routes for the VLAN interfaces appear only '
        'with routing on), show ip interface brief | include Vlan.',
    pitfalls:
        'Forgetting `ip routing`, so the VLAN interfaces are up but nothing '
        'routes between them. A host whose default gateway still points at '
        'the old router instead of the VLAN interface. A trunk that does not '
        'carry both VLANs.',
    facts: {
      'Layer-2 switch':
          'forwarding by MAC address, one broadcast domain per VLAN',
      'Layer-3 switch': 'the same, plus routing between VLAN interfaces',
      'Packet Tracer': '2960 = layer 2; 3560 and 3650 = layer 3',
      'Needed': 'ip routing, plus an address on each VLAN interface',
    },
  ),
  NetworkTech(
    id: 'collision-broadcast-domains',
    name: 'Collision and broadcast domains',
    aliases: [
      'collision domain',
      'broadcast domain',
      'collision domains',
      'broadcast domains',
    ],
    summary:
        'A collision domain is the set of devices whose frames can collide on '
        'the same wire; a broadcast domain is the set of devices that receive '
        'each other\'s broadcasts.',
    mechanism:
        'On a hub every port shares one collision domain, so two devices '
        'sending at once collide and back off (CSMA/CD). A switch gives every '
        'port its own collision domain and, in full duplex, collisions cannot '
        'happen at all. Broadcasts are different: every device in the same '
        'VLAN receives them, however many switches sit in between, and only a '
        'router or a layer-3 switch stops them, because a router does not '
        'forward a broadcast into another network. Counting for an exam: a '
        'switch or bridge adds one collision domain per port and no broadcast '
        'domain; a router adds one of each per interface; a hub adds neither.',
    whenToUse:
        'To predict what a fault affects. A collision-domain problem is local '
        'to one link; a broadcast-domain problem - a storm, an ARP flood - '
        'hits a whole VLAN.',
    tradeoffs:
        'Smaller broadcast domains mean fewer hosts disturbed by broadcasts, '
        'but each boundary needs a router or a VLAN interface and its own '
        'subnet.',
    commands:
        'show interfaces counters errors   ! collisions and late collisions\n'
        'show vlan brief                   ! the VLAN of each port',
    verify:
        'show interfaces status for the VLAN of each port; a broadcast storm '
        'shows as flat 100% utilisation on every port in that VLAN.',
    pitfalls:
        'Assuming a switch separates broadcasts - it does not, unless the '
        'ports are in different VLANs. Assuming full duplex on a link where '
        'one end was left on half.',
    facts: {
      'Hub': '+0 collision domains, +0 broadcast domains',
      'Switch or bridge, n ports': '+n collision domains, +0 broadcast domains',
      'Router, n interfaces': '+n collision domains, +n broadcast domains',
    },
  ),
  NetworkTech(
    id: 'ip-ttl',
    name: 'TTL and the IP header',
    aliases: ['ttl', 'time to live', 'ip header', 'hop limit'],
    summary:
        'TTL (time to live) is a counter in every IP packet header that each '
        'router reduces by one; at zero the packet is dropped and ICMP Time '
        'Exceeded goes back - which stops packets looping for ever and is '
        'what traceroute uses.',
    mechanism:
        'The sender sets TTL (64 on Linux and macOS, 128 on Windows, 255 on '
        'many network devices). Every router that forwards the packet '
        'subtracts one. At zero the packet is dropped and ICMP "time exceeded '
        'in transit" is sent to the source, so a routing loop kills each '
        'packet after at most TTL hops. Traceroute sends probes with TTL 1, '
        '2, 3 and so on and reads the time-exceeded replies to list the hops. '
        'Around TTL in the 20-byte header: version, header length, ToS/DSCP '
        'byte, total length, identifier, flags and fragment offset, protocol '
        '(1 ICMP, 6 TCP, 17 UDP, 89 OSPF), header checksum, source address '
        'and destination address.',
    whenToUse:
        'When a destination is many hops away, when a tunnel adds overhead, '
        'or when traceroute shows stars: a star is a device that stayed '
        'silent, not an unreachable one.',
    tradeoffs:
        'A low TTL is cheap loop protection and also a limit: a path longer '
        'than the TTL fails silently, which is rare on the internet and real '
        'on stacks of tunnels.',
    commands:
        'Windows: tracert 8.8.8.8\n'
        'Linux / macOS: traceroute 8.8.8.8\n'
        '! The TTL in a ping reply, subtracted from the sender\'s start '
        'value, is the hop count.',
    verify:
        'ping <host> shows the returning TTL; traceroute <host> shows each '
        'hop with its round-trip time.',
    pitfalls:
        'Reading "TTL expired in transit" as a timeout: the packet did reach '
        'a router, and that router dropped it on purpose. Confusing the IP '
        'TTL with a DNS record TTL - same name, unrelated job.',
    facts: {
      'Default TTL':
          '64 on Linux and macOS, 128 on Windows, 255 on many routers',
      'Protocol numbers': '1 ICMP, 6 TCP, 17 UDP, 89 OSPF',
      'At TTL 0': 'dropped, ICMP Time Exceeded sent back',
      'Minimum header': '20 bytes',
    },
  ),
  NetworkTech(
    id: 'packet-journey',
    name: 'What happens when you open a website',
    aliases: [
      'what happens when i open a website',
      'what happens when you open a website',
      'what happens when i type a url',
      'what happens when you type a url',
      'open a website',
      'visit a website',
      'packet journey',
      'what happens when you type a website',
    ],
    summary:
        'Opening a web page is six steps in order - DNS, ARP for the gateway, '
        'the TCP handshake, TLS, the HTTP request, the response - and each '
        'one is a failure point with its own symptom.',
    mechanism:
        '1. DNS: the PC asks its configured DNS server for the name and gets '
        'an IP address. 2. The PC sees the address is outside its own subnet, '
        'so the packet goes to its default gateway; if the gateway\'s MAC is '
        'not known yet, the PC ARPs for it first. 3. The PC opens a TCP '
        'connection to port 80 or 443: SYN, SYN-ACK, ACK. 4. On 443 a TLS '
        'handshake checks the certificate and agrees on keys. 5. The browser '
        'sends the HTTP request; the routers along the way forward it by '
        'destination IP. 6. The server answers, and every response comes '
        'back the same way - which needs a return route on every router. Each '
        'step depends on the one before it, so troubleshoot in this order '
        'and stop at the first one that fails.',
    whenToUse:
        'As the mental model behind "no internet", "the page will not load" '
        'and "works by IP but not by name".',
    tradeoffs:
        'Six steps means six places to break, and also six tests that each '
        'rule out everything below them.',
    commands:
        'ipconfig /all                  ! address, mask, gateway, DNS server\n'
        'nslookup example.com           ! step 1\n'
        'arp -a                         ! step 2: the gateway in the ARP table\n'
        'ping 8.8.8.8                   ! routing to the internet\n'
        'ping example.com               ! DNS plus routing\n'
        'curl -v https://example.com    ! steps 3 to 5',
    verify:
        'On the PC: ipconfig /all, then nslookup, then ping by IP and by '
        'name. On the router: show ip route and show ip nat translations.',
    pitfalls:
        'A gateway that is reachable but has no route out. A DNS server '
        'configured that is itself unreachable. A missing return route on the '
        'far router, so the request goes and the answer never comes back.',
  ),
  NetworkTech(
    id: 'ip-sla',
    name: 'IP SLA',
    aliases: [
      'ip sla',
      'ip sla configuration',
      'configure ip sla',
      'ip sla icmp-echo',
      'ip sla probe',
      'ip sla tracker',
      'ip sla monitor',
      'ip sla operation',
      'icmp-echo',
      'udp jitter',
      'sla responder',
    ],
    summary:
        'IP SLA is a router feature that generates test traffic - ping, '
        'jitter, a TCP connect, an HTTP fetch - on a schedule, measures the '
        'reply, and hands the result to another feature that acts on it: a '
        'tracked static route, HSRP, or policy-based routing failover.',
    mechanism:
        'Each probe is an operation with a number. An icmp-echo operation '
        'pings a target and records round-trip time, timeouts and failures; '
        'a udp-jitter operation sends RTP-like packets to an IP SLA responder '
        'and reports jitter, loss and one-way delay; tcp-connect and http '
        'operations test a service. `ip sla schedule <n> start-time now life '
        'forever` runs it continuously. A `track` object watches the '
        'operation and is up while the probe succeeds, and `ip route ... '
        'track <n>`, `standby <n> track <n>` or a route map\'s `set ip '
        'next-hop verify-availability` act when it goes down.',
    whenToUse:
        'Wherever failover should depend on reachability rather than on an '
        'interface state: a static route withdrawn when the next hop stops '
        'answering, HSRP that preempts when the ISP is down, or a jitter '
        'measurement before a voice rollout.',
    tradeoffs:
        'The probes are tiny but constant, and a jitter measurement needs a '
        'responder on the far router. One missed ping is not a failure - the '
        'thresholds decide - and too tight a threshold makes a working link '
        'flap. Packet Tracer\'s routers do not take these commands; it is a '
        'GNS3 or real-gear feature.',
    commands:
        'ip sla 1\n'
        ' icmp-echo 8.8.8.8 source-interface Loopback0\n'
        ' frequency 60000\n'
        ' timeout 5000\n'
        '!\n'
        'ip sla schedule 1 start-time now life forever\n'
        '!\n'
        'track 1 ip sla 1 reachability\n'
        '!\n'
        'ip route 0.0.0.0 0.0.0.0 203.0.113.1 track 1',
    verify:
        'show ip sla statistics (successes, failures and the latest RTT), '
        'show ip sla configuration, show track.',
    pitfalls:
        'Forgetting the schedule: the operation exists and never runs. A '
        'frequency lower than the timeout, so probes overlap. Tracking an '
        'interface that stays up while the far end is dead - which is the '
        'case IP SLA exists for.',
    facts: {
      'Default frequency': '60 s (60000 ms)',
      'Default timeout': '5000 ms',
      'Probes': 'icmp-echo, udp-jitter, tcp-connect, http, dns',
      'Used with': 'track objects -> static routes, HSRP/VRRP, PBR',
    },
  ),
  NetworkTech(
    id: 'vlan-hopping',
    name: 'VLAN hopping',
    aliases: [
      'vlan hopping',
      'vlan hop',
      'vlan jumping',
      'switch spoofing',
      'double tagging',
      'double-tagged',
    ],
    summary:
        'VLAN hopping is an attack in which a host on one access VLAN sends '
        'traffic that arrives in a VLAN it should never reach. Two ways: '
        'switch spoofing, where the host talks a switch into making its port '
        'a trunk, and double tagging, where two 802.1Q tags are nested and '
        'only the outer one is stripped.',
    mechanism:
        'Switch spoofing: with DTP (Dynamic Trunking Protocol) left on, a '
        'host that speaks DTP can negotiate a trunk on what should be an '
        'access port, then send frames tagged for any VLAN the trunk carries. '
        'Double tagging: the attacker sends a frame with an outer tag equal '
        'to the native VLAN and an inner tag for the target VLAN. The native '
        'VLAN is untagged on trunks, so the first switch strips only the '
        'outer tag; the inner one survives that hop and a downstream switch '
        'forwards the frame into the victim VLAN. It works only toward the '
        'native VLAN and only across two switches, which is why changing the '
        'native VLAN stops it.',
    whenToUse:
        'Hardening any switch with access ports that reach untrusted devices: '
        'classrooms, guest networks, user desks.',
    tradeoffs:
        'The defences cost nothing and turn off features few networks use '
        '(DTP, VLAN 1), but a native-VLAN change has to match on both ends '
        'of every trunk.',
    commands:
        'interface range fa0/1 - 24\n'
        ' switchport mode access\n'
        ' switchport nonegotiate\n'
        ' switchport access vlan 10\n'
        '!\n'
        'vlan 999\n'
        ' name UNUSED\n'
        '!\n'
        'interface gi0/1\n'
        ' switchport trunk native vlan 999\n'
        ' switchport trunk allowed vlan 10,20,999',
    verify:
        'show interfaces fa0/1 switchport - Operational Mode must read '
        'static access and Negotiation of Trunking Off. show interfaces '
        'trunk - the native VLAN of every trunk.',
    pitfalls:
        'Leaving VLAN 1 as the native VLAN. Leaving DTP on, so an access port '
        'left in its default dynamic mode becomes a trunk when it hears DTP. '
        'A native VLAN changed on one end of a trunk only.',
    facts: {
      'Switch spoofing': 'the host negotiates a trunk with DTP',
      'Double tagging': 'two 802.1Q tags and the untagged native VLAN',
      'Defence':
          'access mode + nonegotiate, an unused native VLAN, never VLAN 1',
      'Beside it': 'DHCP snooping, Dynamic ARP Inspection, port security',
    },
  ),
];

/// Names the foundation entry for a plain question about a device.
///
/// "What are routers", "difference between a hub and a switch", "is a switch
/// layer 2 or 3", "routers and switches" - these are answered from
/// [_foundationTopics]. The question has to be about the devices and little
/// else: a definition, a comparison or a function, and no protocol or
/// feature word. The moment one appears ("what is a router that runs OSPF",
/// "which router should I buy") another layer has the better answer, and
/// this returns null.
class DevicePrimer {
  const DevicePrimer._();

  /// A question about what a device is or does.
  static final RegExp _shape = RegExp(
    r'\b(?:what|whats|what.s|define|definition|meaning|means?|explain|'
    r'tell me|describe|difference|differ|compare|compared|versus|vs|'
    r'pros and cons|advantages?|disadvantages?|about|types?|kinds?|'
    r'categories|roles?)\b|'
    r'how\s+(?:does|do)\s+(?:a\s+|an\s+|the\s+)?[\w\s]{0,30}?(?:work|works)',
  );

  /// A word that makes the question about a technology, a purchase or a
  /// procedure. The devices are then only the setting.
  static final RegExp _technical = RegExp(
    r'\b(?:ospf|eigrp|bgp|rip|isis|vlans?|trunks?|stp|spanning|dhcp|dns|'
    r'nat|pat|vpn|subnets?|subnetting|mask|cidr|ipv[46]|ips?|tcp|udp|'
    r'ftp|https?|ssh|telnet|routes?|routing|static|wan|man|storage|'
    r'stack|stackable|core|distribution|access|multilayer|'
    r'wireless|wi-?fi|wlan|802\.11|cellular|[45]g|lte|voip|qos|poe|'
    r'firewall|ips?|mpls|sd-?wan|cloud|virtual|vrf|gre|dmvpn|console|'
    r'config|configs|configure|configuration|command|commands|cli|password|'
    r'enable|setup|install|connect|connects|connecting|cable|cables|'
    r'crossover|serial|ethernet|fiber|fibre|buy|price|cost|cheap|best|'
    r'recommend|recommendation|should|choose|pick|need|home|office|'
    r'business|enterprise|industrial|iot|modular|fixed|ports?|gigabit|'
    r'fastethernet|model|models|series|catalyst|isr|[1-4]\d{3}|'
    r'packet tracer|gns3|simulator|emulator|internet|modem-router|'
    r'hub and spoke|hub-and-spoke|usb hub|hub site|hub router)\b',
  );

  static final RegExp _router = RegExp(r'\brouters?\b');
  static final RegExp _switch = RegExp(r'\bswitch(?:es)?\b');
  static final RegExp _hub = RegExp(r'\bhubs?\b');
  static final RegExp _bridge = RegExp(r'\bbridges?\b');
  static final RegExp _modem = RegExp(r'\bmodems?\b');
  static final RegExp _layer = RegExp(r'\blayers?\s*(?:2|3|two|three)\b');

  /// "Bridge mode" is what a modem-router is put into, not a layer-2 bridge.
  static final RegExp _bridgeMode = RegExp(
    r'\bbridge (?:mode|group|domain)\b|\bbridged\b',
  );

  /// The device words and the glue between them, for a message that is only
  /// a list of devices ("routers and switches").
  static final RegExp _glue = RegExp(
    r'\b(?:and|or|the|a|an|is|are|vs|versus|between|difference|what|about|of|'
    r'tell me|explain)\b',
  );

  static final RegExp _punctuation = RegExp(r'^[?!.,\s]*$');

  static NetworkTech? _entry(String id) =>
      _foundationTopics.where((t) => t.id == id).firstOrNull;

  /// The question each foundation entry is the answer to, for a chip the
  /// user can tap when the entry is offered as the nearest ground.
  static const Map<String, String> samples = {
    'router-basics': 'what is a router',
    'switch-basics': 'what is a switch',
    'hub-vs-switch': 'what is the difference between a hub and a switch',
    'router-vs-switch': 'what is the difference between a router and a switch',
    'modem-vs-router': 'what is the difference between a modem and a router',
    'switch-l2-l3': 'is a switch layer 2 or layer 3',
    'collision-broadcast-domains': 'what is a collision domain',
    'ip-ttl': 'what does the ttl field do',
    'packet-journey': 'what happens when i open a website',
    'ip-sla': 'what is ip sla',
    'vlan-hopping': 'what is vlan hopping',
  };

  /// The sample question for a catalog id, or null when the id is not a
  /// foundation entry.
  static String? sampleFor(String id) => samples[id];

  /// The foundation entry [t] is a plain question for, or null.
  static NetworkTech? resolve(String t) {
    if (t.isEmpty || t.length > 160) return null;
    // "Hub and spoke" is a VPN design, a USB hub a computer part.
    if (RegExp(
      r'\b(?:hub and spoke|hub-and-spoke|usb hub|hub site|hub '
      r'router)\b',
    ).hasMatch(t)) {
      return null;
    }
    final hasModem = _modem.hasMatch(t);
    final bridgeMode = _bridgeMode.hasMatch(t);
    if (bridgeMode) {
      // The comparison entry covers what bridge mode turns a modem-router
      // into, unless the question is really about something else.
      final stripped = t
          .replaceAll(_bridgeMode, ' ')
          .replaceAll(_modem, ' ')
          .replaceAll(RegExp(r'\brouters?\b'), ' ');
      return _technical.hasMatch(stripped) ? null : _entry('modem-vs-router');
    }
    final hasRouter = _router.hasMatch(t);
    final hasSwitch = _switch.hasMatch(t);
    final hasHub = _hub.hasMatch(t) || _bridge.hasMatch(t);
    if (!hasRouter && !hasSwitch && !hasHub && !hasModem) return null;
    final layer = _layer.hasMatch(t);
    // The list-only form: every word is a device or glue ("routers and
    // switches", "hub vs switch"). Otherwise the question needs a shape word
    // and no technical word.
    final rest = t
        .replaceAll(_router, ' ')
        .replaceAll(_switch, ' ')
        .replaceAll(_hub, ' ')
        .replaceAll(_bridge, ' ')
        .replaceAll(_modem, ' ')
        .replaceAll(_layer, ' ')
        .replaceAll(_glue, ' ')
        .trim();
    final listOnly = _punctuation.hasMatch(rest);
    if (!listOnly && (!_shape.hasMatch(t) || _technical.hasMatch(t))) {
      return null;
    }
    final count = [
      hasRouter,
      hasSwitch,
      hasHub,
      hasModem,
    ].where((b) => b).length;
    if (hasRouter && hasSwitch) return _entry('router-vs-switch');
    if (hasHub && (hasSwitch || hasRouter || count == 1)) {
      return _entry('hub-vs-switch');
    }
    if (hasModem && (hasRouter || count == 1)) return _entry('modem-vs-router');
    if (layer && (hasSwitch || hasRouter)) return _entry('switch-l2-l3');
    if (count == 1 && hasRouter) return _entry('router-basics');
    if (count == 1 && hasSwitch) return _entry('switch-basics');
    return null;
  }
}
