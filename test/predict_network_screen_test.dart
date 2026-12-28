import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/predict_network_screen.dart';

void main() {
  testWidgets(
    'DHCP practice makes learner predict exhaustion before revealing',
    (t) async {
      await t.binding.setSurfaceSize(const Size(1000, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        const MaterialApp(home: PredictNetworkScreen(arabic: false)),
      );
      await t.tap(find.text('Branch DHCP'));
      await t.pumpAndSettle();
      expect(
        find.text('Can both new clients obtain an IPv4 lease?'),
        findsOneWidget,
      );
      await t.tap(find.text('Yes'));
      await t.pump();
      await t.tap(find.text('Reveal answer'));
      await t.pumpAndSettle();
      expect(find.text('Correct'), findsOneWidget);
      await t.tap(find.text('Change one condition'));
      await t.pumpAndSettle();
      expect(find.text('Answer: Yes'), findsNothing);
      await t.tap(find.text('No'));
      await t.pump();
      await t.tap(find.text('Reveal answer'));
      await t.pumpAndSettle();
      expect(find.text('Answer: No'), findsOneWidget);
      expect(find.text('Correct'), findsOneWidget);
    },
  );

  testWidgets('answer stays hidden until a prediction and resets on variant', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(home: PredictNetworkScreen(arabic: false)),
    );
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(find.text('Answer: Yes'), findsNothing);
    await t.tap(find.text('Yes'));
    await t.pump();
    await t.tap(find.text('Reveal answer'));
    await t.pumpAndSettle();
    expect(find.text('Correct'), findsOneWidget);
    await t.tap(find.text('Change one condition'));
    await t.pumpAndSettle();
    expect(find.text('Answer: Yes'), findsNothing);
    await t.tap(find.text('No'));
    await t.pump();
    await t.tap(find.text('Reveal answer'));
    await t.pumpAndSettle();
    expect(find.text('Answer: No'), findsOneWidget);
    expect(find.text('Correct'), findsOneWidget);
  });
  testWidgets('Arabic at narrow width and large text keeps actions usable', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.8)),
          child: child!,
        ),
        home: const PredictNetworkScreen(arabic: true),
      ),
    );
    await t.tap(find.text('VLAN'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('لا'), 150);
    await t.tap(find.text('لا'));
    await t.pump();
    await t.scrollUntilVisible(find.text('اكشف الإجابة'), 150);
    await t.tap(find.text('اكشف الإجابة'));
    await t.pumpAndSettle();
    expect(find.text('صحيح'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
