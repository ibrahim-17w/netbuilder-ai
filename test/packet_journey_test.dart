import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/packet_journey_screen.dart';
import 'package:net_builder/services/labs/packet_journey.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Preferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

void main() {
  final a = PacketJourney.hosts[0],
      b = PacketJourney.hosts[1],
      c = PacketJourney.hosts[2];
  test(
    'first ping distinguishes ARP broadcast from ICMP unicast and teaches the correct tables',
    () {
      final lesson = PacketJourney();
      final run = lesson.ping(a, b);
      expect(run.before.arp, isEmpty);
      expect(run.before.mac, isEmpty);
      expect(run.steps.map((s) => s.frame), JourneyFrame.values);
      expect(run.steps[0].deliveredTo, [b, c]);
      expect(run.steps[0].state.mac, [(mac: a.mac, port: a.port)]);
      expect(run.steps[0].state.arp, [(host: b.name, ip: a.ip, mac: a.mac)]);
      expect(run.steps[1].deliveredTo, [a]);
      expect(run.steps[2].deliveredTo, [b]);
      expect(run.steps[3].deliveredTo, [a]);
      expect(run.after.mac, [
        (mac: a.mac, port: a.port),
        (mac: b.mac, port: b.port),
      ]);
      expect(run.after.arp, [
        (host: a.name, ip: b.ip, mac: b.mac),
        (host: b.name, ip: a.ip, mac: a.mac),
      ]);
    },
  );
  test(
    'warm ping skips ARP, new target needs ARP, and reset restores cold state',
    () {
      final lesson = PacketJourney();
      final first = lesson.ping(a, b);
      final second = lesson.ping(a, b);
      expect(second.before.arp, first.after.arp);
      expect(second.steps.map((s) => s.frame), [
        JourneyFrame.echoRequest,
        JourneyFrame.echoReply,
      ]);
      expect(lesson.ping(a, c).steps.first.frame, JourneyFrame.arpRequest);
      expect(
        first.after.mac,
        hasLength(2),
        reason: 'earlier snapshots are immutable',
      );
      lesson.reset();
      expect(lesson.state.mac, isEmpty);
      expect(lesson.ping(a, b).steps.first.frame, JourneyFrame.arpRequest);
      expect(() => lesson.ping(a, a), throwsArgumentError);
    },
  );
  testWidgets('prediction checks the real cold and warm recipients', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: PacketJourneyScreen()));
    Future<void> tap(String label) async {
      final target = label.startsWith("PC-")
          ? find.widgetWithText(OutlinedButton, label)
          : find.text(label).first;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Simulate ping');
    await tester.tap(find.byKey(const ValueKey('journey-predict')));
    await tester.pumpAndSettle();
    expect(find.text('1/4  ARP request'), findsNothing);
    await tap('PC-B');
    expect(find.text('1/4  ARP request'), findsOneWidget);
    expect(find.textContaining('Not quite.'), findsOneWidget);
    expect(find.textContaining('PC-B, PC-C'), findsOneWidget);
    await tap('Previous');
    await tap('PC-B + PC-C');
    expect(find.text('Correct prediction'), findsOneWidget);
    await tap('Simulate ping');
    expect(find.text('Correct prediction'), findsNothing);
    await tap('PC-B');
    expect(find.text('1/2  ICMP echo request'), findsOneWidget);
    expect(find.text('Correct prediction'), findsOneWidget);
    await tap('Reset tables');
    expect(find.text('Correct prediction'), findsNothing);
  });

  testWidgets('Practice opens lab, shows each frame and clears learned state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final m = _Preferences();
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: m,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      final f = find.text(text).first;
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap('Interactive break-fix labs');
    await tap('Packet Journey');
    expect(find.byType(PacketJourneyScreen), findsOneWidget);
    await tap('Simulate ping');
    expect(find.text('No ARP entries'), findsOneWidget);
    await tap('Next frame');
    expect(find.text('1/4  ARP request'), findsOneWidget);
    final liveStep = find.byKey(const ValueKey('packet-journey-live-step'));
    await tester.ensureVisible(liveStep);
    await tester.pumpAndSettle();
    final readout = tester.getSemantics(liveStep).getSemanticsData();
    expect(
      readout.label,
      contains(
        'Step 1 of 4: ARP request. From PC-A, through SW1, to PC-B, PC-C.',
      ),
    );
    expect(readout.flagsCollection.isHeader, isTrue);
    expect(readout.flagsCollection.isLiveRegion, isTrue);
    expect(find.textContaining('PC-B, PC-C'), findsOneWidget);
    await tap('Show result');
    expect(find.text('4/4  ICMP echo reply'), findsOneWidget);
    await tester.ensureVisible(liveStep);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(liveStep).getSemanticsData().label,
      contains('Step 4 of 4: ICMP echo reply'),
    );
    expect(find.text('After ping'), findsOneWidget);
    await tap('Simulate ping');
    expect(find.textContaining('Warm cache:'), findsOneWidget);
    await tap('Reset tables');
    expect(find.text('No MAC entries'), findsOneWidget);
  });
}
