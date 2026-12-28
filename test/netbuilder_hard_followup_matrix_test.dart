import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/build_request_reader.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';
import 'package:net_builder/services/starter_business_conversation.dart';

const _baseBrief =
    'Build two routers, two switches and 6 PCs using static routing.';
NetworkIntent parse(String command) =>
    NetworkIntent.parseSimple('new-round', command);
RequestCoordinatorOutcome turn(NetworkIntent base, String message) {
  final parsed = parse(message);
  final old = NetworkIntent.followUp(
    previous: base,
    previousBrief: _baseBrief,
    brief: message,
    parsed: parsed,
    project: 'new-round',
  );
  return RequestCoordinator.coordinate(
    text: message,
    turnId: 'qa-2',
    conversationId: 'qa-2',
    projectId: 'qa-2',
    target: 'packet-tracer',
    base: base,
    baseBrief: _baseBrief,
    legacyCandidate: old.plan,
    legacyBrief: old.brief,
  );
}

String snapshot(NetworkIntent n) => jsonEncode(n.toJson());
ChatMessage message(String role, String text) =>
    ChatMessage(role: role, text: text, createdAt: '2026-01-01T00:00:00Z');

void main() {
  const noMutate = <String>[
    "What if we doubled the number of PCs later?",
    "I might add a server next term, but not now.",
    "Don't add 9 PCs to the current lab.",
    "Do not replace OSPF with static routes.",
    "Leave the network as-is; just tell me what OSPF does.",
    "Would moving to two subnets be easier?",
    "What would happen if I deleted the router?",
    "Could we talk through a second site before changing anything?",
    "Keep the previous network; no changes today.",
    "Show me which switches are already there.",
    "Can the 4 PCs reach each other as a learning exercise?",
    "ما بدي تغيّر شي بالشبكة هلأ.",
    "إذا ضفنا ٤ أجهزة بكرا شو بيتغيّر؟",
    "بس اشرح وظيفة الراوتر، لا تعدّل الشبكة.",
    "لنفرض استخدمنا OSPF بس بدون ما تعمل تعديل",
    "Do you recommend removing R2, not actually doing it?",
    "Why did we choose /24 instead of /26?",
    "Pause all changes; I only wanted a sketch.",
    "Would an Ubuntu VM be able to run GNS3 for this class lab?",
    "Can I open the existing network with a simulator other than Packet Tracer?",
    "Explain how to divide this site into two VLANs; do not implement it.",
    "If we replace the switch, would the old ports map one for one?",
    "Which existing machines would move if I chose VLAN 20?",
    "Just list the current router and switch models.",
  ];
  for (final prompt in noMutate) {
    test('discussion or refusal cannot mutate: $prompt', () {
      final base = parse(_baseBrief);
      final original = snapshot(base);
      final outcome = turn(base, prompt);
      expect(
        outcome.candidate == null || snapshot(outcome.candidate!) == original,
        isTrue,
        reason:
            '${outcome.route} ${outcome.disposition}; nodes ${base.nodes.length}→${outcome.candidate?.nodes.length}; links ${base.links.length}→${outcome.candidate?.links.length}; ${outcome.interpretation.issues.map((i) => i.message).join('; ')}',
      );
      expect(snapshot(base), original);
    });
  }

  const edits = <(String, int)>[
    ("Add 1 PC to SW01", 0),
    ("Add 1 PC to SW2.", 1),
    ("Please add 2 PCs to SW2", 2),
    ("add 3 pcs to sw1!", 3),
    ("Add 2 PCs to SW1.", 2),
    ("Please add 1 PC to sw1!", 1),
    ("Add 5 PCs to SW2", 5),
    ("Add 4 PCs to SW1!", 4),
    ("add 6 PCs to SW2", 6),
    ("Add 7 PCs to SW1", 7),
    ("Add 8 PCs to SW2", 8),
    ("Add 9 PCs to SW1", 9),
    ("Add 25 PCs to SW2", 0),
    ("Add 500 PCs to SW1", 0),
    ("Add 1 PC to SW0", 0),
    ("Add 1 PC to SW4", 0),
    ("Add 2 PCs to either SW1 or SW2", 0),
    ("Add 2 PCs to SW2 or SW1", 0),
    ("Add 1 PC to SW2 and remove R2", 0),
    ("Add 2 PCs to SW1 and shut down the other switch", 0),
    ("Add 2 PCs to SW1 and rewire every PC", 0),
    ("Add 3 PCs to the switch beside the router confused which one", 0),
    ("Add 1 server to SW1 only", 0),
    ("Add 3 PCs to SW2 and assign an extra guest VLAN", 0),
  ];
  for (final row in edits) {
    test('typed placement or an atomic hold: ${row.$1}', () {
      final base = parse(_baseBrief);
      final before = snapshot(base);
      final outcome = turn(base, row.$1);
      if (row.$2 == 0) {
        expect(
          outcome.isBlocked,
          true,
          reason: outcome.interpretation.issues
              .map((i) => i.message)
              .join('; '),
        );
        expect(outcome.candidate, isNull);
      } else {
        expect(
          outcome.isBlocked,
          false,
          reason: outcome.interpretation.issues
              .map((i) => i.message)
              .join('; '),
        );
        final updated = outcome.candidate!;
        expect(updated.nodes, hasLength(base.nodes.length + row.$2));
        expect(
          updated.links.take(base.links.length).map((l) => l.toJson()),
          base.links.map((l) => l.toJson()),
        );
        expect(
          updated.addressing
              .take(base.addressing.length)
              .map((a) => a.toJson()),
          base.addressing.map((a) => a.toJson()),
        );
        final sw = RegExp(
          r'sw[12]',
          caseSensitive: false,
        ).firstMatch(row.$1)![0]!.toLowerCase();
        expect(
          updated.links
              .skip(base.links.length)
              .map((l) => l.a.toLowerCase())
              .toSet(),
          {sw},
        );
        expect(
          updated.links.skip(base.links.length).every((l) => l.exactPorts),
          isTrue,
        );
      }
      expect(snapshot(base), before);
    });
  }

  const addresses = <(String, int, String, String)>[
    (
      "I need 1 router, 1 switch and 5 PCs on LAN 10.6.25.48/29.",
      5,
      "255.255.255.248",
      "10.6.25.49",
    ),
    (
      "Build 1 router, 1 switch and 13 PCs on LAN 172.19.34.224/28.",
      13,
      "255.255.255.240",
      "172.19.34.225",
    ),
    (
      "Place 1 router, 1 switch and 8 PCs on LAN 10.98.19.112/28.",
      8,
      "255.255.255.240",
      "10.98.19.113",
    ),
    (
      "I need 1 router, 1 switch and 6 PCs on LAN 192.168.102.192/26.",
      6,
      "255.255.255.192",
      "192.168.102.193",
    ),
    (
      "Build 1 router, 1 switch and 3 PCs on LAN 172.21.3.24/29.",
      3,
      "255.255.255.248",
      "172.21.3.25",
    ),
    (
      "Make a network with 1 router, 1 switch, 15 PCs on LAN 10.40.56.96/27.",
      15,
      "255.255.255.224",
      "10.40.56.97",
    ),
    (
      "Build 1 router, 1 switch, 4 PCs on LAN 172.22.89.0/23.",
      4,
      "255.255.254.0",
      "172.22.88.1",
    ),
    (
      "Use 1 router, 1 switch and 2 PCs on LAN 10.17.33.16/29, gateway 10.17.33.21.",
      2,
      "255.255.255.248",
      "10.17.33.21",
    ),
    (
      "1 router, 1 switch and 21 PCs on LAN 192.168.74.160/27.",
      21,
      "255.255.255.224",
      "192.168.74.161",
    ),
    (
      "1 router, 2 switches and 19 PCs on LAN 10.15.33.96/27.",
      19,
      "255.255.255.224",
      "10.15.33.97",
    ),
    (
      "2 switches and 6 PCs on LAN 172.26.63.32/29 with no router.",
      6,
      "255.255.255.248",
      "0.0.0.0",
    ),
    (
      "1 router, 1 switch and 1 PC on LAN 192.168.80.132/30.",
      1,
      "255.255.255.252",
      "192.168.80.133",
    ),
  ];
  for (final row in addresses) {
    test('pinned LAN evidence: ${row.$1}', () {
      final plan = parse(row.$1);
      final hosts = plan.nodes.where((n) => n.type == 'pc');
      expect(hosts, hasLength(row.$2), reason: plan.notes.join(' '));
      for (final n in hosts) {
        final ip = PacketTracerAdapter.endpointIpConfig(plan, n.name);
        expect(ip['mask'], row.$3);
        expect(ip['gw'], row.$4);
        expect(ip['ip'], isNot('0.0.0.0'));
      }
    });
  }
  const invalid = <String>[
    "1 router, 2 switches and 7 PCs on LAN 192.168.105.224/29.",
    "1 router, 1 switch and 8 PCs on LAN 10.20.77.240/29.",
    "Build 1 router, 1 switch, 2 PCs on LAN 172.25.17.8/30.",
    "Use 1 switch and 8 PCs on LAN 192.168.123.160/29 with no routers.",
    "Create 1 router, 1 switch and 14 PCs on LAN 10.14.19.112/28.",
    "Build 1 router, 1 switch and 45 PCs on LAN 10.31.96.64/27.",
    "1 router, 1 switch and 15 PCs on LAN 10.18.96.240/28.",
    "Use 1 router, 1 switch and 1 PC on LAN 192.168.37.144/31.",
    "Make 1 router, 1 switch and 1 PC on LAN 10.51.66.184/32.",
    "Configure 1 router, 1 switch and 28 PCs on LAN 10.21.60.32/28.",
    "Build 1 router, 1 switch and 10 PCs on LAN 172.31.18.16/29.",
    "Make a lab with 1 router, 1 switch and 18 PCs on LAN 10.21.66.160/28.",
  ];
  for (final prompt in invalid) {
    test('over-full LAN held before export: $prompt', () {
      final p = parse(prompt);
      expect(p.planningSource, 'address-capacity-review');
      expect(p.nodes, isEmpty);
      expect(p.addressing, isEmpty);
    });
  }
  const handoffs = <(String, bool)>[
    ("Please save my standing lab file today.", false),
    ("Export the current topology now.", true),
    ("Save my current Packet Tracer file now!", true),
    ("Go ahead and compile our pkt file now.", true),
    ("Kindly export this topology.", true),
    ("Please create my current lab file.", true),
    ("Write the standing pkt file for me.", true),
    ("Could you create our pkt when the teacher releases the brief?", false),
    ("Is a .pkt export always needed for an Ubuntu GNS3 lab?", false),
    ("Save the file once I have approved the VLANs.", false),
    ("Wait for me before exporting.", false),
    ("I don't approve saving the Packet Tracer file yet.", false),
    ("Never generate a pkt from an unreviewed draft.", false),
    ("Talk me through the export, not the actual file.", false),
    ("After swapping R2, generate the pkt file.", false),
    ("If I say yes next turn, compile the file then.", false),
    ("Please export our file\nand add a router", false),
    ("Do not create any file or topology.", false),
    ("Would you save the file there?", false),
    ("I need only a screenshot of the plan before export.", false),
  ];
  for (final row in handoffs) {
    test('explicit file consent vocabulary: ${row.$1}', () {
      expect(BuildRequestReader.matches(row.$1), row.$2);
    });
  }
  const starters = <(String, bool)>[
    ("We only need advice today.", false),
    ("Go ahead.", false),
    ("Show the basic layout.", false),
    ("Preview the starter lab.", false),
    ("I might need a second location next year.", false),
    ("We have 16 employees and 0 guest Wi-Fi clients.", false),
    ("We have 12 staff, no Wi-Fi for now.", false),
    ("Put it off until I review everything.", false),
    ("Do not build our network this week.", false),
    ("Can you build a starter plan?", false),
    ("Is that the same as exporting the Packet Tracer file?", false),
    ("Make the starter design.", true),
    ("Please build this starter plan.", true),
    ("Create the starter design!", true),
    ("Yes, make this starter lab.", true),
    ("Okay, create this starter plan.", true),
  ];
  for (final row in starters) {
    test(
      'ready advice does not become a plan without explicit scope: ${row.$1}',
      () {
        const opener = "We're starting a business. What gear should we get?";
        const facts = '10 employees at one site.';
        String reply(String t, List<ChatMessage> history) =>
            StarterBusinessConversation.handle(
              text: t,
              history: history,
              hasStandingPlan: false,
            )!.reply!;
        final intro = message('user', opener);
        final setup = [
          intro,
          message('model', reply(opener, [])),
          message('user', facts),
        ];
        final history = [
          ...setup,
          message('model', reply(facts, setup.take(2).toList())),
        ];
        final r = StarterBusinessConversation.handle(
          text: row.$1,
          history: history,
          hasStandingPlan: false,
        );
        expect(r?.buildBrief != null, row.$2);
        if (row.$2) expect(r!.buildBrief, contains('10 employees'));
        final existing = StarterBusinessConversation.handle(
          text: row.$1,
          history: history,
          hasStandingPlan: true,
        );
        expect(existing?.buildBrief, isNull);
      },
    );
  }
}
