// Invented classroom traces only; never copy an actual exported conversation.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/counted_addition.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';

const _brief = '2 routers, 2 switches, 4 PCs and 1 server';
String _snapshot(NetworkIntent plan) =>
    jsonEncode(plan.toJson(includeSecrets: false));
NetworkIntent _base() =>
    NetworkIntent.parseSimple('fictional-classroom', _brief);

RequestCoordinatorOutcome _preview(NetworkIntent base, String text) {
  final legacy = NetworkIntent.followUp(
    previous: base,
    previousBrief: _brief,
    brief: text,
    parsed: NetworkIntent.parseSimple('fictional-classroom', text),
    project: 'fictional-classroom',
  );
  return RequestCoordinator.coordinate(
    text: text,
    turnId: 'invented-replay',
    conversationId: 'fictional-classroom',
    projectId: 'fictional-classroom',
    target: 'packet-tracer',
    base: base,
    baseBrief: _brief,
    legacyCandidate: legacy.plan,
    legacyBrief: legacy.brief,
  );
}

NetworkIntent _accept(
  NetworkIntent base,
  String text, {
  required int pcs,
  required int servers,
}) {
  final original = _snapshot(base);
  final r = _preview(base, text);
  expect(_snapshot(base), original);
  expect(
    r.isBlocked,
    isFalse,
    reason: r.interpretation.issues.map((issue) => issue.message).join('; '),
  );
  final plan = r.candidate!;
  final expected = {'router': 2, 'switch': 2, 'pc': pcs, 'server': servers};
  for (final e in expected.entries) {
    expect(plan.nodes.where((d) => d.type == e.key), hasLength(e.value));
  }
  expect(plan.nodes, hasLength(expected.values.reduce((a, b) => a + b)));
  final oldNames = base.nodes.map((d) => d.name).toSet();
  expect(plan.nodes.map((d) => d.name), containsAll(oldNames));
  for (final node in plan.nodes.where(
    (d) =>
        const {'pc', 'server'}.contains(d.type) && !oldNames.contains(d.name),
  )) {
    expect(plan.links.any((e) => e.a == node.name || e.b == node.name), isTrue);
    expect(plan.addressing.any((a) => a.node == node.name), isTrue);
  }
  return plan;
}

String? _reply(String text, {String question = '', String answer = ''}) =>
    ChatTurnContinuity.reply(
      text,
      previousQuestion: question,
      previousAnswer: answer,
      routers: 2,
      hasPlan: true,
    );

void main() {
  test(
    'synthetic English and mixed-script additions preserve the original revision',
    () {
      final base = _base();
      final original = _snapshot(base);
      for (final text in ['add 1 PC', '\u0636\u064a\u0641 1 PC']) {
        final normalized = ChatTurnContinuity.editText(text, hasPlan: true);
        final changed = _accept(base, normalized, pcs: 5, servers: 1);
        expect(changed.nodes.length, base.nodes.length + 1);
        expect(_snapshot(base), original);
      }
    },
  );

  test('typo plus mixed digits: two additive turns keep the first edit', () {
    final one = ChatTurnContinuity.editText('ad ٣ PCs', hasPlan: true);
    expect(one, 'add 3 pc');
    final middle = _accept(_base(), one, pcs: 7, servers: 1);
    final two = ChatTurnContinuity.editText('ضيف ۲ servers', hasPlan: true);
    expect(two, 'add 2 server');
    _accept(middle, two, pcs: 7, servers: 3);
  });

  test(
    'mixed digits bind only to a live question, not cancellation or another topic',
    () {
      final base = _base();
      final unchanged = _snapshot(base);
      const question = 'add more PCs';
      final answer = _reply(question)!;
      expect(answer, contains('network has not changed'));
      expect(_snapshot(base), unchanged);
      final accepted = ChatTurnContinuity.editText(
        '۳',
        hasPlan: true,
        previousQuestion: question,
        previousAnswer: answer,
      );
      expect(accepted, 'add 3 pc');
      expect(
        ChatTurnContinuity.editText(
          '۳',
          hasPlan: true,
          previousQuestion: question,
          previousAnswer: CountedAddition.canceledArabic,
        ),
        '۳',
      );
      expect(
        ChatTurnContinuity.editText(
          '۳',
          hasPlan: true,
          previousQuestion: 'What is ARP?',
          previousAnswer: 'An address resolution protocol.',
        ),
        '۳',
      );
      _accept(base, accepted, pcs: 7, servers: 1);
    },
  );

  test('mixed-language compound additions have every cable and address', () {
    final command = ChatTurnContinuity.canonicalGroup(
      'ضيف ۲ PCs and ٣ servers',
    );
    expect(command, 'add 2 pc and add 3 server');
    _accept(_base(), command!, pcs: 6, servers: 4);
  });

  test(
    'ambiguous, unavailable, mixed and duplicate clauses cannot yield a draft',
    () {
      for (final text in [
        'add 2 PCs to either SW1 or SW2 and 1 server',
        'ضيف ۲ PCs to SW98 and ١ server',
        'add 2 PCs and enable OSPF',
        'add 2 PCs and 3 PCs',
      ]) {
        expect(ChatTurnContinuity.isGroupedAddition(text), isTrue);
        expect(ChatTurnContinuity.canonicalGroup(text), isNull, reason: text);
      }
    },
  );

  test(
    'unresolved service scope cannot partially apply a valid device add',
    () {
      final base = _base();
      final original = _snapshot(base);
      final r = _preview(base, 'add a printer and change only SRV98 to DNS');
      expect(r.isBlocked, isTrue);
      expect(r.changeSet, isNull);
      expect(_snapshot(base), original);
    },
  );

  test('Arabic repeat preserves exact classroom device, value and command', () {
    const original = 'From device R2: show ip route 192.0.2.0';
    expect(
      _reply(
        'عيد الجواب بالعربي',
        question: 'How do I read the lab routing table?',
        answer: original,
      ),
      contains(original),
    );
    expect(
      ChatTurnContinuity.canonicalGroup('Can I add ۲ PCs and ٣ servers?'),
      isNull,
    );
  });
}
