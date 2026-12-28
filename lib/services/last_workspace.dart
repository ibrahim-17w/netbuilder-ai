import 'package:shared_preferences/shared_preferences.dart';

import '../app/destinations.dart';

/// Only a top-level workspace is remembered. No file path, session,
/// project, credentials or opened artifact is written by this preference.
abstract final class LastWorkspace {
  static const preferenceKey = 'last_top_level_workspace_v1';

  static const _restorable = <AppDestination>{
    AppDestination.chat,
    AppDestination.history,
    AppDestination.labs,
    AppDestination.analyze,
    AppDestination.files,
    AppDestination.importPkts,
  };

  static Future<AppDestination> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(preferenceKey);
      return _restorable.where((value) => value.name == name).firstOrNull ??
          AppDestination.chat;
    } catch (_) {
      return AppDestination.chat;
    }
  }

  static Future<void> save(AppDestination destination) async {
    if (!_restorable.contains(destination)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(preferenceKey, destination.name);
    } catch (_) {
      // Navigation keeps working if preferences are not available.
    }
  }
}
