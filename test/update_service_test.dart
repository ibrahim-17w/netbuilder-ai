import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/services/update_service.dart';
import 'package:net_builder/widgets/update_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> row(String v, {int code = 5016}) => {
  'version': v,
  'downloadUrl': '/installers/NetBuilder-AI-$v-android.apk',
  'versionCode': code,
  'bytes': 1024,
  'sha256': 'ab' * 32,
};
String feed(Map<String, dynamic> row, {String platform = 'android'}) =>
    jsonEncode({
      'builds': {platform: row},
    });
AppRelease? parse(
  Map<String, dynamic> row, {
  String installed = '1.3.7+4013',
  String target = 'android',
}) => AppRelease.parse(feed(row, platform: target), target, installed);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'deployed first-party feed is supported for all prior Android builds',
    () {
      final original = {
        'version': '1.3.8',
        'downloadUrl': '/installers/NetBuilder-AI-1.3.8-android.apk',
      };
      for (final code in [13, 1013, 2013, 4013]) {
        final release = parse(original, installed: '1.3.7+$code')!;
        expect(release.code, 5015);
        expect(release.bytes, 97632383);
        expect(release.sha256, AppRelease.pinnedHash);
        expect(release.url.host, 'netbuilder.vercel.app');
      }
      expect(parse(original, installed: '1.3.8+5015'), isNull);
      expect(parse(original, installed: '1.3.9+5016'), isNull);
    },
  );
  test('build-specific artifact paths are additive and exact', () {
    final exact = parse({
      ...row('1.4.0'),
      'artifactPath': '/installers/NetBuilder-AI-1.4.0+5016-android.apk',
    })!;
    expect(exact.immutablePath, isTrue);
    expect(exact.descriptor['immutablePath'], isTrue);
    expect(exact.url.path, '/installers/NetBuilder-AI-1.4.0+5016-android.apk');
    expect(parse(row('1.4.0'))!.immutablePath, isFalse);
    for (final path in [
      '/installers/NetBuilder-AI-1.4.0+5017-android.apk',
      '//another.example/installers/NetBuilder-AI-1.4.0+5016-android.apk',
      '/installers/NetBuilder-AI-1.4.0+5016-android.apk?next=/a',
    ]) {
      expect(
        () => parse({...row('1.4.0'), 'artifactPath': path}),
        throwsFormatException,
      );
    }
  });

  test('actual Android versionCode and public version must not downgrade', () {
    expect(parse(row('1.3.9', code: 5000), installed: '1.3.8+5015'), isNull);
    expect(parse(row('1.3.7'), installed: '1.3.8+5015'), isNull);
    expect(parse(row('1.3.8'), installed: '1.3.8+5015')?.code, 5016);
    expect(AppRelease.newer('1.10.0', '1.9.9+88'), isTrue);
    expect(AppRelease.newer('1.2.1', '1.3.6+13'), isFalse);
    expect(AppRelease.newer('2.0.0-beta', '1.3.6+13'), isFalse);
  });
  test(
    'reject wrong host, scheme, credentials, path, unverified rows and unsupported desktop',
    () {
      final r = row('1.4.0'), path = r['downloadUrl'];
      for (final url in [
        'https://github.com/ibrahim-17w/netbuilder-ai/releases/tag/v1.4.0',
        '//netbuilder.vercel.app$path',
        'https://netbuilder.vercel.app.evil$path',
        'https://someone@netbuilder.vercel.app$path',
        '$path?next=x',
        '/installers/wrong.apk',
        '$path.exe',
      ]) {
        expect(() => parse({...r, 'downloadUrl': url}), throwsFormatException);
      }
      for (final item in [
        {...r, 'sha256': 'AB' * 32},
        {...r, 'bytes': 0},
        {...r, 'bytes': 268435457},
        {...r, 'versionCode': 0},
        {...r}..remove('sha256'),
        {...r, 'version': '1.4.0/../1.3.8'},
      ]) {
        expect(() => parse(item), throwsFormatException);
      }
      expect(() => parse(r, target: 'windows'), throwsFormatException);
      expect(AppRelease.parse(feed(r), 'windows', '1.3.8+5015'), isNull);
      expect(
        () => AppRelease.parse('bad', 'android', '1.3.8+5015'),
        throwsFormatException,
      );
    },
  );
  test(
    'only current first-party endpoint is used; dismissal leaves manual checks available',
    () async {
      var count = 0, v = '1.4.0';
      final client = MockClient((req) async {
        count++;
        expect(
          req.url.toString(),
          'https://netbuilder.vercel.app/installers/builds.json',
        );
        expect(req.followRedirects, isFalse);
        expect(req.body, isEmpty);
        return http.Response(feed(row(v)), 200);
      });
      Future<AppRelease?> check(bool auto) => UpdateService.check(
        automatic: auto,
        target: 'android',
        client: client,
      );
      expect((await check(true))?.version, v);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(UpdateService.dismissed, 'android:$v+5016');
      expect(await check(true), isNull);
      expect(count, 1);
      expect((await check(false))?.version, v);
      v = '1.5.0';
      await check(false);
      expect((await check(true))?.version, v);
      expect(count, 3);
    },
  );
  test(
    'refuse redirected, oversized and invalid feeds without poisoning previously usable data',
    () async {
      Future<AppRelease?> check(http.Response r, {bool auto = false}) =>
          UpdateService.check(
            automatic: auto,
            target: 'android',
            client: MockClient((_) async => r),
          );
      final good = http.Response(feed(row('1.5.0')), 200);
      await check(good);
      for (final bad in [
        http.Response('', 302, headers: {'location': 'https://example.com/'}),
        http.Response('a' * 8200, 200),
        http.Response('bad', 200),
      ]) {
        await expectLater(check(bad), throwsFormatException);
      }
      expect(
        (await check(http.Response('', 500), auto: true))?.version,
        '1.5.0',
      );
    },
  );
  test(
    'dismissal follows the actual build, not a version name shared by two APKs',
    () async {
      final prior = row('1.5.0', code: 5016);
      final next = row('1.5.0', code: 5017);
      final prefs = await SharedPreferences.getInstance();
      final r = parse(prior)!;
      expect(r.dismissalId, 'android:1.5.0+5016');
      await prefs.setString(UpdateService.dismissed, r.dismissalId);
      Future<AppRelease?> read(Map<String, dynamic> m) async {
        await prefs.remove('updates.firstparty.v2');
        return UpdateService.check(
          automatic: true,
          target: 'android',
          client: MockClient((_) async => http.Response(feed(m), 200)),
        );
      }

      expect(await read(prior), isNull);
      expect((await read(next))?.code, 5017);
      await prefs.setString(UpdateService.dismissed, '1.5.0');
      expect(
        (await read(next))?.code,
        5017,
      ); // old ambiguous records never hide a new build
    },
  );
  testWidgets(
    'explicit save, failed verification, retry, cancellation and dismiss on narrow Android',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel(
        'com.netbuilder.net_builder/verified_updates',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'progress') {
          return {'phase': 'idle', 'received': 0, 'expected': 0};
        }
        expect(call.method, 'save');
        calls++;
        expect(call.arguments['code'], 5016);
        expect(call.arguments.containsKey('url'), isFalse);
        if (calls == 1) throw PlatformException(code: 'update_failed');
        return false;
      });
      try {
        SharedPreferences.setMockInitialValues({
          'updates.firstparty.v2': feed(row('2.0.0')),
          'updates.firstparty.v2.time': DateTime.now().millisecondsSinceEpoch,
        });
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: SizedBox(width: 320, child: UpdateNotice())),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('2.0.0'), findsOneWidget);
        expect(calls, 0);
        await tester.tap(find.text('Save update'));
        await tester.pumpAndSettle();
        expect(find.text('Update not completed'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save update'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.textContaining('Update saved'), findsNothing);
        await tester.tap(find.byTooltip('Dismiss this version'));
        await tester.pumpAndSettle();
        expect(find.text('Save update'), findsNothing);
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
  testWidgets(
    'an active download can pause and resume the same verified build',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel(
        'com.netbuilder.net_builder/verified_updates',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final downloads = <Map<Object?, Object?>>[];
      Completer<bool>? active;
      var pauses = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'save') {
          downloads.add(Map<Object?, Object?>.from(call.arguments as Map));
          active = Completer<bool>();
          return active!.future;
        }
        if (call.method == 'progress') {
          return {'phase': 'download', 'received': 256, 'expected': 1024};
        }
        if (call.method == 'cancel') {
          pauses++;
          active!.complete(false);
          return true;
        }
        throw MissingPluginException();
      });
      try {
        SharedPreferences.setMockInitialValues({
          'updates.firstparty.v2': feed(row('2.0.0')),
          'updates.firstparty.v2.time': DateTime.now().millisecondsSinceEpoch,
        });
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: SizedBox(width: 320, child: UpdateNotice())),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save update'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        expect(find.textContaining('25%'), findsOneWidget);
        await tester.tap(find.text('Pause'));
        await tester.pumpAndSettle();
        expect(find.text('Resume download'), findsOneWidget);
        expect(pauses, 1);

        await tester.tap(find.text('Resume download'));
        await tester.pump();
        expect(downloads, hasLength(2));
        expect(downloads.last, downloads.first);
        active!.complete(false); // Cancelling the Android document picker.
        await tester.pumpAndSettle();
        expect(find.text('Save update'), findsOneWidget);
        expect(find.textContaining('Update saved'), findsNothing);
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
