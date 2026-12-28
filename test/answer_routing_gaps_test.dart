import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/fault_report.dart';
import 'package:net_builder/services/networking_language.dart';
import 'package:net_builder/services/networking_triage.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/scope_gate.dart';
import 'package:net_builder/services/speech_service.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';

/// Replies that used to go to the wrong place. Each test is a sentence
/// someone typed that came back as an answer to a different question: a
/// hello answered instead of the question after it, a "y" read as "yes", a
/// fault state answered as a plan change, a named boundary answered with a
/// questionnaire about the boundary. They are pinned here so the route stays
/// fixed.
void main() {
  AssistantReply ask(
    String raw, {
    NetworkIntent? plan,
    List<ChatMessage> history = const [],
  }) => OfflineAssistantService.reply(
    rawText: raw,
    normalized: raw.toLowerCase(),
    target: 'pt',
    plan: plan,
    suggestions: const [],
    history: history,
  );

  final lab = NetworkIntent.parseSimple(
    'p',
    '2 routers 1 switch 4 pcs with ospf',
  );

  group('a social opener is not the whole message', () {
    test('a question after a hello is answered, not greeted', () {
      final reply = ask('hi, what is OSPF?');
      expect(reply.intent, isNot('greeting'));
      expect(reply.intent, 'howto');
      expect(reply.text.toLowerCase(), contains('link-state'));
    });

    test('a hello in front of a build no longer hides the build', () {
      final bare = ask('can you build a network with 3 switches');
      final greeted = ask('hey can you build a network with 3 switches');
      expect(greeted.intent, isNot('greeting'));
      expect(greeted.intent, bare.intent);
    });

    test('a greeting that is only a greeting is still one', () {
      expect(ask('hi').intent, 'greeting');
      expect(ask('hi there').intent, 'greeting');
      expect(ask('hello, how are you?').intent, 'greeting');
    });

    test('"y" at the start of a question is "why", not "yes"', () {
      final reply = ask('y is my ping failing');
      expect(reply.intent, isNot('confirm'));
      expect(reply.intent, 'troubleshoot');
      expect(
        TextNormalizationPipeline.run('y is my ping failing').canonical,
        'why is my ping failing',
      );
    });

    test('a bare "y" is still a yes', () {
      expect(ask('y', plan: lab).intent, 'confirm');
    });

    test('a message that merely starts with a yes word is not agreement', () {
      for (final raw in const [
        'okay so what is ospf',
        'right, so what is a vlan',
        'sure but what is ospf',
        'you said ospf is link state, what about eigrp',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, isNot('confirm'), reason: raw);
      }
    });

    test('an agreement followed by an instruction is the instruction', () {
      expect(ask('ok add a switch').intent, 'change');
    });

    test('an agreement with a go-ahead tail is still an agreement', () {
      for (final raw in const [
        'yes',
        'ok then build this network',
        'yes please',
        'ok do that',
        'yes the second one',
      ]) {
        expect(ask(raw, plan: lab).intent, 'confirm', reason: raw);
      }
    });
  });

  group('questions about the assistant itself', () {
    test('"what can I ask you" is the topic list', () {
      expect(ask('what can i ask you?').intent, 'identity');
      expect(ask('what can i ask you?').text, contains('Plan a lab'));
    });

    test('"how do I use this app" is the three steps', () {
      final reply = ask('how do i use this app?');
      expect(reply.intent, 'identity');
      expect(reply.text, contains('Three steps'));
      expect(reply.text, contains('Build the .pkt'));
    });

    test('the model question is answered honestly', () {
      for (final raw in const [
        'which model are you using?',
        'what model are you',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, 'identity', reason: raw);
        expect(reply.text, contains('rule-based'));
        expect(reply.text, contains('API key'));
      }
    });

    test('the privacy question is answered path by path', () {
      for (final raw in const [
        'is my data private?',
        'do you collect my data?',
        'does anything leave my device',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, 'identity', reason: raw);
        expect(reply.text, contains('API key'));
        expect(reply.text, contains('speech recognizer'));
      }
    });

    test('a networking question that merely says "private" is not one', () {
      expect(
        ask('what is private vlan addressing in a switch').intent,
        isNot('identity'),
      );
    });
  });

  group('a report that names its boundary gets that scope', () {
    test('"wifi works downstairs but not upstairs" is a location fault', () {
      expect(
        NetworkingTriage.scopeIds('wifi works downstairs but not upstairs'),
        ['one-area'],
      );
      final reply = ask('wifi works downstairs but not upstairs');
      expect(reply.text, contains('follows location'));
      expect(reply.text, isNot(contains('Only wireless clients fail')));
      expect(reply.text, isNot(contains('Only wired clients fail')));
    });

    test('the medium rules still fire without a location', () {
      expect(
        NetworkingTriage.scopeIds('wifi works but the wired ports are dead'),
        contains('wired-only'),
      );
    });

    test('a weak spot near one AP is the same scope', () {
      final reply = ask('the wifi only works near the ap');
      expect(reply.text, contains('follows location'));
    });

    test('"ping by IP but not by name" is DNS, not a port questionnaire', () {
      for (final raw in const [
        'i can ping by ip but not by name',
        'ping works by ip but not by name',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, isNot('troubleshoot'), reason: raw);
        expect(reply.text, contains('name does not'), reason: raw);
      }
    });

    test('an open symptom with no boundary still opens the flow', () {
      expect(
        ask('my pc cannot ping anything').flowState?['flow'],
        'pc-unreachable',
      );
    });
  });

  group('named fault states', () {
    test('an administratively down port is the shutdown answer', () {
      for (final raw in const [
        'interface g0/0 is administratively down',
        'gigabitethernet0/0 is administratively down',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, 'howto', reason: raw);
        expect(reply.text, contains('no shutdown'), reason: raw);
        expect(reply.intent, isNot('missing'), reason: raw);
      }
    });

    test('"the clock rate is not set" is a report, not a change', () {
      expect(FaultReport.isReport('the clock rate is not set'), isTrue);
      expect(FaultReport.isReport('ospf is not configured on r2'), isTrue);
      final reply = ask('the clock rate is not set');
      expect(reply.intent, isNot('change'));
      expect(reply.text, contains('clock rate'));
    });

    test('a missing setting followed by an instruction is a change', () {
      expect(
        FaultReport.isReport('the default route is not set, add one'),
        isFalse,
      );
    });

    test('"not getting ip addresses" is the DHCP ladder', () {
      final reply = ask('pcs are not getting ip addresses');
      expect(reply.text, contains('DHCP'));
    });

    test('"wifi does not connect" is the wireless join ladder', () {
      for (final raw in const [
        'wifi does not connect',
        'laptop wont connect to wifi',
      ]) {
        final reply = ask(raw);
        expect(reply.text, contains('wireless join'), reason: raw);
      }
    });

    test('a possessive acronym is the acronym', () {
      expect(ask("ospf's not forming").flowState?['flow'], 'ospf-no-neighbor');
    });
  });

  group('the intermittent flow does not ask what the message said', () {
    test('wifi named: the wireless fix comes at once', () {
      final reply = ask('the wifi keeps dropping every few minutes');
      expect(reply.intent, 'troubleshoot');
      expect(reply.flowState, isEmpty);
      expect(reply.text, isNotEmpty);
      expect(reply.quickReplies, isNot(contains('wired')));
    });

    test('no medium named: the flow asks for it', () {
      final reply = ask('my connection keeps dropping');
      expect(reply.flowState?['flow'], 'intermittent');
      expect(reply.flowState?['step'], 's1');
    });
  });

  group('two VLANs that cannot reach each other', () {
    test('open the inter-VLAN flow, not the switch-port one', () {
      expect(
        ask('vlan 20 cannot reach vlan 10').flowState?['flow'],
        'vlan-trunk-broken',
      );
    });
  });

  group('spoken forms are read as written ones', () {
    test('a spelled-out acronym', () {
      expect(NetworkingLanguage.spokenForms('what is o s p f'), 'what is ospf');
      expect(NetworkingLanguage.spokenForms('what is o.s.p.f'), 'what is ospf');
      expect(ask('what is o s p f').intent, 'howto');
      expect(ask('what is o s p f').text.toLowerCase(), contains('link-state'));
    });

    test('a dictated address and prefix', () {
      expect(
        NetworkingLanguage.spokenForms('192 dot 168 dot 10 dot 64 slash 26'),
        '192.168.10.64/26',
      );
      final reply = ask(
        "what's the broadcast address of 192 dot 168 dot 10 dot 64 slash 26",
      );
      expect(reply.text, contains('192.168.10.64/26'));
    });

    test('an address is left alone and the fold is idempotent', () {
      const dotted = 'ping 192.168.10.1 from pc1';
      expect(NetworkingLanguage.spokenForms(dotted), dotted);
      final once = NetworkingLanguage.spokenForms('o s p f and v l a n');
      expect(NetworkingLanguage.spokenForms(once), once);
      expect(once, 'ospf and vlan');
    });

    test('single letters that spell nothing known are left alone', () {
      const key = 'set the wpa key to a b c d e';
      expect(NetworkingLanguage.spokenForms(key), key);
    });
  });

  group('a brief with no numbers in it asks for the numbers', () {
    test('quantity words without counts are a count question', () {
      for (final raw in const [
        'some routers and switches',
        'a few routers and a couple of switches',
        'several switches and lots of pcs',
      ]) {
        final reply = ask(raw);
        expect(reply.intent, 'vague', reason: raw);
        expect(reply.text, contains('How many'), reason: raw);
      }
      expect(
        ask('a few routers and a couple of switches').text,
        contains('routers and switches'),
      );
    });

    test('a counted brief is not asked for counts', () {
      final reply = ask('2 routers and a couple of switches');
      expect(reply.text, isNot(contains('How many')));
    });

    test('a question or a change is not asked for counts', () {
      expect(
        ask('what are some good switches for a small business').text,
        isNot(contains('How many')),
      );
      expect(ask('add some routers').intent, isNot('vague'));
    });
  });

  group('a request for a program is off-topic even about a network', () {
    test('a script that would ping is still code', () {
      expect(
        ScopeGate.isOffTopic('write me a python script to ping a host'),
        isTrue,
      );
      expect(
        ScopeGate.isOffTopic('can you code a subnet calculator in javascript'),
        isTrue,
      );
      final reply = ask('write me a python script to ping a host');
      expect(reply.intent, 'offtopic');
    });

    test('a script for the Cisco side is networking', () {
      expect(
        ScopeGate.isProgramAsk('write a config script for my routers'),
        isFalse,
      );
      expect(ScopeGate.isProgramAsk('give me the script for ospf'), isFalse);
    });

    test('the decline names the code, not the maths', () {
      expect(
        ScopeGate.declineFor('can you code a subnet calculator in javascript'),
        isNot(contains('arithmetic')),
      );
    });
  });

  group('voice language availability', () {
    test('Arabic is refused when no Arabic locale exists', () {
      expect(
        SpeechService.chooseSpeechLocale(
          arabic: true,
          availableLocales: const ['en_US', 'fr_FR'],
          systemLocale: 'en_US',
        ),
        isNull,
      );
      expect(
        SpeechService.chooseSpeechLocale(
          arabic: true,
          availableLocales: const ['en_US', 'ar_SA'],
          systemLocale: 'en_US',
        ),
        'ar_SA',
      );
    });

    test('English does not silently listen in a different language', () {
      expect(
        SpeechService.chooseSpeechLocale(
          arabic: false,
          availableLocales: const ['fr_FR'],
          systemLocale: 'de_DE',
        ),
        isNull,
      );
    });

    test('the refusal says what to do instead', () {
      expect(SpeechService.arabicSpeechMissing, contains('type'));
      expect(SpeechService.arabicVoiceMissing, contains('Arabic'));
    });
  });
}
