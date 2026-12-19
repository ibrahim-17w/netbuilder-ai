import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/services/update_service.dart';
import 'package:net_builder/widgets/update_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

String feed(String version, {String platform = 'windows'}) => jsonEncode({
  'builds': {
    platform: {
      'version': version,
      'url':
          'https://github.com/ibrahim-17w/netbuilder-ai/releases/tag/v${Uri.encodeComponent(version)}',
    },
  },
});

void main() {
  test('Android split codes share a release tag across architectures', () {
    for (final code in [13, 1013, 2013, 4013]) {
      final installed = '1.3.6+$code';
      expect(
        AppRelease.parse(
          feed('1.3.6+14', platform: 'android'),
          'android',
          installed,
        ),
        isNotNull,
      );
      expect(
        AppRelease.parse(
          feed('1.3.6+13', platform: 'android'),
          'android',
          installed,
        ),
        isNull,
      );
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('compare numeric segments and optional builds without downgrades', () {
    expect(AppRelease.newer('1.10.0', '1.9.9+88'), isTrue);
    expect(AppRelease.newer('1.3.6+14', '1.3.6+13'), isTrue);
    expect(AppRelease.newer('1.3.6', '1.3.6+13'), isFalse);
    expect(AppRelease.newer('1.3.6+13', '1.3.6+13'), isFalse);
    expect(AppRelease.newer('2.0.0-beta', '1.3.6+13'), isFalse);
    expect(AppRelease.newer('1.2.1', '1.3.6+13'), isFalse);
  });
  test('platform specific, empty, malformed and foreign releases', () {
    expect(
      AppRelease.parse(feed('1.4.0+20'), 'windows', '1.3.6+13')?.version,
      '1.4.0+20',
    );
    expect(AppRelease.parse(feed('1.4.0'), 'android', '1.3.6+13'), isNull);
    expect(AppRelease.parse('{"builds":{}}', 'windows', '1.3.6'), isNull);
    expect(
      () => AppRelease.parse(
        feed('2.0.0').replaceAll('github.com', 'other.example'),
        'windows',
        '1.3.6',
      ),
      throwsFormatException,
    );
    expect(
      () => AppRelease.parse('bad', 'windows', '1.3.6'),
      throwsFormatException,
    );
  });
  test('cache and dismissal apply to automatic checks only', () async {
    var count = 0;
    var version = '1.4.0';
    final client = MockClient((req) async {
      count++;
      expect(req.url, UpdateService.endpoint);
      expect(req.body, isEmpty);
      return http.Response(feed(version, platform: 'android'), 200);
    });
    Future<AppRelease?> check(bool auto) =>
        UpdateService.check(automatic: auto, target: 'android', client: client);
    expect((await check(true))?.version, '1.4.0');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UpdateService.dismissed, '1.4.0');
    expect(await check(true), isNull);
    expect(count, 1);
    expect((await check(false))?.version, '1.4.0');
    version = '1.5.0';
    await check(false);
    expect((await check(true))?.version, '1.5.0');
    expect(count, 3);
  });
  testWidgets(
    'an update can be dismissed on a narrow screen',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'updates.feed.v1': feed('2.0.0'),
        'updates.feed.v1.time': DateTime.now().millisecondsSinceEpoch,
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SizedBox(width: 320, child: UpdateNotice())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2.0.0'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss this version'));
      await tester.pumpAndSettle();
      expect(find.text('View release'), findsNothing);
    },
    skip: UpdateService.platform != 'windows',
  );
}
