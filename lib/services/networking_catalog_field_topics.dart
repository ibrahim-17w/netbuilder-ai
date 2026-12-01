part of 'networking_catalog.dart';

const _fieldTopics = <NetworkTech>[
  NetworkTech(
    id: 'packet-capture',
    name: 'Packet capture with Wireshark and tcpdump',
    aliases: ['wireshark', 'tcpdump', 'tshark', 'packet capture', 'pcapng'],
    summary:
        'Wireshark decodes packets and tcpdump captures or prints them. Begin with the interface and direction where you expect the packets to cross.',
    mechanism:
        'A capture filter keeps selected packets as they arrive. A Wireshark display filter selects which saved packets you see. Follow one connection from both endpoints and compare timestamps before attributing a drop to a device.',
    whenToUse:
        'Use a host-side capture for DNS, TCP handshake or retransmission questions. Use a switch mirror or an approved capture point to compare what leaves and arrives at a network boundary.',
    tradeoffs:
        'A narrow capture limits storage and exposure but can omit a dependency such as DNS or ARP. Complete payloads can include private data.',
    commands:
        'Example capture filter: `tcp port 443 and host 192.0.2.10`. Wireshark display filter: `tcp.port == 443 && ip.addr == 192.0.2.10`. Use `tcpdump -r trace.pcap` to read an existing capture.',
    verify:
        'Find the client SYN, the server SYN/ACK and the final ACK in order. Check both directions and the capture-drop counter before treating an absent packet as proof.',
    pitfalls:
        'Checksum offload can make locally captured outgoing frames appear to have invalid checksums. An empty capture can also mean the wrong interface or an overly narrow filter.',
  ),
  NetworkTech(
    id: 'wireguard',
    name: 'WireGuard',
    aliases: ['wireguard', 'wg show', 'wireguard allowedips'],
    summary:
        'WireGuard creates encrypted IP links between peers identified by public keys.',
    mechanism:
        'AllowedIPs associates destination prefixes with a peer when sending and validates source prefixes on traffic received from that peer. System routing also has to send the outbound traffic to the tunnel.',
    whenToUse:
        'Use it for a routed site-to-site link or client access when you control routing and key distribution.',
    tradeoffs:
        'The protocol keeps the tunnel simple. You still manage address overlap, DNS, key rotation and access policy.',
    verify:
        'Use `wg show` to compare latest handshake and transfer counters. Then inspect both route tables and test the actual remote subnet in both directions.',
    pitfalls:
        'A recent handshake only confirms peer communication. A missing return route, an overlapping AllowedIPs prefix or the wrong endpoint policy can still block a LAN.',
  ),
  NetworkTech(
    id: 'tailscale',
    name: 'Tailscale connectivity',
    aliases: ['tailscale', 'tailnet', 'derp'],
    summary:
        'Tailscale uses WireGuard connections between devices, with coordination and relays when a direct path cannot be established.',
    mechanism:
        'A direct path avoids a relay. Local NAT and UDP conditions influence path selection. Subnet routers advertise routes, and tailnet policy controls which flows are allowed.',
    whenToUse:
        'Use it for managed remote access or to bring specific private subnets into a tailnet.',
    tradeoffs:
        'Relays retain encrypted connectivity with possible latency and throughput costs. Exporting a whole subnet increases the policy scope.',
    verify:
        'Run `tailscale status`, `tailscale ping <peer>` and `tailscale netcheck`. For a reachable peer with an unreachable subnet, check route approval, route acceptance, forwarding and policy.',
    pitfalls:
        'Reaching the subnet router proves connectivity to that router. Check the advertised subnet and return path separately.',
  ),
  NetworkTech(
    id: 'pppoe',
    name: 'PPPoE access',
    aliases: ['pppoe', 'ppp over ethernet'],
    summary:
        'PPPoE carries a PPP session over Ethernet and is common on ISP access links.',
    mechanism:
        'Discovery locates an access concentrator before PPP negotiates the connection. A common Ethernet MTU of 1500 leaves 1492 bytes for IP over ordinary PPPoE. Some providers support a larger underlying Ethernet payload.',
    whenToUse:
        'Use PPPoE when the ISP provisions the WAN as PPPoE. Confirm its VLAN tag and credentials with the provider.',
    tradeoffs:
        'A smaller MTU affects packet sizing. A session can be established even when a route, DNS setting or path MTU is wrong.',
    verify:
        'Check link and VLAN first, then discovery, PPP authentication, assigned address and default route. If small transfers succeed, check path MTU and ICMP handling.',
    pitfalls:
        'Guessing the ISP VLAN or credentials can hide the actual discovery failure. Change MSS only after isolating a packet-size problem.',
  ),
  NetworkTech(
    id: 'docker-networking',
    name: 'Docker networking',
    aliases: [
      'docker networking',
      'docker network',
      'docker bridge',
      'docker host networking',
      'macvlan',
      'docker overlay',
    ],
    summary:
        'Docker network drivers determine which network namespace, links and addressing a container uses.',
    mechanism:
        'Bridge links containers on one Docker host. Host mode shares the host network namespace where supported. Macvlan gives containers a presence on the physical network. Overlay connects endpoints across Docker hosts in a Swarm.',
    whenToUse:
        'Start with a user-defined bridge for services on one Docker host. Choose another driver when the workload explicitly needs host networking, a first-class LAN presence or multi-host networking.',
    tradeoffs:
        'Publishing a bridge port exposes it at the configured host bind address. Host mode reduces isolation, macvlan has host-to-container restrictions, and overlay adds an encapsulation path.',
    verify:
        'Use `docker network ls` and `docker network inspect <network>`. Check the container listener, the host bind address and port, and resolution from a peer on the intended network.',
    pitfalls:
        'localhost in a bridge container means that container. An app listening on its container loopback usually cannot receive traffic via the published container port.',
  ),
  NetworkTech(
    id: 'restconf',
    name: 'RESTCONF',
    aliases: ['restconf', 'yang over http'],
    summary:
        'RESTCONF uses HTTP to read or edit data modeled in YANG on a network device.',
    mechanism:
        'A RESTCONF resource identifies a datastore or YANG node. The HTTP method and resource path determine what is read or changed. Verify the model and supported operations on the target platform.',
    whenToUse:
        'Use it for structured access when a device exposes the resources your automation needs.',
    tradeoffs:
        'It fits ordinary HTTP clients. A workflow that relies on NETCONF candidate, lock or commit semantics needs to check available device capabilities explicitly.',
    verify:
        'Start with a read of the advertised YANG library or a known resource over authenticated HTTPS. Inspect the status and RESTCONF error body, and confirm the namespace and list keys.',
    pitfalls:
        'A reachability check cannot establish that a YANG path exists. A 401 or 403 suggests authentication or authorization, while a missing resource can indicate a wrong path or absent model.',
  ),
  NetworkTech(
    id: 'http3-quic',
    name: 'HTTP/3 and QUIC',
    aliases: ['http/3', 'http3', 'quic'],
    summary: 'HTTP/3 carries HTTP over QUIC, a secure transport built on UDP.',
    mechanism:
        'QUIC integrates TLS 1.3 and multiplexes streams over one connection. Loss affecting one stream need not block delivery of an unrelated stream in the way that TCP stream delivery can.',
    whenToUse:
        'Check HTTP/3 for latency-sensitive web service delivery or when TCP and UDP paths behave differently.',
    tradeoffs:
        'Middleboxes may treat UDP differently, and encrypted transport limits what a transit capture can explain. Client implementations may fall back to HTTP/2.',
    verify:
        'Check the protocol negotiated in the browser and compare a test over HTTP/2 with an HTTP/3-capable client. Look for the expected UDP flow and verify the service path permits UDP 443 where applicable.',
    pitfalls:
        'HTTPS loading successfully can mean fallback. Confirm the negotiated protocol before concluding that the QUIC path worked.',
  ),
  NetworkTech(
    id: 'firewall-platforms',
    name: 'Firewall troubleshooting across platforms',
    aliases: [
      'fortigate',
      'palo alto',
      'pfsense',
      'meraki mx',
      'meraki firewall',
    ],
    summary:
        'FortiGate, Palo Alto Networks, pfSense and Meraki MX use different interfaces and policy models. A troubleshooting session starts with the actual traffic tuple and path.',
    mechanism:
        'Track source, destination, protocol, port, ingress, egress and any address translation. Compare the matching policy and session state with an equally specific return-path check.',
    whenToUse:
        'Follow this sequence when a flow that policy should permit fails across a managed firewall.',
    tradeoffs:
        'Rule order and NAT processing vary by platform and release. Verify platform-specific behavior before editing production rules.',
    verify:
        'Generate one documented test flow. Inspect the platform traffic log or session table for that flow, policy action and the addresses seen at the firewall.',
    pitfalls:
        'An existing session may outlive a policy edit. Use a new test connection and a precisely scoped observation before changing policy again.',
  ),
];
