import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/feedback_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal in-memory secure storage: the settings under test here are
/// plain preferences, so reads just miss and writes just land.
class _FakeStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values[key] = value ?? '';
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values.remove(key);
}

void main() {
  group('crash-report opt-in', () {
    test('the switch defaults to off and survives a restart', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final first = SettingsService(secure: _FakeStorage());
      await first.load();
      expect(first.shareDiagnostics, isFalse);

      await first.setShareDiagnostics(true);

      final afterRestart = SettingsService(secure: _FakeStorage());
      await afterRestart.load();
      expect(afterRestart.shareDiagnostics, isTrue);
    });
  });

  group('FeedbackService queue', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('netbuilder_feedback_');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('queues nothing while the user has not opted in', () async {
      var optedIn = false;
      final service = FeedbackService.forTesting(
        directory: dir,
        enabled: () => optedIn,
      );

      expect(await service.queue('uncaught', StateError('boom')), isFalse);
      expect(await service.pendingCount(), 0);
      expect(await dir.list().toList(), isEmpty);
    });

    test('queues a redacted report once opted in', () async {
      final service = FeedbackService.forTesting(
        directory: dir,
        enabled: () => true,
      );

      expect(
        await service.queue(
          'flutter',
          'failed with password=hunter2secret and token abcdefghij',
          stack: StackTrace.current,
        ),
        isTrue,
      );
      expect(await service.pendingCount(), 1);

      final contents = await service.queueFile().then((f) => f.readAsString());
      expect(contents, contains('"kind":"flutter"'));
      expect(contents, isNot(contains('hunter2secret')));
    });

    test('turning the switch off stops queueing immediately', () async {
      var optedIn = true;
      final service = FeedbackService.forTesting(
        directory: dir,
        enabled: () => optedIn,
      );
      expect(await service.queue('uncaught', StateError('one')), isTrue);

      optedIn = false;
      expect(await service.queue('uncaught', StateError('two')), isFalse);
      expect(await service.pendingCount(), 1);
    });

    test('clear drops every queued report', () async {
      final service = FeedbackService.forTesting(
        directory: dir,
        enabled: () => true,
      );
      await service.queue('uncaught', StateError('one'));
      await service.queue('uncaught', StateError('two'));
      expect(await service.pendingCount(), 2);

      await service.clear();
      expect(await service.pendingCount(), 0);
    });

    test('the byte cap keeps the newest reports, not the oldest', () async {
      final service = FeedbackService.forTesting(
        directory: dir,
        enabled: () => true,
        maxBytes: 400,
      );
      for (var i = 0; i < 12; i++) {
        await service.queue('uncaught', StateError('failure number $i'));
      }

      final contents = await service.queueFile().then((f) => f.readAsString());
      expect(contents.length, lessThanOrEqualTo(400 + 200));
      expect(contents, contains('failure number 11'));
      expect(contents, isNot(contains('failure number 0\n')));
      expect(await service.pendingCount(), greaterThan(0));
    });
  });
}
