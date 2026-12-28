import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'packet_tracer/catalog.dart';

/// Bounded, catalog-checked OSPF triangle for an explicit static-host lab.
/// Does not implement DHCP relay or broaden an over-capacity frozen brief.
class SmallOspfTriangleLab {
  static final _syntax = RegExp(
    r'^(?:draft|darft) a local ospf (?:triangle|triangel): site a has (\d{1,2}) wired pcs, site b has (\d{1,2}) wired pcs, site c has (\d{1,2}) wired pcs, one 2960-24tt and one 2911 per site, use (192\.168\.\d{1,3})\.0/24, three routed /30 (?:ethernet|ethenret) links, static ipv4 hosts, ospf area 0, no export[.!]?$',
    caseSensitive: false,
  );
  static final _syrian = RegExp(
    r'^(?:جهّز|جهز|اعمل) مسودة مثلث ospf محلي: الموقع a فيه (\d{1,2}) (?:كمبيوتر|كمبويتر) سلكي، والموقع b فيه (\d{1,2}) (?:كمبيوتر|كمبويتر) سلكي، والموقع c فيه (\d{1,2}) (?:كمبيوتر|كمبويتر) سلكي، بكل موقع (?:سويتش|سوتش) 2960-24tt و(?:راوتر|راتور) 2911، استخدم (192\.168\.\d{1,3})\.0/24، ثلاث وصلات ethernet موجهة /30، عناوين ipv4 ثابتة للأجهزة، ospf area 0، (?:بلا تصدير|ولا تصدّر)[.!]?$',
    caseSensitive: false,
  );
  static String _fold(String text) => text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAllMapped(
        RegExp(r'[\u0660-\u0669]'),
        (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
      );
  static Match? _match(String raw) {
    final text = _fold(raw);
    return _syntax.firstMatch(text) ?? _syrian.firstMatch(text);
  }

  static bool contradictoryLine(String raw) {
    final text = _fold(raw);
    final tail = RegExp(
      r'\s+use a line instead[.!]?$|\s+خليها خط بدل المثلث[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);
    return tail != null && recognizes(text.substring(0, tail.start));
  }

  static bool recognizes(String s) => _match(s) != null;
  static NetworkIntent? draft(String project, String raw) {
    final m = _match(raw);
    if (m == null) return null;
    final counts = [for (var i = 1; i <= 3; i++) int.parse(m[i]!)];
    final base = m[4]!;
    if (counts.any((n) => n < 1 || n > 24) ||
        int.parse(base.split('.').last) > 255) {
      return null;
    }
    const gi = [
      'GigabitEthernet0/0',
      'GigabitEthernet0/1',
      'GigabitEthernet0/2',
    ];
    const pcPort = 'FastEthernet0';
    String fa(int p) => 'FastEthernet0/$p';
    bool supports(String model, Iterable<String> ports) {
      final wanted = ports.map(ptPortName).toSet();
      return PacketTracerCatalog.instance.devices
          .where((d) => ptIdentity(d.model) == ptIdentity(model))
          .expand((d) => d.variants)
          .any(
            (v) => v.ports
                .where((p) => p.medium == 'copper' && !p.inferred)
                .map((p) => ptPortName(p.name))
                .toSet()
                .containsAll(wanted),
          );
    }

    final maxCount = counts.reduce((a, b) => a > b ? a : b);
    if (!supports('2911', gi) ||
        !supports('2960-24TT', [
          gi[1],
          for (var i = 1; i <= maxCount; i++) fa(i),
        ]) ||
        !supports('PC-PT', [pcPort])) {
      return null;
    }
    final blocks = counts
        .map(
          (n) => n <= 5
              ? 8
              : n <= 13
              ? 16
              : 32,
        )
        .toList();
    final order = [0, 1, 2]
      ..sort(
        (a, b) => blocks[a] == blocks[b]
            ? a.compareTo(b)
            : blocks[b].compareTo(blocks[a]),
      );
    final starts = [0, 0, 0];
    var used = 0;
    for (final i in order) {
      starts[i] = used;
      used += blocks[i];
    }
    if (used + 12 > 256) return null;
    final nodes = <NetNode>[],
        links = <NetLink>[],
        addresses = <InterfaceAddr>[],
        instances = <RoutingInstanceConfig>[];
    const sites = ['A', 'B', 'C'];
    String r(int i) => 'R-${sites[i]}';
    void node(String name, String type, String model, String site) => nodes.add(
      NetNode(
        name: name,
        type: type,
        model: model,
        siteId: site,
        exactModel: true,
      ),
    );
    void link(String a, String ai, String b, String bi, {bool cross = false}) =>
        links.add(
          NetLink(
            a: a,
            aIf: ai,
            b: b,
            bIf: bi,
            cable: cross ? 'copper-cross' : 'copper',
            exactPorts: true,
          ),
        );
    void address(String name, String iface, int host, int prefix) =>
        addresses.add(
          InterfaceAddr(
            node: name,
            iface: iface,
            ipCidr: '$base.$host/$prefix',
          ),
        );
    for (var i = 0; i < 3; i++) {
      final site = sites[i], sw = 'SW-$site';
      final prefix = 33 - blocks[i].bitLength;
      node(r(i), 'router', '2911', site);
      node(sw, 'switch', '2960-24TT', site);
      link(r(i), gi[0], sw, gi[1]);
      address(r(i), gi[0], starts[i] + 1, prefix);
      for (var k = 0; k < counts[i]; k++) {
        final pc = 'PC-$site-${k + 1}';
        node(pc, 'pc', 'PC-PT', site);
        link(sw, fa(k + 1), pc, pcPort);
        address(pc, pcPort, starts[i] + 2 + k, prefix);
      }
      final j = (i + 1) % 3;
      link(r(i), gi[1], r(j), gi[2], cross: true);
      address(r(i), gi[1], used + 4 * i + 1, 30);
      address(r(j), gi[2], used + 4 * i + 2, 30);
      instances.add(
        RoutingInstanceConfig(
          device: r(i),
          protocol: 'ospf',
          processId: 1,
          ospfAreas: const [0],
          ospfInterfaceAreas: {for (final p in gi) p: 0},
        ),
      );
    }
    return NetworkIntent(
      projectName: project,
      nodes: nodes,
      links: links,
      addressing: addresses,
      routing: 'ospf',
      routingInstances: instances,
      notes: const [
        'Isolated local static-host OSPF area 0 lab; no file exported or simulator convergence verified.',
      ],
    );
  }
}
