import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/services/file_dialogs.dart';

class _CancelledFilePicker implements FileDialogs {
  String? title;

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    title = dialogTitle;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder get _draft => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Message',
);

void main() {
  testWidgets('the app opens straight into the chat: no tabs, no floats', (
    tester,
  ) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    // The redesigned chrome: the top bar names the screen you are on
    // ("Chat" here) instead of repeating the app's name. The brand itself
    // lives once, on the desktop rail (asserted by the shell test).
    expect(find.text('Chat'), findsWidgets);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    expect(find.textContaining('Enter sends'), findsOneWidget);

    // No token counter, no status tag, no message count: the chat shows the
    // conversation and the box, and the diagnostics are one tap away in the
    // tools sheet rather than permanently painted under the transcript.
    expect(find.textContaining('Context '), findsNothing);
    expect(find.textContaining('message(s)'), findsNothing);

    // The chat screen is chat plus a media picker and one tools control.
    expect(find.byTooltip('Attach'), findsOneWidget);
    expect(
      find.byTooltip('Tools: run, capture, and integrations'),
      findsOneWidget,
    );
  });

  testWidgets('the on-device .pkt builder is reachable from the chat', (
    tester,
  ) async {
    // A builder nobody can reach is not a feature. On Android the sidecar is
    // not there at all, so these two actions are the ONLY route to a .pkt -
    // they have to be findable from the tools sheet.
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
    await tester.pumpAndSettle();

    expect(find.text('Import a seed .pkt'), findsOneWidget);
    expect(find.text('Build a .pkt on this device'), findsOneWidget);
  });

  testWidgets('the token report is one tap away, not always on screen', (
    tester,
  ) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
    await tester.pumpAndSettle();
    // The sheet grew a Share tile for built files, so the report may sit
    // below the fold on a test window: scroll to it, then press it.
    await tester.ensureVisible(find.text('Context report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Context report'));
    await tester.pumpAndSettle();

    expect(find.text('Context report'), findsWidgets);
    expect(find.textContaining('tokens used'), findsOneWidget);
  });

  testWidgets('the old strip above the chat is gone', (tester) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    expect(find.text('Project context'), findsNothing);
    expect(find.text('Live context'), findsNothing);
    expect(find.text('Run:'), findsNothing);
  });

  testWidgets('the chat sheet keeps only what is used while chatting', (
    tester,
  ) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
    await tester.pumpAndSettle();

    expect(find.text('Build a .pkt from the current plan'), findsOneWidget);
    expect(find.text('Analyze a .pkt'), findsOneWidget);
    expect(find.text('Clear this conversation'), findsOneWidget);

    // The technical controls moved out, so they are not here any more.
    expect(find.text('Live context'), findsNothing);
    expect(find.text('Project context'), findsNothing);
    expect(find.text('Push the plan to GNS3'), findsNothing);
  });

  testWidgets(
    'opening a saved lab calls the picker instead of writing a prompt',
    (tester) async {
      final picker = _CancelledFilePicker();
      final original = FileDialogs.instance;
      FileDialogs.instance = picker;
      addTearDown(() => FileDialogs.instance = original);
      await tester.pumpWidget(const NetBuilderApp());
      await tester.pumpAndSettle();

      final starter = find.text('Open a .pkt project');
      await tester.ensureVisible(starter);
      await tester.tap(starter);
      await tester.pumpAndSettle();
      expect(picker.title, contains('Packet Tracer save'));
      expect(tester.widget<TextField>(_draft).controller!.text, isEmpty);
    },
  );

  testWidgets(
    'config starter keeps a typed draft until replacement is confirmed and does not send',
    (tester) async {
      await tester.pumpWidget(const NetBuilderApp());
      await tester.pumpAndSettle();
      await tester.enterText(_draft, 'my own network notes');

      final starter = find.text('Check a configuration');
      await tester.ensureVisible(starter);
      await tester.tap(starter);
      await tester.pumpAndSettle();
      expect(find.text('Replace your draft?'), findsOneWidget);
      await tester.tap(find.text('Keep draft'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_draft).controller!.text,
        'my own network notes',
      );

      await tester.tap(starter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace draft'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_draft).controller!.text,
        'Check this configuration for mistakes:\n\n',
      );
      expect(
        find.byKey(const ValueKey('chat-primary-starters')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'chat tools group daily tasks, file actions, conversation and details',
    (tester) async {
      await tester.pumpWidget(const NetBuilderApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
      await tester.pumpAndSettle();

      expect(find.text('Chat tools'), findsOneWidget);
      for (final label in [
        'Plan and troubleshoot',
        'Packet Tracer files',
        'This conversation',
        'App details',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      final templates = find.byKey(const ValueKey('open-diagnostic-templates'));
      expect(templates.hitTestable(), findsOneWidget);
      await tester.tap(templates);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('diagnostic-template-interfaceCounters')),
        findsOneWidget,
      );
    },
  );

  testWidgets('the composer is focused on open', (tester) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, isNotNull);
    expect(find.byType(TextField), findsWidgets);
  });
}
