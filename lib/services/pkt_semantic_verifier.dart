import 'dart:io' show InternetAddress, InternetAddressType;
import 'dart:typed_data';

import '../models/network_intent.dart';
import 'dhcp_pool_plan.dart';
import 'labs/lab_evidence.dart';
import 'network_tools.dart';
import 'pkt/on_device_pkt_builder.dart';
import 'request_understanding/saved_artifact_audit.dart';

enum PktVerificationStatus {
  verified,
  mismatch,
  notVerified;

  static PktVerificationStatus parse(Object? raw) =>
      values.where((v) => v.name == raw).firstOrNull ?? notVerified;
}

class PktSemanticCheck {
  const PktSemanticCheck({
    required this.area,
    required this.label,
    required this.status,
    this.expected,
    this.actual,
    this.detail = '',
  });
  final String area;
  final String label;
  final PktVerificationStatus status;
  final String? expected;
  final String? actual;
  final String detail;

  Map<String, dynamic> toJson() => {
    'area': area,
    'label': label,
    'status': status.name,
    'expected': ?expected,
    'actual': ?actual,
    if (detail.isNotEmpty) 'detail': detail,
  };

  factory PktSemanticCheck.fromJson(Map<String, dynamic> raw) =>
      PktSemanticCheck(
        area: SavedArtifactAudit.text(raw['area']),
        label: SavedArtifactAudit.text(raw['label']),
        status: PktVerificationStatus.parse(raw['status']),
        expected: raw['expected'] is String ? raw['expected'] as String : null,
        actual: raw['actual'] is String ? raw['actual'] as String : null,
        detail: SavedArtifactAudit.text(raw['detail']),
      );
}

class PktSemanticReport {
  PktSemanticReport({
    required this.fileReadability,
    required Iterable<PktSemanticCheck> checks,
  }) : checks = List<PktSemanticCheck>.unmodifiable(checks);
  final PktVerificationStatus fileReadability;
  final List<PktSemanticCheck> checks;

  /// This never launches, opens a window, transmits, or tests live behavior.
  PktVerificationStatus get packetTracerLaunch =>
      PktVerificationStatus.notVerified;

  PktVerificationStatus get status {
    if (fileReadability == PktVerificationStatus.mismatch ||
        checks.any((c) => c.status == PktVerificationStatus.mismatch)) {
      return PktVerificationStatus.mismatch;
    }
    if (fileReadability != PktVerificationStatus.verified ||
        checks.isEmpty ||
        checks.any((c) => c.status != PktVerificationStatus.verified)) {
      return PktVerificationStatus.notVerified;
    }
    return PktVerificationStatus.verified;
  }

  Map<String, dynamic> toJson() => {
    'schema': 1,
    'status': status.name,
    'fileReadability': fileReadability.name,
    'packetTracerLaunch': packetTracerLaunch.name,
    'checks': [for (final c in checks) c.toJson()],
  };

  factory PktSemanticReport.fromJson(Map<String, dynamic> raw) =>
      PktSemanticReport(
        fileReadability: raw['schema'] == 1
            ? PktVerificationStatus.parse(raw['fileReadability'])
            : PktVerificationStatus.notVerified,
        checks: [
          if (raw['schema'] == 1 && raw['checks'] is List)
            for (final c in raw['checks'] as List)
              if (c is Map<String, dynamic>) PktSemanticCheck.fromJson(c),
        ],
      );
}

/// Compares explicit fields from an independent read of the final saved file.
/// Callers that already audit the file should pass that final evidence rather
/// than the builder's device report. Freshness and hash binding belong to the
/// calling build job; neither a plan nor generator defaults prove a saved field.
class PktSemanticVerifier {
  const PktSemanticVerifier._();

  static Future<PktSemanticReport> audit({
    required NetworkIntent requested,
    required Uint8List savedBytes,
  }) async {
    try {
      final evidence = await OnDevicePktBuilder.auditReportInBackground(
        savedBytes,
        includeConfigs: true,
      );
      return compare(
        requested: requested,
        evidence: SavedArtifactAudit(evidence),
      );
    } catch (_) {
      return PktSemanticReport(
        fileReadability: PktVerificationStatus.notVerified,
        checks: const [
          PktSemanticCheck(
            area: 'artifact',
            label: 'Saved-byte readback',
            status: PktVerificationStatus.notVerified,
            detail:
                'The file could not be read by the supported offline reader.',
          ),
        ],
      );
    }
  }

  static PktSemanticReport compare({
    required NetworkIntent requested,
    required SavedArtifactAudit evidence,
  }) => _Compare(requested, evidence).run();
}

class _Compare {
  _Compare(this.plan, this.saved);
  final NetworkIntent plan;
  final SavedArtifactAudit saved;
  final checks = <PktSemanticCheck>[];

  late final _devices = saved.devices;
  late final _links = saved.links;
  late final _nodes = {for (final n in plan.nodes) lower(n.name): n};
  late final _addressing = _group(plan.addressing, (a) => lower(a.node));
  late final _instances = _group(plan.routingInstances, (r) => lower(r.device));
  late final _byName = _group(_devices, (d) => lower(d['name']));
  late final _portsByName = _linkedPorts();

  static Map<String, List<T>> _group<T>(
    Iterable<T> input,
    String Function(T) key,
  ) {
    final out = <String, List<T>>{};
    for (final item in input) {
      out.putIfAbsent(key(item), () => []).add(item);
    }
    return out;
  }

  Map? deviceFor(String name) {
    final matches = _byName[lower(name)];
    return matches?.length == 1 ? matches!.single : null;
  }

  Map<String, Set<String>> _linkedPorts() {
    final out = <String, Set<String>>{};
    if (saved.hasLinkInventory) {
      for (final link in _links) {
        for (final side in ['a', 'b']) {
          out
              .putIfAbsent(lower(link[side]), () => {})
              .add(port(link['${side}If']));
        }
      }
    }
    return out;
  }

  static String text(Object? o) => SavedArtifactAudit.text(o);
  static String lower(Object? o) => text(o).toLowerCase();
  static String port(Object? o) => SavedArtifactAudit.interfaceName(o);
  static String label(Object? o) =>
      text(o).replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').charactersBound;

  void add(
    String area,
    String title, {
    Object? expected,
    Object? actual,
    bool? match,
    String detail = '',
  }) {
    checks.add(
      PktSemanticCheck(
        area: area,
        label: label(title),
        status: match == null
            ? PktVerificationStatus.notVerified
            : match
            ? PktVerificationStatus.verified
            : PktVerificationStatus.mismatch,
        expected: expected?.toString().charactersBound,
        actual: actual?.toString().charactersBound,
        detail: detail.isEmpty && match == null
            ? 'No reliable saved observation for this field.'
            : detail,
      ),
    );
  }

  void value(String area, String title, Object expected, Object? actual) {
    add(
      area,
      title,
      expected: expected,
      actual: actual,
      match: actual == null ? null : actual == expected,
    );
  }

  List<Map> rows(Object? raw) => [if (raw is List) ...raw.whereType<Map>()];

  int? number(Object? raw) => switch (raw) {
    int n => n,
    String n => int.tryParse(n.trim()),
    _ => null,
  };
  bool? bit(Object? raw) => SavedArtifactAudit.observedBool(raw);
  String? ip(Object? raw) {
    final v = text(raw);
    if (v.toLowerCase() == 'unassigned') return 'unassigned';
    final n = NetworkTools.ipToInt(v);
    return n == null ? null : NetworkTools.intToIp(n);
  }

  int? mask(Object? raw) {
    final m = NetworkTools.ipToInt(text(raw));
    if (m == null) return null;
    final inverse = (~m) & 0xffffffff;
    return (inverse & (inverse + 1)) == 0 ? 32 - inverse.bitLength : null;
  }

  Map? iface(Map? device, String name, String field, {String key = 'name'}) {
    final matching = rows(device?[field])
        .where((r) => port(r[key]) == port(name) && r['readable'] != false)
        .toList();
    return matching.length == 1 ? matching.single : null;
  }

  PktSemanticReport run() {
    final actual = saved.raw;
    // A structured audit can prove the file readable even if one section is
    // missing; missing or ambiguous complete inventories are checked below.
    final unreadable = actual['unreadable'] == true;
    final readable =
        !unreadable &&
        {'offline', 'on-device'}.contains(actual['mode']) &&
        (text(actual['formatRoot']).isNotEmpty ||
            (actual['inventoryComplete'] == true && saved.hasDeviceInventory));
    if (!readable) {
      add(
        'artifact',
        'Saved-byte readback',
        detail: 'No usable evidence from a final saved-file read.',
      );
      return PktSemanticReport(
        fileReadability: PktVerificationStatus.notVerified,
        checks: checks,
      );
    }
    inventory();
    cables();
    addresses();
    switching();
    services();
    routing();
    return PktSemanticReport(
      fileReadability: PktVerificationStatus.verified,
      checks: checks,
    );
  }

  void inventory() {
    final expected = plan.nodes.map((n) => lower(n.name)).toList()..sort();
    final seen = _devices.map((d) => lower(d['name'])).toList()..sort();
    final seenSet = seen.toSet(), expectedSet = expected.toSet();
    add(
      'devices',
      'Exact device names and count',
      expected: expected.length,
      actual: saved.hasDeviceInventory ? seen.length : null,
      match: saved.hasDeviceInventory ? _same(expected, seen) : null,
      detail: saved.hasDeviceInventory && !_same(expected, seen)
          ? 'Missing: ${expected.where((n) => !seenSet.contains(n)).take(6).join(', ')}. Extra: ${seen.where((n) => !expectedSet.contains(n)).take(6).join(', ')}.'
          : '',
    );
    for (final n in plan.nodes) {
      final row = deviceFor(n.name);
      final kind = SavedArtifactAudit.deviceKind(row?['type']);
      final want = SavedArtifactAudit.deviceKind(n.type);
      if (want.isNotEmpty) {
        value(
          'devices',
          '${n.name}: device kind',
          want,
          kind.isEmpty ? null : kind,
        );
      }
      final model = lower(n.model), found = lower(row?['model']);
      if (model.isNotEmpty) {
        final family = !n.exactModel && RegExp(r'^[0-9]{4}$').hasMatch(model);
        add(
          'devices',
          '${n.name}: model',
          expected: model,
          actual: found.isEmpty ? null : found,
          match: found.isEmpty
              ? null
              : found == model || family && found.startsWith('$model-'),
        );
      }
      if (n.variantKey != null) {
        final name = lower(row?['variantKey']);
        value(
          'devices',
          '${n.name}: exact hardware variant',
          lower(n.variantKey),
          name.isEmpty ? null : name,
        );
      }
      if (n.modules.isNotEmpty) {
        final actualModules = row?['modules'];
        final wanted = n.modules.map(lower).toList()..sort();
        final read =
            actualModules is List && actualModules.every((v) => v is String)
            ? (actualModules.map(lower).toList()..sort())
            : null;
        add(
          'devices',
          '${n.name}: module inventory',
          expected: wanted.join(', '),
          actual: read?.join(', '),
          match: read == null ? null : _same(wanted, read),
        );
      }
    }
  }

  static bool _same<T>(List<T> a, List<T> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

  String pair(String a, String aIf, String b, String bIf) {
    final ends = ['${lower(a)}:${port(aIf)}', '${lower(b)}:${port(bIf)}']
      ..sort();
    return ends.join(' <-> ');
  }

  String? cable(Object? name) =>
      switch (lower(name).replaceAll(RegExp(r'[^a-z]'), '')) {
        'estraightthrough' ||
        'straightthrough' ||
        'copper' ||
        'copperstraight' ||
        'copperstraightthrough' => 'copper',
        'ecrossover' ||
        'crossover' ||
        'coppercross' ||
        'coppercrossover' => 'copper-cross',
        'efiber' || 'fiber' || 'fibre' => 'fiber',
        'econsole' || 'console' => 'console',
        'eserial' || 'serial' => 'serial',
        'eserialdce' || 'serialdce' => 'serial-dce',
        'eserialdte' || 'serialdte' => 'serial-dte',
        _ => null,
      };

  void cables() {
    final canCompare =
        saved.raw['linksComplete'] != false && saved.hasLinkInventory;
    final byPair = <String, List<Map>>{};
    for (final r in _links) {
      byPair
          .putIfAbsent(
            pair(text(r['a']), text(r['aIf']), text(r['b']), text(r['bIf'])),
            () => [],
          )
          .add(r);
    }
    final wanted = [for (final l in plan.links) pair(l.a, l.aIf, l.b, l.bIf)]
      ..sort();
    final actual =
        byPair.entries
            .expand((e) => List.filled(e.value.length, e.key))
            .toList()
          ..sort();
    final wantedSet = wanted.toSet(), actualSet = actual.toSet();
    add(
      'links',
      'Exact cable endpoints and interfaces',
      expected: wanted.length,
      actual: canCompare ? actual.length : null,
      match: canCompare ? _same(wanted, actual) : null,
      detail: canCompare && !_same(wanted, actual)
          ? 'Missing: ${wanted.where((l) => !actualSet.contains(l)).take(4).join('; ')}. Extra: ${actual.where((l) => !wantedSet.contains(l)).take(4).join('; ')}. Repeated links count separately.'
          : '',
    );
    for (final l in plan.links) {
      final type = cable(l.cable);
      if (type == null && !l.isSerial) continue;
      final wantedType = type ?? 'serial';
      final key = pair(l.a, l.aIf, l.b, l.bIf);
      final candidates = byPair[key];
      final row = candidates?.length == 1 ? candidates!.single : null;
      var found = cable(row?['cable']);
      final medium = lower(row?['medium']);
      if (found == null && medium != 'ecopper') found = cable(medium);
      if (wantedType == 'serial' && found?.startsWith('serial') == true) {
        found = 'serial';
      }
      if (wantedType.startsWith('serial-') && found == 'serial') found = null;
      value('links', '$key: cable type', wantedType, found);
      if (text(l.dce).isNotEmpty) {
        final side = lower(row?['dce']);
        final actualDce = switch (side) {
          'a' => lower(row?['a']),
          'b' => lower(row?['b']),
          _ => side.isEmpty ? null : side,
        };
        value(
          'links',
          '$key: clocking endpoint',
          lower(l.dceEnd == 'a' ? l.a : l.b),
          actualDce,
        );
      }
    }
  }

  void addresses() {
    for (final a in plan.addressing) {
      final device = deviceFor(a.node);
      final savedRow =
          iface(device, a.iface, 'interfaces') ??
          iface(device, a.iface, 'routerVlanInterfaces');
      final title = '${a.node} ${a.iface}';
      final want = NetworkTools.parseCidr(a.ipCidr);
      final host = _nodes[lower(a.node)];
      final mode = host?.serviceRules['addressing'];
      final dynamicClient = mode is Map && lower(mode['mode']) == 'dhcp';
      if (want != null && want.$1 != 0 && !dynamicClient) {
        final found = savedRow?['ipObserved'] == false
            ? null
            : ip(savedRow?['ip']);
        value(
          'ipv4',
          '$title: IPv4 address',
          NetworkTools.intToIp(want.$1),
          found,
        );
        final rawMask = savedRow?['mask'] ?? savedRow?['subnet'];
        value(
          'ipv4',
          '$title: IPv4 prefix',
          want.$2,
          savedRow?['maskObserved'] == false ? null : mask(rawMask),
        );
      }
      if (a.ip6Cidr case final String v6 when v6.isNotEmpty) {
        final wanted = _v6(v6);
        final observed = <String>{};
        final direct = _v6(text(savedRow?['ip6Cidr']));
        if (direct != null) observed.add(direct);
        final config = usableConfig(device);
        if (config != null) {
          final block = LabConfig.parse(
            config,
            mergeInterfaceStanzas: true,
          ).interfaceNamed(a.iface);
          for (final line in block?.lines ?? const <String>[]) {
            final word = RegExp(
              r'^ipv6 address\s+(\S+)$',
              caseSensitive: false,
            ).firstMatch(line)?.group(1);
            final cidr = _v6(word ?? '');
            if (cidr != null) observed.add(cidr);
          }
        }
        add(
          'ipv6',
          '$title: IPv6 address and prefix',
          expected: wanted == null ? 'valid CIDR' : v6,
          actual: observed.isEmpty
              ? null
              : observed.length == 1
              ? 'one address observed'
              : '${observed.length} addresses observed',
          match: wanted == null || observed.isEmpty
              ? null
              : observed.contains(wanted),
        );
      }
    }
    // Addressing not requested in this typed plan is not inherently a fault
    // (for example a leased address or an IPv6 link-local address).
  }

  String? _v6(String raw) {
    final split = raw.split('/');
    if (split.length != 2 || split.first.contains('%')) return null;
    final addr = InternetAddress.tryParse(split.first);
    final prefix = int.tryParse(split.last);
    if (addr == null ||
        addr.type != InternetAddressType.IPv6 ||
        prefix == null ||
        prefix < 0 ||
        prefix > 128) {
      return null;
    }
    return '${addr.rawAddress.join('.')}/$prefix';
  }

  String? usableConfig(Map? device) {
    final config = text(device?['config']);
    return device?['configObserved'] == true && config.isNotEmpty
        ? config
        : null;
  }

  void switching() {
    if (plan.vlans.isNotEmpty) {
      for (final vlan in plan.vlans) {
        final switches = _devices.where(
          (d) => SavedArtifactAudit.deviceKind(d['type']) == 'switch',
        );
        final found = switches.any(
          (d) =>
              (d['vlans'] is List &&
                  (d['vlans'] as List).any((v) => number(v) == vlan)) ||
              (usableConfig(d) != null &&
                  LabConfig.parse(
                    usableConfig(d)!,
                  ).declaredVlans.contains(vlan)),
        );
        final known =
            saved.hasDeviceInventory &&
            switches.isNotEmpty &&
            switches.every(
              (d) => d['vlansComplete'] == true && d['vlans'] is List,
            );
        value(
          'vlan',
          'VLAN $vlan defined',
          true,
          found
              ? true
              : known
              ? false
              : null,
        );
      }
    }
    for (final i in plan.interfaces) {
      final area = 'vlan', title = '${i.device} ${i.iface}';
      final d = deviceFor(i.device);
      final row = iface(d, i.iface, 'switchports', key: 'interface');
      final mode = lower(row?['mode']);
      if (i.mode != null) {
        value(
          area,
          '$title: port mode',
          lower(i.mode),
          mode.isEmpty ? null : mode,
        );
      }
      if (i.accessVlan != null) {
        value(
          area,
          '$title: access VLAN',
          i.accessVlan!,
          number(row?['accessVlan']),
        );
      }
      if (i.nativeVlan != null) {
        value(
          area,
          '$title: trunk native VLAN',
          i.nativeVlan!,
          number(row?['nativeVlan']),
        );
      }
      if (i.trunkAllowedVlans.isNotEmpty) {
        final wanted = i.trunkAllowedVlans.toSet().toList()..sort();
        final declared = row?['allowedVlans'];
        final observed =
            declared is List && declared.every((v) => number(v) != null)
            ? (declared.map((v) => number(v)!).toSet().toList()..sort())
            : null;
        final all = bit(row?['trunkAll']) == true;
        add(
          area,
          '$title: trunk allowed VLANs',
          expected: wanted.join(', '),
          actual: all ? 'all' : observed?.join(', '),
          match: all
              ? wanted.length == 4094
              : observed == null
              ? null
              : _same(wanted, observed),
        );
      }
      if (i.shutdown != null) {
        final observed = lower(iface(d, i.iface, 'interfaces')?['status']);
        value(
          'interfaces',
          '$title: administratively shut down',
          i.shutdown!,
          switch (observed) {
            'administratively down' => true,
            'up' => false,
            _ => null,
          },
        );
      }
      for (final (name, setting) in [
        ('EtherChannel group', i.channelGroup),
        ('EtherChannel protocol', i.channelProtocol),
        ('HSRP group', i.standbyGroup),
        ('HSRP priority', i.standbyPriority),
        ('HSRP virtual IP', i.standbyVirtualIp),
        ('NAT side', i.natSide),
        ('inbound ACL', i.aclIn),
        ('outbound ACL', i.aclOut),
      ]) {
        if (setting != null) {
          add(
            'interfaces',
            '$title: $name',
            detail:
                'This typed setting is not independently checked by this verifier.',
          );
        }
      }
    }
  }

  void services() {
    for (final n in plan.nodes) {
      final d = deviceFor(n.name);
      final states = SavedArtifactAudit.serviceStates(d ?? {});
      for (final service in n.services.map(lower)) {
        if (service != 'dhcp' || lower(n.type) != 'router') {
          value(
            'services',
            '${n.name}: $service enabled',
            true,
            states[service],
          );
        }
      }
      final addressing = n.serviceRules['addressing'];
      if (addressing is Map &&
          {'dhcp', 'static'}.contains(lower(addressing['mode']))) {
        final assigned = _addressing[lower(n.name)] ?? const <InterfaceAddr>[];
        // Use named or cabled interfaces, not a disconnected Bluetooth adapter.
        final linkedPorts = _portsByName[lower(n.name)] ?? const <String>{};
        final observed = assigned.isEmpty
            ? linkedPorts.isNotEmpty
                  ? linkedPorts
                        .map((name) => iface(d, name, 'interfaces'))
                        .whereType<Map>()
                  : rows(d?['interfaces']).where(
                      (x) => x.containsKey('dhcp') && x['readable'] != false,
                    )
            : assigned
                  .map((a) => iface(d, a.iface, 'interfaces'))
                  .whereType<Map>();
        final flags = observed.map((row) => bit(row['dhcp'])).toSet();
        value(
          'dhcp',
          '${n.name}: DHCP client enabled',
          lower(addressing['mode']) == 'dhcp',
          flags.length == 1 &&
                  (assigned.isEmpty
                      ? linkedPorts.length <= 1 ||
                            observed.length == linkedPorts.length
                      : observed.length == assigned.length)
              ? flags.single
              : null,
        );
      }
      final raw = n.serviceRules['dhcp'];
      final authored = rows(n.serviceRules['cliDhcpPools']);
      final planned = <Map>[if (raw is Map) ...rows(raw['pools'])];
      if (raw is Map &&
          lower(raw['mode']) == 'server' &&
          lower(n.type) == 'router' &&
          planned.isEmpty &&
          authored.isEmpty) {
        planned.addAll([
          for (final p in DhcpPoolPlan.routerPools(plan, n.name))
            {
              'name': p.name,
              'network': p.network,
              'mask': p.mask,
              'gateway': p.gateway,
              'dnsServer': p.dnsServer,
            },
        ]);
        if (planned.isEmpty) {
          add(
            'dhcp',
            '${n.name}: router DHCP scope',
            detail: 'No requested router LAN scope could be identified.',
          );
        }
      }
      for (final p in authored) {
        final opts = p['settings'];
        if (opts is! Map) continue;
        final network = text(opts['network']).split(RegExp(r'\s+'));
        planned.add({
          'name': p['name'],
          if (network.length == 2) 'network': network.first,
          if (network.length == 2) 'mask': network.last,
          'gateway': opts['default-router'],
          'dnsServer': opts['dns-server'],
          'domain': opts['domain-name'],
          'lease': opts['lease'],
        });
      }
      if (planned.isEmpty &&
          states['dhcp'] == true &&
          n.services.map(lower).contains('dhcp')) {
        add(
          'dhcp',
          '${n.name}: DHCP pool contents',
          detail:
              'The requested plan did not bind a pool definition. Panel state alone is not a scope check.',
        );
      }
      final found = rows(d?['dhcpPools']);
      final complete = d?['dhcpPoolsComplete'] == true;
      for (final p in planned) {
        final name = text(p['name'] ?? p['poolName']);
        final matches = found
            .where((r) => lower(r['name']) == lower(name))
            .toList();
        final row = matches.length == 1 && name.isNotEmpty
            ? matches.single
            : null;
        final title = '${n.name}: DHCP pool $name';
        add(
          'dhcp',
          title,
          expected: 'present',
          match: row != null
              ? true
              : complete && matches.isEmpty
              ? false
              : null,
        );
        for (final field in [
          'network',
          'mask',
          'gateway',
          'startIp',
          'endIp',
          'dnsServer',
        ]) {
          final want = ip(p[field]);
          if (want != null) {
            value(
              'dhcp',
              '$title: $field',
              want,
              ip(
                row?[field] ??
                    (field == 'gateway' ? (row?['defaultRouter']) : null),
              ),
            );
          }
        }
        for (final field in ['maxUsers', 'lease', 'domain']) {
          if (p[field] != null) {
            add(
              'dhcp',
              '$title: $field',
              detail:
                  'The saved pool audit does not reliably expose this option.',
            );
          }
        }
      }
    }
  }

  int? area(Object? raw) {
    final n = number(raw) ?? NetworkTools.ipToInt(text(raw));
    return n != null && n >= 0 && n <= 0xffffffff ? n : null;
  }

  void routing() {
    const known = {'ospf', 'rip', 'eigrp', 'bgp'};
    for (final n in plan.nodes) {
      final row = deviceFor(n.name);
      final cfg = usableConfig(row);
      final routes = rows(row?['routes']);
      final instances = _instances[lower(n.name)] ?? [];
      final protocols = {
        if (instances.isEmpty &&
            lower(n.type) == 'router' &&
            known.contains(lower(plan.routing)))
          lower(plan.routing),
        for (final instance in instances)
          if (known.contains(lower(instance.protocol)))
            lower(instance.protocol),
      };
      final routerLine = RegExp(
        r'^router\s+(ospf|rip|eigrp|bgp)(?:\s+(\d+))?\s*$',
        caseSensitive: false,
      );
      final configured = [
        if (cfg != null)
          for (final line in cfg.split('\n'))
            ?routerLine.firstMatch(line.trim()),
      ];
      for (final proto in protocols) {
        final fromConfig = configured.any((m) => lower(m.group(1)) == proto);
        final fromRoutes = routes.any((r) => lower(r['kind']) == proto);
        value(
          'routing',
          '${n.name}: $proto configured',
          true,
          fromConfig || fromRoutes
              ? true
              : cfg == null
              ? null
              : false,
        );
      }
      for (final r in instances) {
        final proto = lower(r.protocol),
            title = '${n.name}: ${lower(r.protocol)}';
        final id = proto == 'ospf' ? r.processId : r.autonomousSystem;
        final reported = routes
            .where((x) => lower(x['kind']) == proto)
            .toList();
        final ids = {
          for (final c in configured)
            if (lower(c.group(1)) == proto) ?number(c.group(2)),
          for (final x in reported) ?number(x['processId']),
        };
        if (id != null) {
          add(
            'routing',
            '$title process/AS',
            expected: id,
            actual: ids.isEmpty ? null : ids.join(', '),
            match: ids.isEmpty ? null : ids.contains(id),
          );
        }
        final relevant = reported
            .where((x) => id == null || number(x['processId']) == id)
            .toList();
        for (final expected in r.ospfAreas) {
          final seen = {for (final x in relevant) ?area(x['area'])};
          add(
            'routing',
            '$title area $expected',
            expected: expected,
            actual: seen.isEmpty ? null : seen.join(', '),
            match: seen.isEmpty ? null : seen.contains(expected),
          );
        }
        for (final e in r.ospfInterfaceAreas.entries) {
          final hosts = {
            for (final a
                in _addressing[lower(n.name)] ?? const <InterfaceAddr>[])
              if (lower(a.node) == lower(n.name) &&
                  port(a.iface) == port(e.key))
                ip(a.ipCidr.split('/').first),
          }..remove(null);
          final matches = relevant.where(
            (x) =>
                port(x['interface']) == port(e.key) ||
                text(x['wildcard']) == '0.0.0.0' &&
                    hosts.contains(ip(x['network'])),
          );
          final seen = {for (final x in matches) ?area(x['area'])};
          value(
            'routing',
            '$title ${e.key}: assigned area',
            e.value,
            seen.length == 1 ? seen.single : null,
          );
        }
        if (r.ospfPassive.isNotEmpty ||
            r.networks.isNotEmpty ||
            r.neighbors.isNotEmpty) {
          add(
            'routing',
            '$title advanced statements',
            detail:
                'Passive, network statement, and neighbor options are not independently verified.',
          );
        }
        for (final route in r.staticRoutes) {
          final prefix = ip(route.prefix), hop = ip(route.nextHop);
          final valid =
              prefix != null &&
              hop != null &&
              route.prefixLength >= 0 &&
              route.prefixLength <= 32;
          final matches = routes
              .where(
                (x) =>
                    lower(x['kind']) == 'static' &&
                    ip(x['network']) == prefix &&
                    mask(x['mask']) == route.prefixLength,
              )
              .toList();
          final same = matches.where((x) => ip(x['nextHop']) == hop).toList();
          final competing = matches
              .map((x) => ip(x['nextHop']))
              .whereType<String>()
              .toSet();
          const desc = 'IPv4 static route';
          add(
            'routing',
            '${n.name}: $desc',
            expected: valid ? '$prefix/${route.prefixLength} via $hop' : null,
            actual: competing.isEmpty ? null : competing.join(', '),
            match: !valid
                ? null
                : same.isNotEmpty
                ? true
                : competing.isNotEmpty || row?['routesComplete'] == true
                ? false
                : null,
          );
          if (route.administrativeDistance != null) {
            value(
              'routing',
              '${n.name}: $desc: administrative distance',
              route.administrativeDistance!,
              same.length == 1
                  ? number(same.single['administrativeDistance'])
                  : null,
            );
          }
        }
        for (final route in r.ipv6StaticRoutes) {
          final prefix = _v6('${route.prefix}/${route.prefixLength}'),
              hop = _v6('${route.nextHop}/128');
          final matches = <List<String>>[
            if (prefix != null && hop != null && cfg != null)
              for (final line in cfg.split('\n'))
                if (line.trim().split(RegExp(r'\s+')) case final p
                    when p.length >= 4 &&
                        lower(p[0]) == 'ipv6' &&
                        lower(p[1]) == 'route' &&
                        _v6(p[2]) == prefix &&
                        _v6('${p[3]}/128') == hop)
                  p,
          ];
          add(
            'routing',
            '${n.name}: IPv6 static route',
            expected: prefix != null && hop != null
                ? '${route.prefix}/${route.prefixLength} via ${route.nextHop}'
                : null,
            match: matches.isNotEmpty ? true : null,
          );
          if (route.administrativeDistance != null) {
            value(
              'routing',
              '${n.name}: IPv6 static route: administrative distance',
              route.administrativeDistance!,
              matches.length == 1 && matches.single.length == 5
                  ? number(matches.single.last)
                  : null,
            );
          }
        }
      }
      if (instances.isEmpty &&
          lower(n.type) == 'router' &&
          lower(plan.routing) == 'static') {
        add(
          'routing',
          '${n.name}: legacy static route set',
          detail: 'The plan did not bind a typed static route set.',
        );
      }
    }
    final s = plan.security;
    if (s.portSecurity ||
        s.dhcpSnooping ||
        s.aaa ||
        s.telnet ||
        s.extendedAcl ||
        s.ipsecVpn ||
        s.ssh ||
        s.etherChannel ||
        s.hsrp ||
        s.spanningTree ||
        s.interVlanRouting ||
        s.consolePassword ||
        s.enableSecret != null) {
      add(
        'configuration',
        'Additional security and infrastructure settings',
        detail:
            'This verifier does not inspect credentials or verify all security settings.',
      );
    }
  }
}

extension on String {
  String get charactersBound => length <= 300 ? this : '${substring(0, 299)}…';
}
