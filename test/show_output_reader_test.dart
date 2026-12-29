import 'package:net_builder/services/pkt/cli_output_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/show_output_reader.dart';

/// The show-output readers: the command an engineer already ran becomes
/// findings and the next read-only command, deterministically and offline.
void main() {
  test('spanning tree keeps each VLAN root and blocked port separate', () {
    final r = ShowOutputReader.analyze('''
SW1#show spanning-tree
VLAN0010
 Spanning tree enabled protocol rstp
 Root ID    Priority    32778
             Address     aaaa.bbbb.cccc
             This bridge is the root
 Bridge ID  Priority    32778
             Address     aaaa.bbbb.cccc
 Interface        Role Sts Cost      Prio.Nbr Type
 Gi0/1            Desg FWD 4         128.1    P2p
VLAN0020
 Spanning tree enabled protocol rstp
 Root ID    Priority    24596
             Address     dddd.eeee.ffff
 Bridge ID  Priority    32788
             Address     aaaa.bbbb.cccc
 Interface        Role Sts Cost      Prio.Nbr Type
 Gi0/2            Altn BLK 4         128.2    P2p
 Number of topology changes 4
''')!;
    final text = r.findings.join(' ');
    expect(text, contains('VLAN 10: this switch is the root bridge'));
    expect(text, contains('VLAN 20: another bridge is root'));
    expect(text, contains('VLAN 20: Gi0/2 is alternate / blocking'));
    expect(text, contains('4 topology changes'));
    expect(text, isNot(contains('is the fault')));
    expect(r.nextCommands, contains('show spanning-tree vlan 20'));
  });

  test('an incomplete MST capture does not claim another switch is root', () {
    final r = ShowOutputReader.analyze('''
MST1
 Spanning tree enabled protocol mstp
 Root ID    Priority    32769
 Interface        Role Sts Cost      Prio.Nbr Type
 Gi0/3            Boun BLK 4         128.3    P2p
''')!;
    final text = r.findings.join(' ');
    expect(text, contains('MST 1: root ownership is not confirmed'));
    expect(text, contains('Gi0/3'));
    expect(text, isNot(contains('another bridge is root')));
  });

  test('imported file review uses the same read-only VRF route diagnosis', () {
    final report = CliOutputDiagnostics.analyze('''
R1#show ip route vrf SALES
Routing Table: SALES
Gateway of last resort is not set
O IA 192.0.2.0/24 [110/20] via 10.0.0.2, Gi0/0
''')!;
    expect(report.text, contains('show ip route vrf SALES <destination>'));
    expect(
      report.text,
      contains('More-specific routes can still carry traffic'),
    );
    expect(report.text, isNot(contains('add a default')));
    expect(report.fixes, isEmpty);
  });

  test(
    'show ip route does not count notes as routes or infer off-subnet failure',
    () {
      final report = ShowOutputReader.analyze('''
R1#show ip route
Codes: L - local, C - connected, S - static
C    10.0.0.0/24 is directly connected, Gi0/0
NOTE hardware counters not included
O IA 192.0.2.0/24 [110/20] via 10.0.0.2, Gi0/0
S    198.51.100.0/24 [1/0] via 10.0.0.3
''')!;
      expect(
        report.findings.join(' '),
        contains('1 connected, 1 static, 1 learned dynamically'),
      );
      expect(
        report.findings.join(' '),
        contains('More-specific routes can still carry traffic'),
      );
      expect(report.findings.join(' '), isNot(contains('nowhere to go')));
    },
  );

  test(
    'show ip route keeps VRF context and detects contradictory default evidence',
    () {
      final report = ShowOutputReader.analyze('''
R1#show ip route vrf GUEST
Routing Table: GUEST
Gateway of last resort is not set
S*   0.0.0.0/0 [1/0] via 192.0.2.1
''')!;
      expect(report.command, 'show ip route vrf GUEST');
      expect(report.findings.join(' '), contains('conflicting'));
      expect(report.nextCommands, contains('show ip route vrf GUEST 0.0.0.0'));
      expect(report.nextCommands, isNot(contains('show ip route 0.0.0.0')));
      expect(report.factTags, isNot(contains('no_default_route')));
    },
  );

  test(
    'filtered or mixed routing captures do not claim absence of a default',
    () {
      final filtered = ShowOutputReader.analyze('''
R1#show ip route static
Codes: L - local, C - connected, S - static
S 198.51.100.0/24 [1/0] via 192.0.2.1
''')!;
      expect(filtered.findings.join(' '), contains('filtered'));
      expect(filtered.factTags, isNot(contains('no_default_route')));
      final mixed = ShowOutputReader.analyze('''
Routing Table: BLUE
Gateway of last resort is not set
C 192.0.2.0/24 is directly connected, Gi0/1
Routing Table: RED
Gateway of last resort is 192.0.2.1 to network 0.0.0.0
S* 0.0.0.0/0 [1/0] via 192.0.2.1
''')!;
      expect(mixed.findings.single, contains('one routing table'));
      expect(mixed.factTags, isEmpty);
    },
  );

  test('a prose message is not mistaken for command output', () {
    expect(
      ShowOutputReader.analyze(
        'the link is down on gi0/1\nwe changed the cable',
      ),
      isNull,
    );
  });

  test('show ip interface brief names every down and unaddressed port', () {
    final report = ShowOutputReader.analyze('''
Interface              IP-Address      OK? Method Status                Protocol
GigabitEthernet0/0     10.0.0.1        YES manual up                    up
GigabitEthernet0/1     unassigned      YES unset  administratively down down
GigabitEthernet0/2     10.0.1.1        YES manual up                    down
''');
    expect(report, isNotNull);
    expect(report!.command, 'show ip interface brief');
    final text = report.findings.join('\n');
    expect(text, contains('GigabitEthernet0/1 is administratively down'));
    expect(text, contains('GigabitEthernet0/2 is up/down'));
    expect(text, contains('has no IP address'));
    expect(report.nextCommands.first, 'show interfaces GigabitEthernet0/1');
  });

  test('show ip route spots a missing default route', () {
    final report = ShowOutputReader.analyze('''
Codes: L - local, C - connected, S - static, R - RIP, M - mobile, B - BGP
Gateway of last resort is not set
C    10.0.0.0/24 is directly connected, GigabitEthernet0/0
S    192.168.2.0/24 [1/0] via 10.0.0.2
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('no default route'));
    expect(report.nextCommands, contains('show ip route 0.0.0.0'));
  });

  test('show ip ospf neighbor flags a stuck adjacency', () {
    final report = ShowOutputReader.analyze('''
Neighbor ID     Pri   State           Dead Time   Address         Interface
2.2.2.2           1   EXSTART/DR      00:00:38    10.0.0.2        GigabitEthernet0/0
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('EXSTART/DR'));
    expect(
      report.nextCommands,
      contains('show ip ospf interface GigabitEthernet0/0'),
    );
  });

  test('show vlan brief reports a VLAN that is not active', () {
    final report = ShowOutputReader.analyze('''
VLAN Name                             Status    Ports
---- -------------------------------- --------- -------------------------------
1    default                          active    Fa0/1, Fa0/2
10   staff                            active
99   unused                           act/unsup
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('VLAN 99'));
    expect(report.findings.join('\n'), contains('2 active'));
  });

  test('show spanning-tree finds the root and a blocking port', () {
    final report = ShowOutputReader.analyze('''
VLAN0001
  Spanning tree enabled protocol ieee
  Root ID    Priority    32769
             This bridge is the root
  Interface        Role Sts Cost      Prio.Nbr Type
  Gi0/1            Desg FWD 4         128.1    P2p
  Gi0/2            Altn BLK 4         128.2    P2p
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('root bridge'));
    expect(report.findings.join('\n'), contains('Gi0/2'));
    expect(
      report.nextCommands,
      contains('show spanning-tree interface Gi0/2 detail'),
    );
  });

  test('show interfaces reports counts without inferring that they rose', () {
    final report = ShowOutputReader.analyze('''
GigabitEthernet0/1 is up, line protocol is up
  MTU 1500 bytes, BW 1000000 Kbit/sec
     12 input errors, 12 CRC, 0 frame, 0 overrun, 0 ignored
     0 output errors, 0 collisions, 0 interface resets
     3 late collisions
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('12 CRC'));
    expect(report.findings.join('\n'), contains('3 late collisions'));
    expect(report.findings.join('\n'), contains('cumulative counts'));
    expect(report.findings.join('\n'), contains('both ends'));
    expect(report.nextCommands, contains('show interfaces GigabitEthernet0/1'));
  });

  test('auto-duplex is not a reported mismatch', () {
    final report = ShowOutputReader.analyze('''
GigabitEthernet0/1 is up, line protocol is up
  Auto-duplex, Auto-speed, media type is 10/100/1000BaseTX
  0 input errors, 0 CRC, 0 frame, 0 overrun, 0 ignored
  No duplex mismatch detected
''')!;
    expect(report.findings.join('\n'), isNot(contains('mismatch')));
  });

  test('an explicit mismatch warning still asks to check both ends', () {
    final report = ShowOutputReader.analyze('''
FastEthernet0/3 is up, line protocol is up
  Half-duplex, 100Mb/s
  Duplex mismatch reported by interface diagnostics
''')!;
    expect(report.findings.join('\n'), contains('FastEthernet0/3 reports'));
    expect(report.findings.join('\n'), contains('both ends'));
  });

  test('show access-lists names the busiest deny', () {
    final report = ShowOutputReader.analyze('''
Extended IP access list 101
    10 permit tcp any host 10.0.0.5 eq 443 (120 matches)
    20 deny ip any any (48 matches)
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('48 match'));
    expect(report.findings.join('\n'), contains('deny ip any any'));
  });

  test('show logging decodes severity and repeats', () {
    final report = ShowOutputReader.analyze('''
%LINK-3-UPDOWN: Interface GigabitEthernet0/1, changed state to down
%LINEPROTO-5-UPDOWN: Line protocol on Interface GigabitEthernet0/1, changed state to down
%OSPF-5-ADJCHG: Process 1, Nbr 2.2.2.2 on Gi0/1 from FULL to DOWN
''');
    expect(report, isNotNull);
    expect(report!.findings.join('\n'), contains('LINK-UPDOWN'));
    expect(report.findings.join('\n'), contains('severity 3'));
  });
}
