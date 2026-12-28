import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:net_builder/services/local_campus_extension.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Memory extends MemoryService {
  final records = <BuildRecord>[];
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String key) async => null;
  @override
  Future<int> logBuild(BuildRecord r) async {
    records.add(r);
    return records.length;
  }
}

final plan = NetworkIntent.fromJson({
  'projectName': 'Campus',
  'nodes': [
    {'name': 'PC1', 'type': 'pc', 'siteId': 'Engineering'},
    {'name': 'PC2', 'type': 'pc', 'siteId': 'Science'},
    {'name': 'SW1', 'type': 'switch', 'siteId': 'Engineering'},
    {'name': 'R1', 'type': 'router', 'siteId': 'Administration'},
  ],
  'links': [
    {'a': 'PC1', 'aIf': 'eth0', 'b': 'SW1', 'bIf': 'Fa0/1', 'exactPorts': true},
    {'a': 'PC2', 'aIf': 'eth0', 'b': 'SW1', 'bIf': 'Fa0/2', 'exactPorts': true},
  ],
  'addressing': [
    {'node': 'PC1', 'iface': 'eth0', 'ipCidr': '192.0.2.5/24'},
  ],
});

void main() {
  test('unresolved fourth department does not invent baseline changes', () {
    final before = jsonEncode(plan.toPlannerJson());
    expect(ExpansionProposal.prepare(plan, 'Engineering', '20'), isNull);
    expect(ExpansionProposal.prepare(plan, 'Arts', ''), isNull);
    final draft = ExpansionProposal.prepare(plan, 'Arts', '18')!.detachedPlan();
    expect(draft.nodes, plan.nodes);
    expect(
      draft.notes.join(' '),
      contains('18 client IPv4 addresses and +18 access ports'),
    );
    expect(draft.links, plan.links);
    expect(draft.addressing, plan.addressing);
    expect(jsonEncode(plan.toPlannerJson()), before);
    expect(
      draft.notes.join(' '),
      contains('18 requested clients, not modeled'),
    );
  });
  test(
    'jack conflict normalizes port aliases and absent evidence is unknown',
    () {
      final conflict = reviewRoomMove(plan, 'PC1', 'SW1', 'FastEthernet0/2');
      expect(conflict.targetCables.single, contains('PC2'));
      expect(conflict.addresses.single, contains('192.0.2.5/24'));
      expect(conflict.alreadyThere, isFalse);
      expect(reviewRoomMove(plan, 'PC1', 'SW1', 'Fa0/1').alreadyThere, isTrue);
      expect(reviewRoomMove(plan, 'PC1', 'SW1', 'Fa0/99').knownJack, isFalse);
    },
  );
  testWidgets(
    'actual Projects Checks previews and saves only a detached project',
    (tester) async {
      tester.view
        ..physicalSize = const Size(410, 860)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final mem = _Memory();
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: mem,
          child: MaterialApp(
            home: ProjectChecksScreen(
              record: BuildRecord(
                id: 52,
                projectName: 'Campus',
                projectKey: 'original-52',
                instruction: '',
                intentJson: jsonEncode(plan.toPlannerJson()),
                target: 'packet-tracer',
                createdAt: DateTime.now(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final enter = find.text('Expansion branch');
      await tester.ensureVisible(enter);
      await tester.pumpAndSettle();
      await tester.tap(enter);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Arts');
      await tester.enterText(find.byType(TextField).last, '18');
      await tester.tap(find.text('Preview detached expansion'));
      await tester.pumpAndSettle();
      expect(mem.records, isEmpty);
      expect(
        find.textContaining('18 requested clients; no new nodes'),
        findsOneWidget,
      );
      await tester.tap(find.text('Save separate planned project'));
      await tester.pumpAndSettle();
      expect(mem.records.single.projectKey, isNot('original-52'));
      expect(mem.records.single.parentVersionId, isNull);
      expect(mem.records.single.status, 'planned');
      expect(find.textContaining('original was not changed'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final move = find.text('Room-move checklist');
      await tester.ensureVisible(move);
      await tester.pumpAndSettle();
      await tester.tap(move);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PC1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SW1').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'FastEthernet0/2');
      await tester.pumpAndSettle();
      expect(find.textContaining('Modeled port conflict'), findsOneWidget);
      expect(find.textContaining('192.0.2.5/24'), findsOneWidget);
      expect(mem.records, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
