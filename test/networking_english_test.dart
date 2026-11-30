import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/networking_intellect.dart';
import 'package:net_builder/services/networking_language.dart';

/// The English side of the networking intellect: the same question, asked the
/// way people actually type it, must reach the same answer with no model and
/// no API key.
///
/// These tests are deliberately phrased as a user would - contractions, typos,
/// tone frames, British spellings, spoken numbers - because that is the part
/// that used to fail while the corpus behind it was already deep enough.
void main() {
  String? topic(String q) => NetworkingIntellect.answer(q)?.topic;

  String text(String q) => NetworkingIntellect.answer(q)!.text;

  group('symptom phrasing reaches the same playbook', () {
    const groups = <String, List<String>>{
      'bgp-flap': [
        'bgp keeps bouncing',
        'our bgp session is bouncing',
        'bgp keeps coming and going',
        'the bgp peering drops randomly',
        'bgp went up and down twice today',
      ],
      'ospf-adjacency': [
        'ospf neighbours are not forming',
        'ospf neighbors never form',
        'the ospf adjacency will not form',
        'ospf adjacency does not come up',
      ],
      'vlan-trunk': [
        'the trunk is not passing my vlan',
        'vlan 20 is not getting through the trunk',
        'the trunk is not carrying vlan 20',
      ],
      'dhcp-client-no-ip': [
        'nobody can get an ip address this morning',
        'clients cannot get an ip address',
        'the pcs are not getting an ip',
      ],
    };
    groups.forEach((expected, phrasings) {
      for (final q in phrasings) {
        test('"$q" -> $expected', () => expect(topic(q), expected));
      }
    });
  });

  group('tone frames do not change the answer', () {
    const plain = 'bgp keeps bouncing';
    const frames = [
      'quick q - bgp keeps bouncing',
      'can you tell me why bgp keeps bouncing',
      'for my ccna: bgp keeps bouncing',
      'bgp keeps bouncing pls help',
      'in simple terms, why does bgp keep bouncing',
      'sorry to bother you, bgp keeps bouncing',
    ];
    for (final q in frames) {
      test('"$q"', () => expect(topic(q), topic(plain)));
    }
  });

  group('spelling and spoken forms normalise', () {
    test('British and American spellings agree', () {
      expect(
        topic('ospf neighbours are not forming'),
        topic('ospf neighbors are not forming'),
      );
      expect(
        NetworkingLanguage.understand('fibre link is down'),
        contains('fiber link is down'),
      );
    });

    test('a spoken prefix is a real prefix', () {
      expect(
        NetworkingLanguage.understand(
          'what mask is a slash 29',
        ).contains('/29'),
        isTrue,
      );
      expect(
        NetworkingLanguage.understand('a slash 24 is too small'),
        contains('/24'),
      );
      expect(topic('what mask is a slash 29'), 'mask-for-prefix');
      expect(text('what mask is a slash 29'), contains('255.255.255.248'));
    });

    test('spelled numbers become digits only before a countable noun', () {
      expect(NetworkingLanguage.understand('twenty nine hosts'), '29 hosts');
      expect(NetworkingLanguage.understand('five hundred hosts'), '500 hosts');
      expect(
        NetworkingLanguage.understand('two sites and one hundred users'),
        contains('2 sites'),
      );
      // "one way audio" is a symptom, not the number 1.
      expect(
        NetworkingLanguage.understand('callers hear one way audio'),
        contains('one way audio'),
      );
    });

    test('the layer is idempotent', () {
      const samples = [
        'bgp keeps bouncing',
        'ospf neighbours are not forming',
        'what mask is a slash 29',
        'for my ccna: bgp keeps bouncing',
        'vlan 20 is not getting through the trunk',
      ];
      for (final s in samples) {
        final once = NetworkingLanguage.understand(s);
        expect(NetworkingLanguage.understand(once), once, reason: s);
      }
    });
  });

  group('literal values survive the language layer', () {
    const samples = [
      'why is 192.168.1.10/24 not reachable',
      'what is the usable range of 10.0.0.0/22',
      'show ip route 10.1.1.0/24',
      'the acl denies 172.16.4.5 on port 443',
    ];
    for (final s in samples) {
      test('"$s"', () {
        final u = NetworkingLanguage.understand(s);
        for (final token in s.split(' ')) {
          if (RegExp(r'[0-9]').hasMatch(token)) expect(u, contains(token));
        }
      });
    }
  });

  group('a statement is a question when it describes a fault', () {
    for (final q in [
      'bgp keeps bouncing',
      'traffic dies when it crosses the tunnel',
      'nobody can get an ip address this morning',
      'the link light is amber',
    ]) {
      test('"$q"', () => expect(NetworkingIntellect.answer(q), isNotNull));
    }
  });

  group('judgement questions get an engineer, not a shopping list', () {
    for (final q in [
      'should i run ospf over the wan',
      'would you run ospf over a wan',
      'is a flat network ever ok',
      'what should i monitor on a switch',
      'how do i make the network redundant without doubling cost',
    ]) {
      test('"$q"', () => expect(NetworkingIntellect.answer(q), isNotNull));
    }

    test('a judgement answer names the trade-off, not a model number', () {
      final a = text('should i run ospf over the wan').toLowerCase();
      expect(a, contains('bgp'));
      expect(a, contains('flood'));
    });
  });

  group('purchase and selection still belong to the advisor', () {
    for (final q in [
      'is a poe switch worth it?',
      'should i buy a managed switch for the office?',
      'what vpn should i use for two offices?',
    ]) {
      test('"$q"', () => expect(NetworkingIntellect.answer(q), isNull));
    }

    test('a build brief is still the planner', () {
      expect(
        NetworkingIntellect.answer('2 routers, 2 switches and 10 pcs'),
        isNull,
      );
    });
  });

  test('the vocabulary is exposed for the capability catalogue', () {
    expect(NetworkingLanguage.vocabulary, isNotEmpty);
    expect(
      NetworkingLanguage.vocabulary.toSet().length,
      NetworkingLanguage.vocabulary.length,
    );
  });
}
