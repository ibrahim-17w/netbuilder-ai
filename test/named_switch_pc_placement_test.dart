import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lab = 'Build 2 routers, 2 switches, 4 PCs and 1 server.';
NetworkIntent parse(String brief) =>
    NetworkIntent.parseSimple('named-target', brief);
RequestCoordinatorOutcome edit(
  NetworkIntent original,
  String turn, {
  String previousBrief = _lab,
  String target = 'packet-tracer',
}) {
  final legacy = NetworkIntent.followUp(
    previous: original,
    previousBrief: previousBrief,
    brief: turn,
    parsed: parse(turn),
    project: 'named-target',
  );
  return RequestCoordinator.coordinate(
    text: turn,
    turnId: 'new',
    conversationId: 'test',
    target: target,
    projectId: 'test',
    base: original,
    legacyCandidate: legacy.plan,
    legacyBrief: legacy.brief,
    baseBrief: previousBrief,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a named placement without a standing plan cannot create a new topology',
    () {
      const command = 'Add 1 PC to SW2';
      final result = RequestCoordinator.coordinate(
        text: command,
        turnId: 'no-plan',
        base: null,
        conversationId: 'test',
        projectId: 'test',
        target: 'packet-tracer',
        legacyBrief: command,
        legacyCandidate: parse(command),
      );
      expect(result.isBlocked, isTrue);
      expect(result.candidate, isNull);
      expect(
        result.interpretation.issues.map((i) => i.code),
        contains('named_switch_needs_existing_plan'),
      );
    },
  );
  test('exact SW2 request preserves every prior saved cable and IPv4 row', () {
    final original = parse(_lab);
    final before = original.toJson();
    final result = edit(original, 'Add 2 PCs to SW2');
    expect(
      result.isBlocked,
      isFalse,
      reason: result.interpretation.issues.map((i) => i.message).join(' '),
    );
    final plan = result.candidate!;
    expect(original.toJson(), before);
    expect(plan.nodes.length, original.nodes.length + 2);
    expect(
      plan.links.take(original.links.length).map((l) => l.toJson()),
      original.links.map((l) => l.toJson()),
    );
    expect(
      plan.addressing.take(original.addressing.length).map((a) => a.toJson()),
      original.addressing.map((a) => a.toJson()),
    );
    final oldPorts = original.links
        .expand(
          (l) => [
            if (l.a == 'SW2') ptPortName(l.aIf),
            if (l.b == 'SW2') ptPortName(l.bIf),
          ],
        )
        .toSet();
    final newLinks = plan.links.skip(original.links.length).toList();
    expect(newLinks.map((l) => l.a).toSet(), {'SW2'});
    expect(newLinks.map((l) => l.exactPorts).toSet(), {true});
    expect(
      newLinks.map((l) => ptPortName(l.aIf)).toSet().intersection(oldPorts),
      isEmpty,
    );
    final addrs = plan.addressing
        .map((a) => a.ipCidr.split('/').first)
        .toList();
    expect(addrs.toSet(), hasLength(addrs.length));
    expect(
      PacketTracerAdapter.endpointIpConfig(plan, 'PC5')['gw'],
      PacketTracerAdapter.endpointIpConfig(original, 'PC3')['gw'],
    );
  });

  const cases = <(String, String, String, String?)>[
    (_lab, 'Add 1 PC to SW99', 'packet-tracer', 'No single switch named'),
    (_lab, 'Add 1 PC to SW1 or SW2', 'packet-tracer', null),
    (_lab, 'Add 1 PC to SW2 and change routing to OSPF', 'packet-tracer', null),
    (_lab, 'Add 1 PC to SW1', 'gns3', 'requires the local Packet Tracer'),
    (
      'Build 1 router, 1 switch and 23 PCs.',
      'Add 1 PC to SW1',
      'packet-tracer',
      'free compatible access ports',
    ),
    (
      'Build 1 router, 1 switch and 1 PC on LAN 10.25.2.0/30.',
      'Add 1 PC to SW1',
      'packet-tracer',
      'unused IPv4 addresses',
    ),
    (
      'Build 1 router, 1 switch and 2 PCs on VLANs 10 and 20.',
      'Add 1 PC to SW1',
      'packet-tracer',
      'plain static IPv4 LAN',
    ),
    (
      'Build 1 router, 1 switch and 1 PC and 1 server. SRV1: DHCP.',
      'Add 1 PC to SW1',
      'packet-tracer',
      'plain static IPv4 LAN',
    ),
  ];
  for (final row in cases) {
    test('no partial mutation: ${row.$1} ${row.$2} ${row.$3}', () {
      final original = parse(row.$1);
      final before = original.toJson();
      final result = edit(
        original,
        row.$2,
        previousBrief: row.$1,
        target: row.$3,
      );
      expect(
        result.isBlocked,
        isTrue,
        reason: result.interpretation.issues.map((i) => i.message).join(' '),
      );
      expect(result.candidate, isNull);
      expect(result.changeSet, isNull);
      if (row.$4 != null) {
        expect(
          result.interpretation.issues.map((i) => i.message).join(' '),
          contains(row.$4),
        );
      }
      expect(original.toJson(), before);
    });
  }

  test(
    'named placement retains both physical endpoints and IPv4 on .pkt reopen',
    () async {
      SharedPreferences.setMockInitialValues({});
      final original = parse(_lab);
      final plan = edit(original, 'Add 1 PC to SW2').candidate!;
      final newLink = plan.links.last;
      final cfg = PacketTracerAdapter.endpointIpConfig(plan, newLink.b);
      final folder = await Directory.systemTemp.createTemp('nb-named-switch-');
      addTearDown(() => folder.delete(recursive: true));
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(plan),
        appDir: () async => folder,
        outDir: () async => folder,
        filename: 'named-placement.pkt',
      );
      expect(built, isNotNull);
      final audit = await PktCaptureAnalysis.audit(built!.file.path);
      final links = (audit['links'] as List).cast<Map>();
      final saved = links.singleWhere(
        (l) => l['a'] == 'SW2' && l['b'] == 'PC5',
      );
      expect(ptPortName(saved['aIf'] as String), ptPortName(newLink.aIf));
      expect(ptPortName(saved['bIf'] as String), ptPortName(newLink.bIf));
      final savedPc = (audit['devices'] as List).cast<Map>().singleWhere(
        (d) => d['name'] == 'PC5',
      );
      final port = (savedPc['interfaces'] as List).cast<Map>().singleWhere(
        (p) => p['ip'] == cfg['ip'],
      );
      expect(port['mask'], cfg['mask']);
      expect(port['gateway'], cfg['gw']);
    },
  );
}
