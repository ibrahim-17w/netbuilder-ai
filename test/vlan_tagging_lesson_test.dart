import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/vlan_tagging_lesson_screen.dart';
import 'package:net_builder/services/labs/vlan_tagging_lesson.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Preferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

void main() {
  test('blocked guest never enters the fixed trunk', () {
    final trace = VlanTaggingLesson.trace(
      TeachingVlan.guest,
      TeachingTrunk.guestNotAllowed,
    );
    expect(trace.sourceVlan, 20);
    expect(trace.trunkSent, isFalse);
    expect(trace.trunkTag, isNull);
    expect(trace.receiverVlan, isNull);
    expect(trace.stop, VlanStop.notAllowed);
  });

  test('guest uses an explicit tag even if the native setting differs', () {
    for (final setting in [
      TeachingTrunk.matched,
      TeachingTrunk.mismatchedNative,
    ]) {
      final trace = VlanTaggingLesson.trace(TeachingVlan.guest, setting);
      expect(trace.trunkSent, isTrue);
      expect(trace.trunkTag, 20);
      expect(trace.receiverVlan, 20);
      expect(trace.delivered, isTrue);
    }
  });

  test('an untagged staff frame depends on the receiver native setting', () {
    for (final setting in TeachingTrunk.values) {
      final trace = VlanTaggingLesson.trace(TeachingVlan.staff, setting);
      final mismatch = setting == TeachingTrunk.mismatchedNative;
      expect(trace.trunkSent, isTrue);
      expect(trace.trunkTag, isNull);
      expect(trace.receiverVlan, mismatch ? 20 : 10);
      expect(
        trace.stop,
        mismatch ? VlanStop.classifiedToOtherVlan : VlanStop.none,
      );
    }
  });

  testWidgets('Labs opens the trace and accepts a corrected setting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final m = _Preferences();
    addTearDown(m.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: m,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Interactive break-fix labs').first);
    await tap(find.text('VLAN tagging lab').first);
    expect(find.byType(VlanTaggingLessonScreen), findsOneWidget);
    await tap(find.text('Trace the frame'));
    expect(
      find.text('Not sent: VLAN is not allowed on this trunk.'),
      findsOneWidget,
    );
    await tap(find.byKey(const Key('vlan-trunk')));
    await tap(find.text('Matched trunk').last);
    expect(
      find.text('Not sent: VLAN is not allowed on this trunk.'),
      findsNothing,
    );
    await tap(find.text('Trace the frame'));
    expect(find.text('Sent with VLAN tag 20.'), findsOneWidget);
    expect(
      find.text('Delivered to the selected host untagged on its access port.'),
      findsOneWidget,
    );
  });
  testWidgets('compact Arabic lesson stays RTL with real labels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(340, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: VlanTaggingLessonScreen(arabic: true)),
    );
    final source = find.byKey(const Key('vlan-source'));
    expect(Directionality.of(tester.element(source)), TextDirection.rtl);
    final trace = find.byType(FilledButton).first;
    await tester.ensureVisible(trace);
    await tester.tap(trace);
    await tester.pumpAndSettle();
    final outcome = find.textContaining(RegExp(r'[\u0600-\u06FF]'));
    expect(outcome, findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
