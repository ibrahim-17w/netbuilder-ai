import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/on_device_pkt_builder.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';

/// File-based grading, against real .pkt bytes authored for the catalog.
///
/// The fixtures are built by `tool/build_lab_starters.dart` from the same
/// offline engine the app ships; the starter files are what a learner
/// downloads.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  LabEvidence evidenceOf(List<int> bytes) => LabEvidence.fromAudit(
    OnDevicePktBuilder.auditReport(
      Uint8List.fromList(bytes),
      path: 'fixture.pkt',
      project: 'test',
      includeConfigs: true,
    ),
  );

  LabGrade gradeFile(String path, GradedLab lab) => LabGrader.grade(
    labId: lab.id,
    labTitle: lab.title,
    labTitleAr: lab.titleAr,
    rubricVersion: lab.rubricVersion,
    objectives: lab.objectives,
    evidence: evidenceOf(File(path).readAsBytesSync()),
    fileHash: crypto.sha256.convert(File(path).readAsBytesSync()).toString(),
    fileName: path.split('/').last,
  );

  final build = GradedLabCatalog.byId('labs-campus-vlan-build')!;
  final repair = GradedLabCatalog.byId('labs-trunk-repair')!;
  final dhcp = GradedLabCatalog.byId('labs-branch-dhcp')!;
  final ospf = GradedLabCatalog.byId('labs-ospf-repair')!;

  group('the catalog is original and weighted to 100', () {
    test('assignments have unique ids and points that sum to 100', () {
      final all = GradedLabCatalog.all;
      expect(all, hasLength(12));
      expect(all.where((l) => l.isBlindIncident).map((l) => l.id).toSet(), {
        'labs-blind-booth-hilltop',
        'labs-blind-booth-riverside',
      });
      expect(all.map((lab) => lab.id).toSet(), hasLength(all.length));
      for (final lab in all) {
        expect(lab.points, 100, reason: lab.id);
        expect(
          lab.objectives.map((objective) => objective.id).toSet(),
          hasLength(lab.objectives.length),
          reason: lab.id,
        );
        expect(lab.outcomesEn, isNotEmpty, reason: lab.id);
        expect(lab.flexibleEn, isNotEmpty, reason: lab.id);
        expect(lab.briefEn.trim(), isNotEmpty, reason: lab.id);
        expect(lab.briefAr.trim(), isNotEmpty, reason: lab.id);
      }
      expect(repair.hasStarter, isTrue);
      expect(ospf.hasStarter, isTrue);
      expect(build.hasStarter, isFalse);
    });

    test('a starter asset exists beside the app', () {
      for (final lab in GradedLabCatalog.all.where((lab) => lab.hasStarter)) {
        expect(File(lab.starterAsset!).existsSync(), isTrue, reason: lab.id);
      }
    });
  });

  group('Build Challenge: staff VLAN 10 and guest VLAN 20', () {
    test('a correct file earns every point', () {
      final grade = gradeFile('test/fixtures/labs/trunk-correct.pkt', build);
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.earned, 100);
      expect(grade.assessed, 100);
      expect(grade.pending, 0);
      expect(grade.summary(), '100 of 100 points earned');
    });

    test('an implicit all-VLAN trunk is equivalent and also earns 100', () {
      // The rubric says so in terms: _trunkExpectedEn accepts "an implicit
      // all-VLAN trunk", and the build's flexible list names it. The repair
      // lab's flexible list accepts removing the allow-list as the fix.
      final grade = gradeFile(
        'test/fixtures/labs/trunk-implicit-all.pkt',
        build,
      );
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.earned, 100);
      expect(grade.results.map((row) => row.objective.id), [
        'vlan-10',
        'vlan-20',
        'staff-access',
        'guest-access',
        'trunk',
      ]);
      final trunk = grade.results.firstWhere(
        (row) => row.objective.id == 'trunk',
      );
      expect(trunk.observed, contains('carries all VLANs'));
      expect(trunk.observed, isNot(contains('allowed 10')));
      final repaired = gradeFile(
        'test/fixtures/labs/trunk-implicit-all.pkt',
        repair,
      );
      expect(repaired.allPassed, isTrue, reason: _failures(repaired));
      expect(repaired.earned, 100);
    });

    test('the broken starter earns only the non-trunk points here', () {
      final grade = gradeFile('assets/labs/starter-trunk-repair.pkt', build);
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .map((row) => row.objective.id)
          .toSet();
      expect(failed, {'trunk'});
      expect(grade.earned, 50);
      expect(grade.assessed, 100);
      expect(grade.pending, 0);
    });

    test('swapping the access VLANs fails only the access objectives', () {
      final bytes = File(
        'test/fixtures/labs/trunk-correct.pkt',
      ).readAsBytesSync();
      final xml = utf8.decode(decryptPkt(bytes), allowMalformed: true);
      // The staff port now carries the guest VLAN and vice versa, on SW1.
      final broken = xml.replaceFirst(
        'switchport access vlan 10',
        'switchport access vlan 20',
      );
      final reencoded = encryptPkt(broken);
      final grade = LabGrader.grade(
        labId: build.id,
        labTitle: build.title,
        labTitleAr: build.titleAr,
        rubricVersion: build.rubricVersion,
        objectives: build.objectives,
        evidence: evidenceOf(reencoded),
        fileHash: 'a' * 64,
        fileName: 'swapped.pkt',
      );
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .map((row) => row.objective.id)
          .toSet();
      expect(failed, {'staff-access'});
      expect(grade.earned, 85);
    });

    test(
      'a partial submission is assessed, not failed, where evidence ends',
      () {
        final audit = OnDevicePktBuilder.auditReport(
          File('test/fixtures/labs/trunk-correct.pkt').readAsBytesSync(),
          includeConfigs: true,
        );
        // Simulate a save whose switch configuration could not be read.
        for (final device in audit['devices'] as List) {
          if ('${device['type']}'.toLowerCase() == 'switch') {
            device['configObserved'] = false;
            device['config'] = '';
            device['vlans'] = <int>[];
          }
        }
        final grade = LabGrader.grade(
          labId: build.id,
          labTitle: build.title,
          labTitleAr: build.titleAr,
          rubricVersion: build.rubricVersion,
          objectives: build.objectives,
          evidence: LabEvidence.fromAudit(audit),
          fileHash: 'b' * 64,
          fileName: 'partial.pkt',
        );
        expect(grade.assessed, 0);
        expect(grade.pending, 100);
        expect(grade.summary(), 'No points assessed · 100 points not checked');
        expect(
          grade.results.every(
            (row) => row.status == LabObjectiveStatus.notChecked,
          ),
          isTrue,
        );
        expect(grade.headline(), 'Partial - evidence pending');
      },
    );

    test('the same file and rubric produce the same result', () {
      final first = gradeFile('test/fixtures/labs/trunk-correct.pkt', build);
      final second = gradeFile('test/fixtures/labs/trunk-correct.pkt', build);
      expect(first.fingerprint, second.fingerprint);
      expect(first.fileHash, second.fileHash);
      expect(first.rubricVersion, second.rubricVersion);
    });

    test('the grade is bound to the SHA-256 of the submitted bytes', () {
      final bytes = File(
        'test/fixtures/labs/trunk-correct.pkt',
      ).readAsBytesSync();
      final grade = gradeFile('test/fixtures/labs/trunk-correct.pkt', build);
      expect(grade.fileHash, crypto.sha256.convert(bytes).toString());
      expect(
        OnDevicePktBuilder.auditReport(bytes)['artifactHash'],
        grade.fileHash,
      );
    });

    test(
      'generated Campus VLAN build starter fails trunk instead of notChecked',
      () async {
        final starter = await LabFileTools.generate(build);
        final grade = starter.grade(build);
        expect(grade.earned, 0);
        expect(grade.pending, 0);
        expect(grade.assessed, 100);
        final trunk = grade.results.firstWhere(
          (row) => row.objective.id == 'trunk',
        );
        expect(trunk.status, LabObjectiveStatus.failed);
        expect(trunk.observed, contains('not configured as a trunk'));
        expect(trunk.observed, isNot(contains('does not name a port')));
      },
    );
  });

  group('Troubleshooting Challenge: the starter fails only the trunk', () {
    test('the shipped starter fails exactly the trunk objective', () {
      final grade = gradeFile('assets/labs/starter-trunk-repair.pkt', repair);
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .toList();
      expect(failed, hasLength(1));
      expect(failed.single.objective.id, 'trunk');
      expect(grade.earned, 40);
      expect(grade.assessed, 100);
      expect(failed.single.observed, contains('allowed 10'));
      expect(failed.single.observed, contains('10,20'));
      expect(failed.single.observed, contains('VLAN 20 does not cross'));
    });

    test('a repaired file passes every objective', () {
      final grade = gradeFile('test/fixtures/labs/trunk-correct.pkt', repair);
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.earned, 100);
    });

    test('unrelated preconfigured settings are still checked', () {
      final grade = gradeFile('assets/labs/starter-trunk-repair.pkt', repair);
      final staff = grade.results.firstWhere(
        (row) => row.objective.id == 'staff-access',
      );
      expect(staff.status, LabObjectiveStatus.passed);
      expect(staff.observed, contains('FastEthernet0/1'));
      final vlan20 = grade.results.firstWhere(
        (row) => row.objective.id == 'vlan-20',
      );
      expect(vlan20.status, LabObjectiveStatus.passed);
    });

    test('a file without the VLANs fails them with a reason', () {
      final grade = gradeFile('test/fixtures/labs/dhcp-correct.pkt', repair);
      final vlan = grade.results.firstWhere(
        (row) => row.objective.id == 'vlan-10',
      );
      expect(vlan.status, LabObjectiveStatus.failed);
      expect(vlan.observed, contains('no VLAN 10 definition'));
    });
  });

  group('Phase 2: IPv4/DHCP', () {
    test('a correct DHCP build earns every point', () {
      final grade = gradeFile('test/fixtures/labs/dhcp-correct.pkt', dhcp);
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.earned, 100);
      expect(grade.results.map((row) => row.objective.id), [
        'router-gateway',
        'dhcp-pool',
        'hosts-dhcp',
        'hosts-path',
      ]);
      expect(
        grade.results.every((row) => row.status == LabObjectiveStatus.passed),
        isTrue,
        reason: _failures(grade),
      );
      final pool = grade.results.firstWhere(
        (row) => row.objective.id == 'dhcp-pool',
      );
      expect(pool.observed, contains('192.168.50.0/24'));
      expect(pool.observed, contains('router-config'));
    });

    test('a wrong gateway and a static PC fail their own objectives', () {
      // Ground truth (sidecar decode of dhcp-incomplete.pkt): the pool's
      // default-router is 192.168.60.1 instead of 192.168.50.1, and PC2 is
      // static (192.168.50.77, DHCP off) while PC1 is automatic. The router
      // gateway and both cable paths are correct, so exactly dhcp-pool and
      // hosts-dhcp fail: 25 (gateway) + 20 (paths) = 45 earned.
      final grade = gradeFile('test/fixtures/labs/dhcp-incomplete.pkt', dhcp);
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .map((row) => row.objective.id)
          .toSet();
      expect(failed, {'dhcp-pool', 'hosts-dhcp'});
      final passed = grade.results
          .where((row) => row.status == LabObjectiveStatus.passed)
          .map((row) => row.objective.id)
          .toSet();
      expect(passed, {'router-gateway', 'hosts-path'});
      expect(grade.earned, 45);
      expect(grade.assessed, 100);
      expect(grade.pending, 0);
      final pool = grade.results.firstWhere(
        (row) => row.objective.id == 'dhcp-pool',
      );
      expect(pool.observed, contains('gateway 192.168.60.1'));
      final hosts = grade.results.firstWhere(
        (row) => row.objective.id == 'hosts-dhcp',
      );
      expect(hosts.observed, contains('PC2: a static address'));
    });
  });

  group('Phase 2: single-area OSPF', () {
    test('the starter fails the area objective only', () {
      final grade = gradeFile('assets/labs/starter-ospf-area.pkt', ospf);
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .toList();
      expect(failed, hasLength(1));
      expect(failed.single.objective.id, 'ospf-area-0');
      expect(failed.single.observed, contains('area 1'));
      expect(failed.single.observed, contains('192.168.10.1/24'));
      expect(grade.earned, 55);
    });

    test('the corrected file passes', () {
      final grade = gradeFile('test/fixtures/labs/ospf-correct.pkt', ospf);
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.results.map((row) => row.objective.id), [
        'ospf-process',
        'ospf-area-0',
        'transit',
        'lan-address',
      ]);
    });

    test('demo-lab earns only the transit point against this rubric', () {
      // Ground truth (sidecar decode of demo-lab.pkt): R2 has no OSPF
      // process and no LAN interface - its only address is the serial
      // transit to R1. So ospf-process, ospf-area-0 and lan-address fail,
      // and only the shared /30 transit earns its 20 points. (A transit
      // address alone must not pass lan-address: the rubric asks for a LAN
      // interface besides the transit link.)
      final grade = gradeFile('sidecar/demo-lab.pkt', ospf);
      final failed = grade.results
          .where((row) => row.status == LabObjectiveStatus.failed)
          .map((row) => row.objective.id)
          .toSet();
      expect(failed, {'ospf-process', 'ospf-area-0', 'lan-address'});
      final passed = grade.results
          .where((row) => row.status == LabObjectiveStatus.passed)
          .map((row) => row.objective.id)
          .toSet();
      expect(passed, {'transit'});
      expect(grade.earned, 20);
      expect(grade.assessed, 100);
      expect(grade.pending, 0);
      final process = grade.results.firstWhere(
        (row) => row.objective.id == 'ospf-process',
      );
      expect(process.observed, contains('R2: no `router ospf` process'));
    });
  });

  group('submission handling', () {
    test('an invalid file is refused with a clear message', () async {
      final dir = Directory.systemTemp.createTempSync('nb-lab-bad-');
      final file = File('${dir.path}/notes.pkt')..writeAsStringSync('hello');
      addTearDown(() => dir.deleteSync(recursive: true));
      await expectLater(
        LabSubmissionService.gradeFile(lab: build, path: file.path),
        throwsA(
          isA<LabSubmitError>().having(
            (error) => error.message,
            'message',
            contains('not a Packet Tracer save'),
          ),
        ),
      );
    });

    test('a missing file is refused without decoding anything', () async {
      await expectLater(
        LabSubmissionService.gradeFile(
          lab: build,
          path: 'C:/definitely/not/here.pkt',
        ),
        throwsA(
          isA<LabSubmitError>().having(
            (error) => error.kind,
            'kind',
            'missing',
          ),
        ),
      );
    });

    test('cancelling before decoding keeps nothing', () async {
      await expectLater(
        LabSubmissionService.gradeFile(
          lab: build,
          path: 'test/fixtures/labs/trunk-correct.pkt',
          isCancelled: () => true,
        ),
        throwsA(isA<LabSubmitCancelled>()),
      );
    });

    test('a real file is graded on a background isolate', () async {
      final grade = await LabSubmissionService.gradeFile(
        lab: build,
        path: 'test/fixtures/labs/trunk-correct.pkt',
      );
      expect(grade.allPassed, isTrue, reason: _failures(grade));
      expect(grade.fileHash, hasLength(64));
      expect(grade.fileName, 'trunk-correct.pkt');
    });

    test(
      'submission progress callbacks may hold unsendable UI state',
      () async {
        final receivePort = ReceivePort();
        final stages = <LabSubmitStage>[];
        try {
          final grade = await LabSubmissionService.gradeFile(
            lab: build,
            path: 'test/fixtures/labs/trunk-correct.pkt',
            onStage: (stage) {
              // This callback deliberately captures a non-sendable ReceivePort.
              receivePort.sendPort.send(stage.name);
              stages.add(stage);
            },
          );
          expect(grade.allPassed, isTrue, reason: _failures(grade));
          expect(stages, LabSubmitStage.values);
        } finally {
          receivePort.close();
        }
      },
    );
  });

  group('the configuration parser reads effective port state', () {
    test('trunk allow-lists, implicit all and access VLANs', () {
      final config = LabConfig.parse('''
hostname SW1
vlan 10
 name STAFF
exit
interface FastEthernet0/1
 switchport mode access
 switchport access vlan 10
 exit
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan 10,20-21
 exit
interface GigabitEthernet0/1
 switchport mode trunk
 exit
''');
      expect(config.declaredVlans, {10});
      expect(config.interfaceNamed('f0/1')!.accessVlan, 10);
      expect(config.interfaceNamed('Fa0/24')!.trunkAllowed, {10, 20, 21});
      expect(config.interfaceNamed('g0/1')!.trunkAllowed, isNull);
      expect(config.interfaceNamed('g0/1')!.carries(99).carries, isTrue);
      expect(config.interfaceNamed('f0/24')!.carries(30).carries, isFalse);
      expect(config.interfaceNamed('f0/1')!.carries(10).carries, isFalse);
    });

    test('an explicit "none" allow-list carries no VLAN', () {
      final config = LabConfig.parse('''
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan none
''');
      expect(config.interfaceNamed('f0/24')!.trunkAllowed, isEmpty);
      expect(config.interfaceNamed('f0/24')!.carries(10).carries, isFalse);
    });

    test('a missing RUNNINGCONFIG is unknown, not a failure', () {
      LabDevice deviceNamed(String name) => LabDevice(
        name: name,
        type: 'Switch',
        model: '2960',
        config: '',
        configObserved: false,
        parsed: LabConfig.empty,
        vlanIds: const [],
        dhcpPools: const [],
        ports: const [],
        serviceStates: const {},
      );
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: false,
        devices: [deviceNamed('SW1'), deviceNamed('SW2')],
        links: const [],
        artifactHash: '',
      );
      final objective = LabObjective(
        id: 'vlan',
        points: 10,
        type: LabRequirementType.vlanDefined,
        params: const {'vlan': 10},
        title: 't',
        titleAr: 'ت',
        expected: 'e',
        expectedAr: 'ه',
        lookHere: 'l',
        lookHereAr: 'ل',
      );
      final observation = objective.buildCheck().evaluate(evidence);
      expect(observation.status, LabObjectiveStatus.notChecked);
      expect(observation.observed, contains('not readable'));
    });
  });

  group('native Packet Tracer running-config', () {
    LabDevice deviceOf(
      String name,
      String type, {
      String config = '',
      bool observed = true,
      List<int> vlans = const [],
    }) => LabDevice(
      name: name,
      type: type,
      model: '2960',
      config: config,
      configObserved: observed,
      parsed: LabConfig.parse(config),
      vlanIds: vlans,
      dhcpPools: const [],
      ports: const [],
      serviceStates: const {},
    );

    LabObjective vlanObjective(int vlan, {int minimum = 1}) => LabObjective(
      id: 'vlan-$vlan',
      points: 10,
      type: LabRequirementType.vlanDefined,
      params: {'vlan': vlan, 'minimum': minimum},
      title: 't',
      titleAr: 'ت',
      expected: 'e',
      expectedAr: 'ه',
      lookHere: 'l',
      lookHereAr: 'ل',
    );

    test('a `!` separator closes the interface and keeps the OSPF block', () {
      final config = LabConfig.parse('''
hostname R1
!
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
!
router ospf 1
 network 192.168.10.0 0.0.0.255 area 0
!
''');
      expect(config.interfaceNamed('g0/0')!.ipCidr, '192.168.10.1/24');
      expect(config.interfaceNamed('g0/0')!.isShutdown, isFalse);
      expect(config.ospfProcesses, 1);
      expect(config.ospfNetworks, hasLength(1));
      expect(config.ospfNetworks.single.network, '192.168.10.0');
      expect(config.ospfNetworks.single.area, 0);
    });

    test('a network statement outside an OSPF process earns no credit', () {
      final config = LabConfig.parse('''
interface FastEthernet0/0
 ip address 10.0.0.1 255.255.255.0
 exit
network 10.0.0.0 0.0.0.255 area 0
''');
      expect(config.ospfProcesses, 0);
      expect(config.ospfNetworks, isEmpty);
    });

    test('four native routers are recognised by the OSPF objectives', () {
      final routers = [
        for (var i = 1; i <= 4; i++)
          deviceOf(
            'R$i',
            'Router',
            config:
                '''
hostname R$i
!
interface FastEthernet0/0
 ip address 10.0.0.$i 255.255.255.252
 no shutdown
!
interface FastEthernet0/1
 ip address 192.168.${10 + i}.1 255.255.255.0
 no shutdown
!
router ospf 1
 network 10.0.0.0 0.0.0.255 area 0
 network 192.168.${10 + i}.0 0.0.0.255 area 0
!
''',
          ),
      ];
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: routers,
        links: const [],
        artifactHash: '',
      );
      final process = LabObjective(
        id: 'ospf-process',
        points: 20,
        type: LabRequirementType.ospfProcesses,
        title: 't',
        titleAr: 'ت',
        expected: 'e',
        expectedAr: 'ه',
        lookHere: 'l',
        lookHereAr: 'ل',
      ).buildCheck().evaluate(evidence);
      final area = LabObjective(
        id: 'ospf-area',
        points: 45,
        type: LabRequirementType.ospfAllInArea,
        params: const {'area': 0},
        title: 't',
        titleAr: 'ت',
        expected: 'e',
        expectedAr: 'ه',
        lookHere: 'l',
        lookHereAr: 'ل',
      ).buildCheck().evaluate(evidence);
      expect(process.status, LabObjectiveStatus.passed);
      expect(area.status, LabObjectiveStatus.passed, reason: area.observed);
    });

    test('a trunk allow-list entry does not create the VLAN', () {
      final device = deviceOf(
        'SW1',
        'Switch',
        config: '''
hostname SW1
!
interface FastEthernet0/24
 switchport mode trunk
 switchport trunk allowed vlan 20
!
''',
      );
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [device],
        links: const [],
        artifactHash: '',
      );
      final observation = vlanObjective(20).buildCheck().evaluate(evidence);
      expect(observation.status, LabObjectiveStatus.failed);
      expect(observation.observed, contains('no VLAN 20 definition'));
    });

    test('an SVI reference alone does not create the VLAN', () {
      final device = deviceOf(
        'SW1',
        'Switch',
        config: '''
interface vlan 20
 ip address 192.168.20.1 255.255.255.0
!
''',
      );
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [device],
        links: const [],
        artifactHash: '',
      );
      expect(
        vlanObjective(20).buildCheck().evaluate(evidence).status,
        LabObjectiveStatus.failed,
      );
    });

    test('an explicit vlan block creates the VLAN', () {
      final device = deviceOf(
        'SW1',
        'Switch',
        config: '''
vlan 20
 name GUEST
 exit
''',
      );
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [device],
        links: const [],
        artifactHash: '',
      );
      expect(
        vlanObjective(20).buildCheck().evaluate(evidence).status,
        LabObjectiveStatus.passed,
      );
    });

    test('the VLAN database is creation evidence without a config', () {
      final device = deviceOf('SW1', 'Switch', observed: false, vlans: [20]);
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [device],
        links: const [],
        artifactHash: '',
      );
      expect(
        vlanObjective(20).buildCheck().evaluate(evidence).status,
        LabObjectiveStatus.passed,
      );
    });

    test('a save with no VLAN evidence is not checked', () {
      final device = deviceOf('SW1', 'Switch', observed: false);
      final evidence = LabEvidence(
        decoded: true,
        inventoryComplete: true,
        devices: [device],
        links: const [],
        artifactHash: '',
      );
      final observation = vlanObjective(20).buildCheck().evaluate(evidence);
      expect(observation.status, LabObjectiveStatus.notChecked);
    });
  });

  test('the UTF-8 fixture survives a decode/encode round trip', () {
    final bytes = File(
      'assets/labs/starter-trunk-repair.pkt',
    ).readAsBytesSync();
    final xml = utf8.decode(decryptPkt(bytes), allowMalformed: true);
    final again = encryptPkt(xml);
    final gradeA = gradeFile('assets/labs/starter-trunk-repair.pkt', repair);
    final evidence = evidenceOf(again);
    final gradeB = LabGrader.grade(
      labId: repair.id,
      labTitle: repair.title,
      labTitleAr: repair.titleAr,
      rubricVersion: repair.rubricVersion,
      objectives: repair.objectives,
      evidence: evidence,
      fileHash: crypto.sha256.convert(again).toString(),
      fileName: 'rebuilt.pkt',
    );
    expect(
      gradeB.fingerprint.replaceAll(RegExp(r'\|[a-f0-9]{64}'), ''),
      gradeA.fingerprint.replaceAll(RegExp(r'\|[a-f0-9]{64}'), ''),
    );
  });
}

String _failures(LabGrade grade) => grade.results
    .where((row) => row.status != LabObjectiveStatus.passed)
    .map((row) => '${row.objective.id}: ${row.status.name} - ${row.observed}')
    .join('\n');
