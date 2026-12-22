import 'dart:convert';
import '../models/network_intent.dart';
import 'adapters/gns3_adapter.dart';

typedef _Port = (String, int, int);
typedef _Cable = (_Port, _Port);

/// Local topology-only comparison. Never connects to a simulator.
class Gns3SnapshotCompare {
  static const maxBytes = 2 * 1024 * 1024;

  static _Cable _cable(_Port a, _Port b) {
    var c = a.$1.compareTo(b.$1);
    if (c == 0) c = a.$2.compareTo(b.$2);
    if (c == 0) c = a.$3.compareTo(b.$3);
    return c <= 0 ? (a, b) : (b, a);
  }

  static String _label(_Cable c) =>
      '${c.$1.$1} [${c.$1.$2}:${c.$1.$3}] ↔ ${c.$2.$1} [${c.$2.$2}:${c.$2.$3}]';

  static Map<String, List<String>> compare(NetworkIntent plan, String source) {
    if (source.length > maxBytes || utf8.encode(source).length > maxBytes) {
      throw const FormatException('Snapshot must be smaller than 2 MiB.');
    }
    final dynamic raw;
    try {
      raw = jsonDecode(
        source.startsWith('\uFEFF') ? source.substring(1) : source,
      );
    } on FormatException {
      throw const FormatException('Could not read snapshot JSON.');
    }
    final data = raw is Map && raw.containsKey('topology')
        ? raw['topology']
        : raw;
    if (data is! Map || data['nodes'] is! List || data['links'] is! List) {
      throw const FormatException(
        'Expected a GNS3 project with both nodes and links.',
      );
    }
    final nodes = data['nodes'] as List, links = data['links'] as List;
    if (nodes.length > 10000 || links.length > 10000) {
      throw const FormatException('Too many nodes or cables in the snapshot.');
    }
    final ids = <String, String>{},
        actualNames = <String>{},
        actualTypes = <String, String>{};
    for (final node in nodes) {
      if (node is! Map ||
          node['node_id'] is! String ||
          node['name'] is! String) {
        throw const FormatException(
          'A snapshot node is missing its GNS3 ID or name.',
        );
      }
      final id = node['node_id'] as String, name = node['name'] as String;
      if (id.trim().isEmpty ||
          name.trim().isEmpty ||
          name.length > 160 ||
          ids.containsKey(id) ||
          !actualNames.add(name)) {
        throw const FormatException(
          'A snapshot node name or ID is invalid or ambiguous.',
        );
      }
      ids[id] = name;
      if (node['node_type'] case final String type when type.length <= 80) {
        actualTypes[name] = type;
      }
    }

    _Port port(dynamic p) {
      if (p is! Map ||
          ids[p['node_id']] == null ||
          p['adapter_number'] is! int ||
          p['port_number'] is! int ||
          (p['adapter_number'] as int) < 0 ||
          (p['port_number'] as int) < 0) {
        throw const FormatException(
          'A snapshot cable has a missing device or invalid port.',
        );
      }
      return (
        ids[p['node_id']]!,
        p['adapter_number'] as int,
        p['port_number'] as int,
      );
    }

    final actual = <_Cable>{}, occupied = <_Port>{};
    for (final link in links) {
      if (link is! Map ||
          link['nodes'] is! List ||
          (link['nodes'] as List).length != 2) {
        throw const FormatException(
          'Each snapshot cable must have exactly two endpoints.',
        );
      }
      final a = port(link['nodes'][0]), b = port(link['nodes'][1]);
      if (!occupied.add(a) || !occupied.add(b)) {
        throw const FormatException(
          'Snapshot cables reuse the same device port.',
        );
      }
      actual.add(_cable(a, b));
    }

    final expectedNames = plan.nodes.map((n) => n.name).toSet();
    final preview = Gns3Adapter.cablingPreview(plan);
    final warnings = List<String>.of(preview['errors'] as List<String>);
    final differences = <String>[], incompatible = <String>{};
    const types = {
      'router': 'dynamips',
      'switch': 'ethernet_switch',
      'pc': 'vpcs',
    };
    for (final n in plan.nodes) {
      if (!actualNames.contains(n.name)) continue;
      final wanted = types[n.type], found = actualTypes[n.name];
      if (wanted == null || found == null) {
        warnings.add('${n.name}: device type could not be verified.');
      } else if (wanted != found) {
        incompatible.add(n.name);
        differences.add('${n.name}: expected $wanted, found $found.');
      }
    }
    final expected = <_Cable>{};
    _Port mapped(dynamic p) => (
      p['node'] as String,
      p['adapter_number'] as int,
      p['port_number'] as int,
    );
    (String, String) pair(String a, String b) =>
        a.compareTo(b) <= 0 ? (a, b) : (b, a);
    final uncertain = <(String, String)>{},
        resolvedLabels = <(String, String, String, String)>{};
    for (final link in preview['links'] as List) {
      final a = mapped(link['a']), b = mapped(link['b']);
      resolvedLabels.add((
        a.$1,
        link['a']['iface'] as String,
        b.$1,
        link['b']['iface'] as String,
      ));
      if (incompatible.contains(a.$1) || incompatible.contains(b.$1)) {
        uncertain.add(pair(a.$1, b.$1));
      } else {
        expected.add(_cable(a, b));
      }
    }
    for (final l in plan.links) {
      if (!resolvedLabels.contains((l.a, l.aIf, l.b, l.bIf))) {
        uncertain.add(pair(l.a, l.b));
      }
    }
    final additional = actual
        .difference(expected)
        .where((w) => !uncertain.contains(pair(w.$1.$1, w.$2.$1)));
    return {
      'Devices missing from snapshot':
          expectedNames.difference(actualNames).toList()..sort(),
      'Devices only in snapshot': actualNames.difference(expectedNames).toList()
        ..sort(),
      'Device types differ': differences..sort(),
      'Cables missing from snapshot':
          expected.difference(actual).map(_label).toList()..sort(),
      'Cables only in snapshot': additional.map(_label).toList()..sort(),
      'Needs manual review': warnings..sort(),
    };
  }
}
