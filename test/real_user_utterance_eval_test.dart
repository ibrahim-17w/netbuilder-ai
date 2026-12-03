import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/chat_capabilities.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/request_understanding/request_route_selector.dart';
import 'package:net_builder/services/semantic_intent_normalizer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final captureSnapshot = {
    ...PktAnalysisChat.snapshot(
      {
        'summary': {'device_count': 6, 'links': 5},
        'linkCount': 5,
        'devices': [
          {
            'name': 'R1',
            'type': 'Router',
            'model': '2911',
            'interfaces': [
              {
                'name': 'GigabitEthernet0/0',
                'status': 'up',
                'ip': '10.0.0.1',
                'mask': '255.255.255.252',
              },
              {
                'name': 'GigabitEthernet0/1',
                'status': 'up',
                'ip': '192.168.1.1',
                'mask': '255.255.255.0',
              },
            ],
            'findings': const [],
          },
          {
            'name': 'R2',
            'type': 'Router',
            'model': '2911',
            'interfaces': [
              {
                'name': 'GigabitEthernet0/0',
                'status': 'up',
                'ip': '10.0.0.2',
                'mask': '255.255.255.252',
              },
              {
                'name': 'GigabitEthernet0/1',
                'status': 'up',
                'ip': '192.168.2.1',
                'mask': '255.255.255.0',
              },
            ],
            'findings': const [],
          },
          {
            'name': 'SW1',
            'type': 'Switch',
            'model': '2960-24TT',
            'vlans': [1, 10, 20],
            'interfaces': [
              {'name': 'FastEthernet0/1', 'status': 'up', 'ip': ''},
            ],
            'findings': const [],
          },
          {
            'name': 'PC1',
            'type': 'PC',
            'model': 'PC-PT',
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'status': 'up',
                'ip': '192.168.1.10',
                'mask': '255.255.255.0',
                'gateway': '192.168.1.1',
                'dhcp': false,
              },
            ],
            'findings': const [],
          },
          {
            'name': 'PC2',
            'type': 'PC',
            'model': 'PC-PT',
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'status': 'up',
                'ip': '192.168.2.10',
                'mask': '255.255.255.0',
                'gateway': '192.168.2.1',
                'dhcp': true,
              },
            ],
            'findings': const [],
          },
          {
            'name': 'SRV1',
            'type': 'Server',
            'model': 'Server-PT',
            'services': ['dhcp'],
            'dhcpPools': [
              {
                'name': 'LAN',
                'network': '192.168.1.0',
                'mask': '255.255.255.0',
                'startIp': '192.168.1.100',
                'gateway': '192.168.1.1',
                'enabled': true,
              },
            ],
            'interfaces': [
              {
                'name': 'FastEthernet0',
                'status': 'up',
                'ip': '192.168.1.17',
                'mask': '255.255.255.0',
                'gateway': '192.168.1.1',
                'dhcp': false,
              },
            ],
            'findings': const [],
          },
        ],
        'links': [
          {
            'a': 'R1',
            'aIf': 'GigabitEthernet0/0',
            'b': 'R2',
            'bIf': 'GigabitEthernet0/0',
          },
          {
            'a': 'R1',
            'aIf': 'GigabitEthernet0/1',
            'b': 'SW1',
            'bIf': 'GigabitEthernet0/1',
          },
          {
            'a': 'SW1',
            'aIf': 'FastEthernet0/1',
            'b': 'PC1',
            'bIf': 'FastEthernet0',
          },
          {
            'a': 'SW1',
            'aIf': 'FastEthernet0/2',
            'b': 'SRV1',
            'bIf': 'FastEthernet0',
          },
          {
            'a': 'R2',
            'aIf': 'GigabitEthernet0/1',
            'b': 'PC2',
            'bIf': 'FastEthernet0',
          },
        ],
      },
      path: r'C:\labs\campus.pkt',
      name: 'campus.pkt',
    ),
  };

  final standingPlan = NetworkIntent(
    projectName: 'campus',
    nodes: const [
      NetNode(name: 'R1', type: 'router', model: '2911'),
      NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
      NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
      NetNode(
        name: 'SRV1',
        type: 'server',
        model: 'Server-PT',
        services: ['dhcp'],
      ),
    ],
    links: const [
      NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'g0/1'),
      NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
      NetLink(a: 'SW1', aIf: 'f0/2', b: 'SRV1', bIf: 'f0'),
    ],
    addressing: const [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
      InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
      InterfaceAddr(node: 'SRV1', iface: 'f0', ipCidr: '192.168.1.17/24'),
    ],
    routing: 'ospf',
  );

  group('capture Q&A and surgical edit utterances have zero misses', () {
    const inspectionPrompts = [
      'what errors in this file  ?',
      'what erors r in it?',
      'any warnings in this file?',
      'shw devices',
      'lst links',
      'show ips',
      'what dhcp pools are in this file?',
      'what vlns are in it?',
      'what services are enabled?',
      'which pcs use dhcp?',
      'tell me about SRV1',
      "what is PC1's gateway?",
      'what can this scan prove',
      'what issues in it',
      "why can't PC1 ping PC2?",
    ];

    for (final prompt in inspectionPrompts) {
      test('answers capture query: "$prompt"', () {
        final reply = PktAnalysisChat.answer(prompt, captureSnapshot);
        expect(reply, isNotNull, reason: prompt);
        expect(
          reply!.text,
          isNot(contains("I don't have that one offline")),
          reason: prompt,
        );
      });
    }

    const editPrompts = [
      'chng R2 g0/1 ip to 192.168.20.1/24',
      'can you switch PC1 to dhcp?',
      'add dhcp relay to SRV1 on R2 gi0/1',
      'enble https on srv1',
      'shut down R1 Gi0/0',
      'create vlan 30 name Voice on SW1',
      'put SW1 Fa0/1 in vlan 30',
      'make SW1 Gi0/1 trunk allowed vlan 10,20,30',
      'add dhcp pool GUEST 192.168.50.0/24 gateway 192.168.50.1 on SRV1',
      'add dns record portal.lab.local 192.168.1.17 on SRV1',
      'set PC1 gateway to 192.168.1.254',
    ];

    for (final prompt in editPrompts) {
      test('turns edit request into approval card: "$prompt"', () {
        final reply = PktAnalysisChat.answer(prompt, captureSnapshot);
        expect(reply, isNotNull, reason: prompt);
        expect(reply!.fixes, isNotEmpty, reason: prompt);
        expect(reply.path, isNotEmpty, reason: prompt);
      });
    }

    test(
      'surfaces unified standing plan issues when scan is otherwise clean',
      () {
        final reply = PktAnalysisChat.answer(
          'what errors in this file  ?',
          captureSnapshot,
          planIssueLines: const ['error: R2 needs gateway'],
        );
        expect(reply, isNotNull);
        expect(reply!.text, contains('Standing plan check'));
        expect(reply.text, contains('R2 needs gateway'));
      },
    );
  });

  group(
    'standing-plan & general networking typos resolve without dead-end',
    () {
      final planPrompts = <String>[
        'any errors?',
        'what erors?',
        'any warnings?',
        'ready to build?',
        'show devices',
        'shw ips',
        'show links',
        'tell me about R1',
        "what is R1's ip?",
        'any dup ips?',
        'hw does ospf work',
        'diff between trunk and acess port',
      ];

      for (final prompt in planPrompts) {
        test('resolves standing-plan/knowledge prompt: "$prompt"', () {
          final normalized = SemanticIntentNormalizer.normalize(prompt);
          final reply = OfflineAssistantService.reply(
            rawText: prompt,
            normalized: normalized,
            target: 'packet-tracer',
            plan: standingPlan,
          );
          expect(
            reply.text,
            isNot(contains("I don't have that one offline")),
            reason: '$prompt -> ${reply.text}',
          );
          expect(
            reply.intent,
            isNot('missing'),
            reason: '$prompt -> ${reply.intent}: ${reply.text}',
          );
        });
      }

      test('fix-the-plan hands off from capture and resolves on plan', () {
        expect(PktAnalysisChat.answer('fix the plan', captureSnapshot), isNull);
        expect(
          ChatCapabilities.match('erors in the plan'),
          ChatCapability.validatePlan,
        );
        expect(RequestRouteSelector.isHelpOnly('what errors?'), isTrue);
      });
    },
  );
}
