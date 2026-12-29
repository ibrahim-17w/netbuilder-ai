import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final area in ['hilltop', 'riverside']) {
    test(
      'Blind $area: generate, inspect and independently resubmit labelled copies',
      () async {
        final lab = GradedLabCatalog.byId('labs-blind-booth-$area')!;
        final starter = await LabFileTools.generate(lab);
        final clean = await LabFileTools.generate(lab, workedExample: true);
        Future<LabFileInspection> reopen(LabFileInspection f) =>
            LabSubmissionService.inspectBytes(
              f.bytes,
              'submission.pkt',
              project: lab.id,
            );
        final before = (await reopen(starter)).grade(lab);
        expect(before.pending, 0);
        expect(
          before.results
              .where((r) => !r.earned)
              .map((r) => r.objective.id)
              .toSet(),
          area == 'hilltop'
              ? {'path', 'seat-PASS-B'}
              : {'seat-DESK-A', 'seat-PASS-B'},
        );
        expect((await reopen(clean)).grade(lab).earned, 100);
        expect(starter.hash, isNot(clean.hash));
        // An alternative report with ports swapped is not a working installation,
        // even if every saved configuration line still looks correct.
        final e = clean.evidence;
        final cables = [...e.links];
        final index = cables.indexWhere(
          (l) => l.a == 'PASS-A' || l.b == 'PASS-A',
        );
        expect(index, greaterThanOrEqualTo(0));
        final old = cables[index];
        cables[index] = LabLink(
          a: old.a,
          aIf: old.a == 'PASS-A' ? old.aIf : 'Fa0/19',
          b: old.b,
          bIf: old.b == 'PASS-A' ? old.bIf : 'Fa0/19',
          cable: old.cable,
        );
        final check = lab.objectives
            .firstWhere((o) => o.id == 'path')
            .buildCheck();
        expect(
          check
              .evaluate(
                LabEvidence(
                  decoded: true,
                  inventoryComplete: true,
                  devices: e.devices,
                  links: cables,
                  artifactHash: '',
                ),
              )
              .status
              .name,
          'failed',
        );
        expect(
          check
              .evaluate(
                LabEvidence(
                  decoded: true,
                  inventoryComplete: false,
                  devices: e.devices,
                  links: e.links,
                  artifactHash: '',
                ),
              )
              .status
              .name,
          'notChecked',
        );
        final trunk = e.switchLinks.single;
        final left = trunk.a;
        final right = trunk.b;
        final leftPort = left.portFor(trunk.link.aIf)!;
        final rightPort = right.portFor(trunk.link.bIf)!;
        final vlan = leftPort.trunkAllowed!.first;
        LabDevice replace(LabDevice device, LabInterface port, String command) {
          // Packet Tracer's evidence reader removes indentation; use IOS
          // block boundaries, not indentation, to place the final command.
          final lines = device.config.split('\n');
          final interfaceLine = RegExp(
            r'^interface\s+(\S+)$',
            caseSensitive: false,
          );
          final ports = [
            for (var i = 0; i < lines.length; i++)
              if (interfaceLine.firstMatch(lines[i].trim()) case final match?)
                if (canonicalInterface(match[1]!) ==
                    canonicalInterface(port.name))
                  i,
          ];
          expect(
            ports,
            hasLength(1),
            reason: 'Fixture must name one trunk stanza',
          );
          var end = ports.single + 1;
          while (end < lines.length) {
            final line = lines[end].trim().toLowerCase();
            if (line.isEmpty ||
                line == '!' ||
                line == 'exit' ||
                line == 'end' ||
                interfaceLine.hasMatch(line)) {
              break;
            }
            end++;
          }
          lines.insert(end, ' $command');
          final config = lines.join('\n');
          final parsed = LabConfig.parse(config);
          final mutatedPort = parsed.interfaceNamed(port.name)!;
          if (command == 'shutdown') {
            expect(
              mutatedPort.isShutdown,
              isTrue,
              reason: 'Fixture port must actually be shut',
            );
          } else {
            expect(
              mutatedPort.nativeVlan,
              int.parse(command.split(' ').last),
              reason: 'Fixture port must actually use the mutated native VLAN',
            );
          }
          return LabDevice(
            name: device.name,
            type: device.type,
            model: device.model,
            config: config,
            configObserved: true,
            parsed: parsed,
            vlanIds: device.vlanIds,
            dhcpPools: device.dhcpPools,
            ports: device.ports,
            serviceStates: device.serviceStates,
          );
        }

        String verdict({String? leftCommand, String? rightCommand}) => check
            .evaluate(
              LabEvidence(
                decoded: true,
                inventoryComplete: true,
                devices: [
                  for (final device in e.devices)
                    if (device.name == left.name && leftCommand != null)
                      replace(device, leftPort, leftCommand)
                    else if (device.name == right.name && rightCommand != null)
                      replace(device, rightPort, rightCommand)
                    else
                      device,
                ],
                links: e.links,
                artifactHash: '',
              ),
            )
            .status
            .name;

        expect(verdict(leftCommand: 'shutdown'), 'failed');
        expect(
          verdict(rightCommand: 'switchport trunk native vlan $vlan'),
          'failed',
        );
        expect(
          verdict(
            leftCommand: 'switchport trunk native vlan 900',
            rightCommand: 'switchport trunk native vlan 901',
          ),
          'passed',
        );
        if (area == 'hilltop') {
          final copy = await LabFileTools.repairTrunk(starter, {34, 52});
          expect(
            (await reopen(copy))
                .grade(lab)
                .results
                .where((r) => !r.earned)
                .map((r) => r.objective.id),
            ['seat-PASS-B'],
          );
          expect((await reopen(starter)).grade(lab).earned, before.earned);
        }
      },
    );
  }
}
