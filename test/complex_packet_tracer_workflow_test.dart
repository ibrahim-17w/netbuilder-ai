import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/packet_tracer/model_compatibility.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/validator_service.dart';
import 'package:xml/xml.dart';

import 'named_inventory_regression_test.dart' show nearLimitInventory;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const cases = [
    ('tri-site-services-48', nearLimitInventory, 48),
    (
      'campus-75',
      'Build a Packet Tracer campus network with 3 Cisco 2911 routers, 6 '
          'Catalyst 2960-24TT switches, 60 PCs, and 6 servers. Use OSPF area '
          '0, router-on-a-stick, VLAN 10 for users and VLAN 30 for servers.',
      75,
    ),
    (
      'large-campus-118',
      'Build a Packet Tracer network with 4 Cisco 2911 routers, 9 Catalyst '
          '2960-24TT switches, 96 PCs, and 9 servers. Use OSPF area 0, '
          'router-on-a-stick, VLAN 10 for users and VLAN 30 for servers.',
      118,
    ),
  ];
  for (final (id, brief, count) in cases) {
    test(id, () async {
      final timer = Stopwatch()..start();
      final keep = Platform.environment['NETBUILDER_KEEP_COMPLEX_LABS'] == '1';
      final root = keep
          ? await Directory('build/pilot-labs').create(recursive: true)
          : await Directory.systemTemp.createTemp('netbuilder-complex-lab-');
      if (!keep) addTearDown(() => root.delete(recursive: true));
      var intent = NetworkIntent.parseSimple(id, brief);
      if (id == 'tri-site-services-48') {
        final unsupported =
            PacketTracerModelCompatibility.unsupportedExactModels(
              intent,
            ).single;
        expect(unsupported.model, 'IP Phone-PT');
        expect(unsupported.count, 5);
        intent = PacketTracerModelCompatibility.applyChoice(
          intent,
          unsupported,
          '7960',
        );
      }
      final issues = ValidatorService.validate(
        intent,
        target: 'packet-tracer',
        offlineBuild: true,
      );
      if (keep) {
        stdout.writeln(
          '$id plan: ${intent.nodes.length} devices, ${intent.links.length}'
          ' links, ${intent.addressing.length} addresses, '
          'routing ${intent.routing}, VLANs ${intent.vlans}, '
          'validation ${issues.map((issue) => '${issue.severity}: ${issue.message}').toList()}',
        );
      }
      final payload = PacketTracerAdapter.autopilotPlan(intent);
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: payload,
        appDir: () async => root,
        outDir: () async => root,
        project: id,
        filename: '$id.pkt',
      );
      expect(built, isNotNull);
      final bytes = await built!.file.readAsBytes();
      final report = OnDevicePktBuilder.auditReport(
        bytes,
        includeConfigs: true,
      );
      final evidence = LabEvidence.fromAudit(report);
      if (keep) {
        stdout.writeln(
          '$id export: ${evidence.devices.length} devices, '
          '${evidence.links.length} links in ${timer.elapsedMilliseconds} ms; '
          'routers with OSPF ${evidence.routers.where((r) => r.parsed.ospfProcesses > 0).length}; '
          '${built.warnings.length} compiler notices',
        );
      }
      expect(intent.nodes, hasLength(count));
      expect(
        issues
            .where((issue) => issue.severity == 'error')
            .map((issue) => issue.message),
        isEmpty,
      );
      expect(evidence.inventoryComplete, isTrue);
      expect(
        evidence.devices.map((row) => row.name),
        unorderedEquals(intent.nodes.map((row) => row.name)),
      );
      expect(evidence.links, hasLength(intent.links.length));
      final usedPorts = [
        for (final row in evidence.links) ...[
          (row.a, canonicalInterface(row.aIf)),
          (row.b, canonicalInterface(row.bIf)),
        ],
      ];
      expect(usedPorts.toSet(), hasLength(usedPorts.length));
      final document = XmlDocument.parse(utf8.decode(decryptPkt(bytes)));
      final bridgeAddresses = document
          .findAllElements('BUILD_IN_ADDR')
          .map((element) => element.innerText)
          .toList();
      expect(
        bridgeAddresses.length,
        greaterThanOrEqualTo(evidence.switches.length),
      );
      expect(bridgeAddresses.toSet(), hasLength(bridgeAddresses.length));
      final macAddresses = [
        ...bridgeAddresses,
        for (final address in document.findAllElements('MACADDRESS'))
          address.innerText,
      ];
      for (final address in macAddresses) {
        expect(
          int.parse(address.substring(0, 2), radix: 16) & 3,
          2,
          reason: '$address must be locally administered unicast',
        );
      }
      for (final sw in evidence.switches) {
        final expectedVlans =
            id == 'tri-site-services-48' &&
                (sw.name.contains('EAST') || sw.name.contains('WEST'))
            ? [10, 20, 40, 99]
            : intent.vlans;
        expect(sw.vlanIds, containsAll(expectedVlans), reason: sw.name);
        if (id == 'tri-site-services-48' && !sw.name.contains('HQ')) {
          expect(sw.vlanIds, isNot(contains(30)), reason: sw.name);
        }
      }
      final nativeVlan = intent.vlans.contains(99) ? 99 : intent.vlans.first;
      for (final router in evidence.routers) {
        expect(
          router.config,
          contains('encapsulation dot1Q $nativeVlan native'),
          reason: router.name,
        );
      }
      if (id != 'tri-site-services-48') {
        for (final node in intent.nodes) {
          if (node.type != 'server' && node.type != 'pc') continue;
          final link = evidence.links
              .where((row) => row.a == node.name || row.b == node.name)
              .single;
          final other = link.a == node.name ? link.b : link.a;
          final port = link.a == node.name ? link.bIf : link.aIf;
          expect(
            evidence.device(other)?.portFor(port)?.accessVlan,
            node.type == 'pc' ? 10 : 30,
            reason: '${node.name} on $other $port',
          );
        }
      }
      expect(
        evidence.routers.where((row) => row.parsed.ospfProcesses > 0),
        hasLength(intent.nodes.where((row) => row.type == 'router').length),
      );
      String port(String name, String value) {
        final canonical = canonicalInterface(value);
        return (name.startsWith('AP-') || name.startsWith('IPPH-')) &&
                canonical == 'port0'
            ? 'f0'
            : canonical;
      }

      for (final exact in intent.links.where((row) => row.exactPorts)) {
        expect(
          evidence.links.any(
            (row) =>
                row.a == exact.a &&
                    row.b == exact.b &&
                    port(row.a, row.aIf) == port(exact.a, exact.aIf) &&
                    port(row.b, row.bIf) == port(exact.b, exact.bIf) ||
                row.b == exact.a &&
                    row.a == exact.b &&
                    port(row.b, row.bIf) == port(exact.a, exact.aIf) &&
                    port(row.a, row.aIf) == port(exact.b, exact.bIf),
          ),
          isTrue,
          reason: '${exact.a} ${exact.aIf}–${exact.b} ${exact.bIf}',
        );
      }
    });
  }
}
