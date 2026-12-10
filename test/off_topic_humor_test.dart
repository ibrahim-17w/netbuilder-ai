import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/scope_gate.dart';

/// The decline may smile, but it stays a decline: a category-matched witty
/// opener, then the same helpful body - and never a coverage confession.
void main() {
  const banned = [
    'offline material',
    'not in my',
    'not covered',
    'no saved knowledge',
    'cannot determine',
    'outside what',
    'could not answer',
    "i don't know",
    'خارج ما لدي',
    'لا أعرف',
  ];

  test('math asks get the arithmetic opener over the same body', () {
    final text = ScopeGate.declineFor('what is 2+2');
    expect(text, contains('CIDR'));
    expect(text, contains('networking side of NetBuilder AI'));
  });

  test('code asks get the config opener', () {
    final text = ScopeGate.declineFor('write a python script to scrape a site');
    expect(text, contains('Cisco'));
    expect(text, contains('networking side of NetBuilder AI'));
  });

  test('jokes and weather get the small-talk opener', () {
    final text = ScopeGate.declineFor('tell me a joke');
    expect(text, anyOf(contains('spanning tree'), contains('routing table')));
    expect(text, contains('networking side of NetBuilder AI'));
  });

  test('the choice is deterministic for a given text', () {
    expect(
      ScopeGate.declineFor('what is the weather today'),
      ScopeGate.declineFor('what is the weather today'),
    );
  });

  test('no opener contains a banned coverage wall', () {
    for (final ask in [
      'what is 2+2',
      'write a python script',
      'write my homework essay',
      'act as a chef',
      'tell me a joke',
      'what is the weather today',
      'ما هو الطقس اليوم؟',
    ]) {
      final text = ScopeGate.declineFor(ask).toLowerCase();
      for (final phrase in banned) {
        expect(text, isNot(contains(phrase)), reason: '$ask -> $phrase');
      }
      if (!RegExp(r'[\u0621-\u064a]').hasMatch(ask)) {
        expect(text, contains('network'), reason: ask);
      }
    }
  });

  test('arabic asks keep the arabic body', () {
    final text = ScopeGate.declineFor('ما هو الطقس اليوم؟');
    expect(text, contains('تخصصي'));
    expect(text, contains('الشبكة التي تريدها'));
  });
}
