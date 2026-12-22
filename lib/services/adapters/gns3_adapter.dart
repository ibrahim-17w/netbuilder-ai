import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../models/network_intent.dart';
import 'cisco_adapter.dart';

/// Compiles intent -> GNS3 REST payload (create project + nodes + links).
/// GNS3 server API: http://127.0.0.1:3080/v2/*
class Gns3Adapter {
  /// Payload the app POSTs to the GNS3 server. Pure data, unit-testable.
  static Map<String, dynamic> projectPayload(NetworkIntent intent) => {
    'name': intent.projectName,
    'nodes': [
      for (final n in intent.nodes)
        {
          'name': n.name,
          'node_type': _gnsType(n.type),
          'template': _template(n),
          'properties': {if (n.mgmtIp != null) 'mgmt_ip': n.mgmtIp},
        },
    ],
    'links': [
      for (final l in intent.links)
        {
          'a': {'node': l.a, 'iface': l.aIf},
          'b': {'node': l.b, 'iface': l.bIf},
        },
    ],
    'cabling_preview': cablingPreview(intent),
    'configs': CiscoAdapter.render(intent),
  };

  static String exportJson(NetworkIntent intent) =>
      const JsonEncoder.withIndent('  ').convert(projectPayload(intent));

  static String _gnsType(String t) {
    switch (t) {
      case 'router':
        return 'dynamips';
      case 'switch':
        return 'ethernet_switch';
      case 'pc':
        return 'vpcs';
      default:
        return 'dynamips';
    }
  }

  /// node.model holds the PT model (2911/1941/...). Translate to GNS3
  /// dynamips templates; PT ISRs have no 1:1 GNS3 image, c3725 is closest.
  static const _ptIsr = ['4331', '4321', '2911', '2901', '1941', '829', '1240'];
  static String _template(NetNode n) {
    final m = n.model;
    if (m != null) {
      if (_ptIsr.contains(m)) return 'c3725';
      if (m == '2960' || m == '2950' || m == '3560') {
        return 'Ethernet switch';
      }
      if (m == 'PC-PT' || m == 'VPCS') return 'VPCS';
      return m; // already a GNS3 template name
    }
    switch (n.type) {
      case 'router':
        return 'c3725';
      case 'switch':
        return 'Ethernet switch';
      case 'pc':
        return 'VPCS';
      default:
        return 'c3725';
    }
  }

  /// The id key a template carries. GNS3 2.x names it `template_id`; the
  /// adapter used to read `id`, which every 2.2 server answers with null -
  /// the push then created the project and POSTed every node to
  /// `/templates/null` (404), leaving an empty project behind.
  static String _templateId(dynamic tpl) =>
      ((tpl is Map ? tpl['template_id'] : null) ??
              (tpl is Map ? tpl['id'] : null) ??
              '')
          .toString();

  /// Offline profiles describe the built-in, unexpanded teaching templates.
  /// Never infer slot/port from a substring or silently route to (0, 0).
  static (int, int)? _endpoint(NetNode node, String label) {
    final name = label.trim().toLowerCase();
    final profile = _template(node).toLowerCase();
    if (profile == 'vpcs' && node.type == 'pc') {
      return {
            'e0',
            'eth0',
            'ethernet0',
            'f0',
            'fa0',
            'fastethernet0',
          }.contains(name)
          ? (0, 0)
          : null;
    }
    if (profile == 'ethernet switch' && node.type == 'switch') {
      final native = RegExp(r'^(?:e|eth|ethernet)([0-7])$').firstMatch(name);
      if (native != null) return (0, int.parse(native[1]!));
      // Map the first 8 one-based PT access ports to the eight built-in ports.
      final pt = RegExp(r'^(?:f|fa|fastethernet)0/([1-8])$').firstMatch(name);
      if (pt != null) return (0, int.parse(pt[1]!) - 1);
    }
    if (profile == 'c3725' && node.type == 'router') {
      final match = RegExp(
        r'^(?:f|fa|fastethernet|g|gi|gigabitethernet)0/([01])$',
      ).firstMatch(name);
      if (match != null) return (0, int.parse(match[1]!));
    }
    return null;
  }

  /// Shared preview and execution plan. Errors block the entire push before
  /// the project (or any part of its topology) is created.
  static Map<String, dynamic> cablingPreview(NetworkIntent intent) {
    final errors = <String>[];
    final wires = <Map<String, dynamic>>[];
    final byName = <String, NetNode>{};
    for (final n in intent.nodes) {
      if (byName.containsKey(n.name)) errors.add('Duplicate node: ${n.name}');
      byName[n.name] = n;
    }
    final used = <(String, int, int)>{};
    Map<String, dynamic>? end(String name, String label) {
      final node = byName[name];
      if (node == null) {
        errors.add('Unknown device "$name" on link endpoint "$label".');
        return null;
      }
      final port = _endpoint(node, label);
      if (port == null) {
        errors.add(
          'No verified port for $name:$label on "${_template(node)}". '
          'Use the template\'s exact supported ports; custom slots are not guessed.',
        );
        return null;
      }
      if (!used.add((name, port.$1, port.$2))) {
        errors.add('$name:$label reuses adapter ${port.$1}, port ${port.$2}.');
      }
      return {
        'node': name,
        'iface': label,
        'template': _template(node),
        'adapter_number': port.$1,
        'port_number': port.$2,
      };
    }

    for (final link in intent.links) {
      final a = end(link.a, link.aIf), b = end(link.b, link.bIf);
      if (a != null && b != null) wires.add({'a': a, 'b': b});
    }
    return {'valid': errors.isEmpty, 'errors': errors, 'links': wires};
  }

  /// Verify the server answers with these credentials, for the Settings
  /// panel's Save + test. Returns the server version string; throws
  /// [Gns3ApiException] (401 etc.) or a SocketException when unreachable.
  static Future<String> testConnection(
    String endpoint, {
    String user = '',
    String pass = '',
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    final base = endpoint.endsWith('/')
        ? endpoint.substring(0, endpoint.length - 1)
        : endpoint;
    final raw = base64Encode(utf8.encode('$user:$pass'));
    final res = await c
        .get(
          Uri.parse('$base/v2/version'),
          headers: {
            'Authorization': 'Basic $raw',
            'Content-Type': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode >= 400) {
      throw Gns3ApiException(res.statusCode, res.body);
    }
    final body = res.body.isEmpty ? null : jsonDecode(res.body);
    return body is Map ? '${body['version'] ?? 'unknown'}' : 'unknown';
  }

  /// Push the whole topology to a GNS3 2.x server.
  ///
  /// Why 401 happened: GNS3 2.2+ ships with HTTP authentication enabled
  /// (user 'admin'), and the app sent NO Authorization header. Now Basic
  /// auth is attached from Settings. The push then:
  ///   1. creates (or reuses by name) the project
  ///   2. instantiates each node from a server TEMPLATE matched by name
  ///      ('c3725' / 'Ethernet switch' / 'VPCS' must exist server-side)
  ///   3. verifies the previewed endpoints against the node inventory before wiring
  /// Returns a human-readable report; throws on fatal errors (401 etc).
  static Future<String> push(
    NetworkIntent intent, {
    required String endpoint,
    String user = '',
    String pass = '',
    http.Client? client,
  }) async {
    final preview = cablingPreview(intent);
    final issues = preview['errors'] as List<String>;
    if (issues.isNotEmpty) {
      return 'FAIL cabling preflight; nothing sent.\n${issues.join("\n")}';
    }
    final wires = preview['links'] as List<Map<String, dynamic>>;
    final c = client ?? http.Client();
    final base = endpoint.endsWith('/')
        ? endpoint.substring(0, endpoint.length - 1)
        : endpoint;
    String basic() {
      final raw = base64Encode(utf8.encode('$user:$pass'));
      return 'Basic $raw';
    }

    Future<dynamic> call(String method, String path, {Object? body}) async {
      final uri = Uri.parse('$base/v2$path');
      final req = http.Request(method, uri)
        ..headers['Authorization'] = basic()
        ..headers['Content-Type'] = 'application/json';
      if (body != null) req.body = jsonEncode(body);
      final res = await http.Response.fromStream(
        await c.send(req),
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode >= 400) {
        throw Gns3ApiException(res.statusCode, res.body);
      }
      return res.body.isEmpty ? null : jsonDecode(res.body);
    }

    // 1) project: create, or reuse on conflict (same-name project exists)
    dynamic proj;
    try {
      proj = await call(
        'POST',
        '/projects',
        body: {'name': intent.projectName},
      );
    } on Gns3ApiException catch (e) {
      if (e.status != 409) rethrow;
      final list = await call('GET', '/projects') as List;
      proj = list.firstWhere(
        (p) => p['name'] == intent.projectName,
        orElse: () => throw Gns3ApiException(
          409,
          'project exists but was not found in /projects',
        ),
      );
    }
    final pid = proj['project_id'] as String;

    // 2) templates on the server -> map every node to a template id
    final templates = await call('GET', '/templates') as List;
    final report = StringBuffer();
    final nodeIds = <String, String>{};
    final nodePorts = <String, List>{};
    for (final n in intent.nodes) {
      final want = _template(n);
      final candidates = templates
          .where(
            (t) =>
                t is Map &&
                (t['name'] ?? '').toString().toLowerCase() ==
                    want.toLowerCase(),
          )
          .toList();
      if (candidates.length > 1 ||
          (candidates.isNotEmpty && _templateId(candidates.first).isEmpty)) {
        report.writeln(
          'FAIL node ${n.name}: ambiguous or unidentified GNS3 template "$want".',
        );
        continue;
      }
      final tpl = candidates.isEmpty ? null : candidates.first;
      if (tpl == null) {
        report.writeln(
          'SKIP ${n.name}: no GNS3 template matching "$want" on the server',
        );
        continue;
      }
      try {
        // GNS3 2.2 refuses a template instantiation without an explicit
        // compute id: the body's omission reaches the server as null and
        // every node answers 404 "Compute ID None doesn't exist". The
        // template's own compute id is the right default; a null there
        // means the local compute.
        final node = await call(
          'POST',
          '/projects/$pid/templates/${_templateId(tpl)}',
          body: {
            'name': n.name,
            'x': 0,
            'y': 0,
            'compute_id': (tpl['compute_id'] ?? 'local').toString(),
          },
        );
        nodeIds[n.name] = node['node_id'] as String;
        if (node['ports'] is List) nodePorts[n.name] = node['ports'] as List;
        report.writeln('OK node ${n.name} from template "${tpl['name']}"');
      } on Gns3ApiException catch (e) {
        if (e.status == 409) {
          // node with this name already exists in the project: reuse it
          final nodes = await call('GET', '/projects/$pid/nodes') as List;
          final existing = nodes.firstWhere(
            (x) => x['name'] == n.name,
            orElse: () => null,
          );
          if (existing != null) {
            if (existing['template_id'] != _templateId(tpl)) {
              report.writeln(
                'FAIL node ${n.name}: existing device template is different or unknown; refusing to reuse its ports.',
              );
              continue;
            }
            nodeIds[n.name] = existing['node_id'] as String;
            if (existing['ports'] is List) {
              nodePorts[n.name] = existing['ports'] as List;
            }
            report.writeln('REUSE existing node ${n.name}');
            continue;
          }
        }
        report.writeln('FAIL node ${n.name}: ${e.message}');
      }
    }

    // 3) links between created nodes
    // All resolved node endpoints must agree before issuing ANY link POST.
    for (final wire in wires) {
      for (final side in ['a', 'b']) {
        final e = wire[side] as Map;
        if (nodeIds[e['node']] != null && !nodePorts.containsKey(e['node'])) {
          final detail = await call(
            'GET',
            '/projects/$pid/nodes/${nodeIds[e["node"]]}',
          );
          nodePorts[e['node']
              as String] = detail is Map && detail['ports'] is List
              ? detail['ports'] as List
              : [];
        }
        final inventory = nodePorts[e['node']] ?? const [];
        if (nodeIds[e['node']] == null ||
            !inventory.any(
              (p) =>
                  p is Map &&
                  p['adapter_number'] == e['adapter_number'] &&
                  p['port_number'] == e['port_number'],
            )) {
          report.writeln(
            'FAIL endpoint ${e["node"]}:${e["iface"]} unavailable on the instantiated template; no links sent.',
          );
          return report.toString();
        }
      }
    }
    var wired = 0;
    for (var i = 0; i < wires.length; i++) {
      final l = intent.links[i];
      final a = wires[i]['a'] as Map, b = wires[i]['b'] as Map;
      final aId = nodeIds[l.a]!, bId = nodeIds[l.b]!;
      final aa = a['adapter_number'], ap = a['port_number'];
      final ba = b['adapter_number'], bp = b['port_number'];
      try {
        await call(
          'POST',
          '/projects/$pid/links',
          body: {
            'nodes': [
              {
                'node_id': aId,
                'adapter_number': aa,
                'port_number': ap,
                'label': {'text': l.aIf, 'x': -12, 'y': -12},
              },
              {
                'node_id': bId,
                'adapter_number': ba,
                'port_number': bp,
                'label': {'text': l.bIf, 'x': 12, 'y': -12},
              },
            ],
          },
        );
        wired++;
        report.writeln(
          'OK link ${l.a}:${l.aIf} [$aa:$ap] <-> ${l.b}:${l.bIf} [$ba:$bp]',
        );
      } on Gns3ApiException catch (e) {
        report.writeln(
          'FAIL link ${l.a}:${l.aIf}<->${l.b}:${l.bIf}: ${e.message}',
        );
      }
    }
    return 'Project "${intent.projectName}" ($pid): '
        '${nodeIds.length}/${intent.nodes.length} nodes, '
        '$wired/${intent.links.length} links.\n$report';
  }
}

class Gns3ApiException implements Exception {
  final int status;
  final String message;
  Gns3ApiException(this.status, this.message);
  @override
  String toString() => 'GNS3 $status: $message';
}

/// Tiny shim so gns3 adapter doesn't import cisco_adapter directly in tests
/// if file layout changes; delegates at runtime via dynamic import avoidance.
/// We duplicate the 3-line call here by re-exporting logic through a function
/// implemented in cisco_adapter (kept in sync manually, tested).
class CiscoRendererShim {
  static Map<String, String> render(NetworkIntent intent) =>
      CiscoAdapter.render(intent);
}
