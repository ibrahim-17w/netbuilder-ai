import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/phrasing_memory_service.dart';
import 'package:net_builder/services/pkt/ai_intent_translator.dart';
import 'package:net_builder/services/pkt/cli_output_diagnostics.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_edit_request_parser.dart';
import 'package:net_builder/services/pkt/pkt_goal_recipes.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';

Map<String, dynamic> _sampleAnalysis({String path = ''}) => {
  'name': 'lab.pkt',
  if (path.isNotEmpty) 'path': path,
  'deviceCount': 6,
  'linkCount': 5,
  'devices': [
    {
      'name': 'R1',
      'type': 'router',
      'model': '2911',
      'routes': [
        {
          'kind': 'ospf',
          'network': '10.0.0.0',
          'mask': '255.255.255.0',
          'area': '0',
        },
      ],
    },
    {
      'name': 'R2',
      'type': 'router',
      'model': '2911',
      'routes': [
        {
          'kind': 'static',
          'network': '0.0.0.0',
          'mask': '0.0.0.0',
          'nextHop': '172.16.0.1',
        },
      ],
    },
    {
      'name': 'SW1',
      'type': 'switch',
      'model': '2960-24TT',
      'vlans': [1, 10, 20],
      'switchports': [
        {'port': 'FastEthernet0/1', 'mode': 'access', 'accessVlan': 10},
        {
          'port': 'GigabitEthernet0/1',
          'mode': 'trunk',
          'nativeVlan': 1,
          'trunkAllowed': '10,20',
        },
      ],
    },
    {'name': 'PC1', 'type': 'pc', 'model': 'PC-PT'},
    {'name': 'PC2', 'type': 'pc', 'model': 'PC-PT'},
    {
      'name': 'SRV1',
      'type': 'server',
      'model': 'Server-PT',
      'services': ['dhcp', 'dns'],
      'dhcpPools': [
        {
          'name': 'LAN1',
          'network': '192.168.10.0',
          'mask': '255.255.255.0',
          'startIp': '192.168.10.10',
          'gateway': '192.168.10.1',
          'enabled': true,
        },
      ],
    },
  ],
  'interfaces': [
    {
      'device': 'R1',
      'name': 'GigabitEthernet0/0',
      'status': 'up',
      'ip': '192.168.10.1',
      'mask': '255.255.255.0',
    },
    {
      'device': 'R1',
      'name': 'Serial0/0/0',
      'status': 'up',
      'ip': '172.16.0.1',
      'mask': '255.255.255.252',
    },
    {
      'device': 'R2',
      'name': 'Serial0/0/0',
      'status': 'up',
      'ip': '172.16.0.2',
      'mask': '255.255.255.252',
    },
    {
      'device': 'R2',
      'name': 'GigabitEthernet0/0',
      'status': 'admin-down',
      'ip': '192.168.20.1',
      'mask': '255.255.255.0',
    },
    {
      'device': 'PC1',
      'name': 'FastEthernet0',
      'status': 'up',
      'ip': '192.168.10.10',
      'mask': '255.255.255.0',
      'dhcp': false,
    },
    {
      'device': 'PC2',
      'name': 'FastEthernet0',
      'status': 'up',
      'ip': '0.0.0.0',
      'mask': '0.0.0.0',
      'dhcp': true,
    },
    {
      'device': 'SRV1',
      'name': 'FastEthernet0',
      'status': 'up',
      'ip': '192.168.10.5',
      'mask': '255.255.255.0',
      'dhcp': false,
    },
  ],
  'links': [
    {
      'a': 'R1',
      'aIf': 'GigabitEthernet0/0',
      'b': 'SW1',
      'bIf': 'GigabitEthernet0/1',
    },
    {'a': 'R1', 'aIf': 'Serial0/0/0', 'b': 'R2', 'bIf': 'Serial0/0/0'},
    {'a': 'PC1', 'aIf': 'FastEthernet0', 'b': 'SW1', 'bIf': 'FastEthernet0/1'},
    {'a': 'PC2', 'aIf': 'FastEthernet0', 'b': 'SW1', 'bIf': 'FastEthernet0/2'},
    {'a': 'SRV1', 'aIf': 'FastEthernet0', 'b': 'SW1', 'bIf': 'FastEthernet0/3'},
  ],
  'findings': [],
};

void main() {
  tearDown(() => PhrasingMemoryService.clearIndex());

  group('Wave 3: Fuzzy typos and compound requests', () {
    test(
      'Damerau-Levenshtein corrects domain typos while leaving data/stoplist intact',
      () {
        expect(
          SemanticIntentNormalizer.normalize(
            'configur R1 inteface Gi0/1 gatway 192.168.10.1',
          ),
          'configure R1 interface Gi0/1 gateway 192.168.10.1',
        );
        expect(
          SemanticIntentNormalizer.normalize('could PC1 reach SRV1 netwrok'),
          'could PC1 reach SRV1 network',
        );
        expect(
          SemanticIntentNormalizer.normalize('troublshoot ospf neighbros'),
          'troubleshoot ospf neighbors',
        );
        expect(
          SemanticIntentNormalizer.normalize(
            'what should i use for remote access to the office?',
            keepQuestionMark: true,
          ),
          'what should i use for remote access to the office?',
        );
        expect(
          SemanticIntentNormalizer.normalize('what warnings'),
          'what warnings',
        );
        expect(
          SemanticIntentNormalizer.normalize('unable to ping'),
          'unable to ping',
        );
        expect(
          SemanticIntentNormalizer.normalize('block tcp traffic'),
          'block tcp traffic',
        );
        expect(
          SemanticIntentNormalizer.normalize('routed port'),
          'routed port',
        );
      },
    );

    test(
      'compound request combines multiple surgical edits and Q&A atomically',
      () {
        final analysis = _sampleAnalysis();
        final reply = PktAnalysisChat.answer(
          'rename R2 to BranchR2; enable port security on SW1 Fa0/1; show DHCP pools',
          analysis,
        );
        expect(reply, isNotNull);
        expect(reply!.fixes.length, 2);
        expect(
          reply.fixes.any(
            (f) => (f['structural'] as Map?)?['action'] == 'rename_device',
          ),
          isTrue,
        );
        expect(
          reply.fixes.any(
            (f) =>
                (f['fix_cli'] as List?)?.contains('switchport port-security') ==
                true,
          ),
          isTrue,
        );
        expect(reply.text, contains('LAN1'));
      },
    );
  });

  group('Wave 4: CLI output diagnostics and richer .pkt Q&A', () {
    test(
      'recognizes all 7 CLI diagnostic outputs and cross-checks .pkt save',
      () {
        const shIpInt = '''
R2#show ip interface brief
Interface              IP-Address      OK? Method Status                Protocol
GigabitEthernet0/0     192.168.20.1    YES manual administratively down down
Serial0/0/0            172.16.0.2      YES manual up                    up
''';
        final diag = CliOutputDiagnostics.analyze(
          shIpInt,
          analysis: _sampleAnalysis(),
        );
        expect(diag, isNotNull);
        expect(diag!.text, contains('Administratively shut down'));
        expect(diag.fixes, hasLength(1));
        expect(diag.fixes.first['device'], 'R2');
        expect(diag.fixes.first['fix_cli'], contains('no shutdown'));

        const ospfNbr = '''
Neighbor ID     Pri   State           Dead Time   Address         Interface
1.1.1.1           1   EXSTART/DR      00:00:34    172.16.0.1      Serial0/0/0
''';
        final ospfDiag = CliOutputDiagnostics.analyze(ospfNbr);
        expect(ospfDiag?.text, contains('IP MTU mismatch'));

        const shRoute = '''
Gateway of last resort is not set
C    192.168.10.0/24 is directly connected, GigabitEthernet0/0
O    10.0.0.0/24 [110/65] via 172.16.0.2, 00:01:02, Serial0/0/0
''';
        final routeDiag = CliOutputDiagnostics.analyze(shRoute);
        expect(routeDiag?.text, contains('Gateway of last resort is not set'));

        const trunk = '''
Port        Mode         Encapsulation  Status        Native vlan
Gi0/1       on           802.1q         trunking      99
''';
        expect(
          CliOutputDiagnostics.analyze(trunk)?.text,
          contains('native VLAN `99`'),
        );

        const vlanBrief = '''
VLAN Name                             Status    Ports
1    default                          active    Fa0/4
20   GUEST                            suspended
''';
        expect(
          CliOutputDiagnostics.analyze(vlanBrief)?.text,
          contains('Non-active VLANs'),
        );

        const ipconfig = '''
IPv4 Address. . . . . . . . . . . : 169.254.12.5
Subnet Mask . . . . . . . . . . . : 255.255.0.0
Default Gateway . . . . . . . . . :
''';
        final ipDiag = CliOutputDiagnostics.analyze(
          ipconfig,
          analysis: _sampleAnalysis(),
        );
        expect(ipDiag?.text, contains('APIPA'));
        expect(ipDiag?.text, contains('SRV1'));

        const ping = '''
Pinging 192.168.20.10 with 32 bytes of data:
Request timed out.
Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)
''';
        expect(
          CliOutputDiagnostics.analyze(ping)?.text,
          contains('return route'),
        );

        final offline = OfflineAssistantService.reply(
          rawText: ospfNbr,
          normalized: ospfNbr,
          target: 'packet-tracer',
        );
        expect(offline.text, contains('IP MTU mismatch'));
      },
    );

    test(
      'answers diff, routes, switchports, free ports, and config summary',
      () {
        final before = _sampleAnalysis();
        final after = Map<String, dynamic>.from(_sampleAnalysis())
          ..['name'] = 'lab-fixed.pkt'
          ..['devices'] = [
            for (final d in (before['devices'] as List))
              Map<String, dynamic>.from(d as Map),
            {'name': 'PC3', 'type': 'pc', 'model': 'PC-PT'},
          ];

        final diffReply = PktAnalysisChat.answer(
          'what changed?',
          after,
          previousAnalysis: before,
        );
        expect(diffReply?.text, contains('Devices added: PC3'));

        final routeReply = PktAnalysisChat.answer('show routes on R1', before);
        expect(routeReply?.text, contains('192.168.10.0/24'));
        expect(routeReply?.text, contains('OSPF 10.0.0.0/24'));

        final trunkReply = PktAnalysisChat.answer(
          'which ports are trunks?',
          before,
        );
        expect(trunkReply?.text, contains('GigabitEthernet0/1'));

        final freeReply = PktAnalysisChat.answer(
          'which ports are free on SW1?',
          before,
        );
        expect(freeReply?.text, contains('FastEthernet0/4'));
        expect(freeReply?.text, isNot(contains('FastEthernet0/1,')));

        final cfgReply = PktAnalysisChat.answer('explain R1 config', before);
        expect(cfgReply?.text, contains('R1'));
        expect(cfgReply?.text, contains('192.168.10.1'));
      },
    );
  });

  group(
    'Wave 5: Structural rename_device, next-tier recipes, and phrasing memory',
    () {
      test(
        'rename_device updates XML/hostname in a real .pkt copy and guards collisions',
        () {
          final realPkt = File(
            r'c:\Users\L\Downloads\Telegram Desktop\routers-switches-pcs-dhcp.pkt',
          );
          if (!realPkt.existsSync()) return;

          final tmpDir = Directory.systemTemp.createTempSync(
            'netbuilder_rename_test_',
          );
          try {
            final copyPath = '${tmpDir.path}${Platform.pathSeparator}copy.pkt';
            realPkt.copySync(copyPath);

            final beforeReport = OnDevicePktBuilder.auditReport(
              File(copyPath).readAsBytesSync(),
              path: copyPath,
            );
            final beforeSnap = PktAnalysisChat.snapshot(
              beforeReport,
              path: copyPath,
              name: 'copy.pkt',
            );

            final parsed = PktEditRequestParser.parse(
              'rename R1 to CoreR1',
              beforeSnap,
            );
            expect(parsed, isNotNull);
            expect(
              parsed!.fixes.single['structural']['action'],
              'rename_device',
            );

            final applied = OnDevicePktFixer.applyFixes(
              sourcePath: copyPath,
              fixes: parsed.fixes,
              outDir: tmpDir,
              outName: 'renamed.pkt',
            );
            final outPath = '${applied['path']}';
            final afterReport = OnDevicePktBuilder.auditReport(
              File(outPath).readAsBytesSync(),
              path: outPath,
              includeConfigs: true,
            );
            final coreDev = (afterReport['devices'] as List)
                .whereType<Map>()
                .firstWhere((d) => d['name'] == 'CoreR1');
            expect('${coreDev['config']}', contains('hostname CoreR1'));
            expect(
              () => OnDevicePktFixer.applyFixes(
                sourcePath: outPath,
                fixes: [
                  {
                    'device': 'CoreR1',
                    'structural': {
                      'action': 'rename_device',
                      'device': 'CoreR1',
                      'newName': 'R2',
                    },
                  },
                ],
                outDir: tmpDir,
              ),
              throwsA(isA<OnDevicePktFixError>()),
            );
          } finally {
            tmpDir.deleteSync(recursive: true);
          }
        },
      );

      test(
        'multi-device goal recipes cover ROAS, NAT, ACL, L2 hardening, and router DHCP',
        () {
          final analysis = _sampleAnalysis();

          final roas = PktGoalRecipes.plan(
            'configure router on a stick for vlan 10 and vlan 20',
            analysis,
          );
          expect(roas?.fixes.length, 2);
          expect(
            roas!.fixes.first['fix_cli'],
            contains('encapsulation dot1Q 10'),
          );

          final nat = PktGoalRecipes.plan(
            'configure nat overload on R1',
            analysis,
          );
          expect(
            nat?.fixes.single['fix_cli'],
            contains(
              'ip nat inside source list 1 interface Serial0/0/0 overload',
            ),
          );

          final acl = PktGoalRecipes.plan(
            'configure acl block 192.168.10.0/24 from reaching 192.168.20.0/24',
            analysis,
          );
          expect(
            acl?.fixes.single['fix_cli'],
            contains('deny ip 192.168.10.0 0.0.0.255 192.168.20.0 0.0.0.255'),
          );

          final harden = PktGoalRecipes.plan(
            'enable portfast bpduguard and port security and stp root on SW1',
            analysis,
          );
          expect(harden?.fixes.length, greaterThanOrEqualTo(2));

          final rDhcp = PktGoalRecipes.plan(
            'configure router dhcp pools on routers',
            analysis,
          );
          expect(
            rDhcp?.fixes.first['fix_cli'],
            contains('ip dhcp excluded-address 192.168.10.1'),
          );
        },
      );

      test(
        'PhrasingMemoryService.rewriteForCaptureOrQa matches taught Q&A phrases',
        () {
          PhrasingMemoryService.setIndex([
            (
              phrasing: PhrasingMemoryService.normalizeKey(
                'check who gets ips automatically',
              ),
              rewrite: 'which pcs use dhcp',
            ),
          ]);
          final hit = PhrasingMemoryService.rewriteForCaptureOrQa(
            'check who gets ips automatically',
          );
          expect(hit?.rewrite, 'which pcs use dhcp');
          final reply = PktAnalysisChat.answer(hit!.rewrite, _sampleAnalysis());
          expect(reply?.text, contains('PC2'));
        },
      );
    },
  );

  group('Wave 6: Zero-hallucination AI intent translator', () {
    final analysis = _sampleAnalysis();

    test(
      'accepts valid canonical translation and executes deterministically',
      () async {
        final result = await AiIntentTranslator.translateAndValidate(
          question: 'who is leasing addresses?',
          analysis: analysis,
          callModel: ({required systemPrompt, required userPrompt}) async =>
              jsonEncode({
                'intent': 'query',
                'canonicalPrompt': 'show DHCP pools',
                'confidence': 0.95,
              }),
        );
        expect(result, isNotNull);
        expect(result!.canonicalPrompt, 'show DHCP pools');
        expect(
          result.reply.text,
          contains('_Interpreted as: "show DHCP pools"_'),
        );
        expect(result.reply.text, contains('SRV1'));
      },
    );

    test(
      'rejects hallucinated IPs, devices, passwords, low confidence, and unexecutable prompts',
      () async {
        // Hallucinated IP
        expect(
          await AiIntentTranslator.translateAndValidate(
            question: 'set R1 gateway',
            analysis: analysis,
            callModel: ({required systemPrompt, required userPrompt}) async =>
                jsonEncode({
                  'intent': 'edit',
                  'canonicalPrompt': 'set R1 g0/0 to 10.99.99.1/24',
                  'confidence': 0.95,
                }),
          ),
          isNull,
        );

        // Hallucinated device name
        expect(
          await AiIntentTranslator.translateAndValidate(
            question: 'show routes',
            analysis: analysis,
            callModel: ({required systemPrompt, required userPrompt}) async =>
                jsonEncode({
                  'intent': 'query',
                  'canonicalPrompt': 'show routes on R99',
                  'confidence': 0.95,
                }),
          ),
          isNull,
        );

        // Hallucinated secret
        expect(
          await AiIntentTranslator.translateAndValidate(
            question: 'turn on ssh',
            analysis: analysis,
            callModel: ({required systemPrompt, required userPrompt}) async =>
                jsonEncode({
                  'intent': 'goal',
                  'canonicalPrompt':
                      'configure ssh everywhere username admin secret Secret999',
                  'confidence': 0.95,
                }),
          ),
          isNull,
        );

        // Low confidence
        expect(
          await AiIntentTranslator.translateAndValidate(
            question: 'fix something',
            analysis: analysis,
            callModel: ({required systemPrompt, required userPrompt}) async =>
                jsonEncode({
                  'intent': 'query',
                  'canonicalPrompt': 'show DHCP pools',
                  'confidence': 0.4,
                }),
          ),
          isNull,
        );

        // Unexecutable canonical prompt
        expect(
          await AiIntentTranslator.translateAndValidate(
            question: 'do magic',
            analysis: analysis,
            callModel: ({required systemPrompt, required userPrompt}) async =>
                jsonEncode({
                  'intent': 'query',
                  'canonicalPrompt': 'totally unsupported gibberish',
                  'confidence': 0.99,
                }),
          ),
          isNull,
        );
      },
    );
  });
}
