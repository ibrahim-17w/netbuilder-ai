import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/request_understanding/request_route_selector.dart';

/// Every case here is a turn from the 2026-12-07 training export that the app
/// answered wrongly. They are kept together so one regression fails the same
/// test file the export is reviewed against.
void main() {
  AssistantReply ask(String text, {NetworkIntent? plan}) =>
      OfflineAssistantService.reply(
        rawText: text,
        normalized: text,
        target: 'packet-tracer',
        plan: plan,
      );

  group('capability questions are answered, not planned', () {
    test('Arabic "what can you do?" is identity, not a default lab', () {
      final reply = ask('شو فيك تعمل ؟');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('أستطيع'));
      expect(reply.text, isNot(contains('سجّلت الأجهزة')));
      expect(reply.text, isNot(contains('أحتاج توضيحاً')));
    });

    test('the "ضو" typo of the same Arabic question still works', () {
      final reply = ask('ضو فيك تعمل ؟');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('أستطيع'));
    });

    test('"can you make packet tracer files?" is a file capability', () {
      final reply = ask('can you make packet tracer files ?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('.pkt'));
      expect(reply.text, isNot(contains('How many PCs')));
      expect(reply.quickReplies, contains('Build the .pkt'));
    });

    test('the typo "packet tracer filea" is still the same question', () {
      final reply = ask('can you make packet tracer filea ?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('.pkt'));
    });

    test('"what about packet tracer files?" continues the file question', () {
      final reply = ask('what about packet tracer files ?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('.pkt'));
      expect(reply.text, isNot(contains('Which part of this lab')));
    });

    test('"can you make .pkt files?" is a file capability', () {
      final reply = ask('can you make .pkt files ?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('.pkt'));
    });

    test('"can you make gns3 files?" names the GNS3 export', () {
      final reply = ask('can you make gns3 files ?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('GNS3'));
      expect(reply.text, contains('Action Hub'));
    });
  });

  group('the router keeps plan parsing out of these turns', () {
    test('an Arabic identity question is help-only', () {
      expect(RequestRouteSelector.isHelpOnly('شو فيك تعمل ؟'), isTrue);
      expect(RequestRouteSelector.isHelpOnly('ضو فيك تعمل ؟'), isTrue);
    });

    test('a file capability question is help-only', () {
      expect(
        RequestRouteSelector.isHelpOnly('can you make packet tracer files ?'),
        isTrue,
      );
      expect(
        RequestRouteSelector.isHelpOnly('can you make .pkt files ?'),
        isTrue,
      );
      expect(
        RequestRouteSelector.isHelpOnly('what about packet tracer files ?'),
        isTrue,
      );
    });

    test('a real build brief is still parsed', () {
      expect(
        RequestRouteSelector.isHelpOnly(
          '2 routers, 1 switch and 4 PCs with OSPF',
        ),
        isFalse,
      );
    });

    test('a counted .pkt request is still a build brief', () {
      expect(
        RequestRouteSelector.isHelpOnly(
          'can you make a .pkt file with 2 routers and 4 PCs',
        ),
        isFalse,
      );
    });
  });

  group('dumb questions never invent a lab', () {
    const prompts = [
      'hello',
      'شو فيك تعمل ؟',
      'asdkjhqwe',
      'can you make coffee?',
      'what is the weather today?',
      'are you a robot?',
      'thanks',
      'can you make packet tracer files ?',
      'what about packet tracer files ?',
      'are you stupid?',
      'شو اسمك',
      'how are you?',
    ];
    for (final prompt in prompts) {
      test('"$prompt"', () {
        final reply = ask(prompt);
        expect(reply.text, isNot(contains('I have noted')));
        expect(reply.text, isNot(contains('How many PCs or end-user')));
        expect(reply.text.toLowerCase(), isNot(contains("here's the lab")));
      });
    }
  });

  test('frustration gets a calm answer, not the scope decline', () {
    final reply = ask('are you stupid?');
    expect(reply.intent, 'offtopic');
    expect(reply.text, contains('Fair reaction'));
    expect(reply.text, isNot(contains('I do not write code')));
  });

  group('bare prefix follow-ups keep the subnet thread', () {
    test('/32 is answered as a host route', () {
      final answer = NetworkingIntellect.answer('/32');
      expect(answer, isNotNull);
      expect(answer!.text, contains('1 usable host address'));
      expect(answer.text, contains('single host route'));
    });

    test('"what about /31" answers the point-to-point case', () {
      final answer = NetworkingIntellect.answer('what about /31');
      expect(answer, isNotNull);
      expect(answer!.text, contains('2 usable host addresses'));
      expect(answer.text, contains('RFC 3021'));
    });
  });

  test('an AAA account the user names is used, not a placeholder', () {
    final plan = NetworkIntent.parseSimple(
      'chat',
      '5 routers 5 switches 20 pc 2 servers AAA server with name ibrahim '
          'and password LabPass1 and DHCP server use ospf with VLANs',
    );
    expect(plan.security.aaa, isTrue);
    expect(plan.security.aaaUsername, 'ibrahim');
    expect(plan.security.aaaAccountPassword, 'LabPass1');
    expect(plan.security.aaaUsername, isNot('admin'));
  });

  test('the saved-file review calls out VLANs that carry no ports', () {
    final analysis = <String, dynamic>{
      'name': 'routers-switches-pc-servers.pkt',
      'deviceCount': 3,
      'linkCount': 2,
      'devices': [
        {
          'name': 'R1',
          'type': 'Router',
          'interfaces': [
            {'name': 'GigabitEthernet0/0', 'ip': '10.0.0.1'},
            {'name': 'GigabitEthernet0/1', 'ip': '192.168.1.1'},
          ],
        },
        {
          'name': 'SW1',
          'type': 'Switch',
          'vlans': [10, 20, 30, 40, 50],
          'switchports': [
            {
              'interface': 'fastethernet0/1',
              'mode': 'trunk',
              'nativeVlan': 10,
              'allowedVlans': [10, 20, 30, 40, 50],
            },
            {
              'interface': 'fastethernet0/2',
              'mode': 'access',
              'accessVlan': 10,
            },
            {
              'interface': 'fastethernet0/3',
              'mode': 'access',
              'accessVlan': 10,
            },
          ],
        },
        {'name': 'PC1', 'type': 'Pc'},
      ],
      'links': [
        {'a': 'SW1', 'aIf': 'f0/1', 'b': 'R1', 'bIf': 'g0/1'},
        {'a': 'SW1', 'aIf': 'f0/2', 'b': 'PC1', 'bIf': 'f0'},
      ],
      'findings': <Map<String, dynamic>>[],
    };
    final check = PktAnalysisChat.designChecks(analysis).join('\n');
    expect(check, contains('no access port uses them'));
    // This save carries no router port configuration, so the review asks for
    // it. It used to claim "only the native VLAN is routed", which the file
    // does not show either way.
    expect(
      check,
      contains('does not show the router port and its VLAN configuration'),
    );
  });
}
