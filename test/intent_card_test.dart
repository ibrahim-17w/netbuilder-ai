import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';

/// The redesigned chat makes the parser's understanding visible: an
/// "Understood" card under the latest user turn, chips for what it plans,
/// and the planner's open questions as tappable chips. These tests pin
/// that contract - the card appears when a turn parses, never wears an
/// older turn's plan, and a question chip fills the composer instead of
/// sending on the user's behalf.
Widget _app() => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>(create: (_) => SettingsService()),
    ChangeNotifierProvider<MemoryService>(create: (_) => MemoryService()),
  ],
  child: const NetBuilderApp(),
);

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1500, 950);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// A busy turn can carry an animation that never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Finder _composer() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Message',
);

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(_composer(), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _settle(tester);
}

Future<void> _revealTranscriptRow(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isNotEmpty) return;
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
  } else {
    await tester.scrollUntilVisible(
      finder,
      -180,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 14,
    );
  }
  await _settle(tester);
}

void main() {
  testWidgets('the Android-style campus assignment paste opens a build plan', (
    tester,
  ) async {
    _wide(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final lab = GradedLabCatalog.campusVlanBuild;
    final brief = lab.briefEn.replaceFirst('and submit', 'an submit');
    await _send(
      tester,
      '${lab.title}\n\n$brief\n\nRequired outcomes\n\n'
      '· ${lab.outcomesEn.join(' · ')}',
    );
    expect(
      find.textContaining('There is no network plan to rearrange yet'),
      findsNothing,
    );
    expect(find.textContaining('I prepared a reference plan'), findsOneWidget);
    expect(find.text('Choose network design'), findsWidgets);
  });

  testWidgets('a parsed turn shows what was understood, as chips', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _send(tester, '2 routers and 4 switches');

    await _revealTranscriptRow(
      tester,
      find.byKey(const ValueKey('request-outcome-card')),
    );
    expect(find.text('Understood'), findsOneWidget);
    expect(find.text('2 routers'), findsOneWidget);
    expect(find.text('4 switches'), findsOneWidget);
    // The card states the concrete counts it could check, not a heuristic
    // confidence percentage (those were removed on purpose).
    expect(
      find.textContaining('extracted requirements satisfied in plan'),
      findsOneWidget,
    );
  });

  testWidgets('a sized brief shows its VLANs and its open questions', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _send(tester, '10 employees and two floors, build the network');

    await _revealTranscriptRow(
      tester,
      find.byKey(const ValueKey('request-outcome-card')),
    );
    expect(find.text('Understood'), findsOneWidget);
    expect(find.text('10 PCs'), findsOneWidget);
    expect(find.text('VLAN 10'), findsOneWidget);
    expect(find.text('VLAN 20'), findsOneWidget);
    expect(find.text('Worth confirming:'), findsOneWidget);
  });

  testWidgets('a question chip fills the composer and does not send', (
    tester,
  ) async {
    _wide(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _send(tester, '10 employees and two floors, build the network');

    const question = 'Should guests be blocked from the staff VLAN by an ACL?';
    expect(find.text(question), findsOneWidget);
    await tester.ensureVisible(find.text(question));
    await tester.tap(find.text(question));
    // Bounded pumps, not pumpAndSettle: the turn is still "Thinking..."
    // and its indeterminate progress bar never stops animating.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final composer = tester.widget<TextField>(_composer());
    expect(composer.controller!.text, question);
  });

  testWidgets('a declined turn never wears an older turn\'s plan', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _send(tester, '2 routers and 4 switches');
    await _revealTranscriptRow(
      tester,
      find.byKey(const ValueKey('request-outcome-card')),
    );
    expect(find.text('Understood'), findsOneWidget);

    // End the in-flight turn the way a user would - the send button is a
    // Stop button while busy - because the test env has no provider to
    // answer it and the composer stays locked until the turn ends.
    final stop = find.byIcon(Icons.stop);
    if (stop.evaluate().isNotEmpty) {
      await tester.tap(stop.first);
      await _settle(tester);
    }

    const declined = 'write me a python script to sort a list';
    await _send(tester, declined);
    await _revealTranscriptRow(tester, find.textContaining(declined));
    expect(find.textContaining(declined), findsOneWidget);
    // The coding request is declined and never parsed, so the card from
    // the previous turn must not appear under it.
    expect(find.text('Understood'), findsNothing);
  });
}
