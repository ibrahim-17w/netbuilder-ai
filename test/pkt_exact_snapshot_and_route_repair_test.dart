import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_fixer.dart';
import 'package:net_builder/services/pkt/pkt_static_route_repair.dart';
import 'package:net_builder/services/pkt_handoff_receipt.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a reviewed snapshot refuses new content even at the same path and size',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-reviewed-file-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/reviewed.pkt');
      await file.writeAsBytes([1, 2, 3]);
      final earned = sha256.convert([1, 2, 3]).toString();
      final frozen = await pktReadReviewedSnapshot(file, earned);
      await file.writeAsBytes([1, 2, 4]);
      expect(frozen, [1, 2, 3]);
      expect(await pktReadReviewedSnapshot(file, earned), isNull);
      expect(await pktReadReviewedSnapshot(file, ''), isNull);
    },
  );

  test('saved model features come from the same saved revision only', () async {
    final file = await LabSubmissionService.inspectFile(
      path: 'test/fixtures/labs/trunk-correct.pkt',
    );
    final report = PktCompatibilityReport.fromInspection(file);
    expect(report.hash, file.hash);
    final switches = report.savedModels.singleWhere(
      (row) => row.model == '2960-24TT',
    );
    expect(switches.deviceCount, 2);
    expect(
      switches.features,
      containsAll([PktSavedFeature.vlans, PktSavedFeature.trunks]),
    );
    expect(switches.features, isNot(contains(PktSavedFeature.ospf)));
    expect(
      PktCompatibilityReport.fromInspection(file, examActive: true).savedModels,
      isEmpty,
    );
  });

  test(
    'exact fixture route repair verifies the separate copy and preserves original',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'nb-static-route-trial-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final built = await OnDevicePktFixer.applyFixesInBackground(
        sourcePath: 'test/fixtures/labs/ospf-correct.pkt',
        fixes: [
          {
            'device': 'R1',
            'fix_cli': ['ip route 192.168.20.0 255.255.255.0 10.0.0.3'],
          },
        ],
        outDir: dir,
        runningConfigOnly: true,
      );
      final source = File(built['path'] as String);
      final initialBytes = await source.readAsBytes();
      final inspected = await LabSubmissionService.inspectFile(
        path: source.path,
      );
      PktRouteRepairReview? review(String destination, String next) =>
          PktStaticRouteRepair.review(
            inspected,
            router: 'R1',
            prefix: destination,
            currentHop: '10.0.0.3',
            newHop: next,
          );
      expect(review('192.168.20.3/24', '10.0.0.2'), isNull);
      expect(review('192.168.20.0/24', '192.168.20.1'), isNull);
      final proposal = review('192.168.20.0/24', '10.0.0.2')!;
      expect(proposal.neighbor, 'R2');
      expect(proposal.before, 'ip route 192.168.20.0 255.255.255.0 10.0.0.3');
      expect(proposal.after, 'ip route 192.168.20.0 255.255.255.0 10.0.0.2');
      final copy = await PktStaticRouteRepair.createCopy(
        inspected,
        proposal,
        dir,
      );
      expect(copy.file.path, isNot(source.path));
      expect(await source.readAsBytes(), initialBytes);
      expect(
        copy.inspected.evidence.device('R1')!.config,
        contains(proposal.after),
      );
      expect(
        copy.inspected.evidence.device('R1')!.config,
        isNot(contains(proposal.before)),
      );
      expect(
        copy.inspected.evidence.device('R2')!.config,
        inspected.evidence.device('R2')!.config,
      );
    },
  );
}
