import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/offline_knowledge.dart';
import 'package:net_builder/services/scope_gate.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';

void main() {
  String? respond(
    String q, {
    String prevQ = '',
    String prevA = '',
    int routers = 0,
  }) => ChatTurnContinuity.reply(
    q,
    previousQuestion: prevQ,
    previousAnswer: prevA,
    routers: routers,
    hasPlan: routers > 0,
  );
  test('exact export: Arabic replay stays about IP, not a topology', () {
    final answer = respond(
      'repeat in Arabic',
      prevQ: 'what is an IP address',
      prevA: 'An IP address is a logical address',
    );
    expect(answer, contains('عنوان'));
    expect(answer, contains('IPv6'));
    expect(
      respond(
        'repeat in Arabic',
        prevQ: 'my custom question',
        prevA: 'some answer',
      ),
      contains('لم أغيّر'),
    );
    expect(respond('what is ARP?'), isNull);
  });
  test('AP advice handoff uses the human count and actual estimate', () {
    final a = respond(
      'ok build me the network',
      prevQ: 'How many access points do I need for 40 users?',
      prevA: 'Plan for 2 wired access points, then survey.',
    );
    expect(a, contains('40 users'));
    expect(a, contains('2 access points'));
    expect(a, contains('How many wired PCs'));
    expect(
      respond(
        'build the network',
        prevQ: 'Use OSPF',
        prevA: 'text',
        routers: 3,
      ),
      isNull,
    );
  });
  test(
    'asks instead of inventing host counts; explains a lone OSPF router',
    () {
      expect(
        respond(
          'add 2 routers 2 switches and the corresponding pcs and servers',
          routers: 3,
        ),
        contains('How many'),
      );
      expect(
        respond('Use OSPF for routing', routers: 1),
        contains('no router neighbor'),
      );
      expect(respond('Use OSPF for routing', routers: 3), isNull);
    },
  );
  test('repair is narrow; AD is not globally rewritten', () {
    expect(
      ChatTurnContinuity.editText('AD domain', hasPlan: true),
      'AD domain',
    );
    expect(ChatTurnContinuity.editText('ad 12 pc', hasPlan: false), 'ad 12 pc');
    expect(
      ChatTurnContinuity.editText(
        'I meant for the previous network add 12 pc',
        hasPlan: true,
      ),
      'add 12 pc',
    );
  });
  test(
    'ad 12 pc adds to the real validated plan without replacing equipment',
    () {
      const brief = '3 routers, 3 switches, 1 PC and 1 server';
      final base = NetworkIntent.parseSimple('lab', brief);
      final req = ChatTurnContinuity.editText('ad 12 pc', hasPlan: true);
      final legacy = NetworkIntent.followUp(
        previous: base,
        previousBrief: brief,
        brief: req,
        parsed: NetworkIntent.parseSimple('lab', req),
        project: 'lab',
      );
      final out = RequestCoordinator.coordinate(
        text: req,
        turnId: 'r',
        conversationId: 'lab',
        projectId: 'lab',
        target: 'packet-tracer',
        base: base,
        legacyCandidate: legacy.plan,
        legacyBrief: req,
      );
      expect(
        out.isBlocked,
        isFalse,
        reason: out.interpretation.issues.map((i) => i.message).join('; '),
      );
      final after = out.candidate!;
      final oldNames = base.nodes.map((n) => n.name).toSet();
      for (final pc in after.nodes.where(
        (n) => n.type == 'pc' && !oldNames.contains(n.name),
      )) {
        expect(
          after.links.where((l) => l.a == pc.name || l.b == pc.name),
          isNotEmpty,
          reason: 'No cable for ${pc.name}',
        );
        expect(
          after.addressing.where((a) => a.node == pc.name),
          isNotEmpty,
          reason: 'No address for ${pc.name}',
        );
      }
      for (final t in ['router', 'switch', 'server', 'pc']) {
        final before = base.nodes.where((n) => n.type == t);
        final actual = after.nodes.where((n) => n.type == t);
        expect(
          actual.map((n) => n.name),
          containsAll(before.map((n) => n.name)),
        );
        expect(actual.length, before.length + (t == 'pc' ? 12 : 0));
      }
    },
  );
  test('repeated AP sizing gives a short, reusable answer', () {
    const q = 'How many access points do I need for 40 users?';
    final a = respond(
      q,
      prevQ: q,
      prevA: 'Plan for 2 wired access points, then survey.',
    )!;
    expect(a, startsWith('Plan for 2 wired access points'));
    expect(a.length, lessThan(170));
    expect(
      respond('ok build me the network', prevQ: q, prevA: a),
      contains('40 users'),
    );
  });
  test('IPv4 and social fixes', () {
    final a = OfflineKnowledge.answerFor('what is an IP address')!;
    expect(a, contains('/31'));
    expect(a, contains('/32'));
    expect(a, contains('loopback'));
    expect(a, isNot(contains('everything else is public')));
    expect(ScopeGate.repairSocialTypos('hiy'), 'hi');
  });
}
