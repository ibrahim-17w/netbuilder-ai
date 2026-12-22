import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'topology_draft_store.dart';

enum CapacityResource { ports, addresses }

class SiteCapacityBudget {
  const SiteCapacityBudget(
    this.site,
    this.resource,
    this.counts,
    this.reviewed,
  );

  static const maxUnits = 16777216;
  final String site;
  final CapacityResource resource;

  /// Installed, in use, separately reserved, committed growth and spare goal.
  final List<int?> counts;
  final DateTime reviewed;

  String get identity => '${site.trim().toLowerCase()}:${resource.name}';

  ({int now, int afterGrowth, int margin})? get result {
    if (counts.length != 5 ||
        counts.any((n) => n == null || n < 0 || n > maxUnits)) {
      return null;
    }
    final now = counts[0]! - counts[1]! - counts[2]!;
    final afterGrowth = now - counts[3]!;
    return (
      now: now,
      afterGrowth: afterGrowth,
      margin: afterGrowth - counts[4]!,
    );
  }

  Map<String, Object?> toJson() => {
    'site': site,
    'resource': resource.name,
    'counts': counts,
    'reviewed': reviewed.toIso8601String(),
  };

  factory SiteCapacityBudget.fromJson(Map<String, dynamic> json) {
    final site = json['site'] as String;
    final counts = List<int?>.unmodifiable(
      (json['counts'] as List).map((value) => value as int?),
    );
    if (site.isEmpty ||
        site.length > 80 ||
        counts.length != 5 ||
        counts.any((n) => n != null && (n < 0 || n > maxUnits))) {
      throw const FormatException('Invalid site capacity record');
    }
    return SiteCapacityBudget(
      site,
      CapacityResource.values.byName(json['resource'] as String),
      counts,
      DateTime.parse(json['reviewed'] as String),
    );
  }
}

abstract final class SiteCapacityStore {
  static const maxRows = 100;
  static String _key(String scope) =>
      'netbuilder.site_capacity.v1.${LocalProjectScope.storageKey(scope)}';

  static Future<List<SiteCapacityBudget>> read(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key(scope));
    if (text == null) return const [];
    final rows = jsonDecode(text) as List;
    if (rows.length > maxRows) throw const FormatException('Too many budgets');
    final budgets = rows
        .map((row) => SiteCapacityBudget.fromJson(row as Map<String, dynamic>))
        .toList(growable: false);
    if (budgets.map((b) => b.identity).toSet().length != budgets.length) {
      throw const FormatException('Duplicate capacity budgets');
    }
    return budgets;
  }

  static Future<void> save(
    String scope,
    List<SiteCapacityBudget> budgets,
  ) async {
    if (budgets.length > maxRows) {
      throw const FormatException('Too many budgets');
    }
    final prefs = await SharedPreferences.getInstance();
    final accepted = await prefs.setString(
      _key(scope),
      jsonEncode(budgets.map((b) => b.toJson()).toList()),
    );
    if (!accepted) throw StateError('Could not save capacity plans');
  }
}
