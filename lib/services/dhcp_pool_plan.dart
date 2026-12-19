// Pure-Dart derivation of a plan node's endpoint addressing and DHCP pool
// configuration. PacketTracerAdapter.serverServices and ConfigDriftService
// both use this so the Services tab and the drift check agree on what the
// plan says the pools are.

import '../models/network_intent.dart';
import 'network_tools.dart';

/// One paste-ready IOS `ip dhcp excluded-address` line (or its `no` form),
/// shared by the generated config, the drift check and its fixes.
String dhcpExclusionLine(String first, String last, {bool negate = false}) {
  final head = negate
      ? 'no ip dhcp excluded-address'
      : 'ip dhcp excluded-address';
  return first == last ? '$head $first' : '$head $first $last';
}

class DhcpPoolPlan {
  const DhcpPoolPlan._();

  /// End-device network settings for Desktop > IP Configuration (servers
  /// and PCs). Resolve the gateway on the attached router port, directly or
  /// through connected access switches.
  static Map<String, String> endpointIpConfig(
    NetworkIntent intent,
    String device,
  ) {
    final addr = intent.addressing.firstWhere(
      (a) => a.node == device,
      orElse: () =>
          const InterfaceAddr(node: '', iface: '', ipCidr: '0.0.0.0/24'),
    );
    final endpointIp = addr.ipCidr.split('/').first;
    final mask = NetworkTools.prefixToMask(
      NetworkTools.parseCidr(addr.ipCidr)?.$2 ?? 24,
    );
    var gw = '0.0.0.0';

    String normalizedPort(String value) => value
        .toLowerCase()
        .replaceAll('gigabitethernet', 'g')
        .replaceAll('fastethernet', 'f')
        .replaceAll(' ', '');

    final kinds = {for (final node in intent.nodes) node.name: node.type};
    final pending = <String>[device];
    final visited = <String>{};
    while (pending.isNotEmpty && gw == '0.0.0.0') {
      final current = pending.removeAt(0);
      if (!visited.add(current)) continue;
      for (final link in intent.links) {
        if (link.a != current && link.b != current) continue;
        final other = link.a == current ? link.b : link.a;
        if (kinds[other] == 'switch') {
          if (!visited.contains(other)) pending.add(other);
          continue;
        }
        if (kinds[other] != 'router') continue;
        final routerPort = link.a == other ? link.aIf : link.bIf;
        final physical = normalizedPort(routerPort);
        final gateway = intent.addressing.where((address) {
          if (address.node != other ||
              !NetworkTools.sameSubnet(addr.ipCidr, address.ipCidr)) {
            return false;
          }
          final candidate = normalizedPort(address.iface);
          return candidate == physical || candidate.startsWith('$physical.');
        }).firstOrNull;
        if (gateway != null) {
          gw = gateway.ipCidr.split('/').first;
          break;
        }
      }
    }
    final out = <String, String>{'ip': endpointIp, 'mask': mask, 'gw': gw};
    final dns = dnsServerIp(intent);
    if (dns != null) out['dns'] = dns;
    // Dual-stack plan: endpoints run SLAAC against the router
    // advertisements instead of a spelled-out address (see the builder's
    // IPV6_ENABLED/IPV6_ADDRESS_AUTOCONFIG port fields).
    final anyV6 = intent.addressing.any(
      (a) =>
          a.ip6Cidr != null &&
          intent.nodes.any(
            (n) =>
                n.name == a.node &&
                (n.type == 'router' || n.type == 'firewall'),
          ),
    );
    if (anyV6) out['ipv6'] = 'true';
    final node = intent.nodes.where((n) => n.name == device).firstOrNull;
    final addressing = node?.serviceRules['addressing'];
    if (addressing is Map && addressing['mode'] == 'dhcp') {
      out.addAll({
        'dhcp': 'true',
        'ip': '0.0.0.0',
        'mask': '0.0.0.0',
        'gw': '0.0.0.0',
        'dns': '0.0.0.0',
      });
    }
    return out;
  }

  /// The first pool address of a /24: x.x.x.50 keeps the low addresses for
  /// statically addressed gear (routers, servers).
  static String poolStart(String gatewayIp) {
    final o = gatewayIp.split('.');
    if (o.length != 4) return gatewayIp;
    return '${o[0]}.${o[1]}.${o[2]}.50';
  }

  static String? dnsServerIp(NetworkIntent intent) {
    for (final node in intent.nodes) {
      if (node.type != 'server' ||
          !node.services.any((s) => s.trim().toLowerCase() == 'dns')) {
        continue;
      }
      for (final addr in intent.addressing) {
        if (addr.node != node.name) continue;
        final ip = addr.ipCidr.split('/').first.trim();
        if (ip != '0.0.0.0') return ip;
      }
    }
    return null;
  }

  static String _normIface(String spec) {
    final t = spec.toLowerCase().replaceAll(' ', '');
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

  /// True when [iface] on router [node] ends on another router: that link is
  /// the transit network, not a LAN that clients get leases from.
  static bool _onRouterTransit(
    NetworkIntent intent,
    String node,
    String iface,
  ) {
    bool isRouter(String name) => intent.nodes.any(
      (n) => n.name == name && n.type.trim().toLowerCase() == 'router',
    );
    final norm = _normIface(iface);
    for (final link in intent.links) {
      if (!isRouter(link.a) || !isRouter(link.b)) continue;
      final spec = link.a == node
          ? link.aIf
          : (link.b == node ? link.bIf : null);
      if (spec != null && _normIface(spec) == norm) return true;
    }
    return false;
  }

  /// One pool per LAN subnet of router [router], using the router's own
  /// interface address as the gateway and its CIDR as the network. It also
  /// carries the excluded range: the statically addressed hosts in that LAN
  /// (plus the gateway) must stay out of the pool. This is the single source
  /// for the generated router IOS config
  /// (PlanConfigComposer.routerDhcpConfig) and the drift check.
  static List<RouterDhcpPool> routerPools(NetworkIntent intent, String router) {
    final dnsIp = dnsServerIp(intent);
    final dhcpClients = {
      for (final node in intent.nodes)
        if (node.serviceRules['addressing'] is Map &&
            (node.serviceRules['addressing'] as Map)['mode'] == 'dhcp')
          node.name,
    };
    final seen = <String>{};
    final pools = <RouterDhcpPool>[];
    for (final a in intent.addressing) {
      if (a.node != router) continue;
      if (_onRouterTransit(intent, router, a.iface)) continue;
      final cidr = NetworkTools.parseCidr(a.ipCidr);
      if (cidr == null) continue;
      final host = a.ipCidr.split('/').first.trim();
      final ip = NetworkTools.ipToInt(host);
      if (ip == null || ip == 0) continue;
      final prefix = cidr.$2;
      final maskInt = prefix == 0
          ? 0
          : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
      final network = NetworkTools.intToIp(ip & maskInt);
      if (!seen.add('$network/$prefix')) continue;
      final taken = <int>[];
      for (final other in intent.addressing) {
        if (dhcpClients.contains(other.node)) continue;
        final otherCidr = NetworkTools.parseCidr(other.ipCidr);
        if (otherCidr == null) continue;
        final otherHost = other.ipCidr.split('/').first.trim();
        final otherIp = NetworkTools.ipToInt(otherHost);
        if (otherIp == null) continue;
        final otherPrefix = otherCidr.$2;
        final otherMask = otherPrefix == 0
            ? 0
            : (0xFFFFFFFF << (32 - otherPrefix)) & 0xFFFFFFFF;
        final otherNet = NetworkTools.intToIp(otherIp & otherMask);
        if (otherHost == network) continue;
        if (NetworkTools.sameSubnet(
          '$otherNet/$otherPrefix',
          '$network/$prefix',
        )) {
          taken.add(otherIp);
        }
      }
      if (taken.isEmpty) taken.add(ip);
      taken.sort();
      pools.add(
        RouterDhcpPool(
          name: 'LAN_${network.replaceAll('.', '_')}',
          network: network,
          prefixLength: prefix,
          mask: NetworkTools.prefixToMask(prefix),
          gateway: host,
          dnsServer: dnsIp,
          excludedFirst: NetworkTools.intToIp(taken.first),
          excludedLast: NetworkTools.intToIp(taken.last),
        ),
      );
    }
    return pools;
  }

  /// The map PacketTracerAdapter.serverServices puts under `dhcp` for [srv]:
  /// {'pools': [...]} plus any explicit rules. Null when the node does not
  /// list `dhcp` in its services.
  static Map<String, dynamic>? configFor(NetworkIntent intent, String srv) {
    final node = intent.nodes.firstWhere(
      (n) => n.name == srv,
      orElse: () => NetNode(name: srv, type: 'server'),
    );
    if (!node.services.any((s) => s.trim().toLowerCase() == 'dhcp')) {
      return null;
    }
    final explicit = Map<String, dynamic>.from(
      (node.serviceRules['dhcp'] as Map?) ?? const {},
    );
    if (explicit.containsKey('pools')) return explicit;
    // A router serves DHCP from its own LAN interfaces: one pool per LAN
    // subnet, named and addressed exactly like the IOS config the adapter
    // writes (LAN_<network>, gateway = that interface's address), and the
    // router-to-router transit links are not LANs.
    if (node.type.trim().toLowerCase() == 'router') {
      final pools = routerPools(intent, node.name);
      if (pools.isEmpty) return null;
      return {
        'pools': [
          for (final p in pools)
            {
              'poolName': p.name,
              'gateway': p.gateway,
              'dnsServer': ?p.dnsServer,
              'startIp': poolStart(p.gateway),
              'mask': p.mask,
              'maxUsers': '100',
            },
        ],
      };
    }
    final ipCfg = endpointIpConfig(intent, srv);
    final srvIp = ipCfg['ip'] ?? '0.0.0.0';
    final mask = ipCfg['mask'] ?? '255.255.255.0';
    final gw = ipCfg['gw'] ?? '0.0.0.0';
    final oct = srvIp.split('.');
    final prefix = oct.length == 4
        ? '${oct[0]}.${oct[1]}.${oct[2]}'
        : '192.168.10';
    final poolDns = dnsServerIp(intent) ?? '192.168.1.101';
    // Inter-VLAN plans: one pool per VLAN, derived from the router's
    // dot1Q sub-interface addresses in the plan's addressing (the
    // single source of truth), so a lease's gateway always matches
    // the interface that actually serves that VLAN.
    final subIfaces = intent.addressing
        .where(
          (a) =>
              intent.nodes.any((n) => n.name == a.node && n.type == 'router') &&
              a.iface.contains('.'),
        )
        .toList();
    if (subIfaces.isNotEmpty) {
      return {
        'pools': [
          for (final a in subIfaces)
            {
              'poolName': 'VLAN${a.iface.split('.').last}',
              'gateway': a.ipCidr.split('/').first,
              'dnsServer': node.services.contains('dns')
                  ? srvIp
                  : a.ipCidr.split('/').first,
              'startIp': poolStart(a.ipCidr.split('/').first),
              'mask': '255.255.255.0',
              'maxUsers': '100',
            },
        ],
      };
    }
    final secDhcp = intent.security;
    if (secDhcp.branchNetwork != null && srv == 'DHCP1') {
      return {
        'pools': [
          {
            'poolName': 'HQ_LAN',
            'gateway': '192.168.1.1',
            'dnsServer': poolDns,
            'startIp': '192.168.1.150',
            'mask': '255.255.255.0',
            'maxUsers': '50',
          },
          {
            'poolName': 'BRANCH_LAN',
            'gateway': '192.168.2.1',
            'dnsServer': poolDns,
            'startIp': '192.168.2.100',
            'mask': '255.255.255.0',
            'maxUsers': '50',
          },
        ],
      };
    }
    // The builder reads pools out of 'pools' and nothing else, so a
    // pool described with flat keys is silently dropped and the DHCP
    // tab ends up switched on but empty - the reported bug.
    return {
      'pools': [
        {
          'poolName': 'LAN',
          'gateway': gw,
          // serve our own DNS when this box is also the DNS server
          'dnsServer': node.services.contains('dns') ? srvIp : gw,
          'startIp': '$prefix.100',
          'mask': mask,
          'maxUsers': '100',
        },
      ],
      ...explicit,
    };
  }
}

/// One router-local DHCP pool: the plan facts that the IOS block and the
/// drift expectation both read.
class RouterDhcpPool {
  final String name;
  final String network;
  final int prefixLength;
  final String mask;
  final String gateway;
  final String? dnsServer;
  final String excludedFirst;
  final String excludedLast;

  const RouterDhcpPool({
    required this.name,
    required this.network,
    required this.prefixLength,
    required this.mask,
    required this.gateway,
    required this.dnsServer,
    required this.excludedFirst,
    required this.excludedLast,
  });

  /// The `ip dhcp excluded-address` line for this pool's static range.
  String exclusionLine({bool negate = false}) =>
      dhcpExclusionLine(excludedFirst, excludedLast, negate: negate);
}
