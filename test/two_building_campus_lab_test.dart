import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/two_building_campus_lab.dart';

void main() {
  const sample =
      'Draft a two-building campus lab: North has 4 wired PCs on VLAN 22, South has 15 wired PCs on VLAN 44, reserve 1 extra North seats, use one 2960-24TT and one 2911 per building, use 192.168.88.0/24, one routed /30 Ethernet link, static IPv4 and static routes, no export.';
  test('larger south LAN is allocated first; narrow brief controls', () {
    final p = TwoBuildingCampusLab.draft('Lab', sample)!;
    expect(p.nodes.where((e) => e.type == 'pc'), hasLength(19));
    expect(p.links, hasLength(22));
    expect(
      p.addressing.where((e) => e.node == 'R-South').map((e) => e.ipCidr),
      containsAll(['192.168.88.1/27', '192.168.88.42/30']),
    );
    expect(
      p.addressing.where((e) => e.node == 'R-North').map((e) => e.ipCidr),
      containsAll(['192.168.88.33/29', '192.168.88.41/30']),
    );
    final cli = PacketTracerAdapter.deviceConfigs(p);
    expect(
      cli['R-North'],
      contains('ip route 192.168.88.0 255.255.255.224 192.168.88.42'),
    );
    expect(
      cli['R-South'],
      contains('ip route 192.168.88.32 255.255.255.248 192.168.88.41'),
    );
    expect(cli['SW-North'], contains('switchport access vlan 22'));
    expect(cli['SW-South'], contains('switchport access vlan 44'));
    expect(
      PacketTracerAdapter.pcIpConfig(p, 'PC-South-15')['gw'],
      '192.168.88.1',
    );
    expect(
      TwoBuildingCampusLab.draft(
        'Lab',
        sample.replaceFirst('VLAN 44', 'VLAN 22'),
      ),
      isNull,
    );
    expect(
      TwoBuildingCampusLab.draft(
        'Lab',
        sample.replaceFirst('no export', 'export now'),
      ),
      isNull,
    );
    expect(
      TwoBuildingCampusLab.draft('Lab', '$sample Install DHCP too.'),
      isNull,
    );
  });
}
