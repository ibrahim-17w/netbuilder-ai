part of 'study_pack.dart';

const _encor = <StudyQuestion>[
  StudyQuestion.english(
    id: 'encor-lacp-vlan-mismatch',
    topic: 'Switching',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · Layer 2 troubleshooting',
    prompt:
        'One link in a two-member LACP bundle is suspended after its '
        'trunk settings were changed. What should you compare first?',
    choices: [
      'The member interfaces and intended port-channel configuration at each end',
      'The loopback IPv4 addresses of the switches',
      'The OSPF process IDs on both switches',
      'The load-balancing hash used by the default gateway',
    ],
    firstDisplayedChoice: 2,
    answer: 0,
    explanation:
        'Check membership and the compatibility of member settings '
        'before using traffic distribution to judge the aggregate.',
  ),
  StudyQuestion.english(
    id: 'encor-bpduguard-edge',
    topic: 'Switching',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · Spanning tree protections',
    prompt:
        'An edge port with BPDU Guard enters err-disabled immediately '
        'after a device is connected. What evidence should you check first?',
    choices: [
      'The VLAN name on the neighboring access switch',
      'The port’s log reason and the device sending BPDUs',
      'The DHCP pool’s lease duration',
      'The local spanning-tree root priority alone',
    ],
    firstDisplayedChoice: 3,
    answer: 1,
    explanation:
        'BPDU Guard reacts to received BPDUs. Identify the device '
        'or wiring fault before re-enabling an edge port.',
  ),
  StudyQuestion.english(
    id: 'encor-hsrp-track',
    topic: 'Routing',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · First hop redundancy',
    prompt:
        'The active HSRP router loses its upstream link yet stays active. '
        'Both routers can still exchange HSRP messages over the LAN. What '
        'should you inspect?',
    choices: [
      'The DHCP lease on a randomly selected endpoint',
      'The subnet mask on the standby router’s uplink only',
      'The tracked object, priority decrement and preemption settings',
      'The spanning-tree root MAC address for an unrelated VLAN',
    ],
    firstDisplayedChoice: 0,
    answer: 2,
    explanation:
        'The control exchange may remain healthy while the '
        'forwarding path fails. Tracking, priority and preemption determine '
        'whether the peer can assume the active role.',
  ),
  StudyQuestion.english(
    id: 'encor-ospfv3-link-local',
    topic: 'Routing',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · OSPFv3',
    prompt:
        'An IPv6 route learned from OSPFv3 shows an fe80:: next hop. '
        'What additional information identifies the next hop unambiguously?',
    choices: [
      'The autonomous system number',
      'The DHCPv6 client DUID',
      'The peer’s global IPv6 address on every link',
      'The outgoing interface',
    ],
    firstDisplayedChoice: 2,
    answer: 3,
    explanation:
        'Link-local addresses have link scope. The outgoing '
        'interface identifies the link on which the next hop is reachable.',
  ),
  StudyQuestion.english(
    id: 'encor-netconf-candidate-review',
    topic: 'Operations',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · Structured configuration',
    prompt:
        'A NETCONF server advertises the candidate capability. A change '
        'was applied to candidate and the running configuration is unchanged. '
        'What should happen after reviewing the candidate?',
    choices: [
      'Commit the candidate to running',
      'Subscribe to an unrelated gNMI sensor',
      'Close the session to trigger an automatic commit',
      'Change the HTTP method to GET',
    ],
    firstDisplayedChoice: 1,
    answer: 0,
    explanation:
        'The candidate datastore holds proposed edits. Commit '
        'applies the candidate to running on devices with that capability.',
  ),
  StudyQuestion.english(
    id: 'encor-pat-evidence',
    topic: 'IP Services',
    level: StudyPack.ccnpPilot,
    objective: 'ENCOR pilot · Forwarding evidence',
    prompt:
        'A ping from an inside host succeeds after a PAT edit. Which '
        'observation confirms translation happened for that test flow?',
    choices: [
      'The inside interface configuration contains ip nat inside',
      'A matching entry shows the inside local and translated inside global values',
      'The default route has an administrative distance of one',
      'The destination responds from the router itself',
    ],
    firstDisplayedChoice: 2,
    answer: 1,
    explanation:
        'The translation table ties the original and translated '
        'identifiers to the observed flow. Configuration by itself only '
        'describes how translation should occur.',
  ),
];
