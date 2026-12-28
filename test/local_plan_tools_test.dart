import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/local_plan_tools.dart';

final plan = NetworkIntent(
  projectName: 'Local proof',
  nodes: const [
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
  ],
  links: const [
    NetLink(a: 'SW1', aIf: 'Fa0/1', b: 'PC1', bIf: 'Fa0', cable: 'copper'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC2', bIf: 'Fa0', cable: 'copper'),
  ],
  interfaces: const [
    InterfaceConfig(
      device: 'SW1',
      iface: 'Fa0/1',
      mode: 'access',
      accessVlan: 30,
    ),
  ],
  addressing: const [
    InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '192.168.30.2/28'),
  ],
  layout: const {'SW1': Offset(500, 500), 'PC1': Offset(620, 500)},
);

void main() {
  test(
    'isolated repro retains local wiring and addresses and refuses dependent plans',
    () {
      const src = NetworkIntent(
        projectName: 'Repro',
        routing: 'none',
        nodes: [
          NetNode(name: 'A', type: 'pc'),
          NetNode(name: 'B', type: 'pc'),
          NetNode(name: 'C', type: 'pc'),
        ],
        links: [NetLink(a: 'A', aIf: 'eth0', b: 'B', bIf: 'eth0')],
        addressing: [
          InterfaceAddr(node: 'A', iface: 'eth0', ipCidr: '192.0.2.1/24'),
          InterfaceAddr(node: 'C', iface: 'eth0', ipCidr: '198.51.100.1/24'),
        ],
      );
      final out = localComponentRepro(src, 'A');
      expect(out?.nodes.map((n) => n.name), ['A', 'B']);
      expect(out?.links.length, 1);
      expect(out?.addressing.single.ipCidr, '192.0.2.1/24');
      expect(src.nodes.length, 3);
      expect(localComponentRepro(src.copyWith(routing: 'ospf'), 'A'), isNull);
    },
  );

  test(
    'retains manual positions and assigns nearby non-overlapping position for unplaced clients',
    () {
      final spots = PacketTracerAdapter.resolvedCanvasPositions(plan, {
        'style': 'campus',
      });
      final swapped = PacketTracerAdapter.resolvedCanvasPositions(plan, {
        'style': 'mesh',
      });
      expect(spots['SW1'], [500, 500]);
      expect(spots['PC1'], [620, 500]);
      final p = spots['PC2']!, q = Offset(p[0].toDouble(), p[1].toDouble());
      expect((q - const Offset(500, 500)).distance, inInclusiveRange(100, 240));
      expect((q - const Offset(620, 500)).distance, greaterThan(100));
      expect(swapped['PC2'], spots['PC2']);
    },
  );
  test('recipe stable for same input, detects generation and policy drift', () {
    final recipe = LocalBuildRecipe.fromPlan(plan);
    final json = jsonDecode(jsonEncode(recipe.toJson()));
    expect(recipe.compareJson(json), isEmpty);
    final diff = LocalBuildRecipe.fromPlan(plan, generation: 'different');
    expect(diff.id, isNot(recipe.id));
    expect(diff.compareJson(json), ['generation']);
    final change = LocalBuildRecipe.fromPlan(plan.copyWith(interfaces: []));
    expect(change.compareJson(json), contains('interfaces'));
  });
  test('lookup uses saved address, interface and cable records', () {
    final index = LocalPlanSearch(plan);
    expect(
      index.find('192.168.30.0/28', category: 'Prefix/address').single.device,
      'PC1',
    );
    expect(
      index.find('fa0/2', category: 'Port').single.source,
      'Saved cable endpoint',
    );
    expect(
      index.find('30', category: 'VLAN').single.source,
      startsWith('Saved access VLAN'),
    );
  });
}
