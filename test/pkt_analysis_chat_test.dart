import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/session_state.dart';

Map<String, dynamic> _report() => {
  'summary': {'device_count': 3, 'links': 2},
  'linkCount': 2,
  'devices': [
    {
      'name': 'R0',
      'type': 'Router',
      'interfaces': [
        {'name': 'Serial0/2/0', 'status': 'administratively down', 'ip': ''},
        {'name': 'Serial0/2/1', 'status': 'administratively down', 'ip': ''},
      ],
      'findings': [
        {
          'id': 'R0:offline:link:1',
          'kind': 'connected_interface_down',
          'severity': 'medium',
          'device': 'R0 <-> R1',
          'text':
              'Cabled link R0 Serial0/2/0 <-> R1 Serial0/2/0 has a '
              'saved-down endpoint. If active, check both interfaces and '
              'serial clocking. If unused, leaving it down is normal.',
          'fix_cli': [],
          'repairs': [
            {
              'id': 'R0:offline:link:1',
              'device': 'R0',
              'fix_cli': ['interface Serial0/2/0', 'no shutdown'],
            },
            {
              'id': 'R0:offline:link:1',
              'device': 'R1',
              'fix_cli': ['interface Serial0/2/0', 'no shutdown'],
            },
          ],
        },
        {
          'id': 'R0:offline:link:2',
          'kind': 'connected_interface_down',
          'severity': 'medium',
          'device': 'R0 <-> R2',
          'text':
              'Cabled link R0 Serial0/2/1 <-> R2 Serial0/2/1 has a '
              'saved-down endpoint. If active, check both interfaces.',
          'fix_cli': [],
          'repairs': [
            {
              'id': 'R0:offline:link:2',
              'device': 'R0',
              'fix_cli': ['interface Serial0/2/1', 'no shutdown'],
            },
            {
              'id': 'R0:offline:link:2',
              'device': 'R2',
              'fix_cli': ['interface Serial0/2/1', 'no shutdown'],
            },
          ],
        },
      ],
    },
    {'name': 'R1', 'type': 'Router', 'interfaces': [], 'findings': []},
    {'name': 'R2', 'type': 'Router', 'interfaces': [], 'findings': []},
  ],
  'links': [
    {'a': 'R0', 'aIf': 'Serial0/2/0', 'b': 'R1', 'bIf': 'Serial0/2/0'},
    {'a': 'R0', 'aIf': 'Serial0/2/1', 'b': 'R2', 'bIf': 'Serial0/2/1'},
  ],
};

void main() {
  late Map<String, dynamic> analysis;
  setUp(() {
    analysis = PktAnalysisChat.snapshot(
      _report(),
      path: r'C:\labs\office.pkt',
      name: 'office.pkt',
    );
  });

  test('initial text is a report and does not create repair actions', () {
    final text = PktAnalysisChat.reportText(analysis);
    expect(text, contains('3 devices and 2 links'));
    expect(text, contains('2 conditional'));
    expect(text, contains('R0 <-> R1'));
    expect(text, contains('nothing changed'));
    expect(text, isNot(contains('approve a fix below')));
  });

  test('shutdown explanation distinguishes active links from spare ports', () {
    final reply = PktAnalysisChat.answer(
      'why no shutdown is important?',
      analysis,
    );
    expect(reply, isNotNull);
    expect(reply!.text, contains('unused spare port should usually stay shut'));
    expect(reply.text, contains('2 cabled links'));
    expect(reply.text, contains('clock rate'));
    expect(
      reply.fixes,
      isEmpty,
      reason: 'a why question must never become a repair action',
    );
  });

  test('VLAN 1 shutdown with no management IP is explained as intentional', () {
    final reply = PktAnalysisChat.answer('why is VLAN 1 shut down?', analysis);
    expect(reply, isNotNull);
    expect(reply!.text, contains('separate from the physical switch ports'));
    expect(reply.text, contains('does not count an unaddressed VLAN 1 SVI'));
    expect(reply.fixes, isEmpty);
  });

  test('a vague request for more explanation asks which finding', () {
    final reply = PktAnalysisChat.answer(
      'explain more about this issue',
      analysis,
    );
    expect(reply, isNotNull);
    expect(reply!.text, contains('please name the device or interface'));
  });

  test('a specific explicit repair produces one reviewable batch card', () {
    final reply = PktAnalysisChat.answer('fix R0 Serial0/2/0', analysis);
    expect(reply, isNotNull);
    expect(reply!.fixes, hasLength(2));
    expect(reply.fixes.map((f) => f['device']), containsAll(['R0', 'R1']));
    expect(reply.text, contains('no shutdown'));
    expect(reply.text, contains('original file stays untouched'));
  });

  test('an ambiguous explicit repair asks which finding to change', () {
    final reply = PktAnalysisChat.answer('fix R0', analysis);
    expect(reply, isNotNull);
    expect(reply!.text, contains('Please name one device and interface'));
    expect(reply.fixes, isEmpty);
  });

  test('a what-if does not become an action proposal', () {
    final reply = PktAnalysisChat.answer('what if we fix R0?', analysis);
    expect(reply, isNull);
  });

  test('overview questions do not accidentally trigger a repair', () {
    final reply = PktAnalysisChat.answer('what should I fix first?', analysis);
    expect(reply, isNotNull);
    expect(reply!.text, contains('Offline review'));
    expect(reply.fixes, isEmpty);
  });

  test(
    'scan snapshot survives SessionState persistence and informs models',
    () {
      final saved = SessionState()
          .withCaptureAnalysis(
            path: r'C:\labs\office.pkt',
            name: 'office.pkt',
            analysisJson: jsonEncode(analysis),
          )
          .encode();
      final restored = SessionState.decode(saved);
      expect(restored.capturePath, r'C:\labs\office.pkt');
      expect(restored.captureName, 'office.pkt');
      expect(restored.captureAnalysisJson, isNotEmpty);
      final prompt = restored.promptBlock(userText: 'why is the link down?');
      expect(prompt, contains('R0 <-> R1'));
      expect(prompt, contains('read-only snapshot'));
      expect(prompt, isNot(contains(r'C:\labs\office.pkt')));
    },
  );

  group('reachability is reasoned over the scanned file', () {
    // A small LAN whose two PCs are cabled through SW0, with real addresses
    // in the interface rows - the shape a clean office-lab scan has.
    Map<String, dynamic> lanScan({
      Map<String, String> overrideIp = const {},
      Map<String, String> overrideStatus = const {},
      List<Map<String, String>> links = const [
        {
          'a': 'PC1',
          'aIf': 'FastEthernet0',
          'b': 'SW0',
          'bIf': 'FastEthernet0/1',
        },
        {
          'a': 'PC2',
          'aIf': 'FastEthernet0',
          'b': 'SW0',
          'bIf': 'FastEthernet0/2',
        },
      ],
    }) {
      String ip(String device) =>
          overrideIp[device] ??
          (device == 'PC1' ? '192.168.1.10' : '192.168.1.11');
      String status(String device) =>
          overrideStatus[device] ?? (device == 'PC1' ? 'up' : 'up');
      return PktAnalysisChat.snapshot(
        {
          'summary': {'device_count': 3, 'links': links.length},
          'devices': [
            {
              'name': 'PC1',
              'type': 'PC',
              'interfaces': [
                {
                  'name': 'FastEthernet0',
                  'status': status('PC1'),
                  'ip': ip('PC1'),
                },
              ],
              'findings': [],
            },
            {
              'name': 'PC2',
              'type': 'PC',
              'interfaces': [
                {
                  'name': 'FastEthernet0',
                  'status': status('PC2'),
                  'ip': ip('PC2'),
                },
              ],
              'findings': [],
            },
            {
              'name': 'SW0',
              'type': 'Switch',
              'interfaces': [
                {'name': 'FastEthernet0/1', 'status': 'up', 'ip': ''},
                {'name': 'FastEthernet0/2', 'status': 'up', 'ip': ''},
              ],
              'findings': [],
            },
          ],
          'links': links,
        },
        path: r'C:\labs\lan.pkt',
        name: 'lan.pkt',
      );
    }

    test('two addressed, cabled hosts get the honest can-prove answer', () {
      final reply = PktAnalysisChat.answer(
        "why can't PC1 ping PC2?",
        lanScan(),
      );
      expect(reply, isNotNull);
      expect(reply!.text, contains('192.168.1.10'));
      expect(reply.text, contains('PC1 -> SW0 -> PC2'));
      expect(
        reply.text,
        contains('cannot prove a live ping'),
        reason: 'the offline scan states its own limit',
      );
    });

    test('an unaddressed endpoint is named with its fix', () {
      final reply = PktAnalysisChat.answer(
        "why can't PC2 ping PC1?",
        lanScan(overrideIp: const {'PC2': ''}),
      );
      expect(reply, isNotNull);
      expect(reply!.text, contains('PC2 has no configured address'));
      expect(reply.text, contains('IP Configuration'));
    });

    test(
      'no cable path between the two ends is reported, with who IS cabled',
      () {
        final reply = PktAnalysisChat.answer(
          "why can't PC1 ping PC2?",
          lanScan(
            links: const [
              {
                'a': 'PC1',
                'aIf': 'FastEthernet0',
                'b': 'SW0',
                'bIf': 'FastEthernet0/1',
              },
            ],
          ),
        );
        expect(reply, isNotNull);
        expect(reply!.text, contains('no cable path between PC1 and PC2'));
        expect(reply.text, contains('PC2 has no cable at all'));
      },
    );

    test('an admin-down interface on the path names the exact port', () {
      final reply = PktAnalysisChat.answer(
        "why can't PC1 ping PC2?",
        lanScan(overrideStatus: const {'PC1': 'administratively down'}),
      );
      expect(reply, isNotNull);
      expect(
        reply!.text,
        contains('PC1 FastEthernet0 is administratively down'),
      );
      expect(reply.text, contains('no shutdown'));
    });

    test('a ping question about a non-device stays with the other answers', () {
      expect(
        PktAnalysisChat.answer("why can't PC1 ping the internet?", lanScan()),
        isNull,
      );
    });
  });

  group('follow-up clarity on clean and graded-lab scans', () {
    late Map<String, dynamic> labAnalysis;
    setUp(() {
      labAnalysis = {
        ...PktAnalysisChat.snapshot(
          {
            'summary': {'device_count': 6, 'links': 5},
            'linkCount': 5,
            'devices': [
              {
                'name': 'SW1',
                'type': 'Switch',
                'interfaces': [],
                'findings': [],
              },
              {
                'name': 'SW2',
                'type': 'Switch',
                'interfaces': [],
                'findings': [],
              },
            ],
            'links': const [],
          },
          path: r'C:\labs\labs-campus-vlan-build-topology.pkt',
          name: 'labs-campus-vlan-build-topology.pkt',
        ),
        'labReview': '0 of 50 assessed points earned\nVLAN 10 missing',
      };
    });

    test(
      '"What can this scan prove?" is answered offline without model key',
      () {
        final reply = PktAnalysisChat.answer(
          'What can this scan prove?',
          labAnalysis,
        );
        expect(reply, isNotNull);
        expect(reply!.text, contains('What this offline scan'));
        expect(reply.text, contains('cannot verify live ICMP pings'));
        expect(reply.fixes, isEmpty);
      },
    );

    test(
      'overview and issue paraphrases surface labReview instead of clean',
      () {
        for (final prompt in const [
          'What should I fix first?',
          'what is wrong with this file ?',
          'what issues in it ?',
        ]) {
          final reply = PktAnalysisChat.answer(prompt, labAnalysis);
          expect(reply, isNotNull, reason: prompt);
          expect(reply!.text, contains('Lab rubric review'), reason: prompt);
          expect(reply.text, contains('VLAN 10 missing'), reason: prompt);
          expect(
            reply.text,
            isNot(contains('Nothing in the saved configuration')),
            reason: prompt,
          );
        }
      },
    );

    test('"can tou fix it ?" on a labReview scan explains next steps', () {
      final reply = PktAnalysisChat.answer('can tou fix it ?', labAnalysis);
      expect(reply, isNotNull);
      expect(reply!.text, contains('Automatic one-click `.pkt` patching'));
      expect(reply.text, contains('VLAN 10 missing'));
      expect(reply.fixes, isEmpty);
    });

    test('"fix the plan" hands off instead of hijacking plan repair', () {
      expect(PktAnalysisChat.answer('fix the plan', labAnalysis), isNull);
    });

    test('"fix it" on a clean non-lab scan does not loop back to findings', () {
      final reply = PktAnalysisChat.answer('fix it', lanScanClean());
      expect(reply, isNotNull);
      expect(reply!.text, contains('found no auto-repairable faults'));
      expect(reply.text, isNot(contains('Ask “what should I fix first?”')));
    });

    test('error and warning questions never fall through on captures', () {
      final clean = lanScanClean();
      for (final prompt in const [
        'what errors in this file  ?',
        'any errors in this file?',
        'list the errors',
        'what warnings are in it?',
      ]) {
        final cleanReply = PktAnalysisChat.answer(prompt, clean);
        expect(cleanReply, isNotNull, reason: prompt);
        expect(
          cleanReply!.text,
          contains('Nothing in the saved configuration'),
          reason: prompt,
        );

        final labReply = PktAnalysisChat.answer(prompt, labAnalysis);
        expect(labReply, isNotNull, reason: prompt);
        expect(labReply!.text, contains('Lab rubric review'), reason: prompt);
      }
    });

    test(
      'clean non-lab scan omits fix-first chip and avoids duplicate report',
      () {
        final clean = lanScanClean();
        final chips = PktAnalysisChat.quickRepliesFor(clean);
        expect(chips, isNot(contains('What should I fix first?')));
        expect(chips, contains('Show devices'));

        final reply = PktAnalysisChat.answer('What should I fix first?', clean);
        expect(reply, isNotNull);
        expect(reply!.text, contains('no saved faults queued to fix first'));
        expect(reply.text, isNot(equals(PktAnalysisChat.reportText(clean))));
      },
    );
  });

  group('checkPing is conclusive when the saved proof is complete', () {
    // Fixtures mirror the viewer path: an audit-shaped report through
    // PktAnalysisChat.snapshot(forPing: true), as pkt_viewer_test does.
    Map<String, dynamic> dev(
      String name,
      String type, {
      List<Map<String, dynamic>> interfaces = const [],
      String config = '',
      bool configObserved = true,
      List<Map<String, dynamic>> switchports = const [],
      List<int> vlans = const [],
      List<Map<String, dynamic>> dhcpPools = const [],
      List<Map<String, dynamic>> routes = const [],
    }) => {
      'name': name,
      'type': type,
      'config': config,
      'configObserved': configObserved,
      'interfaces': interfaces,
      'switchports': switchports,
      'vlans': vlans,
      'dhcpPools': dhcpPools,
      'routes': routes,
      'findings': const [],
    };

    Map<String, dynamic> iface(
      String name, {
      String ip = '',
      String mask = '',
      String gateway = '',
      bool? dhcp,
      String status = 'up',
    }) {
      final row = <String, dynamic>{
        'name': name,
        'status': status,
        'ip': ip,
        'mask': mask,
        'gateway': gateway,
      };
      if (dhcp != null) row['dhcp'] = dhcp;
      return row;
    }

    Map<String, dynamic> host(
      String name, {
      required String ip,
      String mask = '255.255.255.0',
      String gateway = '',
      bool dhcp = false,
      String type = 'PC',
    }) => dev(
      name,
      type,
      interfaces: [
        iface(
          'FastEthernet0',
          ip: ip,
          mask: mask,
          gateway: gateway,
          dhcp: dhcp,
        ),
      ],
    );

    Map<String, dynamic> switchWithPorts(
      String name,
      List<String> ports, {
      String config = '',
      bool configObserved = true,
      List<Map<String, dynamic>> switchports = const [],
      List<int> vlans = const [1],
      String portStatus = 'up',
    }) => dev(
      name,
      'Switch',
      config: config,
      configObserved: configObserved,
      switchports: switchports,
      vlans: vlans,
      interfaces: [for (final p in ports) iface(p, status: portStatus)],
    );

    Map<String, dynamic> link(String a, String aIf, String b, String bIf) => {
      'a': a,
      'aIf': aIf,
      'b': b,
      'bIf': bIf,
    };

    Map<String, dynamic> analysisFor(
      List<Map<String, dynamic>> devices,
      List<Map<String, dynamic>> links,
    ) => PktAnalysisChat.snapshot(
      {
        'summary': {'device_count': devices.length, 'links': links.length},
        'linkCount': links.length,
        'inventoryComplete': true,
        'devices': devices,
        'links': links,
      },
      path: r'C:\labs\viewer.pkt',
      name: 'viewer.pkt',
      forPing: true,
    );

    test('saved dot1Q addresses are bound to the cabled port and tag', () {
      Map<String, dynamic> scenario({
        String parent = 'GigabitEthernet0/1',
        int tag = 30,
        bool acl = false,
        bool native = false,
      }) => analysisFor(
        [
          host('PC49', ip: '192.168.13.13', gateway: '192.168.13.1'),
          host('PC92', ip: '192.168.10.16', gateway: '192.168.10.1'),
          switchWithPorts(
            'SW3',
            ['FastEthernet0/1', 'FastEthernet0/16'],
            vlans: [30],
            switchports: [
              {
                'interface': 'FastEthernet0/1',
                'mode': 'trunk',
                'nativeVlan': 1,
                'allowedVlans': [30],
              },
              {
                'interface': 'FastEthernet0/16',
                'mode': 'access',
                'accessVlan': 30,
              },
            ],
          ),
          dev(
            'R3',
            'Router',
            interfaces: [
              iface('GigabitEthernet0/1'),
              iface(
                'GigabitEthernet0/2',
                ip: '192.168.10.1',
                mask: '255.255.255.0',
              ),
            ],
            config: [
              'interface $parent.77',
              ' encapsulation dot1Q $tag${native ? " native" : ""}',
              ' ip address 192.168.13.1 255.255.255.0',
              if (acl) ' ip access-group BLOCK in',
              '!',
              'interface $parent.77',
              ' ip helper-address 192.168.20.18',
              '!',
              if (acl) ...[
                'ip access-list extended BLOCK',
                ' deny icmp any any',
              ],
            ].join('\n'),
          ),
        ],
        [
          link('PC49', 'FastEthernet0', 'SW3', 'FastEthernet0/16'),
          link('SW3', 'FastEthernet0/1', 'R3', 'GigabitEthernet0/1'),
          link('R3', 'GigabitEthernet0/2', 'PC92', 'FastEthernet0'),
        ],
      );

      PktAnalysisReply run(Map<String, dynamic> analysis) =>
          PktAnalysisChat.checkPing(
            analysis,
            source: 'PC49',
            destination: 'PC92',
          );

      final working = scenario();
      expect(run(working).pingStatus, PktPingStatus.likelyReachable);
      expect(PktAnalysisChat.designChecks(working), isEmpty);

      final wrongPort = scenario(parent: 'GigabitEthernet0/0');
      expect(run(wrongPort).pingStatus, PktPingStatus.blocked);
      expect(run(wrongPort).text, contains('toward SW3'));
      expect(PktAnalysisChat.designChecks(wrongPort), isNotEmpty);

      for (final mismatch in [scenario(tag: 20), scenario(native: true)]) {
        expect(run(mismatch).pingStatus, PktPingStatus.blocked);
        expect(run(mismatch).text, contains('tagging does not match'));
        expect(PktAnalysisChat.designChecks(mismatch), isNotEmpty);
      }
      expect(run(scenario(acl: true)).pingStatus, PktPingStatus.inconclusive);
    });

    String emptySwitchConfig(String name, List<String> ports) => [
      'hostname $name',
      for (final p in ports) ...['!', 'interface $p'],
    ].join('\n');

    test(
      'same-subnet PC-SW-PC addressed and up is reachable, not inconclusive',
      () {
        // The on-device case: a default 2960 whose access ports carry no
        // switchport lines at all (default access VLAN 1), both PCs static.
        final analysis = analysisFor(
          [
            host('PC8', ip: '192.168.1.17'),
            host('PC1', ip: '192.168.1.10'),
            switchWithPorts(
              'SW1',
              ['FastEthernet0/1', 'FastEthernet0/2'],
              config: emptySwitchConfig('SW1', [
                'FastEthernet0/1',
                'FastEthernet0/2',
              ]),
            ),
          ],
          [
            link('PC8', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
            link('SW1', 'FastEthernet0/2', 'PC1', 'FastEthernet0'),
          ],
        );
        final reply = PktAnalysisChat.checkPing(
          analysis,
          source: 'PC8',
          destination: 'PC1',
        );
        expect(reply.pingStatus, PktPingStatus.likelyReachable);
        expect(reply.pingPath, ['PC8', 'SW1', 'PC1']);
        expect(reply.text, contains('Reachable:'));
        expect(reply.text, contains('192.168.1.0/24'));
        expect(reply.text, contains('VLAN 1'));
        expect(
          reply.text,
          contains('No packets were sent'),
          reason: 'the honest offline footer stays on a conclusive verdict',
        );
        expect(reply.text, contains('runtime ICMP in Packet Tracer'));
      },
    );

    test('a shutdown dest port on the switch is blocked, naming the port', () {
      final analysis = analysisFor(
        [
          host('PC8', ip: '192.168.1.17'),
          host('PC1', ip: '192.168.1.10'),
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'FastEthernet0/2'],
            config: [
              'hostname SW1',
              '!',
              'interface FastEthernet0/1',
              '!',
              'interface FastEthernet0/2',
              ' shutdown',
            ].join('\n'),
          ),
        ],
        [
          link('PC8', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'FastEthernet0/2', 'PC1', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC8',
        destination: 'PC1',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.pingPath, ['PC8', 'SW1', 'PC1']);
      expect(reply.text, contains('SW1 FastEthernet0/2'));
      expect(reply.text, contains('administratively down'));
    });

    test('dest with no IP and no DHCP server anywhere is blocked', () {
      final analysis = analysisFor(
        [
          host('PC8', ip: '192.168.1.17'),
          host('PC1', ip: '', mask: '', dhcp: true),
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'FastEthernet0/2'],
            config: emptySwitchConfig('SW1', [
              'FastEthernet0/1',
              'FastEthernet0/2',
            ]),
          ),
        ],
        [
          link('PC8', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'FastEthernet0/2', 'PC1', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC8',
        destination: 'PC1',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.pingPath, ['PC8', 'SW1', 'PC1']);
      expect(reply.text, contains('PC1 is set to DHCP'));
      expect(reply.text, contains('DHCP would fail: no server'));
    });

    test('dest with no IP but a DHCP pool on its subnet is inconclusive: '
        'a lease is runtime state', () {
      final srv = host('SRV1', ip: '192.168.1.5', type: 'Server');
      srv['dhcpPools'] = [
        {
          'name': 'LAN',
          'network': '192.168.1.0',
          'mask': '255.255.255.0',
          'gateway': '192.168.1.1',
          'startIp': '192.168.1.100',
          'enabled': true,
        },
      ];
      final analysis = analysisFor(
        [
          host('PC8', ip: '192.168.1.17'),
          host('PC1', ip: '', mask: '', dhcp: true),
          srv,
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'FastEthernet0/2', 'FastEthernet0/3'],
            config: emptySwitchConfig('SW1', [
              'FastEthernet0/1',
              'FastEthernet0/2',
              'FastEthernet0/3',
            ]),
          ),
        ],
        [
          link('PC8', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'FastEthernet0/2', 'PC1', 'FastEthernet0'),
          link('SW1', 'FastEthernet0/3', 'SRV1', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC8',
        destination: 'PC1',
      );
      expect(reply.pingStatus, PktPingStatus.inconclusive);
      expect(reply.pingPath, ['PC8', 'SW1', 'PC1']);
      expect(reply.text, contains('DHCP pool for 192.168.1.0/24'));
      expect(reply.text, contains('SRV1'));
      expect(reply.text, contains('cannot prove'));
    });

    test(
      'different access VLANs on one switch are a blocked VLAN mismatch',
      () {
        final analysis = analysisFor(
          [
            host('PC1', ip: '192.168.1.10'),
            host('PC2', ip: '192.168.1.11'),
            switchWithPorts(
              'SW1',
              ['FastEthernet0/1', 'FastEthernet0/2'],
              config: [
                'hostname SW1',
                '!',
                'interface FastEthernet0/1',
                ' switchport mode access',
                ' switchport access vlan 10',
                '!',
                'interface FastEthernet0/2',
                ' switchport mode access',
                ' switchport access vlan 20',
              ].join('\n'),
              switchports: [
                {
                  'interface': 'FastEthernet0/1',
                  'mode': 'access',
                  'accessVlan': 10,
                },
                {
                  'interface': 'FastEthernet0/2',
                  'mode': 'access',
                  'accessVlan': 20,
                },
              ],
              vlans: [10, 20],
            ),
          ],
          [
            link('PC1', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
            link('SW1', 'FastEthernet0/2', 'PC2', 'FastEthernet0'),
          ],
        );
        final reply = PktAnalysisChat.checkPing(
          analysis,
          source: 'PC1',
          destination: 'PC2',
        );
        expect(reply.pingStatus, PktPingStatus.blocked);
        expect(reply.pingPath, ['PC1', 'SW1', 'PC2']);
        expect(reply.text, contains('VLAN mismatch'));
        expect(reply.text, contains('VLAN 10'));
        expect(reply.text, contains('VLAN 20'));
      },
    );

    test('access VLANs that change across a trunk segment are blocked', () {
      final analysis = analysisFor(
        [
          host('PC1', ip: '192.168.1.10'),
          host('PC2', ip: '192.168.1.11'),
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'GigabitEthernet0/1'],
            config: [
              'hostname SW1',
              '!',
              'interface FastEthernet0/1',
              ' switchport access vlan 10',
              '!',
              'interface GigabitEthernet0/1',
              ' switchport mode trunk',
              ' switchport trunk allowed vlan 10,20',
            ].join('\n'),
            switchports: [
              {
                'interface': 'FastEthernet0/1',
                'mode': 'access',
                'accessVlan': 10,
              },
              {
                'interface': 'GigabitEthernet0/1',
                'mode': 'trunk',
                'allowedVlans': [10, 20],
              },
            ],
            vlans: [10, 20],
          ),
          switchWithPorts(
            'SW2',
            ['GigabitEthernet0/1', 'FastEthernet0/1'],
            config: [
              'hostname SW2',
              '!',
              'interface GigabitEthernet0/1',
              ' switchport mode trunk',
              ' switchport trunk allowed vlan 10,20',
              '!',
              'interface FastEthernet0/1',
              ' switchport access vlan 20',
            ].join('\n'),
            switchports: [
              {
                'interface': 'GigabitEthernet0/1',
                'mode': 'trunk',
                'allowedVlans': [10, 20],
              },
              {
                'interface': 'FastEthernet0/1',
                'mode': 'access',
                'accessVlan': 20,
              },
            ],
            vlans: [10, 20],
          ),
        ],
        [
          link('PC1', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'GigabitEthernet0/1', 'SW2', 'GigabitEthernet0/1'),
          link('SW2', 'FastEthernet0/1', 'PC2', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.pingPath, ['PC1', 'SW1', 'SW2', 'PC2']);
      expect(reply.text, contains('VLAN mismatch across segment'));
      expect(reply.text, contains('VLAN 10'));
      expect(reply.text, contains('VLAN 20'));
    });

    Map<String, dynamic> routerDevice(
      String name,
      List<Map<String, dynamic>> ifaces, {
      List<String> configLines = const [],
      List<Map<String, dynamic>> routes = const [],
    }) => dev(
      name,
      'Router',
      interfaces: ifaces,
      config: configLines.join('\n'),
      routes: routes,
    );

    List<Map<String, dynamic>> singleRouterDevices({
      bool withAclDeny = false,
    }) => [
      host('PC1', ip: '192.168.10.10', gateway: '192.168.10.1'),
      host('PC2', ip: '192.168.20.10', gateway: '192.168.20.1'),
      switchWithPorts(
        'SW1',
        ['FastEthernet0/1', 'GigabitEthernet0/1'],
        config: emptySwitchConfig('SW1', [
          'FastEthernet0/1',
          'GigabitEthernet0/1',
        ]),
      ),
      switchWithPorts(
        'SW2',
        ['GigabitEthernet0/1', 'FastEthernet0/1'],
        config: emptySwitchConfig('SW2', [
          'GigabitEthernet0/1',
          'FastEthernet0/1',
        ]),
      ),
      routerDevice(
        'R1',
        [
          iface(
            'GigabitEthernet0/0',
            ip: '192.168.10.1',
            mask: '255.255.255.0',
          ),
          iface(
            'GigabitEthernet0/1',
            ip: '192.168.20.1',
            mask: '255.255.255.0',
          ),
        ],
        configLines: [
          'hostname R1',
          if (withAclDeny)
            'access-list 110 deny icmp 192.168.10.0 0.0.0.255 192.168.20.0 0.0.0.255',
          '!',
          'interface GigabitEthernet0/0',
          ' ip address 192.168.10.1 255.255.255.0',
          if (withAclDeny) ' ip access-group 110 in',
          ' no shutdown',
          '!',
          'interface GigabitEthernet0/1',
          ' ip address 192.168.20.1 255.255.255.0',
          ' no shutdown',
        ],
      ),
    ];

    List<Map<String, dynamic>> singleRouterLinks() => [
      link('PC1', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
      link('SW1', 'GigabitEthernet0/1', 'R1', 'GigabitEthernet0/0'),
      link('R1', 'GigabitEthernet0/1', 'SW2', 'GigabitEthernet0/1'),
      link('SW2', 'FastEthernet0/1', 'PC2', 'FastEthernet0'),
    ];

    test('one router with both LANs connected directly is reachable', () {
      final analysis = analysisFor(singleRouterDevices(), singleRouterLinks());
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.likelyReachable);
      expect(reply.pingPath, ['PC1', 'SW1', 'R1', 'SW2', 'PC2']);
      expect(reply.text, contains('Reachable:'));
      expect(reply.text, contains('default gateways'));
    });

    test('shortest cable path is not proof of the active routed path', () {
      final allLinks = singleRouterLinks();
      final devices = singleRouterDevices()
        ..add(
          routerDevice(
            'Shortcut',
            [
              iface(
                'GigabitEthernet0/0',
                ip: '203.0.113.1',
                mask: '255.255.255.0',
              ),
            ],
            configLines: ['hostname Shortcut', 'interface GigabitEthernet0/0'],
          ),
        );
      final analysis = analysisFor(devices, [
        allLinks.first,
        link('SW1', 'FastEthernet0/2', 'Shortcut', 'GigabitEthernet0/0'),
        link('Shortcut', 'GigabitEthernet0/1', 'SW2', 'FastEthernet0/2'),
        ...allLinks.skip(1),
      ]);
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.inconclusive);
      expect(reply.text, contains('Another cable path exists'));
      expect(reply.text, isNot(contains('assign')));
    });

    test('an ICMP deny ACL applied on the router is blocked', () {
      final analysis = analysisFor(
        singleRouterDevices(withAclDeny: true),
        singleRouterLinks(),
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.pingPath, ['PC1', 'SW1', 'R1', 'SW2', 'PC2']);
      expect(reply.text, contains('ACL on **R1**'));
      expect(reply.text, contains('denies ICMP'));
      expect(reply.text, contains('access-list 110 deny icmp'));
    });

    Map<String, dynamic> twoRouterAnalysis({required bool r2ReturnRoute}) =>
        analysisFor(
          [
            host('PC1', ip: '192.168.10.10', gateway: '192.168.10.1'),
            host('PC2', ip: '192.168.20.10', gateway: '192.168.20.1'),
            switchWithPorts(
              'SW1',
              ['FastEthernet0/1', 'GigabitEthernet0/1'],
              config: emptySwitchConfig('SW1', [
                'FastEthernet0/1',
                'GigabitEthernet0/1',
              ]),
            ),
            switchWithPorts(
              'SW2',
              ['GigabitEthernet0/1', 'FastEthernet0/1'],
              config: emptySwitchConfig('SW2', [
                'GigabitEthernet0/1',
                'FastEthernet0/1',
              ]),
            ),
            routerDevice(
              'R1',
              [
                iface(
                  'GigabitEthernet0/0',
                  ip: '192.168.10.1',
                  mask: '255.255.255.0',
                ),
                iface(
                  'GigabitEthernet0/1',
                  ip: '10.0.0.1',
                  mask: '255.255.255.252',
                ),
              ],
              configLines: const [
                'hostname R1',
                '!',
                'interface GigabitEthernet0/0',
                ' ip address 192.168.10.1 255.255.255.0',
                ' no shutdown',
                '!',
                'interface GigabitEthernet0/1',
                ' ip address 10.0.0.1 255.255.255.252',
                ' no shutdown',
                '!',
                'ip route 192.168.20.0 255.255.255.0 10.0.0.2',
              ],
              routes: [
                {
                  'kind': 'static',
                  'network': '192.168.20.0',
                  'mask': '255.255.255.0',
                  'nextHop': '10.0.0.2',
                },
              ],
            ),
            routerDevice(
              'R2',
              [
                iface(
                  'GigabitEthernet0/0',
                  ip: '10.0.0.2',
                  mask: '255.255.255.252',
                ),
                iface(
                  'GigabitEthernet0/1',
                  ip: '192.168.20.1',
                  mask: '255.255.255.0',
                ),
              ],
              configLines: [
                'hostname R2',
                '!',
                'interface GigabitEthernet0/0',
                ' ip address 10.0.0.2 255.255.255.252',
                ' no shutdown',
                '!',
                'interface GigabitEthernet0/1',
                ' ip address 192.168.20.1 255.255.255.0',
                ' no shutdown',
                if (r2ReturnRoute) ...[
                  '!',
                  'ip route 192.168.10.0 255.255.255.0 10.0.0.1',
                ],
              ],
              routes: r2ReturnRoute
                  ? [
                      {
                        'kind': 'static',
                        'network': '192.168.10.0',
                        'mask': '255.255.255.0',
                        'nextHop': '10.0.0.1',
                      },
                    ]
                  : const [],
            ),
          ],
          [
            link('PC1', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
            link('SW1', 'GigabitEthernet0/1', 'R1', 'GigabitEthernet0/0'),
            link('R1', 'GigabitEthernet0/1', 'R2', 'GigabitEthernet0/0'),
            link('R2', 'GigabitEthernet0/1', 'SW2', 'GigabitEthernet0/1'),
            link('SW2', 'FastEthernet0/1', 'PC2', 'FastEthernet0'),
          ],
        );

    test('a missing return route on the far router is blocked', () {
      final reply = PktAnalysisChat.checkPing(
        twoRouterAnalysis(r2ReturnRoute: false),
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.pingPath, ['PC1', 'SW1', 'R1', 'R2', 'SW2', 'PC2']);
      expect(reply.text, contains('R2'));
      expect(reply.text, contains('return route'));
    });

    test('both static routes saved across two routers is reachable', () {
      final reply = PktAnalysisChat.checkPing(
        twoRouterAnalysis(r2ReturnRoute: true),
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.likelyReachable);
      expect(reply.pingPath, ['PC1', 'SW1', 'R1', 'R2', 'SW2', 'PC2']);
      expect(reply.text, contains('Reachable:'));
      expect(reply.text, contains('default gateways'));
    });

    test('different subnets on one switch with no router are blocked', () {
      final analysis = analysisFor(
        [
          host('PC1', ip: '192.168.1.10', gateway: '192.168.1.1'),
          host('PC2', ip: '192.168.2.10', gateway: '192.168.2.1'),
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'FastEthernet0/2'],
            config: emptySwitchConfig('SW1', [
              'FastEthernet0/1',
              'FastEthernet0/2',
            ]),
          ),
        ],
        [
          link('PC1', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'FastEthernet0/2', 'PC2', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.blocked);
      expect(reply.text, contains('different subnets'));
      expect(reply.text, contains('no router or firewall'));
    });

    test('an undecoded switch config stays inconclusive, naming the gap', () {
      final analysis = analysisFor(
        [
          host('PC8', ip: '192.168.1.17'),
          host('PC1', ip: '192.168.1.10'),
          switchWithPorts(
            'SW1',
            ['FastEthernet0/1', 'FastEthernet0/2'],
            configObserved: false,
            portStatus: 'unknown',
          ),
        ],
        [
          link('PC8', 'FastEthernet0', 'SW1', 'FastEthernet0/1'),
          link('SW1', 'FastEthernet0/2', 'PC1', 'FastEthernet0'),
        ],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC8',
        destination: 'PC1',
      );
      expect(reply.pingStatus, PktPingStatus.inconclusive);
      expect(reply.pingPath, ['PC8', 'SW1', 'PC1']);
      expect(reply.text, contains('Inconclusive:'));
      expect(reply.text, contains('SW1'));
      expect(reply.text, contains('not decoded'));
    });

    test('a direct PC-to-PC cable in one subnet is reachable', () {
      final analysis = analysisFor(
        [host('PC1', ip: '192.168.1.10'), host('PC2', ip: '192.168.1.11')],
        [link('PC1', 'FastEthernet0', 'PC2', 'FastEthernet0')],
      );
      final reply = PktAnalysisChat.checkPing(
        analysis,
        source: 'PC1',
        destination: 'PC2',
      );
      expect(reply.pingStatus, PktPingStatus.likelyReachable);
      expect(reply.pingPath, ['PC1', 'PC2']);
    });
  });
}

Map<String, dynamic> lanScanClean() => PktAnalysisChat.snapshot(
  const {
    'summary': {'device_count': 2, 'links': 1},
    'devices': [
      {'name': 'PC1', 'type': 'PC', 'interfaces': [], 'findings': []},
      {'name': 'PC2', 'type': 'PC', 'interfaces': [], 'findings': []},
    ],
    'links': [
      {'a': 'PC1', 'aIf': 'Fa0', 'b': 'PC2', 'bIf': 'Fa0'},
    ],
  },
  path: r'C:\labs\clean.pkt',
  name: 'clean.pkt',
);
