import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Widget coverage for the device terminal's typing assist, driven through
// the preview's own device-opening callback (the same entry point a canvas
// tap uses) instead of unreliable tap geometry on the canvas.

const _plan = NetworkIntent(
  projectName: 'CLI Panel Lab',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'PC1', bIf: 'f0')],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
);

String _consoleText(WidgetTester tester) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .map((w) => w.data ?? '')
    .join('\n');

Color? _inputColor(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).style?.color;

String _inputText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

Future<void> _submitLine(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

Future<Finder> _openCli(
  WidgetTester tester, {
  Size size = const Size(1400, 1000),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    const MaterialApp(home: TopologyPreviewScreen(intent: _plan)),
  );
  await tester.pumpAndSettle();

  tester
      .widget<TopologyCanvas>(find.byType(TopologyCanvas))
      .onNodeTap!
      .call('R1');
  await tester.pumpAndSettle();

  final cliTile = find.text('CLI');
  if (cliTile.evaluate().isEmpty) {
    final deviceSheet = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(ListView),
        )
        .first;
    await tester.dragUntilVisible(cliTile, deviceSheet, const Offset(0, -190));
  }
  await tester.ensureVisible(cliTile);
  await tester.pumpAndSettle();
  await tester.tap(cliTile);
  await tester.pumpAndSettle();

  final field = find.byType(TextField);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  return field;
}

void main() {
  testWidgets(
    'phone command strip offers context help, drafts completions and restores history without running',
    (tester) async {
      SettingsService.mobileOverrideForTests = true;
      addTearDown(() => SettingsService.mobileOverrideForTests = null);
      final field = await _openCli(tester, size: const Size(360, 740));
      Future<void> tapShortcut(String tooltip) async {
        final f = find.byTooltip(tooltip);
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tester.enterText(field, 'ena');
      await tapShortcut('Command help');
      expect(find.text('Command help'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(_inputText(tester), 'ena');
      await tapShortcut('Tab: complete without running');
      expect(_inputText(tester), 'enable ');
      expect(find.text('R1>'), findsOneWidget);
      expect(_consoleText(tester), isNot(contains('R1> enable')));
      await _submitLine(tester);
      expect(find.text('R1#'), findsOneWidget);
      await tester.enterText(field, 'Gi00');
      final controller = tester.widget<TextField>(field).controller!;
      controller.selection = const TextSelection.collapsed(offset: 3);
      await tapShortcut('Insert slash');
      expect(controller.text, 'Gi0/0');
      expect(controller.selection.extentOffset, 4);
      await tapShortcut('Previous command');
      expect(controller.text, 'enable');
      await tapShortcut('Next command or draft');
      expect(controller.text, 'Gi0/0');
      expect(controller.selection.extentOffset, 4);
      // A draft may be identical to the last command. The controller emits
      // no edit in that case, but Next must still become available.
      await tester.enterText(field, 'enable');
      await tapShortcut('Previous command');
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.arrow_downward),
            )
            .onPressed,
        isNotNull,
      );
      await tapShortcut('Next command or draft');
      expect(controller.text, 'enable');
      // At an ambiguous prefix Tab must offer choices; neither opening nor
      // dismissing it changes the mode, draft or transcript.
      await tester.enterText(field, 'show ');
      final priorTranscript = _consoleText(tester);
      await tapShortcut('Tab: complete without running');
      expect(find.text('Complete command'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(controller.text, 'show ');
      expect(_consoleText(tester), priorTranscript);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('CLI guide follows prompt and drafts without executing', (
    tester,
  ) async {
    await _openCli(tester);
    final guide = find.text('CLI guide');
    await tester.ensureVisible(guide);
    await tester.tap(guide);
    await tester.pumpAndSettle();
    expect(find.text('CLI guide: R1>'), findsOneWidget);
    expect(find.text('configure terminal'), findsNothing);
    await tester.tap(find.text('enable'));
    await tester.pumpAndSettle();
    expect(_inputText(tester), 'enable');
    expect(find.text('R1>'), findsOneWidget);
    expect(_consoleText(tester), isNot(contains('R1> enable')));
    await _submitLine(tester);
    await tester.ensureVisible(guide);
    await tester.tap(guide);
    await tester.pumpAndSettle();
    expect(find.text('CLI guide: R1#'), findsOneWidget);
    expect(find.text('configure terminal'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('show ip interface brief'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('terminal colours the typed line and refuses a wrong one', (
    tester,
  ) async {
    final field = await _openCli(tester);
    expect(_consoleText(tester), contains('Cisco IOS Software'));

    // A whole command types green, and runs: the prompt follows the mode.
    await tester.enterText(field, 'enable');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFF69DB7C));
    await _submitLine(tester);
    expect(_consoleText(tester), contains('R1> enable'));
    expect(find.text('R1#'), findsOneWidget);
    expect(_inputText(tester), isEmpty);

    // An unfinished but correct-so-far line already types green (real
    // feedback after every letter), and says what comes next.
    await tester.enterText(field, 'show ip');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFF69DB7C));
    expect(
      find.text(
        'arp · dhcp · interface · nat · ospf · protocols · route · ssh',
      ),
      findsOneWidget,
    );

    // A whole command that can still be extended types green with the
    // optional continuations as its hint.
    await tester.enterText(field, 'show ip route');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFF69DB7C));
    expect(find.text('connected · ospf · static · <IPv4-address>'), findsOneWidget);

    // A wrong line types red with no hint, and the correction popup is
    // already there while typing - before Enter is ever pressed.
    await tester.enterText(field, 'show ip rouet');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFFFF6B6B));
    expect(find.text('connected · ospf · static · <IPv4-address>'), findsNothing);
    expect(
      find.textContaining("'rouet' does not follow 'show ip'"),
      findsOneWidget,
      reason: 'live popup names why the line is wrong',
    );
    expect(
      find.text('show ip route'),
      findsOneWidget,
      reason: 'live popup offers the correction while typing',
    );

    // Enter refuses it: the reason is printed, the correction is offered
    // as a tappable row, the line stays for editing, and nothing ran.
    await _submitLine(tester);
    expect(_consoleText(tester), contains('Wrong command.'));
    expect(_consoleText(tester), contains("'rouet' does not follow 'show ip'"));
    expect(_consoleText(tester), isNot(contains('Codes:')));
    expect(_inputText(tester), 'show ip rouet');
    final suggestion = find.text('show ip route');
    await tester.ensureVisible(suggestion);
    await tester.pumpAndSettle();
    expect(suggestion, findsOneWidget);

    // Tapping the correction runs it through the normal submit path.
    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    expect(_consoleText(tester), contains('Codes:'));
    expect(_inputText(tester), isEmpty);
    expect(find.text('show ip route'), findsNothing);

    // A partial line is not refused: it still goes to the session, which
    // answers incomplete.
    await tester.enterText(field, 'show ip');
    await tester.pump();
    await _submitLine(tester);
    expect(_consoleText(tester), contains('% Incomplete command.'));
    expect(_inputText(tester), isEmpty);

    // A `?` line types valid and still prints the mode's help on submit.
    await tester.enterText(field, '?');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFF69DB7C));
    await _submitLine(tester);
    expect(_consoleText(tester), contains('Exec commands:'));

    // Escape puts a refused line's choices away again; the printed
    // refusal stays in the history.
    await tester.enterText(field, 'show ip rouet');
    await tester.pump();
    await _submitLine(tester);
    expect(find.text('show ip route'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('show ip route'), findsNothing);
    expect(_consoleText(tester), contains('Wrong command.'));

    // So does going back to edit the refused line.
    await _submitLine(tester);
    expect(find.text('show ip route'), findsOneWidget);
    await tester.enterText(field, 'show ip route');
    await tester.pump();
    // Scoped to the tappable rows: the field's own text is the same words.
    expect(
      find.descendant(
        of: find.byType(InkWell),
        matching: find.text('show ip route'),
      ),
      findsNothing,
    );
    expect(_inputColor(tester), const Color(0xFF69DB7C));

    // cls still clears the console outright.
    await tester.enterText(field, 'cls');
    await tester.pump();
    expect(_inputColor(tester), const Color(0xFF69DB7C));
    await _submitLine(tester);
    expect(_consoleText(tester), isNot(contains('Wrong command.')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shutdown typed in the CLI turns the link light off', (
    tester,
  ) async {
    final field = await _openCli(tester);
    Future<void> run(String line) async {
      await tester.enterText(field, line);
      await tester.pump();
      await _submitLine(tester);
    }

    expect(
      tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).downIfaces,
      isEmpty,
    );
    await run('enable');
    await run('configure terminal');
    await run('interface Gi0/0');
    await run('shutdown');

    final down = tester
        .widget<TopologyCanvas>(find.byType(TopologyCanvas))
        .downIfaces;
    expect(down, contains(('R1', 'Gi0/0')));
    expect(_consoleText(tester), contains('R1(config-if)# shutdown'));
  });

  testWidgets('phone keyboard stays below the CLI prompt and typed line', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: TopologyPreviewScreen(intent: _plan)),
    );
    await tester.pumpAndSettle();
    tester
        .widget<TopologyCanvas>(find.byType(TopologyCanvas))
        .onNodeTap!
        .call('R1');
    await tester.pumpAndSettle();

    final cliTile = find.text('CLI');
    await tester.ensureVisible(cliTile);
    await tester.pumpAndSettle();
    await tester.tap(cliTile);
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'show ip int');
    await tester.pump();

    // The phone keyboard opens (320 logical px) and shrinks the sheet.
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    final fieldRect = tester.getRect(field);
    expect(
      fieldRect.bottom,
      lessThanOrEqualTo(844 - 320 + 0.5),
      reason: 'the prompt field must sit above the keyboard',
    );
    expect(field, findsOneWidget);
    expect(_inputText(tester), 'show ip int');
    // What is typed is still readable on screen, not hidden below it.
    expect(fieldRect.top, greaterThanOrEqualTo(0));
    expect(fieldRect.height, greaterThan(0));
  });
}
