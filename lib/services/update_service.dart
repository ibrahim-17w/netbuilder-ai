import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_version.dart';

/// An Android update never navigates to a release page or executes an installer.
/// The native channel verifies the release evidence before exporting any bytes.
class AppRelease {
  final String version;
  final int code, bytes;
  final String sha256;
  final Uri url;
  final bool immutablePath;
  const AppRelease._(
    this.version,
    this.code,
    this.bytes,
    this.sha256,
    this.url,
    this.immutablePath,
  );
  static final _version = RegExp(r'^\d{1,8}\.\d{1,8}\.\d{1,8}$');
  static final _installed = RegExp(
    r'^\d{1,8}\.\d{1,8}\.\d{1,8}(?:\+\d{1,10})?$',
  );
  static const pinnedHash =
      '3338a717a2e0a26e49ce65138a18a39247cba9f4b67d49379ea04f0ed4c6238d';
  static bool newer(String candidate, String installed) {
    if (!_installed.hasMatch(candidate) || !_installed.hasMatch(installed)) {
      return false;
    }
    final a = candidate.split(RegExp('[.+]')).map(int.parse).toList(),
        b = installed.split(RegExp('[.+]')).map(int.parse).toList();
    for (var i = 0; i < 4; i++) {
      final d = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
      if (d != 0) return d > 0;
    }
    return false;
  }

  static AppRelease? parse(String body, String platform, String installed) {
    final data = jsonDecode(body);
    if (data is! Map || data['builds'] is! Map) {
      throw const FormatException('Invalid update feed');
    }
    final row = data['builds'][platform];
    if (row == null) return null;
    if (platform != 'android' || row is! Map) {
      throw const FormatException(
        'No verified installer channel for this device',
      );
    }
    final v = row['version'];
    if (v is! String || !_version.hasMatch(v)) {
      throw const FormatException('Invalid release version');
    }
    final suffix = '/installers/NetBuilder-AI-$v-android.apk';
    if (row['downloadUrl'] != suffix &&
        row['downloadUrl'] != 'https://netbuilder.vercel.app$suffix') {
      throw const FormatException('Not an official Android artifact');
    }
    // The original production feed omitted the proof fields. Accept exactly
    // its independently verified artifact, never arbitrary unsigned new rows.
    final legacy =
        v == '1.3.8' &&
        !['versionCode', 'bytes', 'sha256'].any(row.containsKey);
    final code = legacy ? 5015 : row['versionCode'],
        size = legacy ? 97632383 : row['bytes'];
    final hash = legacy ? pinnedHash : row['sha256'];
    if (code is! int ||
        code < 1 ||
        code > 2100000000 ||
        size is! int ||
        size < 1 ||
        size > 256 * 1024 * 1024 ||
        hash is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException('Missing or invalid release evidence');
    }
    if (!_installed.hasMatch(installed)) {
      throw const FormatException('Unknown installed version');
    }
    final parts = installed.split('+');
    // Android only installs increasing real versionCodes (split or universal).
    if ((parts.length == 2 && code <= int.parse(parts.last)) ||
        newer(parts.first, v) ||
        !newer('$v+$code', installed)) {
      return null;
    }
    final immutableSuffix = '/installers/NetBuilder-AI-$v+$code-android.apk';
    final assetPath = row['artifactPath'];
    if (assetPath != null &&
        assetPath != immutableSuffix &&
        assetPath != 'https://netbuilder.vercel.app$immutableSuffix') {
      throw const FormatException(
        'Not an official build-specific Android artifact',
      );
    }
    final selectedPath = assetPath == null ? suffix : immutableSuffix;
    return AppRelease._(
      v,
      code,
      size,
      hash,
      Uri.parse('https://netbuilder.vercel.app$selectedPath'),
      assetPath != null,
    );
  }

  // The same public version can be repackaged with a strictly higher Android
  // versionCode. Dismissing one build must not suppress its replacement.
  String get dismissalId => 'android:$version+$code';

  Map<String, Object> get descriptor => {
    'version': version,
    'code': code,
    'bytes': bytes,
    'sha256': sha256,
    if (immutablePath) 'immutablePath': true,
  };
}

class UpdateProgress {
  const UpdateProgress(this.phase, this.received, this.expected);
  final String phase;
  final int received;
  final int expected;
  bool get canPause => phase == 'download' || phase == 'verify';
  double? get fraction => phase == 'download' && expected > 0
      ? (received / expected).clamp(0.0, 1.0).toDouble()
      : null;
}

class UpdateService {
  static const _channel = MethodChannel(
    'com.netbuilder.net_builder/verified_updates',
  );
  static Future<bool> save(AppRelease release) async =>
      await _channel.invokeMethod<bool>('save', release.descriptor) == true;
  static Future<bool> pause() async =>
      await _channel.invokeMethod<bool>('cancel') == true;
  static Future<UpdateProgress?> progress() async {
    final raw = await _channel.invokeMapMethod<String, Object?>('progress');
    final phase = raw?['phase'];
    final received = raw?['received'];
    final expected = raw?['expected'];
    if (phase is! String || received is! int || expected is! int) return null;
    return UpdateProgress(phase, received, expected);
  }

  static String? get platform => kIsWeb
      ? null
      : switch (defaultTargetPlatform) {
          TargetPlatform.windows => 'windows',
          TargetPlatform.android => 'android',
          _ => null,
        };
  static final endpoint = Uri.parse(
    'https://netbuilder.vercel.app/installers/builds.json',
  );
  static const dismissed = 'updates.dismissed';
  static const _cache = 'updates.firstparty.v2';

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
        final request = http.Request('GET', endpoint)..followRedirects = false;
        final response = await httpClient
            .send(request)
            .timeout(const Duration(seconds: 9));
        if (response.statusCode != 200 ||
            (response.contentLength ?? 0) > 8192) {
          throw const FormatException('Update feed unavailable');
        }
        final bytes = <int>[];
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 9),
        )) {
          if (bytes.length + chunk.length > 8192) {
            throw const FormatException('Oversized update feed');
          }
          bytes.addAll(chunk);
        }
        body = utf8.decode(bytes);
        AppRelease.parse(body, target, AppVersion.full);
        await prefs.setString(_cache, body);
        await prefs.setInt('$_cache.time', now);
      } finally {
        if (client == null) httpClient.close();
      }
    }
    final release = AppRelease.parse(body, target, AppVersion.full);
    if (!automatic || release == null) return release;
    final old = prefs.getString(dismissed);
    // Only the known historical build has an unambiguous version-only record.
    // Otherwise allow one fresh prompt and persist the precise identity next time.
    final dismissedLegacy =
        old == '1.3.8' && release.version == '1.3.8' && release.code == 5015;
    return old == release.dismissalId || dismissedLegacy ? null : release;
  }
}
