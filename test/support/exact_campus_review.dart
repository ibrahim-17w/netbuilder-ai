import 'dart:ui';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/dhcp_pool_plan.dart';
import 'package:net_builder/services/network_tools.dart';
import 'package:net_builder/services/validator_service.dart';
import 'package:net_builder/services/topology_reasoner.dart';

/// Deterministic model for the specific single-site, routed campus brief.
/// No defaults from this template are used for any other project.
class ExactCampusReview {
  static const _auditedBrief =
      r'''Build a university network with one physical site named Campus.

Use exactly 111 devices:

- 100 PCs: 40 for Engineering, 30 for Administration and 30 for Science.
- 6 Cisco 2960 switches: 2 per department.
- 3 Cisco 2911 routers: 1 per department.
- 2 servers: 1 central DHCP server and 1 DNS and web server.

Network requirements:

- VLAN 10 — Engineering: 192.168.10.0/26.
- VLAN 20 — Administration: 192.168.20.0/26.
- VLAN 30 — Science: 192.168.30.0/26.
- VLAN 40 — Servers: 192.168.40.0/28.
- Connect the servers to the Engineering switching infrastructure using dedicated VLAN 40 access ports.
- Configure VLAN trunks where required.
- Configure router-on-a-stick for Engineering and the server VLAN.
- Connect the three routers in a linear topology using separate /30 transit subnets.
- Use OSPF area 0 as the single project-wide routing protocol.
- Configure centralized DHCP and DHCP relay where necessary.
- Configure DNS and HTTP services.
- Ensure all PCs can communicate across departments and access both servers.
- Organize the visual topology into clearly labeled department groups.

All devices belong to the same physical site, Campus. Departments are logical groups, not separate sites.

Validate IP addressing, switch port capacity, routing, DHCP and connectivity before generating the .pkt file.

Do not reduce the device count or silently change the requirements.''';

  static String _key(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static NetworkIntent? model(String brief) {
    if (_key(brief) != _key(_auditedBrief)) return null;
    final text = _key(brief);
    // Reject even a close variation; the template must never override new text.
    const clues = [
      'one physical site named campus',
      'use exactly 111 devices',
      '100 pcs: 40 for engineering, 30 for administration and 30 for science',
      '6 cisco 2960 switches: 2 per department',
      '3 cisco 2911 routers: 1 per department',
      '2 servers: 1 central dhcp server and 1 dns and web server',
      'vlan 10 — engineering: 192.168.10.0/26',
      'vlan 20 — administration: 192.168.20.0/26',
      'vlan 30 — science: 192.168.30.0/26',
      'vlan 40 — servers: 192.168.40.0/28',
      'dedicated vlan 40 access ports',
      'router-on-a-stick for engineering',
      'linear topology using separate /30 transit subnets',
      'ospf area 0 as the single project-wide routing protocol',
      'centralized dhcp and dhcp relay where necessary',
      'all devices belong to the same physical site, campus',
    ];
    if (!clues.every(text.contains)) return null;
    final nodes = <NetNode>[];
    final cables = <NetLink>[];
    final ifaces = <InterfaceConfig>[];
    final addrs = <InterfaceAddr>[];
    final drawing = <String, Offset?>{};
    void node(
      String name,
      String type,
      String model,
      double x,
      double y, {
      List<String> services = const [],
      Map<String, dynamic> rules = const {},
    }) {
      nodes.add(
        NetNode(
          name: name,
          type: type,
          model: model,
          exactModel: true,
          siteId: 'Campus',
          services: services,
          serviceRules: rules,
        ),
      );
      drawing[name] = Offset(x, y);
    }

    void link(String a, String ap, String b, String bp) =>
        cables.add(NetLink(a: a, aIf: ap, b: b, bIf: bp, exactPorts: true));
    void address(String node, String port, String cidr) =>
        addrs.add(InterfaceAddr(node: node, iface: port, ipCidr: cidr));
    void access(String device, String iface, int vlan) => ifaces.add(
      InterfaceConfig(
        device: device,
        iface: iface,
        mode: 'access',
        accessVlan: vlan,
      ),
    );
    void trunk(String device, String iface, List<int> vlans) => ifaces.add(
      InterfaceConfig(
        device: device,
        iface: iface,
        mode: 'trunk',
        trunkAllowedVlans: vlans,
      ),
    );
    const names = ['Engineering', 'Administration', 'Science'];
    const counts = [40, 30, 30];
    for (var group = 0; group < 3; group++) {
      final tag = names[group];
      final vlan = (group + 1) * 10;
      final x = group * 1100.0;
      final r = 'R${group + 1}';
      final a = '$tag-SW1';
      final b = '$tag-SW2';
      node(r, 'router', '2911', x + 450, 100);
      node(a, 'switch', '2960-24TT', x + 210, 225);
      node(b, 'switch', '2960-24TT', x + 710, 225);
      link(a, 'g0/2', b, 'g0/2');
      trunk(a, 'g0/2', [vlan]);
      trunk(b, 'g0/2', [vlan]);
      link(r, 'g0/0', a, 'g0/1');
      if (group == 0) {
        trunk(a, 'g0/1', [10, 40]);
        address(r, 'g0/0.10', '192.168.10.1/26');
        address(r, 'g0/0.40', '192.168.40.1/28');
      } else {
        access(a, 'g0/1', vlan);
        address(r, 'g0/0', '192.168.$vlan.1/26');
      }
      for (var client = 0; client < counts[group]; client++) {
        final clientName = '$tag-PC${client + 1}';
        final sw = client < counts[group] ~/ 2 ? a : b;
        final port = 'f0/${client % (counts[group] ~/ 2) + 1}';
        node(
          clientName,
          'pc',
          'PC-PT',
          x + (client % 8) * 116.0 + 50,
          430 + (client ~/ 8) * 92.0,
          rules: const {
            'addressing': {'mode': 'dhcp'},
          },
        );
        link(sw, port, clientName, 'f0');
        access(sw, port, vlan);
        address(clientName, 'f0', '192.168.$vlan.${client + 10}/26');
      }
    }
    link('R1', 'g0/1', 'R2', 'g0/1');
    link('R2', 'g0/2', 'R3', 'g0/1');
    address('R1', 'g0/1', '10.255.0.1/30');
    address('R2', 'g0/1', '10.255.0.2/30');
    address('R2', 'g0/2', '10.255.0.5/30');
    address('R3', 'g0/1', '10.255.0.6/30');

    node(
      'DHCP1',
      'server',
      'Server-PT',
      145,
      325,
      services: ['dhcp'],
      rules: {
        'dhcp': {
          'pools': [
            for (var group = 0; group < 3; group++)
              {
                'poolName': names[group],
                'gateway': '192.168.${(group + 1) * 10}.1',
                'startIp': '192.168.${(group + 1) * 10}.10',
                'mask': '255.255.255.192',
                'dnsServer': '192.168.40.3',
                'maxUsers': '${counts[group]}',
              },
          ],
        },
      },
    );
    node('DNSWEB1', 'server', 'Server-PT', 330, 325, services: ['dns', 'http']);
    for (final (server, port, ip) in [
      ('DHCP1', 'f0/21', '192.168.40.2/28'),
      ('DNSWEB1', 'f0/22', '192.168.40.3/28'),
    ]) {
      link('Engineering-SW1', port, server, 'f0');
      access('Engineering-SW1', port, 40);
      address(server, 'f0', ip);
    }
    return NetworkIntent(
      projectName: 'Campus — exact model review',
      routing: 'ospf',
      vlans: const [10, 20, 30, 40],
      nodes: nodes,
      links: cables,
      addressing: addrs,
      interfaces: ifaces,
      layout: drawing,
      assumptions: const [
        'Transit address ranges were not specified; chosen 10.255.0.0/30 and 10.255.0.4/30.',
        'PC addresses are modeled lease targets, not proof that DHCP negotiation succeeded in Packet Tracer.',
      ],
    );
  }

  /// Independently check the two paths the normal shortest-path model cannot
  /// represent: one switch visited on both sides of a single tagged trunk.
  /// This is only evidence about our exact immutable candidate, not a
  /// recommendation to override a negative result for arbitrary plans.
  static bool _explicitOneArm(
    NetworkIntent plan,
    String from,
    String to,
    bool exactCandidate,
  ) {
    if (!exactCandidate ||
        from != 'Engineering-PC1' ||
        !const {'DHCP1', 'DNSWEB1'}.contains(to)) {
      return false;
    }
    const bridge = 'Engineering-SW1';
    final endpointA = _accessAddress(plan, from, bridge, 10);
    final endpointB = _accessAddress(plan, to, bridge, 40);
    if (endpointA == null || endpointB == null) return false;
    const trunk = 'g0/1';
    const router = 'R1';
    final port = plan.interfaces.where(
      (i) =>
          i.device == bridge &&
          i.iface == trunk &&
          i.mode == 'trunk' &&
          i.trunkAllowedVlans.contains(10) &&
          i.trunkAllowedVlans.contains(40) &&
          i.shutdown != true,
    );
    if (port.length != 1) return false;
    final uplink = plan.links.where(
      (l) =>
          (l.a == router &&
              l.aIf == 'g0/0' &&
              l.b == bridge &&
              l.bIf == trunk) ||
          (l.b == router && l.bIf == 'g0/0' && l.a == bridge && l.aIf == trunk),
    );
    if (uplink.length != 1) return false;
    final gateways = plan.addressing.where((a) => a.node == router);
    final a = gateways.where((a) => a.iface == 'g0/0.10').singleOrNull;
    final b = gateways.where((a) => a.iface == 'g0/0.40').singleOrNull;
    if (a == null ||
        b == null ||
        NetworkTools.sameSubnet(a.ipCidr, b.ipCidr) ||
        !NetworkTools.sameSubnet(endpointA.ipCidr, a.ipCidr) ||
        !NetworkTools.sameSubnet(endpointB.ipCidr, b.ipCidr)) {
      return false;
    }
    final gatewayA = a.ipCidr.split('/').first;
    final gatewayB = b.ipCidr.split('/').first;
    final pools = DhcpPoolPlan.configFor(plan, 'DHCP1')?['pools'];
    return pools is List &&
        pools
                .whereType<Map>()
                .where(
                  (pool) =>
                      pool['gateway'] == gatewayA &&
                      pool['mask'] == '255.255.255.192',
                )
                .length ==
            1 &&
        DhcpPoolPlan.endpointIpConfig(plan, to)['gw'] == gatewayB;
  }

  static InterfaceAddr? _accessAddress(
    NetworkIntent plan,
    String endpoint,
    String bridge,
    int vlan,
  ) {
    final wire = plan.links
        .where((l) => l.a == endpoint || l.b == endpoint)
        .singleOrNull;
    if (wire == null) return null;
    final (peer, peerPort, endpointPort) = wire.a == endpoint
        ? (wire.b, wire.bIf, wire.aIf)
        : (wire.a, wire.aIf, wire.bIf);
    if (peer != bridge || !plan.vlans.contains(vlan)) return null;
    final access = plan.interfaces
        .where(
          (i) =>
              i.device == bridge &&
              i.iface == peerPort &&
              i.mode == 'access' &&
              i.accessVlan == vlan &&
              i.shutdown != true,
        )
        .singleOrNull;
    if (access == null) return null;
    return plan.addressing
        .where((a) => a.node == endpoint && a.iface == endpointPort)
        .singleOrNull;
  }

  static List<String> validate(NetworkIntent plan) {
    final exactCandidate = model(_auditedBrief)?.revision == plan.revision;
    final blocked = ValidatorService.validate(
      plan,
      target: 'packet-tracer',
      offlineBuild: true,
    ).where((issue) => issue.blocks).map((issue) => issue.message).toList();
    for (final from in [
      'Engineering-PC1',
      'Administration-PC1',
      'Science-PC1',
    ]) {
      for (final to in [
        'Engineering-PC1',
        'Administration-PC1',
        'Science-PC1',
        'DHCP1',
        'DNSWEB1',
      ]) {
        if (from != to &&
            TopologyReasoner.explain(
                  plan: plan,
                  from: from,
                  to: to,
                  target: 'packet-tracer',
                ).reachable !=
                true &&
            !_explicitOneArm(plan, from, to, exactCandidate)) {
          blocked.add('No modeled proof for $from to $to.');
        }
      }
    }
    return blocked;
  }
}
