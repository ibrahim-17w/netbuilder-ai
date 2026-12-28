import '../models/typed_plan_config.dart';
import '../models/network_intent.dart';
import 'dhcp_pool_plan.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

class PlanResourceLedger {
  final rows = <List<String>>[];
  final addresses = <String>[], hardware = <String>[];
  final alerts = <String>[];
  static const header = [
    'Device',
    'Portable label',
    'Port',
    'Site',
    'VLAN (declared)',
    'IPv4',
    'Subnet',
    'Gateway (modeled)',
    'Router DHCP exclusions',
    'Peer',
  ];
  String get csv => [header, ...rows]
      .map(
        (row) => row
            .map((s) {
              final safe = RegExp(r'^\s*[=+@-]|^[\t\r\n]').hasMatch(s)
                  ? "'$s"
                  : s;
              return '"${safe.replaceAll('"', '""')}"';
            })
            .join(','),
      )
      .join('\r\n');

  PlanResourceLedger(NetworkIntent p, {int growth = 0}) {
    final groups = <(String, String, String), Set<int>>{};
    final bounds = <String, SubnetInfo>{};
    final edges = <(String, String), List<(String, String)>>{};
    void edge(String a, String port, String b, String other) {
      (edges[(a, ptPortName(port))] ??= []).add((b, other));
    }

    for (final l in p.links) {
      edge(l.a, l.aIf, l.b, l.bIf);
      edge(l.b, l.bIf, l.a, l.aIf);
    }
    final ranges = <(String, String), List<RouterDhcpPool>>{};
    for (final n in p.nodes.where(
      (x) =>
          x.type == 'router' &&
          x.services.any((s) => s.toLowerCase().trim() == 'dhcp'),
    )) {
      for (final pool in DhcpPoolPlan.routerPools(p, n.name)) {
        (ranges[(n.siteId ?? '', '${pool.network}/${pool.prefixLength}')] ??=
                [])
            .add(pool);
      }
    }
    final aliases = <String>{};
    for (final n in p.nodes) {
      final site = n.siteId ?? '';
      final rawStem = [
        if (site.isNotEmpty) site,
        n.name,
      ].join('-').replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-');
      final stem = RegExp('[A-Za-z0-9]').hasMatch(rawStem) ? rawStem : 'Device';
      var alias = stem;
      var suffix = 1;
      while (!aliases.add(alias.toLowerCase())) {
        alias = '$stem-${++suffix}';
      }
      final addr = p.addressing.where((x) => x.node == n.name).toList();
      final ports = <String, String>{
        for (final a in addr) ptPortName(a.iface): a.iface,
        for (final e in p.links)
          if (e.a == n.name)
            ptPortName(e.aIf): e.aIf
          else if (e.b == n.name)
            ptPortName(e.bIf): e.bIf,
      };
      final used = edges.keys
          .where((x) => x.$1 == n.name)
          .map((x) => x.$2)
          .toSet();
      if (n.type == 'switch' || n.type == 'router') {
        final offers = <String>{};
        for (final v in PtHardwareCheck.variantsForNode(n)) {
          final all = {for (final q in v.ports) ptPortName(q.name)};
          if (!all.containsAll(used)) continue;
          final free = v.ports
              .where(
                (q) =>
                    !q.inferred &&
                    !used.contains(ptPortName(q.name)) &&
                    ['copper', 'fiber', 'serial'].contains(q.medium),
              )
              .toList();
          final media = <String, int>{};
          for (final q in free) {
            media[q.medium] = (media[q.medium] ?? 0) + 1;
          }
          final upgrades = <String>[];
          for (final m in ['copper', 'fiber']) {
            if ((media[m] ?? 0) < 1) continue;
            final candidates = PacketTracerCatalog.instance.devices.where(
              (d) => d.kind == 'switch' || d.type == 'switch',
            );
            for (final d in candidates) {
              final compatible = d.variants
                  .where(
                    (variant) =>
                        variant.ports
                            .where((q) => !q.inferred && q.medium == m)
                            .length >=
                        2,
                  )
                  .toList();
              if (compatible.isEmpty) continue;
              final add = compatible.first;
              final count =
                  add.ports.where((q) => !q.inferred && q.medium == m).length -
                  1;
              upgrades.add(
                'connect ${d.model} (${add.key}) using one free $m uplink on each side; $count $m ports remain on the added switch',
              );
              break;
            }
          }
          if (upgrades.isNotEmpty) offers.addAll(upgrades);
          offers.add(
            '${v.key}: ${media.isEmpty ? 'no spare data ports' : media.entries.map((e) => "${e.value} ${e.key}").join(", ")}',
          );
        }
        hardware.add(
          '${n.name}: ${used.length} occupied port names. ${offers.isEmpty ? "No verified compatible catalog layout." : offers.join("; ")}',
        );
      }
      final gw = ['pc', 'server', 'laptop'].contains(n.type) && addr.length == 1
          ? DhcpPoolPlan.endpointIpConfig(p, n.name)['gw'] ?? ''
          : '';
      if (ports.isEmpty) ports[''] = '';
      for (final entry in ports.entries) {
        final peer = edges[(n.name, entry.key)] ?? [];
        final configs = <InterfaceConfig>[
          ...p.interfaces.where(
            (i) => i.device == n.name && ptPortName(i.iface) == entry.key,
          ),
          for (final t in peer)
            ...p.interfaces.where(
              (i) =>
                  i.device == t.$1 && ptPortName(i.iface) == ptPortName(t.$2),
            ),
        ];
        final vids = configs
            .where((i) => i.mode != 'trunk' && i.accessVlan != null)
            .map((i) => i.accessVlan!)
            .toSet();
        final vlan = vids.length == 1
            ? vids.single.toString()
            : vids.length > 1
            ? 'conflicting'
            : '';
        final entries = addr
            .where((a) => ptPortName(a.iface) == entry.key)
            .toList();
        for (final a in <InterfaceAddr?>[
          ...entries,
          if (entries.isEmpty) null,
        ]) {
          final cidr = a?.ipCidr ?? '';
          final info = NetworkTools.subnet(cidr);
          final prefix = info == null ? '' : '${info.network}/${info.prefix}';
          if (info != null) {
            bounds[prefix] = info;
            final ip = NetworkTools.ipToInt(cidr.split('/').first);
            if (ip != null &&
                ip >= NetworkTools.ipToInt(info.firstHost)! &&
                ip <= NetworkTools.ipToInt(info.lastHost)!) {
              (groups[(site, vlan, prefix)] ??= {}).add(ip);
            }
          }
          final excl = ranges[(site, prefix)] ?? [];
          rows.add([
            n.name,
            alias,
            entry.value,
            site,
            vlan,
            cidr,
            prefix,
            gw == '0.0.0.0' ? '' : gw,
            excl
                .map((v) => '${v.excludedFirst}-${v.excludedLast}')
                .toSet()
                .join('; '),
            peer.map((v) => '${v.$1} ${v.$2}').join('; '),
          ]);
        }
      }
    }
    for (final e in groups.entries) {
      final (site, vlan, prefix) = e.key;
      final net = bounds[prefix]!;
      final intervals = <(int, int)>[for (final a in e.value) (a, a)];
      for (final pool in ranges[(site, prefix)] ?? <RouterDhcpPool>[]) {
        final l = NetworkTools.ipToInt(pool.excludedFirst),
            r = NetworkTools.ipToInt(pool.excludedLast);
        if (l != null && r != null) {
          final left = l.clamp(
            NetworkTools.ipToInt(net.firstHost)!,
            NetworkTools.ipToInt(net.lastHost)!,
          );
          final right = r.clamp(
            NetworkTools.ipToInt(net.firstHost)!,
            NetworkTools.ipToInt(net.lastHost)!,
          );
          if (left <= right) intervals.add((left, right));
        }
      }
      intervals.sort((a, b) => a.$1.compareTo(b.$1));
      var end = -1, occupied = 0;
      for (final (lo, hi) in intervals) {
        if (hi > end) {
          occupied += hi - (lo > end ? lo : end + 1) + 1;
          end = hi;
        }
      }
      final free = net.usableHosts - occupied;
      final ambiguous =
          groups.keys.where((k) => k.$1 == site && k.$3 == prefix).length > 1;
      var candidate = net.prefix;
      while (candidate > 0 &&
          ((1 << (32 - candidate)) - (candidate >= 31 ? 0 : 2)) <
              occupied + growth) {
        candidate--;
      }
      final note = (!ambiguous && free < growth)
          ? ' Capacity requires ${occupied + growth > 0xfffffffe ? 'more than one IPv4 subnet' : 'at least /$candidate'}; verify overlap and address ownership before replanning. No addresses changed.'
          : '';
      addresses.add(
        '${site.isEmpty ? "Site unspecified" : site} / VLAN ${vlan.isEmpty ? "unresolved" : vlan} / $prefix: ${e.value.length} distinct assignments; ${net.usableHosts} usable. ${ambiguous ? "Shared prefix attribution: available capacity not established." : "$free not assigned or excluded in plan; after $growth planned: ${free - growth}."}$note',
      );
    }
  }
}
