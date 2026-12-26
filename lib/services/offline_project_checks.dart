import 'dart:convert';

import '../models/network_intent.dart';
import 'project_checks.dart';
import 'modeled_check_details.dart';
import 'plan_field_evidence.dart';
import 'topology_reasoner.dart';

enum ModeledCheckOutcome { matches, differs, notEvaluated }

class OfflineCheckRun {
  final String revision;
  final DateTime? recordedAt;
  final Map<String, ModeledCheckOutcome> outcomes;
  final Set<String> changed;
  final Map<String, String> fields;

  List<String> staleReasons(NetworkIntent plan) => revision == plan.revision
      ? const []
      : PlanFieldEvidence.differences(fields, plan);

  const OfflineCheckRun({
    required this.revision,
    this.recordedAt,
    required this.outcomes,
    this.changed = const {},
    this.fields = const {},
  });

  factory OfflineCheckRun.fromJson(Map<String, dynamic> json) {
    final revision = json['revision'];
    final raw = json['outcomes'];
    final recordedAt = json['recordedAt'];
    final changes = json['changed'];
    final fields = json['fields'];
    if (revision is! String || raw is! Map || raw.length > 40) {
      throw const FormatException('Invalid offline history');
    }
    final outcomes = <String, ModeledCheckOutcome>{};
    for (final entry in raw.entries) {
      final outcome = ModeledCheckOutcome.values
          .where((v) => v.name == entry.value)
          .firstOrNull;
      if (entry.key is! String || outcome == null) {
        throw const FormatException('Invalid offline outcome');
      }
      outcomes[entry.key as String] = outcome;
    }
    return OfflineCheckRun(
      revision: revision,
      recordedAt: recordedAt is String
          ? DateTime.tryParse(recordedAt)?.toUtc()
          : null,
      outcomes: outcomes,
      fields: fields is Map && fields.length <= 160
          ? {
              for (final e in fields.entries)
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
            }
          : const {},
      changed: changes is List
          ? changes.whereType<String>().where(outcomes.containsKey).toSet()
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
    'revision': revision,
    if (recordedAt != null) 'recordedAt': recordedAt!.toIso8601String(),
    'outcomes': {for (final e in outcomes.entries) e.key: e.value.name},
    'changed': changed.toList(),
    if (fields.isNotEmpty) 'fields': fields,
  };
}

/// Reads only the saved local plan; never calls the native verifier.
class OfflineProjectChecks {
  final ProjectChecks store;
  final DateTime Function()? clock;
  static const maxRuns = 24;
  static const _maxBytes = 192000;

  const OfflineProjectChecks(this.store, {this.clock});

  String get _key => '${ProjectChecks.storageKey(store.project)}:offline-v1';

  Future<OfflineCheckRun?> load() async => (await history()).firstOrNull;

  /// Newest first. Legacy single runs remain readable with no invented time.
  Future<List<OfflineCheckRun>> history() async {
    final raw = await store.memory.readPref(_key);
    if (raw == null || raw.length > _maxBytes) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const [];
      if (decoded.containsKey('outcomes')) {
        return [OfflineCheckRun.fromJson(decoded)];
      }
      final runs = decoded['runs'];
      if (decoded['schema'] != 2 || runs is! List || runs.length > maxRuns) {
        return const [];
      }
      return [
        for (final run in runs)
          if (run is Map<String, dynamic>) OfflineCheckRun.fromJson(run),
      ];
    } on FormatException {
      return const [];
    }
  }

  static ModeledCheckOutcome evaluate(ProjectCheck row, NetworkIntent plan) {
    if (row.isNamed) {
      final details = ModeledCheckDetails.inspect(
        plan,
        kind: row.kind,
        device: row.source,
        subject: row.destination,
        allow: row.allow,
        expectedPort: row.expectedPort,
      );
      return switch (details.matches) {
        true => ModeledCheckOutcome.matches,
        false => ModeledCheckOutcome.differs,
        null => ModeledCheckOutcome.notEvaluated,
      };
    }
    if (row.kind != 'ping' ||
        row.source == row.destination ||
        plan.nodes.where((n) => n.name == row.source).length != 1 ||
        plan.nodes.where((n) => n.name == row.destination).length != 1) {
      return ModeledCheckOutcome.notEvaluated;
    }
    final result = TopologyReasoner.explain(
      plan: plan,
      from: row.source,
      to: row.destination,
      target: '',
    ).reachable;
    if (result == null) return ModeledCheckOutcome.notEvaluated;
    return result == row.allow
        ? ModeledCheckOutcome.matches
        : ModeledCheckOutcome.differs;
  }

  Future<OfflineCheckRun> run(
    NetworkIntent plan,
    List<ProjectCheck> checks,
  ) async {
    if (!store.memory.ready) throw StateError('Local checks unavailable');
    if (checks.length > 40) throw ArgumentError('Too many checks');
    final priorRuns = await history();
    final previous = priorRuns.firstOrNull;
    final outcomes = {for (final row in checks) row.id: evaluate(row, plan)};
    final changed = <String>{};
    if (previous != null) {
      for (final entry in outcomes.entries) {
        final old = previous.outcomes[entry.key];
        if (previous.revision == plan.revision) {
          if (old == entry.value && previous.changed.contains(entry.key)) {
            changed.add(entry.key);
          }
        } else if (old != null && old != entry.value) {
          changed.add(entry.key);
        }
      }
    }
    final result = OfflineCheckRun(
      revision: plan.revision,
      recordedAt: (clock?.call() ?? DateTime.now()).toUtc(),
      outcomes: outcomes,
      changed: changed,
      fields: PlanFieldEvidence.capture(plan),
    );
    final records = [result, ...priorRuns.take(maxRuns - 1)];
    String encode() => jsonEncode({
      'schema': 2,
      'runs': [for (final run in records) run.toJson()],
    });
    var encoded = encode();
    while (encoded.length > _maxBytes && records.length > 1) {
      records.removeLast();
      encoded = encode();
    }
    if (encoded.length > _maxBytes) {
      throw StateError('Check history is too large');
    }
    await store.memory.setPref(_key, encoded);
    return result;
  }
}
