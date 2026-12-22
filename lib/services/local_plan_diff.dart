import 'dart:convert';

import '../models/network_intent.dart';

/// A read-only comparison of two local plan versions, never simulator state.
class LocalPlanDiff {
  const LocalPlanDiff._(this.beforePlan, this.afterPlan, this.lines);

  final NetworkIntent? beforePlan;
  final NetworkIntent afterPlan;
  final List<String> lines;

  bool get isEmpty => lines.isEmpty;

  static NetworkIntent? decodePlan(String json) => json.isEmpty
      ? null
      : NetworkIntent.fromJson(
          Map<String, dynamic>.from(jsonDecode(json) as Map),
        );

  factory LocalPlanDiff.between(NetworkIntent? before, NetworkIntent after) {
    final old = before?.toJson(includeSecrets: false) ?? const {};
    final next = after.toJson(includeSecrets: false);
    final entries = <String>[];

    Map<String, dynamic> nodes(Map<String, dynamic> plan) => {
      for (final node in (plan['nodes'] as List? ?? const []).cast<Map>())
        '${node['name']}': node,
    };

    Map<String, String> links(NetworkIntent? plan) => {
      for (final link in plan?.links ?? const [])
        ([
          '${link.a} ${link.aIf}',
          '${link.b} ${link.bIf}',
        ]..sort()).join(' ↔ '): '${link.toJson()['cable'] ?? ''}',
    };

    void delta(
      String kind,
      Map<String, dynamic> old,
      Map<String, dynamic> next,
    ) {
      final added = next.keys.where((k) => !old.containsKey(k)).toList()
        ..sort();
      final removed = old.keys.where((k) => !next.containsKey(k)).toList()
        ..sort();
      final changed =
          next.keys
              .where(
                (k) =>
                    old.containsKey(k) &&
                    jsonEncode(old[k]) != jsonEncode(next[k]),
              )
              .toList()
            ..sort();
      String summary(List<String> all) => all.length <= 8
          ? all.join(', ')
          : '${all.take(8).join(', ')} (+${all.length - 8} more)';
      if (added.isNotEmpty) {
        entries.add('$kind added (${added.length}): ${summary(added)}');
      }
      if (removed.isNotEmpty) {
        entries.add('$kind removed (${removed.length}): ${summary(removed)}');
      }
      if (changed.isNotEmpty) {
        entries.add('$kind updated (${changed.length}): ${summary(changed)}');
      }
    }

    delta('Devices', nodes(old.cast<String, dynamic>()), nodes(next));
    delta('Links', links(before), links(after));
    for (final setting in const {
      'addressing': 'IP addresses',
      'vlans': 'VLANs',
      'routing': 'Routing protocol',
      'security': 'Security options',
      'interfaces': 'Interface settings',
      'routingInstances': 'Routing instances',
      'accessLists': 'Access-list settings',
      'natRules': 'NAT settings',
      'wirelessProfiles': 'Wireless settings',
      'layout': 'Layout',
    }.entries) {
      final previous = old[setting.key];
      final value = next[setting.key];
      if (before == null) {
        if (value == null ||
            value is List && value.isEmpty ||
            value is Map && value.isEmpty) {
          continue;
        }
        if (setting.key == 'security') {
          continue; // Empty plan has no security baseline.
        }
      }
      if (jsonEncode(previous) == jsonEncode(value)) continue;
      if (setting.key == 'routing' && before != null) {
        entries.add('Routing protocol: ${before.routing} → ${after.routing}');
      } else {
        entries.add('${setting.value} updated');
      }
    }
    return LocalPlanDiff._(before, after, List.unmodifiable(entries));
  }
}
