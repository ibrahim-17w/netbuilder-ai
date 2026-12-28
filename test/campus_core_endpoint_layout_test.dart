import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/campus_cluster_coordinates.dart';

void main() {
  test('direct core server does not disable crowded-campus layout', () {
    final nodes = [
      NetNode(name: 'Core', type: 'switch'),
      NetNode(name: 'Server', type: 'server'),
    ];
    final links = <NetLink>[];
    void add(String a, String b) {
      links.add(NetLink(a: a, aIf: '', b: b, bIf: '', cable: 'copper'));
    }

    add('Core', 'Server');
    for (var i = 0; i < 4; i++) {
      final sw = 'Access$i';
      nodes.add(NetNode(name: sw, type: 'switch'));
      add('Core', sw);
      for (var j = 0; j < 16; j++) {
        final pc = 'PC${i}_$j';
        nodes.add(NetNode(name: pc, type: 'pc'));
        add(sw, pc);
      }
    }
    final plan = NetworkIntent(
      projectName: 'Campus',
      nodes: nodes,
      links: links,
    );
    final coords = campusClusterCoordinates(plan);
    expect(coords, hasLength(70));
    expect(coords.values.map((p) => p.join(',')).toSet(), hasLength(70));
    final core = coords['Core']!, server = coords['Server']!;
    expect(server[0], isNot(core[0]));
    expect(server[1], isNot(core[1]));
    expect(
      (server[0] - core[0]).abs(),
      lessThan((coords['Access1']![0] - core[0]).abs()),
    );
    expect(plan.links, hasLength(69));
  });
}
