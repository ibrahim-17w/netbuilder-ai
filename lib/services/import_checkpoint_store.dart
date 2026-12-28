import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// One local marker, not a resumable file handle. No filenames, paths,
/// file contents, hostnames, credentials or free-form parser logs are stored.
enum ImportReadStep { reading, parsing, reviewing }

class ImportReadCheckpoint {
  const ImportReadCheckpoint(this.id, this.step);
  final String id;
  final ImportReadStep step;

  String get description => switch (step) {
    ImportReadStep.reading => 'reading the selected file',
    ImportReadStep.parsing => 'inspecting the inventory',
    ImportReadStep.reviewing => 'reviewing the draft',
  };
}

class ImportCheckpointStore {
  static const key = 'netbuilder.local_import_marker.v1';
  static final instance = ImportCheckpointStore();
  Future<void> _writes = Future.value();
  int _sequence = 0;
  String? _liveId;
  Future<T> _serialized<T>(Future<T> Function(SharedPreferences) action) {
    final result = _writes.then(
      (_) async => action(await SharedPreferences.getInstance()),
    );
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  ImportReadCheckpoint? _read(SharedPreferences p) {
    try {
      final raw = p.getString(key);
      if (raw == null) return null;
      final m = jsonDecode(raw);
      if (m is! Map || m['id'] is! String || m['step'] is! String) return null;
      return ImportReadCheckpoint(
        m['id'] as String,
        ImportReadStep.values.byName(m['step'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  Future<ImportReadCheckpoint?> load() async {
    try {
      return await _serialized(_readAsync);
    } catch (_) {
      return null;
    }
  }

  Future<ImportReadCheckpoint?> loadInterrupted() async {
    final stored = await load();
    return stored?.id == _liveId ? null : stored;
  }

  Future<ImportReadCheckpoint?> _readAsync(SharedPreferences p) async =>
      _read(p);
  Future<ImportReadCheckpoint> begin() async {
    final c = ImportReadCheckpoint(
      '${DateTime.now().microsecondsSinceEpoch}-${++_sequence}',
      ImportReadStep.reading,
    );
    _liveId = c.id;
    try {
      await _serialized(
        (p) => p.setString(key, jsonEncode({'id': c.id, 'step': c.step.name})),
      );
    } catch (_) {}
    return c;
  }

  Future<void> setStep(ImportReadCheckpoint c, ImportReadStep s) async {
    try {
      await _serialized((p) async {
        if (_read(p)?.id == c.id) {
          await p.setString(key, jsonEncode({'id': c.id, 'step': s.name}));
        }
      });
    } catch (_) {}
  }

  Future<void> finish(ImportReadCheckpoint c) async {
    try {
      await _serialized((p) async {
        if (_read(p)?.id == c.id) await p.remove(key);
      });
    } catch (_) {
    } finally {
      if (_liveId == c.id) _liveId = null;
    }
  }
}
