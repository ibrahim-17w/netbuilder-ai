import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';

class _CountedInspection extends LabFileInspection {
  _CountedInspection(LabFileInspection file)
    : super(file.name, file.bytes, file.evidence, file.audit);

  int calls = 0;
  @override
  LabGrade grade(GradedLab lab, {DateTime? at}) {
    calls++;
    return super.grade(lab, at: at);
  }
}

void main() {
  final rubric = GradedLabCatalog.byId('labs-branch-dhcp')!;
  const correct = 'test/fixtures/labs/dhcp-correct.pkt';
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'repainting and reviewing 60 times grades the inspected file once',
    () async {
      final file = _CountedInspection(
        await LabSubmissionService.inspectFile(path: correct),
      );
      final slot = LabInspectionViewSlot();
      final first = slot.forFile(file, rubric, false)!;
      for (var i = 0; i < 60; i++) {
        final current = slot.forFile(file, rubric, false)!;
        expect(current, same(first));
        expect(current.report, same(first.report));
        expect(current.grade!.earned, current.report.grade!.earned);
        expect(current.report.hash, file.hash);
      }
      expect(file.calls, 1);
      // A different inspection (even identical bytes/name) is not a receipt.
      final reread = _CountedInspection(
        await LabSubmissionService.inspectFile(path: correct),
      );
      final next = slot.forFile(reread, rubric, false)!;
      expect(next.report, isNot(same(first.report)));
      expect(reread.calls, 1);
      expect(slot.forFile(null, rubric, false), isNull);
      expect(slot.forFile(reread, rubric, false), isNot(same(next)));
    },
  );

  test('rubric and exam-mode changes invalidate cached projections', () async {
    final file = _CountedInspection(
      await LabSubmissionService.inspectFile(path: correct),
    );
    final slot = LabInspectionViewSlot();
    final open = slot.forFile(file, rubric, false)!;
    expect(open.report.grade, isNotNull);
    final exam = slot.forFile(file, rubric, true)!;
    expect(exam.grade, isNull);
    expect(exam.report.grade, isNull);
    expect(exam.report.repair.available, isFalse);
    expect(file.calls, 1);
    final none = slot.forFile(file, null, false)!;
    expect(none.grade, isNull);
    final other = GradedLabCatalog.byId('labs-trunk-repair')!;
    expect(slot.forFile(file, other, false)!.grade!.labId, other.id);
    expect(file.calls, 2);
  });

  test(
    'new disk read and evidence are tied to the actual snapshot, not file metadata',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-review-');
      addTearDown(() => dir.delete(recursive: true));
      final bytes = await File(correct).readAsBytes();
      final file = File('${dir.path}/same.pkt');
      await file.writeAsBytes(bytes);
      final stamp = await file.lastModified();
      final decoded = await LabSubmissionService.inspectFile(path: file.path);
      expect(decoded.hash, sha256.convert(bytes).toString());
      expect(decoded.bytes, orderedEquals(bytes));
      await file.writeAsBytes(Uint8List(bytes.length));
      await file.setLastModified(stamp);
      await expectLater(
        LabSubmissionService.inspectFile(path: file.path),
        throwsA(isA<LabSubmitError>()),
      );
      expect(decoded.hash, sha256.convert(decoded.bytes).toString());
    },
  );
}
