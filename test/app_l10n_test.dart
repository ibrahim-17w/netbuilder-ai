import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/app/destinations.dart';
import 'package:net_builder/l10n/app_localizations.dart';
import 'package:net_builder/services/settings_service.dart';

void main() {
  test('destination titles exist in English and Arabic', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    for (final d in AppDestination.values) {
      expect(d.titleFor(en), isNotEmpty, reason: '${d.name} en title');
      expect(d.titleFor(ar), isNotEmpty, reason: '${d.name} ar title');
      expect(d.shortTitleFor(en), isNotEmpty, reason: '${d.name} en short');
      expect(d.shortTitleFor(ar), isNotEmpty, reason: '${d.name} ar short');
      expect(d.title, d.titleFor(en), reason: '${d.name} EN fallback');
    }
    for (final d in AppDestination.values) {
      expect(d.descriptionFor(en), isNotEmpty, reason: '${d.name} en desc');
      expect(d.descriptionFor(ar), isNotEmpty, reason: '${d.name} ar desc');
      expect(
        d.descriptionFor(ar),
        isNot(d.descriptionFor(en)),
        reason: '${d.name} ar desc is translated',
      );
      expect(d.description, d.descriptionFor(en), reason: '${d.name} desc');
    }
    expect(en.destChatTitle, 'Chat');
    expect(ar.destChatTitle, 'المحادثة');
    expect(AppDestination.chat.descriptionFor(ar), contains('المساعد'));
    expect(ar.destSettingsTitle, 'الإعدادات');
    expect(ar.memoryTabPhrasings, 'العبارات');
    expect(en.settingsLanguage, 'Language');
    expect(ar.settingsLanguage, 'اللغة');
  });

  test('localeCode clamps to system/en/ar like themeMode', () async {
    final s = SettingsService();
    expect(s.localeCode, 'system');
    await s.setLocaleCode('ar');
    expect(s.localeCode, 'ar');
    await s.setLocaleCode('en');
    expect(s.localeCode, 'en');
    await s.setLocaleCode('klingon');
    expect(s.localeCode, 'system');
  });

  test('settings panel and AiPill keys exist in English and Arabic', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    final simple = <String, (String, String)>{
      'settingsPanelModelSubtitle': (
        en.settingsPanelModelSubtitle,
        ar.settingsPanelModelSubtitle,
      ),
      'settingsPanelTargetsSubtitle': (
        en.settingsPanelTargetsSubtitle,
        ar.settingsPanelTargetsSubtitle,
      ),
      'settingsPanelDrawingSubtitle': (
        en.settingsPanelDrawingSubtitle,
        ar.settingsPanelDrawingSubtitle,
      ),
      'settingsPanelAutomationSubtitle': (
        en.settingsPanelAutomationSubtitle,
        ar.settingsPanelAutomationSubtitle,
      ),
      'settingsPanelAboutMobileSubtitle': (
        en.settingsPanelAboutMobileSubtitle,
        ar.settingsPanelAboutMobileSubtitle,
      ),
      'settingsPanelAboutDesktopSubtitle': (
        en.settingsPanelAboutDesktopSubtitle,
        ar.settingsPanelAboutDesktopSubtitle,
      ),
      'aiStatusLabel': (en.aiStatusLabel, ar.aiStatusLabel),
      'aiStatusOnline': (en.aiStatusOnline, ar.aiStatusOnline),
      'aiStatusOfflinePrivate': (
        en.aiStatusOfflinePrivate,
        ar.aiStatusOfflinePrivate,
      ),
      'aiStatusOffline': (en.aiStatusOffline, ar.aiStatusOffline),
      'aiPillPrivatePausedKeyTooltip': (
        en.aiPillPrivatePausedKeyTooltip,
        ar.aiPillPrivatePausedKeyTooltip,
      ),
      'aiPillPrivateOnlyTooltip': (
        en.aiPillPrivateOnlyTooltip,
        ar.aiPillPrivateOnlyTooltip,
      ),
      'aiPillOfflineTooltip': (
        en.aiPillOfflineTooltip,
        ar.aiPillOfflineTooltip,
      ),
    };
    for (final entry in simple.entries) {
      expect(entry.value.$1, isNotEmpty, reason: '${entry.key} en');
      expect(entry.value.$2, isNotEmpty, reason: '${entry.key} ar');
    }
    expect(
      en.aiPillOnlineTooltip('PROVIDER'),
      isNotEmpty,
      reason: 'aiPillOnlineTooltip en',
    );
    expect(
      ar.aiPillOnlineTooltip('PROVIDER'),
      isNotEmpty,
      reason: 'aiPillOnlineTooltip ar',
    );

    // EN output is byte-identical to the literals these keys replaced:
    // existing widget tests (e.g. ui_polish) key off 'Assistant' and
    // 'offline (private)'.
    expect(
      en.settingsPanelModelSubtitle,
      'Optional. Keys are stored in the OS keychain, never logged.',
    );
    expect(
      en.settingsPanelTargetsSubtitle,
      'Choose the builder and compatibility reference used by plans.',
    );
    expect(
      en.settingsPanelDrawingSubtitle,
      'How new networks are drawn. This is a default: a plan that already '
      'has a drawing keeps it.',
    );
    expect(
      en.settingsPanelAutomationSubtitle,
      'What the app may do without being asked. Switches save immediately.',
    );
    expect(
      en.settingsPanelAboutMobileSubtitle,
      'Tools that run here, and what needs a computer.',
    );
    expect(
      en.settingsPanelAboutDesktopSubtitle,
      'Packet Tracer automation needs a specific setup.',
    );
    expect(en.aiStatusLabel, 'Assistant');
    expect(ar.aiStatusLabel, 'المساعد');
    expect(en.aiStatusOnline, 'online');
    expect(en.aiStatusOfflinePrivate, 'offline (private)');
    expect(en.aiStatusOffline, 'offline');
    expect(
      en.aiPillPrivatePausedKeyTooltip,
      'Private mode is on — using the offline assistant (your saved API key '
      'is paused and never called).',
    );
    expect(
      en.aiPillPrivateOnlyTooltip,
      'Private mode is on — using the offline assistant only.',
    );
    expect(
      en.aiPillOfflineTooltip,
      'Offline assistant active — planning, troubleshooting, and .pkt tools '
      'run locally. Add an API key in Settings for online model answers.',
    );
    expect(
      en.aiPillOnlineTooltip('Google Gemini'),
      'Online model active (Google Gemini) — falls back to offline tools '
      'when needed.',
    );
    expect(
      en.aiPillOnlineTooltip('OpenAI-compatible'),
      'Online model active (OpenAI-compatible) — falls back to offline tools '
      'when needed.',
    );

    // Placeholder parity: both ARB templates carry exactly one {provider},
    // and both interpolations surface it exactly once.
    final enArb = File('lib/l10n/app_en.arb').readAsStringSync();
    final arArb = File('lib/l10n/app_ar.arb').readAsStringSync();
    final placeholder = RegExp(r'\{provider\}');
    expect(
      placeholder.allMatches(enArb).length,
      1,
      reason: 'en ARB {provider}',
    );
    expect(
      placeholder.allMatches(arArb).length,
      1,
      reason: 'ar ARB {provider}',
    );
    expect(en.aiPillOnlineTooltip('PROVIDER').split('PROVIDER').length - 1, 1);
    expect(ar.aiPillOnlineTooltip('PROVIDER').split('PROVIDER').length - 1, 1);
  });

  testWidgets('Arabic locale renders Arabic chrome right-to-left', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) =>
              Text(AppDestination.chat.titleFor(l10nOf(context))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('المحادثة'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('المحادثة'))),
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
  });
}
