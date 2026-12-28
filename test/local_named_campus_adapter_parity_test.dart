import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/two_building_campus_lab.dart';

void main() {
  const en =
      'Draft a two-building campus lab: building "Cedar" has 5 wired PCs on VLAN 220, building "Cedar Annex" has 7 wired PCs on VLAN 210, reserve 3 extra seats for building "Cedar Annex", use one 2960-24TT and one 2911 per building, use 192.168.78.0/24, one routed /30 Ethernet link, static IPv4 and static routes, no export.';
  const ar =
      'جهّز مسودة مختبر لمبنيين: بمبنى "القاعات ٢" ٥ كمبويتر سلكي على VLAN ٢٢٠، وبمبنى "المكتبة" ٧ كمبيوتر سلكي على VLAN ٢١٠، واحجز ٣ مقاعد زيادة بمبنى "المكتبة"، بكل مبنى سويتش 2960-24TT وراوتر 2911، استخدم ١٩٢.١٦٨.٧٨.٠/٢٤، ووصلة Ethernet موجهة وحدة /٣٠، عناوين IPv4 ومسارات ثابتة، بلا تصدير.';
  for (final (q, left, right) in [
    (en, 'Cedar Annex', 'Cedar'),
    (ar, 'المكتبة', 'القاعات ٢'),
  ]) {
    test('named campus ordinary in-memory adapter parity: $left', () {
      final saved = TwoBuildingCampusLab.draft('IsolatedLab', q)!;
      final plan = NetworkIntent.fromJson(
        jsonDecode(jsonEncode(saved.toJson(includeSecrets: false))),
      );
      final config = PacketTracerAdapter.deviceConfigs(plan);
      final payload = PacketTracerAdapter.autopilotPlan(plan);
      final steps = (payload['steps'] as List).cast<Map>();
      final nodes =
          steps.singleWhere((e) => e['action'] == 'create_nodes')['nodes']
              as List;
      final links =
          steps.singleWhere((e) => e['action'] == 'create_links')['links']
              as List;
      final inline =
          steps.singleWhere((e) => e['action'] == 'paste_cli')['configs']
              as Map;
      expect(nodes.length, 16);
      expect(
        nodes.where((e) => e['siteId'] == left && e['type'] == 'pc'),
        hasLength(7),
      );
      expect(
        nodes.where((e) => e['siteId'] == right && e['type'] == 'pc'),
        hasLength(5),
      );
      expect(links.length, 15);
      final transit = links.singleWhere(
        (e) => e['a'] == 'R-A' && e['b'] == 'R-B',
      );
      expect(transit['cable'], 'copper-cross');
      expect(transit['aIf'], 'GigabitEthernet0/1');
      expect(transit['bIf'], 'GigabitEthernet0/1');
      expect(
        config['R-A'],
        contains('ip route 192.168.78.16 255.255.255.248 192.168.78.26'),
      );
      expect(
        config['R-B'],
        contains('ip route 192.168.78.0 255.255.255.240 192.168.78.25'),
      );
      expect(config['SW-A'], contains('switchport access vlan 210'));
      expect(config['SW-B'], contains('switchport access vlan 220'));
      for (final id in ['R-A', 'R-B', 'SW-A', 'SW-B']) {
        expect(inline[id], config[id]);
      }
      for (final pc in plan.nodes.where((n) => n.type == 'pc')) {
        final v = PacketTracerAdapter.pcIpConfig(plan, pc.name);
        expect(v['gw'], pc.siteId == left ? '192.168.78.1' : '192.168.78.17');
        expect(
          v['mask'],
          pc.siteId == left ? '255.255.255.240' : '255.255.255.248',
        );
      }
    });
  }
}
