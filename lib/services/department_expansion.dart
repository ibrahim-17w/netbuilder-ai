import 'dart:convert';
import 'dart:math' as math;
import 'cli_dhcp_pool.dart';
import 'dart:ui';
import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'local_campus_extension.dart';
import 'local_plan_preflight.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

typedef DepartmentDraft = ({
  NetworkIntent plan,
  String gateway,
  String port,
  int vlan,
  String subnet,
  int switches,
  int reused,
  List<String> review,
});

abstract final class DepartmentExpansion {
  static List<String> free(NetworkIntent plan, NetNode node) {
    final taken = <String>{
      for (final l in plan.links) ...[
        if (l.a == node.name) l.aIf,
        if (l.b == node.name) l.bIf,
      ],
      for (final a in plan.addressing)
        if (a.node == node.name) a.iface,
      for (final c in plan.interfaces)
        if (c.device == node.name) c.iface,
    }.map((s) => ptPortName(s.split('.').first)).toSet();
    final variants = PtHardwareCheck.variantsForNode(node);
    if (variants.isEmpty) return [];
    return [
      for (final p in variants.first.ports)
        if (p.medium == 'copper' &&
            !p.inferred &&
            !taken.contains(ptPortName(p.name)) &&
            variants.every(
              (v) => v.ports.any(
                (q) => q.name == p.name && q.medium == 'copper' && !q.inferred,
              ),
            ))
          p.name,
    ];
  }

  static DepartmentDraft build(
    ExpansionProposal request, {
    int printers = 0,
    String ssid = '',
    bool dhcp = true,
    String? router,
    String? switchName,
    int? vlanId,
    String? network,
    int? area,
  }) {
    final src = request.original, site = request.department;
    if (printers < 0 ||
        printers > 100 ||
        (area != null && (area < 0 || area > 4294967295)) ||
        utf8.encode(ssid).length > 32 ||
        ssid.contains(RegExp(r'[\r\n]'))) {
      throw const FormatException(
        'Check printer count (0–100), OSPF area and SSID (up to 32 bytes).',
      );
    }
    final names = src.nodes.map((n) => n.name.toLowerCase()).toSet();
    if (names.length != src.nodes.length) {
      throw const FormatException('Resolve duplicate device names first.');
    }
    final routers = src.nodes.where((n) => n.type == 'router');
    final gw = routers
        .where(
          (n) =>
              (router == null || n.name == router) && free(src, n).isNotEmpty,
        )
        .firstOrNull;
    if (gw == null) {
      throw const FormatException(
        'Choose a router with a known model and a free routed copper port.',
      );
    }
    final port = free(src, gw).first;
    final reserved = PlanReservation.of(src);
    final used = {
      1,
      ...src.vlans,
      for (final i in src.interfaces) ...[
        ?i.nativeVlan,
        ?i.accessVlan,
        ...i.trunkAllowedVlans,
      ],
      for (final p in src.wirelessProfiles) ?p.vlan,
    };
    bool vacant(int v) =>
        v >= 2 &&
        v <= 4094 &&
        !(v >= 1002 && v <= 1005) &&
        !used.contains(v) &&
        !reserved.any((r) => r.overlaps(PlanReservation('vlan', '$v', '')));
    final vlan =
        vlanId ??
        [
          for (int v = 10; v <= 1000; v += 10) v,
          for (int v = 2; v <= 4094; v++) v,
        ].where(vacant).firstOrNull;
    if (vlan == null || !vacant(vlan)) {
      throw const FormatException('Choose an unused, unreserved VLAN.');
    }
    final count = request.clients + printers + (ssid.isEmpty ? 0 : 1);
    var size = 8;
    while (size < count + 3) {
      size *= 2;
    }
    final prefix = 33 - size.bitLength;
    final ranges = <({int low, int high})>[];
    void occupy(String cidr) {
      final s = NetworkTools.subnet(cidr);
      if (s != null) {
        ranges.add((
          low: NetworkTools.ipToInt(s.network)!,
          high: NetworkTools.ipToInt(s.broadcast)!,
        ));
      }
    }

    for (final r in reserved.where((r) => r.kind == 'ip')) {
      occupy(r.range);
    }
    for (final a in src.addressing) {
      occupy(a.ipCidr);
    }
    for (final n in src.nodes) {
      for (final pool in CliDhcpPool.read(n)) {
        final subnet = pool.network;
        if (subnet != null) occupy('${subnet.network}/${subnet.prefix}');
      }
      final dhcp = n.serviceRules['dhcp'];
      if (dhcp is Map && dhcp['pools'] is List) {
        for (final pool in (dhcp['pools'] as List).whereType<Map>()) {
          final prefix = CliDhcpPool.maskPrefix('${pool["mask"]}');
          if (prefix != null) {
            occupy('${pool["startIp"] ?? pool["gateway"]}/$prefix');
          }
        }
      }
      if (n.mgmtIp != null) occupy('${n.mgmtIp!.split('/').first}/32');
    }
    for (final r in src.routingInstances) {
      for (final s in r.staticRoutes.where((s) => s.prefixLength > 0)) {
        occupy('${s.prefix}/${s.prefixLength}');
      }
    }
    ranges.sort((a, b) => a.low.compareTo(b.low));
    String? candidate = network;
    if (candidate == null) {
      for (final pool in ['10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16']) {
        final poolInfo = NetworkTools.subnet(pool)!;
        var start = NetworkTools.ipToInt(poolInfo.network)!;
        for (final range in ranges) {
          if (range.low > start + size - 1) break;
          if (range.high >= start) start = ((range.high + size) ~/ size) * size;
        }
        if (start + size - 1 <= NetworkTools.ipToInt(poolInfo.broadcast)!) {
          candidate = '${NetworkTools.intToIp(start)}/$prefix';
          break;
        }
      }
    }
    final net = NetworkTools.subnet(candidate ?? '');
    if (net == null ||
        candidate != '${net.network}/${net.prefix}' ||
        NetworkTools.ipToInt(net.network)! < 0x01000000 ||
        NetworkTools.ipToInt(net.broadcast)! >= 0xe0000000 ||
        (NetworkTools.ipToInt(net.network)! <= 0x7fffffff &&
            NetworkTools.ipToInt(net.broadcast)! >= 0x7f000000) ||
        net.usableHosts < count + 1 ||
        ranges.any(
          (r) =>
              r.low <= NetworkTools.ipToInt(net.broadcast)! &&
              r.high >= NetworkTools.ipToInt(net.network)!,
        )) {
      throw const FormatException(
        'Choose an aligned subnet with enough free addresses outside existing networks and reservations.',
      );
    }
    final base = NetworkTools.ipToInt(net.network)!;
    final nodes = [...src.nodes],
        links = [...src.links],
        addresses = [...src.addressing],
        configs = [...src.interfaces],
        routing = [...src.routingInstances],
        profiles = [...src.wirelessProfiles];
    final layout = {...src.layout};
    final review = <String>[];
    final x =
        layout.values.whereType<Offset>().fold<double>(
          0,
          (x, p) => math.max(x, p.dx),
        ) +
        240;
    void add(
      String name,
      String type,
      String model,
      Offset at, {
      Map<String, dynamic> rules = const {},
    }) {
      if (!names.add(name.toLowerCase())) {
        throw FormatException('Device name already used: $name');
      }
      nodes.add(
        NetNode(
          name: name,
          type: type,
          model: model,
          siteId: site,
          serviceRules: rules,
        ),
      );
      layout[name] = at;
    }

    void cable(String a, String ap, String b, String bp, {bool trunk = false}) {
      links.add(
        NetLink(
          a: a,
          aIf: ap,
          b: b,
          bIf: bp,
          exactPorts: true,
          cable: trunk ? 'copper-cross' : 'copper',
        ),
      );
    }

    void access(String n, String p) => configs.add(
      InterfaceConfig(device: n, iface: p, mode: 'access', accessVlan: vlan),
    );
    void trunk(String n, String p) => configs.add(
      InterfaceConfig(
        device: n,
        iface: p,
        mode: 'trunk',
        nativeVlan: 1,
        trunkAllowedVlans: [vlan],
      ),
    );
    addresses.add(
      InterfaceAddr(
        node: gw.name,
        iface: port,
        ipCidr: '${net.firstHost}/${net.prefix}',
      ),
    );
    configs.add(
      InterfaceConfig(
        device: gw.name,
        iface: port,
        shutdown: false,
        description: 'LAN VLAN $vlan',
      ),
    );
    if (dhcp) {
      final old = gw.serviceRules['dhcp'];
      if (old != null && (old is! Map || old['mode'] != 'server')) {
        throw const FormatException(
          'Router already has another DHCP role. Select static addressing.',
        );
      }
      nodes[nodes.indexOf(gw)] = NetNode.fromJson(
        gw.toJson()
          ..['services'] = {...gw.services, 'dhcp'}.toList()
          ..['serviceRules'] = {
            ...gw.serviceRules,
            'dhcp': old == null
                ? {
                    'mode': 'server',
                    'scopeNetworks': [net.network],
                  }
                : {
                    ...old,
                    if (old['scopeNetworks'] is List)
                      'scopeNetworks': [...old['scopeNetworks'], net.network],
                  },
          },
      );
    }
    final existing = switchName == null
        ? null
        : src.nodes
              .where((n) => n.type == 'switch' && n.name == switchName)
              .firstOrNull;
    final available = existing == null ? <String>[] : free(src, existing);
    if (switchName != null && available.length < 2) {
      throw const FormatException(
        'The selected switch needs at least two free ports.',
      );
    }
    var previous = gw.name, out = port, index = 0, switches = 0, reused = 0;
    while (index < count) {
      final reuse = index == 0 && existing != null;
      final sw = reuse ? existing.name : 'D$vlan-SW${++switches}';
      final y = 100.0 + switches * 470;
      if (!reuse) add(sw, 'switch', '2960-24TT', Offset(x, y));
      final ports = reuse
          ? [...available]
          : [for (int i = 1; i <= 24; i++) 'FastEthernet0/$i'];
      final up = reuse ? ports.removeLast() : 'GigabitEthernet0/1';
      cable(previous, out, sw, up, trunk: index > 0);
      if (index == 0) {
        access(sw, up);
      } else {
        trunk(previous, out);
        trunk(sw, up);
      }
      previous = sw;
      out = reuse && count > ports.length
          ? ports.removeLast()
          : 'GigabitEthernet0/2';
      if (reuse && ports.isEmpty) {
        throw const FormatException(
          'Choose a switch with more free ports or create a new switch.',
        );
      }
      for (var j = 0; j < ports.length && index < count; j++, index++) {
        if (reuse) reused++;
        final printer = index < printers,
            ap = index >= printers + request.clients;
        final name =
            'D$vlan-${printer
                ? 'PR${index + 1}'
                : ap
                ? 'AP'
                : 'PC${index - printers + 1}'}';
        add(
          name,
          printer
              ? 'printer'
              : ap
              ? 'wireless'
              : 'pc',
          printer
              ? 'Printer-PT'
              : ap
              ? 'AccessPoint-PT'
              : 'PC-PT',
          Offset(x + 170 + (j % 6) * 146, y + (j ~/ 6) * 106),
          rules: {
            if (dhcp && !printer && !ap) 'addressing': {'mode': 'dhcp'},
          },
        );
        cable(sw, ports[j], name, 'FastEthernet0');
        access(sw, ports[j]);
        if (ap) {
          profiles.add(
            WirelessProfileConfig(
              device: name,
              ssid: ssid,
              vlan: vlan,
              security: 'wpa2',
            ),
          );
          review.add('WPA2 • $ssid • complete pairing in Packet Tracer');
        } else {
          addresses.add(
            InterfaceAddr(
              node: name,
              iface: 'FastEthernet0',
              ipCidr: '${NetworkTools.intToIp(base + index + 2)}/${net.prefix}',
            ),
          );
        }
      }
    }
    final instance = src.routingInstanceFor(gw.name);
    if (instance != null && instance.protocol == 'ospf') {
      final areas = {
        ...instance.ospfAreas,
        ...instance.ospfInterfaceAreas.values,
      };
      if (areas.length > 1 && area == null) {
        throw const FormatException(
          'Choose the OSPF area for the new interface.',
        );
      }
      final selected = area ?? areas.firstOrNull ?? 0;
      if (instance.ospfInterfaceAreas.isNotEmpty) {
        routing[routing.indexOf(instance)] = instance.copyWith(
          ospfInterfaceAreas: {...instance.ospfInterfaceAreas, port: selected},
        );
      } else if (instance.networks.isNotEmpty) {
        routing[routing.indexOf(instance)] = instance.copyWith(
          networks: [
            ...instance.networks,
            '${net.firstHost} 0.0.0.0 area $selected',
          ],
        );
      } else if (selected != (areas.firstOrNull ?? 0)) {
        throw const FormatException(
          'Set explicit OSPF interface areas before changing the default area.',
        );
      }
      review.add('OSPF • $port • area $selected');
    } else if (instance?.protocol == 'eigrp' && instance!.networks.isNotEmpty) {
      routing[routing.indexOf(instance)] = instance.copyWith(
        networks: [...instance.networks, '${net.firstHost} 0.0.0.0'],
      );
    } else if ((instance?.protocol ?? src.routing) == 'static') {
      final reached = {gw.name};
      for (final _ in routers) {
        final before = reached.length;
        for (final l in src.links) {
          if (reached.contains(l.a) == reached.contains(l.b)) continue;
          final forward = reached.contains(l.a);
          final peer = forward ? l.b : l.a;
          if (!routers.any((n) => n.name == peer)) continue;
          InterfaceAddr? endpoint(String n, String p) => src.addressing
              .where((a) => a.node == n && ptPortName(a.iface) == ptPortName(p))
              .firstOrNull;
          final hop = endpoint(forward ? l.a : l.b, forward ? l.aIf : l.bIf),
              local = endpoint(peer, forward ? l.bIf : l.aIf);
          if (hop == null ||
              local == null ||
              !NetworkTools.sameSubnet(hop.ipCidr, local.ipCidr)) {
            continue;
          }
          final old = src.routingInstanceFor(peer);
          if (old == null || old.protocol != 'static') continue;
          final via = hop.ipCidr.split('/').first;
          routing[routing.indexOf(old)] = old.copyWith(
            staticRoutes: [
              ...old.staticRoutes,
              StaticRouteConfig(
                prefix: net.network,
                prefixLength: net.prefix,
                nextHop: via,
              ),
            ],
          );
          reached.add(peer);
          review.add('$peer → $candidate via $via');
        }
        if (before == reached.length) break;
      }
      for (final n in routers.where((n) => !reached.contains(n.name))) {
        review.add('${n.name} • review derived return routes');
      }
    } else {
      review.add(
        '${instance?.protocol ?? src.routing} • review route advertisements',
      );
    }
    final result = src.copyWith(
      nodes: nodes,
      links: links,
      addressing: addresses,
      interfaces: configs,
      layout: layout,
      vlans: [...src.vlans, vlan],
      routingInstances: routing,
      wirelessProfiles: profiles,
      notes: [...src.notes, 'department-vlan:$vlan'],
    );
    final prior = PtHardwareCheck.inspect(src).map((i) => i.message).toSet();
    final issue = PtHardwareCheck.inspect(
      result,
    ).where((i) => i.blocking && !prior.contains(i.message)).firstOrNull;
    if (issue != null) throw FormatException(issue.message);
    return (
      plan: result,
      gateway: gw.name,
      port: port,
      vlan: vlan,
      subnet: candidate!,
      switches: switches,
      reused: reused,
      review: review,
    );
  }
}
