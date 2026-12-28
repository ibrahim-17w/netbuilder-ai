import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';

/// The composer must never be covered, and Enter must send.
///
/// This pins the reported bug: the floating PAUSE/STOP column sat on top of
/// the chat composer's Send button. The run controls now live in the chat
/// header, and the Chat tab shows no floating buttons at all.

class _FakeSettings extends SettingsService {
  @override
  Future<String?> getApiKey() async => '';
}

class _OfflineMemory extends MemoryService {
  @override
  bool get ready => false;
}

Widget _chatHarness() => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>.value(value: _FakeSettings()),
    ChangeNotifierProvider<MemoryService>.value(value: _OfflineMemory()),
  ],
  child: const MaterialApp(home: Scaffold(body: ChatScreen())),
);

/// The whole app at a phone width: the drawer only exists in the real shell,
/// and the drawer is where the run controls live now.
Widget _narrowApp() => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>.value(value: _FakeSettings()),
    ChangeNotifierProvider<MemoryService>.value(value: _OfflineMemory()),
  ],
  child: const NetBuilderApp(),
);

Finder _composer() => find.byType(TextField).last;

void main() {
  testWidgets(
    'phone expands the real Arabic draft, preserves selection and returns without sending',
    (tester) async {
      SettingsService.mobileOverrideForTests = true;
      addTearDown(() => SettingsService.mobileOverrideForTests = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 704);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(_chatHarness());
      await tester.pumpAndSettle();
      final controller = tester.widget<TextField>(_composer()).controller!;
      await tester.enterText(_composer(), 'شبكة تجريبية');
      controller.selection = const TextSelection(
        baseOffset: 1,
        extentOffset: 4,
      );
      await tester.tap(find.byTooltip('Expand draft'));
      await tester.pumpAndSettle();
      final expanded = find.byKey(const ValueKey('expanded-prompt-input'));
      final full = tester.widget<TextField>(expanded);
      expect(full.controller, same(controller));
      expect(
        controller.selection,
        const TextSelection(baseOffset: 1, extentOffset: 4),
      );
      expect(Directionality.of(tester.element(expanded)), TextDirection.rtl);
      await tester.enterText(expanded, 'شبكة\nDraft 2');
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(controller.text, 'شبكة\nDraft 2');
      expect(controller.selection.extentOffset, 2);
      expect(tester.widget<TextField>(_composer()).focusNode!.hasFocus, isTrue);
      await tester.tap(find.byTooltip('Expand draft'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(controller.text, 'شبكة\nDraft 2');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the chat is the only screen: no tabs, no floating controls', (
    tester,
  ) async {
    await tester.pumpWidget(const NetBuilderApp());
    await tester.pumpAndSettle();

    // The reported bug class - a floating control covering the composer -
    // cannot recur, because the shell no longer renders floats or tabs.
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byIcon(Icons.send), findsOneWidget);

    // The run controls no longer sit over the composer at all - they are in
    // Settings - so there is nothing left to cover Send. The chat sheet keeps
    // only the capture actions.
    await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
    await tester.pumpAndSettle();
    expect(find.text('Build a .pkt from the current plan'), findsOneWidget);
    expect(find.byIcon(Icons.pause_circle_outline), findsNothing);
  });

  testWidgets('Enter sends the message and clears the composer', (
    tester,
  ) async {
    await tester.pumpWidget(_chatHarness());
    await tester.pumpAndSettle();

    await tester.enterText(_composer(), 'hello world');
    await tester.pump();
    expect(
      tester.widget<TextField>(_composer()).controller!.text,
      'hello world',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(
      tester.widget<TextField>(_composer()).controller!.text,
      isEmpty,
      reason: 'Enter must send the message and clear the composer',
    );
    expect(
      find.text('hello world'),
      findsOneWidget,
      reason: 'the sent text must appear as a message bubble',
    );
  });

  testWidgets('Shift+Enter does not send', (tester) async {
    await tester.pumpWidget(_chatHarness());
    await tester.pumpAndSettle();

    await tester.enterText(_composer(), 'first line');
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();

    expect(
      tester.widget<TextField>(_composer()).controller!.text,
      isNotEmpty,
      reason: 'Shift+Enter must add a line, not send',
    );
  });

  testWidgets('composer + run controls hold at a narrow phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_narrowApp());
    await tester.pumpAndSettle();

    expect(
      tester.takeException(),
      isNull,
      reason: 'nothing may overflow at 360x640',
    );
    expect(find.byIcon(Icons.send), findsOneWidget);

    // The tools sheet must survive the narrowest phone.
    await tester.tap(find.byTooltip('Tools: run, capture, and integrations'));
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: 'the tools sheet must not overflow at 360x640',
    );
    expect(find.text('Build a .pkt from the current plan'), findsOneWidget);

    // Settings is a separate scrollable page and is covered on a 320px phone
    // by the focused settings-layout test.
  });

  testWidgets('composer holds at a wide desktop width', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_chatHarness());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.send), findsOneWidget);
  });

  testWidgets(
    'the Android keyboard leaves the composer visible with large Arabic text',
    (tester) async {
      tester.view
        ..physicalSize = const Size(320, 600)
        ..devicePixelRatio = 1
        ..viewInsets = const FakeViewPadding(bottom: 345);
      addTearDown(tester.view.reset);
      SettingsService.mobileOverrideForTests = true;
      addTearDown(() => SettingsService.mobileOverrideForTests = null);
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_chatHarness());
      await tester.pumpAndSettle();
      await tester.enterText(_composer(), 'أريد بناء شبكة محلية');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getBottomRight(_composer()).dy, lessThanOrEqualTo(255));
      expect(find.byTooltip('Send').hitTestable(), findsOneWidget);
      final box = tester.getRect(_composer());
      final send = tester.getRect(find.byTooltip('Send'));
      expect(box.width, greaterThanOrEqualTo(285));
      expect(send.top, greaterThanOrEqualTo(box.bottom));
      final draft = tester.widget<TextField>(_composer()).controller!.text;
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_composer()).controller!.text, draft);
      expect(
        find.byKey(const ValueKey('phone-composer-actions')),
        findsOneWidget,
      );
    },
  );
}
