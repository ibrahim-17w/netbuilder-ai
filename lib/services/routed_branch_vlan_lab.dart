import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'packet_tracer/catalog.dart';
import 'network_tools.dart';

/// One explicit, local two-branch teaching-lab grammar. The two physical
/// switching trees are never joined at Layer 2.
class RoutedBranchVlanLab {
  static final _brief = RegExp(
    r"^(?:draft|darft) two routed (?:branches|brnaches) with (\d{1,2}) pcs at the north branch and (\d{1,2}) at the south branch\. both (?:access|acces) (?:networks|netwroks) use vlan (\d{1,4}), but their broadcasts must stay local\. assign independent ipv4 lan subnets from (172\.20\.\d{1,3})\.0/24 and a separate /30 router link\. use static routes both ways\. don['’]t collapse the two branches into one lan and don['’]t export[.!]?$",
    caseSensitive: false,
  );
  static final _arabic = RegExp(
    r'^(?:جهّز|جهز) مسودة لفرعين موصولين بتوجيه\. فرع الشمال فيه (\d{1,2}) (?:كمبيوتر|كمبويتر) والجنوب (\d{1,2})، وتنيناتن vlan (\d{1,4}) بس البث بيضل محلي\. شبكتين ipv4 مختلفتين ضمن (172\.20\.\d{1,3})\.0/24 ووصل[ةه] (?:راوترات|راتورات) /30 منفصلة\. حط مسارات ثابتة بالاتجاهين وما تدمج الفرعين ولا تصدّر[.!]?$',
    caseSensitive: false,
  );
  static String _fold(String raw) => raw
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAllMapped(
        RegExp(r'[\u0660-\u0669]'),
        (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
      );
  static Match? _match(String raw) {
    final text = _fold(raw);
    return _brief.firstMatch(text) ?? _arabic.firstMatch(text);
  }

  static bool conflictingBridgeRequest(String raw) {
    final text = _fold(raw);
    final conflict = RegExp(
      r'\s+(?:also )?bridge the two branches at layer 2[.!]?$|\s+وكمان اربط الفرعين بطبقة ثانية[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);
    return conflict != null && recognizes(text.substring(0, conflict.start));
  }

  static bool recognizes(String raw) => _match(raw) != null;

  /// Recap the exact validated local lab without claiming simulator execution.
  static String describe(
    NetworkIntent plan, {
    required bool arabic,
    required bool saved,
  }) {
    final lines = [
      if (arabic)
        saved ? 'حفظت مسودة الفرعين.' : 'هذا اقتراح فقط؛ لم يُحفظ مخطط.'
      else
        saved ? 'Saved the two-branch draft.' : 'Proposed only; not saved.',
      arabic
          ? 'VLAN ${plan.vlans.single} مستخدم بشكل مستقل في الموقعين؛ البث يبقى محلياً ولا يُربط الفرعان على الطبقة الثانية.'
          : 'VLAN ${plan.vlans.single} is used independently at both sites; broadcasts stay local with no Layer-2 bridge.',
    ];
    final north = plan.routingInstances.first.staticRoutes.single;
    final south = plan.routingInstances.last.staticRoutes.single;
    final parent = NetworkTools.subnet('${north.prefix}/24')!;
    lines.add(
      arabic
          ? 'النطاق الكلي: ${parent.network}/24.'
          : 'Parent: ${parent.network}/24.',
    );
    for (final site in ['North', 'South']) {
      final gateway = plan.addressing.singleWhere(
        (a) => a.node == 'R-$site' && a.iface == 'GigabitEthernet0/0',
      );
      final lan = NetworkTools.subnet(gateway.ipCidr)!;
      final hops = site == 'North' ? north : south;
      final count = plan.nodes
          .where((n) => n.type == 'pc' && n.siteId == site)
          .length;
      final label = arabic ? (site == 'North' ? 'الشمال' : 'الجنوب') : site;
      lines.add(
        arabic
            ? '$label: $count حاسوب، ${lan.network}/${lan.prefix}، البوابة ${lan.firstHost}؛ مسار ثابت إلى ${hops.prefix}/${hops.prefixLength} عبر ${hops.nextHop}.'
            : '$label: $count PCs, ${lan.network}/${lan.prefix}, gateway ${lan.firstHost}; static route to ${hops.prefix}/${hops.prefixLength} via ${hops.nextHop}.',
      );
    }
    final transit = NetworkTools.subnet('${south.nextHop}/30')!;
    lines.add(
      arabic
          ? 'وصلة Ethernet موجهة فقط: ${transit.network}/30 (R-North: ${south.nextHop}، R-South: ${north.nextHop}). لم يُصدّر ملف ولم يُختبر الاتصال.'
          : 'Routed Ethernet only: ${transit.network}/30 (R-North: ${south.nextHop}, R-South: ${north.nextHop}). No file was exported and connectivity was not tested.',
    );
    return lines.join('\n');
  }

  static NetworkIntent? draft(String project, String raw) {
    final m = _match(raw);
    if (m == null) return null;
    final counts = [int.parse(m[1]!), int.parse(m[2]!)];
    final vlan = int.parse(m[3]!), base = m[4]!;
    if (counts.any((n) => n < 1 || n > 96) ||
        vlan < 2 ||
        vlan > 4094 ||
        int.parse(base.split('.').last) > 255) {
      return null;
    }
    int size(int n) {
      var b = 4;
      while (b < n + 3) {
        b *= 2;
      }
      return b;
    }

    final blocks = counts.map(size).toList();
    final transit = blocks[0] + blocks[1];
    if (transit + 4 > 256) return null;
    final offsets = blocks[0] >= blocks[1] ? [0, blocks[0]] : [blocks[1], 0];
    final leaves = counts.map((n) => (n + 23) ~/ 24).toList();
    const gi0 = 'GigabitEthernet0/0',
        gi1 = 'GigabitEthernet0/1',
        fast0 = 'FastEthernet0';
    String fa(int x) => 'FastEthernet0/$x';
    final maxLeaves = leaves.reduce((a, b) => a > b ? a : b);
    bool modelPorts(String model, List<String> ports) {
      final wanted = ports.map(ptPortName).toSet();
      return PacketTracerCatalog.instance.devices
          .where((d) => ptIdentity(d.model) == ptIdentity(model))
          .expand((d) => d.variants)
          .any((v) {
            final copper = v.ports
                .where((p) => p.medium == 'copper' && !p.inferred)
                .map((p) => ptPortName(p.name))
                .toSet();
            return copper.containsAll(wanted);
          });
    }

    if (!modelPorts('2911', [gi0, gi1]) ||
        !modelPorts('PC-PT', [fast0]) ||
        !modelPorts('2960-24TT', [gi1, for (var j = 1; j <= 24; j++) fa(j)]) ||
        !modelPorts('2960-24TT', [
          gi1,
          for (var j = 1; j <= maxLeaves; j++) fa(j),
        ])) {
      return null;
    }
    final nodes = <NetNode>[],
        links = <NetLink>[],
        addresses = <InterfaceAddr>[],
        settings = <InterfaceConfig>[],
        routes = <RoutingInstanceConfig>[];
    String ip(int x) => '$base.$x';
    int prefix(int j) => 33 - blocks[j].bitLength;
    void node(String name, String type, String model, String site) => nodes.add(
      NetNode(
        name: name,
        type: type,
        model: model,
        siteId: site,
        exactModel: true,
      ),
    );
    void link(
      String a,
      String ai,
      String b,
      String bi, {
      bool crossover = false,
    }) => links.add(
      NetLink(
        a: a,
        aIf: ai,
        b: b,
        bIf: bi,
        cable: crossover ? 'copper-cross' : 'copper',
        exactPorts: true,
      ),
    );
    void access(String device, String iface) => settings.add(
      InterfaceConfig(
        device: device,
        iface: iface,
        mode: 'access',
        accessVlan: vlan,
      ),
    );
    void address(String node, String iface, int octet, int mask) =>
        addresses.add(
          InterfaceAddr(node: node, iface: iface, ipCidr: '${ip(octet)}/$mask'),
        );
    for (var j = 0; j < 2; j++) {
      final site = j == 0 ? 'North' : 'South',
          router = 'R-$site',
          core = 'SW-$site-Core',
          peer = 1 - j;
      node(router, 'router', '2911', site);
      node(core, 'switch', '2960-24TT', site);
      link(router, gi0, core, gi1);
      access(core, gi1);
      address(router, gi0, offsets[j] + 1, prefix(j));
      address(router, gi1, transit + 1 + j, 30);
      for (var leaf = 0; leaf < leaves[j]; leaf++) {
        final sw = 'SW-$site-Access-${leaf + 1}', parentPort = fa(leaf + 1);
        node(sw, 'switch', '2960-24TT', site);
        link(core, parentPort, sw, gi1, crossover: true);
        access(core, parentPort);
        access(sw, gi1);
        for (
          var index = leaf * 24;
          index < counts[j] && index < (leaf + 1) * 24;
          index++
        ) {
          final host = 'PC-$site-${index + 1}', port = fa(index % 24 + 1);
          node(host, 'pc', 'PC-PT', site);
          link(sw, port, host, fast0);
          access(sw, port);
          address(host, fast0, offsets[j] + index + 2, prefix(j));
        }
      }
      routes.add(
        RoutingInstanceConfig(
          device: router,
          staticRoutes: [
            StaticRouteConfig(
              prefix: ip(offsets[peer]),
              prefixLength: prefix(peer),
              nextHop: ip(transit + 1 + peer),
            ),
          ],
        ),
      );
    }
    link('R-North', gi1, 'R-South', gi1, crossover: true);
    return NetworkIntent(
      projectName: project,
      nodes: nodes,
      links: links,
      addressing: addresses,
      interfaces: settings,
      vlans: [vlan],
      routing: 'static',
      routingInstances: routes,
      notes: const [
        'Each site has its own VLAN broadcast domain. One routed link joins the sites.',
        'Local draft only; no file export or simulator runtime verification.',
      ],
    );
  }
}
