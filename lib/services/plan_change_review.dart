import 'dart:convert';

import '../models/network_intent.dart';

/// A value change on a known object. Values come only from known read-only
/// plan fields; never put a raw config, service-rule object or secret here.
class PlanChangeRow {
  const PlanChangeRow(this.object, this.field, this.before, this.after);

  final String object;
  final String field;
  final String? before;
  final String? after;
}

class PlanChangeReview {
  const PlanChangeReview._(
    this.rows,
    this.unchangedDevices,
    this.unchangedLinks,
  );

  final List<PlanChangeRow> rows;
  final int unchangedDevices;
  final int unchangedLinks;

  factory PlanChangeReview.between(NetworkIntent before, NetworkIntent after) {
    final rows = <PlanChangeRow>[];

    void fields(
      String label,
      Map<String, dynamic>? old,
      Map<String, dynamic>? next,
      Map<String, String> names,
    ) {
      for (final entry in names.entries) {
        final a = old?[entry.key];
        final b = next?[entry.key];
        if (jsonEncode(a) == jsonEncode(b)) continue;
        String? show(dynamic v) => switch (v) {
          null => null,
          List<Object?> values => values.join(', '),
          String value => value.isEmpty ? null : value,
          _ => v.toString(),
        };
        rows.add(PlanChangeRow(label, entry.value, show(a), show(b)));
      }
    }

    Map<String, NetNode> nodes(NetworkIntent p) => {
      for (final node in p.nodes) node.name: node,
    };
    final oldNodes = nodes(before);
    final newNodes = nodes(after);
    var sameNodes = 0;
    for (final name in {...oldNodes.keys, ...newNodes.keys}.toList()..sort()) {
      final old = oldNodes[name];
      final next = newNodes[name];
      final oldJson = old?.toJson(includeSecrets: false);
      final nextJson = next?.toJson(includeSecrets: false);
      if (jsonEncode(oldJson) == jsonEncode(nextJson)) {
        sameNodes++;
        continue;
      }
      fields(name, oldJson, nextJson, const {
        'type': 'Device type',
        'model': 'Device model',
        'siteId': 'Site',
        'mgmtIp': 'Management IP',
        'modules': 'Modules',
        'services': 'Services',
      });
    }

    Map<String, Map<String, dynamic>> links(NetworkIntent p) => {
      for (final cable in p.links)
        ([
          cable.a + ' ' + cable.aIf,
          cable.b + ' ' + cable.bIf,
        ]..sort()).join(' ↔ '): {
          'wire': cable.cable ?? (cable.isSerial ? 'Serial' : 'Copper'),
          if (cable.isSerial)
            'clock': cable.dceEnd == 'a'
                ? cable.a + ' ' + cable.aIf
                : cable.b + ' ' + cable.bIf,
          'exactPorts': cable.exactPorts,
        },
    };
    final oldLinks = links(before);
    final newLinks = links(after);
    var sameLinks = 0;
    for (final key in {...oldLinks.keys, ...newLinks.keys}.toList()..sort()) {
      final old = oldLinks[key];
      final next = newLinks[key];
      if (jsonEncode(old) == jsonEncode(next)) {
        sameLinks++;
        continue;
      }
      fields(key, old, next, const {
        'wire': 'Cable',
        'clock': 'Serial clock end',
        'exactPorts': 'Exact port selection',
      });
    }

    final oldPlan = before.toJson(includeSecrets: false);
    final newPlan = after.toJson(includeSecrets: false);
    void comparePorts(
      String category,
      String owner,
      Map<String, String> names,
    ) {
      Map<String, Map<String, dynamic>> byInterface(Map<String, dynamic> plan) {
        final result = <String, Map<String, dynamic>>{};
        for (final row
            in (plan[category] as List? ?? const []).whereType<Map>()) {
          final name = row[owner]?.toString();
          final port = row['iface']?.toString();
          if (name == null || port == null) continue;
          result[name + ' ' + port] = Map<String, dynamic>.from(row);
        }
        return result;
      }

      final old = byInterface(oldPlan);
      final next = byInterface(newPlan);
      for (final key in {...old.keys, ...next.keys}.toList()..sort()) {
        fields(key, old[key], next[key], names);
      }
    }

    comparePorts('addressing', 'node', const {
      'ipCidr': 'IPv4 address',
      'ip6Cidr': 'IPv6 address',
    });
    comparePorts('interfaces', 'device', const {
      'mode': 'Port mode',
      'accessVlan': 'Access VLAN',
      'nativeVlan': 'Native VLAN',
      'trunkAllowedVlans': 'Allowed VLANs',
      'shutdown': 'Shutdown',
      'channelGroup': 'Port channel',
    });
    fields(
      'Network',
      {'routing': before.routing},
      {'routing': after.routing},
      const {'routing': 'Routing protocol'},
    );
    return PlanChangeReview._(List.unmodifiable(rows), sameNodes, sameLinks);
  }
}
