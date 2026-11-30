// "Can it make something like the labs I gave it?"
//
// The claim is tested end to end on the real samples: import a saved lab into
// a plan, compile that plan with the bundled device library - the same code
// the phone runs - and read the result back with the audit. A lab that builds
// and re-reads with the same devices and cables is the answer.
//
// The sample folder is a developer machine's; elsewhere the tests report a
// skip rather than failing, so the suite stays runnable anywhere.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';

const sampleDir = r'C:\Users\L\Desktop\test\pkt';

List<File> samples() {
  final dir = Directory(sampleDir);
  if (!dir.existsSync()) return const [];
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.pkt'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final files = samples();
  final picked = files.isEmpty
      ? const <File>[]
      : [
          files.firstWhere(
            (f) => f.path.contains('Day 11 Lab - Configuring Static Routes'),
            orElse: () => files.first,
          ),
          files.firstWhere(
            (f) => f.path.contains('Day 15 Lab - VLSM'),
            orElse: () => files[files.length ~/ 2],
          ),
          files.firstWhere(
            (f) => f.path.contains('Day 23 Lab - EtherChannel'),
            orElse: () => files.last,
          ),
        ];

  test(
    'a saved lab imports, rebuilds and reads back with the same shape',
    () async {
      if (picked.isEmpty) {
        markTestSkipped('no sample folder at $sampleDir');
        return;
      }
      final library = await PktTemplateLibrary.loadBundled();
      for (final file in picked) {
        final name = file.uri.pathSegments.last;
        final imported = PktPlanImportService.fromBytes(
          file.readAsBytesSync(),
          projectName: name.replaceAll(RegExp(r'\.pkt$'), ''),
          sourceName: name,
        );
        final intent = imported.intent;
        expect(intent.nodes, isNotEmpty, reason: '$name imported no devices');

        final plan = PacketTracerAdapter.autopilotPlan(intent);
        final built = await buildPkt(
          plan: plan,
          library: library,
          project: name,
        );

        // The rebuilt file keeps every device the import understood. A
        // template the library lacks may be missing, but it must be named in
        // a warning; a silent disappearance is the failure.
        final unbuilt = built.warnings
            .where((w) => w.startsWith('No template for'))
            .length;
        expect(
          built.deviceCount + unbuilt,
          intent.nodes.length,
          reason:
              '$name: built ${built.deviceCount}, missing $unbuilt, '
              'imported ${intent.nodes.length} '
              '(${built.warnings.join('; ')})',
        );

        // Read the bytes back through the same codec and audit the app uses on
        // a phone. This is the "understands it" half: the file we wrote is a
        // real save the audit can inventory.
        final audit = OnDevicePktBuilder.auditReport(
          encryptPkt(built.xml),
          path: name,
        );
        final devices = (audit['devices'] as List).length;
        final links = (audit['links'] as List).length;
        expect(devices, built.deviceCount, reason: '$name device count');
        expect(links, built.linkCount, reason: '$name cable count');
        expect(links, greaterThan(0), reason: '$name has no cables');

        // Devices are cabled, so nothing should be reported as floating.
        expect(
          (audit['findings'] as List).where(
            (f) => '$f'.contains('no cable ends on it'),
          ),
          isEmpty,
          reason: '$name left devices unconnected',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'every sample lab rebuilds every device, and no cable vanishes unnamed',
    () async {
      if (files.isEmpty) {
        markTestSkipped('no sample folder at $sampleDir');
        return;
      }
      final library = await PktTemplateLibrary.loadBundled();
      final problems = <String>[];
      for (final file in files) {
        final name = file.uri.pathSegments.last;
        final imported = PktPlanImportService.fromBytes(
          file.readAsBytesSync(),
          projectName: name.replaceAll(RegExp(r'\.pkt$'), ''),
          sourceName: name,
        );
        final intent = imported.intent;
        final PktEngineBuild built;
        try {
          built = await buildPkt(
            plan: PacketTracerAdapter.autopilotPlan(intent),
            library: library,
            project: name,
          );
        } catch (error) {
          problems.add('$name: build failed: $error');
          continue;
        }
        final unexplainedDevices = built.warnings
            .where((w) => w.startsWith('No template for'))
            .length;
        if (built.deviceCount + unexplainedDevices != intent.nodes.length) {
          problems.add(
            '$name: built ${built.deviceCount} of ${intent.nodes.length} '
            'devices without saying why',
          );
        }
        // A cable the library cannot reproduce is acceptable; losing it
        // without a warning that names the pair is not.
        for (final link in intent.links) {
          final forward = '${link.a}-${link.b}';
          final reverse = '${link.b}-${link.a}';
          final builtIt = built.links.any((m) {
            final pair = '${m['a']}-${m['b']}';
            return pair == forward || pair == reverse;
          });
          if (builtIt) continue;
          final warned = built.warnings.any(
            (w) =>
                w.startsWith('link $forward:') ||
                w.startsWith('link $reverse:'),
          );
          if (!warned) problems.add('$name: cable $forward vanished unnamed');
        }
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
