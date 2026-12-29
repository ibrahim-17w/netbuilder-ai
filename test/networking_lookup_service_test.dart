import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/networking_lookup_service.dart';

/// The scoped lookup is networking-only, sends one redacted query, and
/// reports its source. Tests inject the fetch seam, so nothing here touches
/// the network.
void main() {
  test(
    'manual retry skips lookup actions but never reaches past a new topic',
    () {
      const question = 'Why does OSPF remain in EXSTART?';
      expect(
        NetworkingLookupService.latestQuestion([
          'Look this up',
          '/lookup',
          question,
        ]),
        question,
      );
      expect(
        NetworkingLookupService.latestQuestion(['hello', question]),
        isNull,
      );
      expect(
        NetworkingLookupService.latestQuestion([
          '/build an OSPF lab',
          question,
        ]),
        isNull,
      );
    },
  );

  test('an off-topic question is never looked up', () async {
    var calls = 0;
    final result = await NetworkingLookupService.lookup(
      question: 'what is the capital of france',
      fetch: (uri) async {
        calls++;
        return null;
      },
    );
    expect(result, isNull);
    expect(calls, 0, reason: 'the scope gate runs before any request');
    expect(
      NetworkingLookupService.canLookUp('how do i set up an email campaign'),
      isFalse,
    );
  });

  test('the query sent is redacted and one line', () {
    final query = NetworkingLookupService.queryFor(
      'ospf password Secret123 on 10.1.2.3\nshow run',
    );
    expect(query, isNot(contains('Secret123')));
    expect(query, isNot(contains('10.1.2.3')));
    expect(query, contains('ospf'));
    expect(query, isNot(contains('\n')));
  });

  test('a DuckDuckGo abstract is returned with its source', () async {
    final result = await NetworkingLookupService.lookup(
      question: 'what is a network digital twin',
      fetch: (uri) async {
        expect(uri.host, 'api.duckduckgo.com');
        return jsonEncode({
          'Heading': 'Digital twin',
          'AbstractText':
              'A digital twin is a virtual model of a physical network used '
              'to test changes before they reach production.',
          'AbstractURL': 'https://example.test/digital-twin',
        });
      },
    );
    expect(result, isNotNull);
    expect(result!.title, 'Digital twin');
    expect(result.text, contains('virtual model'));
    expect(result.sourceLabel, 'DuckDuckGo');
    expect(result.sourceUrl, 'https://example.test/digital-twin');
    expect(result.query, contains('digital twin'));
  });

  test('when DuckDuckGo is empty the Wikipedia summary is used', () async {
    final result = await NetworkingLookupService.lookup(
      question: 'what is a network digital twin',
      fetch: (uri) async {
        if (uri.host == 'api.duckduckgo.com') return '{}';
        if (uri.path.endsWith('/w/api.php')) {
          return jsonEncode({
            'query': {
              'search': [
                {'title': 'Digital twin'},
              ],
            },
          });
        }
        if (uri.path.contains('/page/summary/')) {
          return jsonEncode({
            'title': 'Digital twin',
            'extract':
                'A digital twin is a virtual representation of an object or '
                'system that is updated with real-world data.',
            'content_urls': {
              'desktop': {'page': 'https://en.wikipedia.org/wiki/Digital_twin'},
            },
          });
        }
        return null;
      },
    );
    expect(result, isNotNull);
    expect(result!.sourceLabel, 'Wikipedia');
    expect(result.sourceUrl, contains('wikipedia.org'));
    expect(result.text, contains('virtual representation'));
  });

  test('both sources empty returns null, not a fabricated answer', () async {
    final result = await NetworkingLookupService.lookup(
      question: 'what is a network digital twin',
      fetch: (uri) async => null,
    );
    expect(result, isNull);
  });

  test(
    'troubleshooting/CLI queries try Network Engineering SE first and strip HTML cleanly',
    () async {
      final visited = <String>[];
      final result = await NetworkingLookupService.lookup(
        question: 'how to troubleshoot bgp peer flapping over gre',
        fetch: (uri) async {
          visited.add(uri.host);
          if (uri.host == 'api.stackexchange.com' &&
              uri.path.contains('/search/advanced')) {
            return jsonEncode({
              'items': [
                {
                  'question_id': 9001,
                  'accepted_answer_id': 9002,
                  'title': 'BGP peer flapping over GRE tunnel',
                  'link': 'https://networkengineering.stackexchange.com/q/9001',
                },
              ],
            });
          }
          if (uri.host == 'api.stackexchange.com' &&
              uri.path.contains('/answers/9002')) {
            return jsonEncode({
              'items': [
                {
                  'body':
                      '<p>Ensure the GRE tunnel destination is NOT learned via the '
                      'GRE tunnel itself (recursive routing). Use <code>ip route</code> '
                      'with a specific next-hop and lower <code>ip mtu 1400</code>.</p>',
                },
              ],
            });
          }
          return null;
        },
      );
      expect(visited.first, 'api.stackexchange.com');
      expect(result, isNotNull);
      expect(result!.sourceLabel, 'Network Engineering SE');
      expect(result.text, isNot(contains('<p>')));
      expect(result.text, contains('`ip route`'));
      expect(result.text, contains('recursive routing'));
    },
  );

  test('RFC queries try IETF Datatracker first', () async {
    final visited = <String>[];
    final result = await NetworkingLookupService.lookup(
      question: 'what does rfc 4271 specify for bgp',
      fetch: (uri) async {
        visited.add(uri.host);
        if (uri.host == 'datatracker.ietf.org') {
          return jsonEncode({
            'name': 'rfc4271',
            'title': 'A Border Gateway Protocol 4 (BGP-4)',
            'abstract':
                'This document defines BGP-4, an inter-Autonomous System routing '
                'protocol that exchanges network reachability information.',
          });
        }
        return null;
      },
    );
    expect(visited.first, 'datatracker.ietf.org');
    expect(result, isNotNull);
    expect(result!.sourceLabel, 'IETF Datatracker');
    expect(result.title, contains('RFC4271'));
    expect(result.sourceUrl, 'https://datatracker.ietf.org/doc/rfc4271/');
  });
}
