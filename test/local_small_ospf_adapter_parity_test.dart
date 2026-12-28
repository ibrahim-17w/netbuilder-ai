import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/small_ospf_triangle_lab.dart';

void main() {
  const q =
      'Draft a local OSPF triangle: site A has 7 wired PCs, site B has 10 wired PCs, site C has 14 wired PCs, one 2960-24TT and one 2911 per site, use 192.168.91.0/24, three routed /30 Ethernet links, static IPv4 hosts, OSPF area 0, no export.';
  test('ordinary in-memory OSPF triangle adapter parity', () {
    final plan = SmallOspfTriangleLab.draft('OspfParity', q)!;
    final p = NetworkIntent.fromJson(
      jsonDecode(jsonEncode(plan.toJson(includeSecrets: false))),
    );
    final payload = PacketTracerAdapter.autopilotPlan(p);
    final steps = (payload['steps'] as List).cast<Map>();
    final nodes =
        steps.singleWhere((e) => e['action'] == 'create_nodes')['nodes']
            as List;
    final links =
        steps.singleWhere((e) => e['action'] == 'create_links')['links']
            as List;
    final cli =
        steps.singleWhere((e) => e['action'] == 'paste_cli')['configs'] as Map;
    expect(nodes, hasLength(37));
    expect(links, hasLength(37));
    final site = {for (final n in nodes) n['name']: n['siteId']};
    final expected = [
      ('R-A', '192.168.91.33', '192.168.91.65', '192.168.91.74'),
      ('R-B', '192.168.91.49', '192.168.91.69', '192.168.91.66'),
      ('R-C', '192.168.91.1', '192.168.91.73', '192.168.91.70'),
    ];
    final transit = links.where((l) => site[l['a']] != site[l['b']]).toList();
    expect(transit.map((l) => (l['a'], l['b'])).toSet(), {
      ('R-A', 'R-B'),
      ('R-B', 'R-C'),
      ('R-C', 'R-A'),
    });
    expect(transit.every((l) => l['cable'] == 'copper-cross'), isTrue);
    for (final (id, local, edgeA, edgeB) in expected) {
      final router = cli[id] as String;
      expect(router, contains('router ospf 1'));
      for (final h in [local, edgeA, edgeB]) {
        expect(router, contains('network $h 0.0.0.0 area 0'));
      }
      expect(router, contains('ip address $edgeA 255.255.255.252'));
      expect(router, contains('ip address $edgeB 255.255.255.252'));
    }
    for (final pc in p.nodes.where((n) => n.type == 'pc')) {
      final settings = PacketTracerAdapter.pcIpConfig(p, pc.name);
      final last = {'A': '33', 'B': '49', 'C': '1'}[pc.siteId]!;
      expect(settings['gw'], '192.168.91.$last');
      expect(
        settings['mask'],
        pc.siteId == 'C' ? '255.255.255.224' : '255.255.255.240',
      );
    }
    expect(
      SmallOspfTriangleLab.draft(
        'OspfParity',
        q.replaceFirst('no export', 'export now'),
      ),
      isNull,
    );
  });
}
