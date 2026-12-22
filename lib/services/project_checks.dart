import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import '../models/network_intent.dart';
import 'memory_service.dart';
import 'topology_reasoner.dart';
import 'modeled_check_details.dart';
import 'packet_tracer/catalog.dart';

class ProjectCheck {
  final String id, source, destination, kind, evidence, testedRevision, status;
  final bool allow;
  final String name, expectedPort;
  bool get isPing => kind == 'ping';
  bool get isNamed => ModeledCheckDetails.isNamedKind(kind);
  const ProjectCheck({
    required this.id,
    required this.source,
    required this.destination,
    this.kind = 'ping',
    this.name = '',
    this.expectedPort = '',
    this.allow = true,
    this.evidence = '',
    this.testedRevision = '',
    this.status = 'unverified',
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'source': source,
    'destination': destination,
    'kind': kind,
    if (name.isNotEmpty) 'name': name,
    if (expectedPort.isNotEmpty) 'expectedPort': expectedPort,
    'allow': allow,
    'evidence': evidence,
    'testedRevision': testedRevision,
    'status': status,
  };
  factory ProjectCheck.fromJson(Map<String, dynamic> j) => ProjectCheck(
    id: j['id'] as String,
    source: j['source'] as String,
    destination: j['destination'] as String,
    kind: j['kind'] as String? ?? 'ping',
    name: j['name'] as String? ?? '',
    expectedPort: j['expectedPort'] as String? ?? '',
    allow: j['allow'] as bool? ?? true,
    evidence: j['evidence'] as String? ?? '',
    testedRevision: j['testedRevision'] as String? ?? '',
    status: j['status'] as String? ?? 'unverified',
  );
  String statusFor(NetworkIntent plan) =>
      testedRevision.isNotEmpty && testedRevision != plan.revision
      ? 'stale'
      : status;
  String get label => isNamed
      ? name
      : '$source → $destination: ${allow ? 'must respond' : 'must be blocked'}';
}

class ProjectChecks {
  final MemoryService memory;
  final String project;
  ProjectChecks(this.memory, this.project);
  static String storageKey(String project) =>
      'project-checks:${sha256.convert(utf8.encode(project))}';
  String get _key => storageKey(project);
  Future<List<ProjectCheck>> load() async {
    final raw = await memory.readPref(_key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((j) => ProjectCheck.fromJson(Map<String, dynamic>.from(j)))
        .toList();
  }

  Future<void> save(List<ProjectCheck> checks) async {
    if (!memory.ready) throw StateError('Local history is unavailable.');
    if (checks.length > 40) {
      throw ArgumentError('Use at most 40 checks per project.');
    }
    await memory.setPref(
      _key,
      jsonEncode(checks.map((c) => c.toJson()).toList()),
    );
  }

  static ProjectCheck create(
    NetworkIntent plan,
    String source,
    String destination, {
    bool allow = true,
  }) {
    if (source == destination ||
        !plan.nodes.any((n) => n.name == source) ||
        !plan.nodes.any((n) => n.name == destination)) {
      throw ArgumentError('Choose two different devices in this plan.');
    }
    return ProjectCheck(
      id: const Uuid().v4(),
      source: source,
      destination: destination,
      allow: allow,
    );
  }

  static ProjectCheck createNamed(
    NetworkIntent plan, {
    required String name,
    required String kind,
    required String device,
    required String subject,
    bool allow = true,
    String expectedPort = '',
  }) {
    final port = ptPortName(expectedPort);
    final matching = plan.nodes.where((n) => n.name == device).toList();
    final ports = ModeledCheckDetails.ports(plan, device);
    if (name.trim().isEmpty ||
        name.trim().length > 80 ||
        matching.length != 1 ||
        !ModeledCheckDetails.validSubject(kind, subject) ||
        (kind == modeledAdminCheck && !ports.contains(ptPortName(subject))) ||
        (kind == modeledRouteCheck &&
            (!ports.contains(port) ||
                !{'router', 'firewall'}.contains(matching.single.type)))) {
      throw ArgumentError('Name the check and choose valid modeled inputs.');
    }
    return ProjectCheck(
      id: const Uuid().v4(),
      source: device,
      destination: subject.trim(),
      kind: kind,
      name: name.trim(),
      allow: allow,
      expectedPort: kind == modeledRouteCheck ? port : '',
    );
  }

  static String preview(ProjectCheck check, NetworkIntent plan) {
    if (check.isNamed) {
      return ModeledCheckDetails.inspect(
        plan,
        kind: check.kind,
        device: check.source,
        subject: check.destination,
        allow: check.allow,
        expectedPort: check.expectedPort,
      ).detail;
    }
    if (!check.isPing) return 'This offline check type is not supported.';
    final base =
        'Offline design assessment only; live result remains unverified.\n${TopologyReasoner.explain(plan: plan, from: check.source, to: check.destination, target: check.label).toText()}';
    // What live proof would look like for this plan's services, so a tester
    // knows which show/ipconfig evidence to capture in Packet Tracer.
    // These lines describe the proof; they never claim it was collected.
    final lines = <String>[];
    final dhcpServers = [
      for (final n in plan.nodes)
        if (n.type == 'server' && n.services.contains('dhcp')) n.name,
    ];
    if (dhcpServers.isNotEmpty) {
      lines.add(
        'DHCP proof: ${check.source} should hold a lease after release/renew '
        '(ipconfig on the host); the offering server is ${dhcpServers.join(', ')}.',
      );
    }
    if (plan.routing.toLowerCase() == 'ospf') {
      lines.add(
        'OSPF proof: show ip ospf neighbor on both routers should show '
        'FULL/BDR adjacency in the same area.',
      );
    }
    final dest = plan.nodes
        .where((n) => n.name == check.destination)
        .firstOrNull;
    if (dest != null &&
        dest.type == 'server' &&
        (dest.services.contains('http') || dest.services.contains('https'))) {
      lines.add(
        'Service proof: ${check.destination} should answer on its HTTP(S) '
        'service from ${check.source} (browser or curl inside Packet Tracer).',
      );
    }
    return lines.isEmpty ? base : '$base\n${lines.join('\n')}';
  }

  static Map<String, dynamic> request(
    NetworkIntent plan,
    List<ProjectCheck> checks,
  ) => {
    ...plan.toPlannerJson(),
    'customChecks': checks
        .where((c) => c.isPing)
        .map((c) => c.toJson())
        .toList(),
  };
  static ProjectCheck applyReport(
    ProjectCheck check,
    NetworkIntent plan,
    Map<String, dynamic> report,
  ) {
    if (!check.isPing) return check;
    final rows = (report['tests'] as List? ?? []).whereType<Map>();
    final row = rows.where((r) => r['checkId'] == check.id).firstOrNull;
    var status = row == null || !check.allow
        ? 'manual'
        : '${row['status'] ?? 'unverified'}';
    final evidence = '${row?['evidence'] ?? row?['detail'] ?? ''}'.trim();
    if (status == 'passed' && evidence.isEmpty) status = 'unverified';
    return ProjectCheck(
      id: check.id,
      source: check.source,
      destination: check.destination,
      kind: check.kind,
      allow: check.allow,
      testedRevision: plan.revision,
      status: ['passed', 'failed', 'skipped', 'manual'].contains(status)
          ? status
          : 'unverified',
      evidence: !check.allow
          ? 'Confirm the policy with allowed and denied flows; a timeout alone proves no policy.'
          : evidence.isEmpty
          ? 'No matching live evidence was collected.'
          : evidence,
    );
  }
}
