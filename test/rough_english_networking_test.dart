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
