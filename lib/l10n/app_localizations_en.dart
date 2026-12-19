// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get customLabVlan => 'VLAN';

  @override
  String get customLabMinimum => 'Required count';

  @override
  String get customLabVlans => 'VLANs';

  @override
  String get customLabArea => 'Area';

  @override
  String get customLabSubnet => 'Subnet';

  @override
  String get customLabGateway => 'Gateway';

  @override
  String get customLabAddress => 'Address';

  @override
  String get customLabType => 'Device type';

  @override
  String get destChatTitle => 'Chat';

  @override
  String get destHistoryTitle => 'Saved networks';

  @override
  String get destExecutionTitle => 'Plan workspace';

  @override
  String get destAnalyzeTitle => 'Analyze and fix';

  @override
  String get destMemoryTitle => 'Memory and learning';

  @override
  String get destFilesTitle => 'Packet Tracer files';

  @override
  String get destImportTitle => 'Open & inspect .pkt';

  @override
  String get destLabsTitle => 'Practice labs';

  @override
  String get destSettingsTitle => 'Settings';

  @override
  String get destHistoryShort => 'Saved';

  @override
  String get destExecutionShort => 'Plan';

  @override
  String get destAnalyzeShort => 'Fix';

  @override
  String get destMemoryShort => 'Memory';

  @override
  String get destFilesShort => 'Files';

  @override
  String get destImportShort => 'Inspect';

  @override
  String get destLabsShort => 'Labs';

  @override
  String get destChatDescription =>
      'Talk to the assistant, attach evidence, approve changes';

  @override
  String get destHistoryDescription =>
      'Every network this app has built, with its outcome';

  @override
  String get destExecutionDescription =>
      'Edit, rebuild, and verify the open network';

  @override
  String get destAnalyzeDescription =>
      'Live Packet Tracer audit, read-only IOS review, and approved fixes';

  @override
  String get destMemoryDescription =>
      'Corrections, learned rules and the failure journal';

  @override
  String get destFilesDescription =>
      'Desktop engine: open, back up, and save .pkt files in Packet Tracer';

  @override
  String get destImportDescription =>
      'Offline .pkt audit, diff, and grading (no Packet Tracer needed)';

  @override
  String get destLabsDescription =>
      'Practice routing, services, VLANs, and security with scored goals';

  @override
  String get destSettingsDescription =>
      'Provider, build engine, privacy, automation and appearance';

  @override
  String get appBarSearchActionsTooltip => 'Search actions (Ctrl+K)';

  @override
  String get commonSystem => 'System';

  @override
  String get commonLight => 'Light';

  @override
  String get commonDark => 'Dark';

  @override
  String get settingsConfigure => 'Configure';

  @override
  String get settingsDescription =>
      'Switches, style, and theme choices save automatically. Provider credentials and text fields use their own Save button.';

  @override
  String get settingsAll => 'All settings';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsSectionModelTitle => 'AI provider and API key';

  @override
  String get settingsSectionAssistantTitle => 'Assistant style';

  @override
  String get settingsSectionTargetsTitle => 'Where builds go';

  @override
  String get settingsSectionDrawingTitle => 'Drawing style';

  @override
  String get settingsSectionAutomationTitle => 'Privacy and automation';

  @override
  String get settingsSectionAppearanceTitle => 'Appearance';

  @override
  String get settingsSectionAboutTitle => 'About and requirements';

  @override
  String get settingsSectionModelSubtitle =>
      'Model, keys, context budget and the local model';

  @override
  String get settingsSectionAssistantSubtitle => 'Answer length and tone';

  @override
  String get settingsSectionTargetsSubtitle =>
      'Default target, engine address, output folder and GNS3';

  @override
  String get settingsSectionDrawingSubtitle =>
      'The default layout for new networks';

  @override
  String get settingsSectionAutomationSubtitle =>
      'Privacy mode, learning, crash reports and the semantic encoder';

  @override
  String get settingsSectionAppearanceSubtitle => 'System, light or dark theme';

  @override
  String get settingsSectionAboutSubtitle =>
      'Version, setup checklist and where your data lives';

  @override
  String get settingsPanelAssistantSubtitle =>
      'How the assistant writes. Saves automatically and applies to every new answer.';

  @override
  String get settingsPanelAppearanceSubtitle =>
      'Theme and language save and apply immediately.';

  @override
  String get memoryEyebrow => 'Learn';

  @override
  String get memoryDescription =>
      'The app gets better at your networks on this device only: corrections, learned rules, replayable phrasings and the failure journal. Nothing is sent anywhere, and you can review or forget any of it here.';

  @override
  String get memoryBannerTitle => 'What it learns';

  @override
  String get memoryBannerMessage =>
      'Corrections, rules and the failure journal are stored on this device only. Risky network changes still require approval.';

  @override
  String get memoryTabRules => 'Rules';

  @override
  String get memoryTabPhrasings => 'Phrasings';

  @override
  String get memoryTabQa => 'Q&A';

  @override
  String get memoryTabEnvironment => 'Environment';

  @override
  String get memoryTabLearning => 'Learning';

  @override
  String get memoryTabAttempts => 'Attempts';

  @override
  String get memoryTabTools => 'Tools';

  @override
  String get memoryRefreshTooltip => 'Refresh';

  @override
  String get settingsPanelModelSubtitle =>
      'Optional. Keys are stored in the OS keychain, never logged.';

  @override
  String get settingsPanelTargetsSubtitle =>
      'Choose the builder and compatibility reference used by plans.';

  @override
  String get settingsPanelDrawingSubtitle =>
      'How new networks are drawn. This is a default: a plan that already has a drawing keeps it.';

  @override
  String get settingsPanelAutomationSubtitle =>
      'What the app may do without being asked. Switches save immediately.';

  @override
  String get settingsPanelAboutMobileSubtitle =>
      'Tools that run here, and what needs a computer.';

  @override
  String get settingsPanelAboutDesktopSubtitle =>
      'Packet Tracer automation needs a specific setup.';

  @override
  String get aiStatusLabel => 'Assistant';

  @override
  String get aiStatusOnline => 'online';

  @override
  String get aiStatusOfflinePrivate => 'offline (private)';

  @override
  String get aiStatusOffline => 'offline';

  @override
  String get aiPillPrivatePausedKeyTooltip =>
      'Private mode is on — using the offline assistant (your saved API key is paused and never called).';

  @override
  String get aiPillPrivateOnlyTooltip =>
      'Private mode is on — using the offline assistant only.';

  @override
  String aiPillOnlineTooltip(String provider) {
    return 'Online model active ($provider) — falls back to offline tools when needed.';
  }

  @override
  String get aiPillOfflineTooltip =>
      'Offline assistant active — planning, troubleshooting, and .pkt tools run locally. Add an API key in Settings for online model answers.';
}
