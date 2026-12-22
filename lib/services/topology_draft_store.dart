import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/build_record.dart';
import '../models/network_intent.dart';

/// Storage scopes are not display names. Legacy records with ambiguous keys
/// stay tied to their row rather than guessing which similarly named lab owns
/// an old layout.
abstract final class LocalProjectScope {
  static const blankCanvas = 'scratch:primary';
  static String conversation(String id) => 'chat:' + id;

  static String? record(BuildRecord? record) {
    if (record == null) return null;
    final key = record.projectKey.trim();
    if (key.startsWith('nb-project:') ||
        RegExp(
          r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$',
          caseSensitive: false,
        ).hasMatch(key)) {
      return 'project:' + key;
    }
    final id = record.id;
    return id == null ? null : 'build-row:' + id.toString();
  }

  static String storageKey(String scope) =>
      base64Url.encode(utf8.encode(scope));
}

enum DraftWrite { saved, sensitiveOrLarge, differentBase }

enum RecoveryScope { scratch, project, conversation, legacyProject, copy }

class TopologyRecoveryEntry {
  final String scope;
  final RecoveryScope kind;
  final DateTime? savedAt;
  final bool isDraft;
  final String base;
  final NetworkIntent plan;
  final String _raw;
  const TopologyRecoveryEntry._(
    this.scope,
    this.kind,
    this.savedAt,
    this.isDraft,
    this.base,
    this.plan,
    this._raw,
  );

  bool get isCopy => kind == RecoveryScope.copy;
  bool get canOpenCopy => isCopy && !isDraft;
}

class TopologyDraftStore {
  static const limit = 256 * 1024;
  static const _draftPrefix = 'net_builder.topology.v1.draft.';
  static const _savedPrefix = 'net_builder.topology.v1.saved.';
  static const _copyPrefix = 'recovery:';
  static const recoveryListLimit = 30;
  static String _key(String scope, bool committed) =>
      'net_builder.topology.v1.' +
      (committed ? 'saved.' : 'draft.') +
      LocalProjectScope.storageKey(scope);

  Future<NetworkIntent?> read(
    String scope,
    String base, {
    bool committed = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(scope, committed));
    final data = _decode(raw);
    if (data == null || data['base'] != base) return null;
    return _safePlan(data);
  }

  Future<DraftWrite> write(
    String scope,
    String base,
    NetworkIntent plan, {
    bool committed = false,
  }) async {
    final portable = plan.toJson(includeSecrets: false);
    // Never write a lossy restoration: a recovery copy without the credentials
    // that were present in memory would silently change the plan on reopen.
    if (!_safeSnapshot(plan, portable)) {
      return DraftWrite.sensitiveOrLarge;
    }
    final raw = jsonEncode({
      'v': 1,
      'base': base,
      'at_ms': DateTime.now().millisecondsSinceEpoch,
      'plan': portable,
    });
    if (raw.length > limit) return DraftWrite.sensitiveOrLarge;
    final prefs = await SharedPreferences.getInstance();
    final key = _key(scope, committed);
    final existing = _decode(prefs.getString(key));
    if (!committed && existing != null && existing['base'] != base) {
      return DraftWrite.differentBase;
    }
    if (!await prefs.setString(key, raw))
      throw StateError('Local topology storage unavailable.');
    return DraftWrite.saved;
  }

  Future<void> discard(String scope, String base) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _key(scope, false);
    if (_decode(prefs.getString(key))?['base'] != base) return;
    if (!await prefs.remove(key))
      throw StateError('Could not discard the local draft.');
  }

  /// Lists real draft slots plus committed recovery copies, never transcripts,
  /// packet files, credentials, or unrelated SharedPreferences.
  Future<List<TopologyRecoveryEntry>> listRecovery() async {
    final prefs = await SharedPreferences.getInstance();
    final entries = <TopologyRecoveryEntry>[];
    for (final key in prefs.getKeys()) {
      final draft = key.startsWith(_draftPrefix);
      final saved = key.startsWith(_savedPrefix);
      if (!draft && !saved) continue;
      final scope = _decodeScope(
        key.substring(draft ? _draftPrefix.length : _savedPrefix.length),
      );
      if (scope == null) continue;
      final kind = _scopeKind(scope);
      if (kind == null || (saved && kind != RecoveryScope.copy)) continue;
      final value = prefs.get(key);
      final raw = value is String ? value : null;
      final decoded = _decode(raw);
      final plan = _safePlan(decoded);
      if (decoded == null || plan == null || raw == null) continue;
      final timestamp = decoded['at_ms'];
      final at = timestamp is int && timestamp > 0 && timestamp < 32503680000000
          ? DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true)
          : null;
      entries.add(
        TopologyRecoveryEntry._(
          scope,
          kind,
          at,
          draft,
          decoded['base'] as String,
          plan,
          raw,
        ),
      );
    }
    entries.sort((a, b) {
      final left = a.savedAt?.millisecondsSinceEpoch ?? 0;
      final right = b.savedAt?.millisecondsSinceEpoch ?? 0;
      final recent = right.compareTo(left);
      return recent != 0 ? recent : a.scope.compareTo(b.scope);
    });
    return List.unmodifiable(entries.take(recoveryListLimit));
  }

  /// Writes a new independent scope only. If the selected autosave changed
  /// while the naming dialog was open, ask the caller to refresh instead of
  /// quietly restoring a different version.
  Future<TopologyRecoveryEntry?> restoreAsCopy(
    TopologyRecoveryEntry source,
    String requestedName,
  ) async {
    final name = requestedName.trim();
    if (name.isEmpty ||
        name.length > 80 ||
        name == source.plan.projectName.trim() ||
        NetworkIntent.redactSecrets(name) != name) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_key(source.scope, !source.isDraft));
    final raw = value is String ? value : null;
    if (raw == null || raw != source._raw) return null;
    final current = _safePlan(_decode(raw));
    if (current == null) return null;
    return saveRecoveryCopy(current, name);
  }

  /// Saves the exact immutable failed-save snapshot in a separate recovery
  /// slot. This does not depend on the primary project's SQLite write.
  Future<TopologyRecoveryEntry?> saveRecoveryCopy(
    NetworkIntent source,
    String requestedName,
  ) async {
    final name = requestedName.trim();
    if (name.isEmpty ||
        name.length > 80 ||
        name == source.projectName.trim() ||
        NetworkIntent.redactSecrets(name) != name) {
      return null;
    }
    final prefs = await SharedPreferences.getInstance();
    final plan = source.copyWith(projectName: name);
    String scope;
    do {
      scope = _copyPrefix + const Uuid().v4();
    } while (prefs.containsKey(_key(scope, true)) ||
        prefs.containsKey(_key(scope, false)));
    if (await write(scope, plan.buildRevision, plan, committed: true) !=
        DraftWrite.saved) {
      return null;
    }
    final copyRaw = prefs.getString(_key(scope, true));
    if (copyRaw == null) return null;
    return TopologyRecoveryEntry._(
      scope,
      RecoveryScope.copy,
      DateTime.now().toUtc(),
      false,
      plan.buildRevision,
      plan,
      copyRaw,
    );
  }

  static RecoveryScope? _scopeKind(String scope) {
    if (scope.startsWith(_copyPrefix)) return RecoveryScope.copy;
    if (scope.startsWith('scratch:')) return RecoveryScope.scratch;
    if (scope.startsWith('project:')) return RecoveryScope.project;
    if (scope.startsWith('chat:')) return RecoveryScope.conversation;
    if (scope.startsWith('build-row:')) return RecoveryScope.legacyProject;
    return null;
  }

  static String? _decodeScope(String encoded) {
    if (encoded.isEmpty || encoded.length > 1024) return null;
    try {
      return utf8.decode(base64Url.decode(encoded));
    } on FormatException {
      return null;
    }
  }

  static bool _safeSnapshot(NetworkIntent plan, Map<String, dynamic> portable) {
    return _sameStructure(portable, plan.toJson()) &&
        NetworkIntent.redactSecrets(plan.projectName) == plan.projectName;
  }

  static NetworkIntent? _safePlan(Map<String, dynamic>? data) {
    final raw = data?['plan'];
    if (raw is! Map<String, dynamic> || data?['base'] is! String) return null;
    try {
      final plan = NetworkIntent.fromJson(raw);
      return _safeSnapshot(plan, plan.toJson(includeSecrets: false))
          ? plan
          : null;
    } catch (_) {
      return null; // malformed local records are not recovery candidates
    }
  }

  static bool _sameStructure(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every(
            (key) => b.containsKey(key) && _sameStructure(a[key], b[key]),
          );
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameStructure(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  static Map<String, dynamic>? _decode(String? raw) {
    if (raw == null || raw.length > limit) return null;
    try {
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> && json['v'] == 1 ? json : null;
    } on FormatException {
      return null;
    }
  }
}
