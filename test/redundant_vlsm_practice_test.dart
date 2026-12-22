import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/redundant_link_lesson_screen.dart';
import 'package:net_builder/screens/vlsm_practice_screen.dart';

VlsmAnswer block(int start, int prefix, int hosts) => (
  cidr: '192.0.2.$start/$prefix',
  first: '192.0.2.${start + 1}',
  last: '192.0.2.${start + (1 << (32 - prefix)) - 2}',
  hosts: hosts,
);

void main() {
  test('alternate VLSM addresses legal; exhaustion differs from overlap', () {
    final low = [block(0, 26, 60), block(64, 27, 28), block(96, 27, 28)];
    final high = [block(192, 26, 60), block(128, 27, 28), block(160, 27, 28)];
    final split = [block(0, 26, 60), block(64, 27, 28), block(160, 27, 28)];
    expect(GuidedVlsm.freeBlocks(low), ['192.0.2.128/25']);
    expect(GuidedVlsm.freeBlocks(high), ['192.0.2.0/25']);
    expect(GuidedVlsm.check(split).every((r) => r.isEmpty), isTrue);
    expect(GuidedVlsm.freeBlocks(split), isEmpty);
    final overlapping = GuidedVlsm.check([low.first, block(32, 27, 28)]);
    expect(overlapping[0], contains(VlsmError.overlap));
    expect(overlapping[1], contains(VlsmError.overlap));
    expect(
      GuidedVlsm.check([block(4, 26, 60)]).single,
      contains(VlsmError.alignment),
    );
    expect(
      GuidedVlsm.check([block(0, 27, 60)]).single,
      contains(VlsmError.capacity),
    );
  });

  testWidgets(
    'compact STP lab models forwarding state and restores physical link',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(home: RedundantLinkLessonScreen()),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'B ↔ C'));
      await tester.pump();
      await tester.tap(find.text('Check prediction'));
      await tester.pump();
      expect(find.textContaining('Correct. B'), findsOneWidget);
      final fail = find.byKey(const ValueKey('stp-loss-ab'));
      await tester.scrollUntilVisible(fail, 100);
      await tester.drag(find.byType(ListView), const Offset(0, -100));
      await tester.pumpAndSettle();
      await tester.tap(fail);
      await tester.pump();
      await tester.scrollUntilVisible(find.text('B now reaches A via C.'), 160);
      expect(find.text('Cable absent'), findsOneWidget);
      await tester.ensureVisible(find.text('Restore cable'));
      await tester.tap(find.text('Restore cable'));
      await tester.pump();
      expect(find.text('B now reaches A via C.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Arabic compact VLSM accepts Arabic digits and checks next block',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const MaterialApp(home: VlsmPracticeScreen(arabic: true)),
      );
      final rows = [block(0, 26, 60), block(64, 27, 28), block(96, 27, 28)];
      for (var i = 0; i < rows.length; i++) {
        final b = rows[i];
        for (final field in [
          ('cidr', b.cidr),
          ('first', b.first),
          ('last', b.last),
        ]) {
          final finder = find.byKey(ValueKey('vlsm-${field.$1}-$i'));
          await tester.scrollUntilVisible(
            finder,
            110,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.enterText(finder, field.$2);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
        }
      }
      final check = find.text('تحقق من التخصيصات');
      await tester.scrollUntilVisible(
        check,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(check);
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('vlsm-next'));
      await tester.scrollUntilVisible(
        next,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(next, '١٩٢.٠.٢.١٢٨/٢٥');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final nextCheck = find.text('تحقق من الكتلة التالية');
      await tester.scrollUntilVisible(
        nextCheck,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(nextCheck);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('الكتلة التالية صحيحة:'),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('192.0.2.128/25'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
