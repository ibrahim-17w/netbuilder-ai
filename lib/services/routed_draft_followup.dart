import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'validator_service.dart';

/// Only describes the three explicitly guarded, isolated Packet Tracer labs.
class RoutedDraftSeed {
  final String kind;
  final String parent;
  final List<int> counts;
  final List<int> tags;
  final int growth;
  final bool arabic;

  const RoutedDraftSeed(
    this.kind,
    this.parent,
    this.counts,
    this.arabic, {
    this.tags = const [],
    this.growth = 0,
  });

  static String fold(String s) => s.toLowerCase().trim().replaceAllMapped(
    RegExp(r'[\u0660-\u0669]'),
    (m) => (m[0]!.codeUnitAt(0) - 0x660).toString(),
  );

  static RoutedDraftSeed? parse(String raw, bool ar) {
    final t = fold(raw);
    final pools = RegExp(
      r'\b\d{1,3}(?:\.\d{1,3}){3}/\d{1,2}\b',
    ).allMatches(t).toList();
    if (pools.length != 1) return null;
    final parent = pools.single[0]!;
    final subnet = NetworkTools.subnet(parent);
    if (subnet == null || subnet.network != parent.split('/').first) {
      return null;
    }
    // No ambiguous modification/replacement, mixed requests, or approval inferred.
    if (RegExp(
      r'\b(?:without dhcp|no dhcp|instead|alternatively|replace|do not build|do not draft)\b|بدون dhcp|بلا dhcp|استخدم بدلا|لا تبني|لا ترسم',
    ).hasMatch(t)) {
      return null;
    }
    final campus = RegExp(
      r'\bscience has (\d+) wired hosts plus (\d+)\s*%\s*growth,\s*library (\d+),\s*admin (\d+)|العلوم عندها (\d+) جهاز سلكي مع نمو (\d+)\s*%[،,]\s*المكتبة (\d+) والإدارة (\d+)',
    ).firstMatch(t);
    final tags = RegExp(
      r'\bvlans?\s+(\d{1,4})(?:\s*[,،]\s*|\s*و\s*)(\d{1,4})(?:\s*[,،]\s*|\s*و\s*)(\d{1,4})',
    ).firstMatch(t);
    if (campus != null &&
        tags != null &&
        t.contains('dhcp') &&
        RegExp(r'two layer-3 buildings|مبنيين مربوطين').hasMatch(t)) {
      final i = campus[1] == null ? 5 : 1;
      final n = [
        int.parse(campus[i]!),
        int.parse(campus[i + 2]!),
        int.parse(campus[i + 3]!),
      ];
      final ids = [for (var j = 1; j <= 3; j++) int.parse(tags[j]!)];
      final g = int.parse(campus[i + 1]!);
      if (ids.toSet().length != 3 ||
          ids.any((v) => v < 1 || v > 4094) ||
          n.any((v) => v < 1 || v > 120) ||
          g < 1 ||
          g > 100) {
        return null;
      }
      final grown = (n.first * (100 + g) + 99) ~/ 100;
      if (_allocate(parent, [grown + 1, n[1] + 1, n[2] + 1], 1) == null) {
        return null;
      }
      return RoutedDraftSeed(
        'campus',
        parent,
        n,
        ar,
        tags: ids,
        growth: grown - n.first,
      );
    }
    final ospf = RegExp(
      r'branches have (\d+)[,،]\s*(\d+) and (\d+) pcs|الفروع فيها (\d+)\s*و(\d+)\s*و(\d+) (?:كمبيوتر|كمبويتر)',
    ).firstMatch(t);
    final serial = RegExp(
      r'left site has (\d+) clients,?\s*middle (\d+),?\s*right (\d+)|جهة اليسار (\d+) جهاز والوسط (\d+) واليمين (\d+)',
    ).firstMatch(t);
    final isOspf =
        ospf != null &&
        t.contains('ospf area 0') &&
        t.contains('dhcp') &&
        RegExp(r'triangle|triangel|مثلث').hasMatch(t) &&
        RegExp(
          r'one (?:ethernet|ethenret) (?:switch|swtich) at each|(?:سويتش|سوتش|سويش|سويت) ethernet بكل فرع',
        ).hasMatch(t) &&
        RegExp(r'at the first site|بأول فرع|باول فرع').hasMatch(t);
    final isSerial =
        serial != null &&
        t.contains('serial') &&
        t.contains('ripv2') &&
        t.contains('auto-summary') &&
        t.contains('dce') &&
        t.contains('/30') &&
        RegExp(
          r'one (?:switch|swtich) at each|كل جهة (?:سويتش|سوتش|سويش|سويت) ethernet',
        ).hasMatch(t);
    if (isOspf == isSerial) return null;
    final m = isOspf ? ospf : serial;
    if (m == null) return null;
    final j = m[1] == null ? 4 : 1;
    final n = [for (var k = j; k < j + 3; k++) int.parse(m[k]!)];
    if (n.any((v) => v < 1 || v > 120)) return null;
    if (isOspf &&
        _allocate(parent, [n[0] + 2, n[1] + 1, n[2] + 1], 3) == null) {
      return null;
    }
    if (isSerial && _allocate(parent, [], 2) == null) return null;
    return RoutedDraftSeed(isOspf ? 'ospf' : 'serial', parent, n, ar);
  }

  List<int> get switchCounts => [
    for (var j = 0; j < counts.length; j++)
      (counts[j] + ((kind == 'ospf' && j == 0) ? 1 : 0) + 23) ~/ 24,
  ];

  static List<SubnetInfo>? _allocate(
    String parent,
    List<int> hosts,
    int transit,
  ) {
    final net = NetworkTools.subnet(parent);
    if (net == null || net.network != parent.split('/').first) return null;
    final widths = [
      for (final n in hosts) (n + 1).bitLength,
      for (var i = 0; i < transit; i++) 2,
    ];
    final indices = [for (var i = 0; i < widths.length; i++) i]
      ..sort((a, b) {
        final v = widths[b].compareTo(widths[a]);
        return v == 0 ? a.compareTo(b) : v;
      });
    final base = NetworkTools.ipToInt(net.network)!;
    var at = base;
    final answer = List<SubnetInfo?>.filled(widths.length, null);
    for (final i in indices) {
      final size = 1 << widths[i];
      if (at + size > base + net.totalAddresses) return null;
      answer[i] = NetworkTools.subnet(
        '${NetworkTools.intToIp(at)}/${32 - widths[i]}',
      );
      at += size;
    }
    return answer.cast<SubnetInfo>();
  }

  /// Only explicit assignment of every department to named A/B with both used.
  static List<int>? placement(String answer) {
    final t = fold(answer).replaceAll('أ', 'ا').replaceAll('إ', 'ا');
    final full = RegExp(
      r'^(?:(?:science|العلوم)\s+(?:in\s+(?:building\s+)?|في\s+(?:المبنى\s+)?|=\s*)([abب]|ا)\s*[,،;؛]\s*(?:library|المكتبة)\s+(?:in\s+(?:building\s+)?|في\s+(?:المبنى\s+)?|=\s*)([abب]|ا)\s*[,،;؛]\s*(?:admin|الادارة)\s+(?:in\s+(?:building\s+)?|في\s+(?:المبنى\s+)?|=\s*)([abب]|ا))[.!]?$',
    ).firstMatch(t);
    if (full == null) return null;
    final assignment = [
      for (var i = 1; i < 4; i++) ['a', 'ا'].contains(full[i]) ? 0 : 1,
    ];
    return assignment.toSet().length == 2 ? assignment : null;
  }

  static String? serialLanInput(String answer) => RegExp(
    r'^(?:(?:use\s+)?lan(?:\s+pool)?(?:\s*[:=]\s*|\s+)|(?:شبكات\s+)?lan(?:\s*[:=]\s*|\s+))(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})[.!]?$',
    caseSensitive: false,
  ).firstMatch(fold(answer))?[1];

  NetworkIntent? draft(
    String project, {
    List<int>? assignment,
    String? serialLan,
  }) {
    final campus = kind == 'campus',
        ospf = kind == 'ospf',
        serial = kind == 'serial';
    if (campus &&
        (assignment == null ||
            assignment.length != 3 ||
            !assignment.contains(0) ||
            !assignment.contains(1) ||
            assignment.any((e) => e != 0 && e != 1))) {
      return null;
    }
    final reservations = [
      counts[0] + (campus ? growth : 0),
      counts[1],
      counts[2],
    ];
    final lans = _allocate(
      serial ? (serialLan ?? '') : parent,
      [
        reservations[0] + (ospf ? 2 : 1),
        reservations[1] + 1,
        reservations[2] + 1,
      ],
      serial
          ? 0
          : campus
          ? 1
          : 3,
    );
    final serialLinks = serial ? _allocate(parent, [], 2) : null;
    if (lans == null || (serial && serialLinks == null)) return null;
    if (serial) {
      final pool = NetworkTools.subnet(serialLan!)!,
          wire = NetworkTools.subnet(parent)!;
      if (NetworkTools.contains(parent, pool.network) ||
          NetworkTools.contains(serialLan, wire.network)) {
        return null;
      }
    }
    final nodes = <NetNode>[],
        links = <NetLink>[],
        addresses = <InterfaceAddr>[];
    final interfaces = <InterfaceConfig>[], routing = <RoutingInstanceConfig>[];
    final siteNames = campus ? ['A', 'B'] : ['1', '2', '3'];
    String site(int i) => siteNames[i];
    String r(int i) => 'R${i + 1}';
    const g0 = 'GigabitEthernet0/0',
        g1 = 'GigabitEthernet0/1',
        g2 = 'GigabitEthernet0/2';
    const s0 = 'Serial0/0/0', s1 = 'Serial0/0/1', fa0 = 'FastEthernet0';
    String fa(int p) => 'FastEthernet0/$p';
    String ip(SubnetInfo lan, int offset) =>
        NetworkTools.intToIp(NetworkTools.ipToInt(lan.network)! + offset);
    String cidr(SubnetInfo net) => '${net.network}/${net.prefix}';
    int owner(int j) => campus ? assignment![j] : j;
    String lanPort(int j) =>
        campus && assignment!.take(j).contains(owner(j)) ? g2 : g0;
    void node(
      String name,
      String type,
      String model,
      String site,
      String variant, {
      List<String> modules = const [],
      List<String> services = const [],
      Map<String, dynamic> rules = const {},
    }) {
      nodes.add(
        NetNode(
          name: name,
          type: type,
          model: model,
          siteId: site,
          exactModel: true,
          variantKey: variant,
          modules: modules,
          services: services,
          serviceRules: rules,
        ),
      );
    }

    void link(
      String a,
      String portA,
      String b,
      String portB, {
      String medium = 'copper',
      String? dce,
    }) => links.add(
      NetLink(
        a: a,
        aIf: portA,
        b: b,
        bIf: portB,
        cable: medium,
        exactPorts: true,
        dce: dce,
      ),
    );
    void addr(String device, String port, SubnetInfo net, int offset) =>
        addresses.add(
          InterfaceAddr(
            node: device,
            iface: port,
            ipCidr: '${ip(net, offset)}/${net.prefix}',
          ),
        );
    void tagged(String device, String port, int vlan) {
      if (campus) {
        interfaces.add(
          InterfaceConfig(
            device: device,
            iface: port,
            mode: 'access',
            accessVlan: vlan,
          ),
        );
      }
    }

    for (var i = 0; i < siteNames.length; i++) {
      node(
        r(i),
        'router',
        '2911',
        site(i),
        serial ? '2911+HWIC-2T' : '2911',
        modules: serial ? const ['HWIC-2T'] : const [],
        rules: campus
            ? const {
                'dhcp': {'mode': 'server'},
              }
            : const {},
      );
    }
    const ethernetModule = ['PT-HOST-NM-1CFE'];
    if (ospf) {
      node(
        'DHCP1',
        'server',
        'Server-PT',
        site(0),
        'Server-PT+PT-HOST-NM-1CFE',
        modules: ethernetModule,
        services: const ['dhcp'],
        rules: {
          'dhcp': {
            'relayScope': 'remote-only',
            'pools': [
              for (var i = 0; i < 3; i++)
                {
                  'poolName': 'Site-${i + 1}',
                  'startIp': ip(lans[i], i == 0 ? 3 : 2),
                  'endIp': lans[i].lastHost,
                  'gateway': lans[i].firstHost,
                  'mask': lans[i].mask,
                  'maxUsers': lans[i].usableHosts - (i == 0 ? 2 : 1),
                },
            ],
          },
        },
      );
      addr('DHCP1', fa0, lans[0], 2);
    }
    const dept = ['Science', 'Library', 'Admin'];
    for (var j = 0; j < 3; j++) {
      final w = owner(j), name = campus ? dept[j] : site(w);
      final lan = lans[j], tag = campus ? tags[j] : 1;
      String sw(int k) => 'SW-$name-${k + 1}';
      final planned = reservations[j] + (ospf && j == 0 ? 1 : 0);
      final switchCount = (planned + 23) ~/ 24;
      addr(r(w), lanPort(j), lan, 1);
      for (var k = 0; k < switchCount; k++) {
        node(sw(k), 'switch', '2960-24TT', site(w), '2960-24TT');
        if (k == 0) {
          link(r(w), lanPort(j), sw(k), g1);
        } else {
          link(sw(k - 1), g2, sw(k), g1, medium: 'copper-cross');
          tagged(sw(k - 1), g2, tag);
        }
        tagged(sw(k), g1, tag);
      }
      if (ospf && j == 0) link(sw(0), fa(1), 'DHCP1', fa0);
      for (var k = 0; k < counts[j]; k++) {
        final p = 'PC-$name-${k + 1}';
        final position = k + (ospf && j == 0 ? 1 : 0);
        node(
          p,
          'pc',
          'PC-PT',
          site(w),
          'PC-PT+PT-HOST-NM-1CFE',
          modules: ethernetModule,
          rules: serial
              ? const {}
              : const {
                  'addressing': {'mode': 'dhcp'},
                },
        );
        link(sw(position ~/ 24), fa(position % 24 + 1), p, fa0);
        tagged(sw(position ~/ 24), fa(position % 24 + 1), tag);
        if (serial) addr(p, fa0, lan, k + 2);
      }
    }
    if (campus) {
      link(r(0), g1, r(1), g1, medium: 'copper-cross');
      addr(r(0), g1, lans[3], 1);
      addr(r(1), g1, lans[3], 2);
      for (var i = 0; i < 2; i++) {
        routing.add(
          RoutingInstanceConfig(
            device: r(i),
            staticRoutes: [
              for (var j = 0; j < 3; j++)
                if (owner(j) != i)
                  StaticRouteConfig(
                    prefix: lans[j].network,
                    prefixLength: lans[j].prefix,
                    nextHop: ip(lans[3], 2 - i),
                  ),
            ],
          ),
        );
      }
    } else if (ospf) {
      for (var i = 0; i < 3; i++) {
        final j = (i + 1) % 3, net = lans[3 + i];
        link(r(i), g1, r(j), g2, medium: 'copper-cross');
        addr(r(i), g1, net, 1);
        addr(r(j), g2, net, 2);
        routing.add(
          RoutingInstanceConfig(
            device: r(i),
            protocol: 'ospf',
            processId: 1,
            ospfAreas: const [0],
            ospfInterfaceAreas: const {g0: 0, g1: 0, g2: 0},
          ),
        );
      }
    } else {
      for (var i = 0; i < 2; i++) {
        final left = i == 0 ? s0 : s1, net = serialLinks![i];
        link(r(i), left, r(i + 1), s0, medium: 'serial-dce', dce: 'a');
        addr(r(i), left, net, 1);
        addr(r(i + 1), s0, net, 2);
      }
      for (var i = 0; i < 3; i++) {
        routing.add(RoutingInstanceConfig(device: r(i), protocol: 'rip'));
      }
    }
    final plan = NetworkIntent(
      projectName: project,
      nodes: nodes,
      links: links,
      addressing: addresses,
      interfaces: interfaces,
      vlans: tags,
      routing: campus
          ? 'static'
          : ospf
          ? 'ospf'
          : 'rip',
      routingInstances: routing,
      notes: [
        if (campus)
          'Science growth reserves $growth physical ports and addresses without adding PCs.',
        if (serial)
          'RIPv2 no auto-summary. DCE clocks on R1 and R2 only. LAN parent: $serialLan.',
        if (ospf)
          'Three area-0 Ethernet links with independent /30s. DHCP1 is in site 1. Site LANs: ${lans.take(3).map(cidr).join(", ")}.',
        'Local lab draft only; no file exported and no simulator traffic test.',
      ],
    );
    final catalog = PacketTracerCatalog.instance;
    final plannedPorts = <String>{};
    for (final l in links) {
      for (final end in [(l.a, l.aIf), (l.b, l.bIf)]) {
        if (!plannedPorts.add('${end.$1}:${end.$2}')) return null;
        final n = nodes.singleWhere((d) => d.name == end.$1);
        final v = catalog
            .device(n.model!)
            ?.variants
            .where((v) => v.key == n.variantKey)
            .firstOrNull;
        if (v == null ||
            !v.ports.any(
              (p) =>
                  !p.inferred &&
                  ptPortName(p.name) == ptPortName(end.$2) &&
                  p.medium == (l.isSerial ? 'serial' : 'copper'),
            )) {
          return null;
        }
      }
    }
    return ValidatorService.hasErrors(
          ValidatorService.validate(plan, target: 'packet-tracer'),
        )
        ? null
        : plan;
  }
}
