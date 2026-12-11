import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// The app's localizations for [context], falling back to English when the
/// context sits above MaterialApp or in a bare test harness with no
/// delegates mounted. Call sites that migrated to ARB strings use this so
/// they keep working in both worlds.
AppLocalizations l10nOf(BuildContext context) =>
    AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('en'));

/// Every screen the shell can show, named.
///
/// Named destinations make the app's navigation explicit. New designs start
/// in chat; the workspace is available when there is a plan to edit or verify.
enum AppDestination {
  chat,
  history,
  analyze,
  execution,
  memory,
  files,
  importPkts,
  labs,
  settings;

  /// English title, for callers outside a localized context (the capability
  /// registry's static action list, test failure reasons). UI call sites
  /// should use [titleFor] with `l10nOf(context)`.
  String get title => titleFor(lookupAppLocalizations(const Locale('en')));

  String titleFor(AppLocalizations l) => switch (this) {
    AppDestination.chat => l.destChatTitle,
    AppDestination.history => l.destHistoryTitle,
    AppDestination.execution => l.destExecutionTitle,
    AppDestination.analyze => l.destAnalyzeTitle,
    AppDestination.memory => l.destMemoryTitle,
    AppDestination.files => l.destFilesTitle,
    AppDestination.importPkts => l.destImportTitle,
    AppDestination.labs => l.destLabsTitle,
    AppDestination.settings => l.destSettingsTitle,
  };

  /// The name that fits a phone's bottom navigation. The full [title] is
  /// what the app bar and the hub use; this is deliberately shorter, because
  /// a nav label that ellipsizes is worse than a shorter true word.
  String get shortTitle =>
      shortTitleFor(lookupAppLocalizations(const Locale('en')));

  String shortTitleFor(AppLocalizations l) => switch (this) {
    AppDestination.chat => l.destChatTitle,
    AppDestination.history => l.destHistoryShort,
    AppDestination.execution => l.destExecutionShort,
    AppDestination.analyze => l.destAnalyzeShort,
    AppDestination.memory => l.destMemoryShort,
    AppDestination.files => l.destFilesShort,
    AppDestination.importPkts => l.destImportShort,
    AppDestination.labs => l.destLabsShort,
    AppDestination.settings => l.destSettingsTitle,
  };

  String get description => switch (this) {
    AppDestination.chat =>
      'Talk to the assistant, attach evidence, approve changes',
    AppDestination.history =>
      'Every network this app has built, with its outcome',
    AppDestination.execution => 'Edit, rebuild, and verify the open network',
    AppDestination.analyze =>
      'Live Packet Tracer audit, read-only IOS review, and approved fixes',
    AppDestination.memory =>
      'Corrections, learned rules and the failure journal',
    AppDestination.files =>
      'Desktop engine: open, back up, and save .pkt files in Packet Tracer',
    AppDestination.importPkts =>
      'Offline .pkt audit, diff, and grading (no Packet Tracer needed)',
    AppDestination.labs =>
      'Practice routing, services, VLANs, and security with scored goals',
    AppDestination.settings =>
      'Provider, build engine, privacy, automation and appearance',
  };

  IconData get icon => switch (this) {
    AppDestination.chat => Icons.forum_outlined,
    AppDestination.history => Icons.history,
    AppDestination.analyze => Icons.troubleshoot,
    AppDestination.execution => Icons.account_tree_outlined,
    AppDestination.memory => Icons.psychology_outlined,
    AppDestination.files => Icons.folder_open_outlined,
    AppDestination.importPkts => Icons.manage_search,
    AppDestination.labs => Icons.school_outlined,
    AppDestination.settings => Icons.tune,
  };

  /// The primary destination this screen belongs to in the navigation.
  /// Live audit belongs to the network being built/checked; the file
  /// screens belong to the library of saved things. Navigation highlights
  /// the primary place, never a secondary door.
  AppDestination get navDestination => switch (this) {
    AppDestination.analyze => AppDestination.execution,
    AppDestination.files || AppDestination.importPkts => AppDestination.history,
    _ => this,
  };

  /// The five places in the main navigation, in order: talk, work on a
  /// network, find saved work, practise, and what the app learned. The
  /// remaining destinations (live audit, file management, offline inspect)
  /// are doors inside those places - reached from the open network and the
  /// library - and from the action search. Settings keeps its app-bar gear.
  static const primary = [
    AppDestination.chat,
    AppDestination.execution,
    AppDestination.history,
    AppDestination.labs,
    AppDestination.memory,
  ];

  /// Screens available from the main navigation. Settings has one app-bar
  /// entry; the plan workspace appears only when a plan is open.
  static const alwaysAvailable = [
    AppDestination.chat,
    AppDestination.analyze,
    AppDestination.files,
    AppDestination.importPkts,
    AppDestination.labs,
    AppDestination.history,
    AppDestination.memory,
  ];
}
