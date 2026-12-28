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
