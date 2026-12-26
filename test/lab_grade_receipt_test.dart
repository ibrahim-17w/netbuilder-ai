import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/lab_objectives.dart';
import 'package:net_builder/services/labs/custom_assignment.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_grade_receipt.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Picker implements FileDialogs {
  String? name;
  String? contents;
  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(
    path: File('test/fixtures/labs/ospf-correct.pkt').absolute.path,
    name: 'private-answer-key.pkt',
  );
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required List<int> bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    name = fileName;
    contents = utf8.decode(bytes);
    expect(mimeType, 'text/html');
    return Uri.parse('file:///receipt.html');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PlanMemory extends MemoryService {
  final NetworkIntent plan;
  final prefs = <String, String>{};
  _PlanMemory(this.plan);
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String name) async => prefs[name];
  @override
  Future<void> setPref(String name, String value) async {
    prefs[name] = value;
  }

  @override
  Future<List<BuildRecord>> recentBuilds({
    int limit = 20,
    Set<int> skipIds = const {},
  }) async => [
    if (limit > 0 && !skipIds.contains(1))
      BuildRecord(
        id: 1,
        projectName: plan.projectName,
        instruction: 'private plan brief',
        intentJson: jsonEncode(plan.toJson()),
        target: 'packet-tracer',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
  ];
}

void main() {
  testWidgets(
    'Practice saved-plan result prints the selected revision without a file claim',
    (tester) async {
      final plan = NetworkIntent.parseSimple(
        'private-plan-name',
        '1 router 1 switch 2 pcs',
      );
      final memory = _PlanMemory(plan);
      addTearDown(memory.dispose);
      final picker = _Picker();
      final old = FileDialogs.instance;
      FileDialogs.instance = picker;
      addTearDown(() => FileDialogs.instance = old);
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: MaterialApp(
            home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> click(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        // The real screen shows a busy spinner behind the open chooser.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
      }

      await click(find.text('Guided plan labs'));
      await click(find.text('Grade a saved plan').first);
      expect(find.text('Choose a saved plan'), findsOneWidget);
      await click(find.text(plan.projectName));
      await click(find.text('Save printable grade receipt'));
      expect(picker.contents, contains(plan.revision));
      expect(
        picker.contents,
        contains('Saved NetBuilder plan (offline model)'),
      );
      expect(picker.contents, isNot(contains('Artifact SHA-256')));
      expect(picker.contents, isNot(contains('private-plan-name')));
    },
  );

  test(
    'reviewed exact device and port rejects an address elsewhere and keeps unknown separate',
    () {
      final draft = CustomAssignmentBuilder.draft(
        'Configure R1 Gi0/0: 192.168.10.1/24.',
      );
      final obj = draft.objectives.singleWhere(
        (e) => e.type == LabRequirementType.interfaceAddress,
      );
      expect(obj.params['node'], 'R1');
      expect(obj.params['iface'], 'Gi0/0');
      expect(
        CustomAssignmentBuilder.restate(obj).expected,
        contains('R1 Gi0/0'),
      );
      final check = obj.buildCheck();
      Map<String, Object> device(
        String name,
        String addresses, {
        bool saved = true,
      }) => {
        'name': name,
        'type': 'router',
        'configObserved': saved,
        'config': addresses,
      };
      LabObjectiveStatus grade(
        List<Map<String, Object>> devices, {
        bool complete = true,
      }) => check
          .evaluate(
            LabEvidence.fromAudit({
              'devices': devices,
              'inventoryComplete': complete,
            }),
          )
          .status;
      const right =
          'interface GigabitEthernet0/0\n ip address 192.168.10.1 255.255.255.0';
      const wrong =
          'interface GigabitEthernet0/0\n ip address 192.168.10.7 255.255.255.0';
      const wrongPort =
          'interface GigabitEthernet0/1\n ip address 192.168.10.1 255.255.255.0';
      expect(grade([device('R1', right)]), LabObjectiveStatus.passed);
      expect(
        grade([device('R1', wrong), device('R2', right)]),
        LabObjectiveStatus.failed,
      );
      expect(
        grade([device('R1', '$wrong\n$wrongPort')]),
        LabObjectiveStatus.failed,
      );
      expect(grade([device('R1', wrongPort)]), LabObjectiveStatus.notChecked);
      expect(
        grade([device('R2', right)], complete: false),
        LabObjectiveStatus.notChecked,
      );
      expect(grade([device('R2', right)]), LabObjectiveStatus.failed);
      expect(
        grade([device('R1', right, saved: false)]),
        LabObjectiveStatus.notChecked,
      );
      expect(
        grade([device('R1', right), device('r1', right)]),
        LabObjectiveStatus.notChecked,
      );
    },
  );

  test(
    'receipt keeps only allowlisted metadata and separates unobserved from failures',
    () {
      final grade = LabGrade(
        labId: 'private-assignment',
        labTitle: 'private-title',
        labTitleAr: 'private-title-ar',
        rubricVersion: 3,
        fileHash: 'a' * 64,
        fileName: 'private-filename.pkt',
        gradedAt: '2026-01-01T00:00:00Z',
        results: [
          for (final status in LabObjectiveStatus.values)
            LabObjectiveResult(
              objective: const LabObjective(
                id: 'private-id',
                points: 10,
                type: LabRequirementType.savedCommands,
                title: 'private-title',
                titleAr: 'private-title-ar',
                expected: 'private-key',
                expectedAr: 'private-key-ar',
                lookHere: 'private-config',
                lookHereAr: 'private-config-ar',
              ),
              status: status,
              observed: 'private-observed',
              observedAr: 'private-observed-ar',
            ),
        ],
      );
      final html = LabGradeReceipt.forFile(grade).toPrintableHtml();
      for (final label in [
        'Passed: 1',
        'Failed: 1',
        'Not observed: 1',
        'Artifact SHA-256',
        'Not bound to a saved plan',
      ]) {
        expect(html, contains(label));
      }
      expect(html, isNot(contains('private-')));
      expect(html, isNot(contains('<script')));
      expect(html, contains('a' * 64));
      expect(
        html,
        contains('Historical: original revision has not been rechecked'),
      );
      expect(
        LabGradeReceipt.forFile(
          grade,
          lastExaminedHash: 'b' * 64,
        ).toPrintableHtml(),
        contains('Stale: belongs to a different file revision'),
      );
      expect(
        LabGradeReceipt.forFile(
          grade,
          lastExaminedHash: 'a' * 64,
        ).toPrintableHtml(),
        contains('Matches last inspected file revision'),
      );
      final plan = LabGradeReceipt.forPlan('12345678', const [
        LabCheckResult(
          label: 'private-plan',
          hint: 'private-remedy',
          passed: false,
        ),
      ]).toPrintableHtml(arabic: true);
      expect(plan, contains('12345678'));
      expect(plan, contains('dir="rtl"'));
      expect(plan, isNot(contains('private-')));
      expect(plan, isNot(contains('Artifact SHA-256')));
    },
  );

  testWidgets(
    'submit bundled .pkt, announce the actual grade and save a printable receipt',
    (tester) async {
      final memory = MemoryService();
      addTearDown(memory.dispose);
      final picker = _Picker();
      final old = FileDialogs.instance;
      FileDialogs.instance = picker;
      addTearDown(() => FileDialogs.instance = old);
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: memory,
          child: MaterialApp(
            home: LabChallengeScreen(
              lab:
                  GradedLabCatalog.byId('labs-ospf-area-repair') ??
                  GradedLabCatalog.all.firstWhere(
                    (lab) =>
                        lab.starterAsset == GradedLabCatalog.ospfRepairStarter,
                  ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final submit = find.text('Submit a saved .pkt');
      await tester.ensureVisible(submit);
      await tester.runAsync(() async {
        await tester.tap(submit);
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
          if (find.text('Save printable grade receipt').evaluate().isNotEmpty) {
            break;
          }
        }
      });
      await tester.pumpAndSettle();
      final readout = find.byKey(
        const ValueKey('file-grade-accessible-result'),
      );
      await tester.ensureVisible(readout);
      await tester.pumpAndSettle();
      final semanticsResult = tester.getSemantics(readout).getSemanticsData();
      expect(semanticsResult.label, startsWith('Grade result.'));
      expect(semanticsResult.flagsCollection.isHeader, isTrue);
      expect(semanticsResult.flagsCollection.isLiveRegion, isTrue);
      final save = find.text('Save printable grade receipt');
      expect(save, findsOneWidget);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(picker.name, 'netbuilder-grade-receipt.html');
      expect(picker.contents, contains('Decoded Packet Tracer save (offline)'));
      expect(picker.contents, isNot(contains('private-answer-key')));
    },
  );
}
