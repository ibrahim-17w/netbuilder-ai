import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @customLabVlan.
  ///
  /// In en, this message translates to:
  /// **'VLAN'**
  String get customLabVlan;

  /// No description provided for @customLabMinimum.
  ///
  /// In en, this message translates to:
  /// **'Required count'**
  String get customLabMinimum;

  /// No description provided for @customLabVlans.
  ///
  /// In en, this message translates to:
  /// **'VLANs'**
  String get customLabVlans;

  /// No description provided for @customLabArea.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get customLabArea;

  /// No description provided for @customLabSubnet.
  ///
  /// In en, this message translates to:
  /// **'Subnet'**
  String get customLabSubnet;

  /// No description provided for @customLabGateway.
  ///
  /// In en, this message translates to:
  /// **'Gateway'**
  String get customLabGateway;

  /// No description provided for @customLabAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get customLabAddress;

  /// No description provided for @customLabType.
  ///
  /// In en, this message translates to:
  /// **'Device type'**
  String get customLabType;

  /// No description provided for @destChatTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get destChatTitle;

  /// No description provided for @destHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved networks'**
  String get destHistoryTitle;

  /// No description provided for @destExecutionTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan workspace'**
  String get destExecutionTitle;

  /// No description provided for @destAnalyzeTitle.
  ///
  /// In en, this message translates to:
  /// **'Analyze and fix'**
  String get destAnalyzeTitle;

  /// No description provided for @destMemoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Memory and learning'**
  String get destMemoryTitle;

  /// No description provided for @destFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Packet Tracer files'**
  String get destFilesTitle;

  /// No description provided for @destImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Open & inspect .pkt'**
  String get destImportTitle;

  /// No description provided for @destLabsTitle.
  ///
  /// In en, this message translates to:
  /// **'Practice labs'**
  String get destLabsTitle;

  /// No description provided for @destSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get destSettingsTitle;

  /// No description provided for @destHistoryShort.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get destHistoryShort;

  /// No description provided for @destExecutionShort.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get destExecutionShort;

  /// No description provided for @destAnalyzeShort.
  ///
  /// In en, this message translates to:
  /// **'Fix'**
  String get destAnalyzeShort;

  /// No description provided for @destMemoryShort.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get destMemoryShort;

  /// No description provided for @destFilesShort.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get destFilesShort;

  /// No description provided for @destImportShort.
  ///
  /// In en, this message translates to:
  /// **'Inspect'**
  String get destImportShort;

  /// No description provided for @destLabsShort.
  ///
  /// In en, this message translates to:
  /// **'Labs'**
  String get destLabsShort;

  /// No description provided for @destChatDescription.
  ///
  /// In en, this message translates to:
  /// **'Talk to the assistant, attach evidence, approve changes'**
  String get destChatDescription;

  /// No description provided for @destHistoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Every network this app has built, with its outcome'**
  String get destHistoryDescription;

  /// No description provided for @destExecutionDescription.
  ///
  /// In en, this message translates to:
  /// **'Edit, rebuild, and verify the open network'**
  String get destExecutionDescription;

  /// No description provided for @destAnalyzeDescription.
  ///
  /// In en, this message translates to:
  /// **'Live Packet Tracer audit, read-only IOS review, and approved fixes'**
  String get destAnalyzeDescription;

  /// No description provided for @destMemoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Corrections, learned rules and the failure journal'**
  String get destMemoryDescription;

  /// No description provided for @destFilesDescription.
  ///
  /// In en, this message translates to:
  /// **'Desktop engine: open, back up, and save .pkt files in Packet Tracer'**
  String get destFilesDescription;

  /// No description provided for @destImportDescription.
  ///
  /// In en, this message translates to:
  /// **'Offline .pkt audit, diff, and grading (no Packet Tracer needed)'**
  String get destImportDescription;

  /// No description provided for @destLabsDescription.
  ///
  /// In en, this message translates to:
  /// **'Practice routing, services, VLANs, and security with scored goals'**
  String get destLabsDescription;

  /// No description provided for @destSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Provider, build engine, privacy, automation and appearance'**
  String get destSettingsDescription;

  /// No description provided for @appBarSearchActionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search actions (Ctrl+K)'**
  String get appBarSearchActionsTooltip;

  /// No description provided for @commonSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get commonSystem;

  /// No description provided for @commonLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get commonLight;

  /// No description provided for @commonDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get commonDark;

  /// No description provided for @settingsConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get settingsConfigure;

  /// No description provided for @settingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Switches, style, and theme choices save automatically. Provider credentials and text fields use their own Save button.'**
  String get settingsDescription;

  /// No description provided for @settingsAll.
  ///
  /// In en, this message translates to:
  /// **'All settings'**
  String get settingsAll;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @settingsSectionModelTitle.
  ///
  /// In en, this message translates to:
  /// **'AI provider and API key'**
  String get settingsSectionModelTitle;

  /// No description provided for @settingsSectionAssistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant style'**
  String get settingsSectionAssistantTitle;

  /// No description provided for @settingsSectionTargetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Where builds go'**
  String get settingsSectionTargetsTitle;

  /// No description provided for @settingsSectionDrawingTitle.
  ///
  /// In en, this message translates to:
  /// **'Drawing style'**
  String get settingsSectionDrawingTitle;

  /// No description provided for @settingsSectionAutomationTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy and automation'**
  String get settingsSectionAutomationTitle;

  /// No description provided for @settingsSectionAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsSectionAppearanceTitle;

  /// No description provided for @settingsSectionAboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About and requirements'**
  String get settingsSectionAboutTitle;

  /// No description provided for @settingsSectionModelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Model, keys, context budget and the local model'**
  String get settingsSectionModelSubtitle;

  /// No description provided for @settingsSectionAssistantSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Answer length and tone'**
  String get settingsSectionAssistantSubtitle;

  /// No description provided for @settingsSectionTargetsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Default target, engine address, output folder and GNS3'**
  String get settingsSectionTargetsSubtitle;

  /// No description provided for @settingsSectionDrawingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The default layout for new networks'**
  String get settingsSectionDrawingSubtitle;

  /// No description provided for @settingsSectionAutomationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy mode, learning, crash reports and the semantic encoder'**
  String get settingsSectionAutomationSubtitle;

  /// No description provided for @settingsSectionAppearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'System, light or dark theme'**
  String get settingsSectionAppearanceSubtitle;

  /// No description provided for @settingsSectionAboutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Version, setup checklist and where your data lives'**
  String get settingsSectionAboutSubtitle;

  /// No description provided for @settingsPanelAssistantSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How the assistant writes. Saves automatically and applies to every new answer.'**
  String get settingsPanelAssistantSubtitle;

  /// No description provided for @settingsPanelAppearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Theme and language save and apply immediately.'**
  String get settingsPanelAppearanceSubtitle;

  /// No description provided for @memoryEyebrow.
  ///
  /// In en, this message translates to:
  /// **'Learn'**
  String get memoryEyebrow;

  /// No description provided for @memoryDescription.
  ///
  /// In en, this message translates to:
  /// **'The app gets better at your networks on this device only: corrections, learned rules, replayable phrasings and the failure journal. Nothing is sent anywhere, and you can review or forget any of it here.'**
  String get memoryDescription;

  /// No description provided for @memoryBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'What it learns'**
  String get memoryBannerTitle;

  /// No description provided for @memoryBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'Corrections, rules and the failure journal are stored on this device only. Risky network changes still require approval.'**
  String get memoryBannerMessage;

  /// No description provided for @memoryTabRules.
  ///
  /// In en, this message translates to:
  /// **'Rules'**
  String get memoryTabRules;

  /// No description provided for @memoryTabPhrasings.
  ///
  /// In en, this message translates to:
  /// **'Phrasings'**
  String get memoryTabPhrasings;

  /// No description provided for @memoryTabQa.
  ///
  /// In en, this message translates to:
  /// **'Q&A'**
  String get memoryTabQa;

  /// No description provided for @memoryTabEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Environment'**
  String get memoryTabEnvironment;

  /// No description provided for @memoryTabLearning.
  ///
  /// In en, this message translates to:
  /// **'Learning'**
  String get memoryTabLearning;

  /// No description provided for @memoryTabAttempts.
  ///
  /// In en, this message translates to:
  /// **'Attempts'**
  String get memoryTabAttempts;

  /// No description provided for @memoryTabTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get memoryTabTools;

  /// No description provided for @memoryRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get memoryRefreshTooltip;

  /// No description provided for @settingsPanelModelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional. Keys are stored in the OS keychain, never logged.'**
  String get settingsPanelModelSubtitle;

  /// No description provided for @settingsPanelTargetsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the builder and compatibility reference used by plans.'**
  String get settingsPanelTargetsSubtitle;

  /// No description provided for @settingsPanelDrawingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How new networks are drawn. This is a default: a plan that already has a drawing keeps it.'**
  String get settingsPanelDrawingSubtitle;

  /// No description provided for @settingsPanelAutomationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What the app may do without being asked. Switches save immediately.'**
  String get settingsPanelAutomationSubtitle;

  /// No description provided for @settingsPanelAboutMobileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tools that run here, and what needs a computer.'**
  String get settingsPanelAboutMobileSubtitle;

  /// No description provided for @settingsPanelAboutDesktopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Packet Tracer automation needs a specific setup.'**
  String get settingsPanelAboutDesktopSubtitle;

  /// No description provided for @aiStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get aiStatusLabel;

  /// No description provided for @aiStatusOnline.
  ///
  /// In en, this message translates to:
  /// **'online'**
  String get aiStatusOnline;

  /// No description provided for @aiStatusOfflinePrivate.
  ///
  /// In en, this message translates to:
  /// **'offline (private)'**
  String get aiStatusOfflinePrivate;

  /// No description provided for @aiStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'offline'**
  String get aiStatusOffline;

  /// No description provided for @aiPillPrivatePausedKeyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Private mode is on — using the offline assistant (your saved API key is paused and never called).'**
  String get aiPillPrivatePausedKeyTooltip;

  /// No description provided for @aiPillPrivateOnlyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Private mode is on — using the offline assistant only.'**
  String get aiPillPrivateOnlyTooltip;

  /// No description provided for @aiPillOnlineTooltip.
  ///
  /// In en, this message translates to:
  /// **'Online model active ({provider}) — falls back to offline tools when needed.'**
  String aiPillOnlineTooltip(String provider);

  /// No description provided for @aiPillOfflineTooltip.
  ///
  /// In en, this message translates to:
  /// **'Offline assistant active — planning, troubleshooting, and .pkt tools run locally. Add an API key in Settings for online model answers.'**
  String get aiPillOfflineTooltip;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
