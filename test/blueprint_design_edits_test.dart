import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';
import 'package:net_builder/services/blueprint_design_edits.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const base = NetworkIntent(
    projectName: 'Lab',
    nodes: [
      NetNode(name: 'A', siteId: 'West', type: 'switch', model: '2960'),
      NetNode(name: 'Desk', siteId: 'West', type: 'pc', mgmtIp: '10.0.0.2'),
      NetNode(name: 'Core', type: 'switch', model: '2960'),
    ],
    links: [
      NetLink(a: 'A', aIf: 'FastEthernet0/1', b: 'Desk', bIf: 'FastEthernet0'),
      NetLink(
        a: 'A',
        aIf: 'GigabitEthernet0/1',
        b: 'Core',
        bIf: 'GigabitEthernet0/1',
      ),
    ],
    addressing: [
      InterfaceAddr(
        node: 'Desk',
        iface: 'FastEthernet0',
        ipCidr: '10.0.0.2/24',
      ),
    ],
    vlans: [2],
  );
  test(
    'department forks require a verified, unused uplink and fresh address space',
    () {
      final r = BlueprintDesignEdits.addDepartment(
        base,
        'West',
        'East',
        'Core',
        'GigabitEthernet0/2',
      );
      expect(r.candidate, isNotNull, reason: r.detail);
      final p = r.candidate!;
      expect(p.nodes.length, 5);
      expect(p.vlans, [2, 3]);
      expect(p.addressing.last.ipCidr, '10.0.1.2/24');
      expect(p.links.last.bIf, 'GigabitEthernet0/2');
      expect(base.nodes.length, 3);
      for (final port in ['GigabitEthernet0/1', 'Bogus0/0']) {
        expect(
          BlueprintDesignEdits.addDepartment(
            base,
            'West',
            'East',
            'Core',
            port,
          ).candidate,
          isNull,
        );
      }
    },
  );
  test(
    'hardware swaps preserve wiring and reject absent ports without mutation',
    () {
      final target = PacketTracerCatalog.instance.device('3560-24PS')!;
      final ok = BlueprintDesignEdits.swap(
        base,
        'A',
        target,
        target.variants.first,
      );
      expect(ok.candidate, isNotNull, reason: ok.detail);
      expect(ok.candidate!.links, same(base.links));
      expect(ok.candidate!.addressing, same(base.addressing));
      expect(base.nodes.first.model, '2960');
      final bad = base.copyWith(
        links: [
          ...base.links,
          const NetLink(
            a: 'A',
            aIf: 'Serial99/0',
            b: 'Core',
            bIf: 'Serial0/0',
            cable: 'serial',
          ),
        ],
      );
      final stopped = BlueprintDesignEdits.swap(
        bad,
        'A',
        target,
        target.variants.first,
      );
      expect(stopped.candidate, isNull);
      expect(stopped.detail, contains('Serial99/0'));
    },
  );
  for (final text in ['ad 12 pc', 'أضف 12 حاسوب']) {
    test('saved-file parity after historical counted edit: $text', () async {
      SharedPreferences.setMockInitialValues({});
      const brief = '3 routers, 3 switches, 1 PC and 1 server';
      final orig = NetworkIntent.parseSimple('lab', brief);
      final req = ChatTurnContinuity.editText(text, hasPlan: true);
      final legacy = NetworkIntent.followUp(
        previous: orig,
        previousBrief: brief,
        brief: req,
        parsed: NetworkIntent.parseSimple('lab', req),
        project: 'lab',
      );
      final reply = RequestCoordinator.coordinate(
        text: req,
        turnId: 'edit',
        conversationId: 'lab',
        projectId: 'lab',
        target: 'packet-tracer',
        base: orig,
        legacyCandidate: legacy.plan,
        legacyBrief: req,
      );
      expect(reply.isBlocked, isFalse);
      final p = reply.candidate!;
      expect(p.nodes.where((n) => n.type == 'pc'), hasLength(13));
      final dir = await Directory.systemTemp.createTemp('nb-brief-reopen-');
      addTearDown(() => dir.delete(recursive: true));
      final built = await OnDevicePktBuilder.buildFromPlan(
        plan: PacketTracerAdapter.autopilotPlan(p),
        appDir: () async => dir,
        outDir: () async => dir,
        filename: 'edited.pkt',
      );
      expect(built, isNotNull);
      final result = await PktCaptureAnalysis.audit(
        built!.file.path,
        includeConfigs: true,
      );
      final rows = (result['devices'] as List).cast<Map>();
      expect(
        rows.map((n) => n['name']).toSet(),
        p.nodes.map((n) => n.name).toSet(),
      );
      expect(
        (result['links'] ?? result['cables']) as List,
        hasLength(p.links.length),
      );
    });
  }
}
