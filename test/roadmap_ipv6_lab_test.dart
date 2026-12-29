import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';

NetworkIntent seed() => NetworkIntent(
  projectName: 'v6',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'R2', type: 'router', model: '2911'),
    NetNode(name: 'R3', type: 'router', model: '2911'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'R2', bIf: 'Gi0/0'),
    NetLink(a: 'R2', aIf: 'Gi0/1', b: 'R3', bIf: 'Gi0/0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.0.1/30'),
  ],
  routing: 'none',
);
DeviceCliSession session(NetworkIntent p, String name) =>
    DeviceCliSession(intent: p, deviceName: name)..handle('enable');
NetworkIntent configure(NetworkIntent p, String n, List<String> cmds) {
  final s = session(p, n)..handle('conf t');
  for (final c in cmds) {
    final reply = s.handle(c);
    expect(reply.lines.where((l) => l.startsWith('%')), isEmpty, reason: c);
  }
  return NetworkIntent.fromJson(s.intent.toJson());
}

NetworkIntent lab() {
  var p = configure(seed(), 'R1', [
    'interface Gi0/0',
    'ipv6 address 2001:db8:a::1/64',
  ]);
  p = configure(p, 'R2', [
    'interface Gi0/0',
    'ipv6 address 2001:db8:a::2/64',
    'exit',
    'interface Gi0/1',
    'ipv6 address 2001:db8:b::1/64',
  ]);
  return configure(p, 'R3', [
    'interface Gi0/0',
    'ipv6 address 2001:db8:b::2/64',
  ]);
}

void main() {
  test('IPv6 table suppresses a static tied with a connected prefix', () {
    final p = configure(lab(), 'R2', [
      'ipv6 route 2001:db8:b::/64 2001:db8:a::1',
      'ipv6 route 2001:db8:b::1/128 2001:db8:a::1',
    ]);
    final r = session(p, 'R2');
    final up = r.handle('show ipv6 route').lines.join('\n');
    expect(up, contains('C  2001:db8:b::/64'));
    expect(up, contains('L  2001:db8:b::1/128'));
    expect(up, isNot(contains('S  2001:db8:b::/64')));
    expect(up, isNot(contains('S  2001:db8:b::1/128')));
    expect(
      r.handle('show ipv6 route 2001:db8:b::2').lines.last,
      startsWith('C  2001:db8:b::/64'),
    );
    final down = session(
      configure(p, 'R2', ['interface Gi0/1', 'shutdown']),
      'R2',
    );
    expect(
      down.handle('show ipv6 route').lines.join('\n'),
      contains('S  2001:db8:b::/64'),
    );
    expect(
      down.handle('show ipv6 route 2001:db8:b::2').lines.last,
      startsWith('S  2001:db8:b::/64'),
    );
  });

  test(
    'a connected route without the matching cabled peer is not no route',
    () {
      final p = configure(lab(), 'R3', [
        'interface Gi0/0',
        'ipv6 address 2001:db8:a::9/64',
      ]);
      final r = session(p, 'R1');
      expect(
        r.handle('show ipv6 route 2001:db8:a::9').lines.join(' '),
        contains('C  2001:db8:a::/64'),
      );
      final failure = r.handle('ping ipv6 2001:db8:a::9').lines.single;
      expect(failure, startsWith('%'));
      expect(failure, contains('selected connected route on R1'));
      expect(failure, contains('no matching active modeled neighbor'));
      expect(
        failure,
        contains('Check the saved link endpoints and IPv6 addresses on R1'),
      );
      expect(failure, isNot(contains('Check show ipv6 route')));
    },
  );

  test('unscoped IPv6 echo cannot verify a link-local endpoint', () {
    NetworkIntent scopedLab({required bool localSource}) {
      final first = localSource ? 'fe80' : '2001:db8:a';
      final second = localSource ? '2001:db8:b' : 'fe80';
      return seed().copyWith(
        addressing: [
          InterfaceAddr(
            node: 'R1',
            iface: 'Gi0/0',
            ipCidr: '10.0.0.1/30',
            ip6Cidr: '$first::1/64',
          ),
          InterfaceAddr(
            node: 'R2',
            iface: 'Gi0/0',
            ipCidr: '',
            ip6Cidr: '$first::2/64',
          ),
          InterfaceAddr(
            node: 'R2',
            iface: 'Gi0/1',
            ipCidr: '',
            ip6Cidr: '$second::3/64',
          ),
          InterfaceAddr(
            node: 'R3',
            iface: 'Gi0/0',
            ipCidr: '',
            ip6Cidr: '$second::4/64',
          ),
        ],
        routingInstances: [
          RoutingInstanceConfig(
            device: 'R1',
            ipv6StaticRoutes: [
              StaticRouteConfig(
                prefix: '$second::4',
                prefixLength: 128,
                nextHop: '$first::2',
              ),
            ],
          ),
          RoutingInstanceConfig(
            device: 'R3',
            ipv6StaticRoutes: [
              StaticRouteConfig(
                prefix: '$first::1',
                prefixLength: 128,
                nextHop: '$second::3',
              ),
            ],
          ),
        ],
      );
    }

    final destination = session(scopedLab(localSource: false), 'R1');
    final falseDestination = destination
        .handle('ping ipv6 fe80::4')
        .lines
        .single;
    expect(falseDestination, startsWith('%'));
    expect(falseDestination, contains('link-local'));
    expect(falseDestination, isNot(contains('show ipv6 route fe80::4')));

    final source = session(scopedLab(localSource: true), 'R1');
    final falseSource = source.handle('ping ipv6 2001:db8:b::4').lines.single;
    expect(falseSource, startsWith('%'));
    expect(falseSource, contains('link-local'));
    expect(falseSource, isNot(contains('show ipv6 route fe80::1')));
    expect(source.handle('ping ipv6 ::1').lines.single, contains('echo reply'));
  });

  test('route help and typing feedback match modeled lookup syntax', () {
    final r = session(lab(), 'R1');
    expect(
      r.handle('sh ipv route ?').lines.join(' '),
      contains('<IPv6-address>'),
    );
    expect(r.handle('sh ipv route 2001:db8:a::1 ?').lines, ['  <cr>']);
    expect(r.handle('sh ipv route fe80::1 ?').lines.single, startsWith('%'));
    expect(r.assess('show ipv6 route').nextWords, contains('<IPv6-address>'));
    expect(r.assess('show ip route').nextWords, contains('<IPv4-address>'));
    for (final valid in [
      'show ipv6 route 2001:db8:a::1',
      'show ip route 10.0.0.1',
      'show ip route connected',
    ]) {
      expect(r.assess(valid).state, CliTyping.valid, reason: valid);
    }
    for (final invalid in [
      'show ipv6 route 2001:db8:a::1/64',
      'show ipv6 route fe80::1',
      'show ipv6 route 2001:db8:a::1 2001:db8:a::2',
      'show ip route 300.0.0.1',
      'show ip route ospf static',
    ]) {
      expect(r.assess(invalid).state, CliTyping.invalid, reason: invalid);
      expect(r.handle(invalid).lines.single, startsWith('%'));
    }
  });

  test('command families stay separate in execution, help and typo hints', () {
    final r = session(lab(), 'R1');
    expect(r.handle('sh ip int br').lines.join(' '), contains('10.0.0.1'));
    expect(
      r.handle('sh ipv int br').lines.join(' '),
      contains('2001:db8:a::1/64'),
    );
    expect(r.handle('show ip int?').lines, hasLength(1));
    expect(r.handle('show ipv6 int?').lines.single, contains('interface'));
    expect(r.assess('sh ipv int br').state, CliTyping.valid);
    expect(r.assess('show ipv6 rouet').suggestions.map((s) => s.command), [
      'show ipv6 route',
    ]);
    r.handle('conf t');
    final typo = r.assess('ip adress 10.0.0.1 255.255.255.0');
    expect(typo.state, CliTyping.invalid);
    expect(typo.suggestions.single.command, 'ip address <ip> <mask>');
    expect(typo.suggestions.single.description, contains('interface <name>'));
    r.handle('interface gi0/0');
    expect(r.assess('no').nextWords, isNot(contains('ipv6')));
    expect(r.assess('no ').nextWords, contains('ipv6'));
    expect(r.assess('no ipv').nextWords, ['ipv6']);
    expect(r.assess('no ipv6').nextWords, ['address']);
  });

  test('IPv6 /64s are saved, inspected, and reached over one modeled link', () {
    final p = lab();
    final r = session(p, 'R1');
    expect(p.addressing.first.ipCidr, '10.0.0.1/30');
    expect(
      r.handle('show ipv6 interface brief').lines.join(' '),
      contains('2001:db8:a::1/64'),
    );
    expect(
      r.handle('show ipv6 route').lines.join(' '),
      contains('2001:db8:a::/64'),
    );
    expect(
      r.handle('show running-config').lines.join(' '),
      contains('ipv6 address 2001:db8:a::1/64'),
    );
    expect(
      r.handle('ping 2001:db8:a::2').lines.join(' '),
      contains('echo reply from'),
    );
    expect(
      r.handle('ping ipv6 2001:db8:b::2').lines.join(' '),
      contains('not verified'),
    );
    expect(
      r.handle('ping 2001:db8:a::f').lines.join(' '),
      contains('unknown or ambiguous'),
    );
  });
  test(
    'routed IPv6 echo needs both routes; shuts and route deletion withdraw reachability',
    () {
      var p = configure(lab(), 'R1', [
        'ipv6 route 2001:db8:b::/64 2001:db8:a::2',
      ]);
      expect(
        session(p, 'R1').handle('ping ipv6 2001:db8:b::2').lines.join(' '),
        contains('return path'),
      );
      p = configure(p, 'R3', ['ipv6 route 2001:db8:a::/64 2001:db8:b::1']);
      expect(
        session(p, 'R1').handle('ping ipv6 2001:db8:b::2').lines.join(' '),
        contains('paths verified'),
      );
      expect(
        session(p, 'R1').handle('show ipv6 route').lines.join(' '),
        contains('S  2001:db8:b::/64'),
      );
      expect(
        CiscoAdapter.render(p)['R1'],
        contains('ipv6 route 2001:db8:b::/64 2001:db8:a::2'),
      );
      final down = configure(p, 'R2', ['interface Gi0/0', 'shutdown']);
      expect(
        session(down, 'R1').handle('show ipv6 route').lines.join(' '),
        isNot(contains('S  ')),
      );
      p = configure(p, 'R1', ['no ipv6 route 2001:db8:b::/64 2001:db8:a::2']);
      expect(
        session(p, 'R1').handle('ping 2001:db8:b::2').lines.join(' '),
        contains('not verified'),
      );
    },
  );
  test('IPv6 exact lookup and ping agree on a more-specific static route', () {
    final p = configure(lab(), 'R2', [
      'ipv6 route 2001:db8:a::1/128 2001:db8:b::2',
    ]);
    final r = session(p, 'R2');
    expect(
      r.handle('show ipv6 route 2001:DB8:A::1').lines.join(' '),
      contains('S  2001:db8:a::1/128 [1/0] via 2001:db8:b::2'),
    );
    expect(
      r.handle('ping ipv6 2001:db8:a::1').lines.join(' '),
      contains('not verified'),
    );
    expect(
      r.handle('show ipv6 route 2001:db8:b::2').lines.join(' '),
      contains('C  2001:db8:b::/64 on Gi0/1'),
    );
    expect(
      r.handle('ping ipv6 2001:db8:b::2').lines.join(' '),
      contains('echo reply'),
    );
    expect(r.handle('show ipv6 route fe80::1').lines.single, startsWith('%'));
  });

  test('IPv6 failed return names the actual echo source and lookup router', () {
    final plan = configure(lab(), 'R1', [
      'ipv6 route 2001:db8:b::/64 2001:db8:a::2',
    ]);
    final text = session(
      plan,
      'R1',
    ).handle('ping ipv6 2001:db8:b::2').lines.join(' ');
    expect(text, contains('return path'));
    expect(text, contains('show ipv6 route 2001:db8:a::1 on R3'));
    expect(text, isNot(contains('show ipv6 route 2001:db8:b::2 on R3')));
  });

  test(
    'IPv6 loop reports the accepted modeled hops instead of a guessed cause',
    () {
      var plan = configure(lab(), 'R1', [
        'ipv6 route 2001:db8:b::/64 2001:db8:a::2',
      ]);
      plan = configure(plan, 'R2', [
        'ipv6 route 2001:db8:b::2/128 2001:db8:a::1',
      ]);
      final forward = session(
        plan,
        'R1',
      ).handle('ping ipv6 2001:db8:b::2').lines.join(' ');
      expect(forward, contains('routing loop (R1 -> R2 -> R1)'));
      expect(forward, contains('show ipv6 route 2001:db8:b::2 on R1'));
      expect(forward, isNot(contains('paths verified')));
    },
  );

  test(
    'invalid IPv6 inputs and dual-stack changes do not damage another address family',
    () {
      final s = session(lab(), 'R1')
        ..handle('conf t')
        ..handle('interface Gi0/0');
      expect(s.handle('ipv6 address 2001:db8::1/129').updatedIntent, isNull);
      expect(s.handle('ipv6 address 2001:db8:a::2/64').updatedIntent, isNull);
      final v6only = s.handle('no ip address').updatedIntent!;
      expect(v6only.addressing.first.ip6Cidr, '2001:db8:a::1/64');
      s.handle('ip address 10.0.0.1 255.255.255.252');
      final v4only = s.handle('no ipv6 address').updatedIntent!;
      expect(v4only.addressing.first.ipCidr, '10.0.0.1/30');
      expect(v4only.addressing.first.ip6Cidr, isNull);
    },
  );
}
