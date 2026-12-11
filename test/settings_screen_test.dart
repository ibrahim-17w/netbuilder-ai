import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:net_builder/services/memory_service.dart';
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

void main() {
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
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(find.text('APPEARANCE'), findsOneWidget);
      expect(tester.takeException(), isNull);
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
