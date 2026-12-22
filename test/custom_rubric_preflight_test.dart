import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_custom_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/custom_assignment.dart';
import 'package:net_builder/services/labs/custom_rubric_preflight.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Memory extends MemoryService {
  final store = <String, String>{};
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String name) async => store[name];
  @override
  Future<void> setPref(String name, String value) async {
    store[name] = value;
  }
}

LabObjective _address(Map<String, Object> scope, {String id = 'ipv4'}) =>
    const LabObjective(
      id: 'ipv4',
      points: 50,
      type: LabRequirementType.interfaceAddress,
      title: 'One valid outcome',
      titleAr: 'خيار صالح واحد',
      expected: 'The observed endpoint',
      expectedAr: 'الطرف المرصود',
      lookHere: 'Inspect address',
      lookHereAr: 'راجع العنوان',
    ).copyWith(id: id, params: scope);

List<Map<String, Object>> _devices(String? a, String? b) => [
  for (final (name, address) in [('R1', a), ('R2', b)])
    if (address != null)
      {
        'name': name,
        'type': 'router',
        'configObserved': true,
        'config':
            'interface GigabitEthernet0/0\n ip address $address 255.255.255.0',
      },
];

void main() {
  const a = {'address': '192.168.10.10/24', 'node': 'R1', 'iface': 'Gi0/0'};
  const b = {
    'alternateAddress': '192.168.20.20/24',
    'alternateNode': 'R2',
    'alternateIface': 'Gi0/0',
  };

  test(
    'preflight keeps optional scope, detects partial and repeated executable conditions',
    () {
      expect(
        CustomRubricPreflight.inspect([
          _address({'address': '192.168.10.10/24'}),
        ]),
        [null],
      );
      expect(
        CustomRubricPreflight.inspect([
          _address({'address': '192.168.10.10/24', 'node': 'R1'}),
        ]),
        [RubricIssue.endpointPair],
      );
      expect(
        CustomRubricPreflight.inspect([
          _address(a),
          _address({
            ...a,
            'node': 'r1',
            'iface': 'GigabitEthernet0/0',
          }, id: 'other'),
        ]),
        [null, RubricIssue.duplicate],
      );
      expect(
        CustomRubricPreflight.inspect([
          _address({...a, 'alternateRequested': true}),
        ]),
        [RubricIssue.alternative],
      );
      expect(
        CustomRubricPreflight.inspect([
          _address({
            ...a,
            'alternateAddress': a['address']!,
            'alternateNode': 'r1',
            'alternateIface': 'g0/0',
          }),
        ]),
        [RubricIssue.repeatedAlternative],
      );
      expect(
        CustomAssignmentBuilder.draft(
          'Create VLAN 10 and configure DNS.',
        ).omissions,
        isNotEmpty,
      );
      expect(
        CustomAssignmentBuilder.draft(
          'A trunk carries VLAN 10.',
        ).objectives.any((row) => row.type == LabRequirementType.trunkCarries),
        isTrue,
      );
    },
  );

  test(
    'either proven IPv4 configuration earns points once; unobserved alternative remains pending',
    () {
      final objective = LabObjective.fromJson(_address({...a, ...b}).toJson());
      LabGrade grade(String? ipA, String? ipB) => LabGrader.grade(
        labId: 'synthetic',
        labTitle: 'Synthetic',
        labTitleAr: 'مختبر',
        rubricVersion: 2,
        objectives: [objective],
        evidence: LabEvidence.fromAudit({
          'devices': _devices(ipA, ipB),
          'inventoryComplete': false,
        }),
        fileHash: '',
        fileName: 'synthetic.pkt',
      );
      expect(grade('192.168.10.10', null).earned, 50);
      expect(grade(null, '192.168.20.20').earned, 50);
      expect(grade('192.168.10.10', '192.168.20.20').earned, 50);
      expect(
        grade('192.168.10.11', '192.168.20.21').results.single.status,
        LabObjectiveStatus.failed,
      );
      expect(
        grade('192.168.10.11', null).results.single.status,
        LabObjectiveStatus.notChecked,
      );
      expect(grade('192.168.10.11', null).pending, 50);
    },
  );

  Future<_Memory> open(WidgetTester t, String phrase) async {
    t.view.physicalSize = const Size(1100, 1320);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final memory = _Memory();
    addTearDown(memory.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<GradedLab>(
                  context,
                  MaterialPageRoute(builder: (_) => const LabCustomScreen()),
                ),
                child: const Text('Open authoring'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open authoring'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, phrase);
    await t.ensureVisible(find.text('Draft the rubric'));
    await t.tap(find.text('Draft the rubric'));
    await t.pumpAndSettle();
    return memory;
  }

  test(
    'an unscoped alternative never infers absence from incomplete inventory',
    () {
      final row = _address({...a, 'alternateAddress': '192.168.20.20/24'});
      final status = row
          .buildCheck()
          .evaluate(
            LabEvidence.fromAudit({
              'devices': _devices('192.168.10.11', null),
              'inventoryComplete': false,
            }),
          )
          .status;
      expect(status, LabObjectiveStatus.notChecked);
    },
  );

  Finder field(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  bool canApprove(WidgetTester t) =>
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Approve and open'),
          )
          .onPressed !=
      null;
  Future<void> click(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> set(WidgetTester t, Finder f, String value) async {
    await t.ensureVisible(f);
    await t.enterText(f, value);
    await t.pumpAndSettle();
  }

  testWidgets(
    'authoring shows inline exact-scope errors and saves an explicitly authored alternative',
    (t) async {
      final memory = await open(
        t,
        'Configure an interface with 192.168.10.10/24.',
      );
      expect(canApprove(t), isTrue);
      await set(t, field('Exact device (optional)'), 'R1');
      expect(
        find.text(
          'Enter both device and port, or leave both blank for a flexible scope.',
        ),
        findsOneWidget,
      );
      expect(canApprove(t), isFalse);
      await set(t, field('Exact port (optional)'), 'Gi0/0');
      expect(canApprove(t), isTrue);
      await click(t, find.text('Add an accepted alternative'));
      expect(canApprove(t), isFalse);
      await set(t, field('Alternative IPv4 address'), '192.168.20.20/24');
      expect(canApprove(t), isTrue);
      await set(t, field('Alternative device (optional)'), 'R2');
      expect(canApprove(t), isFalse);
      await set(t, field('Alternative port (optional)'), 'Gi0/0');
      expect(canApprove(t), isTrue);
      await click(t, find.text('Approve and open'));
      final stored = (await CustomLabStore(memory).load()).single;
      final row = stored.objectives.singleWhere(
        (o) => o.type == LabRequirementType.interfaceAddress,
      );
      expect(row.params, {...a, ...b});
      expect(stored.rubricVersion, 2);
      expect(row.expected, contains('points count once'));
    },
  );

  testWidgets('authored checkpoints stay optional, local and ungraded', (
    t,
  ) async {
    t.view.physicalSize = const Size(1000, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final memory = _Memory();
    addTearDown(memory.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(
            body: LabsScreen(onUseBrief: (_, _) => fail('No chat')),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await click(t, find.text('Custom assignment'));
    await set(
      t,
      find.byType(TextField).first,
      'Configure an interface with 192.168.10.10/24.',
    );
    await click(t, find.text('Draft the rubric'));
    final input = find.byKey(const Key('author-practice-checkpoints'));
    expect(canApprove(t), isTrue);
    await set(t, input, List.filled(9, 'Too many').join('\n'));
    expect(canApprove(t), isFalse);
    await set(
      t,
      input,
      'Describe how the lab topology is wired.\n\nWrite down one learning point.',
    );
    expect(canApprove(t), isTrue);
    final before =
        find.textContaining('Total: ').evaluate().single.widget as Text;
    await click(t, find.text('Approve and open'));
    final saved = (await CustomLabStore(memory).load()).single;
    expect(saved.practiceCheckpoints, [
      'Describe how the lab topology is wired.',
      'Write down one learning point.',
    ]);
    expect(before.data, 'Total: ${saved.points} points');
    expect(saved.rubricVersion, 1);
    expect(
      saved.objectives.every((row) => !row.title.contains('learning point')),
      isTrue,
    );
    expect(saved.notGradedEn, isEmpty);
    expect(
      find.textContaining('Marks are for this visit only'),
      findsOneWidget,
    );
    final marker = find.byKey(const ValueKey('author-checkpoint-0'));
    await click(t, marker);
    expect(t.widget<CheckboxListTile>(marker).value, isTrue);
    expect(
      memory.store.keys.where((key) => key.startsWith('graded-lab-attempts:')),
      isEmpty,
    );
    await click(t, find.text('Exam'));
    expect(marker, findsNothing);
    expect(find.text('Submit a saved .pkt'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test(
    'legacy and official assignment JSON cannot acquire author checkpoints',
    () {
      final published = GradedLabCatalog.all.first;
      final forged = GradedLab.fromJson({
        ...published.toJson(),
        'practiceCheckpoints': ['Unrelated'],
      });
      expect(forged.practiceCheckpoints, isEmpty);
      expect(forged.points, published.points);
      final draft = CustomAssignmentBuilder.draft(
        'Configure an interface with 192.168.10.10/24.',
      ).toLab();
      final invalid = GradedLab.fromJson({
        ...draft.toJson(),
        'practiceCheckpoints': [3],
      });
      expect(invalid.practiceCheckpoints, isEmpty);
      expect(invalid.points, draft.points);
    },
  );

  test('identical packet evidence grades identically with author notes', () {
    final plain = CustomAssignmentBuilder.draft(
      'Configure an interface with 192.168.10.10/24.',
    ).toLab();
    final annotated = GradedLab.fromJson({
      ...plain.toJson(),
      'practiceCheckpoints': ['Compare your observations before submitting.'],
    });
    expect(annotated.practiceCheckpoints, isNotEmpty);
    for (final devices in [
      _devices('192.168.10.10', null),
      _devices('192.168.10.11', null),
      <Map<String, Object>>[],
    ]) {
      final evidence = LabEvidence.fromAudit({
        'devices': devices,
        'inventoryComplete': devices.isNotEmpty,
      });
      Map<String, dynamic> assess(GradedLab lab) => LabGrader.grade(
        labId: lab.id,
        labTitle: lab.title,
        labTitleAr: lab.titleAr,
        rubricVersion: lab.rubricVersion,
        objectives: lab.objectives,
        evidence: evidence,
        fileHash: 'fixture',
        fileName: 'sample.pkt',
        at: DateTime.utc(2026),
      ).toJson();
      expect(assess(annotated), assess(plain));
    }
  });

  testWidgets(
    'duplicate reviewed criteria cannot approve and removed objectives require acknowledgment',
    (t) async {
      await open(t, 'Define VLAN 10 and VLAN 20 on a switch.');
      final vlans = field('VLAN');
      expect(vlans, findsNWidgets(2));
      await set(t, vlans.last, '10');
      expect(
        find.text('Another objective already grades the same outcome.'),
        findsOneWidget,
      );
      expect(canApprove(t), isFalse);
      await click(t, find.byTooltip('Remove').at(1));
      expect(canApprove(t), isFalse);
      await click(
        t,
        find.text(
          'I understand the removed or uncovered requirements will not be graded.',
        ),
      );
      expect(canApprove(t), isTrue);
    },
  );
}
