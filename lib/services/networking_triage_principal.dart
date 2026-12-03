part of 'networking_triage.dart';

const Map<String, String> _principalFacilityNames = {
  'ROUTING-BGP': 'IOS-XR BGP routing',
  'L2-BFD': 'IOS-XR Layer-2 BFD',
  'ISIS': 'IS-IS',
  'BFD': 'BFD',
  'HSRP': 'HSRP',
  'VRRP': 'VRRP',
  'EC': 'EtherChannel / LACP',
  'UDLD': 'UDLD',
  'STP': 'Spanning Tree',
  'DHCP_SNOOPING': 'DHCP snooping',
  'SW_DAI': 'Dynamic ARP Inspection',
  'DOT1X': '802.1X authentication',
  'MPLS_LDP': 'MPLS LDP',
  'PIM': 'PIM multicast',
  'SSH': 'SSH server',
  'NAT': 'NAT',
  'VPC': 'NX-OS vPC',
  'PLATFORM': 'platform environmental monitoring',
};

const Map<String, _SyslogFact> _principalSyslogFacts = {
  'OSPF-4-ERRRCV': _SyslogFact(
    'the router received an invalid OSPF packet (bad area ID, authentication key/type mismatch, subnet mask mismatch, or hello/dead timer mismatch).',
    [
      '`show ip ospf interface <intf>` — compare area ID, subnet mask, timers, network type, and auth type.',
      '`debug ip ospf adj` briefly (in a safe window) — prints the exact rejected packet field.',
    ],
    'Check area, mask, timers, and auth against the exact neighbor IP named in the log.',
  ),
  'OSPF-4-DUPRTRID_AREA': _SyslogFact(
    'two routers inside the same OSPF area share an identical Router-ID, causing continuous LSA sequence wars and unstable routing.',
    [
      '`show ip ospf` — inspect local Router-ID.',
      '`show ip ospf database router adv-router <rid>` — locate the conflicting advertising interface/subnet.',
    ],
    'Assign each router a unique dedicated `/32` Loopback0 IP before clearing the OSPF process.',
  ),
  'BGP-3-MAXPFXEXCEED': _SyslogFact(
    'a BGP neighbor advertised more prefixes than the configured `maximum-prefix` limit, warning or tearing down the session to protect router memory.',
    [
      '`show ip bgp neighbors <peer> | include Maximum|Prefix` — verify limit vs received count.',
      '`show ip bgp neighbors <peer> received-routes` — see whether peer leaked full DFZ or unintended prefixes.',
    ],
    'Fix the peer leak or inbound prefix-list BEFORE raising `maximum-prefix`; never remove prefix limits on customer/peer sessions.',
  ),
  'ROUTING-BGP-5-ADJCHANGE': _SyslogFact(
    'an IOS-XR BGP peer changed state (`Up` or `Down`), with the NOTIFICATION or reset reason printed at the end of the line.',
    [
      '`show bgp neighbor <peer>` — inspect `Last error`, Hold timer expiry, and reset counters.',
      '`show bgp sessions` and BFD state if Fast Failover is bound.',
    ],
    'Inspect the Last Error code first — Hold Timer Expired points at transport/MTU/CoPP, not BGP policy.',
  ),
  'ISIS-5-ADJCHANGE': _SyslogFact(
    'an IS-IS L1 or L2 adjacency went Down or came Up on the named circuit.',
    [
      '`show isis neighbors detail` — check level match, Holdtime expiry, and BFD state.',
      '`show clns interface <intf>` — verify IS-IS area address, metric style, and CLNS MTU.',
    ],
    'Frequent IS-IS flaps break SR-MPLS / IGP cores; verify physical optics/BFD and Hello padding MTU before adjusting timers.',
  ),
  'BFD-6-BFD_SESS_DESTROYED': _SyslogFact(
    'a hardware/software BFD fast-liveness session tore down, immediately triggering OSPF/IS-IS/BGP/static route failover.',
    [
      '`show bfd neighbors details` — verify Diagnostic Code (`Control Detection Time Expired` vs `AdminDown` vs `Neighbor Signaled`).',
      'Interface Rx CRC/input drops and CoPP UDP `3784`/`4784` counters at the same timestamp.',
    ],
    'Detection-timer expiry with clean optics usually means QoS congestion or CoPP dropping BFD control frames.',
  ),
  'L2-BFD-6-SESSION_STATE_DOWN': _SyslogFact(
    'an IOS-XR per-member L2/Bundle BFD session went down, pulling a link out of a bundle or signaling fast transport failover.',
    [
      '`show bfd session` — check local/remote discriminators, diagnostic reason, and bundle member state.',
      '`show bundle <intf>` and transceiver DOM power on that specific fiber.',
    ],
    'When one bundle member BFD session drops while LACP stays slow, look for unidirectional fiber fault or micro-drops on that member.',
  ),
  'HSRP-5-STATECHANGE': _SyslogFact(
    'an HSRP gateway transitioned between Active, Standby, and Speak states (unexpected preempt or lost Hellos on UDP 1985 / 224.0.0.2 or .102).',
    [
      '`show standby brief` and `show standby` — check Active/Standby routers, priority, preempt, and tracking objects.',
      '`show interface <vlan-intf>` and spanning-tree TCN logs matching the failover timestamp.',
    ],
    'Check STP topology changes or tracked-interface flaps before blaming HSRP itself.',
  ),
  'VRRP-6-STATECHANGE': _SyslogFact(
    'a VRRP router moved between Master and Backup (IP protocol 112 to `224.0.0.18`).',
    [
      '`show vrrp` / `show vrrp brief` — inspect VRID priority, advertisement interval, and Master IP.',
      'Confirm IP protocol 112 is allowed cleanly across the L2/VLAN path and ACLs.',
    ],
    'Verify Master transitions align with tracked uplinks rather than dropped VRRP multicast advertisements.',
  ),
  'EC-5-L3DONTBNDL2': _SyslogFact(
    'a switch/router refused to bundle a member interface into an EtherChannel because one side is L2 (`switchport`) and another interface or channel is L3 (`no switchport`).',
    [
      '`show etherchannel summary` and `show running-config interface <port-channel-and-members>` — ensure port-channel and EVERY member share identical L2/L3 mode, VLANs, trunk mode, speed, and duplex.',
    ],
    'Configure L2/L3 mode and trunk parameters on the `Port-channel` interface and push consistently to all members before `no shut`.',
  ),
  'EC-5-UNBUNDLE': _SyslogFact(
    'an EtherChannel / LACP member port dropped out of the bundle because LACP PDUs timed out, physical link failed, or member config drifted.',
    [
      '`show etherchannel summary` and `show lacp neighbor` — inspect partner LACP flags (`Sync`, `Collecting`, `Distributing`) and actor/partner mismatch.',
      '`show interface <member> counters errors` — verify clean fiber/CRC counters on the kicked port.',
    ],
    'Never ignore a single unbundled member port: bundle capacity silently halved even though `Po1` remains UP.',
  ),
  'UDLD-4-UDLD_PORT_DISABLED': _SyslogFact(
    'UDLD detected a unidirectional fiber failure (local Tx light reaches peer, or peer echo stops returning) and err-disabled the port to prevent an STP loop.',
    [
      '`show udld <intf>` — shows unidirectional state and neighbor device/port.',
      '`show interfaces <intf> transceiver details` on BOTH ends to find the broken strand or mismatch.',
    ],
    'Do NOT blindly shut off UDLD aggressive mode to force a port up — inspect/swap the bad fiber strand first.',
  ),
  'SPANTREE-2-RECV_PVID_ERR': _SyslogFact(
    'STP received a 802.1Q BPDU whose encoded VLAN ID differs from the port\'s native/PVID VLAN — the link has a Native VLAN mismatch across the trunk and STP blocked it to prevent VLAN leakage.',
    [
      '`show interfaces trunk` on BOTH ends — compare `Native vlan` column and untagged switchport config.',
    ],
    'Match the native VLAN on both trunk ends consistently (`802.1Q` trunk standard) instead of disabling spanning-tree safety.',
  ),
  'STP-2-BRIDGE_ASSURANCE_BLOCK': _SyslogFact(
    'Spanning Tree Bridge Assurance blocked a network/peer port (`spanning-tree port type network`) because the peer stopped sending periodic BPDUs.',
    [
      '`show spanning-tree interface <intf> detail` — check `BA_Inc` (Bridge Assurance Inconsistent).',
      'Verify BOTH ends enable Bridge Assurance OR change access/host-facing ports from `network` back to `normal`/`edge`.',
    ],
    'Bridge Assurance requires RSTP/MST + `port type network` on BOTH sides of a point-to-point switch link.',
  ),
  'DHCP_SNOOPING-5-DHCP_SNOOPING_MATCH_MAC_FAIL': _SyslogFact(
    'DHCP Snooping dropped a client packet because the Ethernet source MAC did not match the DHCP `chaddr` client hardware address (common with hypervisors, VoIP phones, or spoofing tools).',
    [
      '`show ip dhcp snooping` and `show ip dhcp snooping binding` — confirm `verify mac-address` setting and connected port topology.',
    ],
    'Disable `ip dhcp snooping verify mac-address` only on verified hypervisor/relay ports that legitimately rewrite source MACs.',
  ),
  'SW_DAI-4-DHCP_SNOOPING_DENY': _SyslogFact(
    'Dynamic ARP Inspection dropped an ARP packet because `(IP, MAC, VLAN, Port)` was missing from the DHCP Snooping binding database.',
    [
      '`show ip dhcp snooping binding` and `show ip arp inspection statistics vlan <id>`.',
      'Verify whether the device uses a static IP (needs `arp access-list`) or sits behind an untrusted uplink trunk.',
    ],
    'Always trust switch-to-switch trunks for BOTH DHCP Snooping AND DAI, and add static ARP ACL entries for static hosts.',
  ),
  'DOT1X-5-FAIL': _SyslogFact(
    'an endpoint failed IEEE 802.1X authentication (bad/expired machine or user cert, wrong RADIUS shared secret, supplicant disabled, or NPS/ISE reject).',
    [
      '`show authentication sessions interface <intf> details` — read `Method status`, `Authz` outcome, and fallback to MAB.',
      'RADIUS server Live Logs (ISE/ClearPass/NPS) for exact reject code.',
    ],
    'Read the RADIUS reject reason before changing switch config; expired client machine certs look like random port lockouts.',
  ),
  'MPLS_LDP-5-NBRCHG': _SyslogFact(
    'an MPLS LDP neighbor session went Up or Down (TCP port 646 / UDP 646 Hello discovery), which breaks label-switched paths until IGP/LDP reconverges.',
    [
      '`show mpls ldp neighbor` and `show mpls ldp discovery` — verify LDP Router-ID (`/32` loopback) reachability and TCP 646.',
      'Check `mpls ldp sync` on IGP interfaces so OSPF/IS-IS avoids sending traffic over a link before LDP labels re-bind.',
    ],
    'Keep `mpls ldp igp sync` enabled so an interface coming back up does not blackhole VPN traffic before LDP finishes exchanging labels.',
  ),
  'PIM-5-NBRCHG': _SyslogFact(
    'a PIM multicast router adjacency changed state (IGP flap, DR switch, or PIM IP protocol 103 Hello expiry).',
    [
      '`show ip pim neighbor` and `show ip rpf` — check PIM Hello intervals, DR priority, and interface status.',
    ],
    'A PIM neighbor drop on the RPF interface breaks every multicast stream rooted behind it even if unicast stays up.',
  ),
  'SYS-3-CPUHOG': _SyslogFact(
    'a single IOS process held the CPU continuously without yielding, starving routing hellos, BFD, or STP timers.',
    [
      '`show processes cpu sorted` and `show processes cpu history` — match exact process name named in the log (`IP Input`, `BGP Router`, `SNMP ENGINE`, `Spanning Tree`).',
    ],
    'High `interrupt` % points to software-punted traffic / micro-DoS; high single `process` % points to SNMP MIB walks, ACL logging, or BGP churn.',
  ),
  'SSH-3-NO_MATCH': _SyslogFact(
    'an SSH login failed algorithm negotiation because client and router have zero overlapping key-exchange (`KEX`), cipher, or host-key algorithms.',
    [
      '`show ip ssh` — inspect active SSH version, KEX, MAC, and encryption suites.',
      'Test from client with `ssh -vvv <device>` to see both offered algorithm lists.',
    ],
    'Modern OpenSSH deprecates legacy `ssh-rsa` / `diffie-hellman-group14-sha1`; upgrade device IOS/KEX to SHA-2/ECDH instead of permanently weakening jump-host defaults.',
  ),
  'NAT-4-ADDRESS_EXHAUSTION': _SyslogFact(
    'the NAT/PAT pool has run out of public IPs or TCP/UDP translation ports, so new outbound user sessions are dropped immediately.',
    [
      '`show ip nat statistics` and `show ip nat translations total` — check pool % allocated vs misses.',
      'Check abnormal UDP/DNS connection storms or stale 24-hour translation timeouts.',
    ],
    'Expand the NAT/PAT pool IPs, tighten idle timeouts safely, or eliminate hairpinning NAT storms.',
  ),
  'VPC-2-PEER_LINK_DOWN': _SyslogFact(
    'NX-OS vPC Peer-Link failed completely; the vPC secondary immediately suspends all vPC member ports (if Keepalive is up) to prevent split-brain loops.',
    [
      '`show vpc` and `show port-channel summary` — check Peer-Link members, optics DOM power, and Keepalive L3 path.',
    ],
    'Never disable `peer-keepalive` or auto-recovery blindly; restore Peer-Link physical fibers cleanly.',
  ),
  'VPC-2-PEER_KEEPALIVE_RECV_FAIL': _SyslogFact(
    'the out-of-band L3 vPC Peer-Keepalive heartbeat stopped arriving; if the Peer-Link later drops, BOTH switches could go Active (dual-active split-brain)!',
    [
      '`show vpc peer-keepalive` — verify destination IP, VRF (`management` vs dedicated L3 VRF), and UDP port 3200.',
      'Ping peer keepalive IP inside that exact VRF.',
    ],
    'Fix keepalive routing immediately — Peer-Keepalive must NEVER traverse the vPC Peer-Link itself.',
  ),
  'CRYPTO-4-PKT_REPLAY_ERR': _SyslogFact(
    'IPsec ESP received an out-of-window encrypted sequence number and dropped the packet (anti-replay check — usually QoS/ECMP reordering or duplicate upstream transmission).',
    [
      '`show crypto ipsec sa detail | include replay|pkts` and interface QoS queuing.',
    ],
    'Do not prioritize subsets of packets differently across one single IPsec SA without widening `replay window-size`.',
  ),
  'PLATFORM-4-ELEMENT_TMP': _SyslogFact(
    'a switch/router thermal sensor crossed warning/critical temperature thresholds; left unaddressed, line cards or fans may throttle or force thermal shutdown.',
    [
      '`show environment temperature` and `show environment fan` — check intake vs exhaust delta, blocked air filters, or dead fan tray.',
    ],
    'A fan/intake failure can shut down a core chassis in minutes — dispatch rack airflow/cooling inspection right away.',
  ),
};

const Map<String, _SyslogFact> _junosSyslogFacts = {
  'RPD_BGP_NEIGHBOR_STATE_CHANGED': _SyslogFact(
    'Junos `rpd` recorded a BGP peer state transition (often `Established -> Idle` with exact BGP NOTIFICATION or HoldTime reason in message body).',
    [
      '`show bgp neighbor <peer-ip>` — verify `Last Error`, `Last Event`, and `Holdtime`.',
      '`show log messages | match <peer-ip>` and `show bfd session` if BFD-bound.',
    ],
    'Match the reported Last Event/Notification against peer ASN/capability (`OpenSent/Confirm`) vs L3/firewall TCP 179 (`Active/Idle`).',
  ),
  'RPD_OSPF_NBRDOWN': _SyslogFact(
    'Junos `rpd` dropped an OSPF neighbor adjacency (`Dead timer expired`, `Interface down`, or `MTU`/`Area` error).',
    [
      '`show ospf neighbor extensive` and `show ospf interface <intf>` — inspect timers, MTU, area, and BFD state.',
      '`show interfaces <intf> extensive` — rule out physical/CRC drops or flapping.',
    ],
    'Dead-timer expiry with clean physical stats points directly to CoPP/firewall dropping OSPF multicast Hellos or asymmetric MTU.',
  ),
  'RPD_ISIS_ADJDOWN': _SyslogFact(
    'Junos IS-IS adjacency transitioned Down because IIH Holdtime expired, MTU padding failed, or L1/L2 area/level mismatched.',
    [
      '`show isis adjacency extensive` and `show isis interface` — check hold time, MTU, and level alignment.',
    ],
    'Look closely at `show interfaces <intf> extensive` for CRC/MTU truncation when adjacencies flap cleanly in pairs.',
  ),
  'LACP_INTF_MUX_STATE_CHANGED': _SyslogFact(
    'Junos aggregated Ethernet (`ae`) LACP changed mux state (`Collecting distributing` <-> `Attached`/`Detached`) on a member link.',
    [
      '`show lacp interfaces <ae-intf>` — compare Actor/Partner system ID, key, and LACP timeout (`fast` vs `slow`).',
      '`show interfaces <member> extensive` for optics DOM power and PCS/CRC errors.',
    ],
    'Confirm fast/slow LACP periodic rates match on both ends and inspect any single-fiber unidirectional light drop.',
  ),
  'CHASSISD_IFDEV_DETACH_FPC': _SyslogFact(
    'a Junos FPC / line card detached or rebooted, taking every port on that card offline until PIC/FPC recovery completes.',
    [
      '`show chassis fpc` and `show chassis environment` — inspect temperature, power draw, and FPC reset count.',
      '`show log chassisd | last 50` and `show system core-dumps` for hardware/microcode fault.',
    ],
    'An unscheduled FPC detach is hardware/power/crash investigation — grab core-dumps before swapping or reseating.',
  ),
  'DFWD_POLICER_LIMIT_EXCEEDED': _SyslogFact(
    'a Junos firewall/CoPP policer exceeded its configured rate limit and began discarding excess packets (check whether DDoS/punt traffic or legitimate bursts hit `lo0` protection!).',
    [
      '`show firewall` — read exact filter + policer byte/packet discard counters.',
    ],
    'Never disable `lo0` protect policers globally; raise legitimate BGP/SNMP/BFD burst limits or trace the offending flood source.',
  ),
};

TriageAnswer? _lookupJunosSyslog(String evidence) {
  final upper = evidence.toUpperCase();
  for (final entry in _junosSyslogFacts.entries) {
    if (!upper.contains(entry.key)) continue;
    final fact = entry.value;
    final b = StringBuffer()
      ..writeln('`%${entry.key}` is a Junos system log event.')
      ..writeln()
      ..writeln('What it means: ${fact.meaning}')
      ..writeln()
      ..writeln('What I would run:');
    for (final check in fact.checks) {
      b.writeln('- $check');
    }
    if (fact.rule.isNotEmpty) {
      b.writeln();
      b.writeln('Rule: ${fact.rule}');
    }
    return TriageAnswer(
      b.toString().trim(),
      'syslog-${entry.key.toLowerCase()}',
    );
  }
  return null;
}
