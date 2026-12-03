part of 'networking_catalog.dart';

/// Principal / CCIE-level networking topics added for senior architecture,
/// carrier/SP, data center fabric, security, cloud, wireless RF, optical,
/// timing, Linux/NetDevOps, and enterprise IPv6 reasoning.
const _principalTopics = <NetworkTech>[
  NetworkTech(
    id: 'bgp-add-path',
    name: 'BGP ADD-PATH',
    aliases: ['bgp add-path', 'add-path', 'rfc 7911', 'bgp additional paths'],
    summary:
        'BGP ADD-PATH (RFC 7911) allows a BGP speaker, especially a route '
        'reflector, to advertise multiple paths for the same prefix rather than '
        'only its single best path.',
    mechanism:
        'Normally a BGP speaker overwrites previous advertisements for the same '
        'NLRI from the same peer, so a route reflector hides alternate exit paths '
        'behind its own best-path choice. ADD-PATH negotiates send/receive '
        'capability during OPEN and prepends a 4-byte Path Identifier before each '
        'prefix in UPDATE messages so multiple paths per prefix coexist cleanly, '
        'enabling iBGP multipath, BGP PIC Edge/Core backup paths, and loop-free '
        'diverse-path visibility without extra loopback hops or shadow RRs.',
    whenToUse:
        'Use on route reflectors and ASBRs when clients need diverse paths for '
        'ECMP load sharing, sub-second BGP PIC failover, or optimal-exit routing '
        'across different POPs.',
    tradeoffs:
        'Multiplies RIB/UPDATE memory and CPU linearly with the number of '
        'selected paths advertised, so scope send-limit selection policies '
        'carefully (`all-paths` vs `best-N` vs `group-best`).',
    commands:
        'router bgp 65001\n'
        ' address-family ipv4 unicast\n'
        '  additional-paths select best 2\n'
        '  additional-paths send receive\n'
        '  neighbor 10.255.0.11 additional-paths send receive\n'
        '  neighbor 10.255.0.11 advertise additional-paths best 2',
    verify:
        '`show ip bgp neighbors 10.255.0.11` (confirm Additional Paths send/recv '
        'negotiated) and `show ip bgp <prefix>` (check Path IDs per path).',
    pitfalls:
        'Enabling ADD-PATH on only the sender without matching receive '
        'capability resets or drops the capability cleanly — resulting in silent '
        'single-path reflection. Sending `all` paths on a full Internet table RR '
        'can exhaust client control-plane DRAM.',
    facts: {
      'RFC': 'RFC 7911',
      'Key field': '4-byte Path Identifier prepended to NLRI',
      'Primary gain': 'Eliminates RR path hiding for ECMP and PIC Edge',
      'Caution': 'Filter sent path count (best-2 or group-best) on full tables',
    },
  ),
  NetworkTech(
    id: 'bgp-evpn-irb',
    name: 'EVPN Asymmetric vs Symmetric IRB',
    aliases: [
      'evpn irb',
      'symmetric irb',
      'asymmetric irb',
      'l3vni',
      'l2vni',
      'distributed anycast gateway',
      'arp suppression',
    ],
    summary:
        'EVPN IRB bridges and routes across VXLAN leaves using Distributed '
        'Anycast Gateways, choosing either asymmetric routing on L2VNIs or '
        'symmetric routing through a shared tenant L3VNI.',
    mechanism:
        'In Asymmetric IRB, the ingress leaf routes from source L2VNI directly '
        'into the destination L2VNI and bridges across the fabric; every leaf '
        'must instantiate every destination VLAN/L2VNI. In Symmetric IRB, both '
        'ingress and egress leaves route: ingress leaf routes source L2VNI -> '
        'tenant L3VNI using EVPN Type-2 host /32 (or Type-5 prefix) routes and '
        'rewrites inner DMAC to the egress leaf Router MAC, then the egress leaf '
        'routes L3VNI -> destination L2VNI. Leaves only host the VLANs attached '
        'to local ports.',
    whenToUse:
        'Use Symmetric IRB in multi-rack and multi-tenant data center fabrics so '
        'VLANs and ARP/MAC tables stay local to leaves that actually need them. '
        'Use Asymmetric IRB only in small single-tier fabrics.',
    tradeoffs:
        'Symmetric IRB consumes one L3VNI per VRF and carries Router MAC extended '
        'communities, but scales cleanly when tenants span dozens of subnets and '
        'leaves. Anycast gateway requires identical SVI MAC/IP on all leaves.',
    commands:
        'vrf context TENANT-A\n'
        ' vni 50001\n'
        ' rd auto\n'
        ' address-family ipv4 unicast\n'
        '  route-target both auto evpn\n'
        'interface nve1\n'
        ' member vni 50001 associate-vrf\n'
        'fabric forwarding anycast-gateway-mac 0000.2222.3333',
    verify:
        '`show bgp l2vpn evpn`, `show nve vni`, `show mac address-table` (check '
        'remote Router MAC vs host MACs) and `show ip route vrf TENANT-A`.',
    pitfalls:
        'Mismatched anycast gateway MAC across leaves breaks roaming and ARP. '
        'Forgetting `associate-vrf` on the NVE interface breaks all inter-subnet '
        'symmetric forwarding even when BGP routes look healthy.',
    facts: {
      'Asymmetric': 'Route at ingress only; all leaves must carry all L2VNIs',
      'Symmetric': 'Route-bridge-route via shared tenant L3VNI',
      'EVPN routes': 'Type-2 MAC/IP (/32 + /128) and Type-5 IP Prefix',
      'Scaling helper':
          'ARP suppression answers local WHO-HAS from Type-2 cache',
    },
  ),
  NetworkTech(
    id: 'bgp-pic',
    name: 'BGP Prefix Independent Convergence (PIC)',
    aliases: [
      'bgp pic',
      'pic core',
      'pic edge',
      'prefix independent convergence',
      'hierarchical fib',
    ],
    summary:
        'BGP PIC achieves sub-second dataplane failover across full Internet or '
        'VPN tables by decoupling FIB forwarding indirection from prefix count.',
    mechanism:
        'Flat FIB structures update hundreds of thousands of /24s individually '
        'when a next hop fails. PIC builds a Hierarchical FIB: prefixes point to '
        'a shared next-hop Pathlist/Loadinfo object, which points to resolved IGP '
        'adjacencies. PIC Core reacts to IGP link/node failure in constant O(1) '
        'time by updating one next-hop pointer. PIC Edge pre-installs a backup '
        'BGP path (often obtained via ADD-PATH or distinct RD) in CEF/FIB so '
        'when an egress PE dies, traffic swaps immediately to the backup PE while '
        'BGP control plane withdraws converge asynchronously.',
    whenToUse:
        'Essential on Internet peering edges, L3VPN PEs, and route reflectors '
        'carrying large tables where per-prefix FIB walk would cause 5-30 seconds '
        'of blackholing during PE or core failure.',
    tradeoffs:
        'Doubles backup path memory in FIB/TCAM and relies on distinct RDs '
        '(per-PE-per-VRF) or ADD-PATH so backup paths actually reach PEs.',
    commands:
        'router bgp 65001\n'
        ' address-family ipv4 unicast\n'
        '  bgp additional-paths install\n'
        '  bgp recursion host',
    verify:
        '`show ip cef <prefix> internal` (verify repair path / backup pathlist '
        'installed in CEF) and `show ip bgp <prefix>` (`backup/repair` flag).',
    pitfalls:
        'Using the same Route Distinguisher across two dual-homed PEs causes RRs '
        'to hide the backup VPN route unless ADD-PATH is enabled — leaving PIC '
        'Edge with nothing to pre-program.',
    facts: {
      'PIC Core': 'O(1) IGP next-hop failover independent of BGP prefix count',
      'PIC Edge': 'Pre-programmed alternate PE/ASBR repair path in FIB',
      'Requirement': 'Per-VRF-per-PE unique RD or BGP ADD-PATH',
    },
  ),
  NetworkTech(
    id: 'bgp-graceful-shutdown',
    name: 'BGP Graceful Shutdown (RFC 8326)',
    aliases: [
      'bgp graceful shutdown',
      'graceful shutdown',
      'g-shut',
      'gshut',
      'rfc 8326',
      '65535:0',
    ],
    summary:
        'BGP Graceful Shutdown (well-known community 65535:0) drains traffic off '
        'a router or peer cleanly before maintenance so BGP teardown causes zero '
        'packet loss.',
    mechanism:
        'Before shutting down a BGP session or reloading a box, the operator '
        'signals maintenance via community `65535:0` (`GRACEFUL_SHUTDOWN`). '
        'Receiving routers match `65535:0` and lower `LOCAL_PREF` (typically to '
        '0, below all normal paths) while keeping the backup paths installed. '
        'Traffic naturally shifts to alternate peers over seconds while the '
        'draining paths remain valid as last-resort backup until the session is '
        'actually administratively shut down.',
    whenToUse:
        'Use on every planned router reload, line-card swap, IXP peering '
        'maintenance, or ISP circuit migration in multihomed networks.',
    tradeoffs:
        'Both local policy and peer support must honor `65535:0`, or traffic will '
        'not drain cleanly; if all alternate paths are down, `LOCAL_PREF 0` still '
        'forwarads rather than blackholing.',
    commands:
        'router bgp 65001\n'
        ' neighbor 198.51.100.2 shutdown graceful 120 community 0\n'
        '! Receiving side policy:\n'
        'ip community-list standard GSHUT permit graceful-shutdown\n'
        'route-map ISP-IN permit 5\n'
        ' match community GSHUT\n'
        ' set local-preference 0',
    verify:
        '`show ip bgp community graceful-shutdown` and interface byte counters '
        'dropping near zero before applying `neighbor ... shutdown`.',
    pitfalls:
        'Inbound route-maps that strip all unknown communities before matching '
        'break RFC 8326; place the `GRACEFUL_SHUTDOWN` stanza before community '
        'scrubbing and never use it as a deny rule if you want backup survivability.',
    facts: {
      'RFC': 'RFC 8326',
      'Community': '65535:0 (0xFFFF0000, GRACEFUL_SHUTDOWN)',
      'Action': 'Drop LOCAL_PREF (for example to 0) on inbound/outbound policy',
    },
  ),
  NetworkTech(
    id: 'bgp-large-communities',
    name: 'BGP Large Communities & Community Design',
    aliases: [
      'bgp large communities',
      'large communities',
      'rfc 8092',
      'extended communities',
      'bgp community design',
    ],
    summary:
        'BGP Large Communities (RFC 8092) solve 4-byte ASN exhaustion in '
        'standard `ASN:Value` communities using a 12-byte `GlobalAdmin:Data1:Data2` format.',
    mechanism:
        'Classic RFC 1997 communities are 32 bits (`16-bit ASN : 16-bit value`), '
        'which cannot cleanly carry a 32-bit (4-byte) ASN alongside action and '
        'target metadata. Large Communities (Path Attribute type 32, optional '
        'transitive) allocate 4 bytes to the issuing AS plus two 4-byte local '
        'data fields — cleanly encoding action + target ASN/region/POP (e.g., '
        '`65536:100:65002` = prepend once to AS 65002). Standard `additive` '
        'tagging classifies route origin (`type`, `POP`, `country`) and triggers '
        'policy without editing prefix-lists.',
    whenToUse:
        'Use on any autonomous system running a 4-byte ASN, IXP route servers, or '
        'multi-region SP cores needing structured informational + action tagging.',
    tradeoffs:
        'Optional-transitive attribute ensures older non-supporting speakers still '
        'pass it cleanly, though legacy routers cannot match it in route policy.',
    commands:
        'ip large-community-list standard LC-PREPEND-1 permit 65536:101:65002\n'
        'route-map IXP-OUT permit 10\n'
        ' match large-community LC-PREPEND-1\n'
        ' set as-path prepend 65536',
    verify:
        '`show ip bgp <prefix>` (check `Large Community:` line) and `show ip '
        'bgp large-community <list>`.',
    pitfalls:
        'Forgetting `send-community both` or `send-community large` strips all '
        'communities across iBGP/eBGP sessions by default on many IOS/NX-OS images. '
        'Scrub customer-injected internal control communities at edge ingress.',
    facts: {
      'RFC': 'RFC 8092 (12-byte GlobalAdmin:Local1:Local2)',
      'Attribute': 'Type 32, optional transitive',
      'Default gotcha': 'Must enable `send-community` on neighbors',
    },
  ),
  NetworkTech(
    id: 'bgp-session-security',
    name: 'BGP Session Security & Route Leak Defense (GTSM, TCP-AO, IRR, OTC)',
    aliases: [
      'gtsm',
      'ttl security',
      'tcp-ao',
      'rfc 5082',
      'rfc 9234',
      'bgp route leak',
      'aspa',
      'irr filtering',
      'bgpq4',
      'only to customer',
    ],
    summary:
        'Hardening BGP requires both session transport defense (GTSM TTL=255, '
        'TCP-AO/MD5, CoPP) and routing-policy defense (IRR prefix-lists, RPKI '
        'ROV, max-prefix, and RFC 9234 `only-to-customer` leak prevention).',
    mechanism:
        'Transport layer: GTSM (RFC 5082) sends packets with IP TTL=255 and '
        'drops any directly connected packet with TTL < 255 (`hops = 1`), '
        'blocking remote TCP spoofing/RST injection at zero crypto cost; TCP-AO '
        '(RFC 5925) replaces weak MD5 with cryptographic key rollover and '
        'replay protection. Control-plane layer: RPKI ROV validates origin AS '
        'against ROAs, while RFC 9234 (`role` + `OTC` Only-To-Customer '
        'attribute) deterministically detects and drops customer/peer route leaks '
        'without waiting on global ASPA deployment.',
    whenToUse:
        'Mandatory on every external eBGP peering, transit customer edge, and '
        'IXP session.',
    tradeoffs:
        'Strict IRR filtering (`bgpq4`) can temporarily block unmaintained '
        'customer prefixes if the customer forgets to update RPSL objects; pair '
        'automation with clear onboarding checks.',
    commands:
        'router bgp 65001\n'
        ' neighbor 198.51.100.2 ttl-security hops 1\n'
        ' neighbor 198.51.100.2 prefix-list CUST-IN in\n'
        ' neighbor 198.51.100.2 maximum-prefix 2000 80 restart 5',
    verify:
        '`show ip bgp neighbors 198.51.100.2` (confirm `External BGP neighbor '
        'may be up to 1 hop away` / TTL threshold 254, prefix limits, RPKI/OTC).',
    pitfalls:
        'Enabling `ttl-security hops 1` on only ONE side causes immediate drops '
        'because the other peer sends default TTL=1 on eBGP; both peers must '
        'enable GTSM simultaneously, or use `ebgp-multihop` instead.',
    facts: {
      'GTSM': 'RFC 5082 — sends TTL 255, accepts >= (255 - hops)',
      'TCP-AO': 'RFC 5925 — agile MACs + MKT rollover replacing TCP MD5',
      'Leak prevention':
          'RFC 9234 BGP Roles + Only-To-Customer (OTC) attribute',
      'Origin check': 'RPKI ROA validation; AS-PATH filter via IRR (`bgpq4`)',
    },
  ),
  NetworkTech(
    id: 'bgp-confederation',
    name: 'BGP Confederations (RFC 5065)',
    aliases: [
      'bgp confederation',
      'bgp confederations',
      'confederation',
      'rfc 5065',
      'sub-as',
    ],
    summary:
        'A BGP confederation splits one large autonomous system into multiple '
        'private sub-ASes internally while presenting one external public AS to '
        'peers.',
    mechanism:
        'Each sub-AS requires full iBGP mesh (or its own RRs), while sessions '
        'between sub-ASes act like eBGP for loop prevention (`AS_CONFED_SEQUENCE`) '
        'and TTL=1, yet preserve internal iBGP semantics: `NEXT_HOP`, '
        '`LOCAL_PREF`, and `MED` pass unchanged across sub-AS boundaries by '
        'default. External speakers never see `AS_CONFED_SEQUENCE` — the edge '
        'router strips sub-AS segments and presents the single confederation '
        'identifier.',
    whenToUse:
        'Rare in greenfield deployments (Route Reflectors + ADD-PATH are '
        'simpler), but still encountered during ISP mergers/acquisitions where '
        'two cores must be unified under one external ASN.',
    tradeoffs:
        'Isolates IGP domains cleanly and reduces iBGP mesh without an RR '
        'hierarchy, but adds complex confed-peer configuration across every '
        'sub-AS border and complicates policy debugging.',
    commands:
        'router bgp 65101\n'
        ' bgp confederation identifier 65000\n'
        ' bgp confederation peers 65102\n'
        ' neighbor 10.0.12.2 remote-as 65102',
    verify:
        '`show ip bgp` (internal sub-AS paths show in parentheses like '
        '`(65102)` before external ASNs) and `show ip bgp summary`.',
    pitfalls:
        'Misunderstanding BGP best-path step 7: a sub-AS confederation-eBGP '
        'route is still treated as iBGP when compared against a true external '
        'eBGP route! Confusing private AS `remove-private-as` with confed sub-AS '
        'handling also surprises migrations.',
    facts: {
      'RFC': 'RFC 5065',
      'Sub-AS range': 'Typically private 64512-65534',
      'Preserved': 'NEXT_HOP, LOCAL_PREF, MED kept across confed-eBGP',
      'Best-path rule': 'Confed-eBGP loses to true external eBGP',
    },
  ),
  NetworkTech(
    id: 'bgp-multipath',
    name: 'BGP Multipath & Bandwidth-Weighted Load Sharing',
    aliases: [
      'bgp multipath',
      'ebgp multipath',
      'ibgp multipath',
      'eibgp multipath',
      'multipath-relax',
      'dmzlink-bw',
    ],
    summary:
        'BGP Multipath installs up to N equal-cost BGP paths into the FIB '
        'instead of stopping at router-ID tie-breakers; unequal bandwidth can be '
        'weighted using Link Bandwidth extended communities.',
    mechanism:
        'Normally BGP installs only one best path because the tie-break ends at '
        'oldest route or lowest router ID. Enabling `maximum-paths N` installs '
        'multiple candidate paths whose Weight, LOCAL_PREF, AS_PATH length (and '
        'exact AS_PATH sequence unless `bgp bestpath as-path multipath-relax` is '
        'set), Origin, MED, and IGP metric to next hop all match. Adding '
        '`dmzlink-bw` propagates the interface speed via extended community so CEF '
        'distributes flows proportionally across unequal WAN circuits.',
    whenToUse:
        'Use in dual-homed WANs, CLOS eBGP data center fabrics (`multipath-relax`), '
        'and MPLS L3VPNs where `eiBGP multipath` splits traffic across PE-CE and '
        'remote PE paths.',
    tradeoffs:
        'All multipath candidates must still have identical attributes above the '
        'tie-break, and enabling `eiBGP multipath` on asymmetric MPLS topologies '
        'requires SoO or careful site-of-origin checks to avoid loops.',
    commands:
        'router bgp 65001\n'
        ' bgp bestpath as-path multipath-relax\n'
        ' address-family ipv4 unicast\n'
        '  maximum-paths 8\n'
        '  maximum-paths ibgp 8',
    verify:
        '`show ip bgp <prefix>` (multiple paths show `m` multipath flag) and '
        '`show ip cef <prefix>` (multiple ECMP buckets installed in FIB).',
    pitfalls:
        'Different IGP costs to two iBGP next hops silently disable iBGP '
        'multipath even with identical LOCAL_PREF and AS_PATH; use `as-path '
        'multipath-relax` in CLOS fabrics where leaf ASNs differ.',
    facts: {
      'Required ties':
          'Weight, LOCAL_PREF, AS_PATH len, Origin, MED, IGP metric',
      'Spine-leaf flag':
          '`bgp bestpath as-path multipath-relax` allows diff ASNs',
      'Unequal ECMP': 'Link Bandwidth extended community (`dmzlink-bw`)',
    },
  ),
  NetworkTech(
    id: 'mpls-l2vpn',
    name: 'MPLS L2VPN (VPWS, VPLS, and EVPN-VPWS)',
    aliases: [
      'mpls l2vpn',
      'l2vpn',
      'vpws',
      'vpls',
      'eompls',
      'pseudowire',
      'evpn-vpws',
      'evpn-mpls',
    ],
    summary:
        'MPLS L2VPN transports customer Ethernet/Layer-2 frames across a packet '
        'core as point-to-point pseudowires (VPWS/EoMPLS) or multipoint virtual '
        'switches (VPLS / EVPN-MPLS).',
    mechanism:
        'Classic VPWS (RFC 4447 LDP targeted session) encapsulates Ethernet '
        'frames inside an inner VC/service label plus outer transport LSP label, '
        'optionally adding a 4-byte Control Word to prevent ECMP packet '
        'reordering when MPLS hashing peeks past the label stack into IP-like '
        'payload MACs. Classic VPLS adds full-mesh pseudowires with split '
        'horizon and data-plane MAC flooding. Modern EVPN-MPLS/EVPN-VPWS '
        'replaces full-mesh PWs and flood-and-learn with BGP control-plane MAC '
        'learning, all-active multihoming (ESI), and mass-withdraw.',
    whenToUse:
        'Choose EVPN-VPWS for modern point-to-point E-Line circuits over SR-MPLS, '
        'and EVPN-MPLS for E-LAN over MPLS; keep legacy LDP VPWS only when '
        'interoperating with older CPE/PE gear.',
    tradeoffs:
        'Customer payloads increase MTU requirements (outer + inner MPLS labels '
        '+ inner Ethernet header = 1522-1530+ bytes). Classic VPLS suffers from '
        'full-mesh PW scaling and active-standby-only multihoming.',
    commands:
        'l2vpn xconnect context CUST-ELINE\n'
        ' member GigabitEthernet0/0/0/1.100\n'
        ' member neighbor 10.255.0.2 pw-id 1001',
    verify:
        '`show mpls l2transport vc detail` (look for VC status UP, matching MTU, '
        'and Control Word agreement) or `show l2vpn xconnect detail`.',
    pitfalls:
        'Mismatch of L2 MTU on either attachment circuit keeps the pseudowire '
        'stuck DOWN forever even when targeted LDP is up. Missing Control Word '
        'causes out-of-order TCP frames on MACs starting with `4` or `6`.',
    facts: {
      'VPWS': 'Point-to-point Layer-2 pseudowire (E-Line)',
      'VPLS': 'Multipoint flood-and-learn full-mesh PWs (legacy E-LAN)',
      'EVPN-MPLS':
          'Control-plane BGP MAC learning + all-active ESI multihoming',
      'Control Word': '4 bytes preventing ECMP false IPv4/v6 nibble hashing',
    },
  ),
  NetworkTech(
    id: 'mpls-inter-as',
    name: 'Inter-AS MPLS VPN Options A, B, C & Carrier Supporting Carrier',
    aliases: [
      'inter-as mpls',
      'inter-as vpn',
      'option a',
      'option b',
      'option c',
      'bgp-lu',
      'carrier supporting carrier',
      'rfc 8277',
    ],
    summary:
        'Inter-AS MPLS extends L3VPN or EVPN services across separate ASes '
        'through back-to-back VRFs (Option A), VPNv4-swapping ASBRs (Option B), '
        'or end-to-end labeled PE-to-PE BGP-LU cores (Option C).',
    mechanism:
        'Option A (VRF-to-VRF): ASBRs terminate each tenant in a local VRF and '
        'run plain IPv4/subinterfaces across the inter-AS link — maximum '
        'isolation, zero cross-AS MPLS trust, poor scaling above ~50 VRFs. '
        'Option B (ASBR VPNv4/VPNv6 eBGP): ASBRs peer VPNv4 directly, re-originate '
        '`next-hop-self`, and swap VPN labels in data plane — no tenant VRFs on '
        'ASBRs, though ASBR FIB still holds every VPN prefix. '
        'Option C (Multihop VPNv4 + BGP-LU RFC 8277): PEs peer VPNv4 multihop '
        'directly across ASes (or RRs), while ASBRs only exchange PE loopback /32 '
        'labels via BGP-LU (`send-label`) — 3-label stack and maximum scaling.',
    whenToUse:
        'Use Option A between competing carriers, Option B at partner NNI '
        'hand-offs needing single-hop policy control, and Option C inside '
        'multi-AS SP acquisitions or Seamless MPLS architectures.',
    tradeoffs:
        'Scaling increases A -> B -> C while operational/security isolation '
        'decreases in reverse order because Option C exposes PE loopbacks and '
        'MPLS label planes across AS borders.',
    commands:
        '! Option C ASBR BGP-LU:\n'
        'router bgp 65001\n'
        ' address-family ipv4 labeled-unicast\n'
        '  neighbor 192.0.2.2 route-map PE-LOOPBACKS-OUT out',
    verify:
        '`show bgp vpnv4 unicast all summary`, `show mpls forwarding-table '
        '<remote-pe-loopback>` (verify BGP-LU LSP), and `traceroute mpls ipv4`.',
    pitfalls:
        'Forgetting a redistribute or BGP-to-IGP/LDP stitching policy on Option C '
        'ASBRs leaves PEs unable to push the transport label for remote PEs; '
        'also Option B ASBRs implicitly enable `mpls bgp forwarding` on the '
        'inter-AS interface — breaking if filtered.',
    facts: {
      'Option A': 'Back-to-back VRFs (VRF-lite NNI); highest isolation',
      'Option B': 'ASBR-to-ASBR VPNv4 swap; no VRFs on ASBR, high VPN FIB load',
      'Option C': 'BGP-LU PE loopbacks + eBGP multihop VPNv4; 3-label stack',
    },
  ),
  NetworkTech(
    id: 'mpls-frr',
    name: 'MPLS Fast Reroute: LFA, Remote LFA & TI-LFA',
    aliases: [
      'topology-independent lfa',
      'ti-lfa frr',
      'remote lfa',
      'rlfa',
      'mpls frr',
      'fast reroute',
      'rsvp-te frr',
      'local repair',
      'pq node',
    ],
    summary:
        'IP/MPLS Fast Reroute achieves <50 ms local protection by pre-computing '
        'a loop-free backup path in hardware before the primary link or node '
        'fails.',
    mechanism:
        'Basic LFA sends traffic immediately to a direct neighbor whose shortest '
        'path to destination does not loop back through the failing link — '
        'topology-dependent (~50-70% coverage). Remote LFA tunnels via targeted '
        'LDP to a PQ node (intersection of P-space reachable without failing link '
        'and Q-space reaching destination without failing link) (~85-95% '
        'coverage). TI-LFA (Topology-Independent LFA) uses Segment Routing '
        '(Node-SID + Adj-SID list of <=2-3 labels) to steer along the exact '
        'post-convergence path from any topology, giving 100% single-link/node/'
        'SRLG protection with zero micro-loops during IGP reconvergence.',
    whenToUse:
        'Deploy TI-LFA anywhere you run SR-MPLS or SRv6; use RLFA on legacy LDP '
        'rings and RSVP-TE FRR (facility bypass) only if strict bandwidth '
        'reservation on backup LSPs is mandated.',
    tradeoffs:
        'TI-LFA requires Segment Routing enabled on IGP nodes and ASICs able to '
        'push 2-3 extra repair SIDs on top of service/transport labels.',
    commands:
        '! IOS-XR IS-IS TI-LFA:\n'
        'router isis CORE\n'
        ' interface GigabitEthernet0/0/0/1\n'
        '  address-family ipv4 unicast\n'
        '   fast-reroute per-prefix\n'
        '   fast-reroute per-prefix ti-lfa',
    verify:
        '`show isis fast-reroute <prefix> detail` (confirm TI-LFA repair list, '
        'PQ node, and SRLG/node-protect coverage) and `show cef <prefix>`.',
    pitfalls:
        'Enabling only link protection instead of `node-protection` or ignoring '
        'SRLG constraints leaves two circuits sharing the same fiber conduit '
        'unprotected during a real fiber cut.',
    facts: {
      'Target SLA': 'Sub-50 ms data-plane switchover',
      'Classic LFA': 'Loop-free direct neighbor; topology dependent (~60%)',
      'RLFA': 'Targeted LDP tunnel to PQ node (~90% coverage)',
      'TI-LFA': 'SR repair list matching post-convergence path (100% coverage)',
    },
  ),
  NetworkTech(
    id: 'sr-mpls',
    name: 'SR-MPLS Internals (SIDs, SRGB, SRLB, Flex-Algo & SR-TE)',
    aliases: [
      'prefix-sid',
      'adj-sid',
      'anycast-sid',
      'srgb',
      'srlb',
      'flex-algo',
      'sr-te policy',
      'pcep',
      'bsid',
      'sr-mpls labels',
    ],
    summary:
        'SR-MPLS replaces LDP/RSVP signaling with source-routed segment stacks '
        'advertised directly inside IS-IS or OSPF.',
    mechanism:
        'A Node/Prefix-SID is globally significant within a router\'s Segment '
        'Routing Global Block (SRGB, conventionally 16000-23999 -> label = '
        'SRGB_base + index), eliminating hop-by-hop LDP state. An Adjacency-SID '
        '(Adj-SID) is a locally significant dynamic label forcing forwarding over '
        'a specific interface. Flex-Algo (FAD) lets routers compute separate SPTs '
        'inside one IGP (e.g., Algo 128 minimizing TE delay, Algo 129 avoiding '
        'unencrypted links). An SR-TE policy identified by `(Color, Endpoint)` '
        'and local Binding SID (BSID) pushes a SID stack dynamically via BGP-SRTE '
        'or PCEP, steered automatically by BGP Colored Next-Hop (`Color:0:X`).',
    whenToUse:
        'Preferred MPLS control plane for modern SP cores, carrier 5G xHaul, '
        'low-latency path steering (Flex-Algo), and automated TE without RSVP '
        'soft-state refresh overhead.',
    tradeoffs:
        'Maximum SID Depth (MSD) hardware limits dictate how many Adj-SIDs can '
        'be pushed; mismatched SRGB ranges across vendors require explicit '
        'documentation (index math still works, but uniform SRGB simplifies ops).',
    commands:
        '! IOS-XR IS-IS SR:\n'
        'router isis CORE\n'
        ' segment-routing mpls\n'
        ' interface Loopback0\n'
        '  address-family ipv4 unicast\n'
        '   prefix-sid index 101',
    verify:
        '`show segment-routing mpls lb`, `show isis segment-routing label-table`, '
        'and `show segment-routing traffic-eng policy`.',
    pitfalls:
        'Colliding Prefix-SID indexes or running out of SRGB range during core '
        'growth breaks label programming silently. In multi-area/level cores, '
        'L1->L2 redistribution or ABR mapping-server rules must preserve SIDs.',
    facts: {
      'Default SRGB': '16000-23999 (IOS-XR/XE default 8000 labels)',
      'SRLB': '15000-15999 (local static Adjacency/BSID allocations)',
      'Prefix-SID': 'Global ECMP shortest-path segment across domain',
      'Flex-Algo':
          'Algorithms 128-255 for latency/affinity sliced IGP topologies',
    },
  ),
  NetworkTech(
    id: 'igp-tuning',
    name: 'IGP Tuning (SPF Throttling, iSPF, PRC, Overload Bit & Wait-for-BGP)',
    aliases: [
      'igp tuning',
      'spf throttling',
      'ispf',
      'prc',
      'partial route calculation',
      'overload bit',
      'max-metric router-lsa',
      'stub router',
      'wait for bgp',
    ],
    summary:
        'IGP tuning delivers sub-second core convergence while preventing '
        'control-plane flapping and transit blackholing after router boot.',
    mechanism:
        'SPF/LSA throttling (`timers throttle spf 10 100 5000`) runs the first '
        'SPF almost immediately (10 ms) after a single event instead of delaying '
        '5 seconds, then backs off exponentially during a link flap storm. PRC '
        '(Partial Route Calculation) updates leaf prefixes without re-running '
        'full Dijkstra; iSPF updates only the changed subtree. Setting IS-IS '
        '`set-overload-bit on-startup wait-for-bgp` (or OSPF `max-metric '
        'router-lsa on-startup wait-for-bgp`) prevents a newly booted P/PE router '
        'from attracting transit traffic before its BGP RIB finishes converging.',
    whenToUse:
        'Apply SPF/LSA throttling, BFD, and `wait-for-bgp` on every transit '
        'router in production OSPF and IS-IS cores.',
    tradeoffs:
        'Aggressive millisecond Hello timers without BFD waste control-plane CPU '
        'and flap under micro-congestion; decouple failure detection (BFD in '
        'hardware) from SPF/LSA pacing.',
    commands:
        'router ospf 1\n'
        ' timers throttle spf 50 200 5000\n'
        ' timers throttle lsa all 50 200 5000\n'
        ' max-metric router-lsa on-startup wait-for-bgp\n'
        ' ispf',
    verify:
        '`show ip ospf` / `show isis spf-log` (inspect SPF run duration, '
        'wait/hold intervals, and trigger LSAs).',
    pitfalls:
        'Configuring 50 ms OSPF hellos instead of BFD triggers false adjacencies '
        'drops whenever CPU spikes during SNMP walks or CLI dumps; also leaving '
        'overload-bit manually stuck on permanently drains transit off a router.',
    facts: {
      'SPF formula':
          'Initial wait (e.g. 10-50 ms), hold (200 ms), max (5000 ms)',
      'PRC':
          'Leaf prefix changes updated in O(changed prefixes) without Dijkstra',
      'Startup protection':
          'Overload bit / max-metric `wait-for-bgp` stops blackholes',
    },
  ),
  NetworkTech(
    id: 'ospf-special-areas',
    name: 'OSPF Stub, NSSA, Forwarding Address & Sham-Links',
    aliases: [
      'ospf stub area',
      'totally stubby',
      'nssa',
      'totally nssa',
      'ospf sham-link',
      'sham-link',
      'ospf virtual link',
      'forwarding address',
      'type-7 to type-5',
    ],
    summary:
        'OSPF special areas reduce LSDB size at edge boundaries, while '
        'Understanding Type-7 Forwarding Addresses and MPLS Sham-Links prevents '
        'subtle NSSA blackholes and backdoor routing bugs.',
    mechanism:
        'Stub areas block Type-5/Type-4 ASBR LSAs and replace them with a Type-3 '
        'default route from the ABR; Totally Stubby blocks Type-3 summaries too '
        '(leaving only intra-area + default). NSSA replaces Type-5 with area-local '
        'Type-7 LSAs, which the highest Router-ID ABR translates to Type-5 on '
        'entry to Area 0 — copying a non-zero Forwarding Address (FA) into the '
        'Type-5 LSA. If upstream Area 0 routers lack an intra/inter-area OSPF '
        'route to that FA, the Type-5 route sits in LSDB but is NEVER installed '
        'in the RIB. In MPLS L3VPN with OSPF PE-CE + an L2/L3 backdoor link, '
        'an OSPF Sham-Link (unnumbered/32 intra-area tunnel between PE loopbacks '
        'over the MPLS VPN) makes the MPLS path appear Type-1/Type-3 intra-area '
        'instead of worse than the intra-area backdoor.',
    whenToUse:
        'Use Totally Stubby / Totally NSSA on spoke sites; use Sham-Links when '
        'migrating off legacy private WAN circuits where OSPF runs on both MPLS '
        'and the backdoor link.',
    tradeoffs:
        'NSSA non-zero Forwarding Addresses require advertising ASBR stub transit '
        'or loopbacks cleanly in OSPF or suppressing FA (`area X nssa translate '
        'type7 suppress-fa`). Virtual links are brittle emergency bridges only.',
    commands:
        'router ospf 1 vrf CUST-A\n'
        ' area 0 sham-link 10.255.0.1 10.255.0.2 cost 10\n'
        '! Or fix unreachable NSSA FA on ABR:\n'
        ' area 10 nssa translate type7 suppress-fa',
    verify:
        '`show ip ospf database external <prefix>` (check `Forward Address:` and '
        '`show ip route <FA>`), and `show ip ospf sham-links`.',
    pitfalls:
        'Connecting a PE-CE router back-to-back with an old WAN link without a '
        'sham-link makes OSPF prefer the slow backdoor (intra-area O) over MPLS '
        '(inter-area O IA) regardless of interface cost!',
    facts: {
      'Stub': 'Drops Type-4/5; keeps Type-1/2/3 + Type-3 default',
      'Totally Stubby': 'Drops Type-3/4/5; only Type-1/2 + single Type-3 0/0',
      'NSSA Type-7': 'Highest RID ABR translates Type-7 -> Type-5 into Area 0',
      'Sham-link rule':
          'PE sham-link /32 endpoints must be learned via MP-BGP, NOT OSPF',
    },
  ),
  NetworkTech(
    id: 'multicast-advanced',
    name: 'Multicast Architecture (PIM-SSM, Anycast-RP/MSDP, Bidir-PIM, mVPN)',
    aliases: [
      'pim-ssm',
      'pim-sm',
      'bidir-pim',
      'anycast rp',
      'msdp',
      'auto-rp',
      'bsr',
      'igmp snooping',
      'igmp querier',
      'mvpn',
      'ng-mvpn',
    ],
    summary:
        'Production multicast chooses PIM-SSM to eliminate Rendezvous Point '
        'complexity, or Anycast-RP (MSDP / RFC 4610) with strict IGMP queriers '
        'where ASM (`*,G`) discovery is unavoidable.',
    mechanism:
        'PIM-SM (`(*,G)` shared tree -> `(S,G)` SPT switchover) depends on an RP '
        'and First-Hop Router PIM Register encapsulation; make the RP resilient '
        'with Anycast-RP (identical loopback IP on 2+ RPs synchronized via MSDP '
        'or RFC 4610 PIM Anycast-RP so sources register with both). PIM-SSM '
        '(232.0.0.0/8 + IGMPv3 `(S,G)` joins) skips RPs and shared trees entirely '
        '— building `(S,G)` directly along unicast RPF toward the known source. '
        'At L2, IGMP snooping passively drops joins unless an IGMP Querier '
        'sends periodic General Queries (enabled on the SVI or switch).',
    whenToUse:
        'Use PIM-SSM for IPTV, market data, and modern streaming; use Anycast-RP '
        'only for legacy ASM apps that cannot speak IGMPv3 source lists; use '
        'Bidir-PIM for many-to-many trading/huddle apps with no `(S,G)` scaling.',
    tradeoffs:
        'Over-MPLS NG-mVPN (BGP type-1..7 routes + P2MP LSPs/BIER) cleanly carries '
        'tenant multicast across SP cores without Draft-Rosen GRE tunnel sprawl, '
        'but requires disciplined RPF and underlay PIM/BIER planning.',
    commands:
        'ip pim ssm default\n'
        'ip igmp snooping querier\n'
        '! Anycast-RP loopback:\n'
        'interface Loopback99\n'
        ' ip address 10.255.255.99 255.255.255.255\n'
        ' ip pim sparse-mode',
    verify:
        '`show ip mroute`, `show ip rpf <source-ip>`, `show ip pim rp mapping`, '
        '`show ip igmp snooping querier`.',
    pitfalls:
        'Enabling IGMP snooping on a VLAN that has NO L3 SVI and NO snooping '
        'querier causes multicast streams to flood initially or die silently '
        'within 260 seconds when snooping tables age out.',
    facts: {
      'SSM range': '232.0.0.0/8 (FF3x::/32 in IPv6), requires IGMPv3 / MLDv2',
      'RPF rule':
          'Checks unicast route table (or static mroute) toward source/RP',
      'RP redundancy':
          'Anycast-RP + MSDP (RFC 3446) or PIM Anycast-RP (RFC 4610)',
    },
  ),
  NetworkTech(
    id: 'ai-hpc-fabric',
    name: 'AI / GPU Fabrics (RoCEv2, PFC, ECN/DCQCN & Packet Spraying)',
    aliases: [
      'ai fabric',
      'gpu fabric',
      'rocev2',
      'rocev2 fabric',
      'dcqcn',
      'priority flow control',
      'pfc',
      '802.1qbb',
      'ultra ethernet',
      'rail-optimized',
      'packet spraying',
    ],
    summary:
        'AI/GPU RoCEv2 Ethernet fabrics rely on ECN/DCQCN rate backoff plus '
        'tightly guardrailed Priority Flow Control (PFC) and rail-optimized '
        'or packet-sprayed load balancing to prevent RDMA collapse.',
    mechanism:
        'RDMA over Converged Ethernet v2 (RoCEv2, UDP 4791) suffers catastrophic '
        'throughput drop under even 0.01% packet loss because NIC Go-Back-N '
        'retransmission stalls GPU collectives (AllReduce). Unlike naive lossless '
        'VLANs, stable AI fabrics rely FIRST on ECN marking (`WRED/ECN` early '
        'marks on queue depth) so DCQCN throttles sender rates before buffers '
        'fill, leaving 802.1Qbb PFC (per-CoS PAUSE frames on lossless queue, '
        'typically DSCP 26 / CoS 3) as a last-resort safety net bounded by PFC '
        'Watchdog to kill jammed NICs. Because classic 5-tuple ECMP hashes '
        'elephant GPU flows poorly (causing hash collisions), AI fabrics use '
        'rail-optimized topologies, DLB (Dynamic Load Balancing), or '
        'packet-spraying/Ultra Ethernet Transport (out-of-order resilient NICs).',
    whenToUse:
        'For multi-node GPU training clusters (`RoCEv2`), NVMe-oF storage, and '
        'high-radix East-West collective workloads where TCP tail latency or '
        'microburst drops ruin utilization.',
    tradeoffs:
        'Misconfigured PFC spreads congestion backward across spines into fabric-'
        'wide pause storms and deadlock; always tune ECN aggressively below PFC '
        'XOFF thresholds and isolate lossless queues cleanly from lossy TCP.',
    commands:
        'qos queue-profile AI-ROCE\n'
        ' queue 3 priority-flow-control\n'
        ' queue 3 random-detect ecn minimum-threshold 150 kbytes maximum-threshold 1500 kbytes\n'
        'priority-flow-control watchdog interval 100 shutdown-multiplier 2',
    verify:
        '`show qos pfc`, `show interface counters priority-flow-control` (check '
        'Rx/Tx pause frames and watchdog triggers), and NIC `ethtool -S` `ecn` / '
        '`roce` out-of-sequence counters.',
    pitfalls:
        'Turning on PFC without ECN creates continuous pause backpressure; leaving '
        'PFC Watchdog off lets a buggy NIC transmit infinite PAUSE frames and '
        'freeze an entire leaf/spine tier.',
    facts: {
      'RoCEv2 port': 'UDP destination port 4791',
      'Congestion loop':
          'ECN (IP header CE bits) -> CNP packets -> DCQCN rate cut',
      'Flow control': 'IEEE 802.1Qbb per-priority PAUSE with PFC Watchdog',
      'Balancing': 'Rail-optimized CLOS, DLB flowlets, or UEC packet spraying',
    },
  ),
  NetworkTech(
    id: 'qos-hardware',
    name: 'Hardware QoS Internals (VOQ, WRED, DWRR, srTCM/trTCM & Trust)',
    aliases: [
      'voq',
      'virtual output queue',
      'wred',
      'dwrr',
      'cbwfq',
      'srtcm',
      'trtcm',
      'policing vs shaping',
      'qos trust boundary',
      'shared buffer',
      'deep buffer',
    ],
    summary:
        'Hardware QoS depends on buffer architecture (shared-buffer vs VOQ), '
        'scheduler discipline (Strict Priority + DWRR), token-bucket meters '
        '(srTCM/trTCM), and a strict edge trust boundary.',
    mechanism:
        'Ingress interfaces classify and re-mark traffic at the trust boundary '
        '(edge access port or WAN PE): never blindly trust DSCP from user PCs '
        'or untrusted peers. Queuing then protects low-latency voice/control '
        '(PQ with bounded policer so it cannot starve data) while sharing '
        'remaining link bandwidth via DWRR/CBWFQ. Deep-buffer VOQ switches '
        '(Virtual Output Queuing) buffer at ingress per-egress-port with fabric '
        'credits — preventing Head-of-Line (HoL) blocking across chassis slots '
        'and absorbing 10G->1G speed mismatches that overflow shallow shared-'
        'buffer campus/DC ASICs. Policing drops/re-marks bursts above `Bc/Be` '
        '(srTCM RFC 2697 1-rate 3-color, trTCM RFC 2698 CIR+PIR); shaping buffers '
        'excess to pace out cleanly at CIR.',
    whenToUse:
        'Shape outbound toward carrier CIR policers at WAN edges (so carrier does '
        'not tail-drop bursts); police inbound to enforce SLAs and protect PQ '
        'and CoPP.',
    tradeoffs:
        'Deep buffers absorb speed-step microbursts cleanly but increase worst-'
        'case bufferbloat if unshaped; shallow shared-buffer ASICs need WRED/ECN '
        'and disciplined queue limits.',
    commands:
        'policy-map WAN-SHAPER\n'
        ' class class-default\n'
        '  shape average 500000000\n'
        '  service-policy LAN-QUEUES\n'
        'policy-map LAN-QUEUES\n'
        ' class VOICE-EF\n'
        '  priority percent 10\n'
        ' class CRITICAL-DATA\n'
        '  bandwidth remaining percent 40\n'
        '  random-detect dscp-based',
    verify:
        '`show policy-map interface <intf>` (inspect queue depth, tail drops, '
        'WRED early drops, and policer violated counts).',
    pitfalls:
        'Putting a flat 1 Gbps LAN port onto a 200 Mbps MPLS circuit without '
        'hierarchical shaping guarantees carrier tail-drops on bursty TCP flows. '
        'Using WRED on TCP traffic without differentiating DSCP or with tiny '
        'thresholds drops control packets prematurely.',
    facts: {
      'Policing':
          'Drops or re-marks excess immediately (srTCM RFC 2697 / trTCM)',
      'Shaping':
          'Queues excess bursts cleanly to smooth egress rate (uses Bc/Tc)',
      'Trust rule':
          'Trust only IP phones/APs after CDP/LLDP-MED; remark everything else',
    },
  ),
  NetworkTech(
    id: 'vxlan-underlay-overlay',
    name: 'VXLAN EVPN Underlay, Anycast VTEP & ESI Multihoming',
    aliases: [
      'vxlan underlay',
      'ebgp unnumbered',
      'rfc 5549',
      'ingress replication',
      'head-end replication',
      'anycast vtep',
      'esi multihoming',
      'df election',
    ],
    summary:
        'Resilient VXLAN EVPN fabrics separate a rock-solid Layer-3 ECMP '
        'underlay (IS-IS, OSPF, or eBGP unnumbered RFC 5549) from an EVPN '
        'overlay using Anycast VTEPs (vPC/MLAG) or standards-based ESI multihoming.',
    mechanism:
        'The underlay provides pure IPv4/IPv6 loopback reachability between leaf '
        'VTEPs using jumbo MTU (>=1550-9216 bytes) and maximum ECMP. RFC 5549 / '
        'eBGP unnumbered uses IPv6 link-local Neighbor Discovery on spine-leaf '
        'links so zero /31 IPv4 transit addressing is spent on fabric cabling. '
        'BUM traffic (Broadcast, Unknown unicast, Multicast) crosses the fabric '
        'via underlay PIM-BiDir/ASM multicast OR Ingress/Head-End Replication '
        '(HER). Server dual-homing uses either vPC/MLAG shared Anycast VTEP IPs '
        '(2 leaves only) or EVPN Type-1/Type-4 ESI Multihoming with Designated '
        'Forwarder (DF) election so up to N switches serve one LACP bond without '
        'proprietary peer-links.',
    whenToUse:
        'Choose eBGP unnumbered + Symmetric EVPN IRB for automated multi-vendor '
        'DC fabrics; use HER under ~2000 BUM-quiet VNIs and underlay multicast '
        'where large ARP/broadcast scales.',
    tradeoffs:
        'Proprietary vPC/MLAG Anycast VTEP is simple for 2-leaf pairs but locks '
        'pairs tightly; EVPN ESI All-Active scales beyond pairs and supports '
        'fast aliasing/mass-withdraw (Type-1), at the cost of strict LACP + ESI '
        'config symmetry.',
    commands:
        'interface nve1\n'
        ' no shutdown\n'
        ' host-reachability protocol bgp\n'
        ' source-interface loopback1\n'
        ' member vni 10010\n'
        '  ingress-replication protocol bgp',
    verify:
        '`show nve peers`, `show bgp l2vpn evpn route-type 3`, `show bgp l2vpn '
        'evpn route-type 4` (for ESI DF election), and `ping` with `df-bit`.',
    pitfalls:
        'Putting spine-to-leaf links at default 1500 MTU breaks VXLAN (~50-54B '
        'overhead) for normal 1500-byte workloads while pings with default tiny '
        'payloads look completely healthy!',
    facts: {
      'RFC 5549':
          'IPv4 NLRI advertised with IPv6 Link-Local next hop over unnumbered links',
      'EVPN Type-1': 'Ethernet Auto-Discovery (aliasing ECMP + mass withdraw)',
      'EVPN Type-3': 'Inclusive Multicast Ethernet Tag (for HER BUM flooding)',
      'EVPN Type-4':
          'Ethernet Segment route driving DF election across ESI leaves',
    },
  ),
  NetworkTech(
    id: 'dc-interconnect',
    name: 'Data Center Interconnect (EVPN Multi-Site, DCI & Stretched L2)',
    aliases: [
      'dc interconnect',
      'dci',
      'evpn multi-site',
      'border gateway',
      'otv',
      'stretched layer 2',
      'stretched l2',
      'active-active datacenter',
    ],
    summary:
        'DCI connects multiple data centers across Layer-3 WANs while isolating '
        'failure domains; EVPN Multi-Site Border Gateways stop BUM storms and '
        'provide localized routing without spanning-tree risk.',
    mechanism:
        'Stretching raw Layer-2 VLANs directly across dark fiber/EoMPLS extends '
        'broadcast storms, STP recalculations, and BUM replication to both DCs '
        'at once. EVPN Multi-Site isolates each site\'s VXLAN/IGP/underlay '
        'domain behind Border Gateways (BGWs). BGWs terminate intra-site EVPN '
        'tunnels, re-originate Type-2/Type-3/Type-5 routes with a site-level '
        'Virtual VTEP (Anycast BGW IP), elect one BUM Designated Forwarder per '
        'site, and localize ARP/unknown-unicast suppression plus per-site default '
        'gateway exit (with LISP/BGP host-route injection or GSLB for ingress).',
    whenToUse:
        'Prefer Layer-3 routed DCI (`Type-5`) whenever applications support '
        'DNS/GSLB or BGP `/32` mobility; use EVPN Multi-Site only when legacy '
        'workloads strictly require preserved IP addresses across DC vMotion.',
    tradeoffs:
        'Active-active Layer-2 stretch still faces tromboned ingress traffic: '
        'an outside user entering DC-A to reach a VM that moved to DC-B crosses '
        'the DCI unless ingress routers ingest `/32` host routes (and respect '
        'stateful firewall affinity).',
    commands:
        'evpn multisite border-gateway 100\n'
        ' delay-restore time 180\n'
        'interface Ethernet1/1\n'
        ' evpn multisite dci-tracking',
    verify:
        '`show nve multisite dci-links`, `show nve multisite fabric-links`, '
        'and `show bgp l2vpn evpn` (check next-hop rewrite to BGW VIP).',
    pitfalls:
        'Placing active-active stateful firewalls in front of a stretched L2 '
        'VLAN causes asymmetric return flows when a workload leaves via DC-A '
        'firewall and returns via DC-B firewall, where no session exists.',
    facts: {
      'Golden rule':
          'Isolate STP and underlay IGP completely at each DC boundary',
      'BGW role': 'Re-originates VXLAN encap/EVPN routes; blocks BUM storms',
      'Ingress issue':
          'Traffic trombone without host /32 injection or GSLB steering',
    },
  ),
  NetworkTech(
    id: 'hardware-forwarding',
    name: 'Hardware Forwarding Internals (CEF, FIB, ALPM, Punt Path & ASICs)',
    aliases: [
      'hardware forwarding',
      'cef',
      'fib',
      'adjacency table',
      'alpm',
      'asic pipeline',
      'punt path',
      'resilient ecmp',
      'hash polarization',
    ],
    summary:
        'High-speed routers forward packets in ASIC pipelines via FIB + '
        'Adjacency lookups in nanoseconds, reserving the slow CPU punt path '
        'strictly for control protocols and exceptions.',
    mechanism:
        'The control plane builds the RIB (routing table), which programs the '
        'hardware FIB (Forwarding Information Base, stored in algorithmic LPM '
        'SRAM `ALPM` or ternary TCAM) and Adjacency Table (pre-built L2 DMAC/SMAC/'
        'VLAN rewrite strings). Packets matching normal routes stay 100% in the '
        'ASIC fast path. Packets needing special handling — TTL=1/0, IP options, '
        'fragmentation needed, glean adjacency (ARP unresolved), control-plane '
        'protocols (BGP/OSPF/BFD), or CPU-logged ACLs — get *punted* over a '
        'rate-limited host interface to the control-plane CPU. ECMP selects one '
        'next hop via 5-tuple hash + hardware seed.',
    whenToUse:
        'Essential mental model whenever diagnosing why a fast 100G switch sees '
        'high CPU, slow ping/traceroute responses, asymmetric hashing, or silent '
        'drops under full BGP scale.',
    tradeoffs:
        'TCAM enables wire-rate wildcards (ACLs/QoS) but has scarce power/depth; '
        'ALPM scales millions of L3 prefixes in SRAM efficiently. Without per-'
        'layer random hash seeds (`ecmp load-balance seed`), multi-tier CLOS '
        'switches compute identical hashes and polarize traffic onto one uplink.',
    commands:
        'show ip cef exact-route <src> <dst>\n'
        'show adjacency detail\n'
        'show platform hardware fed switch active fwd-asic drops exceptions\n'
        'show policy-map control-plane',
    verify:
        '`show ip cef <prefix>`, `show platform resources` / `show hardware '
        'capacity`, and CPU-queue CoPP drop counters.',
    pitfalls:
        'Adding `log` on high-rate ACL deny rules punts every matched packet to '
        'software CPU, turning a benign port scan into a control-plane meltdown; '
        'use NetFlow/IPFIX or `log-input` sparingly on tiny policed buckets.',
    facts: {
      'Fast path': 'ASIC LPM (ALPM/TCAM) + Adjacency L2 rewrite at line rate',
      'Slow/Punt path':
          'CPU-handled exceptions: ARP glean, TTL=1, ACL log, OSPF/BGP',
      'Hash fix':
          'Unique ECMP/LAG hash seeds per fabric tier prevent polarization',
    },
  ),
  NetworkTech(
    id: 'linux-networking',
    name:
        'Linux Networking Stack (iproute2, NetNS, nftables, FRR, XDP & Tuning)',
    aliases: [
      'linux networking',
      'iproute2',
      'network namespace',
      'netns',
      'veth',
      'nftables',
      'conntrack',
      'frr',
      'frrouting',
      'bgp on the host',
      'ebpf',
      'xdp',
      'rp_filter',
    ],
    summary:
        'Modern servers, routers, Kubernetes CNIs, and cloud appliances run on '
        'the Linux kernel stack (`iproute2`, network namespaces, `nftables`/tc, '
        'FRRouting, and eBPF/XDP).',
    mechanism:
        'Each network namespace (`netns`) isolates its own interfaces, routing '
        'tables, `ip rule` policy tables, sockets, and `nftables` conntrack state, '
        'joined across namespaces or hosts via `veth` pairs or Linux bridges/VRFs. '
        'FRRouting (`bgpd`/`ospfd`/`bfdd`) runs routing protocols in user space '
        'and pushes FIB routes via Netlink straight into the kernel routing table '
        '("BGP on the host" for K8s/hypervisors). At NIC ingress BEFORE `sk_buff` '
        'allocation, XDP/eBPF can drop DDoS floods, steer packets, or implement '
        'Katran DSR load balancing at tens of millions of packets per second per core.',
    whenToUse:
        'When operating container hosts, Linux firewalls/NAT gateways, BGP-on-the-'
        'host EVPN hypervisors, load balancers (IPVS/Katran), or debugging '
        'asymmetric multi-NIC server routing.',
    tradeoffs:
        'Linux `conntrack` is stateful and easy to exhaust at scale (fixed by '
        '`NOTRACK` on stateless transit routers); Linux default `rp_filter=1` '
        '(strict) silently drops valid asymmetric traffic before tcpdump/sockets '
        'even react unless tuned (`rp_filter=2` loose or `0`).',
    commands:
        'ip -br addr && ip route show table all && ip rule\n'
        'ip netns exec ns1 ss -tulnp\n'
        'sysctl net.ipv4.conf.all.rp_filter net.netfilter.nf_conntrack_count\n'
        'nft list ruleset',
    verify:
        '`ss -tin` (inspect RTT/cwnd/retransmits per socket), `nstat -az` '
        '(kernel SNMP drops like `IPReversePathFilter`), `conntrack -S`, `tc -s qdisc`.',
    pitfalls:
        'Multiple NICs on the same Linux host often fail silently with '
        '`rp_filter=1` or default ARP flux (`arp_ignore=1, arp_announce=2` '
        'needed when hosting VIPs or dual NICs on one subnet).',
    facts: {
      'Routing check':
          '`ip rule` + `ip route get <dst>` proves kernel decision',
      'rp_filter': '0 = off, 1 = strict uRPF (breaks asymmetry), 2 = loose',
      'XDP hook':
          'Runs in NIC driver before sk_buff allocation (10M+ pps/core)',
    },
  ),
  NetworkTech(
    id: 'tcp-congestion',
    name: 'TCP Congestion Control (CUBIC, BBR), SACK, Bufferbloat & Queueing',
    aliases: [
      'tcp congestion',
      'tcp cubic',
      'tcp bbr',
      'bbr',
      'cubic',
      'bufferbloat',
      'fq-codel',
      'cake',
      'tcp sack',
      'window scaling',
      'syn cookies',
      'time_wait',
    ],
    summary:
        'TCP throughput depends on whether congestion control reacts to packet '
        'loss (CUBIC) or bottleneck pacing/RTT (BBR), plus SACK recovery, Window '
        'Scaling (RFC 7323), and AQM (`fq_codel`/`CAKE`) preventing bufferbloat.',
    mechanism:
        'Loss-based CC like CUBIC grows cwnd aggressively until a router buffer '
        'overflows and drops a packet — filling deep unmanaged WAN/ISP buffers '
        'and driving latency up 10-50x ("bufferbloat"), while even 0.5% non-'
        'congestion loss collapses throughput via Mathis formula. BBR models '
        'bottleneck bandwidth (`BtlBw`) and minimum propagation delay (`RTprop`), '
        'pacing packets at the true pipe capacity without filling buffers and '
        'ignoring mild random loss. Active Queue Management (`fq_codel`/`CAKE`) '
        'keeps queues shallow and isolates sparse interactive/SYN/DNS flows.',
    whenToUse:
        'Enable BBR + `fq` on high-BDP WAN servers/CDNs; enable `fq_codel` or '
        '`CAKE` on broadband/WAN bottlenecks to cure latency spikes under bulk '
        'uploads; always ensure Window Scaling and SACK are negotiated.',
    tradeoffs:
        'BBRv1 can be unfair against CUBIC flows in deep-buffer bottlenecks; BBRv2/'
        'BBRv3 improve coexistence and ECN awareness. Without RFC 7323 Window '
        'Scaling, a single flow stalls at 64 KB / RTT (~5 Mbps at 100 ms RTT).',
    commands:
        'sysctl -w net.core.default_qdisc=fq\n'
        'sysctl -w net.ipv4.tcp_congestion_control=bbr\n'
        'ss -tin dst 198.51.100.10',
    verify:
        '`ss -ti` (check `cwnd`, `pacing_rate`, `retrans`, `wscale`, `sack`), '
        'and compare `iperf3 -P 1` vs `-P 4` plus unloaded vs loaded ping RTT.',
    pitfalls:
        'Firewalls or WAN optimizers that strip TCP options (`wscale`, `sack`, '
        '`timestamps`) downgrade fast servers silently to 64 KB windows and slow '
        'Reno-style loss recovery.',
    facts: {
      'Window Scaling':
          'RFC 7323 scales 16-bit window up to 1 GB (shift 0..14)',
      'Mathis ceiling': 'Thru ~ (MSS / RTT) * (1.22 / sqrt(loss_rate))',
      'Bufferbloat cure': '`fq_codel` / `CAKE` targets ~5 ms sojourn delay',
    },
  ),
  NetworkTech(
    id: 'tls-internals',
    name: 'TLS 1.3 Internals, mTLS, SNI/ALPN, OCSP Stapling & ECH',
    aliases: [
      'tls 1.3',
      'tls 1.2',
      'tls handshake',
      'encrypted client hello',
      'ech',
      'ocsp stapling',
      'mtls',
      'forward secrecy',
      'ecdhe',
      'alpn',
      'sni',
    ],
    summary:
        'TLS 1.3 shrinks handshake setup to 1-RTT (or 0-RTT), enforces '
        'ephemeral ECDHE forward secrecy, and encrypts everything after '
        'ServerHello including server certificates.',
    mechanism:
        'Unlike TLS 1.2 (2-RTT handshake, optional RSA static key exchange '
        'lacking forward secrecy, plaintext certificates), TLS 1.3 sends client '
        'ECDHE key shares directly inside ClientHello so application data goes '
        'immediately after 1-RTT. SNI (Server Name Indication) selects the right '
        'certificate on shared VIPs, ALPN negotiates HTTP/2 vs HTTP/1.1 without '
        'extra round trips, OCSP Stapling caches signed revocation proof on the '
        'server so clients do not hit CA latency, mTLS authenticates client '
        'certificates inside encrypted handshake messages, and ECH (RFC 9180/'
        'draft) encrypts even the SNI using HTTPS DNS records.',
    whenToUse:
        'Standard for every public HTTPS endpoint, zero-trust service-to-'
        'service mTLS, and API gateway termination; keep TLS 1.2 only when '
        'legacy clients strictly cannot upgrade.',
    tradeoffs:
        'Because TLS 1.3 encrypts ServerCertificate and removes RSA key '
        'transport, passive out-of-band network IDS/TAP appliances CANNOT '
        'decrypt TLS 1.3 using a copied server private key — inspection requires '
        'an active inline MITM proxy or per-session key logging.',
    commands:
        'openssl s_client -connect api.example.com:443 -servername api.example.com -tls1_3 -status\n'
        'curl -vI --tlsv1.3 https://api.example.com',
    verify:
        '`openssl s_client -showcerts -status` (verify full intermediate chain, '
        'ALPN selection, TLSv1.3 cipher, OCSP Response Data) + system clock sync.',
    pitfalls:
        'Missing intermediate CA certificates work in desktop browsers that '
        'cache/AIA-fetch intermediates, then mysteriously break Linux/Android/'
        'API clients with `unable to get local issuer certificate`. Also TLS '
        'proxies/DPI blocking ECH break modern Chrome/Firefox unless configured cleanly.',
    facts: {
      'RFC': 'RFC 8446 (TLS 1.3)',
      'Handshake RTT': '1-RTT full handshake; 0-RTT resumption (replay caveat)',
      'Security': 'Mandatory PFS (ECDHE/X25519), AEAD-only (AES-GCM, ChaCha20)',
      'DPI impact': 'Passive private-key decryption does NOT work on TLS 1.3',
    },
  ),
  NetworkTech(
    id: 'dns-security-architecture',
    name: 'DNS Architecture (DNSSEC, Split-Horizon, RPZ, DoT/DoH & EDNS0)',
    aliases: [
      'dnssec',
      'rrsig',
      'dnskey',
      'nsec3',
      'split-horizon dns',
      'rpz',
      'response policy zone',
      'dns over https',
      'doh',
      'dns over tls',
      'dot',
      'dns anycast resolver',
      'edns0',
    ],
    summary:
        'Enterprise DNS architecture protects integrity via DNSSEC, blocks '
        'malicious domains via RPZ, keeps resolvers local via Anycast + '
        'EDNS0-safe MTUs, and manages encrypted DoT/DoH resolution.',
    mechanism:
        'DNSSEC adds cryptographic origin authentication (`RRSIG` signatures '
        'verified by `DNSKEY` and anchored cleanly at the parent zone `DS` '
        'record, with `NSEC/NSEC3` proving non-existence). Any missing DS link '
        'or expired RRSIG turns valid queries into `SERVFAIL` on validating '
        'resolvers. DNSSEC answers are larger (~1200-4096 bytes), requiring '
        'EDNS0 buffer sizing (`1232` bytes per DNS Flag Day 2020) and clean '
        'UDP+TCP 53 passage without firewall truncation. Internally, Split-'
        'Horizon serves private RFC 1918 answers inside and public answers '
        'outside, while Response Policy Zones (RPZ) turn resolvers into '
        'DNS firewalls.',
    whenToUse:
        'Always sign public zones with DNSSEC; run Anycast internal resolvers '
        'with RPZ threat feeds; advertise local enterprise DNS instead of '
        'blocking DoT/DoH blindly unless policy requires enterprise visibility.',
    tradeoffs:
        'Split-horizon + DNSSEC is tricky (internal unsigned views collide if '
        'clients validate against public DS records; use dedicated internal '
        'subdomain like `corp.example.com`).',
    commands:
        'dig +dnssec +multi api.example.com A\n'
        'delv @9.9.9.9 api.example.com A +rtrace',
    verify:
        '`dig +dnssec` (look for `ad` Authenticated Data flag and `RRSIG`), '
        '`dig +tcp` vs UDP (check firewall EDNS0/TCP 53 drops), `delv +vtrace`.',
    pitfalls:
        'Firewalls blocking TCP port 53 break DNSSEC and large responses the '
        'moment truncation (`TC=1`) falls back to TCP. Setting EDNS0 >1400 on '
        'IPsec/PPPoE links causes fragmented UDP DNS drops until reduced to 1232.',
    facts: {
      'Ports': 'UDP/TCP 53 (DNS + DNSSEC), TCP 853 (DoT), TCP 443 (DoH)',
      'EDNS0 safe size': '1232 bytes (avoids IPv4/IPv6 fragmentation)',
      'DNSSEC failure': 'Crypto mismatch / expired RRSIG returns SERVFAIL',
    },
  ),
  NetworkTech(
    id: 'ipsec-ikev2-deep',
    name: 'IPsec VPN Architecture (IKEv2 vs IKEv1, VTI vs Crypto Map, DPD)',
    aliases: [
      'route-based vpn',
      'policy-based vpn',
      'crypto map',
      'vti',
      'flexvpn',
      'dead peer detection',
      'dpd',
      'perfect forward secrecy',
      'ipsec anti-replay',
      'anti-replay window',
      'ikev2 vs ikev1',
    ],
    summary:
        'Modern IPsec uses IKEv2 route-based Virtual Tunnel Interfaces (VTI) '
        'with Dynamic Routing, ECDHE PFS, and DPD rather than brittle IKEv1 '
        'policy-based crypto maps.',
    mechanism:
        'Policy-based (`crypto map`) VPNs trigger Phase-2 Quick Mode SAs per '
        'interesting-traffic ACL match; asymmetrical subnet masks or multi-subnet '
        'ACLs routinely spawn half-up tunnels. Route-based VTI negotiates one '
        'universal `0.0.0.0/0 <-> 0.0.0.0/0` Child SA over a `Tunnel` interface, '
        'letting BGP/OSPF/ECMP decide what enters the tunnel and enabling clean '
        'firewall/NAT/QoS policies. IKEv2 (RFC 7296) replaces IKEv1\'s 6-9 '
        'message Main/Aggressive + Quick Mode with a crisp 4-message `IKE_SA_INIT` '
        '+ `IKE_AUTH` exchange, asymmetric authentication, built-in NAT-T (UDP '
        '4500), and native DPD liveness.',
    whenToUse:
        'Use IKEv2 + VTI on every new site-to-site VPN, cloud VPN, and '
        'redundant dual-hub design; leave crypto maps only for legacy peer '
        'interoperability.',
    tradeoffs:
        'Hardware QoS reordering encapsulated ESP packets outside the peer\'s '
        'anti-replay window (default 64 packets) triggers silent anti-replay '
        'drops — widen the replay window or avoid reordering within the same SA.',
    commands:
        'interface Tunnel10\n'
        ' ip address 169.254.10.1 255.255.255.252\n'
        ' ip tcp adjust-mss 1360\n'
        ' tunnel source GigabitEthernet0/0\n'
        ' tunnel mode ipsec ipv4\n'
        ' tunnel destination 203.0.113.10\n'
        ' tunnel protection ipsec profile IKEV2-PROF',
    verify:
        '`show crypto ikev2 sa detailed`, `show crypto ipsec sa detail` '
        '(confirm `pkts encaps` AND `pkts decaps` incrementing, zero replay '
        'errors), and `show interface Tunnel10`.',
    pitfalls:
        'Running `Tunnel` traffic *into the tunnel itself* ("recursive routing" '
        'when OSPF/BGP learns the `tunnel destination` IP over `Tunnel10`) '
        'collapses the tunnel every few seconds.',
    facts: {
      'IKEv2 ports': 'UDP 500 (initial), UDP 4500 (NAT-T + keepalives)',
      'VTI advantage': 'Clean routing table control, ECMP, BGP/OSPF failover',
      'Anti-replay':
          'Default 64-packet sliding window (increase if QoS splits flows)',
    },
  ),
  NetworkTech(
    id: 'firewall-architecture',
    name: 'Firewall Architecture Internals (Fast/Slow Path, NAT Order & HA)',
    aliases: [
      'firewall architecture',
      'zone-based firewall',
      'fast path',
      'slow path',
      'hairpin nat',
      'twice nat',
      'u-turn nat',
      'session sync',
      'east-west inspection',
    ],
    summary:
        'Stateful firewalls process only the first packet of a flow in the '
        'policy-lookup slow path (inspecting zones, NAT, and L7 engines), then '
        'offload established packets to a fast-path session table.',
    mechanism:
        'When a SYN arrives, the slow path determines ingress/egress zones, '
        'routes, security policy, and pre- vs post-NAT addresses (varies by '
        'vendor — e.g. Palo Alto evaluates policies pre-NAT with post-NAT zone, '
        'while IOS/ASA NAT order differs across versions), and installs a '
        'bidirectional session entry. Subsequent packets hit the fast-path '
        'session cache in microseconds, bypassing full policy evaluation and '
        'dropping out-of-state TCP packets (`non-SYN` with no session) to block '
        'half-open spoofing and catch asymmetric routing. Twice-NAT translates '
        'both source and destination together (for overlapping M&A ranges or '
        'hairpinning internal clients back via public VIPs).',
    whenToUse:
        'At trust boundaries (Internet edge, DMZ, campus-to-DC, partner extranet); '
        'never place stateful firewalls in asymmetric ECMP cores unless backed '
        'by symmetric session clustering or GWLB/EVPN steering.',
    tradeoffs:
        'Inline SSL/TLS inspection and L7 App-ID multiply CPU memory usage per '
        'session; always bypass trusted heavy backups or pin latency-sensitive '
        'voice/video cleanly off slow DPI paths.',
    commands:
        '! Check NAT + policy evaluation trace:\n'
        'packet-tracer input inside tcp 10.1.1.10 51234 203.0.113.5 443 detailed',
    verify:
        '`show session all` / `show conn`, packet-capture on ingress vs egress '
        'data-plane counters, and HA active/passive `state-sync` status.',
    pitfalls:
        'Hairpin/U-turn NAT fails if ONLY DNAT is configured: server replies '
        'directly to the local client IP, bypassing the firewall, so the client '
        'drops an unexpected SYN-ACK from the private IP instead of the VIP. '
        'Fix with Twice-NAT (SNAT + DNAT) or split DNS.',
    facts: {
      'Session lookup':
          'First packet = slow path; established packets = fast path',
      'Hairpin NAT':
          'Needs BOTH DNAT (VIP->real) and SNAT (client->FW) unless split-DNS',
      'Asymmetric kill':
          'Strict stateful firewalls drop SYN-ACK/ACK with no SYN session',
    },
  ),
  NetworkTech(
    id: 'nac-8021x-deep',
    name: 'Enterprise NAC Rollout (802.1X, MAB, CoA, dACLs & Monitor Mode)',
    aliases: [
      'mab',
      'mac authentication bypass',
      'coa',
      'change of authorization',
      'dacl',
      'monitor mode',
      'low-impact mode',
      'closed mode',
      'critical auth',
      'multi-domain auth',
    ],
    summary:
        'Zero-trust wired/wireless NAC rolls out safely in three stages — '
        'Monitor Mode, Low-Impact Mode, then Closed Mode — combining 802.1X '
        'EAP-TLS, MAB fallback, downloadable ACLs, and RADIUS CoA.',
    mechanism:
        'EAPoL starts on link-up (`dot1x`); if the endpoint does not reply to '
        'EAP-Request/Identity within `tx-period`, the switch falls back to MAB '
        '(sending the MAC as username/password to ISE/ClearPass) for printers, '
        'cameras, or IoT. Multi-Domain Auth (`authentication host-mode '
        'multi-domain`) separates one Voice VLAN session and one Data VLAN '
        'session behind an IP phone. Deployment uses Monitor Mode (all traffic '
        'permitted via `authentication open` while logging telemetry), then '
        'Low-Impact (pre-auth ACL allows DHCP/DNS/PXE before auth completes), '
        'then Closed Mode (strict fail-closed). RADIUS CoA (UDP 3799) pushes '
        'quarantine/re-auth dynamically without bouncing the switch port.',
    whenToUse:
        'Always roll out campus NAC progressively from Monitor -> Low-Impact -> '
        'Closed; configure Critical Auth VLAN / ACL so a RADIUS outage never '
        'bricks an entire building.',
    tradeoffs:
        'MAB alone is trivial to spoof by cloning a printer MAC — pair MAB with '
        'profiling, dACLs restricting port to printer/server flows only, or '
        'switch-level MAC locking.',
    commands:
        'interface GigabitEthernet1/0/10\n'
        ' switchport mode access\n'
        ' authentication order dot1x mab\n'
        ' authentication host-mode multi-domain\n'
        ' authentication port-control auto\n'
        ' dot1x pae authenticator\n'
        ' mab',
    verify:
        '`show authentication sessions interface Gi1/0/10 details` (check Method, '
        'Domain, State `Authz Success`, Applied dACL, VLAN, and CoA counters).',
    pitfalls:
        'Switching straight to Closed Mode without Critical Auth (`event '
        'server dead action authorize`) locks out every desk phone and workstation '
        'the moment RADIUS reaches maintenance or loses WAN connectivity.',
    facts: {
      'CoA port': 'RADIUS Change of Authorization over UDP 3799',
      'Host modes':
          'single-host, multi-auth, multi-domain (1 voice + 1 data), multi-host',
      'Phased rollout': 'Monitor (open) -> Low-Impact (pre-auth ACL) -> Closed',
    },
  ),
  NetworkTech(
    id: 'ddos-mitigation',
    name: 'DDoS Mitigation (RTBH, BGP Flowspec, Scrubbing & SYN Proxy)',
    aliases: [
      'ddos mitigation',
      'rtbh',
      'remotely triggered black hole',
      'scrubbing center',
      'syn proxy',
      'amplification attack',
      'bgp diversion',
    ],
    summary:
        'DDoS defense escalates from SYN cookies/edge ACLs to ISP-upstream '
        'BGP Flowspec, BGP Diversion into scrubbing centers, and RTBH blackholing '
        'to save transit links.',
    mechanism:
        'Volumetric UDP amplification (DNS/NTP/CLDAP/Memcached) saturates '
        'circuits *before* your firewall can drop it. Local protection uses '
        'RFC 4987 SYN cookies (stateless ISN crypto avoids filling SYN queues '
        'during SYN floods) and uRPF/CoPP. Upstream mitigation signals your '
        'transit ISPs: RTBH advertises a `/32` victim route tagged with blackhole '
        'community (`65535:666`, RFC 7999) mapped at carrier edges to `Null0` — '
        'protecting shared links by sacrificing the single attacked IP. BGP '
        'Flowspec pushes surgical `(dst-ip, proto 17, src-port 123, rate-limit 0)` '
        'filters, while Anycast/BGP Diversion pulls `/24`s into a scrubbing '
        'center and returns clean traffic via GRE/MPLS.',
    whenToUse:
        'Pre-arrange RTBH community (`65535:666`) and scrubbing playbooks with '
        'every transit ISP BEFORE an attack hits; keep BGP max-prefix and '
        'out-of-band management independent of the attacked edge.',
    tradeoffs:
        'RTBH takes the victim IP completely offline to save everything else; '
        'scrubbing adds latency and requires `/24` minimum announcement (longest '
        'prefix routable on DFZ) with clean GRE MTU.',
    commands:
        '! Trigger RFC 7999 blackhole to upstream ISP:\n'
        'ip route 203.0.113.50 255.255.255.255 Null0\n'
        'route-map TO-ISP permit 10\n'
        ' match tag 666\n'
        ' set community 65535:666',
    verify:
        '`show ip bgp neighbors <isp> advertised-routes`, NetFlow/IPFIX top '
        'talkers (`src-port 123/53/1900`), and CoPP drop stats.',
    pitfalls:
        'Advertising a `/32` without the upstream ISP blackhole community gets '
        'filtered by carrier DFZ max-length `/24` rules; conversely forgetting '
        'to remove a stale RTBH route prolongs an outage after attack stops.',
    facts: {
      'RFC 7999': 'Well-known BLACKHOLE BGP community `65535:666`',
      'Flowspec': 'RFC 8955/8956 N-tuple rate-limit/drop/redirect over BGP',
      'Rule':
          'Volumetric floods must be stopped upstream BEFORE the congested circuit',
    },
  ),
  NetworkTech(
    id: 'aws-azure-gcp-networking',
    name:
        'Multi-Cloud Networking Internals (AWS Cloud WAN, GWLB, Azure vWAN, GCP)',
    aliases: [
      'aws cloud wan',
      'vpc lattice',
      'azure virtual wan',
      'azure route server',
      'expressroute',
      'gcp cloud router',
      'cloud interconnect',
      'gwlb',
      'gateway load balancer',
      'geneve',
    ],
    summary:
        'Enterprise cloud networks replace brittle mesh VPC peering with '
        'Transit Gateways/Cloud WAN, Azure Virtual WAN, GCP global routing, '
        'and inline GENEVE Gateway Load Balancers for firewall insertion.',
    mechanism:
        'Cloud routers lack native L2 broadcast (`ARP` is emulated by fabric '
        'SDN). AWS Transit Gateway (regional) + Cloud WAN (global segmented core '
        'networks) provide multi-VPC transitive routing; Azure Route Server '
        'peering BGP inside a VNet exchanges dynamic routes cleanly with NVA '
        'firewalls; GCP VPCs are naturally global across regions using Cloud '
        'Router BGP. To scale active-active third-party firewalls without broken '
        'SNAT asymmetry, AWS GWLB and Azure GWLB wrap packets inside GENEVE '
        '(UDP 6081) tunnels with 5-tuple stickiness to a pool of inspection NVAs, '
        'preserving client source IP and keeping inspection transparent.',
    whenToUse:
        'Use Cloud WAN / TGW / vWAN for >5 VPCs/VNets; insert GWLB (with TGW '
        'Appliance Mode enabled!) whenever centralizing Palo Alto/Fortinet '
        'firewalls across hubs and spokes.',
    tradeoffs:
        'Cross-AZ traffic on TGW/GWLB incurs per-GB processing and cross-AZ data '
        'charges; keeping traffic AZ-local or using PrivateLink/VPC Lattice for '
        'service-to-service APIs avoids firewall inspection bottlenecks.',
    commands:
        'aws ec2 describe-transit-gateway-vpc-attachments\n'
        'aws ec2 describe-route-tables --filters Name=vpc-id,Values=vpc-xxxx',
    verify:
        'Check VPC Reachability Analyzer / Azure Network Watcher Next-Hop / GCP '
        'Connectivity Tests, TGW Appliance Mode setting, and Cloud Router BGP '
        'MED/ASN prepend symmetry.',
    pitfalls:
        'Forgetting `Appliance Mode` on an AWS TGW inspection VPC attachment '
        'lets AZ-A send outbound packets to firewall-A while AZ-B returns '
        'directly to firewall-B, causing 50% silent asymmetric firewall drops!',
    facts: {
      'GWLB tunnel': 'GENEVE encapsulation on UDP port 6081 (no SNAT required)',
      'AWS firewall rule':
          'Always enable TGW `Appliance Mode` on inspection VPC',
      'GCP distinction':
          'VPCs are global; Cloud Router sets dynamic BGP regional/global mode',
    },
  ),
  NetworkTech(
    id: 'load-balancing-deep',
    name:
        'L4/L7 Load Balancing (DSR, Consistent Hashing, Maglev, PROXY Protocol, GSLB)',
    aliases: [
      'direct server return',
      'dsr',
      'proxy protocol',
      'consistent hashing',
      'maglev',
      'gslb',
      'katran',
      'ipvs',
      'grpc load balancing',
      'x-forwarded-for',
    ],
    summary:
        'Scalable L4/L7 load balancing keeps return traffic off the VIP via '
        'DSR, preserves client IPs with PROXY protocol or X-Forwarded-For, and '
        'routes globally across regions with GSLB and Maglev consistent hashing.',
    mechanism:
        'In NAT/Proxy mode, all request AND bulky response bandwidth passes '
        'twice through the LB. Direct Server Return (DSR) rewrites only the DMAC '
        '(or wraps in IPIP/GUE across L3 subnets) toward backend servers that '
        'own the VIP silently on `lo:0` (`arp_ignore=1, arp_announce=2`), so '
        'servers reply directly to clients bypassing the LB cleanly. Across ECMP '
        'L4 LBs (like Meta Katran / Google Maglev), stateless Maglev consistent '
        'hashing maps 5-tuples to backends uniformly so one failed LB never drops '
        'all active TCP flows. L7 reverse proxies restore client IP via `PROXY` '
        'protocol header (TCP/TLS) or `X-Forwarded-For` (HTTP); gRPC requires '
        'L7 HTTP/2 balancing because L4 pins an entire multiplexed connection to '
        'one backend.',
    whenToUse:
        'Use L4 DSR/Maglev for extreme-throughput streaming/video/TCP tiers; '
        'use L7 HTTP/2 proxies for path routing, mTLS termination, and gRPC '
        'request balancing; use GSLB for multi-DC active-active steering.',
    tradeoffs:
        'L4 DSR hides return flows from LB observability and cannot do HTTP URI '
        'routing or TLS termination; GSLB inherits DNS caching (`TTL` lag) and '
        'EDNS Client Subnet limits.',
    commands:
        '! Check DSR loopback VIP & ARP suppression on Linux backend:\n'
        'ip addr show dev lo\n'
        'sysctl net.ipv4.conf.all.arp_ignore net.ipv4.conf.all.arp_announce',
    verify:
        '`ipvsadm -Ln`, L7 upstream health checks (`502` vs `504` counters), '
        'and check backend access logs show real client IP instead of LB SNAT IP.',
    pitfalls:
        'Deploying L4 round-robin in front of gRPC backends looks "even" in '
        'connection counts while 100% of RPC traffic hits whichever single pod '
        'accepted the long-lived HTTP/2 TCP socket!',
    facts: {
      'DSR rule':
          'Backend owns VIP on loopback with `arp_ignore=1, arp_announce=2`',
      'L7 Client IP':
          'PROXY protocol v1/v2 (binary TCP header) or X-Forwarded-For',
      'gRPC catch': 'Multiplexed HTTP/2 streams require L7 balancing, not L4',
    },
  ),
  NetworkTech(
    id: 'sdwan-architecture',
    name: 'SD-WAN Overlay Architecture (OMP, TLOCs, App-Aware Routing & DIA)',
    aliases: [
      'sd-wan architecture',
      'omp',
      'tloc',
      'application-aware routing',
      'direct internet access',
      'service chaining',
      'brownout failover',
    ],
    summary:
        'SD-WAN abstracts multiple MPLS/broadband/5G underlays into one '
        'authenticated overlay where control controllers distribute reachability '
        'and TLOCs while data tunnels steer per-app SLAs around brownouts.',
    mechanism:
        'Control-plane protocols (such as OMP in Cisco SD-WAN) run over DTLS/TLS '
        'tunnels to controllers instead of N-squared site-to-site IGP meshes, '
        'advertising three items: service routes (LAN prefixes), TLOCs (`System-'
        'IP, Color, Encap` representing each WAN transport endpoint), and Service '
        'routes (firewalls/cloud hubs). Branch edges establish full- or hub-'
        'spoke IPsec tunnels across all viable TLOC colors and continuously run '
        'BFD latency/loss/jitter probes inside every tunnel. When MPLS suffers '
        '3% loss ("brownout" where BGP stays up!), Application-Aware Routing '
        'immediately steers VoIP/ERP onto broadband/5G without dropping calls, '
        'while Direct Internet Access (DIA) offloads trusted SaaS locally.',
    whenToUse:
        'Multi-branch WANs combining hybrid MPLS + broadband/5G seeking brownout '
        'resilience, centralized Zero-Touch Provisioning, and SaaS DIA breakout.',
    tradeoffs:
        'Overlays do not invent underlay capacity or fix last-mile ISP congestion; '
        'DIA at branches requires either SASE/SSE cloud inspection or local edge '
        'NGFW policy parity.',
    commands:
        'show sdwan omp peers\n'
        'show sdwan bfd sessions\n'
        'show sdwan app-route sla-classes',
    verify:
        '`show sdwan control connections` (verify DTLS/TLS controller links), '
        '`show sdwan bfd sessions` (check loss/latency/jitter per color), and '
        '`show sdwan tunnel statistics`.',
    pitfalls:
        'Restricting TLOC `color-restrict` incorrectly prevents broadband from '
        'forming backup tunnels to MPLS gateways; also aggressive SLA thresholds '
        'without dampening oscillate traffic back and forth every BFD interval.',
    facts: {
      'Control vs Data':
          'Control plane (DTLS/TLS) to controllers; Data (IPsec/GRE) peer-to-peer',
      'TLOC tuple':
          '(System-IP, Color, Encapsulation) identifies each transport exit',
      'Brownout fix':
          'Data-plane BFD metrics catch SLA loss when BGP never drops',
    },
  ),
  NetworkTech(
    id: 'network-automation-pipeline',
    name:
        'NetDevOps CI/CD Pipeline (Source of Truth, Containerlab, Batfish & Validation)',
    aliases: [
      'netdevops',
      'source of truth',
      'netbox',
      'nautobot',
      'nornir',
      'batfish',
      'containerlab',
      'pyats',
      'suzieq',
      'network ci/cd',
      'digital twin',
    ],
    summary:
        'Production NetDevOps treats the network like software: intent lives in '
        'a Source of Truth, templates render candidate configs, Batfish/Containerlab '
        'validate routing before push, and pyATS/SuzieQ verify post-change state.',
    mechanism:
        'Manual copy-paste CLI creates configuration drift that silently breaks '
        'redundancy months later. A NetDevOps pipeline anchors authoritative IP/VLAN/'
        'ASN/port data in a Source of Truth (NetBox/Nautobot + Git PRs), '
        'generates idempotent vendor config (Jinja2 + Nornir/Ansible/Terraform/'
        'NETCONF-YANG), runs pre-flight analysis against Batfish (static '
        'control-plane/ACL reachability proofs) or Containerlab (ephemeral '
        'NOS VM/container digital twins), deploys during the window, and runs '
        'automated post-check assertions (BGP peers established, route count '
        'delta, optical Rx power unchanged) via pyATS or SuzieQ.',
    whenToUse:
        'Any network with >5 switches/routers where manual audits cannot keep up '
        'with VLAN/ACL/BGP changes, or where outage recovery relies on fast '
        'repeatable rollback.',
    tradeoffs:
        'Automating messy out-of-sync devices without reconciling live drift '
        'first can wipe hand-crafted emergency rules; start read-only (audit + '
        'snapshot + pre/post validation) before automating config writes.',
    commands:
        'containerlab deploy -t fabric.clab.yml\n'
        'pyats run job pre_post_checks.py --testbed-file tb.yaml',
    verify:
        'Compare pre- vs post-change `BGP Established count`, `OSPF neighbors`, '
        'route prefix diffs, and Batfish differential reachability passes before '
        'closing any change ticket.',
    pitfalls:
        'Treating YAML files in Git as "automation" while operators keep making '
        'untracked SSH CLI hotfixes in production splits intent from reality; '
        'deploy continuous drift detection (`SuzieQ` / oxidized diff alerts).',
    facts: {
      'SoT':
          'NetBox / Nautobot holds authoritative IPAM, ASN, interfaces, circuits',
      'Pre-check': 'Batfish static simulation + Containerlab virtual twin',
      'Post-check':
          'pyATS / SuzieQ state snapshot diffs vs pre-change baseline',
    },
  ),
  NetworkTech(
    id: 'wifi-rf-design',
    name: 'Wi-Fi RF Engineering (CCI, Channel Reuse, MBR, MCS & 802.11k/v/r)',
    aliases: [
      'wifi rf design',
      'co-channel interference',
      'adjacent-channel interference',
      'channel bonding',
      'minimum basic rate',
      'mcs index',
      '802.11r',
      '802.11k',
      '802.11v',
      '6 ghz psc',
      'afc',
    ],
    summary:
        'Clean enterprise Wi-Fi is an airtime and Co-Channel Interference (CCI) '
        'engineering problem: keep 2.4 GHz on 20 MHz 1/6/11, keep 5 GHz 20/40 MHz '
        'with high Minimum Basic Rates, and tune 802.11k/v/r for voice roaming.',
    mechanism:
        'Wi-Fi is half-duplex shared CSMA/CA airtime. Turning AP TX power to '
        '"max" creates sticky clients and blasts CCI across three rooms so every '
        'AP defers to distant beacons; worse, using 80 MHz channels on dense 5 '
        'GHz floors drops non-overlapping channels to ~2 in non-DFS domains, '
        'multiplying CCI. Raising the Minimum Basic Rate (12 or 24 Mbps on 5 '
        'GHz) forces management/beacon frames faster (saving up to 20-30% airtime) '
        'and shrinks sticky cell edges cleanly. 802.11k provides neighbor lists, '
        '802.11v hints roaming candidates, and 802.11r (FT) cuts WPA2/WPA3 '
        '802.1X roam handoffs from >150 ms to <30 ms. On 6 GHz, scan only '
        'Preferred Scanning Channels (PSC) or enable AFC for Standard-Power outdoor/indoor use.',
    whenToUse:
        'Every high-density office, warehouse, hospital, campus, or Wi-Fi VoIP '
        'deployment.',
    tradeoffs:
        'Turning on 802.11r indiscriminately across mixed legacy clients can '
        'break ancient scanners ("Adaptive 11r" or WPA2/WPA3 separate SSID helps). '
        'Always validate secondary RSSI (-67 dBm, SNR >=25 dB) with a real survey.',
    commands:
        'show ap dot11 5ghz summary\n'
        'show ap auto-rf 5ghz | include Channel|Power|Noise',
    verify:
        'Verify SNR (>=25 dB for voice), secondary AP coverage (`-67 dBm` on '
        'neighbor), channel utilization (<40-50%), and <5% retry rate under load.',
    pitfalls:
        'Leaving 2.4 GHz enabled on every single high-density AP creates severe '
        'CCI even when 5/6 GHz works fine — selectively disable redundant 2.4 GHz '
        'radios in dense halls and never enable 40 MHz bonding in 2.4 GHz.',
    facts: {
      'Voice target': '-67 dBm primary + secondary, >=25 dB SNR, <=50 ms roam',
      '2.4 GHz channels': 'Use only 1, 6, 11 at 20 MHz; disable surplus radios',
      '6 GHz scanning':
          'Preferred Scanning Channels (PSC): every 4th 20 MHz channel (5,21,37...)',
    },
  ),
  NetworkTech(
    id: 'ntp-ptp-timing',
    name:
        'Precision Timing (NTP, NTS, IEEE 1588 PTP Boundary/Transparent & SyncE)',
    aliases: [
      'ptp boundary clock',
      'transparent clock',
      'bmca',
      'synce',
      'network time security',
      'marzullo',
      'slew vs step',
      'hardware timestamping',
    ],
    summary:
        'NTP achieves millisecond log/certificate synchronization (hardened by '
        'NTS), whereas IEEE 1588 PTP with Boundary/Transparent Clocks and SyncE '
        'delivers sub-microsecond accuracy for 5G RAN, broadcast, and trading.',
    mechanism:
        'NTP (UDP 123) runs Marzullo\'s intersection algorithm across >=4 '
        'independent sources (avoiding false-tickers) and either *slews* the '
        'clock smoothly (0.5 ms/s) or *steps* on huge jumps (which can break '
        'active databases/sessions); NTS (RFC 8915) adds authenticated NTP without '
        'shared MD5 headaches. PTP (IEEE 1588v2, UDP 319/320 or L2 0x88F7) '
        'replaces software OS timestamps with hardware NIC/ASIC PHYs and elects '
        'a Grandmaster via BMCA (Best Master Clock Algorithm). Every intermediate '
        'switch MUST be PTP-aware — either a Boundary Clock (BC, terminates and '
        'regenerates PTP hop-by-hop) or Transparent Clock (TC, stamps exact '
        'residence time into the correctionField) — while SyncE locks physical-'
        'layer frequency across Ethernet links.',
    whenToUse:
        'Use 4+ Stratum-1/2 NTP sources everywhere for SIEM/syslog/TLS/PKI; '
        'require hardware BC/TC PTP switches + SyncE whenever sub-microsecond '
        'or telecom SLA phase accuracy (`<1.5 us`) is required.',
    tradeoffs:
        'Any ordinary non-PTP switch in the middle of a PTP path injects '
        'microsecond queuing jitter (PDV) and asymmetric path delay (`forward != '
        'reverse`), ruining clock lock.',
    commands:
        'show ntp associations detail\n'
        'show ptp clock\n'
        'show ptp port',
    verify:
        '`show ptp clock` (Offset from Master in nanoseconds, Grandmaster '
        'ClockClass/Priority1, `SLAVE` locked state) and `show ntp status`.',
    pitfalls:
        'Running only 2 NTP servers fails when one drifts ("the man with two '
        'watches never knows what time it is"): always deploy 1 or >=4 sources '
        'for quorum.',
    facts: {
      'NTP rule': 'Deploy 4 independent servers (survives 1 false-ticker)',
      'PTP ports': 'UDP 319 (Event), UDP 320 (General), or L2 EtherType 0x88F7',
      'Asymmetry limit':
          'Every 200 m difference in Tx vs Rx fiber adds ~500 ns offset error',
    },
  ),
  NetworkTech(
    id: 'optical-transport',
    name: 'Optical Transport (DWDM, 400G-ZR, RS-FEC/KP4, DOM, EDFA & Polarity)',
    aliases: [
      'coherent optics',
      '400g-zr',
      'ip over dwdm',
      'rs-fec',
      'kp4 fec',
      'optical dom',
      'ddm',
      'chromatic dispersion',
      'osnr',
      'roadm',
      'edfa',
      'apc vs upc',
      'mpo polarity',
    ],
    summary:
        'High-speed optics rely on Forward Error Correction (KP4/RS-FEC), coherent '
        'DSP modulation (`400G-ZR`), tight Rx/Tx power budgets (DOM/DDM), clean '
        'MPO polarity, and matched UPC/APC polish.',
    mechanism:
        'At 25G/100G/400G, raw NRZ/PAM4 electrical-optical links accept minor '
        'pre-FEC bit errors (`1e-4` to `1e-2`) and rely on Reed-Solomon FEC '
        '(RS-FEC `CL91` / `CL108`, or stronger `KP4` RS(544,514) on 100G-PAM4/'
        '400G) to achieve `<1e-12` post-FEC error-free operation; mismatched FEC '
        'modes prevent link-up even with clean Tx/Rx light! Over long metro/DCI '
        'spans (>40-80 km), IPoDWDM coherent pluggables (`400G-ZR/ZR+`) pack '
        'coherent QAM + DSP dispersion compensation directly into switch QSFP-DD/'
        'OSFP ports over amplified EDFA/ROADM line systems, eliminating discrete '
        'transponder chassis. Always track DOM (Tx/Rx dBm, bias current, temp, '
        'pre-FEC BER) and never mate green angled APC connectors to blue flat UPC.',
    whenToUse:
        'Monitor DOM + pre-FEC BER continuously on all 10G/25G/100G/400G trunks; '
        'adopt 400G-ZR/ZR+ coherent optics on metro/DCI spans alongside an '
        'open line system.',
    tradeoffs:
        '100G CWDM4 requires RS-FEC on many platforms while LR4 traditionally '
        'ran without FEC (until 100G-PAM4/400G made KP4 mandatory); forcing FEC '
        'mismatch kills links silently. Coherent ZR optics draw 15-24W and '
        'need switch airflow/power verification.',
    commands:
        'show interfaces transceiver details\n'
        'show controllers Optics0/0/0/0 | include Rx Power|Tx Power|OSNR|Pre-FEC',
    verify:
        'Check DOM Rx power inside vendor warning/alarm window (e.g., `-14` to '
        '`+0.5 dBm` typical 10G-LR, `-9.9` to `+0.5 dBm` typical 10G-SR), high '
        'Pre-FEC margin, and zero Post-FEC uncorrectable codewords.',
    pitfalls:
        'Plugging an angled green APC fiber into a flat blue UPC transceiver '
        'adds >3-5 dB reflection loss and permanently chips/scratches the '
        'ferrule end-face; clean and scope BOTH connector sides before mating.',
    facts: {
      'FEC modes':
          'Clause 74 (FC-FEC), Clause 91/108 (RS-FEC), Clause 119/134 (KP4)',
      'Polish mismatch':
          'Never mate green APC (8-deg angle) directly to blue UPC (flat)',
      'DOM canary':
          'Rising pre-FEC BER + Tx bias current predicts dying laser pre-outage',
    },
  ),
  NetworkTech(
    id: 'campus-fabric-evpn',
    name:
        'Modern Campus Architecture (Routed Access vs L2/EVPN Fabric, SGTs & mGig)',
    aliases: [
      'campus fabric',
      'routed access',
      'l3 routed access',
      'group-based policy',
      'campus evpn',
      'mgig',
      'poe++',
      '802.3bt',
    ],
    summary:
        'Modern campus designs eliminate spanning-tree failure domains by '
        'pushing Layer 3 / EVPN down to access closets, decoupling identity/policy '
        'from VLAN sprawl via Group-Based Policy (GBP/SGTs), and powering Wi-Fi '
        '6E/7 APs with mGig + 802.3bt PoE++.',
    mechanism:
        'Traditional L2 access closets + distribution HSRP pairs expose an '
        'entire building to STP loops, ARP floods, and VLAN pruning typos. '
        'Pure L3 Routed Access puts SVIs cleanly on each IDF access switch and '
        'runs OSPF/BGP ECMP uplinks to the core (<1 sec failover, zero blocked '
        'links). When mobility or micro-segmentation across buildings is needed, '
        'Campus EVPN/VXLAN (or Cisco SD-Access LISP+VXLAN) runs an L3 routed '
        'underlay plus an overlay that carries Group-Based Policy (16-bit '
        'Security Group Tags inside VXLAN-GPO/CMD headers) assigned by NAC so '
        'access control follows user identity rather than brittle IP subnets. '
        'Upgraded wiring pairs NBASE-T (`2.5G/5G` over existing Cat5e/Cat6) '
        'with `802.3bt` Type-3 (60W) / Type-4 (90W) PoE++.',
    whenToUse:
        'Prefer L3 Routed Access whenever subnets do not need to stretch across '
        'closets; use Campus EVPN + GBP when large healthcare/university campuses '
        'require seamless mobility + consistent macro/microsegmentation.',
    tradeoffs:
        'Campus EVPN adds VXLAN/BGP/PKI operational weight compared to pure L3 '
        'routed access; budget 802.3bt switch PSUs carefully for dual-uplink '
        'Wi-Fi 6E/7 APs that draw 35-55W peak.',
    commands:
        'show power inline\n'
        'show cts role-based permissions\n'
        'show ip ospf neighbor',
    verify:
        '`show spanning-tree` shows zero blocked uplinks in routed access; '
        '`show power inline` confirms allocated vs available PoE budget.',
    pitfalls:
        'Putting 48 Wi-Fi 6E/7 APs needing 45W each (`2,160 W`) on a single-'
        'PSU 740W PoE+ switch leaves half the APs dark or throttled to low RF '
        'chains (`802.3af/at` LLDP fallback).',
    facts: {
      'PoE++ (802.3bt)':
          'Type 3 = 60W PSE (51W PD), Type 4 = 90W PSE (71.3W PD)',
      'mGig (802.3bz)': '2.5G/5G over existing Cat5e/Cat6 up to 100 m',
      'Design win':
          'L3/EVPN uplinks eliminate STP blocked ports and broadcast sprawl',
    },
  ),
  NetworkTech(
    id: 'ipv6-enterprise-design',
    name:
        'Enterprise IPv6 Architecture (Nibble Planning, DHCPv6-PD, NAT64 & SAVI)',
    aliases: [
      'ipv6 enterprise',
      'ipv6 addressing plan',
      'nibble boundary',
      'dhcpv6-pd',
      'nat64',
      'dns64',
      '464xlat',
      'savi',
      'nd inspection',
      'rfc 6164',
    ],
    summary:
        'Clean enterprise IPv6 allocates `/48` per site along hex nibble '
        'boundaries, keeps every user/server LAN a standard `/64` (and `/127` '
        'for router point-to-points per RFC 6164), secures First-Hop ND with '
        'RA-Guard/SAVI, and bridges IPv4-only apps via NAT64/DNS64 + 464XLAT.',
    mechanism:
        'An IPv6 hex digit is 4 bits (one nibble), so aligning site/region/VLAN '
        'boundaries at `/40`, `/44`, `/48`, `/52`, `/56` makes summarization and '
        'ACLs effortless to read visually (`2001:db8:<site:16><vlan:16>::/64`). '
        'NEVER split user subnets smaller than `/64` because SLAAC, privacy '
        'extensions (RFC 8981), and ND rely on 64-bit Interface IDs; for router '
        'P2P links use `/127` (RFC 6164, carved out of a dedicated `/64` block) '
        'to prevent Neighbor Cache exhaustion attacks (`ping-pong` / bogus '
        'destination scans). At Layer 2, mirror DHCP Snooping/DAI using RA Guard '
        '+ DHCPv6 Guard + SAVI (`Source Address Validation Improvement`). For '
        'IPv6-only internal fabrics, stateful NAT64 + DNS64 translates A-only '
        'destinations transparently (`64:ff9b::/96`), while 464XLAT (CLAT+PLAT) '
        'supports legacy IPv4-literal apps.',
    whenToUse:
        'Use nibble-aligned `/48`-per-site + `/64`-per-VLAN design for every '
        'dual-stack or IPv6-mostly enterprise rollout; adopt NAT64/DNS64 when '
        'retiring legacy internal IPv4.',
    tradeoffs:
        'Using `/126` or `/127` on a LAN breaks SLAAC completely; running SLAAC '
        'with privacy addresses without First-Hop Security logs breaks user '
        'IP-to-MAC attribution unless ND/SAVI snooping logs bindings.',
    commands:
        'ipv6 unicast-routing\n'
        'interface GigabitEthernet0/1\n'
        ' ipv6 address 2001:db8:100:10::1/64\n'
        ' ipv6 nd ra guard attach-policy HOST-PORT',
    verify:
        '`show ipv6 neighbors`, `show ipv6 interface <intf>` (confirm `M`/`O` '
        'flags and `/64` prefix), and `show ipv6 snooping bindings`.',
    pitfalls:
        'Setting `M=0, O=0` on RAs without SLAAC A-flag leaves clients with NO '
        'address; setting `M=1` while forgetting `no ipv6 nd prefix ... '
        'autoconfig` issues BOTH SLAAC and stateful DHCPv6 addresses unexpectedly. '
        'Never block ICMPv6 blindly — Packet Too Big (Type 2) and ND (133-136) '
        'are mandatory!',
    facts: {
      'RFC 6164':
          'Use `/127` on router P2P links (stops ND cache DoS); `/64` on LANs',
      'Nibble boundary':
          'Multiples of 4 bits (`/36`, `/40`, `/44`, `/48`, `/52`, `/56`)',
      'NAT64 prefix': '`64:ff9b::/96` well-known translation prefix (RFC 6052)',
      'ND security':
          'RA Guard + DHCPv6 Guard + ND Inspection / SAVI on access ports',
    },
  ),
];
