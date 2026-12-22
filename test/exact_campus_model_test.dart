import 'package:flutter_test/flutter_test.dart';
import 'support/exact_campus_review.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/packet_tracer/brief_reader.dart';

const _exportCampus1 =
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
void main() {
  test('campus quantity lines are not negative counts or hardware names', () {
    final parsed = PtBriefRequest.read(_exportCampus1).apply(
      const NetworkIntent(
        projectName: 'Campus',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SW1', type: 'switch'),
        ],
      ),
    );
    expect(
      parsed.nodes.every((n) => !n.name.contains('per department')),
      isTrue,
    );
    for (final (text, shouldBeNegative) in [
      ('Build a network:\n- 2 routers\n- 2 PCs', false),
      ('Build a network with -2 routers', true),
    ]) {
      final reply = OfflineAssistantService.reply(
        rawText: text,
        normalized: text,
        target: 'packet-tracer',
      );
      expect(
        reply.text.contains('device count cannot be negative'),
        shouldBeNegative,
      );
    }
  });
  test(
    '111-device campus model proves exact one-arm routes only with both explicit tags',
    () {
      final plan = ExactCampusReview.model(_exportCampus1)!;
      expect(plan.nodes, hasLength(111));
      expect(plan.links, hasLength(110));
      expect(plan.nodes.map((node) => node.siteId).toSet(), {'Campus'});
      expect(
        plan.addressing.where((a) => a.iface.endsWith('.40')).single.ipCidr,
        '192.168.40.1/28',
      );
      expect(ExactCampusReview.validate(plan), isEmpty);
      final withoutServerTag = plan.copyWith(
        interfaces: [
          for (final row in plan.interfaces)
            if (row.device == 'Engineering-SW1' && row.iface == 'g0/1')
              row.copyWith(trunkAllowedVlans: const [10])
            else
              row,
        ],
      );
      expect(
        ExactCampusReview.validate(withoutServerTag),
        containsAll([
          'No modeled proof for Engineering-PC1 to DHCP1.',
          'No modeled proof for Engineering-PC1 to DNSWEB1.',
        ]),
      );
      expect(
        ExactCampusReview.model('$_exportCampus1\nUse OSPF area 1 instead.'),
        isNull,
      );
    },
  );
}
