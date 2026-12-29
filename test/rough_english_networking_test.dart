import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

void main() {
  final plan = NetworkIntent.parseSimple('practice', '1 router 1 switch 3 PCs');

  AssistantReply ask(
    String text, {
    NetworkIntent? lab,
    List<ChatMessage> history = const [],
  }) => OfflineAssistantService.reply(
    rawText: text,
    normalized: text,
    target: 'packet-tracer',
    plan: lab,
    history: history,
  );

  final cases = <(String, List<String>)>[
    ('dhcp aint dhcping', ['dhcp', 'client']),
    ('pc no ip lol', ['dhcp', 'address']),
    ('pc says 169.254.8.2 rip', ['dhcp', '169.254']),
    ('vlan 20 wont go thru the cable', ['vlan 20', 'trunk']),
    ('trnik ded', ['trunk', 'vlan']),
    ('osfp neighbors nope', ['ospf', 'show ip ospf neighbor']),
    ('ospf no frens', ['ospf', 'show ip ospf neighbor']),
    ('router sees other router but stuck exstart', ['ospf', 'mtu']),
    ('gate way no reply', ['gateway', 'ip address']),
    ('ping ded', ['which', 'ping']),
    ('why cant it ping', ['which', 'ping']),
    ('how do i see the neighbors of a switch', ['show cdp neighbors', 'lldp']),
    (
      'what is the cisco command for my weird campus vlan thing',
      ['vlan', 'what'],
    ),
    (
      'ipconfig\n Autoconfiguration IPv4 Address. . : 169.254.80.9',
      ['169.254', 'dhcp'],
    ),
    (
      'Neighbor ID Pri State Dead Time Address Interface\n2.2.2.2 1 EXSTART/DR 00:00:34 10.0.0.2 GigabitEthernet0/0',
      ['exstart', 'mtu'],
    ),
  ];

  for (final (prompt, expected) in cases) {
    test('English networking reply advances “$prompt”', () {
      final reply = ask(prompt);
      final answer = reply.text.toLowerCase();
      for (final token in expected) {
        expect(answer, contains(token), reason: reply.text);
      }
      expect(answer, isNot(contains('offline material')));
      expect(answer, isNot(contains('offline knowledge')));
      expect(reply.intent, isNot('build'));
    });
  }

  group('OSPF troubleshooting stays with the named network OS', () {
    const junos = 'On Junos, OSPF neighbor is stuck in EXSTART';
    for (final (prompt, command) in [
      (junos, 'show ospf neighbor'),
      ('Juniper OSPF exchange stuck', 'show ospf neighbor'),
      (
        'On Junos, my OSPFv3 neighbor is stuck in EXSTART',
        'show ospf3 neighbor',
      ),
      (
        'On Junos, no OSPF neighbors are forming on my link',
        'show ospf neighbor',
      ),
    ]) {
      test(prompt, () {
        final reply = ask(prompt, lab: plan);
        expect(reply.text, contains(command), reason: reply.text);
        expect(reply.text, isNot(contains('show ip ospf')));
        expect(reply.intent, isNot('build'));
      });
    }

    test('EXSTART does not prove an MTU mismatch', () {
      final reply = ask(junos);
      expect(reply.text, contains('show ospf interface detail'));
      expect(reply.text, contains('not confirmed by the state alone'));
    });

    test('follow-up does not switch vendors', () {
      final reply = ask(
        'still no',
        lab: plan,
        history: const [ChatMessage(role: 'user', text: junos)],
      );
      expect(reply.text, contains('show ospf neighbor'), reason: reply.text);
      expect(reply.text, isNot(contains('show ip ospf')));
    });

    test('a mixed-vendor link asks which OS belongs to each port', () {
      final reply = ask('OSPF is stuck in EXSTART between Cisco and Junos');
      expect(reply.text, contains('network OS are on each end'));
      expect(reply.text, isNot(contains('show ip ospf')));
    });

    test('a Junos OSPFv2 and OSPFv3 report asks which one is affected', () {
      final reply = ask('On Junos OSPFv2 and OSPFv3, a neighbor is stuck');
      expect(reply.text, contains('affected adjacency OSPFv2 or OSPFv3'));
    });

    test('Cisco EXSTART still uses IOS commands', () {
      final reply = ask('On Cisco IOS, OSPF neighbor is stuck in EXSTART');
      expect(reply.text, contains('show ip ospf interface'));
    });
  });

  test('an AP cable test question retrieves MPTL instead of wiring advice', () {
    final reply = ask(
      'At the office AP, what test applies to a cable terminated directly at an access point?',
      lab: plan,
    );
    expect(reply.text, contains('permanent-link adapter'), reason: reply.text);
    expect(reply.text, contains('MPTL compliance'));
  });

  test('a plain cable choice still gives wiring advice', () {
    final reply = ask('what cable between router and switch?');
    expect(reply.text.toLowerCase(), contains('straight-through'));
    expect(reply.text, isNot(contains('MPTL compliance')));
  });

  test('the bilingual library explains why a more specific route loops', () {
    expect(
      ask('How can two routers send the same IPv4 packet back and forth?').text,
      allOf(contains('192.0.2.10/32'), contains('TTL expires')),
    );
    expect(
      ask('هل يمكن لمسار ثابت أكثر تحديداً أن يسبب حلقة توجيه؟').text,
      allOf(contains('192.0.2.10/32'), contains('حتى تنتهي قيمة TTL')),
    );
  });

  test('the Junos study entry distinguishes both OSPF versions', () {
    final reply = ask('Which Junos commands distinguish OSPFv2 from OSPFv3?');
    expect(reply.text, contains('show ospf neighbor'));
    expect(reply.text, contains('show ospf3 neighbor'));
    expect(reply.text, isNot(contains('show ip ospf')));
  });

  test(
    'identical gateway reachability symptoms need evidence in both directions',
    () {
      for (final prompt in [
        'Both PCs reach their own gateway, but PC-A cannot ping PC-B.',
        'Both hosts can ping their default gateways, but the end-to-end ping fails.',
      ]) {
        final reply = ask(prompt, lab: plan);
        expect(reply.text, contains('source gateway'), reason: reply.text);
        expect(reply.text, contains('destination gateway'));
        expect(reply.text, contains('which direction failed'));
        expect(reply.readOnlyDiagnostics, isTrue);
        expect(reply.repairedPlan, isNull);
        expect(reply.repairedFixes, isEmpty);
      }
    },
  );

  test('Arabic local gateway success asks for both route lookups', () {
    for (final prompt in [
      "\u0627\u0644\u062c\u0647\u0627\u0632\u064a\u0646 \u0628\u064a\u0642\u062f\u0631\u0648\u0627 \u064a\u0639\u0645\u0644\u0648\u0627 ping \u0639\u0644\u0649 \u0627\u0644\u0628\u0648\u0627\u0628\u0629 \u062a\u0628\u0639\u0647\u0645\u060c \u0628\u0633 \u0645\u0627 \u0628\u064a\u0642\u062f\u0631\u0648\u0627 \u064a\u0639\u0645\u0644\u0648\u0627 ping \u0644\u0628\u0639\u0636",
      "\u0643\u0644\u0627 \u0627\u0644\u062c\u0647\u0627\u0632\u064a\u0646 \u064a\u0635\u0644\u0627\u0646 \u0625\u0644\u0649 \u0627\u0644\u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0627\u0641\u062a\u0631\u0627\u0636\u064a\u0629 \u0644\u0643\u0646 \u0627\u0644\u0627\u062a\u0635\u0627\u0644 \u0628\u064a\u0646\u0647\u0645\u0627 \u064a\u0641\u0634\u0644",
    ]) {
      final reply = ask(prompt, lab: plan);
      expect(
        reply.text,
        contains(
          "\u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0645\u0635\u062f\u0631",
        ),
        reason: reply.text,
      );
      expect(
        reply.text,
        contains(
          "\u0628\u0648\u0627\u0628\u0629 \u0627\u0644\u0648\u062c\u0647\u0629",
        ),
      );
      expect(reply.text, contains('show ip route <host-IP>'));
      expect(reply.readOnlyDiagnostics, isTrue);
      expect(reply.repairedPlan, isNull);
    }
  });

  test('failed and hypothetical gateway pings never become confirmed evidence', () {
    for (final prompt in [
      'Both PCs cannot ping their own gateways, but they cannot ping each other either.',
      'Both PCs can ping their own gateways, but they cannot reach the DNS server.',
      'If both PCs ping their own gateways, but cannot ping each other, what should I check?',
      'Can both PCs ping their own gateways, but not ping each other?',
    ]) {
      final reply = ask(prompt, lab: plan);
      expect(
        reply.text,
        isNot(contains('Reaching each gateway confirms')),
        reason: prompt,
      );
    }
  });

  test('a vague ping names the missing endpoint instead of choosing a PC', () {
    final reply = ask('why cant it ping', lab: plan);
    expect(reply.text, contains('Which two devices'));
    expect(reply.text, contains('PC1'));
    expect(reply.questions, hasLength(1));
  });

  test('“still nope” resolves the most recent pair in the active plan', () {
    final reply = ask(
      'still nope',
      lab: plan,
      history: const [
        ChatMessage(role: 'user', text: 'can PC1 ping PC2'),
        ChatMessage(role: 'model', text: 'Check the path from PC1 to PC2.'),
      ],
    );
    expect(reply.intent, 'reachability');
    expect(reply.text, contains('PC1'));
    expect(reply.text, contains('PC2'));
  });

  test(
    'a capture asks for endpoints and never offers an edit for a symptom',
    () {
      final capture = PktAnalysisChat.snapshot(
        {
          'devices': [
            {'name': 'Office-PC', 'type': 'pc'},
            {'name': 'Remote-PC', 'type': 'pc'},
          ],
        },
        name: 'office.pkt',
        path: '',
      );
      final reply = PktAnalysisChat.answer('why cant it ping', capture);
      expect(reply, isNotNull);
      expect(reply!.text, contains('Which two devices'));
      expect(reply.text, contains('Office-PC'));
      expect(reply.text, contains('office.pkt'));
      expect(reply.fixes, isEmpty);
    },
  );

  test(
    'an explicit build, a calculation, and an unrelated request keep their routes',
    () {
      expect(ask('build a 2 router lab with OSPF', lab: plan).intent, 'build');
      expect(ask('how many usable hosts in a /27?').text, contains('30'));
      final unrelated = ask('write a Python script to rename my photos');
      expect(unrelated.intent, 'offtopic');
      expect(unrelated.text.toLowerCase(), isNot(contains('show ip')));
    },
  );

  group(
    'fresh prompts with shorthand, missing context, and misleading cues',
    () {
      for (final (prompt, expected) in [
        ('dhcp is cooked after i moved it to vlan 30', 'VLAN 30'),
        ('ospf borked after swapping a wire', 'show ip ospf neighbor'),
        ('vlan 666 ded', 'VLAN 666'),
        ('default gateway times out', 'subnet mask'),
        ('pc has no ip, ipv6 only', 'IPv6'),
        ('wifi dead idk', 'device'),
      ]) {
        test(prompt, () {
          final result = ask(prompt);
          expect(result.text.toLowerCase(), contains(expected.toLowerCase()));
          expect(
            result.text.toLowerCase(),
            isNot(contains('offline material')),
          );
          expect(result.intent, isNot('build'));
        });
      }

      test(
        'a bare pair answers a ping clarification, then nope retries that pair',
        () {
          const turns = [
            ChatMessage(role: 'user', text: 'ping ded'),
            ChatMessage(
              role: 'model',
              text: 'Which two devices are you trying to ping between?',
            ),
          ];
          expect(
            ask('pc1 -> pc3', lab: plan, history: turns).intent,
            'reachability',
          );
          final reply = ask(
            'nope',
            lab: plan,
            history: [
              ...turns,
              const ChatMessage(role: 'user', text: 'pc1 -> pc3'),
              const ChatMessage(
                role: 'model',
                text: 'The plan shows the path.',
              ),
            ],
          );
          expect(reply.intent, 'reachability');
          expect(reply.text, contains('PC3'));
          expect(
            reply.questions.single,
            contains('Destination host unreachable'),
          );
        },
      );

      test(
        'a newer topic ends ping context and gets its own next question',
        () {
          final reply = ask(
            'same thing',
            lab: plan,
            history: const [
              ChatMessage(role: 'user', text: 'can PC1 ping PC2'),
              ChatMessage(role: 'user', text: 'ospf cooked on the router'),
              ChatMessage(role: 'model', text: 'Check the OSPF neighbors.'),
            ],
          );
          expect(reply.questions.single, contains('show ip ospf neighbor'));
          expect(reply.text, isNot(contains('PC2')));
        },
      );

      test('a casual negative advances a real yes/no ladder', () {
        final opener = ask('no internet');
        expect(opener.intent, 'troubleshoot');
        final response = OfflineAssistantService.reply(
          rawText: 'nope',
          normalized: 'nope',
          target: 'packet-tracer',
          activeFlow: opener.flowState,
        );
        expect(response.intent, 'troubleshoot');
        expect(response.text, isNot(opener.text));
      });
    },
  );
}
