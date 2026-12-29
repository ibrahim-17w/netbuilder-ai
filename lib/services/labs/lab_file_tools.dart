import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:xml/xml.dart';

import '../../models/network_intent.dart';
import '../adapters/packet_tracer_adapter.dart';
import '../pkt/on_device_pkt_builder.dart';
import '../pkt/pkt_codec.dart';
import '../pkt/seed_library.dart';
import '../pkt_analysis_chat.dart';
import 'graded_lab_catalog.dart';
import 'lab_evidence.dart';
import 'lab_grading.dart';
import 'lab_submission_service.dart';

class LabFileTools {
  const LabFileTools._();

  static ({LabObservation observation, List<String> changes}) reviewTrunk(
    LabFileInspection file,
    Set<int> vlans,
  ) {
    final observation = _trunkObservation(file.evidence, vlans);
    return (
      observation: observation,
      changes: observation.status != LabObjectiveStatus.failed
          ? const []
          : [
              for (final edit in _trunkEdits(file.evidence, vlans))
                '${edit.description}\nCurrent and rollback: ${edit.before}\n'
                    'Proposed: ${edit.after}',
            ],
    );
  }

  static Future<LabFileInspection> repairTrunk(
    LabFileInspection source,
    Set<int> vlans,
  ) async {
    final requested = Set<int>.of(vlans);
    final edits = _trunkEdits(source.evidence, requested);
    if (edits.isEmpty ||
        _trunkObservation(source.evidence, requested).status !=
            LabObjectiveStatus.failed) {
      throw const LabSubmitError('The saved trunk has no supported repair.');
    }
    final bytes = source.bytes;
    final repaired = await Isolate.run(() => _applyEdits(bytes, edits));
    final stem = source.name.replaceFirst(
      RegExp(r'\.pkt$', caseSensitive: false),
      '',
    );
    final file = await LabSubmissionService.inspectBytes(
      repaired,
      '$stem-repaired.pkt',
      project: 'trunk-review',
    );
    if (!_sameTopology(source.evidence, file.evidence) ||
        _trunkObservation(file.evidence, requested).status !=
            LabObjectiveStatus.passed) {
      throw const LabSubmitError(
        'The repaired copy did not pass the saved configuration check.',
      );
    }
    return file;
  }

  static LabObservation _trunkObservation(
    LabEvidence evidence,
    Set<int> vlans,
  ) {
    if (!evidence.inventoryComplete ||
        evidence.switchLinks.length != 1 ||
        vlans.isEmpty ||
        vlans.any((id) => id < 1 || id > 4094)) {
      return const LabObservation.notChecked(
        'This check needs a complete inventory, one switch-to-switch cable '
            'and the VLANs that should cross it.',
        '',
      );
    }
    final link = evidence.switchLinks.single;
    final ids = vlans.toList()..sort();
    for (final (device, iface) in [
      (link.a, link.link.aIf),
      (link.b, link.link.bIf),
    ]) {
      final port = device.portFor(iface);
      if (!device.configurationUsable || port == null) {
        return LabObservation.notChecked(
          'Could not match ${device.name} ${iface.isEmpty ? 'switch port' : iface} '
              'to saved configuration. Run show interfaces trunk on both switches.',
          '',
        );
      }
      if (port.isShutdown || !port.isTrunk) {
        return LabObservation.notChecked(
          '${device.name} ${port.name} has no enabled, explicit trunk '
              'configuration. Run show interfaces trunk on both switches.',
          '',
        );
      }
      if (!vlans.every(device.definesVlan)) {
        return LabObservation.notChecked(
          '${device.name} lacks saved definitions for VLAN '
              '${ids.where((id) => !device.definesVlan(id)).join(', ')}. '
              'Check show vlan brief before changing the trunk.',
          '',
        );
      }
      if (!port.trunkAllowListKnown) {
        return LabObservation.notChecked(
          '${device.name} ${port.name} has a trunk rule this check cannot '
              'interpret safely. Run show interfaces trunk.',
          '',
        );
      }
    }
    final objective = LabObjective(
      id: 'imported-trunk',
      points: 1,
      type: LabRequirementType.trunkCarries,
      params: {'vlans': ids, 'checkServiceTagging': true},
      title: 'Saved trunk configuration',
      titleAr: '',
      expected: '',
      expectedAr: '',
      lookHere: '',
      lookHereAr: '',
    );
    return objective.buildCheck().evaluate(evidence);
  }

  static bool canGenerateExample(GradedLab lab) =>
      const {
        'labs-campus-vlan-build',
        'labs-branch-dhcp',
        'labs-dhcp-relay-build',
      }.contains(lab.id) ||
      FieldLabScenario.byId(lab.id) != null;

  static bool canGenerate(GradedLab lab) =>
      lab.hasStarter ||
      canGenerateExample(lab) ||
      lab.id == 'labs-ospf-multi-area';

  static Future<LabFileInspection> generate(
    GradedLab lab, {
    bool workedExample = false,
    bool troubleshooting = false,
  }) async {
    final field = FieldLabScenario.byId(lab.id);
    final brokenRelay =
        troubleshooting && !workedExample && lab.id == 'labs-dhcp-relay-build';
    final configureExample = workedExample || brokenRelay;
    if (workedExample && !canGenerateExample(lab)) {
      throw const LabSubmitError(
        'A standalone worked example is unavailable. Open the starter and create a verified repair copy.',
      );
    }
    final starter = lab.starterAsset;
    if (starter != null) {
      final data = await rootBundle.load(starter);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      // Guided single-area practice uses a mismatched transit area. The
      // existing exam starter assesses a LAN advertised in the wrong area.
      if (troubleshooting && lab.id == 'labs-ospf-repair') {
        final fault = await Isolate.run(
          () => _applyEdits(bytes, const [
            _LabConfigEdit(
              'R1',
              'router ospf',
              'network 192.168.10.0 0.0.0.255 area 1',
              'network 192.168.10.0 0.0.0.255 area 0',
              'Keep the first branch LAN in area 0',
            ),
            _LabConfigEdit(
              'R2',
              'router ospf',
              'network 10.0.0.0 0.0.0.3 area 0',
              'network 10.0.0.0 0.0.0.3 area 1',
              'Introduce a transit area mismatch',
            ),
          ]),
        );
        return LabSubmissionService.inspectBytes(
          fault,
          'ospf-transit-fault.pkt',
          project: lab.id,
        );
      }
      return LabSubmissionService.inspectBytes(
        bytes,
        lab.starterName ?? '${lab.id}-starter.pkt',
        project: lab.id,
      );
    }
    final plan =
        field?.topology ??
        switch (lab.id) {
          'labs-campus-vlan-build' => GradedLabCatalog.campusVlanReferencePlan,
          'labs-branch-dhcp' => const NetworkIntent(
            projectName: 'branch-dhcp',
            routing: 'none',
            nodes: [
              NetNode(name: 'R1', type: 'router', model: '2911'),
              NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
              NetNode(name: 'PC1', type: 'pc'),
              NetNode(name: 'PC2', type: 'pc'),
            ],
            links: [
              NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/24'),
              NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
              NetLink(a: 'SW1', aIf: 'f0/2', b: 'PC2', bIf: 'f0'),
            ],
            addressing: [
              InterfaceAddr(
                node: 'R1',
                iface: 'g0/0',
                ipCidr: '192.168.50.1/24',
              ),
            ],
          ),
          'labs-dhcp-relay-build' => const NetworkIntent(
            projectName: 'dhcp-relay',
            routing: 'none',
            nodes: [
              NetNode(name: 'R1', type: 'router', model: '2911'),
              NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
              NetNode(name: 'SW2', type: 'switch', model: '2960-24TT'),
              NetNode(name: 'PC1', type: 'pc'),
              NetNode(name: 'DHCP-SRV', type: 'server'),
            ],
            links: [
              NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/24'),
              NetLink(a: 'R1', aIf: 'g0/1', b: 'SW2', bIf: 'f0/24'),
              NetLink(a: 'SW1', aIf: 'f0/1', b: 'PC1', bIf: 'f0'),
              NetLink(a: 'SW2', aIf: 'f0/1', b: 'DHCP-SRV', bIf: 'f0'),
            ],
            addressing: [
              InterfaceAddr(
                node: 'R1',
                iface: 'g0/0',
                ipCidr: '192.168.60.1/24',
              ),
              InterfaceAddr(
                node: 'R1',
                iface: 'g0/1',
                ipCidr: '192.168.70.1/24',
              ),
              InterfaceAddr(
                node: 'DHCP-SRV',
                iface: 'f0',
                ipCidr: '192.168.70.2/24',
              ),
            ],
          ),
          'labs-ospf-multi-area' => _multiAreaStarter,
          _ => throw const LabSubmitError(
            'No starting topology is defined for this lab.',
          ),
        };
    // Supply the hardware and cables without completing assessed configuration.
    final scaffold = plan.copyWith(
      vlans: const [],
      addressing: const [],
      routing: 'none',
    );
    final payload = PacketTracerAdapter.autopilotPlan(
      field != null || lab.id == 'labs-ospf-multi-area' || configureExample
          ? plan
          : scaffold,
    );
    if (field != null) {
      final steps = (payload['steps'] as List).cast<Map>();
      final cli = steps
          .where((step) => step['action'] == 'paste_cli')
          .firstOrNull;
      final configs = field.configs(repaired: workedExample);
      if (cli == null) {
        steps.add({'action': 'paste_cli', 'configs': configs});
      } else {
        (cli['configs'] as Map).addAll(configs);
      }
    }
    if (lab.id == 'labs-ospf-multi-area') {
      final steps = (payload['steps'] as List).cast<Map>();
      final configs =
          steps.singleWhere((step) => step['action'] == 'paste_cli')['configs']
              as Map;
      configs['R2'] = (configs['R2'] as String).replaceAll(
        ' area 0',
        ' area 10',
      );
      configs['R3'] = (configs['R3'] as String).replaceAll(
        ' area 0',
        ' area 10',
      );
    }
    if (field == null &&
        configureExample &&
        lab.id != 'labs-campus-vlan-build') {
      final steps = (payload['steps'] as List).cast<Map>();
      Map step(String action) =>
          steps.singleWhere((row) => row['action'] == action);
      final configs = step('paste_cli')['configs'] as Map;
      final current = (configs['R1'] as String).trimRight().replaceFirst(
        RegExp(r'\nend$'),
        '',
      );
      final pcs = step('config_pcs')['pcs'] as Map;
      pcs['PC1'] = {'dhcp': 'true'};
      if (lab.id == 'labs-branch-dhcp') {
        pcs['PC2'] = {'dhcp': 'true'};
        configs['R1'] =
            '$current\nip dhcp excluded-address 192.168.50.1 192.168.50.20\n'
            'ip dhcp pool BRANCH\n network 192.168.50.0 255.255.255.0\n'
            ' default-router 192.168.50.1\n exit\nend';
      } else {
        final clientInterface = RegExp(
          r'^interface\s+g0/0\s*$',
          multiLine: true,
          caseSensitive: false,
        );
        if (!clientInterface.hasMatch(current)) {
          throw const LabSubmitError(
            'The client-facing interface could not be found in the example.',
          );
        }
        final relayConfig = current.replaceFirstMapped(
          clientInterface,
          (match) => '${match.group(0)}\n ip helper-address 192.168.70.2',
        );
        configs['R1'] = '${brokenRelay ? current : relayConfig}\nend';
        (step('config_servers')['servers'] as Map)['DHCP-SRV'] = {
          'services': {
            'dhcp': {
              'pools': [
                {
                  'poolName': 'BRANCH',
                  'gateway': '192.168.60.1',
                  'dnsServer': '0.0.0.0',
                  'startIp': '192.168.60.50',
                  'mask': '255.255.255.0',
                  'maxUsers': '100',
                },
              ],
            },
          },
        };
      }
    }
    final dir = await Directory.systemTemp.createTemp('nb-lab-scaffold-');
    OnDeviceBuild? built;
    try {
      built = await OnDevicePktBuilder.buildFromPlan(
        plan: payload,
        appDir: () async => dir,
        outDir: () async => dir,
        project: lab.id,
        filename:
            '${lab.id}-${workedExample ? 'worked-example' : (field != null || brokenRelay ? 'fault' : 'topology')}.pkt',
      );
      if (built == null) {
        throw const LabSubmitError(
          'The starting topology could not be generated.',
        );
      }
      final inspected = await LabSubmissionService.inspectFile(
        path: built.file.path,
        project: lab.id,
      );
      if (workedExample && !inspected.grade(lab).allPassed) {
        throw const LabSubmitError(
          'The worked example failed its saved-file checks. It could not be exported.',
        );
      }
      if (field != null &&
          !workedExample &&
          !field.matchesStarterRubric(inspected.grade(lab))) {
        throw const LabSubmitError(
          'The starter did not reproduce its authored saved configuration faults.',
        );
      }
      if (brokenRelay) {
        final missed = inspected.grade(lab).results.where((row) => !row.earned);
        if (missed.length != 1 ||
            missed.single.objective.type != LabRequirementType.dhcpRelay ||
            missed.single.status != LabObjectiveStatus.failed) {
          throw const LabSubmitError(
            'The DHCP troubleshooting starter did not reproduce the expected missing relay.',
          );
        }
      }
      return inspected;
    } finally {
      for (final entry in await dir.list().toList()) {
        if (entry is File) await entry.delete();
      }
      if (await dir.list().isEmpty) await dir.delete();
    }
  }

  static Map<String, dynamic> context(LabFileInspection file, {String? path}) =>
      PktAnalysisChat.snapshot(
        file.audit,
        path: path ?? '${file.audit['path'] ?? ''}',
        name: file.name,
      );

  static const _multiAreaStarter = NetworkIntent(
    projectName: 'ospf-multi-area',
    routing: 'ospf',
    nodes: [
      NetNode(name: 'R1', type: 'router', model: '2911'),
      NetNode(name: 'R2', type: 'router', model: '2911'),
      NetNode(name: 'R3', type: 'router', model: '2911'),
    ],
    links: [
      NetLink(a: 'R1', aIf: 'g0/0', b: 'R2', bIf: 'g0/0'),
      NetLink(a: 'R2', aIf: 'g0/1', b: 'R3', bIf: 'g0/0'),
    ],
    addressing: [
      InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.12.1/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/0', ipCidr: '10.0.12.2/30'),
      InterfaceAddr(node: 'R2', iface: 'g0/1', ipCidr: '10.0.23.1/30'),
      InterfaceAddr(node: 'R3', iface: 'g0/0', ipCidr: '10.0.23.2/30'),
    ],
  );

  static List<String> repairAdvice(GradedLab lab, LabFileInspection file) =>
      repairAdviceForReview(file, file.grade(lab));

  /// Display-only; applying any repair always derives and checks a fresh grade.
  static List<String> repairAdviceForReview(
    LabFileInspection file,
    LabGrade grade,
  ) => [
    if (grade.fileHash == file.hash)
      for (final edit in _edits(file.evidence, grade))
        edit.insertAfter
            ? '${edit.description}\nAdd: ${edit.after}'
            : '${edit.description}\nCurrent: ${edit.before}\nChange: ${edit.after}',
  ];

  static Future<
    ({LabFileInspection file, List<String> changes, LabGrade grade})
  >
  repair(GradedLab lab, LabFileInspection source) async {
    final before = source.grade(lab);
    final edits = _edits(source.evidence, before);
    if (edits.isEmpty) {
      throw const LabSubmitError(
        'No unambiguous file repair is available for these findings. Use the verification commands and repair the file in Packet Tracer.',
      );
    }
    final bytes = source.bytes;
    final repaired = await Isolate.run(() => _applyEdits(bytes, edits));
    final stem = source.name.replaceFirst(
      RegExp(r'\.pkt$', caseSensitive: false),
      '',
    );
    final file = await LabSubmissionService.inspectBytes(
      repaired,
      '$stem-repaired.pkt',
      project: lab.id,
    );
    final after = file.grade(lab);
    final prior = {
      for (final row in before.results) row.objective.id: row.status,
    };
    final changed = after.results.any(
      (row) =>
          row.earned && prior[row.objective.id] == LabObjectiveStatus.failed,
    );
    final regressed = after.results.any(
      (row) =>
          !row.earned && prior[row.objective.id] == LabObjectiveStatus.passed,
    );
    if (!changed ||
        regressed ||
        !_sameTopology(source.evidence, file.evidence)) {
      throw const LabSubmitError(
        'The repair did not pass regrading without a regression. The original file is intact.',
      );
    }
    return (
      file: file,
      changes: edits.map((edit) => edit.description).toList(),
      grade: after,
    );
  }

  static List<_LabConfigEdit> _edits(LabEvidence evidence, LabGrade grade) {
    if (!evidence.inventoryComplete) return const [];
    final edits = <_LabConfigEdit>[];
    for (final result in grade.results) {
      if (result.status != LabObjectiveStatus.failed) continue;
      final objective = result.objective;
      if (objective.type == LabRequirementType.trunkCarries) {
        final vlans = (objective.params['vlans'] as List? ?? const [])
            .whereType<int>()
            .toSet();
        edits.addAll(_trunkEdits(evidence, vlans));
      }
      if (objective.type == LabRequirementType.ospfAllInArea) {
        final expected = objective.params['area'];
        if (expected is! int || expected < 0) continue;
        for (final router in evidence.routers) {
          if (router.parsed.ospfProcesses != 1) continue;
          for (final rule in router.parsed.ospfNetworks.where(
            (row) => row.area != expected,
          )) {
            edits.add(
              _LabConfigEdit(
                router.name,
                'router ospf',
                'network ${rule.network} ${rule.wildcard} area ${rule.area}',
                'network ${rule.network} ${rule.wildcard} area $expected',
                '${router.name}: move ${rule.network} from area ${rule.area} to $expected',
              ),
            );
          }
        }
      }
      if (objective.type == LabRequirementType.dhcpRelay &&
          grade.results.where((row) => !row.earned).length == 1) {
        final gateway = objective.params['gateway'];
        final server = objective.params['server']?.toString() ?? '';
        if (LabIpv4.tryParse(server) == null || server.contains('/')) continue;
        final candidates = [
          for (final router in evidence.routers.where(
            (r) => r.configurationUsable,
          ))
            for (final port in router.parsed.interfaces.values)
              if (port.ipCidr == gateway) (router, port),
        ];
        if (candidates.length != 1) continue;
        final (router, port) = candidates.single;
        if (port.lines.any((line) => _helperLine.hasMatch(line))) continue;
        final addresses = port.lines.where(_ipAddressLine.hasMatch).toList();
        if (addresses.length != 1) continue;
        edits.add(
          _LabConfigEdit(
            router.name,
            'interface ${canonicalInterface(port.name)}',
            addresses.single,
            'ip helper-address $server',
            '${router.name} ${port.name}: relay DHCP to $server',
            insertAfter: true,
          ),
        );
      }
      if (objective.type == LabRequirementType.ospfNetworkArea) {
        final device = evidence.device('${objective.params['device']}');
        final expected = objective.params['area'];
        final target = objective.params['network'];
        if (device == null ||
            device.parsed.ospfProcesses != 1 ||
            expected is! int) {
          continue;
        }
        final rules = device.parsed.ospfNetworks
            .where(
              (rule) => rule.network == target && rule.wildcard == '0.0.0.3',
            )
            .toList();
        if (rules.length != 1 || rules.single.area == expected) continue;
        final rule = rules.single;
        edits.add(
          _LabConfigEdit(
            device.name,
            'router ospf',
            'network ${rule.network} ${rule.wildcard} area ${rule.area}',
            'network ${rule.network} ${rule.wildcard} area $expected',
            '${device.name}: move ${rule.network} from area ${rule.area} to $expected',
          ),
        );
      }
    }
    return edits;
  }

  static List<_LabConfigEdit> _trunkEdits(
    LabEvidence evidence,
    Set<int> vlans,
  ) {
    if (!evidence.inventoryComplete ||
        evidence.switchLinks.length != 1 ||
        vlans.isEmpty ||
        vlans.any((id) => id < 1 || id > 4094)) {
      return const [];
    }
    final link = evidence.switchLinks.single;
    final left = link.a.portFor(link.link.aIf);
    final right = link.b.portFor(link.link.bIf);
    final nativeA = left?.nativeVlan;
    final nativeB = right?.nativeVlan;
    if (nativeA == null ||
        nativeB == null ||
        vlans.any((v) => (nativeA == v) != (nativeB == v))) {
      // An allow-list-only repair cannot fix a service tagging mismatch.
      return const [];
    }
    final edits = <_LabConfigEdit>[];
    for (final (device, iface) in [
      (link.a, link.link.aIf),
      (link.b, link.link.bIf),
    ]) {
      final port = device.portFor(iface);
      final allowed = port?.trunkAllowed;
      if (port == null ||
          !port.isTrunk ||
          allowed == null ||
          !vlans.every(device.definesVlan)) {
        continue;
      }
      final missing = vlans.difference(allowed);
      if (missing.isEmpty) continue;
      final existing = port.lines.where(_allowLine.hasMatch).toList();
      if (existing.length != 1 || !_simpleAllowLine.hasMatch(existing.single)) {
        continue;
      }
      final updated = (allowed.union(vlans).toList()..sort()).join(',');
      edits.add(
        _LabConfigEdit(
          device.name,
          'interface ${canonicalInterface(port.name)}',
          existing.single,
          'switchport trunk allowed vlan $updated',
          '${device.name} ${port.name}: allow VLAN ${missing.join(', ')}',
        ),
      );
    }
    return edits;
  }

  static bool _sameTopology(LabEvidence a, LabEvidence b) {
    String shape(LabEvidence file) => jsonEncode([
      for (final row in file.devices) [row.name, row.type, row.model],
      for (final row in file.links) [row.a, row.aIf, row.b, row.bIf, row.cable],
    ]);
    return b.inventoryComplete && shape(a) == shape(b);
  }

  static final _allowLine = RegExp(
    r'^switchport trunk allowed vlan\s+',
    caseSensitive: false,
  );
  static final _helperLine = RegExp(
    r'^ip helper-address\b',
    caseSensitive: false,
  );
  static final _ipAddressLine = RegExp(
    r'^ip address\s+\d',
    caseSensitive: false,
  );
  static final _simpleAllowLine = RegExp(
    r'^switchport trunk allowed vlan\s+(?:none|\d+(?:-\d+)?(?:,\d+(?:-\d+)?)*)$',
    caseSensitive: false,
  );
}

class _LabConfigEdit {
  final String device;
  final String scope;
  final String before;
  final String after;
  final String description;
  final bool insertAfter;
  const _LabConfigEdit(
    this.device,
    this.scope,
    this.before,
    this.after,
    this.description, {
    this.insertAfter = false,
  });
}

Uint8List _applyEdits(Uint8List bytes, List<_LabConfigEdit> edits) {
  final seed = SeedLibrary.fromXml(utf8.decode(decryptPkt(bytes)));
  var doc = seed.document;
  for (final device in edits.map((edit) => edit.device).toSet()) {
    final blocks = seed.devices.where((block) => block.name == device).toList();
    if (blocks.length != 1) {
      throw const LabSubmitError('The repair target is ambiguous.');
    }
    final block = blocks.single.xml;
    final updated = block.replaceAllMapped(
      RegExp(r'<(RUNNINGCONFIG|STARTUPCONFIG)(?:\s[^>]*)?>([\s\S]*?)</\1>'),
      (tag) => _editConfigTag(
        tag.group(0)!,
        edits.where((edit) => edit.device == device),
        tag.group(1)!,
      ),
    );
    if (updated == block) {
      throw const LabSubmitError(
        'The exact saved configuration could not be updated.',
      );
    }
    doc = doc.replaceFirst(block, updated);
  }
  return encryptPkt(doc);
}

String _editConfigTag(
  String source,
  Iterable<_LabConfigEdit> edits,
  String tag,
) {
  final node = XmlDocument.parse(source).rootElement;
  final lines = node.findElements('LINE').toList();
  for (final edit in edits) {
    var scope = '';
    final matches = <XmlElement>[];
    for (final line in lines) {
      final text = line.innerText.trim().toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
      if (text.startsWith('interface ')) {
        scope = 'interface ${canonicalInterface(text.substring(10))}';
      } else if (text.startsWith('router ')) {
        scope = text.startsWith('router ospf ') ? 'router ospf' : '';
      } else if (text == '!' || text == 'exit' || text == 'end') {
        scope = '';
      } else if (scope == edit.scope && text == edit.before.toLowerCase()) {
        matches.add(line);
      }
    }
    if (matches.length != 1) {
      if (tag == 'STARTUPCONFIG' && matches.isEmpty) continue;
      throw const LabSubmitError(
        'The saved commands changed or matched more than once.',
      );
    }
    final match = matches.single;
    if (edit.insertAfter) {
      final added = match.copy();
      added.children
        ..clear()
        ..add(XmlText(edit.after));
      node.children.insert(node.children.indexOf(match) + 1, added);
    } else {
      match.children
        ..clear()
        ..add(XmlText(edit.after));
    }
  }
  return node.toXmlString();
}
