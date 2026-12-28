import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/tagged_services_lab.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_hard_1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  for (final r in rows.where((x) => x['family'] == 'services')) {
    test(r['id'] as String, () async {
      final p = TaggedServicesLab.draft(
        'local-device-test',
        r['prompt'] as String,
      );
      expect(p, isNotNull);
      final plan = p!;
      final i = r['i'] as int;
      final expectedStaff = 57 + 2 * i, expectedGuest = 20 + i;
      final staffBlock = i < 3 ? 64 : 128;
      final base = '192.168.${40 + i}';
      final guestGateway = '$base.${staffBlock + 1}';
      final serverIp = '$base.${staffBlock + 34}';
      final v = [110 + i, 120 + i, 130 + i];
      expect(
        plan.nodes.where((n) => n.name.startsWith('PC-Staff')).length,
        expectedStaff,
      );
      expect(
        plan.nodes.where((n) => n.name.startsWith('PC-Guest')).length,
        expectedGuest,
      );
      final unique = <String>{};
      for (final l in plan.links) {
        expect(unique.add(l.a + l.aIf), true);
        expect(unique.add(l.b + l.bIf), true);
      }
      final services = PacketTracerAdapter.serverServices(plan, 'DHCP1');
      expect((services['dhcp']!['pools'] as List).length, 2);
      expect(services['dns']!['records'].toString(), contains(serverIp));
      expect(services['http']!['on'], true);
      final text = PacketTracerAdapter.deviceConfigs(plan)['R1']!;
      expect(text, contains('ip access-group GUEST_IN in'));
      expect(
        RegExp(
          'ip helper-address ${RegExp.escape(serverIp)}',
        ).allMatches(text).length,
        2,
      );
      for (final vlan in v) {
        expect(text, contains('encapsulation dot1Q $vlan\n'));
      }
      if (r['lang'] == 'en' && r['style'] == 'clean') {
        final lib = await PktTemplateLibrary.loadBundled();
        final built = await buildPkt(
          plan: PacketTracerAdapter.autopilotPlan(plan),
          library: lib,
          project: 'isolated-test',
        );
        expect(built.complete, true);
        expect(built.deviceCount, plan.nodes.length);
        expect(built.linkCount, plan.links.length);
        expect(built.xml, contains('ip access-group GUEST_IN in'));
        expect(built.xml, contains('encapsulation dot1Q ${v[1]}'));
        expect(built.xml, contains('ip helper-address $serverIp'));
        expect(
          built.xml,
          contains('<DEFAULT_ROUTER>$guestGateway</DEFAULT_ROUTER>'),
        );
        expect(built.xml, contains('<DNS_SERVER>$serverIp</DNS_SERVER>'));
        expect(built.xml, contains('lab.example'));
      }
    });
  }
}
