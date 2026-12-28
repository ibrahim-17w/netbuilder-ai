import '../../models/network_intent.dart';
import '../network_tools.dart';
import '../packet_tracer/catalog.dart';
import '../packet_tracer/hardware_check.dart';

/// Bounded static-LAN edit. Anything beyond one explicit command is reviewed.
class NamedSwitchPcPlacement {
  static final _command = RegExp(
    r'^(?:please\s+)?add\s+([1-9][0-9]*)\s+pcs?\s+to\s+(sw[0-9]+)[.!]?$',
    caseSensitive: false,
  );

  static ({String switchName, int count})? read(String text) {
    final m = _command.firstMatch(text.trim());
    final count = m == null ? null : int.tryParse(m[1]!);
    return m == null || count == null
        ? null
        : (switchName: m[2]!, count: count);
  }

  static ({
    List<NetLink> links,
    List<InterfaceAddr> addresses,
    String switchName,
  })
  plan(NetworkIntent intent, String request, List<NetNode> devices) {
    Never hold(String why) =>
        throw FormatException('$why The existing network was not changed.');
    final matches = intent.nodes
        .where((n) => n.name.toLowerCase() == request.toLowerCase())
        .toList();
    if (matches.length != 1 || matches.single.type != 'switch') {
      hold('No single switch named "$request" exists in this plan.');
    }
    final sw = matches.single;
    if (intent.vlans.isNotEmpty ||
        intent.security.interVlanRouting ||
        intent.security.hsrp ||
        intent.security.portSecurity ||
        intent.security.dhcpSnooping ||
        intent.security.etherChannel ||
        intent.security.extendedAcl ||
        intent.interfaces.isNotEmpty ||
        intent.importedConfigDigests.isNotEmpty ||
        intent.accessLists.isNotEmpty ||
        intent.nodes.any((n) => n.services.contains('dhcp')) ||
        intent.addressing.any((a) => a.ip6Cidr?.isNotEmpty == true)) {
      hold(
        'The shortcut needs a plain static IPv4 LAN. Choose the exact LAN or address policy for ${sw.name} in the topology editor.',
      );
    }

    final switchLinks = intent.links
        .where((l) => l.a == sw.name || l.b == sw.name)
        .toList();
    String peer(NetLink l) => l.a == sw.name ? l.b : l.a;
    String peerPort(NetLink l) => l.a == sw.name ? l.bIf : l.aIf;
    String localPort(NetLink l) => l.a == sw.name ? l.aIf : l.bIf;
    final byName = {for (final n in intent.nodes) n.name: n};
    final gateways = switchLinks
        .where((l) => byName[peer(l)]?.type == 'router')
        .toList();
    Iterable<InterfaceAddr> peerAddresses(NetLink l) => intent.addressing.where(
      (a) =>
          a.node == peer(l) && ptPortName(a.iface) == ptPortName(peerPort(l)),
    );
    if (gateways.length != 1 || gateways.single.isSerial) {
      hold('${sw.name} needs one directly connected router LAN.');
    }
    final uplink = gateways.single;
    final gatewayRows = peerAddresses(uplink).toList();
    final gateway = gatewayRows.length == 1 ? gatewayRows.single : null;
    final subnet = gateway == null ? null : NetworkTools.subnet(gateway.ipCidr);
    if (gateway == null || subnet == null || subnet.prefix >= 31) {
      hold('${sw.name} has no single usable IPv4 gateway.');
    }
    final first = NetworkTools.ipToInt(subnet.firstHost)!;
    final last = NetworkTools.ipToInt(subnet.lastHost)!;
    final gatewayIp = NetworkTools.ipToInt(gateway.ipCidr.split('/').first);
    if (gatewayIp == null || gatewayIp < first || gatewayIp > last) {
      hold('${sw.name} has no usable IPv4 gateway address.');
    }
    if (intent.addressing.any(
      (a) =>
          a != gateway &&
          byName[a.node]?.type == 'router' &&
          NetworkTools.sameSubnet(a.ipCidr, gateway.ipCidr),
    )) {
      hold('A different routed interface also claims the LAN for ${sw.name}.');
    }
    for (final link in switchLinks.where((l) => l != uplink)) {
      final node = byName[peer(link)];
      final addressing = node?.serviceRules['addressing'];
      final rows = peerAddresses(link).toList();
      if (node == null ||
          !const {'pc', 'server', 'laptop', 'printer'}.contains(node.type) ||
          (addressing is Map && addressing['mode'] == 'dhcp') ||
          rows.length != 1 ||
          !NetworkTools.sameSubnet(rows.single.ipCidr, gateway.ipCidr)) {
        hold(
          '${sw.name} has an attached device whose static LAN is not proven.',
        );
      }
    }
    final copper = PacketTracerCatalog.instance.cable('copper');
    final variants = PtHardwareCheck.variantsForNode(sw);
    if (copper == null || !copper.templateAvailable || variants.isEmpty) {
      hold(
        'The hardware variant for ${sw.name} has no verified local template.',
      );
    }
    final occupied = {for (final l in switchLinks) ptPortName(localPort(l))};
    final free = variants.first.ports.where((p) {
      final key = ptPortName(p.name);
      return p.family == 'fastethernet' &&
          !p.inferred &&
          copper.accepts(p) &&
          !occupied.contains(key) &&
          variants.every(
            (v) => v.ports.any(
              (port) =>
                  !port.inferred &&
                  ptPortName(port.name) == key &&
                  copper.accepts(port),
            ),
          );
    }).toList();
    if (free.length < devices.length) {
      hold(
        '${sw.name} does not have ${devices.length} free compatible access ports.',
      );
    }
    final used = <int>{
      for (final a in intent.addressing)
        if (NetworkTools.ipToInt(a.ipCidr.split('/').first) case final int ip)
          ip,
      for (final n in intent.nodes)
        if (n.mgmtIp != null)
          if (NetworkTools.ipToInt(n.mgmtIp!.split('/').first)
              case final int ip)
            ip,
    };
    final freeIps = <int>[];
    for (var ip = first; ip <= last && freeIps.length < devices.length; ip++) {
      if (!used.contains(ip)) freeIps.add(ip);
    }
    if (freeIps.length < devices.length) {
      hold(
        '${sw.name} does not have ${devices.length} unused IPv4 addresses in its LAN.',
      );
    }
    final links = <NetLink>[];
    final addresses = <InterfaceAddr>[];
    for (var i = 0; i < devices.length; i++) {
      final device = devices[i];
      final variants = PtHardwareCheck.variantsForNode(device);
      final endpoint = variants.isEmpty
          ? null
          : variants.first.ports
                .where(
                  (p) =>
                      p.family == 'fastethernet' &&
                      copper.accepts(p) &&
                      variants.every(
                        (v) => v.ports.any(
                          (e) =>
                              ptPortName(e.name) == ptPortName(p.name) &&
                              copper.accepts(e),
                        ),
                      ),
                )
                .firstOrNull;
      if (endpoint == null) {
        hold('The new PC has no matching Ethernet template.');
      }
      links.add(
        NetLink(
          a: sw.name,
          aIf: free[i].name,
          b: device.name,
          bIf: endpoint.name,
          cable: copper.id,
          exactPorts: true,
        ),
      );
      addresses.add(
        InterfaceAddr(
          node: device.name,
          iface: endpoint.name,
          ipCidr: '${NetworkTools.intToIp(freeIps[i])}/${subnet.prefix}',
        ),
      );
    }
    return (links: links, addresses: addresses, switchName: sw.name);
  }
}
