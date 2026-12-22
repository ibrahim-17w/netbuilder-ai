import '../models/network_intent.dart';

/// Read-only saved network differences. Briefs, generated commands, free-text
/// descriptions, and credentials are outside the public field projection.
typedef SavedPlanField = ({String label, String? before, String? after});

List<SavedPlanField> compareSavedPlanFields(
  NetworkIntent before,
  NetworkIntent after,
) {
  final left = _project(before);
  final right = _project(after);
  final output = <SavedPlanField>[];
  for (final key in {...left.keys, ...right.keys}.toList()..sort()) {
    if (left[key] != right[key]) {
      output.add((label: key, before: left[key], after: right[key]));
    }
  }
  return List.unmodifiable(output);
}

final _sensitiveField = RegExp(
  r'password|secret|psk|token|credential|private[ _-]?key|api[ _-]?key',
  caseSensitive: false,
);

Map<String, String> _project(NetworkIntent plan) {
  final raw = plan.toJson(includeSecrets: false);
  final fields = <String, String>{};
  void collect(String path, Object? value) {
    if (value is Map) {
      for (final item in value.entries) {
        final key = item.key.toString();
        if (_sensitiveField.hasMatch(key) ||
            const {
              'description',
              'notes',
              'prompt',
            }.contains(key.toLowerCase())) {
          continue;
        }
        collect('$path › ${NetworkIntent.redactSecrets(key)}', item.value);
      }
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) {
        collect('$path › ${i + 1}', value[i]);
      }
    } else if (value != null) {
      fields[path] = NetworkIntent.redactSecrets(value.toString());
    }
  }

  void group(
    String label,
    String key,
    String Function(Map item) identity,
    Set<String> identityFields,
  ) {
    final rows = raw[key] as List? ?? const [];
    final counts = <String, int>{};
    for (final item in rows.whereType<Map>()) {
      final id = NetworkIntent.redactSecrets(identity(item));
      final count = counts.update(id, (n) => n + 1, ifAbsent: () => 1);
      final path = '$label › $id${count == 1 ? "" : " (#$count)"}';
      fields['$path › Present'] = 'Yes';
      for (final field in item.entries) {
        if (identityFields.contains(field.key) || field.key == 'description') {
          continue;
        }
        collect('$path › ${field.key}', field.value);
      }
    }
  }

  collect('Project name', raw['projectName']);
  collect('Routing protocol', raw['routing']);
  for (final id in plan.vlans) {
    fields['VLAN › $id'] = 'Configured';
  }
  collect('Security', raw['security']);
  collect('Canvas layout', raw['layout']);
  group('Device', 'nodes', (r) => '${r['name']}', {'name'});
  group('Address', 'addressing', (r) => '${r['node']} / ${r['iface']}', {
    'node',
    'iface',
  });
  group('Interface', 'interfaces', (r) => '${r['device']} / ${r['iface']}', {
    'device',
    'iface',
  });
  group('Cable', 'links', (r) {
    final ends = ['${r['a']} ${r['aIf']}', '${r['b']} ${r['bIf']}']..sort();
    return ends.join(' ↔ ');
  }, {'a', 'aIf', 'b', 'bIf'});
  group(
    'Routing instance',
    'routingInstances',
    (r) => '${r['device']} / ${r['protocol']}',
    {'device', 'protocol'},
  );
  group('Access list', 'accessLists', (r) => '${r['device']} / ${r['name']}', {
    'device',
    'name',
  });
  group('NAT rule', 'natRules', (r) => '${r['device']} / ${r['kind']}', {
    'device',
    'kind',
  });
  group(
    'Wireless profile',
    'wirelessProfiles',
    (r) => '${r['device']} / ${r['ssid']}',
    {'device', 'ssid'},
  );
  return fields;
}
