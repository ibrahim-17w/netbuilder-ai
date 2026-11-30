import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const fixtures = 'test/fixtures/labs';
  final dhcp = GradedLabCatalog.byId('labs-branch-dhcp')!;

  Future<LabFileInspection> inspect(String path, {String? project}) =>
      LabSubmissionService.inspectFile(path: path, project: project ?? '');

  test(
    'a readable save reports its own version and decoded inventory',
    () async {
      final file = await inspect(
        '$fixtures/dhcp-correct.pkt',
        project: dhcp.id,
      );
      final report = PktCompatibilityReport.fromInspection(file, lab: dhcp);
      expect(report.state, PktCompatibilityState.readable);
      expect(report.hasVersion, isTrue);
      expect(report.savedVersion, '9.0.0.0810');
      expect(report.displayVersion, '9.0.0.0810');
      expect(report.deviceCount, greaterThan(0));
      expect(report.configCapable, greaterThan(0));
      expect(report.configRead, report.configCapable);
      expect(report.grade, isNotNull);
      expect(report.grade!.complete, isTrue);
      expect(report.repair.available, isFalse);
      expect(report.limitations.join(' '), contains('Runtime evidence'));
    },
  );

  test('a missing VERSION says Unknown instead of guessing', () async {
    final source = File('sidecar/demo-lab.pkt').readAsBytesSync();
    final xml = String.fromCharCodes(decryptPkt(source));
    expect(xml, contains('<VERSION>'));
    final without = xml.replaceAll(RegExp(r'<VERSION>[^<]*</VERSION>'), '');
    final file = File(
      '${Directory.systemTemp.createTempSync('nb_version').path}/no-version.pkt',
    )..writeAsBytesSync(encryptPkt(without));
    addTearDown(() => file.parent.deleteSync(recursive: true));

    final report = PktCompatibilityReport.fromInspection(
      await inspect(file.path),
    );
    expect(report.decoded, isTrue);
    expect(report.hasVersion, isFalse);
    expect(report.displayVersion, 'Unknown');
    expect(report.limitations.join(' '), contains('no VERSION metadata'));
  });

  test('a decoded file with missing records is partly readable', () async {
    final file = await inspect(
      '$fixtures/dhcp-incomplete.pkt',
      project: dhcp.id,
    );
    final partial = LabFileInspection(file.name, file.bytes, file.evidence, {
      ...file.audit,
      'inventoryComplete': false,
    });
    final report = PktCompatibilityReport.fromInspection(partial, lab: dhcp);
    expect(report.decoded, isTrue);
    expect(report.state, PktCompatibilityState.partial);
    expect(report.inventoryComplete, isFalse);
    expect(
      report.limitations.join(' '),
      contains('Some device or cable records'),
    );
  });

  test(
    'a failed objective offers one verified, separate repair copy',
    () async {
      final trunk = GradedLabCatalog.byId('labs-trunk-repair')!;
      final file = await inspect(
        'assets/labs/starter-trunk-repair.pkt',
        project: trunk.id,
      );
      final report = PktCompatibilityReport.fromInspection(file, lab: trunk);
      expect(
        report.grade!.objectives.any(
          (row) => row.status == PktCompatibilityCheck.missed,
        ),
        isTrue,
      );
      expect(report.repair.available, isTrue);
      expect(report.repair.copyName, 'starter-trunk-repair-repaired.pkt');
      expect(report.repair.edits, isNotEmpty);
    },
  );

  test('a timed exam hides scores, objectives and repair advice', () async {
    final file = await inspect(
      '$fixtures/dhcp-incomplete.pkt',
      project: dhcp.id,
    );
    final report = PktCompatibilityReport.fromInspection(
      file,
      lab: dhcp,
      examActive: true,
    );
    expect(report.grade, isNull);
    expect(report.showsResults, isFalse);
    expect(report.repair.available, isFalse);
    expect(report.limitations.join(' '), contains('timed exam'));
  });

  test('a .pka archive explains that grading needs a .pkt save', () {
    final report = PktCompatibilityReport.rejected(
      fileName: 'activity.pka',
      kind: 'format',
      message: 'This is a zipped Packet Tracer activity (.pka).',
      byteSize: 2048,
    );
    expect(report.state, PktCompatibilityState.rejected);
    expect(report.isActivityArchive, isTrue);
    expect(report.decoded, isFalse);
    expect(report.limitations.join(' '), contains('Grading expects a .pkt'));
  });

  test('the matrix keeps 9.0.0 evidence apart from older versions', () {
    final nine = PktCompatibilityReport.matrix.singleWhere(
      (row) => row.version == '9.0.0',
    );
    expect(nine.decoding, 'Verified');
    expect(nine.native, contains('Observed'));
    final older = PktCompatibilityReport.matrix.singleWhere(
      (row) => row.version == '7.3.0',
    );
    expect(older.decoding, 'Read');
    expect(older.native, 'Not verified');
  });

  test('grading status is not checked without a rubric', () async {
    final file = await inspect('$fixtures/dhcp-correct.pkt');
    final report = PktCompatibilityReport.fromInspection(file);
    expect(report.grade, isNull);
    expect(report.showsResults, isFalse);
    expect(report.repair.available, isFalse);
    expect(
      report.limitations.join(' '),
      isNot(contains('router/switch records')),
    );
  });

  test('size is reported in human units', () {
    final report = PktCompatibilityReport.rejected(
      fileName: 'gone.pkt',
      kind: 'missing',
      message: 'gone.pkt is no longer on this device.',
    );
    expect(report.byteSize, 0);
    expect(report.limitations.join(' '), contains('Pick the file again'));
    expect(report.state, PktCompatibilityState.rejected);
  });
}
