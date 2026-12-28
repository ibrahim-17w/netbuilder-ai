// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
// Opt-in 317-device simulator interoperability benchmark. No real network activity.
// PowerShell: $env:NETBUILDER_RUN_317_BENCH='1'
// .\tool\with_flutter_lock.ps1 flutter test --no-pub test/native_317_benchmark_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Offset, Size;
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:crypto/crypto.dart';
import 'package:net_builder/widgets/save_expected_checks_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:shared_preferences/shared_preferences.dart';

NetworkIntent _campuses() {
  final nodes = <NetNode>[];
  final links = <NetLink>[];
  final addresses = <InterfaceAddr>[];
  for (var campus = 1; campus <= 2; campus++) {
    final rooms = campus == 1 ? 8 : 7;
    final core = 'Core$campus';
    nodes.add(NetNode(name: core, type: 'switch', model: '2960'));
    for (var room = 1; room <= rooms; room++) {
      final sw = 'Access${campus}_$room';
      nodes.add(NetNode(name: sw, type: 'switch', model: '2960'));
      links.add(
        NetLink(
          a: core,
          aIf: 'FastEthernet0/$room',
          b: sw,
          bIf: 'GigabitEthernet0/1',
          cable: 'copper-cross',
          exactPorts: true,
        ),
      );
      for (var n = 1; n <= 20; n++) {
        final host = (room - 1) * 20 + n;
        final pc = 'PC${campus}_$host';
        final ip = '192.168.$campus.$host';
        nodes.add(NetNode(name: pc, type: 'pc', mgmtIp: ip));
        addresses.add(
          InterfaceAddr(node: pc, iface: 'FastEthernet0', ipCidr: '$ip/24'),
        );
        links.add(
          NetLink(
            a: sw,
            aIf: 'FastEthernet0/$n',
            b: pc,
            bIf: 'FastEthernet0',
            cable: 'copper',
            exactPorts: true,
          ),
        );
      }
    }
  }
  return NetworkIntent(
    projectName: 'Isolated campus benchmark 317',
    nodes: nodes,
    links: links,
    addressing: addresses,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '317-device saved lab round trip and modeled endpoint probes',
    () async {
      SharedPreferences.setMockInitialValues({});
      final folder = await Directory.systemTemp.createTemp(
        'netbuilder-317-bench-',
      );
      final results = <String, dynamic>{
        'fixture':
            'two disconnected campuses, 300 PCs, 17 switches, 315 cables',
        'nativePacketTracer': 'NOT TESTED by the app benchmark',
        'nativePings': <Object>[],
      };
      Future<T> timed<T>(String name, Future<T> Function() operation) async {
        final clock = Stopwatch()..start();
        try {
          return await operation();
        } finally {
          results['${name}Ms'] = clock.elapsedMilliseconds;
        }
      }

      final intent = _campuses();
      final plan = PacketTracerAdapter.autopilotPlan(intent);
      final positions = (plan['layout'] as Map)['positions'] as Map;
      expect(positions, hasLength(317));
      final compactCanvas = layoutPlan(intent, const Size(400, 600));
      final desktopCanvas = layoutPlan(intent, const Size(1600, 900));
      final expectedPreview = {
        for (final e in positions.entries)
          e.key: Offset(
            (e.value[0] as num).toDouble(),
            (e.value[1] as num).toDouble(),
          ),
      };
      expect(
        compactCanvas,
        expectedPreview,
        reason: 'phone preview matches saved logical geometry',
      );
      expect(
        desktopCanvas,
        expectedPreview,
        reason: 'desktop preview matches saved logical geometry',
      );
      expect(positions.values.map((p) => p.toString()).toSet(), hasLength(317));
      final coords = positions.values.cast<List<int>>();
      final width =
          coords.map((p) => p[0]).reduce((a, b) => a > b ? a : b) -
          coords.map((p) => p[0]).reduce((a, b) => a < b ? a : b);
      final height =
          coords.map((p) => p[1]).reduce((a, b) => a > b ? a : b) -
          coords.map((p) => p[1]).reduce((a, b) => a < b ? a : b);
      expect(width / height, inInclusiveRange(1.2, 3.0));
      double dist2(String a, String b) {
        final p = positions[a] as List<int>, q = positions[b] as List<int>;
        return ((p[0] - q[0]) * (p[0] - q[0]) + (p[1] - q[1]) * (p[1] - q[1]))
            .toDouble();
      }

      final access = positions.keys
          .cast<String>()
          .where((n) => n.startsWith('Access'))
          .toList();
      for (final l in intent.links.where((l) => l.b.startsWith('PC'))) {
        expect(
          access
              .where((other) => other != l.a)
              .every((other) => dist2(l.a, l.b) < dist2(other, l.b)),
          isTrue,
        );
      }
      final override = PacketTracerAdapter.autopilotPlan(
        intent,
        layout: {'style': 'ring'},
      );
      expect(
        (override['layout'] as Map)['positions'],
        isNot(equals(positions)),
      );
      expect(override['steps'], equals(plan['steps']));
      final ringIntent = intent.copyWith(notes: const ['layout: ring']);
      expect(PacketTracerAdapter.automaticCampusPositions(ringIntent), isEmpty);
      expect(
        PacketTracerAdapter.autopilotPlan(ringIntent)['layout'],
        override['layout'],
      );
      final legacyImport = intent.copyWith(
        planningSource: 'packet-tracer-import',
      );
      expect(
        PacketTracerAdapter.automaticCampusPositions(legacyImport),
        isEmpty,
      );
      expect(
        PacketTracerAdapter.autopilotPlan(legacyImport).containsKey('layout'),
        isFalse,
      );
      const pinnedPoint = Offset(200, 250);
      final pinned = legacyImport.copyWith(
        layout: const {'Core1': pinnedPoint},
      );
      expect(layoutPlan(pinned, const Size(400, 600))['Core1'], pinnedPoint);
      final pinnedExport = PacketTracerAdapter.autopilotPlan(pinned);
      expect((pinnedExport['layout'] as Map)['positions']['Core1'], [200, 250]);
      expect(pinnedExport['steps'], equals(plan['steps']));
      results['layoutBounds'] = {
        'width': width,
        'height': height,
        'accessGroups': access.length,
      };
      final actual = await timed(
        'export',
        () => OnDevicePktBuilder.buildFromPlan(
          plan: plan,
          appDir: () async => folder,
          outDir: () async => folder,
          filename: 'NetBuilder-317-benchmark.pkt',
        ),
      );
      expect(actual, isNotNull);
      final file = actual!.file;
      final evidence = await timed(
        'netbuilderRead',
        () => PktCaptureAnalysis.audit(file.path, includeConfigs: true),
      );
      final reopened = evidence['devices'] as List;
      expect(reopened, hasLength(317));
      for (final device in reopened.cast<Map>()) {
        final saved = device['position'] as Map;
        expect(
          [saved['x'], saved['y']],
          positions[device['name']],
          reason: 'saved location of ${device["name"]}',
        );
      }
      final view = PktAnalysisChat.snapshot(
        evidence,
        path: '',
        name: 'NetBuilder-317-benchmark.pkt',
        forPing: true,
      );
      final fingerprint = (await sha256.bind(file.openRead()).first).toString();
      final handoff = buildExpectedChecks(
        hash: fingerprint,
        audit: evidence,
        endpointNames: const ['PC1_1', 'PC2_140'],
      );
      final handoffRows = (handoff['orderedChecks'] as List).cast<Map>();
      expect(handoffRows[2]['nativeCommand'], 'ping 192.168.2.140');
      expect(handoffRows[3]['nativeCommand'], 'ping 192.168.1.1');
      expect(handoffRows.every((row) => row['observed'] == null), isTrue);
      results['artifactSha256'] = fingerprint;
      final reports = <Map<String, dynamic>>[];
      final contract =
          jsonDecode(await File('docs/native-317-expected.json').readAsString())
              as Map<String, dynamic>;
      final cases = contract['orderedChecks'] as List;
      expect(cases, hasLength(4));
      expect(cases.map((item) => item['id']).toSet(), hasLength(4));
      for (final c in cases.cast<Map<String, dynamic>>()) {
        final v = PktAnalysisChat.checkPing(
          view,
          source: c['source'] as String,
          destination: c['destination'] as String,
        );
        reports.add({
          ...c,
          'offlineVerdict': v.pingStatus.name,
          'nativeResult': 'unobserved',
        });
      }
      results.addAll({
        'devices': view['deviceCount'],
        'links': (evidence['links'] as List?)?.length,
        'bytes': await file.length(),
        'output': file.path,
        'modeledProbes': reports,
      });
      final report = File(
        '${folder.path}${Platform.pathSeparator}benchmark.json',
      );
      await report.writeAsString(
        const JsonEncoder.withIndent('  ').convert(results),
      );
      print('NETBUILDER_317: ${jsonEncode(results)}');
      expect(view['deviceCount'], 317);
      expect((evidence['links'] as List).length, 315);
      for (final entry in reports) {
        expect(
          entry['offlineVerdict'],
          entry['expectedReachable'] == true
              ? PktPingStatus.likelyReachable.name
              : PktPingStatus.blocked.name,
          reason: 'offline probe ${entry['source']} -> ${entry['destination']}',
        );
      }
    },
    skip: Platform.environment['NETBUILDER_RUN_317_BENCH'] != '1',
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
