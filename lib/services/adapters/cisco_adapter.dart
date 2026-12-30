import '../ios_supplement.dart';
import '../rip_path_model.dart';
import '../packet_tracer/catalog.dart';
import '../../models/network_intent.dart';
import '../../models/typed_plan_config.dart';
import '../network_tools.dart';
import '../plan_config_composer.dart';

/// Compiles universal intent -> Cisco IOS running-config per device.
class CiscoAdapter {
  /// Device kinds with an IOS-style CLI in Packet Tracer.  Everything else
  /// (PC/server/laptop/printer via Desktop > IP Configuration, ASA and
  /// wireless devices via their own GUI) is configured another way, and
  /// typing IOS at it would only open tabs and land random clicks.
  static const Set<String> cliTypes = {'router', 'switch'};

  static Map<String, String> render(NetworkIntent intent) {
    final out = <String, String>{};
    for (final n in intent.nodes) {
      if (!cliTypes.contains(n.type)) continue;
      final sb = StringBuffer();
      sb.writeln('hostname ${n.name.replaceAll(RegExp(r'\s+'), '-')}');
      sb.writeln('no ip domain-lookup');
      final domain = n.serviceRules['iosDomain'];
      if (domain is String &&
          RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$').hasMatch(domain)) {
        sb.writeln('ip domain-name $domain');
      }
      sb.writeln('service password-encryption');
      sb.writeln('!');
      final allAddrs = intent.addressing
          .where((a) => a.node == n.name)
          .toList();
      final addrs = allAddrs
          .where((a) => NetworkTools.parseCidr(a.ipCidr) != null)
          .toList();
      for (final a in allAddrs) {
        if (n.type == 'router' &&
            intent.security.interVlanRouting &&
            _isDot1qAddress(intent, a)) {
          continue;
        }
        final ifaceCfg = intent.interfaceConfigFor(n.name, a.iface);
        sb.writeln('interface ${a.iface}');
        sb.writeln(
          ' description ${ifaceCfg?.description ?? 'to-${_peerOf(intent, n.name, a.iface)}'}',
        );
        if (a.ipCidr.isNotEmpty) {
          sb.writeln(
            ' ip address ${_netHost(a.ipCidr)} ${_mask(_prefix(a.ipCidr))}',
          );
        }
        final helpers = n.serviceRules['iosHelpers'];
        if (helpers is Map) {
          for (final pair in helpers.entries) {
            if (ptPortName(pair.key.toString()) != ptPortName(a.iface) ||
                pair.value is! List) {
              continue;
            }
            for (final ip in (pair.value as List).whereType<String>()) {
              if (NetworkTools.ipToInt(ip) != null) {
                sb.writeln(' ip helper-address $ip');
              }
            }
          }
        }
        if (isDceSerial(intent, n.name, a.iface)) {
          // Packet Tracer rejects a serial interface without a clock rate on
          // the DCE end (and rejects one WITH it on the DTE end), so this
          // must agree with the cable the executor picks.
          sb.writeln(' clock rate 64000');
        }
        if (ifaceCfg?.natSide != null) {
          sb.writeln(' ip nat ${ifaceCfg!.natSide}');
        }
        if (ifaceCfg?.aclIn != null) {
          sb.writeln(' ip access-group ${ifaceCfg!.aclIn} in');
        }
        if (ifaceCfg?.aclOut != null) {
          sb.writeln(' ip access-group ${ifaceCfg!.aclOut} out');
        }
        sb.writeln(ifaceCfg?.shutdown == true ? ' shutdown' : ' no shutdown');
        sb.writeln('exit');
      }
      if (n.type == 'router' && intent.security.interVlanRouting) {
        _renderInterVlan(sb, intent, n);
      }
      if (n.type == 'switch') {
        for (final v in _vlansForSwitch(intent, n)) {
          sb.writeln('vlan $v');
          sb.writeln(' name VLAN$v');
          sb.writeln('exit');
        }
        _renderSwitchVlanPorts(sb, intent, n);
        _renderSwitchManagement(sb, intent, n);
        _renderSpanningTree(sb, intent, n);
        _renderEtherChannel(sb, intent, n);
      }
      final typedRouting = n.type == 'router'
          ? intent.routingInstanceFor(n.name)
          : null;
      if (typedRouting != null) {
        _renderTypedRouting(sb, intent, n, typedRouting, addrs);
      }
      _renderTypedAccessListsAndNat(sb, intent, n);
      if (typedRouting == null &&
          n.type == 'router' &&
          intent.routing == 'ospf') {
        sb.writeln('router ospf 1');
        for (final a in addrs) {
          // proper network + wildcard from the SUBNET, not the host IP
          sb.writeln(
            ' network ${_netBase(a.ipCidr)} ${_wildcard(_prefix(a.ipCidr))} area 0',
          );
        }
        sb.writeln('exit');
      }
      if (typedRouting == null &&
          n.type == 'router' &&
          intent.routing == 'eigrp') {
        // One process, one autonomous-system number: every router in the
        // plan speaks the same AS so the neighbours actually form.
        sb.writeln('router eigrp 10');
        sb.writeln(' no auto-summary');
        final nets = <String>{};
        for (final a in addrs) {
          // EIGRP speaks classful-ish network statements with a wildcard;
          // dedupe so two interfaces on one subnet never repeat a line.
          nets.add(
            ' network ${_netBase(a.ipCidr)} ${_wildcard(_prefix(a.ipCidr))}',
          );
        }
        for (final net in nets) {
          sb.writeln(net);
        }
        sb.writeln('exit');
      }
      if (typedRouting == null &&
          n.type == 'router' &&
          intent.routing == 'rip') {
        sb.writeln('router rip');
        sb.writeln(' version 2');
        sb.writeln(' no auto-summary');
        final nets = addrs
            .map((a) => ripMajorNetwork(a.ipCidr))
            .nonNulls
            .toSet();
        for (final net in nets) {
          sb.writeln(' network $net');
        }
        sb.writeln('exit');
      }
      if (typedRouting == null &&
          n.type == 'router' &&
          intent.routing == 'bgp') {
        // iBGP between the plan's routers, AS 65001, one neighbour per
        // transit peer; the LANs are advertised into the table.
        sb.writeln('router bgp 65001');
        sb.writeln(' bgp log-neighbor-changes');
        final peers = <String>{};
        for (final l in intent.links) {
          final peer = l.a == n.name ? l.b : (l.b == n.name ? l.a : null);
          if (peer == null ||
              !intent.nodes.any((x) => x.name == peer && x.type == 'router')) {
            continue;
          }
          final peerIp = _linkLocalIp(intent, l, peer);
          if (peerIp != null) peers.add(' neighbor $peerIp remote-as 65001');
        }
        final nets = <String>{};
        for (final a in addrs) {
          if (_onTransitLink(intent, n.name, a.iface)) continue;
          nets.add(
            ' network ${_netBase(a.ipCidr)} mask ${_mask(_prefix(a.ipCidr))}',
          );
        }
        for (final p in peers) {
          sb.writeln(p);
        }
        for (final net in nets) {
          sb.writeln(net);
        }
        sb.writeln('exit');
      }
      // IPv6: unicast-routing plus spelled-out addresses on router
      // interfaces; endpoints get SLAAC from the advertisements these
      // lines trigger, so only router interfaces need configured addresses.
      final hasV6 = allAddrs.any((a) => a.ip6Cidr != null);
      if (n.type == 'router' && hasV6) {
        sb.writeln('ipv6 unicast-routing');
        for (final a in allAddrs.where((a) => a.ip6Cidr != null)) {
          sb.writeln('interface ${a.iface}');
          sb.writeln(' ipv6 address ${a.ip6Cidr}');
          sb.writeln(' ipv6 enable');
          if (intent.routing == 'ospf' && addrs.isNotEmpty) {
            sb.writeln(' ipv6 ospf 1 area 0');
          }
          sb.writeln('exit');
        }
        if (intent.routing == 'ospf' && addrs.isNotEmpty) {
          sb.writeln('ipv6 router ospf 1');
          sb.writeln(' router-id ${_netHost(addrs.first.ipCidr)}');
          sb.writeln('exit');
        }
      }
      if (n.type == 'router') {
        final dhcp = n.serviceRules['dhcp'];
        final planned = dhcp is Map && dhcp['mode'] == 'server';
        if (planned || n.serviceRules['cliDhcpPools'] is List) {
          sb.write(
            PlanConfigComposer.routerDhcpConfig(
              intent,
              n.name,
              includePlanned: planned,
            ),
          );
        }
        _renderStaticRoutes(sb, intent, n);
        // A firewall on the WAN edge is the LAN's default way out: without
        // a default route through it the ASA sits in path but carries no
        // traffic and the internet access a brief asked for is dead.  This
        // runs for EVERY router, security request or not - which is why it
        // lives here and not inside _renderSecurity.
        final fwPeer = _firewallTransit(intent, n.name);
        if (fwPeer != null && (intent.routing == 'static')) {
          sb.writeln('ip route 0.0.0.0 0.0.0.0 ${fwPeer.$2}');
        }
        _renderEdgeNat(sb, intent, n);
      }
      // Switches get the layer-2 half of this (port security, snooping),
      // routers the AAA/ACL/VPN half - so the call stays outside the
      // router guard above.
      _renderSecurity(sb, intent, n);
      if (n.type == 'router') {
        _renderHsrp(sb, intent, n);
      }
      for (final e in IosSupplement.read(n.serviceRules['iosExtra']).entries) {
        if (e.key.isNotEmpty) {
          sb.writeln(
            IosSupplement.isBlock(e.key) ? e.key : 'interface ${e.key}',
          );
        }
        for (final line in e.value) {
          sb.writeln(e.key.isEmpty ? line : ' $line');
        }
        if (e.key.isNotEmpty) sb.writeln(' exit');
      }
      sb.writeln('end');
      sb.writeln('write memory');
      out[n.name] = sb.toString();
    }
    return out;
  }

  /// A router's typed routing instance (see typed_plan_config.dart).
  /// Stated networks/neighbors win; anything unstated falls back to the
  /// same addressing/link derivations the legacy global blocks use, so a
  /// typed instance that only sets a process id renders exactly like the
  /// legacy plan for that protocol.
  static void _renderTypedRouting(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
    RoutingInstanceConfig cfg,
    List<InterfaceAddr> addrs,
  ) {
    void staticRoutes() {
      for (final route in cfg.staticRoutes) {
        final ad = route.administrativeDistance;
        sb.writeln(
          'ip route ${route.prefix} ${_mask(route.prefixLength)} '
          '${route.nextHop}${ad == null ? '' : ' $ad'}',
        );
      }
    }

    List<String> derivedNetworks({bool excludeTransit = false}) {
      final nets = <String>{};
      for (final a in addrs) {
        if (excludeTransit && _onTransitLink(intent, device.name, a.iface)) {
          continue;
        }
        nets.add('${_netBase(a.ipCidr)} ${_wildcard(_prefix(a.ipCidr))}');
      }
      return nets.toList();
    }

    switch (cfg.protocol) {
      case 'ospf':
        sb.writeln('router ospf ${cfg.processId ?? 1}');
        if (cfg.ospfPassive['default'] == true) {
          sb.writeln(' passive-interface default');
        }
        for (final e in cfg.ospfPassive.entries.where(
          (e) => e.key != 'default',
        )) {
          sb.writeln(' ${e.value ? '' : 'no '}passive-interface ${e.key}');
        }
        String ospfIfaceKey(String name) => _normIface(
          name.replaceFirstMapped(
            RegExp(r'^(Gi|Fa|Se)(?=\d)', caseSensitive: false),
            (m) => m.group(0)!.substring(0, 1),
          ),
        );
        final areas = cfg.ospfAreas.toSet();
        final defaultArea = areas.length <= 1 ? (areas.firstOrNull ?? 0) : null;
        final ifaceAreas = {
          for (final entry in cfg.ospfInterfaceAreas.entries)
            ospfIfaceKey(entry.key): entry.value,
        };
        if (ifaceAreas.isNotEmpty) {
          final known = {for (final addr in addrs) ospfIfaceKey(addr.iface)};
          for (final iface in ifaceAreas.keys) {
            if (!known.contains(iface)) {
              sb.writeln(
                '! NetBuilder: no IPv4 address on OSPF interface $iface.',
              );
            }
          }
          for (final addr in addrs) {
            final area = ifaceAreas[ospfIfaceKey(addr.iface)];
            if (area != null && area >= 0 && area <= 4294967295) {
              sb.writeln(
                ' network ${_netHost(addr.ipCidr)} 0.0.0.0 area $area',
              );
            }
          }
        }
        final networks = cfg.networks.isNotEmpty
            ? cfg.networks
            : ifaceAreas.isEmpty
            ? derivedNetworks()
            : const <String>[];
        for (final net in networks) {
          if (RegExp(r'\barea\s+\d+', caseSensitive: false).hasMatch(net)) {
            sb.writeln(' network $net');
          } else if (defaultArea != null && ifaceAreas.isEmpty) {
            sb.writeln(' network $net area $defaultArea');
          } else {
            sb.writeln(
              '! NetBuilder: assign an OSPF area explicitly for $net.',
            );
          }
        }
        sb.writeln('exit');
      case 'eigrp':
        sb.writeln(
          'router eigrp ${cfg.autonomousSystem ?? cfg.processId ?? 10}',
        );
        sb.writeln(' no auto-summary');
        for (final net
            in cfg.networks.isNotEmpty ? cfg.networks : derivedNetworks()) {
          sb.writeln(' network $net');
        }
        sb.writeln('exit');
      case 'rip':
        sb.writeln('router rip');
        sb.writeln(' version 2');
        sb.writeln(' no auto-summary');
        final arguments = cfg.networks.isNotEmpty
            ? cfg.networks
            : addrs.map((a) => a.ipCidr);
        for (final net in arguments.map(ripMajorNetwork).nonNulls.toSet()) {
          sb.writeln(' network $net');
        }
        if (arguments.any((s) => ripMajorNetwork(s) == null)) {
          sb.writeln('! NetBuilder: review unsupported RIP network statement.');
        }
        sb.writeln('exit');
      case 'bgp':
        final asn = cfg.autonomousSystem ?? cfg.processId ?? 65001;
        sb.writeln('router bgp $asn');
        sb.writeln(' bgp log-neighbor-changes');
        final neighborLines = <String>{};
        if (cfg.neighbors.isNotEmpty) {
          for (final entry in cfg.neighbors) {
            if (entry.contains(' ')) {
              neighborLines.add(' $entry');
            } else if (entry.contains('.')) {
              neighborLines.add(' neighbor $entry remote-as $asn');
            } else {
              for (final l in intent.links) {
                final peer = l.a == device.name
                    ? l.b
                    : (l.b == device.name ? l.a : null);
                if (peer == null || peer != entry) continue;
                final peerIp = _linkLocalIp(intent, l, peer);
                if (peerIp != null) {
                  neighborLines.add(' neighbor $peerIp remote-as $asn');
                }
              }
            }
          }
        } else {
          for (final l in intent.links) {
            final peer = l.a == device.name
                ? l.b
                : (l.b == device.name ? l.a : null);
            if (peer == null ||
                !intent.nodes.any(
                  (x) => x.name == peer && x.type == 'router',
                )) {
              continue;
            }
            final peerIp = _linkLocalIp(intent, l, peer);
            if (peerIp != null) {
              neighborLines.add(' neighbor $peerIp remote-as $asn');
            }
          }
        }
        final nets = cfg.networks.isNotEmpty
            ? cfg.networks
            : [
                for (final a in addrs)
                  if (!_onTransitLink(intent, device.name, a.iface))
                    '${_netBase(a.ipCidr)} mask ${_mask(_prefix(a.ipCidr))}',
              ];
        for (final p in neighborLines) {
          sb.writeln(p);
        }
        for (final net in nets) {
          sb.writeln(' network $net');
        }
        sb.writeln('exit');
      default:
        break;
    }
    for (final r in cfg.ipv6StaticRoutes) {
      final ad = r.administrativeDistance;
      sb.writeln(
        'ipv6 route ${r.prefix}/${r.prefixLength} ${r.nextHop}${ad == null ? '' : ' $ad'}',
      );
    }
    // Explicit static routes ride alongside any dynamic protocol, and
    // are the whole routing story for a static typed instance. The
    // automatic per-LAN static routes are suppressed for typed devices
    // (see _renderStaticRoutes).
    staticRoutes();
  }

  /// Typed ACL definitions and NAT rules for one device. A dynamic or
  /// PAT rule binds through a list reference: the rule's `inside` when
  /// it names a number or one of this device's typed ACLs, else the
  /// device's first typed ACL; with no list to bind through, only the
  /// pool definition (dynamic) renders and PAT is left to the legacy
  /// edge NAT — a typed PAT rule suppresses that renderer for the
  /// device so the interface is never overloaded twice.
  static void _renderTypedAccessListsAndNat(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    for (final acl in intent.accessLists) {
      if (acl.device != device.name) continue;
      sb.writeln(
        'ip access-list ${acl.extended ? 'extended' : 'standard'} ${acl.name}',
      );
      for (final rule in acl.rules) {
        final eq = rule.eqPort == null ? '' : ' eq ${rule.eqPort}';
        sb.writeln(
          ' ${rule.action} ${rule.protocol ?? 'ip'} '
          '${rule.source} ${rule.destination}$eq',
        );
      }
      sb.writeln('exit');
    }
    String? natListFor(NatRuleConfig nat) {
      if (RegExp(r'^\d+$').hasMatch(nat.inside.trim())) {
        return nat.inside.trim();
      }
      final named = intent.accessLists.where(
        (a) => a.device == device.name && a.name == nat.inside.trim(),
      );
      if (named.isNotEmpty) return named.first.name;
      final any = intent.accessLists.where((a) => a.device == device.name);
      return any.isEmpty ? null : any.first.name;
    }

    for (final nat in intent.natRules) {
      if (nat.device != device.name) continue;
      if (nat.kind == 'static') {
        sb.writeln('ip nat inside source static ${nat.inside} ${nat.outside}');
      } else if (nat.kind == 'dynamic' && nat.poolName != null) {
        final tokens = (nat.poolNetwork ?? '').trim().split(RegExp(r'\s+'));
        final start = tokens.isEmpty ? '' : tokens.first;
        final end = tokens.length >= 2 ? tokens[1] : start;
        if (start.isNotEmpty) {
          sb.writeln(
            'ip nat pool ${nat.poolName} $start $end '
            'netmask ${_mask(nat.poolPrefixLength ?? 24)}',
          );
          final listRef = natListFor(nat);
          if (listRef != null) {
            sb.writeln(
              'ip nat inside source list $listRef pool ${nat.poolName}',
            );
          }
        }
      } else if (nat.kind == 'pat' && nat.overloadInterface != null) {
        final listRef = natListFor(nat);
        if (listRef != null) {
          sb.writeln(
            'ip nat inside source list $listRef interface '
            '${nat.overloadInterface} overload',
          );
        }
      }
    }
  }

  /// Static routing between the routers of a multi-router plan.
  ///
  /// A two-site plan with no routing protocol gets each router an address on
  /// its own LAN and on the transit link and nothing else, so the PCs are
  /// addressed correctly and still cannot reach the far site.  One route per
  /// remote LAN, via the transit address of the router that owns it, is what
  /// makes "2 routers 2 switches ... and 4 pcs" a network rather than two
  /// islands.  When a routing protocol was asked for, the protocol block
  /// already covers this and nothing is written here.
  static void _renderStaticRoutes(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    // A typed routing instance states this router's routes explicitly;
    // the automatic per-LAN routes would double them.
    if (intent.routingInstanceFor(device.name) != null) return;
    if (intent.routing != 'static' && intent.routing != 'none') return;
    // The IPSec block below writes the route to the remote VPN LAN itself.
    if (intent.security.requested && intent.security.ipsecVpn) return;

    bool isRouter(String name) =>
        intent.nodes.any((n) => n.name == name && n.type == 'router');
    String? ipOn(String node, String iface) {
      for (final a in intent.addressing) {
        if (a.node != node) continue;
        if (_normIface(a.iface) != _normIface(iface)) continue;
        final ip = a.ipCidr.split('/').first;
        if (ip != '0.0.0.0') return ip;
      }
      return null;
    }

    // Directly reachable routers and the address on the far end of the wire.
    final nextHop = <String, String>{};
    for (final l in intent.links) {
      if (!isRouter(l.a) || !isRouter(l.b)) continue;
      final peer = l.a == device.name ? l.b : (l.b == device.name ? l.a : null);
      if (peer == null) continue;
      final hop = ipOn(peer, l.a == device.name ? l.bIf : l.aIf);
      if (hop != null) nextHop[peer] = hop;
    }
    if (nextHop.isEmpty) return;

    // Routers further along the transit chain are reached through the same
    // first hop: R1 : R2 : R3 means R1 reaches R3's LAN via R2's near address.
    final reachable = <String, String>{...nextHop};
    final queue = [...nextHop.keys];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final l in intent.links) {
        if (!isRouter(l.a) || !isRouter(l.b)) continue;
        final other = l.a == current ? l.b : (l.b == current ? l.a : null);
        if (other == null || other == device.name) continue;
        if (reachable.containsKey(other)) continue;
        // The hop for a router further down the chain is the hop that
        // reaches [current] - [current] itself may be two routers away, so
        // it has no entry in [nextHop]. Reading nextHop here crashed the
        // build for any plan whose routers chain deeper than one hop.
        reachable[other] = reachable[current]!;
        queue.add(other);
      }
    }

    // A router's LAN subnets are its addresses that are not on a transit
    // (router-to-router) link; its transit address is the next hop, not a
    // destination.
    bool onTransitLink(String node, String iface) => intent.links.any((l) {
      if (!isRouter(l.a) || !isRouter(l.b)) return false;
      final spec = l.a == node ? l.aIf : (l.b == node ? l.bIf : null);
      return spec != null && _normIface(spec) == _normIface(iface);
    });

    final emitted = <String>{};
    final routes = <String>[];
    for (final remote in reachable.keys) {
      for (final a in intent.addressing) {
        if (a.node != remote) continue;
        if (onTransitLink(remote, a.iface)) continue;
        final parts = a.ipCidr.split('/');
        final prefix = int.tryParse(parts.length > 1 ? parts[1] : '24') ?? 24;
        final network = _netBase(a.ipCidr);
        final mask = _mask(prefix);
        if (!emitted.add('$network/$mask')) continue;
        routes.add(' $network $mask ${reachable[remote]}');
      }
    }
    if (routes.isEmpty) return;
    sb.writeln('! Static routing: one route per remote LAN');
    for (final r in routes) {
      sb.writeln('ip route$r');
    }
  }

  /// The router's address on the far end of one link, or null when the
  /// link or address is not usable.
  static String? _linkLocalIp(NetworkIntent intent, NetLink l, String peer) {
    final iface = l.a == peer ? l.aIf : (l.b == peer ? l.bIf : null);
    if (iface == null) return null;
    for (final a in intent.addressing) {
      if (a.node == peer && _normIface(a.iface) == _normIface(iface)) {
        final ip = a.ipCidr.split('/').first;
        return ip == '0.0.0.0' ? null : ip;
      }
    }
    return null;
  }

  /// VLAN access/trunk wiring for every switch of a multi-VLAN plan.
  ///
  /// The uplink to the router (or between switches) becomes a trunk carrying
  /// every requested VLAN; the ports where PCs sit become access ports in
  /// the VLAN the addressing implies (the plan numbers PCs' hosts from .10
  /// upward in the LAN subnet - a second VLAN shows up as its own subnet).
  static void _renderSwitchVlanPorts(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    final typedHere = intent.interfaces.where((c) => c.device == device.name);
    if (intent.vlans.isEmpty && typedHere.isEmpty) return;
    final vlans = _vlansForSwitch(intent, device);
    // A typed-only switch (no plan VLANs) reaches here for its stated
    // ports; the inferred trunk lines below simply never fire.
    final nativeVlan = vlans.contains(99)
        ? 99
        : vlans.isEmpty
        ? 1
        : vlans.first;
    bool typedStated(InterfaceConfig c) =>
        c.mode != null ||
        c.accessVlan != null ||
        c.nativeVlan != null ||
        c.trunkAllowedVlans.isNotEmpty ||
        c.shutdown != null ||
        c.description != null ||
        c.aclIn != null ||
        c.aclOut != null;

    void renderTypedPort(InterfaceConfig typedPort, String ifaceLabel) {
      sb.writeln('interface $ifaceLabel');
      if (typedPort.description != null) {
        sb.writeln(' description ${typedPort.description}');
      }
      if (typedPort.mode != null) {
        sb.writeln(' switchport mode ${typedPort.mode}');
      }
      if (typedPort.accessVlan != null) {
        sb.writeln(' switchport access vlan ${typedPort.accessVlan}');
      }
      if (typedPort.nativeVlan != null) {
        sb.writeln(' switchport trunk native vlan ${typedPort.nativeVlan}');
      }
      if (typedPort.trunkAllowedVlans.isNotEmpty) {
        sb.writeln(
          ' switchport trunk allowed vlan '
          '${typedPort.trunkAllowedVlans.join(',')}',
        );
      }
      if (typedPort.aclIn != null) {
        sb.writeln(' ip access-group ${typedPort.aclIn} in');
      }
      if (typedPort.aclOut != null) {
        sb.writeln(' ip access-group ${typedPort.aclOut} out');
      }
      sb.writeln(typedPort.shutdown == true ? ' shutdown' : ' no shutdown');
      sb.writeln('exit');
    }

    // Every link this switch has, with the interface it uses.
    for (final l in intent.links) {
      final String? myIf;
      final other = l.a == device.name
          ? l.b
          : (l.b == device.name ? l.a : null);
      if (other == null) {
        myIf = null;
      } else {
        myIf = l.a == device.name ? l.aIf : l.bIf;
      }
      if (myIf == null) continue;
      // A typed interface config states this port outright; the inferred
      // access/trunk logic below only fills ports nobody stated.
      final typedPort = intent.interfaceConfigFor(device.name, myIf);
      if (typedPort != null && typedStated(typedPort)) {
        renderTypedPort(typedPort, myIf);
        continue;
      }
      final otherNode = intent.nodes.firstWhere(
        (n) => n.name == other,
        orElse: () => const NetNode(name: '', type: ''),
      );
      final toRouterOrSwitch =
          otherNode.type == 'router' || otherNode.type == 'switch';
      final inherited = vlans
          .where((v) => !intent.notes.contains('department-vlan:$v'))
          .toList();
      if (inherited.isEmpty) continue;
      final isMultiVlan = inherited.length > 1;
      if (toRouterOrSwitch && isMultiVlan) {
        // Trunk: carries every VLAN to the router-on-a-stick or the peer
        // switch, with VLAN 1 native so unused traffic keeps a home.
        sb.writeln('interface $myIf');
        sb.writeln(' switchport mode trunk');
        sb.writeln(' switchport trunk allowed vlan ${inherited.join(",")}');
        sb.writeln(' switchport trunk native vlan $nativeVlan');
        sb.writeln('exit');
      } else if (!toRouterOrSwitch) {
        // Access port for the end device hanging off this switch.
        sb.writeln('interface $myIf');
        sb.writeln(' switchport mode access');
        final accessVlan = _accessVlan(intent, otherNode, inherited, l);
        if (accessVlan != null) {
          sb.writeln(' switchport access vlan $accessVlan');
        }
        if (otherNode.type == 'phone' && vlans.contains(20)) {
          sb.writeln(' switchport voice vlan 20');
        }
        sb.writeln('exit');
      }
    }
    // Typed ports with no cable still render: the brief stated them, so
    // the shutdown/mode the user asked for must not silently vanish
    // just because nothing is plugged in yet.
    final linkedKeys = <String>{
      for (final l in intent.links) ...[
        if (l.a == device.name) NetworkIntent.ifaceKey(l.aIf),
        if (l.b == device.name) NetworkIntent.ifaceKey(l.bIf),
      ],
    };
    for (final config in typedHere) {
      if (!typedStated(config)) continue;
      if (linkedKeys.contains(NetworkIntent.ifaceKey(config.iface))) {
        continue;
      }
      renderTypedPort(config, config.iface);
    }
  }

  /// A site-tagged VLAN plan keeps the explicitly requested server VLAN at
  /// HQ only. Generic plans retain their original shared VLAN list.
  static List<int> _vlansForSwitch(NetworkIntent intent, NetNode device) {
    final scoped = <int>{
      for (final s in intent.notes)
        if (s.startsWith('department-vlan:')) ?int.tryParse(s.substring(16)),
    };
    final global = intent.vlans.where((v) => !scoped.contains(v)).toList();
    final requested = global.toSet();
    final local = <int>{
      for (final c in intent.interfaces.where(
        (i) => i.device == device.name,
      )) ...[?c.accessVlan, ...c.trunkAllowedVlans],
    }.intersection(scoped);
    if (scoped.isNotEmpty) {
      return [
        ..._vlansForSwitch(
          intent.copyWith(
            vlans: global,
            notes: intent.notes
                .where((s) => !s.startsWith('department-vlan:'))
                .toList(),
          ),
          device,
        ),
        ...local,
      ];
    }
    final hasSitePlan = [10, 20, 40, 99].every(requested.contains);
    if (!hasSitePlan) return intent.vlans;
    final name = device.name.toUpperCase();
    if (name.contains('HQ')) {
      return [10, 20, if (requested.contains(30)) 30, 40, 99];
    }
    if (name.contains('EAST') || name.contains('WEST')) {
      return [10, 20, 40, 99];
    }
    return intent.vlans;
  }

  /// Put the port in the VLAN implied by its addressed subnet and endpoint
  /// role. Phones have an access VLAN plus a separate voice VLAN.
  static int? _accessVlan(
    NetworkIntent intent,
    NetNode endpoint,
    List<int> siteVlans,
    NetLink link,
  ) {
    if (endpoint.type == 'phone') return siteVlans.contains(10) ? 10 : null;
    if (endpoint.type == 'wireless' || endpoint.type == 'ap') {
      return siteVlans.contains(40) ? 40 : null;
    }
    final address = intent.addressing
        .where((item) => item.node == endpoint.name)
        .firstOrNull;
    if (address != null) {
      final routerNames = {
        for (final node in intent.nodes)
          if (node.type == 'router') node.name,
      };
      final routedVlans = {
        for (final row in intent.addressing)
          if (routerNames.contains(row.node) &&
              row.iface.contains('.') &&
              NetworkTools.sameSubnet(row.ipCidr, address.ipCidr))
            int.tryParse(row.iface.split('.').last),
      };
      if (routedVlans.length == 1 && siteVlans.contains(routedVlans.single)) {
        return routedVlans.single;
      }
    }
    final octets = address?.ipCidr.split('/').first.split('.') ?? const [];
    final subnetVlan = octets.length == 4 ? int.tryParse(octets[2]) : null;
    if (subnetVlan != null && siteVlans.contains(subnetVlan)) {
      return subnetVlan;
    }
    final localPort = link.a == endpoint.name ? link.aIf : link.bIf;
    if (localPort.toLowerCase().contains('f')) {
      return siteVlans.contains(10) ? 10 : siteVlans.firstOrNull;
    }
    return siteVlans.firstOrNull;
  }

  /// A VLAN 99 SVI gets its default gateway from the router-on-a-stick .1
  /// address on the same subnet, including the second HQ switch behind the
  /// distribution switch.
  static void _renderSwitchManagement(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    final management = intent.addressing
        .where(
          (address) =>
              address.node == device.name &&
              address.iface.toLowerCase() == 'vlan99',
        )
        .firstOrNull;
    if (management == null) return;
    final host = management.ipCidr.split('/').first.split('.');
    if (host.length != 4) return;
    final gateway = intent.addressing.where((address) {
      if (address.node == device.name || !address.iface.contains('.')) {
        return false;
      }
      final peer = intent.nodes
          .where((node) => node.name == address.node)
          .firstOrNull;
      if (peer?.type != 'router' ||
          !address.iface.toLowerCase().endsWith('.99')) {
        return false;
      }
      return address.ipCidr.split('/').first.split('.').take(3).join('.') ==
          host.take(3).join('.');
    }).firstOrNull;
    if (gateway != null) {
      sb.writeln('ip default-gateway ${gateway.ipCidr.split('/').first}');
    }
  }

  /// Rapid PVST+ with this switch pinned as primary root for the requested
  /// VLANs (the deterministic tie-break: the first switch wins).
  static void _renderSpanningTree(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    if (!intent.security.spanningTree) return;
    final switches = intent.nodes.where((n) => n.type == 'switch').toList();
    if (switches.isEmpty || switches.first.name != device.name) return;
    sb.writeln('spanning-tree mode rapid-pvst');
    final treeVlans = _vlansForSwitch(intent, device);
    if (treeVlans.isEmpty) {
      sb.writeln('spanning-tree vlan 1 root primary');
    } else {
      for (final v in treeVlans) {
        sb.writeln('spanning-tree vlan $v root primary');
      }
    }
  }

  /// LACP/PAgP bundle between the first two switches: both sides name the
  /// same channel-group on the interfaces that face each other, so PT
  /// forms one Po1 instead of individual links.
  static void _renderEtherChannel(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    // Typed channel-groups state their members per device; render those
    // (with matching duplex — PT's 2960 template defaults Fa0/23 full
    // and Fa0/24 half, which flaps `%EC-5-CANNOT_BUNDLE2` until both
    // sides agree) and skip the legacy first-pair bundle for this device.
    final typedMembers = intent.interfaces
        .where((c) => c.device == device.name && c.channelGroup != null)
        .toList();
    if (typedMembers.isNotEmpty) {
      final firstSwitch = intent.nodes
          .where((n) => n.type == 'switch')
          .firstOrNull;
      final initiator = firstSwitch?.name == device.name;
      for (final member in typedMembers) {
        final protocol = (member.channelProtocol ?? 'lacp').toLowerCase();
        final mode = protocol == 'pagp'
            ? (initiator ? 'desirable' : 'auto')
            : (initiator ? 'active' : 'passive');
        sb.writeln('interface ${member.iface}');
        sb.writeln(' duplex full');
        sb.writeln(' channel-group ${member.channelGroup} mode $mode');
        sb.writeln('exit');
      }
      return;
    }
    if (!intent.security.etherChannel) return;
    final switches = intent.nodes.where((n) => n.type == 'switch').toList();
    if (switches.length < 2) return;
    // The bundle's endpoints are the first two switches. Both sides name
    // the same channel-group; LACP wants active/passive across the pair,
    // PAgP desirable/auto, so the neighbours actually form.
    final String peer;
    final bool initiator;
    if (device.name == switches.first.name) {
      peer = switches[1].name;
      initiator = true;
    } else if (device.name == switches[1].name) {
      peer = switches.first.name;
      initiator = false;
    } else {
      return; // a third switch is not part of this bundle
    }
    final isPagp = intent.security.etherChannelProtocol == 'pagp';
    final mode = isPagp
        ? (initiator ? 'desirable' : 'auto')
        : (initiator ? 'active' : 'passive');
    for (final l in intent.links) {
      final isPeerLink =
          (l.a == device.name && l.b == peer) ||
          (l.a == peer && l.b == device.name);
      if (!isPeerLink) continue;
      final myIf = l.a == device.name ? l.aIf : l.bIf;
      sb.writeln('interface $myIf');
      // Matching duplex on every member: PT's template defaults differ
      // per port (Fa0/23 full vs Fa0/24 half), which suspends the bundle
      // with %EC-5-CANNOT_BUNDLE2 flapping before it forms.
      sb.writeln(' duplex full');
      sb.writeln(' channel-group 1 mode $mode');
      sb.writeln('exit');
    }
  }

  /// Router-on-a-stick: one dot1Q sub-interface per VLAN.
  ///
  /// The plan's addressing rows are the single source of truth - the parser
  /// already wrote `<uplink>.<vlan>` rows (node = this router, iface =
  /// `g0/0.10`), so this block only renders them into IOS, and the PCs'
  /// gateways (endpointIpConfig) point at exactly these addresses.
  static bool _isDot1qAddress(NetworkIntent intent, InterfaceAddr address) {
    final parts = address.iface.split('.');
    return parts.length == 2 && intent.vlans.contains(int.tryParse(parts.last));
  }

  static void _renderInterVlan(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    if (intent.vlans.isEmpty) return;
    final nativeVlan = intent.vlans.contains(99) ? 99 : intent.vlans.first;
    final trunks = <String>{};
    for (final a in intent.addressing.where(
      (a) => a.node == device.name && _isDot1qAddress(intent, a),
    )) {
      final dot = a.iface.indexOf('.');
      final physical = a.iface.substring(0, dot);
      trunks.add(physical);
      final vlan = int.parse(a.iface.substring(dot + 1));
      final parentConfig = intent.interfaceConfigFor(device.name, physical);
      final subConfig = intent.interfaceConfigFor(device.name, a.iface);
      // An explicit trunk carries its explicit native choice (including none).
      // Older intents lack that typed trunk and retain their legacy default.
      final selectedNative = parentConfig?.mode == 'trunk'
          ? parentConfig?.nativeVlan
          : nativeVlan;
      sb.writeln('interface ${a.iface}');
      sb.writeln(
        ' encapsulation dot1Q $vlan${vlan == selectedNative ? ' native' : ''}',
      );
      final ip = a.ipCidr.split('/').first;
      final prefix = int.tryParse(a.ipCidr.split('/').last) ?? 24;
      if (ip != '0.0.0.0') {
        sb.writeln(' ip address $ip ${_mask(prefix)}');
      }
      if (subConfig?.aclIn != null) {
        sb.writeln(' ip access-group ${subConfig!.aclIn} in');
      }
      if (subConfig?.aclOut != null) {
        sb.writeln(' ip access-group ${subConfig!.aclOut} out');
      }
      sb.writeln(subConfig?.shutdown == true ? ' shutdown' : ' no shutdown');
      sb.writeln('exit');
    }
    for (final trunk in trunks) {
      sb.writeln('interface $trunk');
      sb.writeln(' no shutdown');
      sb.writeln('exit');
    }
  }

  /// HSRP on the router's LAN interfaces: the first router is active
  /// (.254 virtual IP unless the plan pinned one), the second standby.
  static void _renderHsrp(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    if (!intent.security.hsrp) return;
    final routers = intent.nodes.where((n) => n.type == 'router').toList();
    final priority = routers.isEmpty || routers.first.name == device.name
        ? '  priority 110'
        : '  priority 100';
    final preempt = routers.isEmpty || routers.first.name == device.name
        ? '  preempt'
        : null;
    for (final a in intent.addressing.where((a) => a.node == device.name)) {
      if (_onTransitLink(intent, device.name, a.iface)) continue;
      final octets = a.ipCidr.split('/').first.split('.');
      if (octets.length != 4) continue;
      final vip =
          intent.security.hsrpVirtualIp ??
          '${octets[0]}.${octets[1]}.${octets[2]}.254';
      sb.writeln('interface ${a.iface}');
      sb.writeln(' standby 1 ip $vip');
      sb.writeln(priority);
      if (preempt != null) sb.writeln(preempt);
      sb.writeln('exit');
    }
  }

  static void _renderSecurity(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    final s = intent.security;
    final dhcpServerRequested = intent.nodes.any(
      (n) => n.type == 'server' && n.services.contains('dhcp'),
    );
    if (!s.requested && !dhcpServerRequested) return;

    if (device.type == 'switch') {
      if (s.portSecurity) {
        sb.writeln(
          '! Port security: one MAC per user port, shutdown on violation',
        );
        sb.writeln('interface range f0/2 - 24');
        sb.writeln(' switchport mode access');
        sb.writeln(' switchport port-security');
        sb.writeln(' switchport port-security maximum 1');
        sb.writeln(' switchport port-security violation shutdown');
        if (s.dhcpSnooping) {
          sb.writeln(' ip dhcp snooping limit rate 10');
        }
        sb.writeln('exit');
      }
      if (s.dhcpSnooping) {
        sb.writeln('! DHCP snooping; the router uplink is trusted');
        sb.writeln('ip dhcp snooping');
        sb.writeln('ip dhcp snooping vlan 1');
        sb.writeln('interface ${s.dhcpTrustedInterface ?? 'f0/1'}');
        sb.writeln(' ip dhcp snooping trust');
        sb.writeln('exit');
      }
      if (s.ssh) {
        // PT switches accept the same SSH block as the routers.
        sb.writeln('ip domain-name ${device.name.toLowerCase()}.lab.local');
        sb.writeln('crypto key generate rsa');
        sb.writeln(' 1024');
        final localUser = (s.aaaUsername ?? '').trim().isEmpty
            ? 'admin'
            : s.aaaUsername!.trim();
        sb.writeln('username $localUser secret 0 ${_localAccountSecret(s)}');
        sb.writeln('line vty 0 4');
        sb.writeln(' transport input ssh');
        sb.writeln(' login local');
        sb.writeln('exit');
      }
      return;
    }
    if (device.type != 'router') return;

    final localAddresses = intent.addressing
        .where(
          (a) => a.node == device.name && a.iface.toLowerCase().contains('g'),
        )
        .toList();
    final subinterfaces = localAddresses
        .where((a) => a.iface.contains('.'))
        .toList();
    final lan = subinterfaces.isNotEmpty
        ? subinterfaces
        : localAddresses
              .where((a) => !_onTransitLink(intent, device.name, a.iface))
              .toList();
    final dhcpIp = _findNodeIp(intent, 'DHCP1');
    final routerDhcp = device.serviceRules['dhcp'];
    final localDhcp = routerDhcp is Map && routerDhcp['mode'] == 'server';
    final localScopes = routerDhcp is Map ? routerDhcp['scopeNetworks'] : null;
    if ((!localDhcp || localScopes is List) &&
        dhcpIp != null &&
        lan.isNotEmpty) {
      final serverAddress = intent.addressing
          .where(
            (a) => a.node == 'DHCP1' && a.ipCidr.split('/').first == dhcpIp,
          )
          .firstOrNull;
      final serverRules = intent.nodes
          .where((n) => n.name == 'DHCP1')
          .firstOrNull
          ?.serviceRules['dhcp'];
      final remoteOnly =
          serverRules is Map && serverRules['relayScope'] == 'remote-only';
      for (final a in lan) {
        if (localScopes is List &&
            localScopes.contains(NetworkTools.subnet(a.ipCidr)?.network)) {
          continue;
        }
        final explicitHelpers = device.serviceRules['iosHelpers'];
        if (explicitHelpers is Map &&
            explicitHelpers.containsKey(ptPortName(a.iface))) {
          continue;
        }
        final physical = a.iface.split('.').first;
        final typedTrunk =
            intent.interfaceConfigFor(device.name, physical)?.mode == 'trunk';
        if ((typedTrunk || remoteOnly) &&
            serverAddress != null &&
            NetworkTools.sameSubnet(a.ipCidr, serverAddress.ipCidr)) {
          continue;
        }
        sb.writeln('interface ${a.iface}');
        sb.writeln(' ip helper-address $dhcpIp');
        sb.writeln('exit');
      }
    }

    if (s.aaa && device.name == (s.aaaRouter ?? device.name)) {
      final aaaIp = _findNodeIp(intent, s.aaaServer ?? '');
      if (aaaIp != null) {
        final isRadius = s.aaaProtocol.trim().toLowerCase().startsWith(
          'radius',
        );
        // The legacy one-line server syntax is what PT's ISR images accept;
        // the newer `aaa server` named form is often rejected.  The key MUST
        // match the server-side AAA client entry, and PacketTracerAdapter
        // defaults that key to 'cisco' when the user supplied none - so the
        // router side defaults to the same value rather than omitting the
        // key (a keyless router cannot authenticate against a keyed server).
        final key = (s.aaaPassword != null && s.aaaPassword!.isNotEmpty)
            ? s.aaaPassword!
            : 'cisco';
        sb.writeln('aaa new-model');
        // The account the brief supplied, as a LOCAL account on the same
        // device. The AAA lines below end in "local", so this is the
        // credential that actually authenticates a login when the server is
        // unreachable - and it is written with the ACCOUNT password, the one
        // the server holds, not with the shared key.
        final accountUser = (s.aaaUsername ?? '').trim();
        if (accountUser.isNotEmpty) {
          sb.writeln(
            'username $accountUser secret 0 ${_localAccountSecret(s)}',
          );
        }
        if (isRadius) {
          sb.writeln('radius-server host $aaaIp key $key');
          sb.writeln('aaa authentication login default group radius local');
          sb.writeln('aaa authorization exec default group radius local');
        } else {
          sb.writeln('tacacs-server host $aaaIp');
          sb.writeln('tacacs-server key $key');
          sb.writeln('aaa authentication login default group tacacs+ local');
          sb.writeln('aaa authorization exec default group tacacs+ local');
        }
      }
      if (s.telnet) {
        sb.writeln('line vty 0 4');
        sb.writeln(' login authentication default');
        sb.writeln(' transport input telnet');
        sb.writeln('exit');
      }
      if (s.managerIp != null) {
        sb.writeln('time-range OFFICE_HOURS');
        sb.writeln(' periodic weekdays ${_hours(s.officeHours)}');
        sb.writeln('exit');
        sb.writeln('ip access-list standard VTY_MANAGER_ONLY');
        sb.writeln(' permit host ${s.managerIp} time-range OFFICE_HOURS');
        sb.writeln(' deny any');
        sb.writeln('exit');
        sb.writeln('line vty 0 4');
        sb.writeln(' access-class VTY_MANAGER_ONLY in');
        sb.writeln('exit');
      }
    }
    if (s.ssh) {
      // SSH in Packet Tracer: hostname + domain generate the RSA key,
      // and the VTY lines accept SSH only. Deliberately OUTSIDE the AAA
      // guard: SSH without a TACACS+/RADIUS server is still a complete,
      // testable feature (login local).
      sb.writeln('ip domain-name ${device.name.toLowerCase()}.lab.local');
      sb.writeln('crypto key generate rsa');
      sb.writeln(' 1024');
      // The local account is the AAA ACCOUNT the brief supplied, with the
      // password that account holds on the server - not the shared key,
      // which is a different secret for a different purpose.
      final localUser = (s.aaaUsername ?? '').trim().isEmpty
          ? 'admin'
          : s.aaaUsername!.trim();
      final localSecret = _localAccountSecret(s);
      sb.writeln('username $localUser secret 0 $localSecret');
      sb.writeln('line vty 0 4');
      sb.writeln(' transport input ssh');
      sb.writeln(' login local');
      sb.writeln('exit');
    }
    if (s.enableSecret != null) {
      sb.writeln('enable secret 0 ${s.enableSecret}');
    }

    if (s.extendedAcl && s.protectedServerIp != null) {
      if (device.name == 'BR_Router' && s.branchNetwork != null) {
        // The security-lab profile names the ACL and interface explicitly.
        final branch = _networkAndWildcard(s.branchNetwork!);
        sb.writeln('ip access-list extended BRANCH_TO_HQ');
        if (s.allowedWebServerIp != null) {
          sb.writeln(
            ' permit tcp ${branch.$1} ${branch.$2} host ${s.allowedWebServerIp} eq 80',
          );
        }
        sb.writeln(
          ' deny ip ${branch.$1} ${branch.$2} host ${s.protectedServerIp}',
        );
        sb.writeln(' permit ip any any');
        sb.writeln('exit');
        sb.writeln('interface s0/0/0');
        sb.writeln(' ip access-group BRANCH_TO_HQ out');
        sb.writeln('exit');
      } else {
        // Generic plans: guard the protected server on every router that
        // has a WAN (router-to-router) interface.  Each remote LAN is the
        // source, web access is kept when an allowed web server is named.
        final wanIfaces = intent.addressing
            .where((a) => a.node == device.name)
            .where((a) => _onTransitLink(intent, device.name, a.iface))
            .toList();
        final remoteLans = <(String, String)>[];
        for (final a in intent.addressing) {
          final owner = intent.nodes.firstWhere(
            (n) => n.name == a.node,
            orElse: () => const NetNode(name: '', type: ''),
          );
          if (owner.type != 'router' || owner.name == device.name) continue;
          if (_onTransitLink(intent, a.node, a.iface)) continue;
          final entry = _networkAndWildcard(a.ipCidr);
          if (!remoteLans.contains(entry)) remoteLans.add(entry);
        }
        if (wanIfaces.isNotEmpty && remoteLans.isNotEmpty) {
          sb.writeln('ip access-list extended PROTECTED_SERVER');
          for (final (net, wild) in remoteLans) {
            if (s.allowedWebServerIp != null) {
              sb.writeln(
                ' permit tcp $net $wild host ${s.allowedWebServerIp} eq 80',
              );
            }
            sb.writeln(' deny ip $net $wild host ${s.protectedServerIp}');
          }
          sb.writeln(' permit ip any any');
          sb.writeln('exit');
          for (final a in wanIfaces) {
            sb.writeln('interface ${a.iface}');
            sb.writeln(' ip access-group PROTECTED_SERVER out');
            sb.writeln('exit');
          }
        }
      }
    }

    if (s.ipsecVpn &&
        s.vpnPeerA != null &&
        s.vpnPeerB != null &&
        s.vpnLocalNetwork != null &&
        s.vpnRemoteNetwork != null) {
      final localSubnet = NetworkTools.subnet(s.vpnLocalNetwork!);
      final remoteSubnet = NetworkTools.subnet(s.vpnRemoteNetwork!);
      if (localSubnet == null || remoteSubnet == null) {
        sb.writeln('! Site-to-site configuration omitted: invalid IPv4 CIDR.');
        return;
      }
      final local = (localSubnet.network, _wildcard(localSubnet.prefix));
      final remote = (remoteSubnet.network, _wildcard(remoteSubnet.prefix));
      // WHICH end of the tunnel this device is, read from the plan instead of
      // from one hard-coded name. `device.name == 'HQ_Router'` was the only
      // test, so in every other plan ("2 routers, 2 switches and 8 pcs each,
      // site-to-site ipsec vpn") BOTH routers took the A side: each one then
      // protected the same local subnet and pointed its crypto map at the
      // same peer, and the tunnel could never come up between them.
      final localEnd = _ownsNetwork(intent, device.name, s.vpnLocalNetwork!);
      final peer = localEnd ? s.vpnPeerB : s.vpnPeerA;
      final sideLocal = localEnd ? local : remote;
      final sideRemote = localEnd ? remote : local;
      final remoteMask = (localEnd ? remoteSubnet : localSubnet).mask;
      // Packet Tracer ships the IPsec feature set, but an ISR image only
      // accepts the crypto commands once the Security Technology package is
      // licensed.  These are `!` comments, so the live executor never types
      // them; they are the note that makes the block usable by hand, and they
      // travel inside the generated .pkt's running config.
      sb.writeln('! Site-to-site IPSec');
      sb.writeln(
        '! Packet Tracer needs the Security Technology package for the',
      );
      sb.writeln('! crypto commands below. Enable it once, then reload:');
      sb.writeln('!   license boot module c2900 technology-package securityk9');
      sb.writeln('crypto isakmp policy 10');
      sb.writeln(' encr ${s.vpnEncryption ?? 'aes'}');
      sb.writeln(' hash ${s.vpnHash ?? 'sha'}');
      sb.writeln(' authentication pre-share');
      sb.writeln(' group 5');
      sb.writeln('exit');
      if (s.vpnPreSharedKey != null && s.vpnPreSharedKey!.isNotEmpty) {
        sb.writeln('crypto isakmp key ${s.vpnPreSharedKey} address $peer');
      } else {
        sb.writeln(
          '! IPSec pre-shared key not supplied; tunnel is intentionally incomplete',
        );
      }
      sb.writeln(
        'crypto ipsec transform-set SITE_VPN_SET esp-aes esp-sha-hmac',
      );
      sb.writeln('exit');
      sb.writeln('ip access-list extended SITE_VPN_TRAFFIC');
      sb.writeln(
        ' permit ip ${sideLocal.$1} ${sideLocal.$2} ${sideRemote.$1} ${sideRemote.$2}',
      );
      sb.writeln('exit');
      if (s.vpnPreSharedKey != null && s.vpnPreSharedKey!.isNotEmpty) {
        // The crypto map rides on the device's OWN WAN port, not on a
        // hard-coded s0/0/0: a plan whose WAN is GigabitEthernet (the
        // generic two-site shape) applied the map to an interface it does
        // not have, and the tunnel was never mapped at all.
        final wanIface = intent.addressing
            .where((a) => a.node == device.name)
            .where((a) => _onTransitLink(intent, device.name, a.iface))
            .map((a) => a.iface)
            .firstOrNull;
        sb.writeln('crypto map SITE_VPN 10 ipsec-isakmp');
        sb.writeln(' set peer $peer');
        sb.writeln(' set transform-set SITE_VPN_SET');
        sb.writeln(' match address SITE_VPN_TRAFFIC');
        sb.writeln('exit');
        sb.writeln('interface ${wanIface ?? 's0/0/0'}');
        sb.writeln(' crypto map SITE_VPN');
        sb.writeln('exit');
      }
      sb.writeln('ip route ${sideRemote.$1} $remoteMask $peer');
    }
  }

  /// True when [node] has an addressed interface inside [cidr] - how each end
  /// of a tunnel recognises which side of it, and therefore which peer and
  /// which protected subnet are its own.
  static bool _ownsNetwork(NetworkIntent intent, String node, String cidr) {
    final wanted = _netBase(cidr);
    for (final a in intent.addressing) {
      if (a.node != node) continue;
      if (_netBase(a.ipCidr) == wanted) return true;
    }
    return false;
  }

  /// The firewall on this device's WAN edge and its address, or null.
  ///
  /// Returns (firewallName, firewallIP): the address the router must reach
  /// to send traffic through the ASA.
  static (String, String)? _firewallTransit(
    NetworkIntent intent,
    String router,
  ) {
    for (final l in intent.links) {
      final other = l.a == router ? l.b : (l.b == router ? l.a : null);
      if (other == null) continue;
      final isFw = intent.nodes.any(
        (n) => n.name == other && n.type == 'firewall',
      );
      if (!isFw) continue;
      for (final a in intent.addressing) {
        if (a.node == other && a.ipCidr.split('/').first != '0.0.0.0') {
          return (other, a.ipCidr.split('/').first);
        }
      }
    }
    return null;
  }

  /// True when this node+interface sits on a router-to-router link.
  static bool _onTransitLink(NetworkIntent intent, String node, String iface) {
    for (final l in intent.links) {
      final aIsRouter = intent.nodes.any(
        (n) => n.name == l.a && n.type == 'router',
      );
      final bIsRouter = intent.nodes.any(
        (n) => n.name == l.b && n.type == 'router',
      );
      if (!aIsRouter || !bIsRouter) continue;
      final spec = l.a == node ? l.aIf : (l.b == node ? l.bIf : null);
      if (spec != null && _normIface(spec) == _normIface(iface)) return true;
    }
    return false;
  }

  /// ASA running-config for every firewall node (PT's ISA-3000 image).
  ///
  /// ASA syntax is NOT IOS - that is why firewalls are outside `cliTypes` -
  /// but the generated .pkt stores this text in the device the same way the
  /// IOS configs are stored, so the firewall is genuinely configured in the
  /// file the user opens.  Inside faces the neighbour router (the transit
  /// subnet the parser addressed), outside faces the cloud/upstream when one
  /// was linked.
  static Map<String, String> firewallConfigs(NetworkIntent intent) {
    final out = <String, String>{};
    for (final fw in intent.nodes.where((n) => n.type == 'firewall')) {
      final sb = StringBuffer();
      sb.writeln('hostname ${fw.name}');
      sb.writeln('!');
      String? insideIp;
      String? insideMask;
      String? insideIface;
      String? routerName;
      var outsideWritten = false;
      for (final l in intent.links) {
        if (l.a != fw.name && l.b != fw.name) continue;
        final other = l.a == fw.name ? l.b : l.a;
        final otherIsRouter = intent.nodes.any(
          (n) => n.name == other && n.type == 'router',
        );
        final fwIf = l.a == fw.name ? l.aIf : l.bIf;
        final addr = intent.addressing.firstWhere(
          (a) => a.node == fw.name && _normIface(a.iface) == _normIface(fwIf),
          orElse: () =>
              const InterfaceAddr(node: '', iface: '', ipCidr: '0.0.0.0/24'),
        );
        if (otherIsRouter && addr.ipCidr != '0.0.0.0/24') {
          insideIface = _fullAsaIface(fwIf);
          insideIp = addr.ipCidr.split('/').first;
          insideMask = _mask(_prefix(addr.ipCidr));
          routerName = other;
        } else if (!otherIsRouter && !outsideWritten) {
          // Everything that is not the inside router is the untrusted side
          // (a cloud/modem upstream, or another firewall leg).
          outsideWritten = true;
          sb.writeln('interface ${_fullAsaIface(fwIf)}');
          sb.writeln(' nameif outside');
          sb.writeln(' security-level 0');
          sb.writeln(' ip address 172.16.2.1 255.255.255.252');
          sb.writeln(' no shutdown');
          sb.writeln('exit');
          sb.writeln('route outside 0.0.0.0 0.0.0.0 172.16.2.2 1');
        }
      }
      if (insideIface != null) {
        sb.writeln('interface $insideIface');
        sb.writeln(' nameif inside');
        sb.writeln(' security-level 100');
        sb.writeln(' ip address $insideIp $insideMask');
        sb.writeln(' no shutdown');
        sb.writeln('exit');
        // Every LAN the neighbour router serves is reached through it.
        for (final a in intent.addressing) {
          final owner = intent.nodes.firstWhere(
            (n) => n.name == a.node,
            orElse: () => const NetNode(name: '', type: ''),
          );
          if (owner.name != routerName) continue;
          if (_onTransitLink(intent, a.node, a.iface)) continue;
          final net = _netBase(a.ipCidr);
          final mask = _mask(_prefix(a.ipCidr));
          sb.writeln(
            'route inside $net $mask ${_routerSideOf(intent, fw.name)}',
          );
        }
      }
      // Named access policy from the plan's security intent, mirroring the
      // router-side PROTECTED_SERVER ACL but in ASA syntax: inside users may
      // reach the web server, everything else to the protected host drops.
      final s = intent.security;
      if (s.extendedAcl && s.protectedServerIp != null) {
        sb.writeln(
          'access-list INSIDE_POLICY extended permit tcp any host ${s.allowedWebServerIp ?? s.protectedServerIp} eq www',
        );
        if (s.allowedWebServerIp != null &&
            s.allowedWebServerIp != s.protectedServerIp) {
          sb.writeln(
            'access-list INSIDE_POLICY extended deny ip any host ${s.protectedServerIp}',
          );
        }
        sb.writeln('access-list INSIDE_POLICY extended permit ip any any');
        sb.writeln('access-group INSIDE_POLICY in interface inside');
      }
      if (s.managerIp != null) {
        sb.writeln(
          'access-list MGMT_ONLY extended permit ip host ${s.managerIp} any',
        );
        sb.writeln('access-list MGMT_ONLY extended deny ip any any');
        sb.writeln('access-group MGMT_ONLY in interface outside');
      }

      // NAT: hide the inside LANs behind the ASA's outside address when an
      // upstream exists and the plan asked for extended policy (proxy for
      // "this edge does address translation").
      if (outsideWritten && s.extendedAcl) {
        final nets = <String>{};
        for (final a in intent.addressing) {
          final owner = intent.nodes.firstWhere(
            (n) => n.name == a.node,
            orElse: () => const NetNode(name: '', type: ''),
          );
          if (owner.type != 'router') continue;
          if (_onTransitLink(intent, a.node, a.iface)) continue;
          nets.add(_netBase(a.ipCidr));
        }
        if (nets.isNotEmpty) {
          sb.writeln('object network INSIDE_LANS');
          for (final net in nets) {
            sb.writeln(' subnet $net ${_mask(_prefix('$net/24'))}');
          }
          sb.writeln(' nat (inside,outside) dynamic interface');
          sb.writeln('exit');
        }
      }

      // Inspections so return traffic (DNS, ICMP) passes the ASA statefully.
      sb.writeln('class-map inspection_default');
      sb.writeln(' match default-inspection-traffic');
      sb.writeln('exit');
      sb.writeln('policy-map global_policy');
      sb.writeln(' class inspection_default');
      sb.writeln('  inspect dns preset_dns_map');
      sb.writeln('  inspect icmp');
      sb.writeln('exit');
      sb.writeln('service-policy global_policy global');
      sb.writeln('end');
      sb.writeln('write memory');
      out[fw.name] = sb.toString();
    }
    return out;
  }

  /// Cisco Unified CME config for the voice gateway router.  Phones are
  /// type 'phone' (7960); each gets an ephone-dn (line) with a directory
  /// number and an ephone bound to its MAC-pattern slot.  PT's 7960
  /// registers against `ip source-address` when its TFTP points here.
  static Map<String, String> voiceConfig(NetworkIntent intent) {
    final phones = intent.nodes.where((n) => n.type == 'phone').toList();
    if (phones.isEmpty) return {};

    // The gateway is the router with the CME-carrying server on its LAN (or
    // simply the first router when the plan did not name one).
    String? gateway;
    for (final n in intent.nodes) {
      if (n.type != 'server' || !n.services.contains('cme')) continue;
      // A server on the same LAN segment as a router: its gateway is the
      // router's LAN address (see endpointIpConfig's gw walk).
      for (final l in intent.links) {
        if (l.a != n.name && l.b != n.name) continue;
        final mid = l.a == n.name ? l.b : l.a;
        for (final l2 in intent.links) {
          if (l2.a != mid && l2.b != mid) continue;
          final other = l2.a == mid ? l2.b : l2.a;
          final isRouter = intent.nodes.any(
            (x) => x.name == other && x.type == 'router',
          );
          if (isRouter) {
            gateway = other;
            break;
          }
        }
        if (gateway != null) break;
      }
      if (gateway != null) break;
    }
    gateway ??= intent.nodes
        .firstWhere(
          (n) => n.type == 'router',
          orElse: () => const NetNode(name: '', type: ''),
        )
        .name;
    if (gateway.isEmpty) return {};

    // Phones hang off a switch that hangs off the gateway; find the switch
    // so the voice VLAN can be attached to the right router interface.
    final gwName = gateway;
    final gwIface = intent.addressing
        .where((a) => a.node == gwName)
        .where((a) => !_onTransitLink(intent, gwName, a.iface))
        .map((a) => a.iface)
        .toList();

    final sb = StringBuffer();
    sb.writeln(
      '! Cisco Unified CME: telephony service for ${phones.length} phone(s)',
    );
    sb.writeln('telephony-service');
    sb.writeln(' max-ephones ${phones.length}');
    sb.writeln(' max-dn ${phones.length}');
    final srcIp = intent.addressing
        .where((a) => a.node == gwName)
        .map((a) => a.ipCidr.split('/').first)
        .where((ip) => ip != '0.0.0.0')
        .toList();
    sb.writeln(
      ' ip source-address ${srcIp.isNotEmpty ? srcIp.first : '10.0.0.1'} port 2000',
    );
    sb.writeln(' auto assign 1 to ${phones.length}');
    sb.writeln('exit');
    for (var i = 0; i < phones.length; i++) {
      final dn = 2001 + i;
      sb.writeln('ephone-dn $i');
      sb.writeln(' number $dn');
      sb.writeln('exit');
      sb.writeln('ephone ${i + 1}');
      sb.writeln(' mac-address ${_macForSeed(intent, phones[i].name)}');
      sb.writeln(' button 1:${i + 1}');
      sb.writeln('exit');
    }
    if (gwIface.isNotEmpty) {
      sb.writeln('interface ${gwIface.first}');
      sb.writeln(' auto assign 1 to ${phones.length}');
      sb.writeln('exit');
    }
    return {gateway: sb.toString()};
  }

  /// The secret for a device's own local `username ... secret` line.
  ///
  /// The account password the brief gave for the AAA account is the right
  /// value here, because that is the password the account server holds and a
  /// local account that does not match it can never be used.  The shared key
  /// is a different secret (see [SecurityIntent.aaaPassword]) and is only
  /// reached as a fallback for a brief that supplied just a key.  With neither,
  /// the documented lab default stands rather than an invented value.
  static String _localAccountSecret(SecurityIntent s) {
    final account = s.aaaAccountPassword;
    if (account != null && account.isNotEmpty) return account;
    final key = s.aaaPassword;
    if (key != null && key.isNotEmpty) return key;
    return 'cisco';
  }

  /// Deterministic fake MAC for an ephone binding (PT accepts any
  /// well-formed one; the executor's placed phone re-registers anyway).
  static String _macForSeed(NetworkIntent intent, String name) {
    var h = 0x04F2A1; // arbitrary prefix
    for (final c in name.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFF;
    }
    final s = h.toRadixString(16).padLeft(6, '0').toUpperCase();
    return '${s.substring(0, 4)}.${s.substring(4)}.${s.substring(0, 2)}11';
  }

  /// Edge NAT (PAT) on a router that sits between the LAN and an upstream
  /// (cloud/modem/server link on the same subnet).  The edge interface is
  /// 'outside', every LAN interface 'inside' - the classic overload setup -
  /// so private LANs reach the internet through one public address.
  static void _renderEdgeNat(
    StringBuffer sb,
    NetworkIntent intent,
    NetNode device,
  ) {
    // A typed PAT rule on this device owns the overload; rendering the
    // derived edge NAT as well would overload the interface twice.
    // A 'none' rule is the brief's explicit "no pat / no nat": the
    // derived overload must not appear either.
    if (intent.natRules.any(
      (r) => r.device == device.name && (r.kind == 'pat' || r.kind == 'none'),
    )) {
      return;
    }
    // An edge interface is one whose peer is not a router (cloud, modem,
    // server, switch on a WAN handoff).  Transit to other routers is not an
    // edge, and a firewall transit is already NATed by the ASA itself.
    String? outsideIface;
    for (final a in intent.addressing.where((a) => a.node == device.name)) {
      for (final l in intent.links) {
        if (l.a != device.name && l.b != device.name) continue;
        final spec = l.a == device.name ? l.aIf : l.bIf;
        if (_normIface(spec) != _normIface(a.iface)) continue;
        final other = l.a == device.name ? l.b : l.a;
        final peerType = intent.nodes
            .firstWhere(
              (n) => n.name == other,
              orElse: () => const NetNode(name: '', type: ''),
            )
            .type;
        if (peerType == 'cloud' || peerType == 'modem') {
          outsideIface = a.iface;
        }
      }
    }
    final outside = outsideIface;
    if (outside == null) return;

    final lanIfaces = intent.addressing
        .where((a) => a.node == device.name)
        .where((a) => _normIface(a.iface) != _normIface(outside))
        .map((a) => a.iface)
        .toList();
    if (lanIfaces.isEmpty) return;

    sb.writeln('! Edge NAT: share the upstream address across the LAN');
    // One ACL can carry several permit lines - combine the LANs instead of
    // stacking lists, which IOS rejects on a single overload statement.
    final aclName = 'NAT_LANS';
    sb.writeln('ip access-list standard $aclName');
    for (final iface in lanIfaces) {
      final addr = intent.addressing.firstWhere(
        (a) => a.node == device.name && a.iface == iface,
      );
      final (net, wild) = _networkAndWildcard(addr.ipCidr);
      sb.writeln(' permit $net $wild');
    }
    sb.writeln('exit');
    sb.writeln(
      'ip nat inside source list $aclName interface ${_normIface(outside)} overload',
    );
    for (final iface in lanIfaces) {
      sb.writeln('interface $iface');
      sb.writeln(' ip nat inside');
      sb.writeln('exit');
    }
    sb.writeln('interface $outside');
    sb.writeln(' ip nat outside');
    sb.writeln('exit');
  }

  /// The neighbour router's address on the firewall transit.
  static String _routerSideOf(NetworkIntent intent, String fw) {
    for (final l in intent.links) {
      if (l.a != fw && l.b != fw) continue;
      final other = l.a == fw ? l.b : l.a;
      for (final a in intent.addressing) {
        if (a.node == other && a.ipCidr.split('/').first != '0.0.0.0') {
          return a.ipCidr.split('/').first;
        }
      }
    }
    return '0.0.0.0';
  }

  /// 'g1/1' -> 'GigabitEthernet1/1': the ASA spells interfaces in full.
  static String _fullAsaIface(String spec) {
    final t = spec.toLowerCase().trim();
    if (t.startsWith('g')) return 'GigabitEthernet${t.substring(1)}';
    if (t.startsWith('e')) return 'Ethernet${t.substring(1)}';
    return spec;
  }

  /// True when this interface is the clocking (DCE) end of a serial link.
  ///
  /// The rule is the executor's own: the link's `dce` hint wins, otherwise
  /// the 'a' endpoint clocks.  Keeping the two in one decision is what makes
  /// "the DCE side carries `clock rate`" true on both sides of the wire.
  static bool isDceSerial(NetworkIntent intent, String node, String iface) {
    for (final l in intent.links) {
      if (!l.isSerial) continue;
      final onA = l.a == node && _normIface(l.aIf) == _normIface(iface);
      final onB = l.b == node && _normIface(l.bIf) == _normIface(iface);
      if (!onA && !onB) continue;
      return l.dceEnd == (onA ? 'a' : 'b');
    }
    return false;
  }

  /// 'GigabitEthernet0/1' and 'g0/1' are the same interface, and so are
  /// 'Serial0/0/0' and 's0/0/0' - the plan and the config disagree on the
  /// long form all the time.
  static String _normIface(String spec) {
    var t = spec.toLowerCase().replaceAll(' ', '');
    for (final full in const [
      'gigabitethernet',
      'fastethernet',
      'serial',
      'ethernet',
    ]) {
      if (t.startsWith(full)) return '${full[0]}${t.substring(full.length)}';
    }
    return t;
  }

  static String? _findNodeIp(NetworkIntent intent, String node) {
    final named = intent.nodes.where((n) => n.name == node).firstOrNull;
    final owner =
        named ??
        (node.toUpperCase() == 'DHCP1'
            ? intent.nodes
                  .where(
                    (n) => n.type == 'server' && n.services.contains('dhcp'),
                  )
                  .firstOrNull
            : null);
    if (owner == null) return null;
    for (final a in intent.addressing) {
      if (a.node == owner.name) return a.ipCidr.split('/').first;
    }
    return null;
  }

  static String _hours(String? value) {
    final m = RegExp(
      r'(\d{1,2}:\d{2})-(\d{1,2}:\d{2})',
    ).firstMatch(value ?? '');
    return m == null ? '08:00 to 17:00' : '${m.group(1)} to ${m.group(2)}';
  }

  static (String, String) _networkAndWildcard(String cidr) {
    final prefix = _prefix(cidr);
    return (_netBase(cidr), _wildcard(prefix));
  }

  static String _peerOf(NetworkIntent intent, String node, String iface) {
    for (final l in intent.links) {
      if (l.a == node && l.aIf == iface) return l.b;
      if (l.b == node && l.bIf == iface) return l.a;
    }
    return 'net';
  }

  static int _prefix(String cidr) {
    final p = cidr.split('/');
    return p.length > 1 ? (int.tryParse(p[1]) ?? 24) : 24;
  }

  static String _netHost(String cidr) => cidr.split('/')[0];

  static String _netBase(String cidr) {
    final prefixLen = _prefix(cidr);
    final parts = cidr
        .split('/')[0]
        .split('.')
        .map((s) => int.parse(s))
        .toList();
    final ip32 =
        (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
    final mask = prefixLen == 0 ? 0 : (0xFFFFFFFF << (32 - prefixLen));
    final net = ip32 & mask;
    return '${(net >> 24) & 255}.${(net >> 16) & 255}.${(net >> 8) & 255}.${net & 255}';
  }

  static String _mask(int prefix) => _bits(_fullMask(prefix));

  static String _wildcard(int prefix) => _bits(~_fullMask(prefix));

  static int _fullMask(int prefix) =>
      prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix));

  static String _bits(int v) =>
      '${(v >> 24) & 255}.${(v >> 16) & 255}.${(v >> 8) & 255}.${v & 255}';
}
