import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/multi_vendor_reader.dart';

void main() {
  test(
    'Linux ip addr keeps admin state, carrier and addresses on the right device',
    () {
      final r = MultiVendorReader.analyze('''
2: enp1s0: <NO-CARRIER,BROADCAST,MULTICAST,UP> mtu 1500 state DOWN
    link/ether 02:aa:bb:cc:dd:01 brd ff:ff:ff:ff:ff:ff
    inet 169.254.12.4/16 scope link enp1s0
3: tun0: <POINTOPOINT,UP,LOWER_UP> mtu 1400 state UNKNOWN
    inet 192.0.2.25/24 scope global tun0
    inet6 2001:db8::25/64 scope global tentative
''')!;
      final text = r.findings.join('\n');
      expect(r.command, 'ip addr');
      expect(
        text,
        contains('enp1s0: administratively enabled; operational state DOWN'),
      );
      expect(text, contains('enp1s0: no carrier reported'));
      expect(text, contains('enp1s0: IPv4 169.254.12.4/16'));
      expect(text, contains('tun0: IPv6 2001:db8::25/64'));
      expect(text, contains('tentative'));
      expect(text, isNot(contains('DHCP lease failed')));
      expect(r.factTags, isNot(contains('apipa_169')));
      expect(r.arabicFindings!.join(' '), contains('الحالة التشغيلية'));
    },
  );

  test(
    'Linux ip rule orders custom selectors without claiming a selected path',
    () {
      final r = MultiVendorReader.analyze('''
host# ip -6 rule show
32766: from all lookup main
100: from 2001:db8:1::/64 lookup 100
200: from all fwmark 0x20/0xff lookup 220
0: from all lookup local
''')!;
      final text = r.findings.join('\n');
      expect(r.command, 'ip -6 rule show');
      expect(text, contains('ascending priority'));
      expect(text.indexOf('100:'), lessThan(text.indexOf('200:')));
      expect(text, contains('does not prove which rule handled a packet'));
      expect(
        r.nextCommands,
        contains('ip -6 route get <destination> from <source>'),
      );
      expect(r.factTags, isEmpty);
    },
  );

  test(
    'Linux ip rule flags terminal actions and will not invent rule ordering',
    () {
      final r = MultiVendorReader.analyze('''
100: from 10.8.0.0/24 blackhole
100: from all lookup 200
32766: from all lookup main
''')!;
      final text = r.findings.join(' ');
      expect(text, contains('shared priority'));
      expect(text, contains('discard action if matched'));
      expect(text, isNot(contains('traffic was dropped')));
      expect(
        MultiVendorReader.analyze(
          '100: from the beginning lookup that reference',
        ),
        isNull,
      );
    },
  );

  test('Linux route evidence recognizes link defaults and scoped lookup', () {
    final dev = MultiVendorReader.analyze('''
host# ip route show
default dev ppp0 scope link
192.0.2.0/24 dev eth0 proto kernel
''')!;
    expect(dev.findings.join(' '), contains('device-only default'));
    expect(dev.factTags, isNot(contains('no_default_route')));
    expect(
      dev.nextCommands,
      contains('ip route get <destination> from <source>'),
    );
    final get = MultiVendorReader.analyze('''
host# ip -6 route get 2001:db8::5 from 2001:db8:1::7
2001:db8::5 from 2001:db8:1::7 via fe80::1 dev eth0 src 2001:db8:1::7
''')!;
    expect(get.command, 'ip -6 route get');
    expect(
      get.findings.join(' '),
      contains('only for that destination and policy context'),
    );
    expect(get.factTags, isNot(contains('no_default_route')));
  });

  test(
    'Linux discard and multi-table defaults are not forwarding verdicts',
    () {
      final discard = MultiVendorReader.analyze('''
host# ip route show table 100
blackhole default proto static
198.51.100.0/24 dev eth0
''')!;
      expect(
        discard.findings.join(' '),
        contains('discard or policy fallback'),
      );
      expect(
        discard.findings.join(' '),
        isNot(contains('device-only default')),
      );
      final mixed = MultiVendorReader.analyze('''
host# ip route show table all
default via 192.0.2.1 dev eth0 table 100
blackhole default table 200
''')!;
      expect(mixed.findings.join(' '), contains('multiple routing tables'));
      expect(mixed.findings.join(' '), isNot(contains('selected route')));
    },
  );

  test('reads MikroTik RouterOS routes and NAT', () {
    final route = MultiVendorReader.analyze('''
/ip route print
Flags: X - disabled, A - active, D - dynamic, C - connect, S - static, r - rip, b - bgp, o - ospf
 #      DST-ADDRESS        PREF-SRC        GATEWAY            DISTANCE
 0 ADC  192.168.88.0/24    192.168.88.1    bridge                    0
 1  IS  10.10.0.0/16                       192.168.88.254            1
''');
    expect(route, isNotNull);
    expect(route!.vendor, 'MikroTik RouterOS');
    expect(route.factTags, contains('no_default_route'));
    expect(route.findings.join(' '), contains('inactive'));

    final nat = MultiVendorReader.analyze('''
/ip firewall nat add chain=srcnat out-interface-list=WAN action=masquerade
''');
    expect(nat, isNotNull);
    expect(nat!.vendor, 'MikroTik RouterOS');
    expect(nat.findings.join(' '), contains('masquerade'));
  });

  test('reads Juniper Junos operational outputs', () {
    final ospf = MultiVendorReader.analyze('''
user@router> show ospf neighbor
Address          Interface              State     ID               Pri  Dead
10.0.0.2         ge-0/0/0.0             ExStart   2.2.2.2          128    34
''');
    expect(ospf, isNotNull);
    expect(ospf!.vendor, 'Juniper Junos');
    expect(ospf.factTags, contains('ospf_stuck_exstart'));

    final ifaces = MultiVendorReader.analyze('''
user@router> show interfaces terse
Interface               Admin Link Proto    Local                 Remote
ge-0/0/0                up    up
ge-0/0/1                down  down
''');
    expect(ifaces, isNotNull);
    expect(ifaces!.vendor, 'Juniper Junos');
    expect(ifaces.factTags, contains('iface_link_down'));
  });

  test('reads Fortinet FortiGate routing table and firewall policy', () {
    final route = MultiVendorReader.analyze('''
get router info routing-table all
C       10.0.1.0/24 is directly connected, port1
''');
    expect(route, isNotNull);
    expect(route!.vendor, 'Fortinet FortiGate');
    expect(route.factTags, contains('no_default_route'));

    final policy = MultiVendorReader.analyze('''
config firewall policy
    edit 1
        set srcintf "lan"
        set dstintf "wan1"
        set action accept
        set nat enable
    next
end
''');
    expect(policy, isNotNull);
    expect(policy!.vendor, 'Fortinet FortiGate');
    expect(policy.findings.join(' '), contains('NAT enabled'));
  });

  test('reads Linux ip addr, ip route, ss, and firewall/netplan outputs', () {
    final ipAddr = MultiVendorReader.analyze('''
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state DOWN group default
    link/ether 52:54:00:12:34:56 brd ff:ff:ff:ff:ff:ff
    inet 169.254.42.10/16 scope link eth0
''');
    expect(ipAddr, isNotNull);
    expect(ipAddr!.vendor, 'Linux');
    expect(ipAddr.factTags, containsAll(['iface_link_down', 'apipa_169']));

    final ipRoute = MultiVendorReader.analyze('''
192.168.10.0/24 dev eth0 proto kernel scope link src 192.168.10.5
''');
    expect(ipRoute, isNotNull);
    expect(ipRoute!.vendor, 'Linux');
    expect(ipRoute.factTags, isNot(contains('no_default_route')));
    expect(
      ipRoute.findings.join(' '),
      contains('not prove the host cannot reach remote networks'),
    );

    final netplan = MultiVendorReader.analyze('''
network:
  version: 2
  ethernets:
    eth0:
      dhcp4: true
''');
    expect(netplan, isNotNull);
    expect(netplan!.vendor, 'Linux');
  });
}
