import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/widgets/update_notice.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/local_bug_recap.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/screens/settings_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _settingsApp(SettingsService settings) => MultiProvider(
  providers: [
    ChangeNotifierProvider<SettingsService>.value(value: settings),
    ChangeNotifierProvider<MemoryService>(create: (_) => MemoryService()),
  ],
  child: const MaterialApp(home: SettingsScreen()),
);

class _ManualRecapPicker implements FileDialogs {
  String? bytes;
  String? name;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required List<int> bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    expect(mimeType, 'application/json');
    name = fileName;
    this.bytes = utf8.decode(bytes);
    return Uri.parse('file:///local-recap.json');
  }

  @override
  dynamic noSuchMethod(Invocation call) => super.noSuchMethod(call);
}

void main() {
  testWidgets(
    'Privacy settings saves only the previewed allowlisted recap, on explicit Save',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = SettingsService();
      addTearDown(settings.dispose);
      final picker = _ManualRecapPicker();
      final prior = FileDialogs.instance;
      FileDialogs.instance = picker;
      addTearDown(() => FileDialogs.instance = prior);
      await tester.pumpWidget(_settingsApp(settings));
      await tester.pumpAndSettle();
      Future<void> click(String text) async {
        final f = find.text(text).last;
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await click('Privacy and automation');
      await click('Save a local bug recap');
      expect(picker.bytes, isNull);
      await tester.tap(find.byType(DropdownButton<BugRecapFeature>));
      await tester.pumpAndSettle();
      await click('File comparison');
      await tester.tap(find.byType(DropdownButton<BugRecapOutcome>));
      await tester.pumpAndSettle();
      await click('Unexpected result');
      await click('Include a fictional example');
      expect(picker.bytes, isNull);
      final preview = tester
          .widget<SelectableText>(find.byType(SelectableText).last)
          .data;
      await click('Save recap JSON');
      expect(picker.name, 'netbuilder-bug-recap.json');
      expect(picker.bytes, preview);
      expect(jsonDecode(picker.bytes!), {
        'schema': 1,
        'feature': 'fileComparison',
        'outcome': 'unexpectedResult',
        'syntheticExample': {
          'fixture': 'example-two-switches',
          'action': 'compare-saved-copy',
        },
      });
      expect(find.text('Recap saved. Nothing was sent.'), findsOneWidget);
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await LayoutPreferenceService.rememberStyle('');
  });

  testWidgets(
    'one settings page groups provider, build, and privacy controls',
    (tester) async {
      final settings = SettingsService();
      await tester.pumpWidget(_settingsApp(settings));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      // The landing lists the groups; each group is its own short page.
      expect(find.text('AI provider and API key'), findsOneWidget);
      expect(find.text('Where builds go'), findsOneWidget);
      expect(find.text('Privacy and automation'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      await tester.tap(find.text('AI provider and API key'));
      await tester.pumpAndSettle();
      expect(find.text('AI PROVIDER AND API KEY'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Save + test provider'),
        findsOneWidget,
      );

      await tester.tap(find.text('All settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Appearance'));
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow settings filters English and Arabic keywords locally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = SettingsService();
    addTearDown(settings.dispose);
    await tester.pumpWidget(_settingsApp(settings));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('settings-search'));
    await tester.enterText(search, '  GNS3  ');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-targets')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-section-automation')),
      findsNothing,
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Packet Tracer compatibility'), findsOneWidget);
    await tester.tap(find.text('All settings'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, '  GNS3  ');

    await tester.enterText(search, 'خُصوصية');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-section-automation')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-section-targets')),
      findsNothing,
    );
    await tester.enterText(search, 'not an available setting');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-no-results')), findsOneWidget);
    await tester.tap(find.byTooltip('Clear settings search'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('settings-no-results')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'offline updates show policy without mounting the network updater',
    (tester) async {
      final settings = SettingsService();
      addTearDown(settings.dispose);
      await tester.runAsync(() async {
        await settings.load();
        await settings.setPrivacyMode(PrivacyMode.offlineOnly);
      });
      await tester.pumpWidget(_settingsApp(settings));
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('settings-search'));
      await tester.enterText(search, 'updates');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-section-updates')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Online update checks are disabled'),
        findsOneWidget,
      );
      expect(find.byType(UpdateNotice), findsNothing);
      expect(settings.privacyMode, PrivacyMode.offlineOnly);

      await tester.tap(find.text('Review privacy settings'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Offline'))
            .selected,
        isTrue,
      );
      expect(settings.privacyMode, PrivacyMode.offlineOnly);
    },
  );

  testWidgets('the saved drawing style is shown and can be cleared', (
    tester,
  ) async {
    await LayoutPreferenceService.rememberStyle('campus');
    final settings = SettingsService();
    await tester.pumpWidget(_settingsApp(settings));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Drawing style'));
    await tester.pumpAndSettle();

    final row = find.text('Saved drawing style');
    expect(row, findsOneWidget);
    await tester.ensureVisible(row);
    expect(find.text('Campus tiers'), findsOneWidget);
    expect(
      find.textContaining('New networks use Campus tiers'),
      findsOneWidget,
    );

    final clear = find.widgetWithText(TextButton, 'Clear saved style');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(LayoutPreferenceService.preferredStyle, isEmpty);
    expect(find.textContaining('No saved style'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the settings page survives 1.6x text scaling', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final settings = SettingsService();
    await tester.pumpWidget(_settingsApp(settings));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the shell has one settings button and no settings drawer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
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
        child: const NetBuilderApp(),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.drawer, isNull);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });
}
