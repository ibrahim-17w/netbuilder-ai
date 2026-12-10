import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/topology_layout_tools.dart';

void main() {
  const positions = <String, Offset>{
    'R1': Offset(100, 100),
    'SW1': Offset(180, 140),
    'PC1': Offset(260, 200),
    'PC2': Offset(320, 260),
  };

  test('align only moves the selection and uses the requested edge', () {
    final left = TopologyLayoutTools.align(positions, {
      'SW1',
      'PC1',
      'PC2',
    }, LayoutAlign.left);
    expect(left['SW1']!.dx, 180);
    expect(left['PC1']!.dx, 180);
    expect(left['PC2']!.dx, 180);
    expect(left['SW1']!.dy, 140, reason: 'vertical position is untouched');
    expect(left['R1'], positions['R1'], reason: 'unselected devices stay put');

    final top = TopologyLayoutTools.align(positions, {
      'SW1',
      'PC1',
      'PC2',
    }, LayoutAlign.top);
    expect(top['SW1']!.dy, 140);
    expect(top['PC1']!.dy, 140);
    expect(top['PC2']!.dy, 140);
    expect(top['PC2']!.dx, 320);
  });

  test('a selection smaller than two is returned unchanged', () {
    final same = TopologyLayoutTools.align(positions, {
      'R1',
    }, LayoutAlign.centerX);
    expect(same, positions);
  });

  test('distribute spreads the middle devices evenly', () {
    const uneven = <String, Offset>{
      'A': Offset(0, 50),
      'B': Offset(30, 50),
      'C': Offset(200, 50),
      'D': Offset(300, 50),
    };
    final out = TopologyLayoutTools.distribute(uneven, {
      'A',
      'B',
      'C',
      'D',
    }, horizontal: true);
    expect(out['A']!.dx, 0);
    expect(out['B']!.dx, 100);
    expect(out['C']!.dx, 200);
    expect(out['D']!.dx, 300);
    expect(out['B']!.dy, 50, reason: 'only the distributed axis changes');

    final vertical = TopologyLayoutTools.distribute(uneven, {
      'A',
      'B',
      'C',
      'D',
    }, horizontal: false);
    expect(vertical['B']!.dy, 50);
    expect(vertical['A']!.dy, 50);
  });

  test('distribute needs three devices', () {
    final out = TopologyLayoutTools.distribute(positions, {
      'SW1',
      'PC1',
    }, horizontal: true);
    expect(out, positions);
  });

  test('snap rounds the selection to the grid', () {
    const offGrid = <String, Offset>{
      'R1': Offset(101, 98),
      'PC1': Offset(250, 13),
    };
    final out = TopologyLayoutTools.snap(offGrid, {'R1', 'PC1'});
    expect(out['R1'], const Offset(96, 96));
    expect(out['PC1'], const Offset(240, 24));
  });
}
