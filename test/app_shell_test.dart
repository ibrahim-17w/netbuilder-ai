import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/services/last_workspace.dart';
import 'package:net_builder/services/packet_tracer_locator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/screens/home_screen.dart';
import 'package:net_builder/screens/settings_screen.dart';
import 'package:net_builder/widgets/action_hub.dart';

/// The hub's own search field. Addressed by its label because the chat
/// composer sits behind the dialog and is also a TextField.
Finder _hubSearch() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Find a feature',
);

/// A busy turn can carry an animation that never settles, so tests that start
/// work pump a fixed number of frames instead of waiting for stillness.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// main() installs the providers and a widget test does not call it, so the
/// shell is mounted the same way it is in the app.
Widget _app() => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>(create: (_) => SettingsService()),
    ChangeNotifierProvider<MemoryService>(create: (_) => MemoryService()),
  ],
  child: const NetBuilderApp(),
);

Future<void> _desktop(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    // Populate the process-cached OS probe outside the widget fake clock.
    await PacketTracerLocator.instance.isInstalled();
  });
  testWidgets('startup restores Saved Networks without opening Chat first', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LastWorkspace.preferenceKey: 'history',
    });
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsService>(
            create: (_) => SettingsService(),
          ),
          ChangeNotifierProvider<MemoryService>(create: (_) => MemoryService()),
        ],
        child: const NetBuilderApp(restoreLastWorkspace: true),
      ),
    );
    expect(find.byType(ChatScreen), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(ChatScreen), findsNothing);
  });

  testWidgets('the desktop rail offers every workspace without a build form', (
    tester,
  ) async {
    await _desktop(tester);

    // The five primary places. Live audit and the file screens are doors
    // inside Network/Library now (and in the action search), not rival
    // destinations in the rail.
    for (final label in const [
      'Chat',
      'Plan workspace',
      'Saved networks',
      'Practice labs',
      'Memory and learning',
    ]) {
      expect(
        find.text(label),
        findsWidgets,
        reason: '"$label" must be reachable by name',
      );
    }
    expect(
      find.byTooltip('Settings'),
      findsOneWidget,
      reason: 'settings have one app-bar entry',
    );
    expect(
      find.text('New build'),
      findsNothing,
      reason: 'new network design starts in chat',
    );
    // The brand lives once, on the rail.
    expect(find.text('NetBuilder'), findsOneWidget);
    expect(find.text('Search actions'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the laptop and phone can open a plan workspace without an existing plan',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Plan workspace'));
      await tester.pumpAndSettle();
      expect(find.text('Start a network plan'), findsOneWidget);
      expect(find.text('Blank canvas'), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(350, 700);
      await tester.pumpAndSettle();
      final nav = tester.widget<NavigationBar>(
        find.byKey(const ValueKey('phone-navigation')),
      );
      expect(nav.destinations.length, 5);
      expect(
        nav.labelBehavior,
        NavigationDestinationLabelBehavior.onlyShowSelected,
      );
      expect(find.text('Start a network plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('opening the feature hub does not summon the phone keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(350, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await _settle(tester);
    await tester.tap(find.byTooltip('Search actions (Ctrl+K)'));
    await _settle(tester);
    final search = tester.widget<TextField>(_hubSearch());
    expect(search.focusNode?.hasFocus, isFalse);
    expect(find.text('Quick start'), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-quick-plan.new')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chat, saved networks, and settings open from one shell', (
    tester,
  ) async {
    await _desktop(tester);

    await tester.tap(find.text('Saved networks'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.text('Plan in chat'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(Scaffold).first, findsOneWidget);
  });

  testWidgets('the hub opens from the app bar', (tester) async {
    await _desktop(tester);

    await tester.tap(find.byTooltip('Search actions (Ctrl+K)'));
    await tester.pumpAndSettle();

    expect(find.byType(ActionHubPanel), findsOneWidget);
    expect(find.text('Find a feature'), findsOneWidget);
    expect(find.text('PLAN A NETWORK'), findsOneWidget);
    expect(find.text('Plan a network in chat'), findsOneWidget);

    // The network operations that had no interface at all before are in here
    // too - reached by the hub's own search, which is how it is meant to be
    // used on a laptop-sized window.
    await tester.enterText(_hubSearch(), 'toolkit');
    await tester.pumpAndSettle();
    expect(find.text('Open the network toolkit'), findsOneWidget);

    await tester.enterText(_hubSearch(), 'port');
    await tester.pumpAndSettle();
    expect(
      find.text('Live diagnostics: DNS, ports, HTTP, ping'),
      findsOneWidget,
    );
  });

  testWidgets('Ctrl+K opens the hub from anywhere', (tester) async {
    await _desktop(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.byType(ActionHubPanel), findsOneWidget);
    expect(find.text('Find a feature'), findsOneWidget);
  });

  testWidgets('the toolkit opens from the app bar, on the calculator', (
    tester,
  ) async {
    await _desktop(tester);

    // The rail carries the same control, so the app bar's is the first.
    await tester.tap(find.byTooltip('Network toolkit').first);
    await tester.pumpAndSettle();

    expect(find.text('Subnet calculator'), findsWidgets);
    expect(find.text('Subnet mask'), findsOneWidget);
    expect(find.text('255.255.255.0'), findsOneWidget);
  });

  testWidgets('the chat offers openers, and one fills the composer', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // The welcome screen asks the question an assistant is for, and offers
    // the openers as pills - not a pile of cards.
    expect(find.text("What are we building today?"), findsOneWidget);
    expect(find.text('Troubleshoot connectivity'), findsOneWidget);
    expect(find.text('Create a network'), findsOneWidget);

    // The openers are the last thing in a scrollable welcome screen, so a
    // short window needs a scroll to reach them - as a person would.
    await tester.ensureVisible(find.text('Create a network'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a network'));
    await tester.pumpAndSettle();

    final composer = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Message',
      ),
    );
    // Tapping a card fills the composer instead of sending: the user keeps
    // their own first message and can edit the wording.
    expect(composer.controller!.text, isNotEmpty);
    expect(composer.controller!.text.toLowerCase(), contains('network'));
  });

  testWidgets('the chat names the conversation and can start another one', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // The bar says which conversation this is and nothing else: a model
    // status tag, a message count and a project chip all used to sit here,
    // and the chat read like a dashboard rather than a conversation.
    expect(find.byTooltip('New chat'), findsOneWidget);
    expect(
      find.byTooltip('Clear this conversation'),
      findsNothing,
      reason: 'clear is destructive and moved into the tools sheet',
    );
    expect(find.textContaining('message(s)'), findsNothing);

    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();

    // A fresh conversation is a fresh transcript, shown as "New
    // conversation" until the first message names it - a raw storage id
    // ("chat 0:1228") is never a name a person reads. The welcome screen
    // comes back.
    expect(find.text('New conversation'), findsWidgets);
    expect(find.text("What are we building today?"), findsOneWidget);
  });

  testWidgets('a sent message gets its own name, time and actions', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final composer = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Message',
    );
    await tester.enterText(composer, '2 routers and 4 switches');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    // The send path may wait on real platform/storage futures; advancing
    // only the widget clock does not give those callbacks time to settle.
    for (
      var i = 0;
      i < 30 && find.byTooltip('Copy message').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 18)),
      );
    }

    // The message is presented as a turn in a conversation: who said it, the
    // text, and the things you can do with it afterwards.
    expect(find.text('You'), findsWidgets);
    expect(find.byTooltip('Copy message'), findsWidgets);
    expect(find.text('Edit'), findsWidgets);
  });
}
