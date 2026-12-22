import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/widgets/simulator_capability_dialog.dart';

void main() {
  final plan = NetworkIntent(
    projectName: 'lab',
    routing: 'none',
    links: const [],
    addressing: const [],
    nodes: const [
      NetNode(name: 'R1', type: 'router'),
      NetNode(name: 'S1', type: 'server'),
    ],
  );
  testWidgets('GNS3 names unsupported devices and does not continue', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SimulatorCapabilityDialog(intent: plan, isGns3: true)),
    );
    expect(find.text('Offline model'), findsOneWidget);
    expect(find.text('Generated output'), findsOneWidget);
    expect(find.textContaining('S1 (server)'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
  });
  testWidgets('Packet Tracer distinguishes generated text from verification', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SimulatorCapabilityDialog(intent: plan, isGns3: false)),
    );
    expect(find.text('Requires manual verification'), findsOneWidget);
    expect(
      find.textContaining('not a verified running configuration'),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsOneWidget);
  });
}
