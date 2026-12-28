import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

/// A small plan for the extended command set: one router, one switch, one
/// PC, one subnet. The commands below are configuration the plan does not
/// model, so they must live in the session's running config only.
NetworkIntent buildIntent() => NetworkIntent(
  projectName: 'cli-extended',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
  routing: 'none',
);

DeviceCliSession session(String device) =>
    DeviceCliSession(intent: buildIntent(), deviceName: device);

String joined(CliReply reply) => reply.lines.join('\n');

void main() {
  group('VLAN and trunk configuration', () {
    test('vlan, name, switchport and description reach the running config', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      expect(s.prompt, 'SW1(config)#');

      s.handle('vlan 10');
      expect(s.prompt, 'SW1(config-vlan)#');
      s.handle('name SALES');
      s.handle('exit');
      expect(s.prompt, 'SW1(config)#');

      s.handle('interface Fa0/1');
      expect(s.prompt, 'SW1(config-if)#');
      s.handle('switchport mode trunk');
      s.handle('description uplink to R1');
      s.handle('end');
      expect(s.prompt, 'SW1#');

      final run = s.handle('show running-config').lines;
      expect(run, contains('vlan 10'));
      expect(run, contains('name SALES'));
      expect(run, contains('switchport mode trunk'));
      expect(run, contains('description uplink to R1'));

      // The new VLAN is visible to the VLAN shows, named as typed.
      expect(s.handle('show vlan id 10').lines, contains(contains('SALES')));
      expect(s.handle('show vlan brief').lines.join('\n'), contains('SALES'));
    });

    test('no vlan removes the VLAN and its name', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('vlan 20');
      s.handle('name VOICE');
      s.handle('exit');
      s.handle('no vlan 20');
      final run = s.handle('show running-config').lines;
      expect(run, isNot(contains('vlan 20')));
      expect(run, isNot(contains('name VOICE')));
      expect(
        s.handle('show vlan id 20').lines.single,
        contains('is not in the VLAN database'),
      );
    });
  });

  group('typed plan persistence', () {
    test(
      'interface edits reach the returned plan and the generated config',
      () {
        final s = session('SW1');
        s.handle('enable');
        s.handle('configure terminal');
        s.handle('interface Fa0/1');
        final trunk = s.handle('switchport mode trunk');
        expect(trunk.updatedIntent, isNotNull);
        final desc = s.handle('description uplink to R1');
        final typed = desc.updatedIntent!.interfaceConfigFor('SW1', 'Fa0/1');
        expect(typed, isNotNull);
        expect(typed!.mode, 'trunk');
        expect(typed.description, 'uplink to R1');

        s.handle('interface Fa0/2');
        final access = s.handle('switchport access vlan 10');
        final closed = s.handle('shutdown');
        final row = closed.updatedIntent!.interfaceConfigFor('SW1', 'Fa0/2');
        expect(
          access.updatedIntent!.interfaceConfigFor('SW1', 'Fa0/2')!.accessVlan,
          10,
        );
        expect(row!.shutdown, isTrue);

        // `no shutdown` and `no description` persist too.
        s.handle('interface Fa0/1');
        final open = s.handle('no shutdown');
        final cleared = s.handle('no description');
        final back = cleared.updatedIntent!.interfaceConfigFor('SW1', 'Fa0/1');
        expect(
          open.updatedIntent!.interfaceConfigFor('SW1', 'Fa0/1')!.shutdown,
          isFalse,
        );
        expect(back!.description, isNull);
        expect(back.mode, 'trunk');

        // The generated configuration reflects the persisted trunk port.
        s.handle('end');
        final run = s.handle('show running-config').lines.join('\n');
        expect(run, contains('switchport mode trunk'));
      },
    );

    test('show commands, vtp and the new EXEC client answers', () {
      final s = session('SW1');
      expect(s.handle('show vlan brief').lines.first, isEmpty);
      expect(
        s.handle('show vlan name SALES').lines.single,
        contains('not in the VLAN database'),
      );
      expect(s.handle('show cdp').lines.first, 'Global CDP information:');
      expect(
        s.handle('show vtp status').lines.first,
        startsWith('VTP Version capable'),
      );
      expect(
        s.handle('show ip interface brief').lines.join('\n'),
        contains('Vlan1'),
      );
      s.handle('enable');
      expect(
        s.handle('show mac address-table dynamic').lines.first,
        contains('Mac Address Table'),
      );
      expect(s.handle('show spanning-tree summary').lines.first, isNotEmpty);
      expect(s.handle('terminal length 0').lines, isEmpty);
    });
  });

  group('extra Packet Tracer device configurations', () {
    test('switch VTP and STP commands show up in their status shows', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      expect(s.handle('vtp mode transparent').lines, isEmpty);
      expect(s.handle('vtp domain LAB').lines, isEmpty);
      expect(s.handle('vtp version 2').lines, isEmpty);
      expect(s.handle('vtp password secret').lines, isEmpty);
      expect(s.handle('spanning-tree mode rapid-pvst').lines, isEmpty);
      expect(s.handle('spanning-tree portfast default').lines, isEmpty);
      final vtp = s.handle('show vtp status').lines;
      expect(vtp, hasLength(17));
      expect(vtp, contains('VTP version running             : 2'));
      expect(vtp, contains('VTP Domain Name                 : LAB'));
      expect(vtp, contains('VTP Operating Mode                : Transparent'));
      final run = s.handle('show running-config').lines;
      expect(run, contains('vtp mode transparent'));
      expect(run, contains('spanning-tree mode rapid-pvst'));
      expect(run, contains('spanning-tree portfast default'));
    });

    test('switchport options, port security and EtherChannel persist', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Fa0/1');
      s.handle('switchport mode trunk');
      s.handle('switchport trunk encapsulation dot1q');
      s.handle('switchport trunk allowed vlan 10,20,30');
      s.handle('switchport trunk native vlan 99');
      s.handle('switchport nonegotiate');
      s.handle('channel-group 1 mode active');
      final cfg = s.intent.interfaceConfigFor('SW1', 'Fa0/1');
      expect(cfg, isNotNull);
      expect(cfg!.mode, 'trunk');
      expect(cfg.trunkAllowedVlans, [10, 20, 30]);
      expect(cfg.nativeVlan, 99);
      expect(cfg.channelGroup, '1');
      expect(cfg.channelProtocol, 'lacp');

      s.handle('exit');
      s.handle('interface Fa0/2');
      s.handle('switchport mode access');
      s.handle('switchport access vlan 10');
      s.handle('switchport port-security');
      s.handle('switchport port-security maximum 2');
      s.handle('switchport port-security mac-address sticky');
      s.handle('switchport port-security violation restrict');
      s.handle('channel-group 1 mode active');

      final block = s
          .handle('show interfaces FastEthernet0/1 switchport')
          .lines;
      expect(block, hasLength(25));
      expect(block.first, 'Name: Fa0/1');
      expect(block, contains('Administrative Mode: trunk'));
      expect(block, contains('Operational Mode: trunk'));
      expect(block, contains('Operational Trunking Encapsulation: dot1q'));
      expect(block, contains('Negotiation of Trunking: Off'));
      expect(block, contains('Trunking Native Mode VLAN: 99 (VLAN0099)'));
      expect(block, contains('Trunking VLANs Enabled: 10,20,30'));
      expect(block, contains('Protected: false'));
      expect(block, contains('Appliance trust: none'));

      final ps = s.handle('show port-security').lines.join('\n');
      expect(ps, contains('Secure Port'));
      expect(ps, contains('Fa0/2'));
      expect(ps, contains('Restrict'));
      expect(
        s
            .handle('show port-security interface FastEthernet0/2')
            .lines
            .join('\n'),
        contains('Fa0/2'),
      );

      final ec = s.handle('show etherchannel summary').lines.join('\n');
      expect(ec, contains('Number of channel-groups in use: 1'));
      expect(ec, contains('Po1(SU)'));
      expect(ec, contains('LACP'));
      expect(ec, contains('Fa0/1(P)'));
      expect(ec, contains('Fa0/2(P)'));
    });

    test('router NAT, ACL, HSRP, SSH and line settings persist and show', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip domain-name lab.local');
      s.handle('ip ssh version 2');
      s.handle('crypto key generate rsa modulus 1024');
      s.handle('access-list 1 permit 192.168.1.0 0.0.0.255');
      s.handle('ip nat inside source list 1 interface Gi0/1 overload');
      s.handle('line vty 0 4');
      expect(s.handle('login local').lines, isEmpty);
      s.handle('transport input ssh');
      s.handle('exit');
      s.handle('interface Gi0/0');
      s.handle('ip nat inside');
      s.handle('ip access-group 1 in');
      s.handle('standby 1 ip 192.168.1.254');
      s.handle('standby 1 priority 150');
      s.handle('standby 1 preempt');
      final cfg = s.intent.interfaceConfigFor('R1', 'Gi0/0');
      expect(cfg, isNotNull);
      expect(cfg!.natSide, 'inside');
      expect(cfg.aclIn, '1');
      expect(cfg.standbyGroup, 1);
      expect(cfg.standbyPriority, 150);
      expect(cfg.standbyVirtualIp, '192.168.1.254');

      final ssh = s.handle('show ip ssh').lines;
      expect(ssh.first, 'SSH Enabled - version 2.0');

      final nat = s.handle('show ip nat translations').lines.join('\n');
      expect(nat, contains('Inside global'));
      expect(nat, contains('list 1'));
      expect(nat, contains('Gi0/1'));

      final standby = s.handle('show standby').lines.join('\n');
      expect(standby, contains('Gi0/0 - Group 1'));
      expect(standby, contains('Virtual IP address is 192.168.1.254'));
      expect(standby, contains('Priority 150'));

      final run = s.handle('show running-config').lines;
      expect(run, contains('ip domain-name lab.local'));
      expect(run, contains('ip ssh version 2'));
      expect(run, contains('crypto key generate rsa modulus 1024'));
      expect(run, contains('login local'));
      expect(run, contains('transport input ssh'));
      expect(run, contains('standby 1 preempt'));
      expect(run, contains('ip access-group 1 in'));
    });

    test('switch startup-config is absent until it is saved', () {
      final s = session('SW1');
      s.handle('enable');
      expect(s.handle('show startup-config').lines, [
        'startup-config is not present',
      ]);
      expect(s.handle('write memory').lines, [
        'Building configuration...',
        '[OK]',
      ]);
      final saved = s.handle('show startup-config').lines.join('\n');
      expect(saved, contains('hostname SW1'));
    });

    test('abbreviations and typing assist accept the new families', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      expect(s.assess('vtp mode client').state, CliTyping.valid);
      expect(s.assess('ip domain-name lab.local').state, CliTyping.valid);
      s.handle('interface Fa0/1');
      expect(s.assess('channel-group 1 mode active').state, CliTyping.valid);
      expect(s.assess('switchport port-security').state, CliTyping.valid);
      expect(
        s.assess('switchport trunk allowed vlan 10').state,
        CliTyping.valid,
      );
      s.handle('end');
      expect(s.assess('show port-security').state, CliTyping.valid);
      expect(s.assess('show etherchannel summary').state, CliTyping.valid);
    });
  });

  group('routing and credentials', () {
    test('router process, network and static route are kept', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('router ospf 1');
      expect(s.prompt, 'R1(config-router)#');
      s.handle('network 192.168.1.0 0.0.0.255 area 0');
      s.handle('router-id 1.1.1.1');
      s.handle('exit');
      s.handle('ip route 0.0.0.0 0.0.0.0 192.168.1.254');
      s.handle('ip default-gateway 192.168.1.254');
      s.handle('end');
      final run = s.handle('show running-config').lines;
      expect(run, contains('router ospf 1'));
      expect(run, contains('network 192.168.1.0 0.0.0.255 area 0'));
      expect(run, contains('router-id 1.1.1.1'));
      expect(run, contains('ip route 0.0.0.0 0.0.0.0 192.168.1.254'));
      expect(run, contains('ip default-gateway 192.168.1.254'));
    });

    test('passwords are stored masked, never echoed in clear', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('enable secret C1sco!');
      s.handle('username admin secret L4bPass');
      s.handle('line con 0');
      expect(s.prompt, 'R1(config-line)#');
      s.handle('password C0nsole');
      s.handle('login');
      s.handle('end');
      final run = s.handle('show running-config').lines.join('\n');
      expect(run, contains('enable secret 5 '));
      expect(run, contains('username admin secret 5 '));
      expect(run, contains('password 5 '));
      expect(run, isNot(contains('C1sco!')));
      expect(run, isNot(contains('L4bPass')));
      expect(run, isNot(contains('C0nsole')));
    });
  });

  group('more shows', () {
    test('show ip interface prints the plan address per interface', () {
      final s = session('R1');
      s.handle('enable');
      final lines = s.handle('show ip interface Gi0/0').lines;
      expect(lines, contains('  Internet address is 192.168.1.1/24'));
    });

    test('show ip dhcp binding is honest without a DHCP service', () {
      final s = session('R1');
      expect(
        s.handle('show ip dhcp binding').lines.single,
        contains('not enabled'),
      );
      expect(
        s.handle('show ip dhcp pool').lines.single,
        contains('not enabled'),
      );
    });

    test('show vlan on a router is refused like Packet Tracer', () {
      final s = session('R1');
      expect(
        s.handle('show vlan').lines.single,
        contains('solely for switches'),
      );
    });
  });

  group('access lists and DHCP pools', () {
    test('numbered and named ACLs reach show access-lists', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('access-list 10 permit 192.168.1.0 0.0.0.255');
      s.handle('ip access-list extended LAB');
      expect(s.prompt, 'R1(config-acl)#');
      s.handle('permit tcp any any eq 80');
      s.handle('deny ip any any');
      s.handle('exit');
      s.handle('end');
      final out = s.handle('show access-lists').lines;
      expect(out, contains('access-list 10 permit 192.168.1.0 0.0.0.255'));
      expect(out, contains('ip access-list extended LAB'));
      expect(out, contains('permit tcp any any eq 80'));
      expect(out, contains('deny ip any any'));
    });

    test('two named ACLs keep their own copy of a shared rule', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip access-list extended LAB');
      s.handle('permit ip any any');
      s.handle('deny tcp any any eq 23');
      s.handle('exit');
      s.handle('ip access-list extended WAN');
      s.handle('permit ip any any');
      s.handle('end');

      final out = s.handle('show access-lists').lines;
      final lab = out.indexOf('ip access-list extended LAB');
      final wan = out.indexOf('ip access-list extended WAN');
      expect(lab, isNonNegative);
      expect(wan, isNonNegative);
      expect(lab, lessThan(wan));

      // The shared rule is kept once per ACL, not collapsed to one line.
      expect(out.where((l) => l == 'permit ip any any').length, 2);

      // Each ACL's rules stay grouped under its own header.
      final labBlock = out.sublist(lab + 1, wan);
      expect(labBlock, contains('permit ip any any'));
      expect(labBlock, contains('deny tcp any any eq 23'));
      final wanBlock = out.sublist(wan + 1);
      expect(wanBlock, contains('permit ip any any'));
      expect(wanBlock, isNot(contains('deny tcp any any eq 23')));
    });

    test('a rule repeated inside one ACL is kept once', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip access-list extended LAB');
      s.handle('permit ip any any');
      s.handle('permit ip any any');
      s.handle('deny tcp any any eq 23');
      s.handle('permit ip any any');
      s.handle('end');

      final shown = s.handle('show access-lists').lines;
      expect(shown.where((l) => l == 'permit ip any any').length, 1);
      expect(shown.where((l) => l == 'deny tcp any any eq 23').length, 1);

      // The running config holds the same single copy.
      final run = s.handle('show running-config').lines;
      expect(run.where((l) => l == 'permit ip any any').length, 1);
    });

    test('re-entering an ACL puts new rules inside its own block', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip access-list extended LAB');
      s.handle('permit ip any any');
      s.handle('exit');
      s.handle('ip access-list extended WAN');
      s.handle('permit ip any any');
      s.handle('exit');
      // Re-enter LAB after making WAN: a repeated rule stays out, a new rule
      // must land under LAB and not at the end of the config.
      s.handle('ip access-list extended LAB');
      s.handle('permit ip any any');
      s.handle('deny tcp any any eq 23');
      s.handle('end');

      final run = s.handle('show running-config').lines;
      final lab = run.indexOf('ip access-list extended LAB');
      final wan = run.indexOf('ip access-list extended WAN');
      expect(lab, isNonNegative);
      expect(wan, isNonNegative);
      expect(lab, lessThan(wan));

      // LAB's block holds its shared rule once and its new rule, and the
      // block ends where WAN's header begins.
      final labBlock = run.sublist(lab + 1, wan);
      expect(labBlock.where((l) => l == 'permit ip any any').length, 1);
      expect(labBlock, contains('deny tcp any any eq 23'));
      expect(labBlock.any((l) => l.startsWith('ip access-list')), isFalse);

      // WAN keeps its own rule and does not gain LAB's new rule.
      final wanBlock = run.sublist(wan + 1);
      expect(wanBlock, contains('permit ip any any'));
      expect(wanBlock, isNot(contains('deny tcp any any eq 23')));

      final shown = s.handle('show access-lists').lines;
      expect(shown.where((l) => l == 'permit ip any any').length, 2);
      expect(shown.where((l) => l == 'deny tcp any any eq 23').length, 1);
    });

    test(
      'a DHCP pool stores its settings and show ip dhcp pool reads them',
      () {
        final s = session('R1');
        s.handle('enable');
        s.handle('configure terminal');
        s.handle('ip dhcp pool LAN');
        expect(s.prompt, 'R1(dhcp-config)#');
        s.handle('network 192.168.1.0 255.255.255.0');
        s.handle('default-router 192.168.1.1');
        s.handle('dns-server 8.8.8.8');
        s.handle('lease 7');
        s.handle('exit');
        s.handle('end');
        final out = s.handle('show ip dhcp pool').lines.join('\n');
        expect(out, contains('Pool LAN'));
        expect(out, contains('Network 192.168.1.0 255.255.255.0'));
        expect(out, contains('Default router 192.168.1.1'));
      },
    );

    test('an interface range takes port commands and refuses ip address', () {
      final s = session('SW1');
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface range Fa0/1 - 5');
      expect(s.prompt, 'SW1(config-if)#');
      s.handle('switchport mode access');
      expect(
        s.handle('ip address 192.168.1.5 255.255.255.0').lines.single,
        contains('not applied to an interface range'),
      );
      s.handle('end');
      final run = s.handle('show running-config').lines.join('\n');
      expect(run, isNot(contains('interface range Fa0/1 - 5')));
      for (var port = 1; port <= 5; port++) {
        expect(s.intent.interfaceConfigFor('SW1', 'Fa0/$port')?.mode, 'access');
      }
      expect(s.intent.interfaceConfigFor('SW1', 'Fa0/6'), isNull);
      expect(run, contains('switchport mode access'));
    });
  });

  group('PC command prompt', () {
    test('nslookup resolves a plan device and reports an unknown name', () {
      final pc = session('PC1');
      expect(
        joined(pc.handle('nslookup R1')),
        contains('Address:  192.168.1.1'),
      );
      expect(
        joined(pc.handle('nslookup nowhere')),
        contains("can't find nowhere"),
      );
    });

    test('telnet opens to a reachable device and times out otherwise', () {
      final pc = session('PC1');
      expect(joined(pc.handle('telnet R1')), contains('Open'));
      expect(
        joined(pc.handle('telnet 8.8.8.8')),
        contains('Connection timed out'),
      );
      expect(joined(pc.handle('ssh R1')), contains('SSH-2.0'));
    });

    test('netstat, dir and ftp answer on the PC prompt', () {
      final pc = session('PC1');
      expect(joined(pc.handle('netstat')), contains('Active Connections'));
      expect(joined(pc.handle('dir')), contains('Directory of C:'));
      expect(joined(pc.handle('ftp R1')), contains('220 Packet Tracer FTP'));
    });

    test('assess knows the new host commands while typing', () {
      final pc = session('PC1');
      expect(pc.assess('nslookup R1').state, CliTyping.valid);
      expect(pc.assess('telnet R1').state, CliTyping.valid);
      expect(pc.assess('dir').state, CliTyping.valid);
    });
  });

  group('typing assistance for the new modes', () {
    test('config router and interface commands assess as valid', () {
      final s = session('R1');
      s.handle('enable');
      s.handle('configure terminal');
      expect(s.assess('router ospf 1').state, CliTyping.valid);
      s.handle('router ospf 1');
      expect(
        s.assess('network 10.0.0.0 0.0.0.255 area 0').state,
        CliTyping.valid,
      );
      s.handle('exit');
      s.handle('interface Gi0/0');
      expect(s.assess('switchport mode access').state, CliTyping.valid);
      expect(s.assess('description uplink').state, CliTyping.valid);
    });
  });
}
