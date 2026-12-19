import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_version.dart';

class AppRelease {
  final String version;
  final Uri url;
  const AppRelease(this.version, this.url);

  static final _version = RegExp(r'^\d{1,8}\.\d{1,8}\.\d{1,8}(?:\+\d{1,10})?$');
  static bool newer(String candidate, String installed) {
    if (!_version.hasMatch(candidate) || !_version.hasMatch(installed)) {
      return false;
    }
    List<int> parts(String v) =>
        v.split(RegExp('[.+]')).map(int.parse).toList();
    final a = parts(candidate), b = parts(installed);
    for (var i = 0; i < a.length; i++) {
      final diff = a[i] - (i < b.length ? b[i] : 0);
      if (diff != 0) return diff > 0;
    }
    return false;
  }

  static AppRelease? parse(String body, String platform, String installed) {
    final data = jsonDecode(body);
    if (data is! Map || data['builds'] is! Map) throw const FormatException();
    final row = data['builds'][platform];
    if (row == null) return null;
    if (row is! Map || row['version'] is! String || row['url'] is! String) {
      throw const FormatException();
    }
    final version = row['version'] as String;
    final url = Uri.parse(row['url'] as String);
    const prefix = 'https://github.com/ibrahim-17w/netbuilder-ai/releases/tag/';
    if (!_version.hasMatch(version) ||
        ![
          '$prefix${Uri.encodeComponent(version)}',
          '${prefix}v${Uri.encodeComponent(version)}',
        ].contains(url.toString())) {
      throw const FormatException();
    }
    // Flutter split APKs add 1000 (arm), 2000 (arm64) or 4000 (x64)
    // to the pubspec build. Compare against the common release tag.
    if (platform == 'android') {
      final parts = installed.split('+');
      final code = parts.length == 2 ? int.tryParse(parts.last) : null;
      if (code != null && const {1, 2, 4}.contains(code ~/ 1000)) {
        installed = '${parts.first}+${code % 1000}';
      }
    }
    return newer(version, installed) ? AppRelease(version, url) : null;
  }
}

class UpdateService {
  static String? get platform => Platform.isWindows
      ? 'windows'
      : Platform.isAndroid
      ? 'android'
      : null;
  static final endpoint = Uri.parse(
    'https://netbuilder.vercel.app/api/updates',
  );
  static const dismissed = 'updates.dismissed';
  static const _cache = 'updates.feed.v1';

  static Future<AppRelease?> check({
    required bool automatic,
    required String target,
    http.Client? client,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final age = now - (prefs.getInt('$_cache.time') ?? 0);
    String? body =
        automatic && age >= 0 && age < const Duration(hours: 12).inMilliseconds
        ? prefs.getString(_cache)
        : null;
    if (body == null) {
      final httpClient = client ?? http.Client();
      try {
        final response = await httpClient
            .get(endpoint)
            .timeout(const Duration(seconds: 9));
        if (response.statusCode != 200 || response.bodyBytes.length > 8192) {
          throw const FormatException();
        }
        body = response.body;
        AppRelease.parse(body, target, AppVersion.full);
        await prefs.setString(_cache, body);
        await prefs.setInt('$_cache.time', now);
      } finally {
        if (client == null) httpClient.close();
      }
    }
    final release = AppRelease.parse(body, target, AppVersion.full);
    return automatic && prefs.getString(dismissed) == release?.version
        ? null
        : release;
  }
}
