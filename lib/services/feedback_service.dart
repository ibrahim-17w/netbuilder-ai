import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'credential_redaction.dart';

/// The opt-in crash-report queue: the one place a crash may be kept in a
/// form meant to leave the device.
///
/// Off by default, in the strong sense: unless [enabled] says the user
/// turned sharing on in Settings, [queue] is a no-op and no file is created.
/// When on, each crash is appended - redacted through
/// [CredentialRedaction], the same choke point as the app log - as one JSON
/// line. Nothing is ever sent from here: there is no NetBuilder server to
/// send to. The queue exists so a tester who opted in can open Settings,
/// see how many reports are waiting, and share the file themselves through
/// the system share sheet, or clear it unread.
class FeedbackService {
  FeedbackService._({
    Directory? directory,
    this._enabled,
    this._maxBytes = 256 * 1024,
  }) : _directoryOverride = directory;

  /// A test instance with its own directory and its own opt-in switch.
  @visibleForTesting
  factory FeedbackService.forTesting({
    required Directory directory,
    required bool Function() enabled,
    int maxBytes = 256 * 1024,
  }) => FeedbackService._(
    directory: directory,
    enabled: enabled,
    maxBytes: maxBytes,
  );

  static final FeedbackService instance = FeedbackService._();

  static const _fileName = 'feedback_queue.jsonl';

  final Directory? _directoryOverride;
  final int _maxBytes;
  Future<void> _writes = Future<void>.value();

  /// Whether the user opted in. The app bootstrap sets this from
  /// `SettingsService.shareDiagnostics` once, and the getter is re-read on
  /// every crash, so flipping the Settings switch takes effect immediately
  /// - including turning the queue off again mid-session.
  bool Function()? _enabled;

  set enabled(bool Function() value) => _enabled = value;

  bool get _optedIn {
    try {
      return _enabled?.call() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Keep one crash for the user to share later. Returns true when the
  /// report was queued. When the user has not opted in this writes nothing
  /// and returns false - the always-local app log in [AppDiagnostics] is
  /// unaffected either way.
  Future<bool> queue(String kind, Object error, {StackTrace? stack}) {
    if (!_optedIn) return Future<bool>.value(false);
    final done = _writes.then((_) => _append(kind, error, stack));
    _writes = done.then((_) {});
    return done;
  }

  Future<bool> _append(String kind, Object error, StackTrace? stack) async {
    try {
      final file = await _queueFile(create: true);
      var version = '';
      try {
        version = AppVersion.full;
      } catch (_) {
        version = '';
      }
      final entry = {
        'v': 1,
        'ts': DateTime.now().toUtc().toIso8601String(),
        'kind': kind,
        'app': version,
        'error': _clip(CredentialRedaction.redact('$error'), 16 * 1024),
        'stack': stack == null
            ? ''
            : _clip(CredentialRedaction.redact('$stack'), 24 * 1024),
      };
      await file.writeAsString(
        '${jsonEncode(entry)}\n',
        mode: FileMode.append,
        flush: true,
      );
      await _trimToNewest(file);
      return true;
    } catch (_) {
      // Queuing a report must never become a second failure.
      return false;
    }
  }

  /// How many reports are waiting to be shared. Zero when the queue file
  /// does not exist yet - which is also the state until the user opts in
  /// and a crash actually happens.
  Future<int> pendingCount() async {
    await _writes;
    try {
      final file = await _queueFile(create: false);
      if (!await file.exists()) return 0;
      final lines = await file.readAsLines();
      return lines.where((line) => line.trim().isNotEmpty).length;
    } catch (_) {
      return 0;
    }
  }

  /// The queue file, for the Settings share action. Created empty when
  /// there is nothing queued yet so the share target always exists.
  Future<File> queueFile() => _queueFile(create: true);

  /// Drop every queued report. Settings offers this next to the share
  /// action: opting in is not a one-way door.
  Future<void> clear() async {
    await _writes;
    try {
      final file = await _queueFile(create: false);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Keep the newest lines within the byte cap, dropping the oldest first.
  /// A crash loop must not be able to grow the queue without bound.
  Future<void> _trimToNewest(File file) async {
    if (!await file.exists()) return;
    if (await file.length() <= _maxBytes) return;
    final lines = await file.readAsLines();
    final kept = <String>[];
    var bytes = 0;
    for (final line in lines.reversed) {
      final size = utf8.encode(line).length + 1;
      if (kept.isNotEmpty && bytes + size > _maxBytes) break;
      kept.add(line);
      bytes += size;
    }
    await file.writeAsString('${kept.reversed.join('\n')}\n', flush: true);
  }

  Future<File> _queueFile({required bool create}) async {
    final directory = _directoryOverride ?? await _defaultDirectory();
    if (create) await directory.create(recursive: true);
    return File(p.join(directory.path, _fileName));
  }

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'netbuilder', 'feedback'));
  }

  static String _clip(String text, int maxLength) =>
      text.length <= maxLength ? text : '${text.substring(0, maxLength)}...';
}
