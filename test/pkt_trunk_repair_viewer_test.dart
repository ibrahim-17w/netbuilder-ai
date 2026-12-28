import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TrialDocuments extends PathProviderPlatform {
  _TrialDocuments(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  const starter = 'assets/labs/starter-trunk-repair.pkt';

  Future<void> pumpWork(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 240; i++) {
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 15));
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder control) async {
    expect(control, findsOneWidget);
    await Scrollable.ensureVisible(tester.element(control), alignment: .5);
    await tester.pumpAndSettle();
    expect(control.hitTestable(), findsOneWidget);
    await tester.tap(control);
    await pumpWork(tester);
  }

  for (final stale in [false, true]) {
    testWidgets(
      stale
          ? 'source changed since approval preview refuses to write a trial'
          : 'phone reviews, cancels or saves a single VLAN repair and retests the same pair',
      (tester) async {
        tester.view
          ..physicalSize = const Size(390, 844)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final root = Directory.systemTemp.createTempSync('nb-trunk-ui-');
        addTearDown(() => root.deleteSync(recursive: true));
        final old = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _TrialDocuments(root.path);
        addTearDown(() => PathProviderPlatform.instance = old);
        final original = File(starter).readAsBytesSync();
        final src = File('${root.path}/student.pkt')
          ..writeAsBytesSync(original);
        final output = Directory('${root.path}/NetBuilder trials');

        await tester.pumpWidget(
          MaterialApp(home: PktViewerScreen(filePath: src.path, intent: null)),
        );
        await pumpWork(tester);
        await tap(tester, find.text('Check ping'));
        for (final e in [
          ('Choose source', '192.168.20.11'),
          ('Choose destination', '192.168.20.12'),
        ]) {
          await tap(tester, find.text(e.$1));
          await tester.enterText(
            find.widgetWithText(TextField, 'Device name or IPv4 address'),
            e.$2,
          );
          await tester.pumpAndSettle();
          await tap(tester, find.widgetWithText(ListTile, e.$2));
        }
        await tap(tester, find.text('Blocked'));
        final diagnose = find.byKey(const ValueKey('diagnose-saved-trunk'));
        final review = find.byKey(const ValueKey('review-saved-trunk-copy'));
        final confirm = find.byKey(const ValueKey('confirm-saved-trunk-copy'));
        expect(review, findsNothing);
        await tap(tester, diagnose);
        expect(
          find.byKey(const ValueKey('saved-trunk-port-preview')),
          findsOneWidget,
        );
        expect(find.textContaining('Current allow-list'), findsOneWidget);
        expect(find.textContaining('Proposed allow-list'), findsOneWidget);
        expect(output.existsSync(), isFalse);
        await tap(tester, review);
        await tap(tester, find.widgetWithText(TextButton, 'Cancel'));
        expect(output.existsSync(), isFalse);
        expect(src.readAsBytesSync(), orderedEquals(original));

        await tap(tester, review);
        if (stale) {
          // A valid different original must not be confused with the reviewed
          // revision. A bad file is also fail-closed; use the genuine file from
          // the supported fixture catalog so readback itself can succeed.
          src.writeAsBytesSync(original);
          final altered = File('assets/labs/starter-ospf-area.pkt');
          expect(altered.existsSync(), isTrue);
          final replacement = altered.readAsBytesSync();
          expect(replacement, isNot(orderedEquals(original)));
          src.writeAsBytesSync(replacement);
          await tap(tester, confirm);
          expect(find.textContaining('The saved file changed'), findsOneWidget);
          expect(output.existsSync(), isFalse);
          expect(src.readAsBytesSync(), orderedEquals(replacement));
        } else {
          await tap(tester, confirm);
          final retest = find.byKey(const ValueKey('saved-trunk-retest'));
          expect(retest, findsOneWidget);
          expect(
            tester.widget<Text>(retest).data,
            contains('Blocked → Likely reachable'),
          );
          expect(
            find.textContaining('Packet Tracer ping is still unverified'),
            findsOneWidget,
          );
          expect(output.listSync().whereType<File>(), hasLength(1));
          expect(src.readAsBytesSync(), orderedEquals(original));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
