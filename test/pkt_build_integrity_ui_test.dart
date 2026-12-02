import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/pkt_verification.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';
import 'package:net_builder/services/request_understanding/build_action_identity.dart';
import 'package:net_builder/widgets/pkt_build_history_panel.dart';
import 'package:net_builder/widgets/pkt_build_job_banner.dart';
import 'package:net_builder/widgets/pkt_verification_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PktVerificationStatus surfaces export status, missing items, and disk check',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PktVerificationStatus(
              verification: PktVerificationSummary(
                generatedState: PktVerificationCheckState.passed,
                readBackState: PktVerificationCheckState.passed,
              ),
              exportStatus: 'EXPORT_INCOMPLETE',
              missingDevices: ['HOLO1'],
              missingLinks: ['R1-HOLO1'],
              diskVerified: true,
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('pkt-export-status')), findsOneWidget);
      expect(find.text('EXPORT_INCOMPLETE'), findsOneWidget);
      expect(find.text('Missing devices: HOLO1'), findsOneWidget);
      expect(find.text('Missing cables: R1-HOLO1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('pkt-verification-disk-write')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'PktBuildJobBanner and PktBuildHistoryPanel show incomplete export details',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final service = PktBuildJobService.instance;
      service.resetForTesting();
      addTearDown(service.resetForTesting);

      final identity = BuildActionIdentity(
        projectId: 'campus',
        planRevision: 's1',
        buildRevision: 'b1',
        requirementsDigest: 'r1',
        target: 'packet-tracer',
        scope: 'all',
        layoutIdentity: 'tree',
        outputIdentity: 'pkt',
      );

      final dir = Directory.systemTemp.createTempSync('pkt-ui-integrity-');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final file = File('${dir.path}${Platform.pathSeparator}campus.pkt');
      final manifest = File('${file.path}.netbuilder.json');
      file.writeAsBytesSync([1, 2, 3]);
      manifest.writeAsStringSync('{}');

      await service.loadHistory();
      await tester.runAsync(() async {
        await service.start(
          project: 'Campus Lab',
          actionIdentity: identity,
          build: (_) async => OnDeviceBuild(
            file: file,
            xml: '<PACKETTRACER5/>',
            refIds: const {},
            warnings: const [],
            manifest: manifest,
            report: const {
              'status': 'EXPORT_INCOMPLETE',
              'deviceCount': 2,
              'plannedDevices': 3,
              'linkCount': 1,
              'plannedLinks': 2,
              'missingDevices': [
                {'name': 'TV1'},
              ],
              'missingLinks': [
                {'a': 'SW1', 'b': 'TV1'},
              ],
              'verification': {'ok': true},
            },
          ),
        );
      });
      await service.flushForTesting();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PktBuildJobBanner(onSave: () {}),
                const Expanded(
                  child: SingleChildScrollView(child: PktBuildHistoryPanel()),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.textContaining('Incomplete export (EXPORT_INCOMPLETE)'),
        findsOneWidget,
      );
      expect(find.text('Missing devices: TV1'), findsOneWidget);
      expect(find.text('Missing cables: SW1-TV1'), findsOneWidget);

      // Expand details on the banner as well.
      await tester.tap(find.byTooltip('Build details'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('EXPORT_INCOMPLETE'), findsWidgets);
    },
  );
}
