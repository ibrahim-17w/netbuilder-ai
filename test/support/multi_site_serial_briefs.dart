// Exact user-submitted network design regression fixtures, without chat metadata.
const multiCampusFull =
    r'''Build a complete enterprise university network with three physical sites named HQ, North Campus and South Campus.

**Exact device inventory — 325 devices**

HQ:
- 120 PCs
- 6 Cisco 2960-24TT switches
- 2 Cisco 2911 routers
- 4 servers

North Campus:
- 90 PCs
- 4 Cisco 2960-24TT switches
- 2 Cisco 2911 routers

South Campus:
- 90 PCs
- 4 Cisco 2960-24TT switches
- 2 Cisco 2911 routers
- 1 server

**WAN infrastructure**

- Install compatible serial interface modules in all six routers.
- Connect the six routers in a redundant ring using six serial DCE/DTE cables.
- Use a unique /30 subnet for each serial connection from 10.255.0.0/24.
- Configure a clock rate of 64000 on every DCE interface.
- Use PPP encapsulation on both ends of every serial connection.
- Enable all required interfaces.

**LAN infrastructure**

Create three department VLANs at each site, with unique subnets:

HQ:
- VLAN 10: Engineering, 40 PCs, 10.10.10.0/26
- VLAN 20: Administration, 40 PCs, 10.10.20.0/26
- VLAN 30: Science, 40 PCs, 10.10.30.0/26
- VLAN 40: Servers, 10.10.40.0/28

North Campus:
- VLAN 50: Engineering, 30 PCs, 10.20.50.0/26
- VLAN 60: Administration, 30 PCs, 10.20.60.0/26
- VLAN 70: Science, 30 PCs, 10.20.70.0/26

South Campus:
- VLAN 80: Engineering, 30 PCs, 10.30.80.0/26
- VLAN 90: Administration, 30 PCs, 10.30.90.0/26
- VLAN 100: Science, 30 PCs, 10.30.100.0/26
- VLAN 110: Servers, 10.30.110.0/28

Configure appropriate access ports, 802.1Q trunks and router subinterfaces. Distribute devices across switches without exceeding physical port capacity.

**Routing**

- Use OSPF process 1, area 0, as the single project-wide routing protocol.
- Advertise all LAN and serial WAN subnets.
- Assign unique router IDs.
- Configure LAN-facing interfaces as passive.
- Ensure alternative routing paths exist when any single serial connection fails.

**Server services**

Configure the four HQ servers as:
- Central DHCP server
- DNS server
- HTTP server
- FTP server

Configure the South Campus server as a secondary HTTP server.

Use static IP addresses for all servers. Configure DHCP pools for all nine PC VLANs and DHCP relay on the appropriate router subinterfaces.

Create DNS records for both HTTP servers.

**Security**

- Prevent Science VLANs from accessing Administration VLANs at any site.
- Allow Science VLANs to access DNS and HTTP services.
- Preserve DHCP functionality.
- Configure extended ACLs in the correct direction.
- Enable SSH management on all routers and switches.
- Disable Telnet and unused switch ports.

**Visual layout**

- Separate the three physical sites clearly.
- Group PCs by department and VLAN.
- Place WAN routers centrally.
- Clearly distinguish serial cables from Ethernet cables.
- Avoid overlapping VLAN backgrounds.
- Assign unique, descriptive names to every device.

**Validation**

Before generating the .pkt file, verify:

- Exactly 325 devices.
- Correct serial modules, interfaces and cables.
- No duplicate IP addresses or overlapping subnets.
- Correct VLAN membership and trunk configuration.
- Valid router subinterfaces and default gateways.
- Sufficient physical switch ports.
- Complete DHCP pools and relay configuration.
- Correct OSPF configuration.
- Predicted connectivity between authorized devices.
- Predicted blocking of unauthorized traffic.
- Alternative WAN paths after a single serial link failure.

Do not silently reduce device counts, change subnet assignments, introduce additional VLANs or substitute serial connections with Ethernet.

If any requested feature is unsupported, explicitly identify it rather than silently replacing it.

Generate the Cisco Packet Tracer .pkt file.''';

const multiCampusShort =
    r'''Create a NEW network from scratch and generate a Cisco Packet Tracer .pkt file.

Build an enterprise university network containing exactly 325 devices across three physical sites:

HQ: 120 PCs, 6 Cisco 2960 switches, 2 Cisco 2911 routers and 4 servers.

North Campus: 90 PCs, 4 Cisco 2960 switches and 2 Cisco 2911 routers.

South Campus: 90 PCs, 4 Cisco 2960 switches, 2 Cisco 2911 routers and 1 server.

Connect all six routers in a redundant ring using serial DCE/DTE cables and compatible serial modules. Configure PPP encapsulation, DCE clock rates of 64000 and unique /30 WAN subnets.

Create three department VLANs per site, using unique /26 subnets. Create separate server VLANs at HQ and South Campus.

Configure OSPF area 0 as the project-wide routing protocol, centralized DHCP, DHCP relay, DNS, HTTP, FTP and inter-VLAN routing.

Use extended ACLs to prevent Science departments from accessing Administration departments while preserving access to server services.

Validate all configurations and generate the .pkt file without reducing the device count.''';
