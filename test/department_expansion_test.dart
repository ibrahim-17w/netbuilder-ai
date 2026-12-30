import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/department_expansion.dart';
import 'package:net_builder/services/local_campus_extension.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/local_plan_preflight.dart';

import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'expansion preserves original LAN and reserves VLAN and subnet',
    () async {
      final p = NetworkIntent(
        projectName: 'Campus',
        nodes: const [
          NetNode(name: 'R1', type: 'router', model: '2911'),
          NetNode(name: 'Old', type: 'switch', model: '2960-24TT'),
        ],
        links: const [
          NetLink(
            a: 'R1',
            aIf: 'GigabitEthernet0/0',
            b: 'Old',
            bIf: 'GigabitEthernet0/1',
          ),
        ],
        addressing: const [
          InterfaceAddr(
            node: 'R1',
            iface: 'GigabitEthernet0/0',
            ipCidr: '192.168.1.1/24',
          ),
        ],
        notes: [
          const PlanReservation('ip', '10.0.0.0/24', 'held').encode(),
          const PlanReservation('vlan', '10', 'held').encode(),
        ],
      );
      final req = ExpansionProposal.prepare(p, 'Arts', '25')!;
      final d = DepartmentExpansion.build(req, printers: 2, ssid: 'Arts');
      expect(d.subnet, '10.0.1.0/27');
      expect(d.vlan, 20);
      expect(d.switches, 2);
      expect(d.plan.links.length, 31);
      expect(CiscoAdapter.render(d.plan)['Old'], CiscoAdapter.render(p)['Old']);
      expect(
        CiscoAdapter.render(d.plan)['R1'],
        contains('ip dhcp pool LAN_10_0_1_0'),
      );
      expect(CiscoAdapter.render(d.plan)['R1'], isNot(contains('LAN_192')));
      expect(CiscoAdapter.render(d.plan)['D20-SW1'], contains('vlan 20'));
      expect(
        () => DepartmentExpansion.build(req, network: '192.168.1.0/24'),
        throwsFormatException,
      );
      expect(DepartmentExpansion.build(req, switchName: 'Old').reused, 23);
      expect(p.nodes.length, 2);
      final built = await buildPkt(
        plan: PacketTracerAdapter.autopilotPlan(d.plan),
        library: await PktTemplateLibrary.loadBundled(),
        project: d.plan.projectName,
      );
      final back = PktPlanImportService.fromBytes(encryptPkt(built.xml)).intent;
      expect(
        back.nodes.length,
        d.plan.nodes.length,
        reason: built.warnings.join('\n'),
      );
      expect(
        back.links.length,
        d.plan.links.length,
        reason: built.warnings.join('\n'),
      );
      expect(
        back.addressing.any((a) => a.node == 'R1' && a.ipCidr == '10.0.1.1/27'),
        isTrue,
      );
    },
  );
}
