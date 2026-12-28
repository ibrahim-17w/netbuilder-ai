import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Approve the export the actual chat opened, not a synthetic success.
Future<void> reviewAndApprovePkt(
  WidgetTester tester,
  Directory documentPath,
) async {
  final approve = find.byKey(const ValueKey('approve-pkt-build'));
  for (var i = 0; i < 100 && approve.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
  }

  expect(find.text('Review .pkt build'), findsOneWidget);
  expect(find.textContaining('Packet Tracer file: built'), findsNothing);
  expect(
    documentPath
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.pkt')),
    isEmpty,
    reason: 'no Packet Tracer file is written before review approval',
  );
  await centerAndTap(tester, approve);
}

/// Text can be built but sit outside the viewport or behind a pinned header.
Future<void> centerAndTap(WidgetTester tester, Finder control) async {
  expect(control, findsOneWidget);
  await Scrollable.ensureVisible(tester.element(control), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(control.hitTestable(), findsOneWidget);
  await tester.tap(control.hitTestable());
}
