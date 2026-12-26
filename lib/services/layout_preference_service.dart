import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/network_intent.dart';
import 'layout_intent.dart' show LayoutRequest;
import 'topology_draft_store.dart';

/// Remembers how a user arranged a project's drawing.
///
/// A dragged device used to live only in that plan version: the next plan for
/// the same project started from the auto-layout again, so the user re-did the
/// same tidying every time. This keeps the last saved arrangement per project
/// and lets a later plan inherit the positions of devices it still has.
///
/// Explicit positions in a plan always win over the remembered ones - this is
/// a preference, never an override.
class LayoutPreferenceService {
  const LayoutPreferenceService._();

  static const _key = 'net_builder.layout_preferences.v1';

  /// The user's usual drawing, kept apart from the per-project positions: a
  /// chosen style is a taste, not an arrangement of one lab. A new plan with
  /// no drawing of its own starts from this.
  static const _styleKey = 'net_builder.layout_style.v1';

  static String _style = '';

  /// The drawing this user last chose, or '' when they never chose one.
  static String get preferredStyle => _style;

  /// In-memory copy for synchronous callers (the canvas, the build payload).
  /// Hydrated by [preload] at startup and kept current by [remember].
  static Map<String, Map<String, Offset>> _cache = const {};

  /// SharedPreferences, or null when the platform channel is absent (widget
  /// tests, and any host without the plugin). A preference is a convenience:
  /// a missing store must never break a build or a chat turn.
  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, Map<String, Offset>>> _all() async {
    final prefs = await _prefs();
    if (prefs == null) return {};
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, Offset>>{};
      for (final entry in decoded.entries) {
        if (entry.value is! Map) continue;
        final positions = <String, Offset>{};
        for (final point in (entry.value as Map).entries) {
          if (point.value is! Map) continue;
          final map = point.value as Map;
          final x = (map['x'] as num?)?.toDouble();
          final y = (map['y'] as num?)?.toDouble();
          if (x == null || y == null || !x.isFinite || !y.isFinite) continue;
          positions['${point.key}'] = Offset(x, y);
        }
        if (positions.isNotEmpty) out['${entry.key}'] = positions;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  /// Forgets the in-memory copies. Tests use it: the cache outlives one chat
  /// on purpose, and a widget test starts a fresh app.
  @visibleForTesting
  static void resetForTests() {
    _style = '';
    _cache = const {};
  }

  /// Read everything once so synchronous callers can use it.
  static Future<void> preload() async {
    _cache = await _all();
    final prefs = await _prefs();
    final stored = (prefs?.getString(_styleKey) ?? '').trim().toLowerCase();
    _style = LayoutRequest.allStyles.contains(stored) ? stored : '';
  }

  /// Remember [style] as the user's usual drawing.
  ///
  /// `grouped` is never saved: it parks named devices to one side, so it
  /// depends on the plan that asked for it and means nothing for the next
  /// network. An empty value clears the preference (the Settings action and
  /// the tests use it).
  static Future<void> rememberStyle(String style) async {
    final value = style.trim().toLowerCase();
    if (value.isNotEmpty &&
        (value == 'grouped' || !LayoutRequest.allStyles.contains(value))) {
      return;
    }
    _style = value;
    final prefs = await _prefs();
    await prefs?.setString(_styleKey, value);
  }

  /// [intent] with the remembered drawing stamped on it, when the plan has no
  /// drawing of its own.
  ///
  /// An explicit style already in the notes always wins, and an empty plan is
  /// left alone. The stamp is the same `layout: <style>` note every reader
  /// understands, so the preview, the gallery and the build agree on it.
  static NetworkIntent? withPreferredStyle(NetworkIntent? intent) {
    if (intent == null || intent.nodes.isEmpty) return intent;
    final style = _style;
    if (style.isEmpty) return intent;
    for (final note in intent.notes) {
      if (LayoutRequest.styleFromNote(note).isNotEmpty) return intent;
    }
    return intent.copyWith(
      notes: <String>[...intent.notes, LayoutRequest.noteFor(style)],
    );
  }

  /// The arrangement remembered for [project], or empty.
  static Future<Map<String, Offset>> load(String project) async {
    final name = project.trim();
    if (_cache.containsKey(name)) return _cache[name]!;
    return (await _all())[name] ?? const {};
  }

  /// Replace the remembered arrangement for [project].
  static Future<void> remember(
    String project,
    Map<String, Offset?> layout,
  ) async {
    final name = project.trim();
    if (name.isEmpty) return;
    final positions = <String, Map<String, double>>{
      for (final entry in layout.entries)
        if (entry.value case final Offset point)
          if (point.dx.isFinite && point.dy.isFinite)
            entry.key: {'x': point.dx, 'y': point.dy},
    };
    final prefs = await _prefs();
    final all = await _all();
    if (positions.isEmpty) {
      all.remove(name);
    } else {
      all[name] = {
        for (final entry in positions.entries)
          entry.key: Offset(entry.value['x']!, entry.value['y']!),
      };
    }
    _cache = {for (final entry in all.entries) entry.key: Map.of(entry.value)};
    await prefs?.setString(
      _key,
      jsonEncode({
        for (final entry in all.entries)
          entry.key: {
            for (final point in entry.value.entries)
              point.key: {'x': point.value.dx, 'y': point.value.dy},
          },
      }),
    );
  }

  /// The positions to show for [intent]: its own explicit layout first, then
  /// the remembered arrangement for the devices it still has. Devices with
  /// neither stay absent so the canvas can auto-place them.
  static Future<Map<String, Offset?>> mergeFor(NetworkIntent intent) async {
    final remembered = await load(intent.projectName);
    return _merge(intent, remembered);
  }

  /// [mergeFor] against the in-memory copy, for synchronous callers such as
  /// the build payload. Call [preload] once at startup.
  static Map<String, Offset?> mergeCached(NetworkIntent intent) =>
      _merge(intent, _cache[intent.projectName.trim()] ?? const {});

  static Future<Map<String, Offset?>> mergeScoped(
    NetworkIntent intent,
    String scope,
  ) async {
    final prefs = await _prefs();
    final raw = prefs?.getString(
      'net_builder.layout_scope.v2.${LocalProjectScope.storageKey(scope)}',
    );
    if (raw == null) return _merge(intent, const {});
    final decoded = jsonDecode(raw);
    final positions = <String, Offset>{};
    if (decoded is Map) {
      for (final entry in decoded.entries) {
        final point = entry.value;
        if (point is! Map || point['x'] is! num || point['y'] is! num) continue;
        final x = (point['x'] as num).toDouble();
        final y = (point['y'] as num).toDouble();
        if (x.isFinite && y.isFinite) {
          positions[entry.key.toString()] = Offset(x, y);
        }
      }
    }
    return _merge(intent, positions);
  }

  static Future<void> rememberScoped(
    String scope,
    Map<String, Offset?> positions,
  ) async {
    final prefs = await _prefs();
    if (prefs == null) return;
    final data = {
      for (final e in positions.entries)
        if (e.value case final Offset p)
          if (p.dx.isFinite && p.dy.isFinite) e.key: {'x': p.dx, 'y': p.dy},
    };
    if (!await prefs.setString(
      'net_builder.layout_scope.v2.${LocalProjectScope.storageKey(scope)}',
      jsonEncode(data),
    )) {
      throw StateError('Could not remember the scoped layout.');
    }
  }

  /// The old key has no owner identity. Never load it implicitly.
  static Future<Map<String, Offset?>> legacyCopyCandidate(
    NetworkIntent intent,
  ) async {
    if (intent.layout.isNotEmpty || intent.nodes.isEmpty) return {};
    final positions = await load(intent.projectName);
    final names = intent.nodes.map((e) => e.name).toSet();
    if (positions.length != names.length ||
        !positions.keys.every(names.contains)) {
      return {};
    }
    return Map<String, Offset?>.of(positions);
  }

  static Map<String, Offset?> _merge(
    NetworkIntent intent,
    Map<String, Offset> remembered,
  ) {
    final explicit = <String, Offset?>{
      for (final entry in intent.layout.entries) entry.key: entry.value,
    };
    if (remembered.isEmpty) return explicit;
    final names = {for (final node in intent.nodes) node.name};
    return <String, Offset?>{
      ...explicit,
      for (final entry in remembered.entries)
        if (names.contains(entry.key) && !explicit.containsKey(entry.key))
          entry.key: entry.value,
    };
  }
}
