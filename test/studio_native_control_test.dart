import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/department_expansion.dart';
import 'package:net_builder/services/local_campus_extension.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('small static native control', () async {
    const initial = NetworkIntent(
      projectName: 'Studio',
      nodes: [NetNode(name: 'R1', type: 'router', model: '2911')],
    );
    final p = DepartmentExpansion.build(
      ExpansionProposal.prepare(initial, 'Lab', '2')!,
      dhcp: false,
    ).plan;
    final result = await buildPkt(
      plan: PacketTracerAdapter.autopilotPlan(p),
      library: await PktTemplateLibrary.loadBundled(),
      project: p.projectName,
    );
    final bytes = encryptPkt(result.xml);
    final inspected = await LabSubmissionService.inspectBytes(
      bytes,
      'Studio.pkt',
    );
    expect(inspected.evidence.devices.length, 4);
    expect(inspected.evidence.links.length, 3);
    if (Platform.environment['NETBUILDER_STUDIO_CONTROL'] == '1') {
      final out = await Directory('build').createTemp('studio-control-');
      await File('${out.path}/Studio.pkt').writeAsBytes(bytes);
    }
  });
}
