part of 'diagnostic_playbooks.dart';

/// Principal / CCIE-level production fault playbooks with multi-vendor
/// verification (`IOS-XE`, `IOS-XR`, `NX-OS`, `Junos`, `Arista EOS`, `FRR`).
const _principalPlaybooks = <DiagnosticPlaybook>[
  DiagnosticPlaybook(
    id: 'bgp-opensent-openconfirm',
    title: 'BGP stuck in OpenSent or OpenConfirm',
    subjects: ['bgp', 'ebgp', 'ibgp', 'border gateway protocol'],
    signals: [
      'stuck in opensent',
      'opensent',
      'stuck in openconfirm',
      'openconfirm',
      'open sent',
      'open confirm',
    ],
    meaning:
        'TCP port 179 connected, unlike Active/Idle! OpenSent means we sent an '
        'OPEN and never heard one back; OpenConfirm means both OPENs were '
        'exchanged and we are waiting for the first Keepalive before Established.',
    causes: [
      'MTU/MSS path black-hole on TCP 179 with large capability payloads '
          '(OpenSent) or fragmented/dropped Keepalives (OpenConfirm): ICMP '
          'works, TCP SYN-ACK works, then large OPEN/UPDATE stalls.',
      'Wrong remote-as, Router-ID collision, or AFI/SAFI address-family '
          'capability mismatch: the peer immediately sends NOTIFICATION '
          'Cease/OPEN Message Error and tears down TCP.',
      'Hold timer mismatch to zero/non-negotiable value or TCP-AO/MD5 '
          'segment drop only after handshake, or unidirectional return traffic '
          'behind a stateful firewall.',
    ],
    checks: [
      PlaybookCheck(
        'show ip bgp neighbors <peer> | include BGP state|Last reset|Notification',
        'exact NOTIFICATION error/subcode (Bad Peer AS = wrong AS; Hold Timer Expired = return path/MTU drop)',
      ),
      PlaybookCheck(
        'ping <peer> df-bit size 1472 source <local-ip>',
        'whether path MTU drops full TCP segments cleanly after SYN-ACK',
      ),
      PlaybookCheck(
        'show ip bgp neighbors <peer> | section Neighbor capabilities',
        'mismatched IPv4/IPv6/EVPN/VPNv4 capability negotiation',
      ),
    ],
    fix:
        'Fix the exact NOTIFICATION error (matching ASN, unique router-id, or '
        'identical enabled address families), clear any asymmetric stateful '
        'firewall in the TCP 179 path, or repair mismatched tunnel/interface MTU.',
    rule:
        'OpenSent/OpenConfirm proves TCP 179 ALREADY succeeded; stop checking '
        'routes to the peer and read `Last reset reason` + path MTU.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show bgp neighbor <peer>` and `show bgp session <peer>`',
      ),
      PlaybookVariant(
        'Junos',
        '`show bgp neighbor <peer>` and `show log messages | match bgp`',
      ),
      PlaybookVariant('FRR', '`vtysh -c "show bgp neighbors <peer>"`'),
    ],
  ),
  DiagnosticPlaybook(
    id: 'bgp-next-hop-inaccessible',
    title: 'BGP route received but next-hop inaccessible (not best path)',
    subjects: ['bgp', 'ebgp', 'ibgp', 'border gateway protocol'],
    signals: [
      'next hop inaccessible',
      'next-hop inaccessible',
      'inaccessible next hop',
      'not best path',
      'missing >',
      'not installed from bgp',
      'inaccessible',
    ],
    meaning:
        'BGP received the NLRI and holds it in the Adj-RIB-In / Loc-RIB, but '
        'the very first BGP path-selection check ("is NEXT_HOP resolvable in '
        'the RIB?") failed, so the route never gets `>` and never enters FIB.',
    causes: [
      'Classic iBGP missing `next-hop-self`: an ASBR reflected an eBGP route '
          'internally while keeping the ISP /30 transit subnet as `NEXT_HOP`, '
          'and internal routers do not carry that external transit subnet in IGP.',
      'Route-map `set ip next-hop` or `bgp next-hop` tracking points to an '
          'IP only learned via a recursive BGP/static black-hole route, or '
          'missing `route-target` / MPLS LSP for a VPNv4/EVPN next-hop loopback.',
      'eBGP multihop / unnumbered mismatch or `nexthop-route-map` filtering '
          'away the /32 loopback.',
    ],
    checks: [
      PlaybookCheck(
        'show ip bgp <prefix>',
        'look directly for `(inaccessible)` next to the `NEXT_HOP` IP and absence of `>`',
      ),
      PlaybookCheck(
        'show ip route <next-hop-ip>',
        'proves whether the IGP/RIB knows a valid non-BGP path to the next hop',
      ),
      PlaybookCheck(
        'show ip bgp neighbors <ibgp-peer> | include Next hop|Route-map',
        'confirms `next-hop-self` is applied toward internal peers',
      ),
    ],
    fix:
        'Configure `neighbor <ibgp-peer-or-rr> next-hop-self` on border ASBRs '
        '(or `next-hop-self all` when reflecting), OR advertise PE/border '
        'loopbacks + MPLS/IGP cleanly into the internal core. Do NOT redistribute '
        'external transit /30s blindly into IGP unless intended.',
    rule:
        'BGP never installs a prefix whose NEXT_HOP cannot be resolved first. '
        'If a route is in `show ip bgp` without `>`, check `show ip route <next-hop>` before blaming policy.',
    variants: [
      PlaybookVariant(
        'NX-OS',
        '`show bgp ipv4 unicast <prefix>` and `show routing <next-hop>`',
      ),
      PlaybookVariant(
        'Junos',
        '`show route protocol bgp <prefix> hidden extensive` (reason: Next hop unusable)',
      ),
      PlaybookVariant(
        'Arista EOS',
        '`show ip bgp <prefix>` and `show ip bgp summary`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'bgp-route-leak-hijack',
    title: 'BGP route leak or unexpected AS-PATH hijack',
    subjects: ['bgp', 'ebgp', 'prefix', 'as path', 'as-path'],
    signals: [
      'route leak',
      'prefix hijack',
      'bgp hijack',
      'leaking routes',
      'hijacked prefix',
      'unexpected as path',
    ],
    meaning:
        'Either our own router is re-advertising prefixes learned from one '
        'transit/IXP peer to another ("Valley-Free violation"), or a remote AS '
        'is originating/announcing our more-specific IP space or forged AS-PATH.',
    causes: [
      'Missing outbound prefix-list/community filter toward transit ISPs or '
          'peers: a dual-homed enterprise becomes an accidental transit hop '
          're-advertising ISP-A routes into ISP-B.',
      'RPKI Invalid or non-IRR prefix accepted at ingress because neither ROA '
          'drop policy nor strict `bgpq4` prefix-list filtering is enforced.',
      'Missing RFC 9234 `bgp role` / `OTC` (Only-To-Customer) tagging or '
          'forgetting to announce a covering `/24` when another AS leaks a `/24` '
          'out of our `/22`.',
    ],
    checks: [
      PlaybookCheck(
        'show ip bgp <prefix>',
        'compare `AS_PATH`, origin AS, local-pref, and RPKI validation state (`V`/`I`/`N`)',
      ),
      PlaybookCheck(
        'show ip bgp neighbors <peer> advertised-routes',
        'proves immediately if OUR router is leaking peer/transit routes back out',
      ),
      PlaybookCheck(
        'show ip bgp rpki table',
        'verifies ROA state against local RPKI validator cache',
      ),
    ],
    fix:
        'Apply explicit outbound `prefix-list` (allowing ONLY our own prefixes '
        'to transit providers) and inbound IRR/RPKI `invalid` deny policy; tag '
        'customer/peer/provider sessions with RFC 9234 `role` or internal '
        'origin communities, and never accept arbitrary `/25`-`/32` leaks.',
    rule:
        'A multihomed edge without strict outbound prefix filtering is one '
        'route-map edit away from pulling half a carrier through a branch link.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show bgp neighbor <peer> advertised-routes` and `show bgp rpki summary`',
      ),
      PlaybookVariant(
        'Junos',
        '`show route advertising-protocol bgp <peer-ip>` and `show validation database`',
      ),
      PlaybookVariant('FRR', '`vtysh -c "show bgp rpki prefix <prefix>"`'),
    ],
  ),
  DiagnosticPlaybook(
    id: 'ospf-nssa-fa-unreachable',
    title: 'OSPF External (Type-5 / Type-7) route in LSDB but NOT in RIB',
    subjects: ['ospf', 'nssa'],
    signals: [
      'forwarding address unreachable',
      'type 5 not installed',
      'type 7 not installed',
      'in lsdb not in rib',
      'in database not in routing table',
      'external route not installed',
    ],
    meaning:
        'OSPF received the Type-5 or Type-7 LSA, so adjacency and flooding '
        'succeeded, yet SPF refused to install the prefix into the IP routing '
        'table because its Advertising Router or non-zero Forwarding Address '
        '(FA) cannot be reached via an intra- or inter-area OSPF route.',
    causes: [
      'Non-zero NSSA Forwarding Address: the ABR translated Type-7 -> Type-5 '
          'and preserved the ASBR\'s external/DMZ IP as FA, which is NOT itself '
          'advertised in Area 0 (or is filtered by an Area Range/passive rule).',
      'A `distribute-list in` or `table-map` filtered the prefix locally '
          'between LSDB and RIB.',
      'The Advertising Router RID is in a partitioned area or only reachable '
          'over another external/static route rather than OSPF `O` / `O IA`.',
    ],
    checks: [
      PlaybookCheck(
        'show ip ospf database external <prefix>',
        'read the `Forward Address` field: if NOT `0.0.0.0`, that exact IP must be an O/O IA route',
      ),
      PlaybookCheck(
        'show ip route <forward-address>',
        'must resolve via OSPF intra-area or inter-area (static/connected/E2 does NOT satisfy OSPF FA)',
      ),
      PlaybookCheck(
        'show ip ospf border-routers',
        'verifies SPF actually sees a valid path to the ASBR/ABR Router-ID',
      ),
    ],
    fix:
        'Advertise the subnet holding the ASBR\'s Forwarding Address inside OSPF '
        '(e.g. `passive-interface` in that NSSA area), OR configure `area <id> '
        'nssa translate type7 suppress-fa` on the translating ABR so FA resets '
        'to `0.0.0.0`.',
    rule:
        'OSPF never puts a Type-5 LSA into the routing table unless its '
        'Forwarding Address (when non-zero) is reachable by OSPF itself.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show ospf database external <prefix>` and `show ospf border-routers`',
      ),
      PlaybookVariant(
        'Junos',
        '`show ospf database external lsa-id <prefix> extensive`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'ospf-sham-link-backdoor',
    title: 'OSPF taking slow backdoor link instead of MPLS L3VPN core',
    subjects: ['ospf', 'mpls', 'l3vpn', 'sham-link'],
    signals: [
      'backdoor link',
      'preferring backdoor',
      'prefers backdoor',
      'taking backdoor',
      'ignoring mpls',
    ],
    meaning:
        'MP-BGP across the MPLS L3VPN redistributes PE-CE OSPF prefixes as '
        'Inter-Area (`O IA`, Type-3 LSAs) by default, so OSPF path-selection '
        'rules (`O` intra-area > `O IA` inter-area > `O E1/E2` external) ALWAYS '
        'force traffic across even a slow intra-area backdoor link regardless of metric.',
    causes: [
      'No OSPF Sham-Link configured between the PE routers in that VRF.',
      'A Sham-Link is configured, but its PE /32 endpoint loopbacks are '
          'being advertised into PE-CE OSPF instead of solely via MP-BGP (or '
          'differ in area/cost so MPLS path is still higher cost).',
      'Down-bit (`DN`) or Domain Tag loop prevention blocking redistribution '
          'at one PE.',
    ],
    checks: [
      PlaybookCheck(
        'show ip ospf sham-links',
        'confirms sham-link adjacency is `FULL` over the MPLS VRF',
      ),
      PlaybookCheck(
        'show ip route vrf <name> <prefix>',
        'check whether remote site prefix shows `O` (intra-area via sham-link) or `O IA`',
      ),
      PlaybookCheck(
        'show ip ospf database summary <prefix>',
        'shows `DN` bit or Type-3 propagation across PE-CE boundaries',
      ),
    ],
    fix:
        'Create a dedicated `/32` Loopback per PE inside the tenant VRF '
        '(advertised ONLY through MP-BGP VPNv4, NEVER into VRF OSPF `network`), '
        'configure `area 0 sham-link <src-lo> <dst-lo> cost <low-cost>`, and '
        'raise OSPF cost on the backdoor interface so MPLS wins cleanly.',
    rule:
        'Intra-area (`O`) always beats Inter-Area (`O IA`) regardless of '
        'bandwidth or cost — metric tuning without a Sham-Link cannot fix MPLS '
        'vs OSPF backdoor routing.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show ospf vrf <vrf> sham-links` and `show bgp vrf <vrf> <prefix>`',
      ),
      PlaybookVariant(
        'Junos',
        '`show ospf neighbor instance <vrf>` (look for `shamlink` interface)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'isis-lsp-overload-mtu',
    title:
        'IS-IS Overload bit set, LSP MTU failure, or wide/narrow metric drop',
    subjects: ['isis', 'is-is'],
    signals: [
      'overload bit',
      'lsp not propagating',
      'isis mtu mismatch',
      'clns mtu',
      'wide metric mismatch',
      'narrow metric',
    ],
    meaning:
        'Either a router is intentionally flagged with the Overload (OL) bit '
        '(refusing transit traffic), IIH/LSP padding failed due to MTU '
        'asymmetry across a L2 link, or one router runs `metric-style narrow` '
        'while peers only accept `metric-style wide`.',
    causes: [
      '`set-overload-bit` is configured statically or stuck waiting for a '
          'BGP session that never came up (`wait-for-bgp`).',
      'IS-IS pads Hellos (IIHs) up to CLNS MTU (`1497` B); a VXLAN/QinQ/EoMPLS '
          'underlay or switch port silently truncates jumbo/1500B frames so '
          'INIT sticks or large LSPs fail checksum/flooding.',
      'Metric-style mismatch (`narrow` max 63 vs `wide` TLV 135/22): L1/L2 '
          'adjacencies form fine yet TE/SR-MPLS/wide routes vanish silently.',
    ],
    checks: [
      PlaybookCheck(
        'show isis database detail',
        'inspect `ATT/P/OL` flags (OL=1 means overloaded) and TLV types (`IS-Extended` = wide)',
      ),
      PlaybookCheck(
        'show clns interface <intf>',
        'check CLNS MTU and Hello padding status (`hello padding` vs small link)',
      ),
      PlaybookCheck(
        'show isis protocol',
        'verify `Generate`/`Accept` metric-style matches across every router in the level',
      ),
    ],
    fix:
        'Standardize `metric-style wide` everywhere (mandatory for SR-MPLS and '
        'TI-LFA), remove any permanent `set-overload-bit` or fix stalled BGP '
        'sessions for `wait-for-bgp`, and repair underlay MTU (or match '
        '`clns mtu` consistently).',
    rule:
        'An IS-IS adjacency can sit completely `UP` while `metric-style narrow` '
        'ignores every wide route in the LSP database.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show isis database verbose` and `show isis interface`',
      ),
      PlaybookVariant(
        'Junos',
        '`show isis database extensive` and `show isis overview`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'evpn-type2-mac-arp-missing',
    title: 'EVPN VXLAN host unreachable (missing Type-2 / VNI mismatch)',
    subjects: ['evpn', 'vxlan', 'vtep'],
    signals: [
      'type 2 missing',
      'type-2 missing',
      'arp suppression stale',
      'remote vtep unreachable',
      'l2vni mismatch',
      'l3vni mismatch',
      'mac not learned across vxlan',
    ],
    meaning:
        'The VXLAN overlay control plane failed to distribute or import the '
        'host\'s EVPN Type-2 MAC/IP route, mapped it to the wrong VNI/RT, or '
        'cannot resolve the remote VTEP loopback in the underlay.',
    causes: [
      'VLAN-to-VNI mapping or Route-Target mismatch across leaves (`vn-segment` '
          'differs on leaf A vs leaf B, or `route-target` not auto-imported).',
      'Underlay BGP/OSPF does not carry the remote VTEP NVE loopback `/32` '
          '(or Spine/RR dropped `Route-Target` extended communities without '
          '`send-community both` / `retain route-target all`).',
      'Stale ARP suppression cache or duplicated host MAC moving rapidly '
          'causes EVPN MAC Mobility freeze (`mac-move` detection).',
    ],
    checks: [
      PlaybookCheck(
        'show bgp l2vpn evpn route-type 2',
        'verify host MAC + /32 IP exist with the expected VNI, Route-Target, and remote VTEP next hop',
      ),
      PlaybookCheck(
        'show nve peers',
        'confirm peer state is `UP` and remote VTEP loopback `/32` is reachable in underlay',
      ),
      PlaybookCheck(
        'show ip arp suppression-cache vlan <id>',
        'check whether local leaf answers ARP with an outdated remote VTEP MAC',
      ),
    ],
    fix:
        'Ensure `send-community extended` and `retain route-target all` on EVPN '
        'Spines/RRs, synchronize `vn-segment` L2VNI/L3VNI IDs across all leaves, '
        'and verify underlay `/32` NVE loopback reachability at MTU >= 1550.',
    rule:
        'Never debug VXLAN encapsulation until `show bgp l2vpn evpn` shows the '
        'remote Type-2 route AND `show nve peers` shows the remote VTEP UP.',
    variants: [
      PlaybookVariant(
        'Arista EOS',
        '`show bgp evpn route-type mac-ip` and `show vxlan vtep`',
      ),
      PlaybookVariant(
        'NX-OS',
        '`show bgp l2vpn evpn` and `show l2route evpn mac-ip all`',
      ),
      PlaybookVariant(
        'Junos',
        '`show evpn database` and `show ethernet-switching table`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'evpn-silent-host',
    title:
        'Silent host (printer/BMC/VIP) unreachable across EVPN or Routed Access',
    subjects: ['evpn', 'vxlan', 'fabric', 'routed access'],
    signals: [
      'silent host',
      'printer unreachable until ping',
      'arp aged out',
      'host unreachable until it talks',
    ],
    meaning:
        'In Symmetric EVPN or L3/LISP fabrics, an edge leaf only injects a '
        '`/32` EVPN Type-2 route while an active ARP + MAC exists locally. '
        'Wait for ARP/MAC timers to age out on a quiet printer or failover VIP '
        'and remote leaves lose the `/32` route completely!',
    causes: [
      'Quiet device never sends unsolicited traffic or Gratuitous ARP, so MAC '
          'table ages out (300 s default) before ARP cache (or ARP expires with '
          'suppressed unknown-unicast broadcast ARP Glean disabled).',
      'Remote leaf only has the Type-2 `/32` host route (no Type-5 `/24` '
          'subnet summary advertised from leaves hosting that VLAN), so unknown '
          'destinations in that subnet drop at ingress instead of triggering ARP glean.',
      'ARP Glean / unknown-unicast ARP throttling disabled on the Anycast Gateway SVI.',
    ],
    checks: [
      PlaybookCheck(
        'show ip arp <host-ip> vrf <name>',
        'check whether host is `Incomplete` or absent on its local leaf',
      ),
      PlaybookCheck(
        'show bgp l2vpn evpn vrf <name>',
        'verify whether a Type-5 IP-Prefix `/24` fallback exists in addition to Type-2 `/32`s',
      ),
    ],
    fix:
        'Advertise the subnet `/24` as an EVPN Type-5 prefix route (`advertise '
        'pip` / `redistribute direct` into EVPN VRF) OR run an Anycast Gateway '
        'subnet route with ARP glean / periodic proactive ARP refresh (`arp '
        'sync`) tuned slightly shorter than MAC aging.',
    rule:
        'Pure Type-2 host routing without Type-5 subnet fallback or active ARP '
        'glean breaks silent printers, IPMIs, and standby appliances.',
    variants: [
      PlaybookVariant(
        'NX-OS',
        '`show ip route <subnet> vrf <name>` and `show ip arp internal event-history glean`',
      ),
      PlaybookVariant(
        'Arista EOS',
        '`show ip virtual-router` and `show bgp evpn route-type ip-prefix`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'evpn-esi-df-duplicate-bum',
    title: 'EVPN All-Active ESI duplicate BUM packets or blackholed ingress',
    subjects: ['evpn', 'esi', 'vxlan'],
    signals: [
      'duplicate bum',
      'duplicate packets on esi',
      'df election split',
      'designated forwarder',
      'esi mismatch',
      'all-active duplicate',
    ],
    meaning:
        'In multi-homed EVPN Ethernet Segments, Type-4 routes must match so '
        'exactly ONE peer leaf wins Designated Forwarder (DF) for BUM traffic '
        'per VLAN/Ethernet-Tag. When peers disagree, both forward BUM packets '
        '(duplicates) or both stay non-DF (BUM blackhole).',
    causes: [
      'Different 10-byte Ethernet Segment Identifier (`ESI`) values configured '
          'on the two access leaves wired to the same server LACP bundle.',
      'Mismatched LACP System-ID (`lacp system-mac`) on the two leaves, causing '
          'the server to place only one link Active/Bundled or flap continuously.',
      'Type-4 Ethernet Segment routes filtered or missing `ES-Import` RT, '
          'leaving each leaf thinking it is the sole DF ("split-brain DF").',
    ],
    checks: [
      PlaybookCheck(
        'show bgp l2vpn evpn route-type 4',
        'verify both/all leaves appear under the exact same 10-byte ESI',
      ),
      PlaybookCheck(
        'show evpn ethernet-segment detail',
        'verify DF role (`DF` vs `NDF`) per VLAN/service and identical LACP System-ID',
      ),
      PlaybookCheck(
        'show bgp l2vpn evpn route-type 1',
        'confirm EAD/ES + EAD/EVI routes exist for fast aliasing and split-horizon label',
      ),
    ],
    fix:
        'Make the 10-byte ESI and LACP system-ID identical across every leaf '
        'attached to the host bond, allow Type-1 and Type-4 routes unobstructed '
        'with `ES-Import` RT, and check DF election mode (`mod` vs `hrw`).',
    rule:
        'One host LACP bond = one identical 10-byte ESI and one LACP system-ID '
        'across all attached leaves.',
    variants: [
      PlaybookVariant(
        'Junos',
        '`show evpn instance extensive` (Designated forwarder per ESI/VLAN)',
      ),
      PlaybookVariant('Arista EOS', '`show bgp evpn ethernet-segment`'),
    ],
  ),
  DiagnosticPlaybook(
    id: 'mpls-vpn-label-blackhole',
    title: 'MPLS L3VPN route present in VRF RIB yet ping/data blackholes',
    subjects: ['mpls', 'l3vpn', 'vrf', 'ldp'],
    signals: [
      'mpls black hole',
      'mpls blackhole',
      'vpn label blackhole',
      'route in vrf but ping fails',
      'vrf ping fails over mpls',
      'lsp broken',
    ],
    meaning:
        'BGP VPNv4 control plane succeeded (the PE installed the remote customer '
        'prefix), so control-plane RT import works — yet the MPLS data-plane LSP '
        'between PEs is broken, untagged, or fragmented.',
    causes: [
      'PE Loopback `/32` was advertised as a summary `/24` or `/16` in IGP: '
          'LDP binds labels only to the EXACT prefix in the RIB, breaking the '
          'LSP into `untagged`/`pop` at an intermediate P router!',
      'Intermediate P router dropped LDP or missed `mpls ip` on one ECMP '
          'link, creating a partial IP-unlabeled hole inside the label stack.',
      'MPLS MTU not raised by >=8-12 bytes above customer IP MTU, dropping '
          'labeled full-size frames silently (especially when ICMP Fragmentation '
          'Needed gets dropped inside P-core VRFs).',
    ],
    checks: [
      PlaybookCheck(
        'show ip cef vrf <vrf> <remote-prefix>',
        'confirm `label` stack shows TWO valid labels (`transport` + `VPN`), NEVER `untagged` or `drop`',
      ),
      PlaybookCheck(
        'traceroute mpls ipv4 <remote-pe-loopback>/32',
        'proves hop-by-hop in the data plane which exact P router swaps vs drops the transport LSP',
      ),
      PlaybookCheck(
        'show mpls forwarding-table <remote-pe-loopback>',
        'check Outgoing Label vs `Pop` (only PHP penultimate router may `Pop`)',
      ),
    ],
    fix:
        'Ensure every PE loopback is `/32` end-to-end with zero ABR/area '
        'summarization, enable LDP/SR-MPLS on EVERY IGP core link, and raise '
        'core interface MPLS MTU (`mpls mtu 1530+` or jumbo 9000).',
    rule:
        'Never advertise or summarize PE loopbacks away from `/32` in MPLS '
        'cores; `show ip cef vrf <vrf> <prefix>` showing `untagged` is instant proof of a broken LSP.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show cef vrf <vrf> <prefix> hardware egress` and `traceroute mpls ipv4 <pe>/32`',
      ),
      PlaybookVariant(
        'Junos',
        '`show route table <vrf>.inet.0 <prefix> extensive` (`Push ...` labels)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'sr-te-policy-down',
    title: 'SR-TE policy down or traffic not steering into Colored SR policy',
    subjects: ['segment routing', 'sr-te', 'sr-mpls', 'srv6'],
    signals: [
      'sr-te policy down',
      'policy down',
      'bsid unresolved',
      'srgb mismatch',
      'not steering into sr-te',
    ],
    meaning:
        'Either the Segment Routing Traffic Engineering candidate path failed '
        'constraint/PCEP/SID resolution (staying DOWN), or the SR-TE policy is '
        'UP (`BSID` active) yet BGP routes carry no matching Color extended community.',
    causes: [
      'Dynamic candidate path constraints (e.g., `metric latency` + `affinity '
          'exclude` + `disjoint-path`) have NO feasible path in the TE/IGP '
          'database, OR IS-IS/OSPF TE extensions (`distribute link-state`) are off.',
      'Explicit segment list references an Adj-SID or Prefix-SID outside peer '
          'SRGB/SRLB, or pushes more SIDs than headend ASIC Maximum SID Depth (`MSD`).',
      'Policy is UP, yet BGP Color community `Color:0:<N>` was stripped or '
          'BGP `next-hop` does not match the policy Endpoint `/32` (unless `CO` '
          'color-only flag is set).',
    ],
    checks: [
      PlaybookCheck(
        'show segment-routing traffic-eng policy detail',
        'check `Status` (`UP` vs `DOWN`), `Binding SID`, `Candidate paths`, and failure reason',
      ),
      PlaybookCheck(
        'show bgp <prefix>',
        'confirm `Color:<N>` community and `NEXT_HOP` match `(Color, Endpoint)` of the SR-TE policy',
      ),
      PlaybookCheck(
        'show isis segment-routing label-table',
        'check SRGB bounds and whether every hop\'s Prefix-SID is resolved',
      ),
    ],
    fix:
        'Enable `mpls traffic-eng` / `distribute link-state` across IGP, keep '
        'SID stacks <= platform MSD, verify SRGB alignment, and preserve BGP '
        '`extcommunity` (`Color`) end-to-end.',
    rule:
        'Automated SR-TE steering only triggers when BGP `NEXT_HOP` + `Color` '
        'extended community match an `UP` policy\'s `(Endpoint, Color)`.',
    variants: [
      PlaybookVariant(
        'IOS-XR',
        '`show segment-routing traffic-eng policy color <N> detail` and `show pcep lsp`',
      ),
      PlaybookVariant('Junos', '`show spring-traffic-engineering lsp detail`'),
    ],
  ),
  DiagnosticPlaybook(
    id: 'fec-link-mismatch',
    title:
        '25G / 100G / 400G link stays down despite healthy Tx/Rx light (FEC mismatch)',
    subjects: ['fec', 'rs-fec', '100g', '25g', '400g', 'qsfp', 'sfp28'],
    signals: [
      'fec mismatch',
      'link stays down with good light',
      'good rx power but link down',
      'not coming up 100g',
      'not coming up 25g',
      'breakout link down',
    ],
    meaning:
        'At 25G/100G/400G, both transceivers see healthy Rx optical power yet '
        'PCS lane alignment/sync fails immediately whenever one side runs '
        'RS-FEC (Clause 91/108), FC-FEC (Clause 74), or No-FEC while the peer '
        'expects another FEC mode (or auto-negotiation mismatch).',
    causes: [
      'FEC mode asymmetry between switch ASIC and server NIC or DWDM muxponder '
          '(for example, switch defaults to `rs-fec` on 100G/25G SR4 while peer '
          'defaults to `off` on LR4/DAC or `base-r` FC-FEC).',
      '100G->4x25G breakout port speed/lane mode not configured on the switch '
          'quad (`hardware profile portmode` or `speed 25g` vs 100g), or '
          'auto-negotiation enabled on only one side of a 25G/100G DAC.',
      'Wrong transceiver optic wavelength/lane count (for example 100G-LR4 '
          '4x25G WDM plugged opposite 100G-PSM4 or 40GBASE-LR4).',
    ],
    checks: [
      PlaybookCheck(
        'show interfaces <intf> capabilities | include Fec|Speed',
        'lists actual configured vs peer-negotiated FEC (`cl91-rs-fec`, `cl74-fc-fec`, `off`) and speed',
      ),
      PlaybookCheck(
        'show interfaces transceiver details',
        'proves Tx/Rx dBm optical power is healthy and eliminates dark-fiber guesses',
      ),
      PlaybookCheck(
        'ethtool --show-fec eth0 && ethtool eth0',
        'on Linux/GPU servers, reveals host NIC auto-neg + FEC setting (`RS` vs `BaseR` vs `Off`)',
      ),
    ],
    fix:
        'Match FEC explicitly on both link ends (`fec cl91-rs-fec`, `fec '
        'cl108`, or `fec off` for short 100G-LR4 when peer cannot run RS-FEC) '
        'and synchronize `no negotiation auto` when linking across optics/patch '
        'panels.',
    rule:
        'Good Tx/Rx dBm + dead 25G/100G/400G link = check FEC mode and breakout/'
        'auto-neg parity BEFORE ordering new fiber.',
    variants: [
      PlaybookVariant(
        'NX-OS / EOS',
        '`show interface Eth1/1 capabilities` (`fec`) and `show interface Eth1/1 phy detail`',
      ),
      PlaybookVariant(
        'Junos',
        '`show interfaces et-0/0/0 extensive | match FEC`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'optical-power-degradation',
    title:
        'Optical link errors or flapping from low Rx power, overload, or dying laser',
    subjects: ['fiber', 'optic', 'sfp', 'qsfp', 'dom', 'ddm', 'rx power'],
    signals: [
      'low rx power',
      'rx power too low',
      'optical power low',
      'rx overload',
      'fiber crc errors',
      'dirty fiber',
      'high bias current',
    ],
    meaning:
        'Digital Optical Monitoring (`DOM`/`DDM`) separates dirty/bent fiber '
        '(low Rx at far end while local Tx is nominal), high-power saturation '
        '(`Rx > overload` with ER/ZR optics over short patch cables), and '
        'aging transmitter lasers (elevated Tx bias current + falling Tx dBm).',
    causes: [
      'Contaminated ferrule end-face, macro-bend pinch in cabinet routing, or '
          'loose LC/MPO latch attenuating signal near receiver sensitivity.',
      'Wrong fiber mode/polish: Single-Mode vs Multimode core mismatch (9 um vs '
          '50/62.5 um) or green 8-deg APC mated into flat blue UPC.',
      'No optical attenuator on 40 km ER / 80 km ZR optics over a short cross-'
          'connect — saturating the photodiode (`Rx Overload`).',
    ],
    checks: [
      PlaybookCheck(
        'show interfaces <intf> transceiver details',
        'compare Tx Power, Rx Power, Laser Bias Current (mA), and alarm/warn thresholds',
      ),
      PlaybookCheck(
        'show interfaces <intf> counters errors',
        'look for Input Errors, CRC/FCS, PCS block errors, and pre-FEC/post-FEC uncorrectable drops',
      ),
    ],
    fix:
        'Inspect and clean BOTH cable ferrules AND transceiver barrels with a '
        'one-click optical cleaner + fiber scope, add inline fixed dB attenuators '
        'for ER/ZR short links, replace aged high-bias SFPs, and verify SMF vs MMF match.',
    rule:
        'Never guess at a CRC-incrementing fiber link — read DOM Tx/Rx at BOTH '
        'ends simultaneously to isolate Tx laser death vs span attenuation.',
    variants: [
      PlaybookVariant('Junos', '`show interfaces diagnostics optics <intf>`'),
      PlaybookVariant(
        'Linux',
        '`ethtool -m <iface>` (DOM Rx/Tx power + thresholds)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'pfc-pause-storm',
    title: 'RoCEv2 / RDMA fabric stall or PFC Pause Storm',
    subjects: ['pfc', 'roce', 'rocev2', 'rdma', 'lossless'],
    signals: [
      'pfc pause storm',
      'pause storm',
      'pfc watchdog',
      'head of line blocking',
      'roce stall',
      'pause frames flooding',
    ],
    meaning:
        'Continuous IEEE 802.1Qbb PAUSE XOFF frames are backpressuring queues '
        'from a slow/jammed receiver through leaf and spine tiers, causing '
        'Head-of-Line blocking and freezing innocent flows across the fabric.',
    causes: [
      'Broken/hung server NIC emitting continuous XOFF PAUSE frames ("deadlock / '
          'jabbering NIC"), or PFC Watchdog absent/disabled.',
      'Missing or over-high ECN thresholds (`WRED/ECN` never fires before '
          'PFC XOFF fills buffer), preventing DCQCN from slowing senders smoothly.',
      'RoCEv2 DSCP marking misaligned with the switch lossless CoS queue (e.g., '
          'DSCP 26 dropped or mapped into a lossy queue while PFC pauses another), '
          'or transient loop / asymmetric microbursts.',
    ],
    checks: [
      PlaybookCheck(
        'show interface counters priority-flow-control',
        'identify which exact interface shows soaring Rx Pause frames (victim vs originator: highest Tx Pause downstream is suspect)',
      ),
      PlaybookCheck(
        'show qos pfc watchdog',
        'verify if PFC watchdog detected jammed queues and shut down the offending port cleanly',
      ),
      PlaybookCheck(
        'show qos queueing interface <intf>',
        'confirm ECN marked packets > 0 and tail drops = 0 on the lossless RoCE queue',
      ),
    ],
    fix:
        'Enable PFC Watchdog everywhere (detect stuck PAUSE within 100-200 ms '
        'and action drop/errdisable), verify DSCP->TC->PFC CoS consistency on '
        'every NIC and switch hop, and lower WRED/ECN min/max thresholds well '
        'below PFC XOFF.',
    rule:
        'PFC without ECN + PFC Watchdog is a fabric-wide freeze waiting to happen; '
        'follow Tx-Pause vs Rx-Pause upstream-to-downstream to find the true culprit.',
    variants: [
      PlaybookVariant(
        'Arista EOS',
        '`show priority-flow-control counters` and `show qos interfaces <intf>`',
      ),
      PlaybookVariant(
        'Linux NIC',
        '`ethtool -S <iface> | grep -E "pause|ecn|cnp|out_of_seq"`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'ecmp-hash-polarization',
    title: 'CLOS ECMP hash polarization or single-uplink saturation',
    subjects: ['ecmp', 'lag', 'port-channel', 'spine', 'leaf'],
    signals: [
      'hash polarization',
      'ecmp imbalance',
      'uneven ecmp',
      'one link saturated',
      'polarised hashing',
      'polarized hashing',
    ],
    meaning:
        'Total fabric uplink capacity looks empty on average, yet one spine '
        'or port-channel member saturates and drops packets because adjacent '
        'tiers reuse the exact same hash seed or a few huge elephant flows '
        '(AI/backup/GRE tunnels) share one 5-tuple.',
    causes: [
      'Multi-tier switches compute identical L3/L4 CRC hashes (`hash '
          'polarization`): tier-1 sends subset X to link 1, and tier-2 sees only '
          'subset X and hashes it identically onto one downlink!',
      'Few massive long-lived flows (single VXLAN/GRE tunnel or elephant RDMA/'
          'backup TCP stream) carry identical outer 5-tuple so static ECMP '
          'cannot split one elephant across links.',
      'Symmetric hashing (`symmetric` flag) vs non-L4 fallback: encrypted/'
          'non-IP traffic falls back to L2/L3-only fields missing UDP/TCP ports.',
    ],
    checks: [
      PlaybookCheck(
        'show interface counters | include Eth|Po',
        'compare per-uplink Tx/Rx Mbps across every Spine uplink and LAG member',
      ),
      PlaybookCheck(
        'show port-channel load-balance forwarding-path interface <po> src-ip <src> dst-ip <dst>',
        'proves deterministically which link a specific flow takes',
      ),
    ],
    fix:
        'Configure unique per-switch/per-tier ECMP & LAG hash seeds (`ip '
        'load-sharing` / `port-channel load-balance seed`), include L4 ports in '
        'hash fields + VXLAN outer-UDP entropy, and use Dynamic Load Balancing '
        '(DLB) or parallel streams for elephant workloads.',
    rule:
        'Never leave the same default ECMP hash seed across Tier-1 Leaf and '
        'Tier-2 Spine switches in a multi-stage CLOS fabric.',
    variants: [
      PlaybookVariant(
        'Arista EOS',
        '`show load-balance hardware` and `load-balance policies`',
      ),
      PlaybookVariant(
        'NX-OS',
        '`show port-channel load-balance` and `show hardware profile ecmp`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'tcp-in-flight-retransmits',
    title:
        'Single-flow TCP stalls (retransmits, SACK dup-ACKs, ZeroWindow, or small rwnd)',
    subjects: ['tcp', 'throughput', 'transfer', 'wan'],
    signals: [
      'tcp retransmissions',
      'duplicate acks',
      'out of order packets',
      'zero window',
      'tcp stalls while ping works',
    ],
    meaning:
        'ICMP ping stays clean yet file transfers/APIs crawl because TCP either '
        'sees microburst drops (3+ Duplicate ACKs -> fast retransmit / cwnd cut), '
        'packet reordering across asymmetric paths, or receiver application backpressure (`TCP ZeroWindow`).',
    causes: [
      'True packet loss or policer tail-drops under bursty windows: receiver '
          'sends Duplicate ACKs (SACK blocks), sender halves `cwnd`.',
      'Receiver application stalled (`ZeroWindow` probes every few seconds): '
          'network is innocent — the receiving server disk/thread is full and '
          'advertised `Win=0`.',
      'BDP / Window Scaling ceiling: missing RFC 7323 `wscale` caps flight '
          'size at 64 KB (just 5 Mbps over a 100 ms WAN), or asymmetric ECMP/'
          'reordered queues trigger false fast-retransmits.',
    ],
    checks: [
      PlaybookCheck(
        'ss -tin dst <peer-ip>',
        'separates `retrans` (network loss), `rwnd_limited` / small `wscale` (receiver/window limit), and `cwnd` collapse',
      ),
      PlaybookCheck(
        'tshark -r trace.pcap -q -z io,stat,1,"tcp.analysis.retransmission","tcp.analysis.zero_window"',
        'proves in one second whether drops come from network retransmissions or application ZeroWindow',
      ),
    ],
    fix:
        'If ZeroWindow appears, scale or tune the receiving app/disk/socket '
        'buffer; if `wscale` is absent, fix middleboxes stripping TCP options; '
        'if retransmissions correlate cleanly with WAN bursts, add outbound '
        'shaping or switch high-BDP WAN senders to BBR.',
    rule:
        'One capture or `ss -ti` output splits TCP performance complaints into '
        'sender (`cwnd`/pacing), network (`retrans`), or receiver (`ZeroWindow`) in 30 seconds.',
    variants: [
      PlaybookVariant(
        'Linux',
        '`nstat -az TcpExtTCPFastRetrans TcpExtTCPLossProbes TcpRetransSegs`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'conntrack-ephemeral-exhaustion',
    title:
        'Linux / Firewall conntrack table full or ephemeral source-port exhaustion',
    subjects: [
      'conntrack',
      'nf_conntrack',
      'linux',
      'firewall',
      'snat',
      'nat',
      'load balancer',
    ],
    signals: [
      'conntrack table full',
      'nf_conntrack: table full',
      'ephemeral port exhaustion',
      'time_wait exhaustion',
      'syn backlog full',
      'cannot assign requested address',
    ],
    meaning:
        'Connection rate or long-lived idle state exceeded the Linux kernel '
        '`nf_conntrack_max` table OR SNAT/client ephemeral ports (`32768-60999` '
        '~28k per IP toward the same `(dst_ip, dst_port)` tuple) ran out, '
        'silently dropping new connections while CPU looks idle.',
    causes: [
      '`nf_conntrack` table full from high churn (DNS/short HTTP/health checks) '
          'with long default established timeout (432,000 s = 5 days!) or '
          'unnecessary conntrack on pure transit routers.',
      'Single SNAT IP exhausting 28k-64k ports when talking repeatedly to ONE '
          'busy upstream API IP:port (`EADDRNOTAVAIL`), or TIME_WAIT collision.',
      'SYN backlog (`somaxconn` / `tcp_max_syn_backlog`) saturated before '
          'application `accept()` drains.',
    ],
    checks: [
      PlaybookCheck(
        'conntrack -S && sysctl net.netfilter.nf_conntrack_count net.netfilter.nf_conntrack_max',
        'shows `insert_failed` / `drop` and exact table utilization',
      ),
      PlaybookCheck(
        'ss -tan state time-wait | wc -l && sysctl net.ipv4.ip_local_port_range',
        'measures ephemeral tuple saturation toward hot destinations',
      ),
      PlaybookCheck(
        'dmesg -T | grep -i "table full\\|SYN flooding"',
        'proves exact kernel drop trigger',
      ),
    ],
    fix:
        'Use a pool of multiple SNAT IPs (remember uniqueness is per 4/5-tuple!), '
        'keepalive/connection pooling upstream, raise `nf_conntrack_max` (and '
        'matching hashsize `max/4`), add `NOTRACK` on stateless transit flows, and '
        'avoid `tcp_tw_recycle` (removed/breaks NAT!).',
    rule:
        'A single SNAT IP maxes out around ~28k-60k concurrent connections per '
        'destination IP:port tuple; use pooled SNAT IPs + HTTP/gRPC connection '
        'reuse, never dangerous `tcp_tw_recycle` hacks.',
    variants: [
      PlaybookVariant(
        'Linux',
        r'`conntrack -L | awk "{print $1,$2,$3}" | sort | uniq -c | sort -nr | head`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'dnssec-servfail',
    title: 'DNS resolution returns SERVFAIL on DNSSEC-validating resolvers',
    subjects: ['dnssec', 'dns'],
    signals: [
      'dnssec servfail',
      'servfail with dnssec',
      'dnssec validation failing',
      'bogus dnssec',
      'expired rrsig',
      'ds record mismatch',
    ],
    meaning:
        'Authoritative nameservers answered the query, yet recursive resolvers '
        '(1.1.1.1, 8.8.8.8, 9.9.9.9, enterprise Unbound/BIND) threw away the '
        'answer and returned `SERVFAIL` because cryptographic DNSSEC chain validation failed.',
    causes: [
      'Parent registrar `DS` record hash does not match the child zone active '
          'KSK (`DNSKEY` keytag mismatch after registrar/DNS provider transfer).',
      'Zone `RRSIG` expired without automatic re-signing, OR validating resolver '
          'system clock (`NTP`) drifted outside signature validity window!',
      'Middlebox/firewall blocking UDP fragmented DNS responses (>1232 B) or '
          'blocking TCP port 53 fallback (`dig +dnssec +tcp` works while UDP fails).',
    ],
    checks: [
      PlaybookCheck(
        'dig @8.8.8.8 <domain> +cd +dnssec',
        'if `+cd` (Checking Disabled) succeeds while normal lookup gives `SERVFAIL`, DNSSEC validation is 100% the culprit!',
      ),
      PlaybookCheck(
        'delv @9.9.9.9 <domain> A +rtrace',
        'prints the exact broken trust-chain step (`expired RRSIG`, `DS mismatch`, or `no RRSIG`)',
      ),
      PlaybookCheck(
        'dig @<auth-ns> <domain> +dnssec +bufsize=1232',
        'checks EDNS0 fragmentation / TCP 53 path directly to authoritative servers',
      ),
    ],
    fix:
        'Remove stale DS at the registrar BEFORE switching DNS providers (or '
        'import matching ZSK/KSK during transfer), sync NTP on resolvers, '
        're-sign expired zones, and permit TCP port 53 + set EDNS0 to 1232 bytes.',
    rule:
        '`dig <domain> +cd` returning NOERROR when normal `dig <domain>` gives '
        'SERVFAIL is instant proof of broken DNSSEC (or drifted resolver NTP clock).',
    variants: [
      PlaybookVariant(
        'Unbound / BIND',
        '`unbound-control lookup <zone>` and `dig DS <domain> @<parent-ns>`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'tls-handshake-failure',
    title:
        'TLS / HTTPS handshake fails (chain gap, SNI, ALPN, cipher or inspection)',
    subjects: ['tls', 'ssl', 'https'],
    signals: [
      'tls handshake failing',
      'ssl handshake failure',
      'handshake failure',
      'incomplete cert chain',
      'cipher mismatch',
      'tls reset',
    ],
    meaning:
        'TCP port 443 connected cleanly (3-way handshake succeeded), then the '
        'server or client aborted during `ClientHello` / `ServerHello` / '
        'certificate verification.',
    causes: [
      'Missing Intermediate CA certificate on the server (`fullchain.pem`): '
          'desktop browsers cache intermediates and mask the bug, while Linux/'
          'curl/IoT/Java fail immediately.',
      'Client does not send matching SNI (`servername`), hits a fallback self-'
          'signed cert, or server enforces TLS 1.3-only / stricter cipher list '
          'than legacy client supports.',
      'Inline corporate TLS inspection proxy / firewall resets flows on ECH, '
          'QUIC/HTTP3, pinned mobile/API certificates (certificate pinning fails '
          'MITM re-signing), or clock drift.',
    ],
    checks: [
      PlaybookCheck(
        'openssl s_client -connect <host>:443 -servername <host> -showcerts',
        'prints every cert sent by server (`Verify return code: 0 (ok)` vs `21 unable to verify first cert`), negotiated TLS version, and cipher',
      ),
      PlaybookCheck(
        'tshark -r trace.pcap -Y "tls.alert_message or tls.handshake"',
        'shows exact TLS Alert code (`handshake_failure`, `unknown_ca`, `certificate_expired`, `unrecognized_name`) and which side sent it',
      ),
    ],
    fix:
        'Install the full intermediate certificate chain on the server/LB, check '
        'client/server clock via NTP, exempt cert-pinned endpoints from inline '
        'SSL decryption, and align TLS 1.2/1.3 cipher support.',
    rule:
        'Run `openssl s_client -servername <fqdn> -showcerts` first — 80% of '
        '"mysterious HTTPS failures" are missing intermediates, SNI mismatch, or '
        'expired leaf/proxy CAs.',
    variants: [
      PlaybookVariant(
        'PowerShell / curl',
        '`curl.exe -vkI https://<host>` (verify issuer CN vs corporate MITM CA)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'ipsec-anti-replay-qos',
    title:
        'IPsec ESP silent packet drops under load (anti-replay window or QoS)',
    subjects: ['ipsec', 'esp', 'vpn'],
    signals: [
      'anti-replay',
      'anti replay',
      'replay error',
      'esp drops under load',
      'qos breaking ipsec',
    ],
    meaning:
        'The IPsec tunnel stays UP with normal Phase-1 and Phase-2 SAs, yet '
        'high-throughput or QoS-differentiated traffic drops silently because '
        'reordered ESP packets arrive with sequence numbers outside the '
        'receiver\'s anti-replay sliding window.',
    causes: [
      'QoS policy on the WAN router or carrier prioritizes VoIP/critical DSCP '
          'ahead of bulk traffic *that both share the exact same IPsec SA*, '
          'causing bulk packets to overtake earlier packets beyond the default '
          '64-packet anti-replay window.',
      'Per-packet load balancing (rather than per-flow ECMP) across parallel '
          'WAN paths reorders ESP sequence numbers.',
      'MTU fragmentation before or after ESP without `df-bit clear` / TCP MSS clamp.',
    ],
    checks: [
      PlaybookCheck(
        'show crypto ipsec sa detail | include replay|pkts',
        'look directly at `pkts in err (replay): <increasing>` while IKE/IPsec stay UP',
      ),
      PlaybookCheck(
        'show policy-map interface <wan-intf>',
        'checks whether QoS queuing is reordering outer DSCP markings from a single tunnel',
      ),
    ],
    fix:
        'Widen the IPsec replay window (`crypto ipsec security-association '
        'replay window-size 512` or `1024`), avoid placing different QoS queues '
        'inside a single ESP SA (or run separate SAs/tunnels per QoS class), and '
        'use per-flow ECMP instead of per-packet balancing.',
    rule:
        'Never put multi-queue priority QoS *behind* a single IPsec SA with a '
        'tiny 64-packet replay window — fast voice packets cause bulk TCP drops via anti-replay.',
    variants: [
      PlaybookVariant(
        'ASA / FTD',
        '`show crypto ipsec sa detail` (`inbound esp sas` replay counters)',
      ),
      PlaybookVariant(
        'Linux strongSwan',
        '`ip -s xfrm state` (`replay-window`, `replay_error` counters)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'dot1x-coa-reauth-fail',
    title: 'RADIUS CoA failing or endpoint stuck in Quarantine / Pre-auth VLAN',
    subjects: ['802.1x', 'dot1x', 'ise', 'clearpass', 'nac', 'coa'],
    signals: [
      'coa failing',
      'coa blocked',
      'stuck in quarantine vlan',
      'posture vlan not changing',
      'dacl failed',
      '3799 blocked',
    ],
    meaning:
        'Initial authentication/MAB worked, yet dynamic policy changes (posture '
        'remediation, guest portal redirect, or quarantine) fail because the '
        'RADIUS server\'s Change of Authorization (CoA, UDP 3799) packet never '
        'reaches or is rejected by the switch/WLC.',
    causes: [
      'Firewall/ACL/CoPP blocks unsolicited server-to-switch `UDP 3799` '
          '(CoA is initiated FROM ISE/ClearPass TO the switch/WLC, unlike normal '
          'RADIUS 1812 which is switch-initiated!).',
      'Missing `aaa server radius dynamic-author` client IP or mismatched '
          'shared secret on the switch (`NAS-IP-Address` differs from management source).',
      'Downloadable ACL (`dACL`) syntax error on the switch or missing `ip '
          'device tracking` / `device-sensor`, causing endpoint IP/DHCP renewals '
          'not to re-trigger posture clearance.',
    ],
    checks: [
      PlaybookCheck(
        'show aaa clients / show running-config | section dynamic-author',
        'confirms dynamic-author (RFC 5176 CoA) server IPs and shared keys exist on UDP 3799',
      ),
      PlaybookCheck(
        'show authentication sessions interface <intf> details',
        'check Applied dACL, Status (`Authz Failed` vs `Success`), `Session-ID`, and IP binding',
      ),
      PlaybookCheck(
        'show radius statistics',
        'look for `CoA-Request` received vs `CoA-NAK` sent or zero received',
      ),
    ],
    fix:
        'Permit `UDP 3799` cleanly from all NAC Policy Nodes (PSNs) to switch/'
        'WLC management IPs in firewalls and CoPP, configure matching `aaa server '
        'radius dynamic-author` secrets + `source-interface`, and bounce-host '
        '(`CoA Terminate` vs `Reauth`) so endpoint re-triggers DHCP on VLAN flip.',
    rule:
        'Normal RADIUS auth goes Switch -> Server (UDP 1812); CoA goes Server -> '
        'Switch (UDP 3799). Firewalls that only allow outbound return traffic kill CoA every time.',
    variants: [
      PlaybookVariant(
        'ArubaOS-CX / Switch',
        '`show radius dyn-authorization` and `show port-access clients detail`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'ptp-sync-drift',
    title: 'IEEE 1588 PTP clock not locking, drifting, or GM flapping',
    subjects: ['ptp', '1588', 'ieee 1588'],
    signals: [
      'ptp not locking',
      'ptp drift',
      'ptp offset high',
      'grandmaster flapping',
      'bmca flapping',
      'ptp asymmetry',
    ],
    meaning:
        'PTP hardware/software clocks fail to converge or swing past microsecond '
        'tolerances because the path crosses non-PTP queuing switches, forward/'
        'reverse fiber lengths differ, or BMCA keeps flipping Grandmasters.',
    causes: [
      'A non-PTP-aware switch or L2 media converter in the path injects variable '
          'queuing delay (`PDV`) without Transparent Clock correctionField updates.',
      'Forward vs reverse path asymmetry (different CWDM wavelengths, '
          'unequal patch cords, or asymmetric ECMP L3 forwarding) biases PTP\'s '
          'assumed `(t_forward + t_reverse) / 2` formula (200 m asymmetry = ~500 ns error!).',
      'PTP domain number (`0`, `24`, `44`, etc.) or Telecom Profile (`G.8275.1` '
          'L2 vs `G.8275.2` L3 / `Default 1588`) mismatch, or Sync/Announce '
          'multicast dropped by IGMP/CoPP.',
    ],
    checks: [
      PlaybookCheck(
        'show ptp clock && show ptp port',
        'check state (`SLAVE` vs `FREERUN`/`HOLDOVER`), Mean Path Delay stability, Offset From Master (ns), and GM ID',
      ),
      PlaybookCheck(
        'show ptp foreign-masters-record',
        'detects competing Grandmasters causing BMCA flip-flops',
      ),
    ],
    fix:
        'Replace every non-PTP switch in the clock path with a hardware Boundary '
        'Clock or Transparent Clock, lock PTP domain/profile/rates identically '
        'across Grandmaster and slaves, match Tx/Rx fiber asymmetry, and '
        'prioritize PTP Event packets (`UDP 319` / `0x88F7`) in QoS PQ.',
    rule:
        'PTP assumes symmetric delay; software timestamps or a single ordinary '
        'store-and-forward switch anywhere in the path destroys microsecond lock.',
    variants: [
      PlaybookVariant(
        'Linux ptp4l',
        '`pmc -u -b 0 "GET CURRENT_DATA_SET"` and `journalctl -u ptp4l` (rms/freq/delay)',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'k8s-cni-pod-egress',
    title:
        'Kubernetes pod-to-pod cross-node traffic or NetworkPolicy egress failing',
    subjects: ['kubernetes', 'k8s', 'pod', 'cni', 'cilium', 'calico'],
    signals: [
      'pod to pod failing',
      'cross-node pod traffic failing',
      'pod egress blocked',
      'networkpolicy blocking dns',
      'cni mtu',
    ],
    meaning:
        'Pods on the SAME worker node talk cleanly, yet cross-node Pod IPs or '
        'external egress fail because VXLAN/Geneve/IPIP overlay encapsulation '
        'exceeds node MTU, underlay security groups drop CNI overlay ports, or '
        'a `NetworkPolicy` forgot CoreDNS UDP/TCP 53 egress.',
    causes: [
      'Zero-trust default-deny egress `NetworkPolicy` applied to a namespace '
          'without explicitly permitting UDP/TCP port 53 to `kube-system`/'
          'CoreDNS — DNS times out even when target IPs are allowed.',
      'CNI overlay MTU mismatch (e.g. VXLAN 50B or WireGuard encryption inside '
          'a 1500B cloud VPC subnet) drops large TLS/gRPC frames between nodes '
          'while tiny ICMP pod pings succeed!',
      'Node firewall/cloud SG blocking CNI overlay port (VXLAN `4789`, Geneve '
          '`6081`, IPIP `proto 4`, BGP `179`) or asymmetric `rp_filter=1` on node NICs.',
    ],
    checks: [
      PlaybookCheck(
        'kubectl get networkpolicy -A && kubectl describe netpol -n <ns>',
        'verify both ingress AND egress allow-rules (especially UDP/TCP 53 to kube-dns)',
      ),
      PlaybookCheck(
        'ip link show (inside pod and host) + ip route get <remote-pod-ip>',
        'compare pod `eth0` MTU vs CNI `vxlan.calico`/`cilium_vxlan` MTU and host `eth0` MTU',
      ),
      PlaybookCheck(
        'cilium status / hubble observe --verdict DROPPED',
        'shows exact policy or datapath drop reason per packet',
      ),
    ],
    fix:
        'Set CNI pod MTU cleanly below host underlay MTU (1450 for VXLAN over '
        '1500B VPC, or enable jumbo 9001 on nodes), open CNI overlay/BGP ports '
        'between all node SGs, and include explicit UDP/TCP 53 egress in every '
        'default-deny `NetworkPolicy`.',
    rule:
        'Same-node pod ping works + cross-node HTTPS/API hangs = CNI overlay '
        'MTU mismatch or blocked VXLAN/IPIP/Geneve port between nodes.',
    variants: [
      PlaybookVariant(
        'Calico / Cilium',
        '`calicoctl node status` (check BGP peers) or `cilium connectivity test`',
      ),
    ],
  ),
  DiagnosticPlaybook(
    id: 'cloud-gwlb-asymmetric',
    title:
        'AWS / Azure Cloud firewall (GWLB / TGW / NVA) intermittent or asymmetric drop',
    subjects: ['aws', 'azure', 'gwlb', 'nva', 'tgw', 'transit gateway'],
    signals: [
      'appliance mode',
      'gwlb dropping',
      'nva dropping return',
      'source dest check',
      'asymmetric cloud firewall',
    ],
    meaning:
        'Some flows succeed cleanly while cross-AZ connections fail ~50% of the '
        'time because the cloud fabric hashed forward and return packets '
        'through DIFFERENT Availability Zone firewalls or dropped forwarded IP '
        'headers on VM NICs.',
    causes: [
      'AWS Transit Gateway `Appliance Mode` is disabled on the Inspection VPC '
          'attachment: TGW keeps flows AZ-local, so outbound AZ-A -> Firewall-A '
          'and return AZ-B -> Firewall-B drops at the second stateful firewall!',
      '`Source/Dest Check` (AWS EC2 ENI) or `IP Forwarding` (Azure NIC) left '
          'enabled/disabled improperly on router/NVA instances — the cloud '
          'hypervisor drops every transit packet whose src/dst IP is not the VM.',
      'GWLB GENEVE health check failing on one NVA or asymmetric route tables '
          'skipping the GWLB Endpoint (`gwlbe`) on one AZ subnet.',
    ],
    checks: [
      PlaybookCheck(
        'aws ec2 describe-transit-gateway-vpc-attachments --query "TransitGatewayVpcAttachments[*].[VpcId,Options.ApplianceModeSupport]"',
        'verify `ApplianceModeSupport == enable` on the security inspection VPC',
      ),
      PlaybookCheck(
        'aws ec2 describe-network-interfaces --query "NetworkInterfaces[*].SourceDestCheck"',
        'must be `false` on router/NVA forwarding ENIs',
      ),
      PlaybookCheck(
        'aws elbv2 describe-target-health --target-group-arn <gwlb-tg>',
        'confirm all NVA appliances pass GENEVE port 6081 / health probes',
      ),
    ],
    fix:
        'Enable TGW `Appliance Mode` on the inspection VPC, disable Source/Dest '
        'Check (or enable IP Forwarding in Azure) on every firewall/router NIC, '
        'and keep per-AZ `gwlbe` route tables symmetric across all subnets.',
    rule:
        'If ~50% of cross-VPC sessions fail randomly across two AZs, check AWS '
        'TGW `Appliance Mode` and per-AZ `gwlbe` routes before touching firewall rules.',
    variants: [
      PlaybookVariant(
        'Azure',
        '`az network nic show --query enableIpForwarding` and Azure Route Server / vWAN effective routes',
      ),
    ],
  ),
];
