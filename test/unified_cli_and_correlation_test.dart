import 'package:net_builder/services/pkt/cli_output_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/diagnosis_case.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/unified_cli_analyzer.dart';

void main() {
  test(
    'ipconfig separates adapter-local IPv4, IPv6 gateway and APIPA evidence',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
Windows IP Configuration

Ethernet adapter Office:
   IPv4 Address. . . . . . . . . . . : 192.0.2.10(Preferred)
   Subnet Mask . . . . . . . . . . . : 255.255.255.0
   Default Gateway . . . . . . . . . : fe80::1%6
                                       192.0.2.1
Wireless LAN adapter Guest:
   Autoconfiguration IPv4 Address. . : 169.254.8.9(Preferred)
   Subnet Mask . . . . . . . . . . . : 255.255.0.0
   Default Gateway . . . . . . . . . :
Ethernet adapter VPN:
   Media State . . . . . . . . . . . : Media disconnected
''')!;
      final text = r.findings.join('\n');
      expect(r.command, 'ipconfig');
      expect(text, contains('Office: IPv4 192.0.2.10'));
      expect(text, contains('Office: IPv4 default gateway 192.0.2.1'));
      expect(text, contains('Office: IPv6 default gateway fe80::1%6'));
      expect(text, contains('Guest: APIPA'));
      expect(text, contains('VPN: media disconnected'));
      expect(text, isNot(contains('Office: APIPA')));
      expect(r.factTags, isNot(contains('apipa_169')));
    },
  );

  test(
    'ipconfig distinguishes a missing gateway field from a blank gateway',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
Ethernet adapter Office:
   IPv4 Address. . . . . . . . . . . : 192.0.2.10
   Subnet Mask . . . . . . . . . . . : 255.255.255.0
Ethernet adapter Guest:
   IPv4 Address. . . . . . . . . . . : 198.51.100.10
   Subnet Mask . . . . . . . . . . . : 255.255.255.0
   Default Gateway . . . . . . . . . :
''')!;
      final text = r.findings.join(' ');
      expect(text, contains('Office: default gateway field not shown'));
      expect(text, contains('Guest: no IPv4 default gateway is listed'));
      expect(text, isNot(contains('can only reach')));
    },
  );

  test(
    'MAC table keeps VLAN scope and does not mistake static records for learning',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
SW1#show mac address-table
Vlan    Mac Address       Type        Ports
10      aaaa.bbbb.cccc    DYNAMIC     Po1
20      aaaa.bbbb.cccc    DYNAMIC     Gi0/2
All     0100.0ccc.cccc    STATIC      CPU
''')!;
      expect(r.command, 'show mac address-table');
      final text = r.findings.join(' ');
      expect(text, contains('VLAN 10: aaaa.bbbb.cccc learned toward Po1'));
      expect(text, contains('VLAN 20: aaaa.bbbb.cccc learned toward Gi0/2'));
      expect(text, contains('static or system entry'));
      expect(text, contains('does not prove direct attachment'));
      expect(text, isNot(contains('different ports in the same VLAN')));
      expect(
        r.arabicFindings!.join(' '),
        contains('لا يثبت أن الجهاز متصل مباشرة'),
      );
      expect(r.fixes, isEmpty);
    },
  );

  test('MAC records in the same VLAN can disagree without proving a loop', () {
    final r = UnifiedCliAnalyzer.analyze('''
Vlan Mac Address Type Ports
10 aaaa.bbbb.cccc DYNAMIC Gi0/1
10 aaaa.bbbb.cccc DYNAMIC Gi0/2
''')!;
    expect(r.findings.join(' '), contains('different ports in the same VLAN'));
    expect(r.findings.join(' '), contains('does not prove a loop'));
    expect(r.nextCommands, contains('show mac address-table vlan 10'));
    expect(
      CliOutputDiagnostics.analyze('10 aaaa.bbbb.cccc STATIC Gi0/1')!.text,
      isNot(contains('has sent at least one frame')),
    );
  });

  test('ARP mappings stay attached to their Windows adapter', () {
    final r = UnifiedCliAnalyzer.analyze('''
Interface: 192.0.2.10 --- 0x4
  Internet Address      Physical Address      Type
  192.0.2.1              aa-bb-cc-dd-ee-01     dynamic
  224.0.0.251            01-00-5e-00-00-fb     static
Interface: 198.51.100.10 --- 0x7
  Internet Address      Physical Address      Type
  192.0.2.1              aa-bb-cc-dd-ee-02     dynamic
''')!;
    expect(r.command, 'arp -a');
    expect(r.vendor, 'Windows');
    final text = r.findings.join(' ');
    expect(text, contains('192.0.2.1 on adapter 192.0.2.10'));
    expect(text, contains('192.0.2.1 on adapter 198.51.100.10'));
    expect(text, contains('multicast or broadcast'));
    expect(text, isNot(contains('conflicting mappings')));
    expect(r.fixes, isEmpty);
  });

  test(
    'Cisco ARP preserves incomplete and conflicting entries without guessing',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
R1#show ip arp
Protocol  Address  Age (min)  Hardware Addr   Type   Interface
Internet  192.0.2.1  2       aaaa.bbbb.cccc   ARPA   Vlan10
Internet  192.0.2.1  0       dddd.eeee.ffff   ARPA   Vlan10
Internet  192.0.2.2  0       Incomplete       ARPA   Vlan10
''')!;
      final text = r.findings.join(' ');
      expect(r.command, 'show ip arp');
      expect(text, contains('conflicting mappings'));
      expect(text, contains('does not prove a duplicate IP'));
      expect(text, contains('192.0.2.2 on Vlan10: resolution not complete'));
      expect(r.arabicFindings!.join(' '), contains('لم يكتمل'));
    },
  );

  test(
    'Linux IPv4 neighbor failure is read as ARP evidence rather than a route',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
host# ip -4 neigh show
192.0.2.1 dev eth0 FAILED
192.0.2.2 dev eth0 lladdr aa:bb:cc:dd:ee:ff STALE
''')!;
      expect(r.command, 'ip -4 neigh show');
      expect(
        r.findings.join(' '),
        contains('192.0.2.1 on eth0: neighbor check failed'),
      );
      expect(
        r.findings.join(' '),
        contains('STALE is not a failure by itself'),
      );
      expect(r.fixes, isEmpty);
    },
  );

  test(
    'LLDP detail associates local and remote interfaces from the same block',
    () {
      final report = UnifiedCliAnalyzer.analyze('''
SW1#show lldp neighbors detail
Local Intf: Gi0/1
Chassis id: aaaa.bbbb.cccc
Port id: Ethernet1/5
System Name: ACCESS-A
Time remaining: 120 seconds
---------------------
Local Intf: Gi0/2
Chassis id: dddd.eeee.ffff
Port id: Ethernet1/6
System Name: ACCESS-B
''')!;
      expect(report.command, 'show lldp neighbors detail');
      final text = report.findings.join(' ');
      expect(text, contains('Gi0/1 sees ACCESS-A on Ethernet1/5'));
      expect(text, contains('Gi0/2 sees ACCESS-B on Ethernet1/6'));
      expect(text, contains('not proof of IP reachability'));
      expect(
        report.arabicFindings!.join(' '),
        contains('لا تثبت إمكانية الوصول'),
      );
      expect(report.fixes, isEmpty);
    },
  );

  test('CDP detail ignores orphan data and identifies empty captures', () {
    final report = UnifiedCliAnalyzer.analyze('''
SW1#show cdp neighbors detail
Interface: GigabitEthernet0/9, Port ID (outgoing port): FastEthernet0/8
-------------------------
Device ID: R1
Platform: cisco 2911, Capabilities: Router
Interface: GigabitEthernet0/1, Port ID (outgoing port): GigabitEthernet0/0
Holdtime : 140 sec
''')!;
    expect(
      report.findings.join(' '),
      contains('GigabitEthernet0/1 sees R1 on GigabitEthernet0/0'),
    );
    expect(report.findings.join(' '), isNot(contains('FastEthernet0/8')));
    final empty = UnifiedCliAnalyzer.analyze('''
SW#show cdp neighbors
Device ID    Local Intrfce   Holdtme    Capability   Platform    Port ID
Total cdp entries displayed : 0
''')!;
    expect(empty.findings.join(' '), contains('no readable neighbor rows'));
    expect(empty.findings.join(' '), isNot(contains('cable is bad')));
  });

  test('CDP brief preserves the simulator’s spaced interface names', () {
    final report = UnifiedCliAnalyzer.analyze('''
Device ID    Local Intrfce   Holdtme    Capability   Platform    Port ID
R1           Fas 0/1         140            R       C2900       Gig 0/0
''')!;
    expect(report.command, 'show cdp neighbors');
    expect(report.findings.join(' '), contains('Fas 0/1 sees R1 on Gig 0/0'));
  });

  test(
    'Windows IPv6 ping separates the requested host from an ICMP error sender',
    () {
      final report = UnifiedCliAnalyzer.analyze('''
Pinging example.test [2001:db8::3] with 32 bytes of data:
Reply from fe80::1%12: Destination host unreachable.
Packets: Sent = 1, Received = 1, Lost = 0 (0% loss)
''')!;
      expect(report.findings.join(' '), contains('reported by fe80::1%12'));
      expect(
        report.findings.join(' '),
        contains('not proof the target answered'),
      );
      expect(
        report.findings.join(' '),
        isNot(contains('The target returned an echo reply')),
      );
      expect(report.fixes, isEmpty);
    },
  );

  test('Linux IPv6 ping reads real replies, address equivalence and loss', () {
    final report = UnifiedCliAnalyzer.analyze('''
PING example.test(2001:0db8:0:0::9) 56 data bytes
64 bytes from example.test (2001:db8::9): icmp_seq=1 ttl=55 time=6.01 ms
--- example.test ping statistics ---
4 packets transmitted, 1 received, 75% packet loss, time 3012ms
''')!;
    expect(report.vendor, 'Linux');
    expect(
      report.findings.join(' '),
      contains('The target returned an echo reply'),
    );
    expect(report.findings.join(' '), contains('1 of 4'));
    expect(report.findings.join(' '), contains('return route'));
    expect(report.arabicFindings!.join(' '), contains('ردّ الصدى'));
  });

  test(
    'Ping summary contradictions and mixed captures are not success evidence',
    () {
      final bad = UnifiedCliAnalyzer.analyze('''
Pinging 192.0.2.4 with 32 bytes of data:
Reply from 192.0.2.4: bytes=32 time<1ms TTL=60
Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)
''')!;
      expect(bad.findings.join(' '), contains('do not agree'));
      expect(
        bad.findings.join(' '),
        isNot(contains('The target returned an echo reply')),
      );
      expect(bad.factTags, isNot(contains('ping_timeout')));
      final mixed = UnifiedCliAnalyzer.analyze('''
Pinging 192.0.2.4 with 32 bytes of data:
Pinging 192.0.2.5 with 32 bytes of data:
Reply from 192.0.2.5: bytes=32 time=1ms TTL=60
''')!;
      expect(mixed.findings.single, contains('multiple ping tests'));
      expect(mixed.fixes, isEmpty);
    },
  );

  test(
    'IPv6 traces match equivalent addresses and explain silent intermediate hops',
    () {
      const text = '''
traceroute to example.test (2001:0db8:0:0::3), 30 hops max, 80 byte packets
 1 fe80::1 (fe80::1) 1.001 ms 0.920 ms 0.844 ms
 2 * * *
 3 example.test (2001:db8::3) 4.4 ms 4.2 ms 4.3 ms
''';
      final result = UnifiedCliAnalyzer.analyze(text)!;
      expect(result.command, 'traceroute');
      expect(result.findings.join(' '), contains('The target responded'));
      expect(result.findings.join(' '), contains('hop(s) 2 did not reply'));
      expect(
        result.findings.join(' '),
        contains('not proof the application works'),
      );
      expect(result.arabicFindings!.join(' '), contains('استجابت الوجهة'));
    },
  );

  test('traceroute rejection is not a successful reply from the target', () {
    const text = '''
traceroute to 2001:db8::3 (2001:db8::3), 30 hops max
 1 2001:db8::3 (2001:db8::3) 1.4 ms !X 1.1 ms !X 1.2 ms !X
''';
    final result = UnifiedCliAnalyzer.analyze(text)!;
    expect(result.findings.join(' '), contains('administrative rejection'));
    expect(result.findings.join(' '), contains('not confirmed'));
    expect(result.findings.join(' '), isNot(contains('The target responded')));
  });

  test(
    'Windows IPv6 tracert works through the imported-file output reader',
    () {
      final report = CliOutputDiagnostics.analyze('''
Tracing route to example.test [2001:db8::5]
over a maximum of 30 hops:
  1     1 ms     1 ms      1 ms  fe80::1
  2     *        *         *     Request timed out.
  3     5 ms     4 ms      4 ms  example.test [2001:0DB8::5]
Trace complete.
''')!;
      expect(report.text, contains('The target responded'));
      expect(report.text, contains('Intermediate hop(s) 2 did not reply'));
      expect(report.fixes, isEmpty);
    },
  );

  test('IPv6 neighbor cache separates stale, incomplete and usable states', () {
    const text = '''
R1#show ipv6 neighbors
IPv6 Address Age Link-layer Addr State Interface
FE80::1 12 aaaa.bbbb.cccc STALE Gi0/0
FE80::1 0 - INCMP Gi0/1
2001:db8::3 0 aaaa.bbbb.dddd REACH Gi0/1
''';
    final r = UnifiedCliAnalyzer.analyze(text)!;
    expect(r.command, 'show ipv6 neighbors');
    expect(r.findings.join(' '), contains('FE80::1 on Gi0/0: STALE'));
    expect(r.findings.join(' '), contains('FE80::1 on Gi0/1: INCOMPLETE'));
    expect(r.findings.join(' '), contains('not a fault by itself'));
    expect(r.findings.join(' '), contains('has not completed'));
    expect(r.nextCommands, contains('show ipv6 interface Gi0/1'));
    expect(r.arabicFindings!.join(' '), contains('لا يعني وجود عطل'));
    expect(r.fixes, isEmpty);
  });

  test(
    'Linux IPv6 neighbor evidence keeps device scope and does not prove a cause',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
router# ip -6 neigh show
fe80::1 dev eth0 lladdr aa:bb:cc:dd:ee:ff router STALE
fe80::1 dev eth1 FAILED
2001:db8::9 dev eth1 lladdr aa:bb:cc:dd:ee:21 PROBE
''')!;
      expect(r.vendor, 'Linux');
      expect(r.findings.join(' '), contains('fe80::1 on eth1: FAILED'));
      expect(r.findings.join(' '), contains('does not identify the cause'));
      expect(r.nextCommands, contains('ip -6 neigh show dev eth1'));
      expect(r.nextCommands, everyElement(startsWith('ip ')));
      expect(r.fixes, isEmpty);
    },
  );

  test(
    'Neighbor cache refuses contradictory and header-only pasted evidence',
    () {
      final r = UnifiedCliAnalyzer.analyze('''
router# ip -6 neigh show
fe80::1 dev eth0 FAILED
FE80:0:0:0:0:0:0:1 dev eth0 lladdr aa:bb:cc:dd:ee:ff STALE
''')!;
      expect(r.findings.single, contains('different states'));
      expect(
        r.findings.join(' '),
        isNot(contains('address resolution failed')),
      );
      final empty = UnifiedCliAnalyzer.analyze(
        'IPv6 Address Age Link-layer Addr State Interface',
      )!;
      expect(empty.findings.single, contains('no readable neighbor rows'));
      expect(
        UnifiedCliAnalyzer.analyze('Why is my IPv6 neighbor STALE?'),
        isNull,
      );
      expect(
        UnifiedCliAnalyzer.analyze('192.0.2.1 dev eth0 FAILED')?.command,
        'ip -4 neigh show',
      );
    },
  );

  test(
    'NAT counts non-TCP mappings and does not assume they carry packets',
    () {
      final report = UnifiedCliAnalyzer.analyze('''
R1#show ip nat translations
Pro Inside global Inside local Outside local Outside global
  gre 203.0.113.10 10.1.0.10 198.51.100.2 198.51.100.2
  --- 203.0.113.11 10.1.0.11 --- ---
''')!;
      expect(report.findings.join(' '), contains('2 mapping'));
      expect(report.findings.join(' '), contains('do not prove traffic'));
      expect(report.factTags, isNot(contains('nat_no_translations')));
      expect(report.arabicFindings!.join(' '), contains('لا تثبت مرور الحزم'));
    },
  );

  test(
    'NAT headers, conflicting captures, and stale counters are not failures',
    () {
      const title =
          'Pro Inside global Inside local Outside local Outside global';
      final missing = UnifiedCliAnalyzer.analyze(title)!;
      expect(missing.findings.single, contains('no readable mapping rows'));
      expect(missing.factTags, isNot(contains('nat_no_translations')));
      final conflict = UnifiedCliAnalyzer.analyze(
        '$title\ntcp 203.0.113.10:80 10.1.0.10:80 --- ---\nTotal active translations: 0',
      )!;
      expect(conflict.findings.join(' '), contains('conflicting'));
      expect(conflict.factTags, isNot(contains('nat_no_translations')));
      final stats = UnifiedCliAnalyzer.analyze(
        'R1#show ip nat statistics\nTotal translations: 2 (1 static, 1 dynamic; 0 extended)\nHits: 8 Misses: 17',
      )!;
      expect(stats.command, 'show ip nat statistics');
      expect(stats.findings.join(' '), contains('2 active'));
      expect(
        stats.findings.join(' '),
        contains('does not prove that the current flow failed'),
      );
    },
  );

  test(
    'OSPF reads rows after the pasted command and avoids inventing an MTU mismatch',
    () {
      final result = UnifiedCliAnalyzer.analyze('''
What does this mean?
R1#show ip ospf neighbor
Neighbor ID Pri State Dead Time Address Interface
2.2.2.2 1 EXSTART/DR 00:00:38 192.0.2.2 Gi0/1
3.3.3.3 1 2-WAY/DROTHER 00:00:35 192.0.2.3 Gi0/2
''')!;
      expect(result.command, 'show ip ospf neighbor');
      expect(result.findings.join(' '), contains('2.2.2.2 on Gi0/1'));
      expect(
        result.findings.join(' '),
        contains('both routers are neither DR nor BDR'),
      );
      expect(result.findings.join(' '), contains('compare IP MTU'));
      expect(result.findings.join(' '), isNot(contains('almost always')));
      expect(result.factTags, contains('ospf_stuck_exstart'));
      expect(result.factTags, isNot(contains('mtu_mismatch')));
      expect(result.arabicFindings!.join(' '), contains('لا تثبت السبب'));
      expect(result.nextCommands, everyElement(startsWith('show ')));
    },
  );

  test('OSPF a header with no readable rows does not diagnose a neighbor', () {
    final result = UnifiedCliAnalyzer.analyze('''
R1#show ip ospf neighbor
Neighbor ID Pri State Dead Time Address Interface
R1#
''')!;
    expect(result.findings.single, contains('no readable'));
    expect(result.findings.single, isNot(contains('not answering')));
    expect(result.factTags, isEmpty);
  });

  test('An interface MTU value alone is not a mismatch', () {
    final result = UnifiedCliAnalyzer.analyze('''
Gi0/1 is up, line protocol is up
  MTU 1500 bytes, BW 1000000 Kbit/sec
  0 input errors, 0 CRC, 0 frame
''')!;
    expect(result.factTags, isNot(contains('mtu_mismatch')));
  });

  test(
    'BGP summary separates administrative shutdown, limit, and zero prefixes',
    () {
      final report = UnifiedCliAnalyzer.analyze('''
R1#show bgp ipv6 unicast summary
BGP router identifier 192.0.2.1, local AS number 65536
Neighbor V AS MsgRcvd MsgSent TblVer InQ OutQ Up/Down State/PfxRcd
2001:db8::1 4 1.10 10 10 1 0 0 00:03:42 0
2001:db8::2
             4 65002 0 0 1 0 0 never Idle (Admin)
2001:db8::3 4 65003 2 2 1 0 0 00:02:03 Idle (PfxCt)
''')!;
      expect(report.command, 'show bgp ipv6 unicast summary');
      final findings = report.findings.join(' ');
      expect(findings, contains('Established (0 prefixes)'));
      expect(findings, contains('administratively shut down'));
      expect(findings, contains('maximum-prefix limit'));
      expect(report.factTags, isNot(contains('bgp_stuck_active')));
      expect(
        report.nextCommands,
        contains('show bgp ipv6 unicast neighbors 2001:db8::1'),
      );
      expect(report.arabicFindings!.join(' '), contains('متوقفة إدارياً'));
      expect(report.fixes, isEmpty);
    },
  );

  test(
    'BGP summary does not infer reachability failure from one state or header',
    () {
      const head =
          'Neighbor V AS MsgRcvd MsgSent TblVer InQ OutQ Up/Down State/PfxRcd';
      for (final state in ['Idle', 'OpenSent', 'Connect', 'Unknown']) {
        final result = UnifiedCliAnalyzer.analyze(
          '$head\n192.0.2.2 4 65002 0 0 1 0 0 never $state',
        )!;
        expect(result.factTags, isNot(contains('bgp_stuck_active')));
      }
      final clipped = UnifiedCliAnalyzer.analyze(head)!;
      expect(clipped.findings.join(' '), contains('no peer rows parsed'));
      expect(clipped.nextCommands, ['show ip bgp summary']);
      final vrf = UnifiedCliAnalyzer.analyze(
        'R1#show bgp ipv4 unicast vrf BLUE summary\n$head\n192.0.2.2 4 65002 0 0 1 0 0 never Active',
      )!;
      expect(vrf.command, contains('vrf BLUE'));
      expect(vrf.nextCommands, isNot(contains('show ip route <peer>')));
    },
  );

  test('EtherChannel separates bundle state from individual member state', () {
    final report = UnifiedCliAnalyzer.analyze('''
SW#show etherchannel summary
Group  Port-channel  Protocol    Ports
1      Po1(SU)       LACP        Gi0/1(P) Gi0/2(s)
                                 Gi0/3(H) Gi0/4(I)
2      Po2(RM)       LACP        Gi0/5(P) Gi0/6(D)
3      Po3(SD)       -           Gi0/7(w) Gi0/8(u)
''')!;
    final findings = report.findings.join('\n');
    expect(findings, contains('Po1 (LACP): in use'));
    expect(findings, contains('Gi0/1: bundled'));
    expect(findings, contains('Gi0/2: suspended'));
    expect(findings, contains('Gi0/3: hot standby'));
    expect(findings, contains('Gi0/4: stand-alone'));
    expect(findings, contains('Po2 (LACP): minimum links not met'));
    expect(findings, contains('Gi0/6: down'));
    expect(findings, contains('Po3: down'));
    expect(findings, contains('Gi0/7: waiting to bundle'));
    expect(findings, contains('Gi0/8: unsuitable for bundling'));
    expect(report.factTags, contains('etherchannel_suspended'));
    expect(report.nextCommands, contains('show lacp 1 neighbor'));
    expect(report.fixes, isEmpty);
    expect(report.arabicFindings!.join(' '), contains('وضع الاستعداد'));
  });

  test(
    'EtherChannel does not mistake hot standby, down bundles or missing data for suspension',
    () {
      final standby = UnifiedCliAnalyzer.analyze(
        '9 Po9(SU) LACP Gi0/1(P/bndl) Gi0/2(H)',
      )!;
      expect(standby.factTags, isNot(contains('etherchannel_suspended')));
      expect(standby.findings.join(' '), contains('hot standby'));
      final down = UnifiedCliAnalyzer.analyze('2 Po2(SD) - Gi0/1(D)')!;
      expect(down.factTags, isNot(contains('etherchannel_suspended')));
      expect(down.nextCommands, isNot(contains('show lacp 2 neighbor')));
      final empty = UnifiedCliAnalyzer.analyze(
        'Number of channel-groups in use: 0\nGroup Port-channel Protocol Ports',
      )!;
      expect(empty.findings.single, contains('0 channel groups'));
      final simulator = UnifiedCliAnalyzer.analyze(
        'SW#show etherchannel summary\n% No EtherChannel groups are configured',
      )!;
      expect(simulator.findings.single, contains('0 channel groups'));
      final clipped = UnifiedCliAnalyzer.analyze(
        'Group Port-channel Protocol Ports\n7 Po7(SU) LACP',
      )!;
      expect(
        clipped.findings.join(' '),
        contains('no member status was visible'),
      );
      expect(
        clipped.findings.join(' '),
        isNot(contains('members appear active')),
      );
    },
  );

  test(
    'offline chat reads specific EtherChannel rows before generic advice',
    () {
      const raw =
          'SW#show etherchannel summary\n'
          'Group Port-channel Protocol Ports\n'
          '1 Po1(SU) LACP Gi0/1(P) Gi0/2(H)';
      final reply = OfflineAssistantService.reply(
        rawText: raw,
        normalized: CasualEnglish.normalize(raw),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto');
      expect(reply.text, contains('Gi0/2: hot standby'));
      expect(reply.text, contains('Po1 (LACP): in use'));
      expect(reply.repairedPlan, isNull);
    },
  );

  test(
    'UnifiedCliAnalyzer parses NAT, BGP, EtherChannel, Port-Security, and DHCP pool',
    () {
      final nat = UnifiedCliAnalyzer.analyze('''
Pro Inside global      Inside local       Outside local      Outside global
Total active translations: 0
misses: 14
''');
      expect(nat, isNotNull);
      expect(nat!.command, 'show ip nat translations');
      expect(nat.factTags, contains('nat_no_translations'));
      expect(nat.findings.join(' '), contains('0 active translations'));

      final bgp = UnifiedCliAnalyzer.analyze('''
BGP router identifier 1.1.1.1, local AS number 65001
Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd
203.0.113.2     4 65002       0       0        1    0    0 never    Active
198.51.100.2    4 65003     120     118        4    0    0 01:12:00 12
''');
      expect(bgp, isNotNull);
      expect(bgp!.command, 'show ip bgp summary');
      expect(bgp.factTags, contains('bgp_stuck_active'));
      expect(bgp.findings.join('\n'), contains('Active'));
      expect(bgp.findings.join('\n'), contains('Established (12 prefixes)'));

      final ec = UnifiedCliAnalyzer.analyze('''
Number of channel-groups in use: 1
Group  Port-channel  Protocol    Ports
------+-------------+-----------+-----------------------------------------------
1      Po1(SD)         LACP      Gi0/1(I)    Gi0/2(s)
''');
      expect(ec, isNotNull);
      expect(ec!.command, 'show etherchannel summary');
      expect(ec.factTags, contains('etherchannel_suspended'));

      final portSec = UnifiedCliAnalyzer.analyze('''
Secure Port  MaxSecureAddr  CurrentAddr  SecurityViolation  Security Action
---------------------------------------------------------------------------
  Fa0/1                  1            1                  3         Shutdown
%PORT_SECURITY-2-PSECURE_VIOLATION: Security violation occurred on Fa0/1
''');
      expect(portSec, isNotNull);
      expect(portSec!.command, 'show port-security');
      expect(portSec.factTags, contains('port_security_violation'));

      final dhcp = UnifiedCliAnalyzer.analyze('''
Pool SALES_LAN :
 Utilization mark (high/low)    : 100 / 0
 Leased addresses               : 254
 Total addresses                : 254
''');
      expect(dhcp, isNotNull);
      expect(dhcp!.command, 'show ip dhcp pool');
      expect(dhcp.findings.join(' '), contains('exhausted'));
    },
  );

  test('OfflineAssistantService diagnoses multi-vendor CLI outputs directly', () {
    const mikrotik = '''[admin@MT-Edge] > /ip route print
Flags: X - disabled, A - active, D - dynamic, C - connect, S - static
 #      DST-ADDRESS        PREF-SRC        GATEWAY            DISTANCE
 0 ADC  192.168.88.0/24    192.168.88.1    ether2                    0''';
    const fortigate = '''FG-Core # get router info routing-table all
S*    0.0.0.0/0 [10/0] via 203.0.113.1, wan1
C     192.168.1.0/24 is directly connected, internal''';
    const junos = '''user@SRX1> show interfaces terse
Interface               Admin Link Proto    Local                 Remote
ge-0/0/0                up    up
ge-0/0/0.0              up    up   inet     10.0.0.1/30
lo0.0                   up    up   inet     10.255.255.1''';
    const bgp = '''BGP router identifier 1.1.1.1, local AS number 65001
Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd
203.0.113.2     4 65002       0       0        1    0    0 never    Active
198.51.100.2    4 65003     120     118        4    0    0 01:12:00 12''';
    const nat =
        '''Pro Inside global      Inside local       Outside local      Outside global
Total active translations: 0
misses: 14''';

    AssistantReply ask(String raw) => OfflineAssistantService.reply(
      rawText: raw,
      normalized: CasualEnglish.normalize(raw),
      target: 'packet-tracer',
    );

    final mt = ask(mikrotik);
    expect(mt.intent, 'howto');
    expect(mt.text, contains('/ip route print'));
    expect(mt.text, contains('MikroTik'));

    final fg = ask(fortigate);
    expect(fg.intent, 'howto');
    expect(fg.text, contains('get router info routing-table'));
    expect(fg.text, contains('FortiGate'));

    final jn = ask(junos);
    expect(jn.intent, 'howto');
    expect(jn.text, contains('show interfaces terse'));
    expect(jn.text, contains('Junos'));

    final bgpReply = ask(bgp);
    expect(bgpReply.intent, 'howto');
    expect(bgpReply.text, contains('show ip bgp summary'));
    expect(bgpReply.text, contains('NOT Established'));
    expect(bgpReply.text, contains('Active'));

    final natReply = ask(nat);
    expect(natReply.intent, 'howto');
    expect(natReply.text, contains('show ip nat translations'));
    expect(natReply.text, contains('0 active translations'));
  });

  test(
    'UnifiedCliReport renders Arabic framing while keeping commands and findings',
    () {
      final bgp = UnifiedCliAnalyzer.analyze('''
BGP router identifier 1.1.1.1, local AS number 65001
Neighbor        V    AS MsgRcvd MsgSent   TblVer  InQ OutQ Up/Down  State/PfxRcd
203.0.113.2     4 65002       0       0        1    0    0 never    Active
''');
      expect(bgp, isNotNull);
      final ar = bgp!.toText(priorChecks: 1, arabic: true);
      expect(ar, contains('نتائج تحليل مخرجات الأمر'));
      expect(ar, contains('`show ip bgp summary`'));
      expect(ar, contains('هذا هو الفحص رقم 2 في هذه الحالة'));
      expect(ar, contains('الخطوات التالية المقترحة'));
      expect(ar, contains('Active'));
      expect(ar, contains('`show ip bgp neighbors <peer>`'));
      // The English rendering is unchanged by the new parameter.
      expect(bgp.toText(), contains('**show ip bgp summary**'));
      expect(bgp.toText(), contains('Next checks:'));
      expect(bgp.toText(), isNot(contains('نتائج')));
    },
  );

  test(
    'DiagnosisCase preserves facts through JSON and correlates multi-turn faults',
    () {
      final ipconfig = UnifiedCliAnalyzer.analyze('''
Ethernet adapter Ethernet0:
   Autoconfiguration IPv4 Address. . : 169.254.12.44(Preferred)
   Subnet Mask . . . . . . . . . . . : 255.255.0.0
   Default Gateway . . . . . . . . . :
''');
      final trunk = UnifiedCliAnalyzer.analyze('''
Port        Mode             Encapsulation  Status        Native vlan
Gi0/1       on               802.1q         trunking      1
Port        Vlans allowed on trunk
Gi0/1       1,10
''');
      expect(ipconfig, isNotNull);
      expect(trunk, isNotNull);

      var dCase = const DiagnosisCase();
      dCase = dCase.add(
        DiagnosisCheck(
          command: ipconfig!.command,
          findings: ipconfig.findings,
          nextCommands: ipconfig.nextCommands,
          facts: ipconfig.factTags.toList(),
        ),
      );
      dCase = dCase.add(
        DiagnosisCheck(
          command: trunk!.command,
          findings: trunk.findings,
          nextCommands: trunk.nextCommands,
          facts: trunk.factTags.toList(),
        ),
      );

      final decoded = DiagnosisCase.decode(dCase.encode());
      expect(decoded.allFacts, containsAll(['apipa_169']));

      // These tags can come from different devices. Preserve the leads,
      // but neither confirm a root cause nor recommend configuration edits.
      const multi = DiagnosisCase(
        checks: [
          DiagnosisCheck(
            command: 'ipconfig',
            findings: ['APIPA on adapter Office'],
            nextCommands: [],
            facts: ['apipa_169'],
          ),
          DiagnosisCheck(
            command: 'show interfaces trunk',
            findings: ['VLAN 20 missing on SW2'],
            nextCommands: [],
            facts: ['trunk_missing_vlan'],
          ),
          DiagnosisCheck(
            command: 'show interfaces status',
            findings: ['SW3 Gi0/4 is err-disabled'],
            nextCommands: [],
            facts: ['err_disabled'],
          ),
          DiagnosisCheck(
            command: 'ping',
            findings: ['198.51.100.9 timed out'],
            nextCommands: [],
            facts: ['ping_timeout'],
          ),
          DiagnosisCheck(
            command: 'show ip route',
            findings: ['No default route in a separately captured table'],
            nextCommands: [],
            facts: ['no_default_route'],
          ),
          DiagnosisCheck(
            command: 'show access-lists',
            findings: [
              'Cumulative deny counters; no controlled before/after comparison',
            ],
            nextCommands: [],
            facts: ['acl_deny_hits'],
          ),
        ],
      );
      final correlations = DiagnosisCase.decode(multi.encode()).correlate();
      expect(correlations.map((c) => c.title), [
        'APIPA and a possible missing VLAN on trunk',
        'APIPA and a reported down or err-disabled port',
        'Ping timeout and possible missing default/return route',
        'Ping timeout and reported ACL deny counters',
      ]);
      expect(correlations.map((c) => c.nextCommands), [
        ['show interfaces trunk', 'show vlan id <vlan-id>'],
        ['show interfaces <iface>', 'show interfaces status err-disabled'],
        ['show ip route <destination>', 'show ip route <source>'],
        ['show ip interface <iface>', 'show access-lists'],
      ]);
      expect(correlations[0].explanation, contains('same client'));
      expect(correlations[1].explanation, contains('do not establish'));
      expect(correlations[2].explanation, contains('more-specific route'));
      expect(correlations[3].explanation, contains('cumulative deny count'));
      expect(DiagnosisCase(checks: [multi.checks.first]).correlate(), isEmpty);

      const ospfCase = DiagnosisCase(
        checks: [
          DiagnosisCheck(
            command: 'show ip ospf neighbor',
            findings: ['EXSTART'],
            nextCommands: [],
            facts: ['ospf_stuck_exstart'],
          ),
          DiagnosisCheck(
            command: 'show interfaces Gi0/0',
            findings: ['MTU 1400'],
            nextCommands: [],
            facts: ['mtu_mismatch'],
          ),
        ],
      );
      expect(
        ospfCase.correlate().single.title,
        'OSPF EXSTART and MTU mismatch reported separately',
      );
    },
  );
}
