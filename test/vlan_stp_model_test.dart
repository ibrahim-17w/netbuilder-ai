import 'package:flutter/material.dart';
import 'package:net_builder/widgets/offline_lab_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/protocol_state.dart';
import 'package:net_builder/services/vlan_stp_model.dart';

void main() {
  const links = [
    NetLink(a: 'SW1', aIf: 'f0/1', b: 'SW2', bIf: 'f0/1'),
    NetLink(a: 'SW2', aIf: 'f0/2', b: 'SW3', bIf: 'f0/1'),
    NetLink(a: 'SW1', aIf: 'f0/2', b: 'SW3', bIf: 'f0/2'),
  ];
  final plan = NetworkIntent(
    projectName: 'VLAN STP',
    nodes: const [
      NetNode(name: 'SW1', type: 'switch'),
      NetNode(name: 'SW2', type: 'switch'),
      NetNode(name: 'SW3', type: 'switch'),
    ],
    links: links,
    interfaces: [
      for (final link in links)
        for (final e in [(link.a, link.aIf), (link.b, link.bIf)])
          InterfaceConfig(
            device: e.$1,
            iface: e.$2,
            mode: 'trunk',
            nativeVlan: 1,
            trunkAllowedVlans: link.a == 'SW1' && link.b == 'SW3'
                ? [10]
                : [10, 20],
          ),
    ],
  );
  final bridges = <String, StpBridgeInput>{
    'SW1': (priority: 32768, mac: '00:00:00:00:00:01'),
    'SW2': (priority: 32768, mac: '00:00:00:00:00:02'),
    'SW3': (priority: 4096, mac: '00:00:00:00:00:03'),
  };
  final ports = <(String, String), StpPortInput>{
    for (final n in ['SW1', 'SW2', 'SW3'])
      for (final i in [1, 2])
        (n, 'f0/$i'): (id: i, pathCost: n == 'SW1' && i == 2 ? 100 : 10),
  };

  test(
    'priority and configured cost select the VLAN tree, only losing port blocks',
    () {
      final result = modeledVlanStp(
        plan: plan,
        vlan: 10,
        bridges: bridges,
        ports: ports,
      );
      expect(result.unknownReason, isNull);
      expect(result.rootBySwitch['SW1'], 'SW3');
      expect(result.roles[('SW1', 'f0/1')], StpPortRole.root);
      expect(result.roles[('SW1', 'f0/2')], StpPortRole.alternate);
      expect(result.roles[('SW3', 'f0/2')], StpPortRole.designated);
      final other = modeledVlanStp(
        plan: plan,
        vlan: 20,
        bridges: {...bridges, 'SW1': (priority: 0, mac: '00:00:00:00:00:01')},
        ports: ports,
      );
      expect(other.rootBySwitch['SW3'], 'SW1');
      expect(other.roles[('SW3', 'f0/2')], isNull);
    },
  );

  test(
    'missing bridge or port inputs never become fictitious election results',
    () {
      final missing = modeledVlanStp(
        plan: plan,
        vlan: 10,
        bridges: bridges,
        ports: {},
      );
      expect(missing.roles, isEmpty);
      expect(missing.unknownReason, contains('port ID'));
      expect(
        modeledVlanStp(
          plan: plan,
          vlan: 10,
          bridges: {},
          ports: ports,
        ).unknownReason,
        contains('bridge priority'),
      );
    },
  );
  const evidence = """SW1 priority=32768 mac=0000.0000.0001
SW2 priority=32768 mac=0000.0000.0002
SW3 priority=4096 mac=0000.0000.0003
sw1 Fa0/1 id=32769 cost=10
SW1 FastEthernet0/2 id=32770 cost=100
SW2 Fa0/1 id=32769 cost=10
SW2 Fa0/2 id=32770 cost=10
SW3 Fa0/1 id=32769 cost=10
SW3 Fa0/2 id=32770 cost=10""";

  test(
    'typed evidence binds observed aliases and rejects repeated or unrelated ports',
    () {
      final confirmed = reviewVlanStpEvidence(
        plan: plan,
        vlan: 10,
        observations: evidence,
      );
      expect(confirmed.unknownReason, isNull);
      expect(confirmed.roles[('SW1', 'f0/2')], StpPortRole.alternate);
      for (final row in [
        'SW1 Fa0/2 id=32770 cost=100',
        'SW1 Fa0/9 id=32770 cost=100',
      ]) {
        final invalid = reviewVlanStpEvidence(
          plan: plan,
          vlan: 10,
          observations: '$evidence\n$row',
        );
        expect(invalid.roles, isEmpty);
        expect(invalid.unknownReason, contains('line 10'));
      }
    },
  );

  testWidgets('exact VLAN UI names model evidence without mutating the plan', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: OfflineLabDialog(
          plan: plan,
          from: '',
          to: '',
          linkReplay: false,
          stpOnly: true,
        ),
      ),
    );
    final vlan = find.byKey(const ValueKey('offline-stp-vlan'));
    final rows = find.byKey(const ValueKey('offline-stp-evidence'));
    await t.enterText(vlan, '10');
    await t.enterText(rows, evidence);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await t.tap(find.text('Check evidence'));
    await t.pumpAndSettle();
    final output = t.widget<SelectableText>(
      find.byWidgetPredicate(
        (w) =>
            w is SelectableText &&
            w.data?.startsWith('Modeled election for VLAN 10, not live BPDU') ==
                true,
      ),
    );
    expect(output.data, contains('SW1 f0/2: alternate'));
    expect(plan.links, hasLength(3));
  });
}
