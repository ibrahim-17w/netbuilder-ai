import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/network_intent.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';
import 'topology_draft_store.dart';

enum DesignSlot { a, b }

/// Local, manually saved design comparison data; not an executable plan.
class DesignSnapshot {
  final NetworkIntent plan;
  final DateTime capturedAt;
  final String sourceRevision;

  const DesignSnapshot._(this.plan, this.capturedAt, this.sourceRevision);

  factory DesignSnapshot.capture(NetworkIntent plan, {DateTime? now}) {
    // Keep structural input the local reasoner reads but strip credentials,
    // planner prose, prior user wording, prompts and artifact metadata.
    final data = plan.toJson(includeSecrets: false)
      ..remove('notes')
      ..remove('assumptions')
      ..remove('questions')
      ..remove('prompts')
      ..remove('layout')
      ..remove('planningSource');
    return DesignSnapshot._(
      NetworkIntent.fromJson(data),
      (now ?? DateTime.now()).toUtc(),
      plan.revision,
    );
  }

  static const _maxCharacters = 1024 * 1024;

  Map<String, dynamic> _data() => plan.toJson(includeSecrets: false)
    ..remove('notes')
    ..remove('assumptions')
    ..remove('questions')
    ..remove('prompts')
    ..remove('layout')
    ..remove('planningSource');

  String encode() {
    final encoded = jsonEncode({
      'version': 1,
      'capturedAt': capturedAt.toIso8601String(),
      'sourceRevision': sourceRevision,
      'plan': _data(),
    });
    if (encoded.length > _maxCharacters) {
      throw const FormatException('Design exceeds the local snapshot limit.');
    }
    return encoded;
  }

  factory DesignSnapshot.decode(String encoded) {
    if (encoded.length > _maxCharacters) {
      throw const FormatException('Design exceeds the local snapshot limit.');
    }
    final json = jsonDecode(encoded) as Map<String, dynamic>;
    if (json['version'] != 1)
      throw const FormatException('Unknown design version.');
    return DesignSnapshot._(
      NetworkIntent.fromJson(json['plan'] as Map<String, dynamic>),
      DateTime.parse(json['capturedAt'] as String),
      json['sourceRevision'] as String,
    );
  }
}

/// A deliberately separate, opt-in notebook: no chat revision is touched.
class DesignComparisonStore {
  DesignComparisonStore({this.scope});
  final String? scope;

  String _storageKey(DesignSlot slot) => scope == null
      ? key(slot)
      : 'local_design_comparison_v2.' +
            LocalProjectScope.storageKey(scope!) +
            '.' +
            slot.name;

  static String key(DesignSlot slot) =>
      'local_design_comparison_v1_' + slot.name;

  /// Old comparison slots were device-wide. Do not show them as part of a
  /// project without an exact revision match and an explicit copy action.
  Future<DesignSnapshot?> legacyMatch(
    DesignSlot slot,
    NetworkIntent current,
  ) async {
    if (scope == null) return null;
    final old = await DesignComparisonStore().read(slot);
    if (old == null ||
        old.plan.projectName != current.projectName ||
        old.sourceRevision != current.revision)
      return null;
    return old;
  }

  Future<DesignSnapshot?> read(DesignSlot slot) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_storageKey(slot));
    return encoded == null ? null : DesignSnapshot.decode(encoded);
  }

  Future<void> save(DesignSlot slot, DesignSnapshot value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_storageKey(slot), value.encode())) {
      throw StateError('Could not save a comparison snapshot.');
    }
  }

  Future<void> clear(DesignSlot slot) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.remove(_storageKey(slot))) {
      throw StateError('Could not clear a comparison snapshot.');
    }
  }
}

class DesignMetrics {
  final int deviceCount;
  final int cableCount;
  final Map<String, int> countsByKind;
  final int ipv4Rows;
  final int uniqueIpv4Addresses;
  final int uniqueIpv4Subnets;
  final int ipv4RowsNotParsed;
  final String routing;

  DesignMetrics._(
    this.deviceCount,
    this.cableCount,
    this.countsByKind,
    this.ipv4Rows,
    this.uniqueIpv4Addresses,
    this.uniqueIpv4Subnets,
    this.ipv4RowsNotParsed,
    this.routing,
  );

  factory DesignMetrics.read(NetworkIntent plan) {
    final byKind = <String, int>{};
    for (final device in plan.nodes) {
      byKind.update(device.type, (n) => n + 1, ifAbsent: () => 1);
    }
    final addresses = <int>{};
    final subnets = <String>{};
    var rows = 0;
    var invalid = 0;
    for (final row in plan.addressing) {
      if (row.ipCidr.trim().isEmpty) continue;
      rows++;
      final address = NetworkTools.parseCidr(row.ipCidr);
      final subnet = NetworkTools.subnet(row.ipCidr);
      if (address == null || subnet == null) {
        invalid++;
        continue;
      }
      addresses.add(address.$1);
      subnets.add('${subnet.network}/${subnet.prefix}');
    }
    return DesignMetrics._(
      plan.nodes.length,
      plan.links.length,
      Map.unmodifiable(byKind),
      rows,
      addresses.length,
      subnets.length,
      invalid,
      plan.routing,
    );
  }
}

enum DesignPathStatus { modeledPass, modeledBlock, unknown, missingEndpoint }

typedef DesignPath = ({DesignPathStatus status, String detail});

abstract final class DesignComparison {
  /// Use only exact names in each alternative, never a fuzzy fallback that
  /// would accidentally test a different device after a design change.
  static DesignPath path(NetworkIntent plan, String from, String to) {
    final names = plan.nodes.map((e) => e.name).toSet();
    if (!names.contains(from) || !names.contains(to)) {
      return (
        status: DesignPathStatus.missingEndpoint,
        detail: [
          if (!names.contains(from)) from,
          if (!names.contains(to)) to,
        ].join(', '),
      );
    }
    final result = TopologyReasoner.explain(
      plan: plan,
      from: from,
      to: to,
      target: 'Local design comparison',
    );
    return (
      status: switch (result.reachable) {
        true => DesignPathStatus.modeledPass,
        false => DesignPathStatus.modeledBlock,
        null => DesignPathStatus.unknown,
      },
      detail: result.ladder.lastOrNull?.detail ?? '',
    );
  }
}
