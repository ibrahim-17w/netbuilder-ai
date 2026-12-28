import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/nlu/slots.dart';
import 'package:net_builder/services/packet_tracer/brief_reader.dart';

void main() {
  const devices = <(String, String, String, int)>[
    ('I need two Cisco 829 routers for a lesson.', 'router', '829', 2),
    ('Use Catalyst 3560 switches, 4 of them.', 'switch', '3560', 4),
    ('Set up 3 Cisco 2911 routers.', 'router', '2911', 3),
    ('One school lab using Cisco 4321 routers.', 'router', '4321', 1),
    ('Use two Catalyst 2950 switches for this lab.', 'switch', '2950', 2),
  ];
  for (final (text, kind, model, count) in devices) {
    test('inventory distinguishes model from quantity: $text', () {
      final slots = BriefSlotPipeline.extract('held-out', text);
      final plan = NetworkIntent.parseSimple('held-out', text);
      expect(slots.count(kind), count);
      final inventory = plan.nodes.where((n) => n.type == kind).toList();
      expect(inventory, hasLength(count), reason: plan.notes.join(' '));
      expect(inventory.every((n) => n.model?.contains(model) ?? false), isTrue);
    });
  }

  const counts = <(String, String, int)>[
    ('Build exactly 2960 switches.', 'switch', 2960),
    ('switches: 2960', 'switch', 2960),
    ('Plan at least 2911 routers.', 'router', 2911),
    ('2960 x switches', 'switch', 2960),
    ('I need 2911 PCs for the large classroom brief.', 'pc', 2911),
    ('Plan 1500 Cisco 2960 switches.', 'switch', 1500),
  ];
  for (final (text, kind, count) in counts) {
    test(
      'declared thousands stay quantities without creating a live network: $text',
      () {
        expect(BriefSlotPipeline.extract('held-out', text).count(kind), count);
        final bridged = NetworkIntent.bridgeBrief(text);
        final read = PtBriefRequest.read(bridged);
        expect(
          BriefSlotPipeline.extract('held-out', read.plannerText).count(kind),
          count,
        );
        expect(read.plannerText, contains('$count'));
      },
    );
  }

  const pairSubnets = <(String, Set<String>)>[
    ('Set up 2 routers on 172.23.0.0/16.', {'172.23.0.1/16', '172.23.0.2/16'}),
    (
      'Connect two routers over 10.21.32.0/20.',
      {'10.21.32.1/20', '10.21.32.2/20'},
    ),
    (
      'Build two routers on 192.168.39.8/30.',
      {'192.168.39.9/30', '192.168.39.10/30'},
    ),
  ];
  for (final (text, addresses) in pairSubnets) {
    test('the only link uses its stated subnet: $text', () {
      final plan = NetworkIntent.parseSimple('held-out', text);
      expect(plan.nodes.map((node) => node.type).toList(), [
        'router',
        'router',
      ]);
      expect(plan.links, hasLength(1));
      expect(plan.addressing.map((a) => a.ipCidr).toSet(), addresses);
    });
  }
}
