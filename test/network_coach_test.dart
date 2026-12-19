import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/action_ar.dart';
import 'package:net_builder/services/arabic_networking_bridge.dart';
import 'package:net_builder/services/arabizi_bridge.dart';
import 'package:net_builder/services/capability_registry.dart';
import 'package:net_builder/services/packet_simulation_service.dart';
import 'package:net_builder/services/plan_version_diff.dart';
import 'package:net_builder/widgets/network_coach.dart';
import 'package:net_builder/widgets/runtime_ping.dart';

void main() {
  const plan = NetworkIntent(
    projectName: 'Lab',
    nodes: [NetNode(name: 'SW1', type: 'switch')],
    vlans: [10, 20],
    routing: 'ospf',
    interfaces: [
      InterfaceConfig(
        device: 'SW1',
        iface: 'Fa0/1',
        mode: 'access',
        accessVlan: 10,
      ),
      InterfaceConfig(device: 'SW1', iface: 'Fa0/2', mode: 'trunk'),
    ],
  );
  NetworkIntent turn(String text) => NetworkIntent.followUp(
    previous: plan,
    previousBrief: 'lab',
    brief: text,
    parsed: const NetworkIntent(projectName: 'other'),
  ).plan;
  test(
    'targeted port edits preserve inventory and refuse trunks or unknown VLANs',
    () {
      for (final text in [
        'Actually, move SW1 Fa0/1 to VLAN 20, keep everything else unchanged',
        'انقل SW1 Fa0/1 إلى VLAN 20',
      ]) {
        final next = turn(text);
        expect(next.interfaces.first.accessVlan, 20);
        expect(next.interfaces.last, plan.interfaces.last);
        expect(next.routing, 'ospf');
        expect(
          PlanVersionDiff.compare(plan, next).deviceChanges.single,
          contains('10 -> 20'),
        );
      }
      for (final text in [
        'move SW1 Fa0/1 to VLAN 70',
        'move SW1 Fa0/2 to VLAN 10',
      ]) {
        final next = turn(text);
        expect(next.questions, isNotEmpty);
        expect(next.interfaces, plan.interfaces);
      }
    },
  );
  test('Arabic actions and Iraqi fault phrases', () {
    for (final action in CapabilityRegistry.all) {
      expect(arabicActionDetails[action.id], isNotEmpty, reason: action.id);
      expect(arabicActions[action.id], isNotEmpty, reason: action.id);
    }
    expect(
      CapabilityRegistry.search('اصلاح اعدادات').map((a) => a.id),
      contains('analyze.drift'),
    );
    expect(ArabiziBridge.hasArabizi('mako ping'), isTrue);
    expect(
      ArabicNetworkingBridge.bridge(ArabiziBridge.toArabic('mako ping')),
      contains('cannot ping'),
    );
    expect(ArabicNetworkingBridge.isArabicFaultReport('ماكو اتصال'), isTrue);
  });
  test('only the final complete matching ping can pass', () {
    const ip = '192.168.20.12';
    final transcript =
        'ping $ip\n${'Reply from $ip: bytes=32 time<1ms TTL=127\n' * 4}Ping statistics for $ip:\n Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),';
    expect(verifiedPingTarget(transcript, {ip}), ip);
    expect(verifiedPingTarget(transcript, {'192.168.1.2'}), isNull);
    expect(
      verifiedPingTarget('$transcript\nping $ip\nRequest timed out.', {ip}),
      isNull,
    );
    expect(
      verifiedPingTarget(transcript.replaceFirst('TTL', 'bad'), {ip}),
      isNull,
    );
  });
  testWidgets('diagnosis clears old results on input change', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: DiagnosePage(plan)));
    await tester.enterText(
      find.byType(TextField),
      'hostname SW1\nvlan 10\nvlan 20\ninterface Fa0/1\n switchport access vlan 20',
    );
    await tester.pump();
    await tester.tap(find.text('Compare with plan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('uses access VLAN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'hostname SW1');
    await tester.pump();
    expect(find.textContaining('uses access VLAN'), findsNothing);
  });
  testWidgets('packet walkthrough advances and returns', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => explainPacket(context, const [
              PduEvent(
                kind: PduKind.arpRequest,
                atDevice: 'PC1',
                detail: 'ARP',
              ),
              PduEvent(
                kind: PduKind.routedHop,
                atDevice: 'R1',
                detail: 'routing',
              ),
            ], 0),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('longest matching'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.textContaining('broadcasts'), findsOneWidget);
  });
}
