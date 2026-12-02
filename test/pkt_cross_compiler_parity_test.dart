import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:xml/xml.dart';

String? _findPython() {
  const candidates = [
    '.venv/Scripts/python.exe',
    '.venv/bin/python',
    'python3',
    'python',
  ];
  for (final cmd in candidates) {
    try {
      final res = Process.runSync(cmd, const ['--version']);
      if (res.exitCode == 0) return cmd;
    } catch (_) {}
  }
  return null;
}

Future<Map<String, dynamic>> _runPythonBuilder({
  required String pythonExe,
  required Map<String, dynamic> plan,
  required String project,
}) async {
  final proc = await Process.start(pythonExe, const [
    'tool/run_py_pkt_builder.py',
  ]);
  proc.stdin.write(jsonEncode({'plan': plan, 'project': project}));
  await proc.stdin.close();
  final stdoutFuture = proc.stdout.transform(utf8.decoder).join();
  final stderrFuture = proc.stderr.transform(utf8.decoder).join();
  final code = await proc.exitCode;
  final stdoutText = await stdoutFuture;
  final stderrText = await stderrFuture;
  if (code != 0) {
    fail('Python builder failed (exit $code): $stderrText');
  }
  return jsonDecode(stdoutText) as Map<String, dynamic>;
}

({Map<String, String> bridgeMacs, Map<String, List<int>> switchVlans})
_extractDartXmlFacts(PktEngineBuild built) {
  final doc = XmlDocument.parse(built.xml);
  final kindByName = {
    for (final dev in built.devices)
      '${dev['name'] ?? ''}': '${dev['type'] ?? ''}'.toLowerCase(),
  };
  final bridgeMacs = <String, String>{};
  final switchVlans = <String, List<int>>{};
  for (final device in doc.findAllElements('DEVICE')) {
    final name = device.findAllElements('NAME').firstOrNull?.innerText.trim();
    if (name == null || name.isEmpty) continue;
    final addr = device
        .findAllElements('BUILD_IN_ADDR')
        .firstOrNull
        ?.innerText
        .trim();
    if (addr != null && addr.isNotEmpty) {
      bridgeMacs[name] = addr;
    }
    if (kindByName[name] == 'switch') {
      final ids = <int>{};
      final vlans = device.findAllElements('VLANS').firstOrNull;
      if (vlans != null) {
        for (final vlan in vlans.findElements('VLAN')) {
          final numAttr = vlan.getAttribute('number');
          final id = numAttr == null ? null : int.tryParse(numAttr);
          if (id != null) ids.add(id);
        }
      }
      switchVlans[name] = ids.toList()..sort();
    }
  }
  return (bridgeMacs: bridgeMacs, switchVlans: switchVlans);
}

void _assertValidLocalUnicastMac(String mac, String label) {
  final clean = mac.replaceAll('.', '').trim();
  expect(
    clean,
    matches(RegExp(r'^[0-9A-Fa-f]{12}$')),
    reason: '$label bridge MAC "$mac" must be 12 hex digits',
  );
  final firstByte = int.parse(clean.substring(0, 2), radix: 16);
  expect(
    firstByte & 0x01,
    0,
    reason: '$label bridge MAC "$mac" must have unicast bit clear',
  );
  expect(
    firstByte & 0x02,
    isNonZero,
    reason: '$label bridge MAC "$mac" must have locally-administered bit set',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pythonExe = _findPython();
  late PktTemplateLibrary library;

  setUpAll(() async {
    library = await PktTemplateLibrary.loadBundled();
  });

  Future<Map<String, dynamic>> loadFixture(String path) async =>
      jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;

  Future<void> verifyParity(String name, Map<String, dynamic> plan) async {
    if (pythonExe == null) {
      fail(
        'No Python interpreter found to cross-check Dart vs Python builder.',
      );
    }
    final dartBuilt = await buildPkt(
      plan: plan,
      library: library,
      project: name,
    );
    final pyBuilt = await _runPythonBuilder(
      pythonExe: pythonExe,
      plan: plan,
      project: name,
    );

    expect(dartBuilt.status, pyBuilt['status'], reason: '$name status');
    expect(dartBuilt.complete, pyBuilt['complete'], reason: '$name complete');
    expect(
      dartBuilt.deviceCount,
      pyBuilt['deviceCount'],
      reason: '$name deviceCount',
    );
    expect(
      dartBuilt.linkCount,
      pyBuilt['linkCount'],
      reason: '$name linkCount',
    );
    expect(
      dartBuilt.plannedDevices,
      pyBuilt['plannedDevices'],
      reason: '$name plannedDevices',
    );
    expect(
      dartBuilt.plannedLinks,
      pyBuilt['plannedLinks'],
      reason: '$name plannedLinks',
    );

    final dartDevices = {for (final d in dartBuilt.devices) '${d['name']}': d};
    final pyDevices = {
      for (final d in (pyBuilt['devices'] as List).cast<Map>())
        '${d['name']}': d,
    };
    expect(
      dartDevices.keys.toSet(),
      pyDevices.keys.toSet(),
      reason: '$name device names',
    );
    for (final devName in dartDevices.keys) {
      final d = dartDevices[devName]!;
      final p = pyDevices[devName]!;
      expect(d['model'], p['model'], reason: '$name $devName model');
      expect(d['template'], p['template'], reason: '$name $devName template');
      expect(d['ports'], p['ports'], reason: '$name $devName ports');
      expect(
        d['configLines'],
        p['configLines'],
        reason: '$name $devName configLines',
      );
    }

    List<String> linkTuples(List<dynamic> links) => [
      for (final l in links.cast<Map>())
        '${l['a']}:${l['aIf']}<->${l['b']}:${l['bIf']}',
    ];
    expect(
      linkTuples(dartBuilt.links),
      linkTuples(pyBuilt['links'] as List),
      reason: '$name links',
    );

    final dartMissingDevices = [
      for (final m in dartBuilt.missingDevices) '${m['name']}',
    ]..sort();
    final pyMissingDevices = [
      for (final m in (pyBuilt['missingDevices'] as List).cast<Map>())
        '${m['name']}',
    ]..sort();
    expect(
      dartMissingDevices,
      pyMissingDevices,
      reason: '$name missingDevices',
    );

    List<String> missingLinkPairs(List<dynamic> links) =>
        [for (final m in links.cast<Map>()) '${m['a']}-${m['b']}']..sort();
    expect(
      missingLinkPairs(dartBuilt.missingLinks),
      missingLinkPairs(pyBuilt['missingLinks'] as List),
      reason: '$name missingLinks',
    );

    final dartFacts = _extractDartXmlFacts(dartBuilt);
    final pyBridgeMacs = Map<String, String>.from(pyBuilt['bridgeMacs'] as Map);
    final pySwitchVlans = {
      for (final entry in (pyBuilt['switchVlans'] as Map).entries)
        '${entry.key}': List<int>.from(entry.value as List),
    };

    expect(dartFacts.switchVlans, pySwitchVlans, reason: '$name switchVlans');

    final switchNames = dartFacts.switchVlans.keys.toList();
    if (switchNames.isNotEmpty) {
      final dartSwitchMacs = <String>{};
      final pySwitchMacs = <String>{};
      for (final sw in switchNames) {
        final dMac = dartFacts.bridgeMacs[sw] ?? '';
        final pMac = pyBridgeMacs[sw] ?? '';
        expect(dMac, isNotEmpty, reason: '$name Dart $sw bridge MAC');
        expect(pMac, isNotEmpty, reason: '$name Python $sw bridge MAC');
        _assertValidLocalUnicastMac(dMac, '$name Dart $sw');
        _assertValidLocalUnicastMac(pMac, '$name Python $sw');
        dartSwitchMacs.add(dMac);
        pySwitchMacs.add(pMac);
      }
      expect(
        dartSwitchMacs,
        hasLength(switchNames.length),
        reason: '$name Dart switches must have unique bridge MACs',
      );
      expect(
        pySwitchMacs,
        hasLength(switchNames.length),
        reason: '$name Python switches must have unique bridge MACs',
      );
    }
  }

  test('office fixture parity', () async {
    final plan = await loadFixture('test/fixtures/plan_office.json');
    await verifyParity('parity-office', plan);
  });

  test('office2 fixture parity', () async {
    final plan = await loadFixture('test/fixtures/plan_office2.json');
    await verifyParity('parity-office2', plan);
  });

  test('multi-switch inter-VLAN OSPF campus parity', () async {
    final intent = NetworkIntent.parseSimple(
      'campus-parity',
      'Build a Packet Tracer network with 2 Cisco 2911 routers, 3 Catalyst '
          '2960-24TT switches, 6 PCs, and 2 servers. Use OSPF area 0, '
          'router-on-a-stick, VLAN 10 for users and VLAN 30 for servers.',
    );
    await verifyParity(
      'campus-parity',
      PacketTracerAdapter.autopilotPlan(intent),
    );
  });

  test('printer and server services parity', () async {
    final intent = NetworkIntent.parseSimple(
      'services-parity',
      '1 router, 1 switch, 2 PCs, 2 printers, and 1 server with DHCP, DNS, '
          'and HTTP.',
    );
    await verifyParity(
      'services-parity',
      PacketTracerAdapter.autopilotPlan(intent),
    );
  });

  test('incomplete export (console cable) parity', () async {
    final plan = {
      'project': 'console-parity',
      'steps': [
        {
          'action': 'create_nodes',
          'nodes': [
            {'name': 'R1', 'type': 'router'},
            {'name': 'PC1', 'type': 'pc'},
          ],
        },
        {
          'action': 'create_links',
          'links': [
            {
              'a': 'PC1',
              'aIf': 'Console',
              'b': 'R1',
              'bIf': 'Console',
              'cable': 'console',
            },
          ],
        },
      ],
    };
    await verifyParity('console-parity', plan);
  });
}
