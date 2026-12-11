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
    expect(en.destChatTitle, 'Chat');
    expect(ar.destChatTitle, 'المحادثة');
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
