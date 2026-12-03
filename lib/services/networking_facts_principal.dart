part of 'networking_facts.dart';

/// Principal / CCIE-level protocol tables, FSM state machines, optical DOM
/// thresholds, RF targets, QoS PHBs, and wire-rate reference figures.
const _principalFacts = <NetworkingFact>[
  NetworkingFact(
    id: 'bgp-fsm-states',
    requires: [
      ['bgp', 'ebgp', 'ibgp'],
      ['states', 'state machine', 'fsm', 'finite state'],
    ],
    excludes: [
      'stuck',
      'idle',
      'active',
      'opensent',
      'openconfirm',
      'best path',
    ],
    priority: 6,
    answer:
        'BGP Finite State Machine (RFC 4271) — six states in order:'
        '\n1. Idle: refuses incoming TCP 179; checks route to peer or waits out ConnectRetry timer.'
        '\n2. Connect: waiting for outbound TCP 3-way handshake to complete.'
        '\n3. Active: ConnectRetry timer expired; actively retrying outbound TCP 179 connections (does NOT mean traffic is active!).'
        '\n4. OpenSent: TCP 179 is UP and BGP OPEN message sent; waiting for peer OPEN (checks ASN, hold time, router-id, AFI/SAFI).'
        '\n5. OpenConfirm: both OPENs valid; waiting for peer first KEEPALIVE (or NOTIFICATION if rejected).'
        '\n6. Established: KEEPALIVE received; exchanging UPDATE, KEEPALIVE, and ROUTE-REFRESH messages.'
        '\nDiagnostic rule: Idle/Active = L3/firewall TCP 179 block; OpenSent/OpenConfirm = ASN/capability/MTU mismatch.',
  ),
  NetworkingFact(
    id: 'ospf-fsm-states',
    requires: [
      ['ospf', 'ospfv3'],
      ['states', 'state machine', 'fsm', 'neighbor states'],
    ],
    excludes: ['exstart', 'stuck', 'loading', 'init'],
    priority: 6,
    answer:
        'OSPF Neighbor State Machine (RFC 2328) — eight states in order:'
        '\n1. Down: no Hellos received within Dead interval (or waiting in NBMA PollInterval).'
        '\n2. Attempt: NBMA manual-neighbor mode only — Hello sent, reply pending.'
        '\n3. Init: Hello received from neighbor, but OUR Router-ID is NOT listed inside its Active Neighbor field (one-way traffic / multicast filter).'
        '\n4. 2-Way: bidirectional Hello confirmed (`our RID` is in peer\'s Hello). DR/BDR election runs here; DROther <-> DROther stays permanently in 2-Way (normal!).'
        '\n5. ExStart: Master/Slave elected by highest Router-ID to drive DBD sequence numbers and verify interface IP MTU.'
        '\n6. Exchange: exchanging Database Description (DBD / LSA header) packets.'
        '\n7. Loading: sending LSR / receiving LSU to fetch missing or newer LSAs.'
        '\n8. Full: LSDBs identical; adjacency fully participates in SPF.',
  ),
  NetworkingFact(
    id: 'ospf-network-types',
    requires: [
      ['ospf'],
      [
        'network types',
        'network type table',
        'network type',
        'nbma',
        'point-to-multipoint',
        'dr bdr',
      ],
    ],
    excludes: ['stuck', 'exstart', 'hello timer'],
    priority: 6,
    answer:
        'OSPF Network Types comparison:'
        '\n- Broadcast (Ethernet default): Hello 10s / Dead 40s, DR/BDR elected, Next-hop unchanged, dynamic multicast `224.0.0.5/6`.'
        '\n- Point-to-Point (Serial/GRE P2P default, or Ethernet P2P override): Hello 10s / Dead 40s, NO DR/BDR (faster convergence!), Next-hop unchanged.'
        '\n- Non-Broadcast (NBMA, Frame Relay/ATM physical default): Hello 30s / Dead 120s, DR/BDR elected, static `neighbor` required, Next-hop unchanged.'
        '\n- Point-to-Multipoint (RFC): Hello 30s / Dead 120s, NO DR/BDR, dynamically discovers peers and inserts `/32` host route per endpoint.'
        '\n- Point-to-Multipoint Non-Broadcast (Cisco): same as P2MP but static `neighbor` needed.'
        '\nSenior rule: set `ip ospf network point-to-point` on two-router routed Ethernet transit links to skip DR/BDR wait timers and Type-2 Network LSAs.',
  ),
  NetworkingFact(
    id: 'isis-levels-metrics',
    requires: [
      ['isis', 'is-is'],
      [
        'levels',
        'narrow',
        'wide metric',
        'net format',
        'nsap',
        'dis',
        'pseudonode',
      ],
    ],
    excludes: ['overload', 'not coming up', 'mtu mismatch'],
    priority: 6,
    answer:
        'IS-IS levels, NET addressing, and metric reference:'
        '\n- L1 (intra-area), L2 (backbone), L1/L2 (border; sets ATT bit so L1 leaves inject default `0/0` toward closest L1/L2).'
        '\n- NET format (ISO NSAP): `<AFI/Area>.<6-byte System-ID>.00` — e.g. `49.0001.1921.6800.1001.00` (`49` = private area, `0001` = area ID, 12 hex digits = System ID, `00` = NSEL).'
        '\n- DIS (Designated IS): replaces OSPF DR with NO BDR and IS preemptive (highest Priority default 64, then highest MAC/SNPA); runs 3.3s CSNP periodicity.'
        '\n- Metrics: Narrow (old RFC 1195, max 63/interface, 10 default, 1023 path) vs Wide (RFC 5305 TLVs 22/135, 24-bit link metric up to 16,777,215, mandatory for SR-MPLS & MPLS-TE).',
  ),
  NetworkingFact(
    id: 'bgp-well-known-communities',
    requires: [
      ['bgp'],
      [
        'well-known communities',
        'well known communities',
        'no_export',
        'no-export',
        'no_advertise',
        'no-advertise',
        '65535:',
      ],
    ],
    priority: 7,
    answer:
        'BGP Well-Known Standard Communities (RFC 1997 / RFC 7999 / RFC 8326):'
        '\n- `NO_EXPORT` (`0xFFFFFF01` / `65535:65281`): advertise to iBGP and confederation sub-AS peers, NEVER across external eBGP.'
        '\n- `NO_ADVERTISE` (`0xFFFFFF02` / `65535:65282`): keep locally in this router RIB only — do NOT advertise to ANY BGP peer (iBGP or eBGP).'
        '\n- `NO_EXPORT_SUBCONFED` / `LOCAL_AS` (`0xFFFFFF03` / `65535:65283`): do not advertise outside the local sub-AS (neither external eBGP nor confed-eBGP).'
        '\n- `GRACEFUL_SHUTDOWN` (`65535:0`, RFC 8326): signal peers to lower LOCAL_PREF (e.g. to 0) before maintenance.'
        '\n- `BLACKHOLE` (`65535:666`, RFC 7999): request upstream ISP edge Null0 / DDoS discard for tagged `/32` (or `/128`).',
  ),
  NetworkingFact(
    id: 'bgp-attributes-categories',
    requires: [
      ['bgp'],
      [
        'attribute categories',
        'path attributes',
        'well-known mandatory',
        'optional transitive',
        'optional non-transitive',
      ],
    ],
    priority: 6,
    answer:
        'BGP Path Attribute Categories (RFC 4271):'
        '\n1. Well-Known Mandatory (MUST appear in every UPDATE): `ORIGIN` (1), `AS_PATH` (2), `NEXT_HOP` (3).'
        '\n2. Well-Known Discretionary (understood by all, optional in UPDATE): `LOCAL_PREF` (5 — iBGP/confed), `ATOMIC_AGGREGATE` (6).'
        '\n3. Optional Transitive (forwarded even if speaker does not understand it, setting Partial bit): `AGGREGATOR` (7), `COMMUNITY` (8), `EXTENDED_COMMUNITIES` (16), `LARGE_COMMUNITY` (32).'
        '\n4. Optional Non-Transitive (ignored/never forwarded if unknown): `MED / MULTI_EXIT_DISC` (4), `ORIGINATOR_ID` (9), `CLUSTER_LIST` (10), `MP_REACH_NLRI` (14), `MP_UNREACH_NLRI` (15).'
        '\nNote: Cisco `Weight` is local-only and NOT transmitted in BGP UPDATEs.',
  ),
  NetworkingFact(
    id: 'mpls-reserved-labels',
    requires: [
      ['mpls'],
      [
        'reserved labels',
        'special labels',
        'implicit null',
        'explicit null',
        'label 3',
        'label 0',
        'entropy label',
      ],
    ],
    priority: 7,
    answer:
        'MPLS Special-Purpose Reserved Labels (0-15, RFC 3032 / RFC 6790):'
        '\n- `0`: IPv4 Explicit NULL — preserves top-level EXP/TC QoS bits all the way to egress PE without PHP strip.'
        '\n- `1`: Router Alert Label — punts packet to slow path CPU when seen at top (for MPLS OAM).'
        '\n- `2`: IPv6 Explicit NULL — egress PE preserves TC bits for 6PE/6VPE.'
        '\n- `3`: Implicit NULL (PHP — Penultimate Hop Popping) — never placed on wire! Tells upstream P router to pop the outer transport label one hop early so egress PE does a single VPN/IP lookup instead of two.'
        '\n- `7`: Entropy Label Indicator (ELI) — next label in stack is a 20-bit ECMP flow hash.'
        '\n- `13`: Generic Associated Channel (GAL) — MPLS-TP / BFD/OAM control payload.',
  ),
  NetworkingFact(
    id: 'tcp-flags-states',
    requires: [
      ['tcp'],
      [
        'flags',
        'state machine',
        'states',
        'time_wait',
        'close_wait',
        'fin_wait',
        'syn_rcvd',
      ],
    ],
    excludes: ['congestion', 'retransmissions', 'port'],
    priority: 6,
    answer:
        'TCP Flags & Key Connection States (RFC 9293):'
        '\n- Flags: `SYN` (sync seq), `ACK` (acknowledge), `FIN` (clean sender half-close), `RST` (hard abort — firewall deny/closed port/idle timeout), `PSH` (flush to app), `URG`, `ECE/CWR` (ECN).'
        '\n- Key states in `ss`/`netstat`: `SYN_SENT` (waiting for SYN-ACK — firewall/path block), `SYN_RECV` (waiting for final ACK — SYN flood queue), `ESTABLISHED` (open), `FIN_WAIT_1 / 2` (active closer finished sending), `TIME_WAIT` (active closer waits 2×MSL ~60-120s to catch late duplicates before reusing 4-tuple), `CLOSE_WAIT` (passive peer received FIN and local APPLICATION has not called `close()` — almost always an app bug, not network!).',
  ),
  NetworkingFact(
    id: 'icmpv6-types',
    requires: [
      ['icmpv6', 'neighbor discovery'],
      ['types', 'message types', 'codes', '133', '134', '135', '136', '137'],
    ],
    priority: 6,
    answer:
        'Essential ICMPv6 Types (RFC 4443 / RFC 4861) — DO NOT blindly block in ACLs:'
        '\n- Error types (1-127): `1` Destination Unreachable, `2` Packet Too Big (MANDATORY for Path MTU Discovery — no IPv6 router fragmentation!), `3` Time Exceeded (traceroute), `4` Parameter Problem.'
        '\n- Informational/Ping: `128` Echo Request, `129` Echo Reply.'
        '\n- Neighbor Discovery (133-137 — all require Hop Limit = 255): `133` Router Solicitation (RS -> `ff02::2`), `134` Router Advertisement (RA -> `ff02::1`), `135` Neighbor Solicitation (NS, replaces ARP + runs DAD), `136` Neighbor Advertisement (NA), `137` Redirect.'
        '\n- Multicast Listener Discovery (MLD): `130-132`, `143` (MLDv2).',
  ),
  NetworkingFact(
    id: 'ipv6-ra-flags',
    requires: [
      ['ipv6', 'ra', 'router advertisement'],
      ['m flag', 'o flag', 'a flag', 'ra flags', 'managed', 'other config'],
    ],
    excludes: ['slaac not working'],
    priority: 7,
    answer:
        'IPv6 Router Advertisement Flags (`A`, `M`, `O`) determine client addressing:'
        '\n- `M=0, O=0, A=1` (Pure SLAAC): host builds IPv6 via prefix/64 + EUI-64/privacy, learns DNS ONLY via RDNSS (RFC 8106) inside the RA.'
        '\n- `M=0, O=1, A=1` (SLAAC + Stateless DHCPv6): host self-generates IPv6 via SLAAC, then queries DHCPv6 (UDP 546/547) for DNS servers, search domain, NTP, etc.'
        '\n- `M=1, O=1, A=0` (Stateful DHCPv6 only): host gets BOTH `/128` IPv6 address AND options from DHCPv6 server while still taking default route from the RA! (Remember: DHCPv6 never carries default gateway — the RA always provides it.)'
        '\n- Gotcha: leaving `A=1` with `M=1` causes clients to hold BOTH a SLAAC IP and a DHCPv6 IP.',
  ),
  NetworkingFact(
    id: 'optical-dom-thresholds',
    requires: [
      ['optical', 'sfp', 'qsfp', '10g-lr', '10g-sr', '100g-lr4'],
      [
        'dom',
        'ddm',
        'rx power',
        'tx power',
        'thresholds',
        'sensitivity',
        'overload',
      ],
    ],
    excludes: ['low rx power', 'rx overload', 'dirty fiber'],
    priority: 6,
    answer:
        'Typical Optical Transceiver DOM / DDM Budgets (check vendor datasheet per module):'
        '\n- `10GBASE-SR` (850 nm MMF OM3/OM4, 300-400 m): Tx `-7.3 to -1 dBm`, Rx sensitivity `-9.9 dBm`, Rx overload `-1 dBm` (healthy link `-6 to -1.5 dBm`).'
        '\n- `10GBASE-LR` (1310 nm SMF, 10 km): Tx `-8.2 to +0.5 dBm`, Rx sensitivity `-14.4 dBm`, overload `+0.5 dBm` (healthy `-10 to 0 dBm`).'
        '\n- `10GBASE-ER` (1550 nm SMF, 40 km): Tx `-4.7 to +4.0 dBm`, overload `-1 dBm` — NEEDS a `5-10 dB` attenuator if looped back or run over short patch cords!'
        '\n- `100GBASE-SR4` (850 nm, 4 lanes): per-lane Rx `-10.3 to +2.4 dBm` (total ~5 dB budget — very tight on MPO trunks!).'
        '\n- `100GBASE-LR4` (1310 nm WDM, 10 km): per-lane Tx `-4.3 to +4.5 dBm`, Rx sensitivity `-10.6 dBm`, overload `+4.5 dBm`.',
  ),
  NetworkingFact(
    id: 'wifi-snr-mcs-table',
    requires: [
      ['wifi', 'wi-fi', 'wireless'],
      [
        'snr',
        'rssi',
        'noise floor',
        'mcs',
        'signal strength targets',
        'design targets',
      ],
    ],
    priority: 6,
    answer:
        'Enterprise Wi-Fi RF Design Targets (RSSI, Noise, SNR & MCS):'
        '\n- Noise floor: clean indoor office typically `-92 to -95 dBm`; `SNR (dB) = RSSI - Noise Floor`.'
        '\n- Primary Data target: RSSI >= `-70 dBm`, SNR >= `20 dB`.'
        '\n- Voice / RTLS / Roaming-Critical target: Primary AND Secondary AP RSSI >= `-65 to -67 dBm`, SNR >= `25 dB`, <=20% overlap co-channel isolation, <5% retries.'
        '\n- High-density MCS modulation needs high SNR cleanly: 64-QAM requires ~25 dB SNR; 256-QAM (802.11ac) ~30 dB SNR; 1024-QAM (Wi-Fi 6/6E) >=35 dB SNR; 4096-QAM (Wi-Fi 7) >=40 dB SNR right near the AP.'
        '\nRule: Design by SNR AND channel utilization (<40%), never just coverage bars.',
  ),
  NetworkingFact(
    id: 'ethernet-line-rate-pps',
    requires: [
      ['ethernet', '1g', '10g', '25g', '40g', '100g', '400g'],
      ['line rate', 'wire rate', 'pps', 'frames per second', '14.88', '1.488'],
    ],
    excludes: ['calculate', 'how many'],
    priority: 6,
    answer:
        'Ethernet Wire-Rate Maximum Frames Per Second (accounting for 64B min frame + 8B Preamble/SFD + 12B Inter-Frame Gap = 84B = 672 bits/frame on wire):'
        '\n- `1 Gbps`: `1,488,095 pps` (~1.49 Mpps at 64B) | `81,274 pps` at 1518B.'
        '\n- `10 Gbps`: `14,880,952 pps` (~14.88 Mpps at 64B) | `812,744 pps` at 1518B.'
        '\n- `25 Gbps`: `37,202,381 pps` (~37.20 Mpps at 64B).'
        '\n- `40 Gbps`: `59,523,810 pps` (~59.52 Mpps at 64B).'
        '\n- `100 Gbps`: `148,809,524 pps` (~148.81 Mpps at 64B).'
        '\n- `400 Gbps`: `595,238,095 pps` (~595.24 Mpps at 64B).'
        '\nBenchmarking rule: a firewall/router spec rated only in "Gbps at 1518B" can collapse at 1/18th that throughput during 64B DDoS/DNS PPS floods.',
  ),
  NetworkingFact(
    id: 'qos-phb-mapping',
    requires: [
      ['qos', 'dscp'],
      [
        'rfc 4594',
        'phb',
        'class mapping',
        'marking table',
        'scavenger',
        'cs6',
        'af41',
      ],
    ],
    priority: 7,
    answer:
        'Enterprise QoS DSCP / PHB Reference (RFC 4594):'
        '\n- Network Control (OSPF/BGP/BFD): `CS6` (DSCP 48) — guaranteed control queue + CoPP.'
        '\n- Telephony / VoIP Bearer: `EF` (DSCP 46) — Priority Queue (`LLQ`), bounded policer.'
        '\n- Real-Time Interactive / Broadcast Video: `CS4` (32) or `AF41` (34) (Conferencing).'
        '\n- Voice/Video Signaling (SIP/H.323): `CS3` (24) or `AF31` (26).'
        '\n- Transactional / Business-Critical Data (ERP/SQL): `AF21-AF23` (18/20/22).'
        '\n- RoCEv2 Lossless RDMA (Data Center): commonly `AF31` (DSCP 26 -> CoS 3).'
        '\n- Best Effort (Default): `CS0 / DF` (0).'
        '\n- Scavenger / Bulk Less-Than-Best-Effort (backups/OS updates): `CS1` (8) or `LE` (1) — capped to ~1-5% during congestion so it yields immediately.',
  ),
  NetworkingFact(
    id: 'ikev2-dh-groups-ciphers',
    requires: [
      ['ikev2', 'ipsec'],
      [
        'dh group',
        'diffie-hellman',
        'cipher',
        'encryption recommendation',
        'recommended suites',
      ],
    ],
    priority: 6,
    answer:
        'Modern Production IPsec / IKEv2 Cryptographic Suite Baseline (RFC 8247):'
        '\n- Avoid forever: DES, 3DES, MD5, SHA-1, IKEv1 Aggressive Mode, DH Groups 1, 2 (1024-bit), and 5.'
        '\n- Recommended Key Exchange (PFS): DH Group `19` (256-bit ECP), `20` (384-bit ECP), `21` (521-bit ECP), or `14`/`15`/`16` (MODP 2048/3072/4096) + ML-KEM hybrid when PQC-ready.'
        '\n- Preferred AEAD Ciphers (encrypt + integrity in one pass, lower CPU): `AES-GCM-128` or `AES-GCM-256` (no separate HMAC needed for ESP!).'
        '\n- Fallback CBC combo (if hardware/peer lacks GCM): `AES-CBC-256` + `SHA2-256` (`PRF-SHA256`).'
        '\n- Always enable PFS on Phase-2 / Child SAs (`set pfs group19` or `group14`).',
  ),
  NetworkingFact(
    id: 'dns-rcode-table',
    requires: [
      ['dns'],
      [
        'rcode',
        'rcodes',
        'response codes',
        'servfail',
        'nxdomain',
        'refused',
        'formerr',
      ],
    ],
    excludes: ['dnssec servfail'],
    priority: 6,
    answer:
        'DNS Response Codes (`RCODE`, RFC 1035 / RFC 6895):'
        '\n- `0 (NOERROR)`: query succeeded (note: `NOERROR` with 0 Answer records + SOA in Authority = valid `NODATA` — the name exists, just not for that RR type like AAAA).'
        '\n- `1 (FORMERR)`: authoritative server or forwarder rejected malformed EDNS0/query format.'
        '\n- `2 (SERVFAIL)`: recursive resolver failed to reach ANY authoritative NS, timed out, encountered broken DNSSEC `RRSIG/DS`, or hit bad delegation.'
        '\n- `3 (NXDOMAIN)`: authoritative proof that the domain name does not exist at all (cached negatively for SOA MINIMUM).'
        '\n- `5 (REFUSED)`: policy block — ACL refused recursion, RPZ/response policy blocked, or non-authoritative query sent to an authoritative-only NS.',
  ),
  NetworkingFact(
    id: 'http-status-network-meaning',
    requires: [
      ['http', 'load balancer', 'proxy', 'nginx'],
      ['502', '503', '504', '499', 'status codes'],
    ],
    excludes: ['returns 502', 'return 502'],
    priority: 6,
    answer:
        'Reverse-Proxy / Load-Balancer HTTP Failure Codes (which hop broke?):'
        '\n- `502 Bad Gateway`: LB connected to backend, then backend reset TCP (`RST`), closed prematurely, spoke bad TLS/HTTP/2, or failed health probes — inspect backend crash/TLS/port match, NOT client.'
        '\n- `503 Service Unavailable`: LB has ZERO healthy pool members left in rotation, queue limits hit, or WAF/rate-limiter shed load intentionally.'
        '\n- `504 Gateway Timeout`: LB sent request cleanly to backend and waited longer than `proxy_read_timeout` without a response header — inspect backend DB lock, asymmetric return path, or firewall silent drop.'
        '\n- `499 Client Closed Request` (NGINX): client gave up and sent FIN/RST before backend answered.',
  ),
  NetworkingFact(
    id: 'ptp-profiles-timers',
    requires: [
      ['ptp', '1588'],
      ['profiles', 'ports', 'ethertype', 'multicast', 'g.8275', '319', '320'],
    ],
    excludes: ['not locking', 'drift'],
    priority: 6,
    answer:
        'IEEE 1588v2 PTP Transport, Ports & Telecom Profiles:'
        '\n- UDP over IPv4/IPv6 transport: UDP `319` (Event messages: Sync, Delay_Req, Pdelay_Req/Resp — hardware-timestamped!), UDP `320` (General messages: Announce, Follow_Up, Signaling).'
        '\n- L2 Ethernet transport: EtherType `0x88F7`, MAC `01:1B:19:00:00:00` (end-to-end forwardable) or `01:80:C2:00:00:0E` (link-local peer-delay, NEVER forwarded by switches!).'
        '\n- IPv4/v6 multicast: `224.0.1.129` / `ff0x::181` (E2E) and `224.0.0.107` / `ff02::6b` (P2P).'
        '\n- Major Profiles: Default (`1588-2008`), `G.8275.1` (Telco full on-path L2 Ethernet, Domain 24-43, mandatory SyncE+BC), `G.8275.2` (Telco partial/IP L3 unicast, Domain 44-63), `SMPTE ST 2059-2` (broadcast media), Power/AES67.',
  ),
  NetworkingFact(
    id: 'vxlan-evpn-overhead-ports',
    requires: [
      ['overlay', 'encapsulation', 'vxlan', 'geneve', 'wireguard'],
      [
        'overhead table',
        'encapsulation overhead',
        'overhead comparison',
        'headers',
      ],
    ],
    priority: 7,
    answer:
        'Modern Overlay Encapsulation Overhead (over IPv4 underlay; add +20B for IPv6 outer):'
        '\n- `VXLAN` (UDP `4789`, RFC 7348): `50 bytes` (`+20` Outer IP + `8` UDP + `8` VXLAN + `14` Inner Eth) -> requires >= `1550B` underlay MTU for 1500B tenant packets.'
        '\n- `GENEVE` (UDP `6081`, RFC 8926 — GWLB, OVN, Cilium): `50 bytes` base + `4*N` option TLVs (typically `58-74+ bytes` -> plan `>=1580-1600B` or jumbo).'
        '\n- `GRE` (`proto 47`): `24 bytes` (`20` IP + `4` GRE; `38B` for L2 Ethernet-over-GRE).'
        '\n- `WireGuard` (UDP): ~`60 bytes` IPv4 / `80 bytes` IPv6 (`1420B` inner MTU on 1500B WAN).'
        '\n- `MPLS` label stack: `4 bytes per label` (typically 8-16B for L3VPN/SR-TE).',
  ),
  NetworkingFact(
    id: 'bgp-notification-codes',
    requires: [
      ['bgp'],
      ['notification', 'error codes', 'subcodes', 'cease'],
    ],
    priority: 7,
    answer:
        'BGP NOTIFICATION Error Codes (RFC 4271 / RFC 4486) — read these in `show ip bgp neighbor` to pinpoint teardowns:'
        '\n- `Code 1`: Message Header Error (Bad length/type or authentication fail).'
        '\n- `Code 2`: OPEN Message Error — `Subcode 2`: Bad Peer AS (`remote-as` mismatch); `3`: Bad BGP Identifier (duplicate Router-ID); `4`: Unsupported Optional Param / capability mismatch; `6`: Unacceptable Hold Time.'
        '\n- `Code 3`: UPDATE Message Error (malformed/missing mandatory attributes or invalid AS_PATH -> peer withdraws/resets).'
        '\n- `Code 4`: Hold Timer Expired (three consecutive Keepalives missed — CPU spike, ACL drop, or MTU failure on busy link).'
        '\n- `Code 6`: Cease — `Subcode 1`: Max-Prefix exceeded; `2`: Administrative Shutdown; `4`: Administrative Reset (`clear ip bgp`); `9`: Hard Reset.',
  ),
  NetworkingFact(
    id: 'mac-address-oui-multicast',
    requires: [
      ['mac'],
      [
        'multicast range',
        '01:00:5e',
        '33:33',
        '01:80:c2',
        'special mac',
        'reserved mac',
        'virtual mac table',
      ],
    ],
    priority: 7,
    answer:
        'Special, Multicast & FHRP Virtual MAC Addresses:'
        '\n- `ff:ff:ff:ff:ff:ff`: Ethernet Broadcast (flooded in VLAN; dropped at L3 boundary).'
        '\n- `01:00:5e:00:00:00` - `01:00:5e:7f:ff:ff`: IPv4 Multicast (maps lower **23 bits** of IP -> 32 IPv4 multicast groups alias to the same MAC!).'
        '\n- `33:33:xx:xx:xx:xx`: IPv6 Multicast + Solicited-Node Neighbor Discovery (`33:33:ff:xx:xx:xx`).'
        '\n- `01:80:c2:00:00:00` - `01:80:c2:00:00:0f`: IEEE 802.1D Link-Local Control (STP `00`, LACP/Slow `02`, 802.1X PAE `03`, LLDP `0e` — MUST NOT be bridged across standard switches).'
        '\n- FHRP Virtual MACs: HSRP v1 `0000.0c07.acXX`, HSRP v2 `0000.0c9f.fXXX`, VRRP IPv4 `0000.5e00.01XX`, VRRP IPv6 `0000.5e00.02XX`, GLBP `0007.b400.XXYY`.',
  ),
  NetworkingFact(
    id: 'nat-alg-and-cgnat-ports',
    requires: [
      ['cgnat', 'carrier-grade nat', '100.64'],
      [
        'port block',
        'ports per subscriber',
        'subscribers per ip',
        'rfc 6598',
        'deterministic nat',
      ],
    ],
    priority: 7,
    answer:
        'CGNAT (RFC 6598) Port Allocation & Deterministic NAT Design:'
        '\n- Dedicated Shared Transition Range: `100.64.0.0/10` (`100.64.0.0 - 100.127.255.255`, 4,194,304 subscriber private-like IPs that never collide with customer RFC 1918 `192.168/10/172.16` LANs).'
        '\n- Typical Public Port Budget per Residential Subscriber: `512` to `2,048` ports (`~1,000-2,000` ports handles modern web/HTTP3/gaming browsers; `<256` ports breaks Google/Cloudflare QUIC/HTTP2 tab storms!).'
        '\n- Compression Ratio: out of `~64,512` usable ports (`1024-65535`) per public IPv4, giving `1,024` ports/subscriber packs **63 subscribers per public IPv4**; `2,048` ports packs **31 subscribers per IP**.'
        '\n- Deterministic CGNAT (RFC 7422): statically maps `(inside-ip -> outside-ip + port range)` algorithmically so law-enforcement traceability logs drop near zero storage.',
  ),
  NetworkingFact(
    id: 'spanning-tree-port-roles-states',
    requires: [
      ['stp', 'rstp', 'mstp', 'spanning tree'],
      [
        'port roles',
        'port states',
        'alternate',
        'backup',
        'discarding',
        'proposal agreement',
      ],
    ],
    excludes: ['root keeps changing', 'wrong port blocking'],
    priority: 6,
    answer:
        'RSTP (802.1w) & MSTP (802.1s) Port Roles, States & Fast Sync:'
        '\n- States (3 total, vs classic 802.1D 5 states): `Discarding` (replaces Disabled/Blocking/Listening), `Learning`, `Forwarding`.'
        '\n- Roles: `Root Port` (best uplink to Root Bridge), `Designated Port` (forwards segment away from Root), `Alternate Port` (blocked backup uplink to Root from another switch — instant failover!), `Backup Port` (blocked duplicate port to the same shared segment/hub).'
        '\n- Convergence: RSTP Proposal/Agreement handshake negotiates Root/Designated transitions in milliseconds ONLY on `point-to-point` full-duplex links — shared half-duplex falls back to 30s 802.1D timers!'
        '\n- BPDUs send from every designated switch every 2s (not only relayed by Root); missing 3 hellos (6s) triggers immediate expiry.',
  ),
  NetworkingFact(
    id: 'tcp-mss-pmtu-table',
    requires: [
      ['mss', 'mtu'],
      [
        'table',
        'cheat sheet',
        'pppoe',
        'wireguard',
        'jumbo',
        'summary table',
        'comparison',
      ],
    ],
    excludes: ['for an mtu of', 'for mtu', 'black hole', 'large pings fail'],
    priority: 7,
    answer:
        'Quick Reference — IPv4 TCP MSS (`MTU - 40B`, or `-60B` for IPv6) Across Common Encapsulations:'
        '\n- Standard Ethernet (MTU `1500`): IPv4 MSS `1460` / IPv6 MSS `1440`.'
        '\n- PPPoE DSL/FTTH (MTU `1492` — 8B PPPoE+PPP overhead): IPv4 MSS `1452` / IPv6 MSS `1432`.'
        '\n- Plain GRE Tunnel (MTU `1476` — 24B overhead): IPv4 MSS `1436`.'
        '\n- IPsec ESP Tunnel + NAT-T (`AES-GCM`, ~58-64B -> safe MTU `1420-1436`, `AES-CBC` ~74B -> `1400`): safe Enterprise IPv4 MSS `1360`.'
        '\n- WireGuard (default MTU `1420`): IPv4 MSS `1380` / IPv6 MSS `1360`.'
        '\n- VXLAN over 1500B Underlay (inner effective `1450`): MSS `1410` (raise underlay MTU to `>=1550` or `9000` so guests keep clean 1500B!).',
  ),
];
