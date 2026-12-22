import 'package:flutter/services.dart';

typedef PktStorageRead = Future<({int available, bool writable})?> Function();

enum PktStorageState { ready, insufficient, unknown }

typedef PktStorageReview = ({
  PktStorageState state,
  int requiredBytes,
  int? available,
});

abstract final class PktStoragePreflight {
  static const _channel = MethodChannel(
    'com.netbuilder.net_builder/incoming_files',
  );
  static const workspaceReserve = 8 * 1024 * 1024;

  static Future<({int available, bool writable})?> readAndroid() async {
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'getExportWorkspace',
    );
    if (raw == null || raw['available'] is! int || raw['writable'] is! bool) {
      return null;
    }
    return (
      available: raw['available']! as int,
      writable: raw['writable']! as bool,
    );
  }

  /// App-owned writable staging, not the user-selected Android document
  /// provider. Keep reserve for the file copy, optional manifest and scratch.
  static Future<PktStorageReview> review({
    required int payloadBytes,
    required int companionBytes,
    PktStorageRead read = readAndroid,
  }) async {
    if (payloadBytes <= 0 ||
        companionBytes < 0 ||
        payloadBytes > 80 * 1024 * 1024 ||
        companionBytes > 8 * 1024 * 1024) {
      return (
        state: PktStorageState.unknown,
        requiredBytes: 0,
        available: null,
      );
    }
    final required = (payloadBytes + companionBytes) * 2 + workspaceReserve;
    try {
      final workspace = await read();
      if (workspace == null || !workspace.writable || workspace.available < 0) {
        return (
          state: PktStorageState.unknown,
          requiredBytes: required,
          available: null,
        );
      }
      return (
        state: workspace.available < required
            ? PktStorageState.insufficient
            : PktStorageState.ready,
        requiredBytes: required,
        available: workspace.available,
      );
    } catch (_) {
      return (
        state: PktStorageState.unknown,
        requiredBytes: required,
        available: null,
      );
    }
  }

  static String message(PktStorageReview result) {
    String mib(int bytes) =>
        '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
    return switch (result.state) {
      PktStorageState.ready =>
        'Android workspace: ${mib(result.available!)} available; budget ${mib(result.requiredBytes)}. The selected destination has not been checked.',
      PktStorageState.insufficient =>
        'Not enough space in the Android app workspace (${mib(result.available!)} available; budget ${mib(result.requiredBytes)}). Free space and retry. The original is unchanged.',
      PktStorageState.unknown =>
        'Could not confirm writable Android workspace capacity. The export did not start; the original is unchanged.',
    };
  }
}
