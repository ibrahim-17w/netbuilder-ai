import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/manual_topology_references.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

NetworkIntent plan({
  String firstPort = 'Gi0/0',
  bool reversed = false,
  bool exact = true,
}) {
  return NetworkIntent(
    projectName: '<lab>',
    nodes: const [
      NetNode(
        name: 'R1',
        type: 'router',
        model: '2911',
        serviceRules: {'password': 'fixture-secret'},
      ),
      NetNode(name: 'SW1', type: 'switch', model: '2960'),
    ],
    links: [
      NetLink(
        a: reversed ? 'SW1' : 'R1',
        aIf: reversed ? 'Fa0/1' : firstPort,
        b: reversed ? 'R1' : 'SW1',
        bIf: reversed ? firstPort : 'Fa0/1',
        cable: 'copper',
        exactPorts: exact,
      ),
    ],
  );
}

Future<void> openOutline(
  WidgetTester tester,
  NetworkIntent intent, {
  String project = 'fixture-1',
}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      home: TopologyPreviewScreen(intent: intent, projectStorageId: project),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
  final row = find.text('Topology outline');
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> openChecklist(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Physical cable checklist'));
  await tester.pumpAndSettle();
}

class ChecklistSave implements FileDialogs {
  String? contents;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    expect(fileName, 'physical-cable-checklist.html');
    expect(mimeType, 'text/html');
    contents = utf8.decode(bytes);
    return Uri.file(r'C:\temp\fake-checklist.html');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('reused alias-equivalent port blocks manual evidence on both links', () {
    final conflict = PhysicalCableChecklist.fromPlan(
      const NetworkIntent(
        projectName: 'Conflicting example',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'SW1', type: 'switch'),
          NetNode(name: 'SW2', type: 'switch'),
        ],
        links: [
          NetLink(
            a: 'R1',
            aIf: 'Gi0/0',
            b: 'SW1',
            bIf: 'Fa0/1',
            cable: 'copper',
            exactPorts: true,
          ),
          NetLink(
            a: 'R1',
            aIf: 'GigabitEthernet0/0',
            b: 'SW2',
            bIf: 'Fa0/1',
            cable: 'copper',
            exactPorts: true,
          ),
        ],
      ),
    );
    expect(conflict.rows.length, 2);
    expect(conflict.rows.every((row) => !row.markable), isTrue);
  });

  testWidgets(
    'actual topology outline opens contextual offline command inventory',
    (tester) async {
      await openOutline(tester, plan());
      await tester.tap(find.byKey(const ValueKey('outline-R1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Packet Tracer command reference'));
      await tester.pumpAndSettle();
      expect(find.text('show ip route'), findsOneWidget);
      expect(find.text('show vlan brief'), findsNothing);
      await tester.tap(find.text('Device-wide commands'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gi0/0').last);
      await tester.pumpAndSettle();
      expect(find.text('show interfaces Gi0/0'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'show fake');
      await tester.pumpAndSettle();
      expect(find.text('Command not verified for this view'), findsOneWidget);
    },
  );

  testWidgets(
    'cable marks persist per project and physical revision; a different interface clears',
    (tester) async {
      final row = find.byKey(const ValueKey('cable-check-0'));
      Future<void> show(NetworkIntent p, {String project = 'fixture-1'}) async {
        await openOutline(tester, p, project: project);
        await openChecklist(tester);
      }

      bool isChecked() => tester.widget<CheckboxListTile>(row).value == true;
      await show(plan());
      expect(isChecked(), isFalse);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(isChecked(), isTrue);
      final originalDialogs = FileDialogs.instance;
      final fakePrint = ChecklistSave();
      FileDialogs.instance = fakePrint;
      addTearDown(() => FileDialogs.instance = originalDialogs);
      await tester.tap(find.byTooltip('Save printable checklist'));
      await tester.pumpAndSettle();
      expect(fakePrint.contents, contains('Marked'));
      expect(fakePrint.contents, contains('R1 / Gi0&#47;0'));
      await show(plan(reversed: true));
      expect(isChecked(), isTrue);
      await show(plan(), project: 'fixture-2');
      expect(isChecked(), isFalse);
      await show(plan(firstPort: 'Gi0/1'));
      expect(isChecked(), isFalse);
      expect(
        find.textContaining('prior revision marks were cleared'),
        findsOneWidget,
      );
      await show(plan(exact: false));
      expect(tester.widget<CheckboxListTile>(row).onChanged, isNull);
    },
  );

  test(
    'printable content includes actual checked endpoints, escapes labels and omits config',
    () {
      final checklist = PhysicalCableChecklist.fromPlan(plan());
      final row = checklist.rows.single;
      final doc = checklist.printable('<lab>', {row.id});
      expect(doc, contains('&lt;lab&gt;'));
      expect(doc, contains('R1 / Gi0&#47;0'));
      expect(doc, contains('SW1 / Fa0&#47;1'));
      expect(doc, contains('Marked'));
      expect(doc, isNot(contains('fixture-secret')));
      expect(
        PacketTracerCommandReference.forDevice(
          const NetNode(name: 'PC1', type: 'pc'),
        ),
        isEmpty,
      );
    },
  );
}
