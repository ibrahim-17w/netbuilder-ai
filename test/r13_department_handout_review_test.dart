import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/plan_offline_reviews_screen.dart';
import 'package:net_builder/services/department_handout.dart';

const _plan = NetworkIntent(
  projectName: 'Handout Review',
  nodes: [
    NetNode(
      name: 'Local-PC',
      type: 'pc',
      siteId: 'المحاسبة',
      serviceRules: {'adminPassword': 'do-not-render'},
    ),
    NetNode(name: 'Local-SW', type: 'switch', siteId: 'المحاسبة'),
    NetNode(name: 'Far-A', type: 'router', siteId: 'Core'),
    NetNode(name: 'Far-B', type: 'router', siteId: 'Core'),
  ],
  links: [
    NetLink(a: 'Local-PC', aIf: 'f0', b: 'Local-SW', bIf: 'f0/1'),
    NetLink(a: 'Local-SW', aIf: 'f0/2', b: 'Far-A', bIf: 'g0/1'),
    NetLink(a: 'Local-SW', aIf: 'f0/3', b: 'Far-B', bIf: 'g0/1'),
  ],
  addressing: [
    InterfaceAddr(node: 'Local-PC', iface: 'f0', ipCidr: '192.0.2.20/24'),
    InterfaceAddr(node: 'Far-A', iface: 'g0/1', ipCidr: '192.0.2.1/24'),
    InterfaceAddr(node: 'Far-B', iface: 'g0/1', ipCidr: '192.0.2.2/24'),
  ],
);
void main() {
  test(
    'two linked gateway candidates remain unknown; mismatched VLAN false candidate is rejected',
    () {
      expect(
        const DepartmentHandout(
          _plan,
        ).read('المحاسبة')!.endpoints.single.derivedGateway,
        isNull,
      );
      final configured = _plan.copyWith(
        interfaces: const [
          InterfaceConfig(
            device: 'Local-SW',
            iface: 'FastEthernet0/1',
            mode: 'access',
            accessVlan: 50,
          ),
          InterfaceConfig(
            device: 'Local-SW',
            iface: 'FastEthernet0/2',
            mode: 'access',
            accessVlan: 50,
          ),
          InterfaceConfig(
            device: 'Local-SW',
            iface: 'FastEthernet0/3',
            mode: 'access',
            accessVlan: 70,
          ),
        ],
      );
      final facts = DepartmentHandout(configured).read('المحاسبة')!;
      expect(facts.endpoints.single.derivedGateway, '192.0.2.1');
      expect(facts.toString(), isNot(contains('Far-')));
      expect(facts.toString(), isNot(contains('do-not-render')));
    },
  );

  testWidgets(
    'compact Arabic handout renders only selected department with no ambiguous gateway',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(
          home: DepartmentHandoutScreen(plan: _plan, arabic: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('handout-department')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المحاسبة').last);
      await tester.pumpAndSettle();
      expect(find.text('192.0.2.20/24'), findsOneWidget);
      expect(find.text('192.0.2.1'), findsNothing);
      expect(find.text('192.0.2.2'), findsNothing);
      expect(find.textContaining('Far-'), findsNothing);
      expect(find.textContaining('do-not-render'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
