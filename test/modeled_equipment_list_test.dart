import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_outline_screen.dart';
import 'package:net_builder/services/modeled_equipment_list.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';

NetworkIntent fixture() {
  final variant = PacketTracerCatalog.instance
      .device('2960')!
      .variants
      .firstWhere(
        (v) => v.ports.any((p) => !p.inferred && p.family == 'fastethernet'),
      );
  final port = variant.ports.firstWhere(
    (p) => !p.inferred && p.family == 'fastethernet',
  );
  return NetworkIntent(
    projectName: 'Gear rehearsal',
    nodes: [
      NetNode(
        name: 'AccessA',
        type: 'switch',
        model: '2960',
        variantKey: variant.key,
        siteId: 'West',
      ),
      const NetNode(name: 'HostA', type: 'pc', siteId: 'West'),
      const NetNode(name: 'HostB', type: 'pc', siteId: 'West'),
      const NetNode(name: 'HostC', type: 'pc'),
    ],
    links: [
      NetLink(a: 'AccessA', aIf: port.name, b: 'HostA', bIf: 'Ethernet0'),
    ],
  );
}

void main() {
  test(
    'inventory counts each relevant object once and flags absent model evidence',
    () {
      final plan = fixture();
      final report = EquipmentList(plan);
      expect(report.groups.map((g) => g.devices), [1, 2, 1]);
      expect(report.groups.last.site, isNull);
      expect(report.cableCounts, {null: 1});
      expect(report.portRows.first.known.length, greaterThan(0));
      expect(
        report.portRows.first.known.keys.contains(
          report.portRows.first.connected.single,
        ),
        isTrue,
      );
      expect(report.portRows[1].known, isEmpty);
      expect(report.portRows[1].incomplete, isTrue);
    },
  );

  test(
    'uplink estimate uses entered demand and capacity, preserves deficits, does not infer empty inputs',
    () {
      final result = estimateUplink(
        clients: 40,
        concurrentPercent: 50,
        perActiveMbps: 5,
        availableMbps: 80,
      );
      expect(result, (
        activeClients: 20.0,
        demandMbps: 100.0,
        marginMbps: -20.0,
      ));
      expect(
        estimateUplink(
          clients: 40,
          concurrentPercent: 0,
          perActiveMbps: 5,
          availableMbps: 80,
        )?.demandMbps,
        0,
      );
      expect(
        estimateUplink(
          clients: 40,
          concurrentPercent: 101,
          perActiveMbps: 5,
          availableMbps: 80,
        ),
        isNull,
      );
      expect(
        estimateUplink(
          clients: 40,
          concurrentPercent: 50,
          perActiveMbps: 5,
          availableMbps: null,
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'actual outline menu opens inventory and handles explicit estimator entries without plan mutations',
    (tester) async {
      final plan = fixture();
      final original = jsonEncode(plan.toJson());
      await tester.pumpWidget(
        MaterialApp(home: TopologyOutlineScreen(plan: plan)),
      );
      await tester.tap(find.byTooltip('Inventory and printing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Equipment list'));
      await tester.pumpAndSettle();
      expect(find.text('4 devices • 1 modeled cables'), findsOneWidget);
      expect(find.byKey(const Key('equipment-demand-result')), findsNothing);
      await tester.tap(find.byKey(const Key('uplink-estimator')));
      await tester.pumpAndSettle();
      for (final (i, value) in ['٤٠', '50', '5', '80'].indexed) {
        final field = find.byKey(Key('equipment-demand-$i'));
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }
      final submit = find.byKey(const Key('equipment-estimate'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Estimated demand: 100 Mbps. Capacity margin: -20 Mbps.'),
        findsOneWidget,
      );
      expect(jsonEncode(plan.toJson()), original);
      expect(tester.takeException(), isNull);
    },
  );
}
