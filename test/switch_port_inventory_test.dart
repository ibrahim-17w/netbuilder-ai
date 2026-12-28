import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/design_quality_service.dart';
import 'package:net_builder/services/validator_service.dart';

NetworkIntent _switchPlan(List<String> ports, {bool exact = false}) =>
    NetworkIntent(
      projectName: 'Known switch ports',
      nodes: [
        const NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
        for (var i = 0; i < ports.length; i++)
          NetNode(name: 'PC${i + 1}', type: 'pc', model: 'PC-PT'),
      ],
      links: [
        for (var i = 0; i < ports.length; i++)
          NetLink(
            a: 'SW1',
            aIf: ports[i],
            b: 'PC${i + 1}',
            bIf: 'f0',
            exactPorts: exact,
          ),
      ],
    );

void main() {
  test('twenty-four access ports and two gigabit uplinks fit', () {
    final intent = _switchPlan([
      for (var i = 1; i <= 24; i++) 'Fa0/$i',
      'Gi0/1',
      'GigabitEthernet0/2',
    ]);
    expect(
      ValidatorService.validate(intent).map((issue) => issue.message),
      isNot(contains(contains('ports of that type'))),
    );
    final sw = DesignQualityService.analyze(
      intent,
    ).capacity.singleWhere((line) => line.subject == 'SW1');
    expect(sw.utilization, 1);
    expect(sw.detail, contains('26 of 26 ports used'));
  });

  test('unused fast ports do not cover gigabit overflow', () {
    final intent = _switchPlan(['g0/1', 'Gi0/2', 'gig0/3']);
    expect(
      ValidatorService.validate(intent).map((issue) => issue.message),
      contains(allOf(contains('uses 3 GigabitEthernet'), contains('only 2'))),
    );
  });

  test('an exact request for one nonexistent port reports the name', () {
    final intent = _switchPlan(['Gig0/7'], exact: true);
    expect(
      ValidatorService.validate(intent).map((issue) => issue.message),
      contains(contains('has no physical port named gigabitethernet0/7')),
    );
  });
}
