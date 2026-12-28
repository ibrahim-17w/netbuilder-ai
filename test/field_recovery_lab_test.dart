import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';

const _labId = 'labs-netbuilder-field-recovery';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lab = GradedLabCatalog.byId(_labId)!;
  late LabFileInspection starter;
  late LabFileInspection example;

  setUpAll(() async {
    expect(LabFileTools.canGenerate(lab), isTrue);
    starter = await LabFileTools.generate(lab);
    example = await LabFileTools.generate(lab, workedExample: true);
  });

  test(
    'legacy generated starters reject an unrelated singleton or pending observation',
    () async {
      for (final (id, fault) in [
        ('labs-pat-repair', 'pat-outside'),
        ('labs-acl-repair', 'acl-binding'),
        ('labs-lacp-repair', 'lacp-SW2-24'),
      ]) {
        final scenario = FieldLabScenario.byId(id)!;
        final file = await LabFileTools.generate(scenario.lab);
        final grade = file.grade(scenario.lab);
        final originalMiss = grade.results.singleWhere((row) => !row.earned);
        expect(originalMiss.objective.id, fault, reason: id);
        expect(originalMiss.status, LabObjectiveStatus.failed, reason: id);
        expect(scenario.matchesStarterRubric(grade), isTrue, reason: id);

        LabGrade control(String onlyMiss, LabObjectiveStatus status) =>
            LabGrade(
              labId: grade.labId,
              labTitle: grade.labTitle,
              labTitleAr: grade.labTitleAr,
              rubricVersion: grade.rubricVersion,
              fileHash: '',
              fileName: 'grading control',
              gradedAt: grade.gradedAt,
              results: [
                for (final result in grade.results)
                  LabObjectiveResult(
                    objective: result.objective,
                    observed: '',
                    observedAr: '',
                    status: result.objective.id == onlyMiss
                        ? status
                        : LabObjectiveStatus.passed,
                  ),
              ],
            );
        final unrelated = grade.results
            .firstWhere((row) => row.earned)
            .objective
            .id;
        expect(
          scenario.matchesStarterRubric(
            control(unrelated, LabObjectiveStatus.failed),
          ),
          isFalse,
          reason: id,
        );
        expect(
          scenario.matchesStarterRubric(
            control(fault, LabObjectiveStatus.notChecked),
          ),
          isFalse,
          reason: id,
        );
      }
    },
  );

  Set<String> missed(LabGrade grade) => {
    for (final outcome in grade.results)
      if (outcome.status != LabObjectiveStatus.passed) outcome.objective.id,
  };

  LabGrade gradeEditedEvidence(
    LabFileInspection input,
    String device,
    String Function(String) edit,
  ) {
    // A control over the grader, not a generated file. Only one observed
    // device configuration changes; links, other devices and fields stay put.
    final evidence = input.evidence;
    final devices = [
      for (final row in evidence.devices)
        if (row.name != device) row else _replaceConfig(row, edit(row.config)),
    ];
    return LabGrader.grade(
      labId: lab.id,
      labTitle: lab.title,
      labTitleAr: lab.titleAr,
      rubricVersion: lab.rubricVersion,
      objectives: lab.objectives,
      evidence: LabEvidence(
        decoded: true,
        inventoryComplete: evidence.inventoryComplete,
        devices: devices,
        links: evidence.links,
        artifactHash: '',
      ),
      fileHash: '',
      fileName: 'in-memory grader control',
    );
  }

  test(
    'actual generated starter has four saved faults and the corrected file earns 100',
    () {
      // Both use the app's normal generation and saved-file inspection workflow.
      final wrong = starter.grade(lab);
      expect(wrong.assessed, 100);
      expect(wrong.earned, 35);
      expect(wrong.pending, 0);
      expect(missed(wrong), {
        'recovery-trunk',
        'recovery-east-visitor',
        'recovery-acl-direction',
        'recovery-acl-order',
      });
      final correct = example.grade(lab);
      expect(correct.assessed, 100);
      expect(correct.earned, 100);
      expect(correct.pending, 0);
      expect(correct.allPassed, isTrue);
      expect(example.hash, isNot(starter.hash));
    },
  );

  test(
    'a broad trunk repair alone still fails the access and two ACL objectives',
    () {
      final shallow = gradeEditedEvidence(starter, 'OPS-EAST', (config) {
        final allow = RegExp(
          r'^\s*switchport trunk allowed vlan 110\s*$',
          multiLine: true,
        );
        expect(allow.allMatches(config), hasLength(1));
        return config.replaceFirst(allow, '');
      });
      expect(shallow.earned, 55);
      expect(shallow.allPassed, isFalse);
      expect(missed(shallow), {
        'recovery-east-visitor',
        'recovery-acl-direction',
        'recovery-acl-order',
      });
    },
  );

  test('otherwise-correct ACL order fails independently of direction', () {
    final shadowed = gradeEditedEvidence(example, 'BORDER', (config) {
      final deny = RegExp(r'^access-list 174 deny ip .+$', multiLine: true);
      const permit = 'access-list 174 permit ip any any';
      expect(deny.allMatches(config), hasLength(2));
      expect(config, contains(permit));
      return config
          .replaceFirst('$permit\n', '')
          .replaceFirstMapped(deny, (match) => '$permit\n${match.group(0)}');
    });
    expect(shadowed.earned, 80);
    expect(missed(shadowed), {'recovery-acl-order'});
    final outward = gradeEditedEvidence(example, 'BORDER', (config) {
      expect(config, contains('ip access-group 174 in'));
      return config.replaceFirst(
        'ip access-group 174 in',
        'ip access-group 174 out',
      );
    });
    expect(outward.earned, 90);
    expect(missed(outward), {'recovery-acl-direction'});
  });
}

LabDevice _replaceConfig(LabDevice row, String config) {
  expect(config, isNot(row.config));
  return LabDevice(
    name: row.name,
    type: row.type,
    model: row.model,
    config: config,
    configObserved: row.configObserved,
    parsed: LabConfig.parse(config, mergeInterfaceStanzas: true),
    vlanIds: row.vlanIds,
    dhcpPools: row.dhcpPools,
    ports: row.ports,
    serviceStates: row.serviceStates,
  );
}
