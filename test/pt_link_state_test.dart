import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/protocol_state.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

void main() {
  const plan = NetworkIntent(
    projectName: 'lab',
    nodes: [
      NetNode(name: 'R1', type: 'router'),
      NetNode(name: 'SW1', type: 'switch'),
      NetNode(name: 'PC1', type: 'pc'),
      NetNode(name: 'SRV1', type: 'server'),
    ],
    links: [
      NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Gi0/1'),
      NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'PC1', bIf: 'Fa0'),
      NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'SRV1', bIf: 'Fa0'),
    ],
    addressing: [
      InterfaceAddr(
        node: 'R1',
        iface: 'GigabitEthernet0/0',
        ipCidr: '192.168.1.1/24',
      ),
      InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.1.10/24'),
    ],
  );
  const routerLink = NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Gi0/1');

  test('addressed router end is up, shorthand matches long name', () {
    expect(
      ptLinkEndState(intent: plan, link: routerLink, isA: true),
      PtLinkEndState.up,
    );
  });

  test('unaddressed router end is down, switch end makes no claim', () {
    expect(
      ptLinkEndState(intent: plan, link: routerLink, isA: false),
      PtLinkEndState.unknown,
    );
    const bare = NetworkIntent(
      projectName: 'bare',
      nodes: [NetNode(name: 'R9', type: 'router')],
    );
    const bareLink = NetLink(a: 'R9', aIf: 'Gi0/1', b: 'SW1', bIf: 'Gi0/1');
    expect(
      ptLinkEndState(intent: bare, link: bareLink, isA: true),
      PtLinkEndState.down,
    );
  });

  test('observed shutdown overrides addressed', () {
    expect(
      ptLinkEndState(
        intent: plan,
        link: routerLink,
        isA: true,
        downIfaces: {('R1', 'GigabitEthernet0/0')},
      ),
      PtLinkEndState.down,
    );
  });

  test('addressed host is up; unaddressed host makes no claim (DHCP)', () {
    final links = plan.links;
    expect(
      ptLinkEndState(intent: plan, link: links[1], isA: false),
      PtLinkEndState.up,
    );
    expect(
      ptLinkEndState(intent: plan, link: links[2], isA: false),
      PtLinkEndState.unknown,
    );
  });

  test('STP alternate reads blocked; power and OSPF-down override', () {
    expect(
      ptLinkEndState(
        intent: plan,
        link: routerLink,
        isA: true,
        stpRoles: {('R1', 'Gi0/0'): StpPortRole.alternate},
      ),
      PtLinkEndState.blocked,
    );
    expect(
      ptLinkEndState(
        intent: plan,
        link: routerLink,
        isA: true,
        poweredOffNodes: {'R1'},
        stpRoles: {('R1', 'Gi0/0'): StpPortRole.alternate},
      ),
      PtLinkEndState.down,
    );
    expect(
      ptLinkEndState(
        intent: plan,
        link: routerLink,
        isA: true,
        ospfAdjacency: {('R1', 'Gi0/0'): OspfAdjacency.down},
      ),
      PtLinkEndState.down,
    );
  });

  test('wireless clients associate with the nearest AP only', () {
    const wireless = NetworkIntent(
      projectName: 'wifi',
      nodes: [
        NetNode(name: 'AP1', type: 'wireless'),
        NetNode(name: 'PC1', type: 'pc'),
        NetNode(name: 'PC2', type: 'pc'),
        NetNode(name: 'SW1', type: 'switch'),
      ],
    );
    final positions = {
      'AP1': const Offset(0, 0),
      'PC1': const Offset(100, 0),
      'PC2': const Offset(900, 0),
      'SW1': const Offset(40, 0),
    };
    expect(ptWirelessAssociations(wireless, positions), [('AP1', 'PC1')]);
    expect(
      ptWirelessAssociations(plan, const {
        'R1': Offset.zero,
        'SW1': Offset(50, 0),
        'PC1': Offset(90, 0),
        'SRV1': Offset(130, 0),
      }),
      isEmpty,
      reason: 'no AP in the lab, no associations',
    );
  });

  test('glyph kinds for the extended device set', () {
    expect(ptGlyphKind('laptop'), PtGlyphKind.laptop);
    expect(ptGlyphKind('printer'), PtGlyphKind.printer);
    expect(ptGlyphKind('ip phone'), PtGlyphKind.phone);
    expect(ptGlyphKind('hub'), PtGlyphKind.hub);
    expect(ptGlyphKind('bridge'), PtGlyphKind.hub);
    expect(ptGlyphKind('router'), PtGlyphKind.router);
    expect(ptGlyphKind('mystery-box'), PtGlyphKind.box);
  });
}
