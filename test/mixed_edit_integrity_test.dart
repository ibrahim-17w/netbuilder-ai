import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/plan_operation.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';

/// A compound turn applies every clause or none of it.
///
/// The established reader performs only the addition in "add a printer and
/// change SRV1 to DNS", and creates devices for an edit that names one the
/// plan lacks ("غيّر SRV9 إلى DNS" gave nine servers). These tests keep
/// either plan from standing in for the whole turn.
const office = 'Build 2 routers, 2 switches, 4 PCs and 1 server.';

RequestCoordinatorOutcome _turn(String line) {
  final base = NetworkIntent.parseSimple('mixed', office);
  final before = jsonEncode(base.toJson());
  final text = ChatTurnContinuity.editText(line, hasPlan: true);
  final legacy = NetworkIntent.followUp(
    previous: base,
    previousBrief: office,
    brief: text,
    parsed: NetworkIntent.parseSimple('mixed', text),
    project: 'mixed',
  );
  final outcome = RequestCoordinator.coordinate(
    text: text,
    turnId: 'mixed',
    conversationId: 'mixed',
    projectId: 'mixed',
    target: 'packet-tracer',
    base: base,
    baseBrief: office,
    legacyCandidate: legacy.plan,
    legacyBrief: legacy.brief,
  );
  expect(jsonEncode(base.toJson()), before, reason: line);
  return outcome;
}

String _explained(RequestCoordinatorOutcome outcome) => outcome
    .interpretation
    .issues
    .map((issue) => '${issue.code}: ${issue.message}')
    .join(' | ');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an addition and a service edit both land', () {
    final r = _turn('add a printer and change SRV1 to DNS');
    expect(r.isBlocked, isFalse, reason: _explained(r));
    final plan = r.candidate!;
    final printer = plan.nodes.singleWhere((node) => node.type == 'printer');
    expect(
      plan.links.any(
        (link) => link.a == printer.name || link.b == printer.name,
      ),
      isTrue,
      reason: 'the new printer must be cabled',
    );
    expect(
      plan.addressing.any(
        (row) => row.node == printer.name && row.ipCidr.trim().isNotEmpty,
      ),
      isTrue,
      reason: 'the new printer must be addressed',
    );
    expect(
      plan.nodes.singleWhere((node) => node.name == 'SRV1').services,
      contains('dns'),
      reason: 'the edit must not be dropped',
    );
    expect(
      r.changeSet?.operations.map((operation) => operation.kind),
      unorderedEquals([
        PlanOperationKind.addDevices,
        PlanOperationKind.assignService,
      ]),
    );
    expect(r.disposition.name, 'commit');
  });

  test('an addition and a rename both land', () {
    final r = _turn('add 2 PCs and rename PC1 to reception');
    expect(r.isBlocked, isFalse, reason: _explained(r));
    final plan = r.candidate!;
    expect(
      plan.nodes.map((node) => node.name),
      containsAll(['reception', 'PC5', 'PC6']),
    );
    expect(plan.nodes.any((node) => node.name == 'PC1'), isFalse);
    expect(
      plan.links.any((link) => link.a == 'reception' || link.b == 'reception'),
      isTrue,
    );
    for (final name in ['PC5', 'PC6']) {
      expect(
        plan.links.any((link) => link.a == name || link.b == name),
        isTrue,
        reason: name,
      );
      expect(
        plan.addressing.any((row) => row.node == name),
        isTrue,
        reason: name,
      );
    }
  });

  test('a reader plan that invents a device cannot stand in for the turn', () {
    // Read alone, this sentence makes the reader add a router and keep R1's
    // name. Neither the rename nor the printer may be committed from it.
    final r = _turn('add a printer and rename R1 to Edge1');
    expect(r.isBlocked, isTrue);
    expect(r.candidate, isNull);
    expect(r.changeSet, isNull);
    expect(r.interpretation.issues.map((issue) => issue.code), [
      'mixed_edit_unverified',
    ]);
    expect(
      r.interpretation.issues.single.message,
      contains('Nothing was applied'),
    );
    expect(r.interpretation.issues.single.message, contains('separate turns'));
  });

  test('an addition plus a removal waits for separate turns', () {
    final r = _turn('add 2 PCs and remove PC1');
    expect(r.isBlocked, isTrue, reason: _explained(r));
    expect(r.candidate, isNull);
    expect(
      r.interpretation.issues.map((issue) => issue.code),
      contains('mixed_edit_unverified'),
    );
    expect(r.interpretation.issues.single.message, contains('PC1'));
  });

  group('an edit naming a device the plan lacks is held, not invented', () {
    for (final line in [
      'غيّر SRV9 إلى DNS',
      'أضف طابعة وغيّر SRV9 إلى DNS',
      'add a printer\nmove R9 to the top',
      'add 2 switches and swap R1 with R9',
    ]) {
      test('"${line.replaceAll('\n', '\\n')}"', () {
        final r = _turn(line);
        expect(r.isBlocked, isTrue, reason: _explained(r));
        expect(r.candidate, isNull);
        expect(r.changeSet, isNull);
        expect(
          r.interpretation.issues.map((issue) => issue.code),
          contains('device_not_found'),
        );
        expect(
          _explained(r),
          contains(line.contains('R9') ? '"R9"' : '"SRV9"'),
        );
      });
    }
  });

  group('the hold does not touch turns it was not meant for', () {
    test('an Arabic service edit on a server the plan has still applies', () {
      final r = _turn('غيّر SRV1 إلى DNS');
      expect(r.isBlocked, isFalse, reason: _explained(r));
      expect(
        r.candidate!.nodes.singleWhere((node) => node.name == 'SRV1').services,
        contains('dns'),
      );
      expect(
        r.candidate!.nodes.where((node) => node.type == 'server'),
        hasLength(1),
      );
    });

    test('the Arabic "and-change" with an existing server still applies', () {
      final r = _turn('أضف طابعة وغيّر SRV1 إلى DNS');
      expect(r.isBlocked, isFalse, reason: _explained(r));
      expect(
        r.candidate!.nodes.singleWhere((node) => node.name == 'SRV1').services,
        contains('dns'),
      );
      expect(r.candidate!.nodes.any((node) => node.type == 'printer'), isTrue);
    });

    test('a setting that merely looks like a designator is not a device', () {
      // "Lab5" is an SSID and the verb takes settings, "vlan10" is lowercase:
      // neither names a device, so neither is held as missing.
      expect(_turn('set the SSID to Lab5').isBlocked, isFalse);
      final change = _turn('change R1 to use OSPF');
      expect(change.isBlocked, isFalse, reason: _explained(change));
      expect(change.candidate?.routing, 'ospf');
    });

    test('a typed edit keeps its own, more precise report', () {
      final r = _turn('add a printer and change only SRV9 to DNS');
      expect(r.isBlocked, isTrue);
      expect(
        r.interpretation.issues.map((issue) => issue.code).first,
        'device_not_found',
      );
      expect(
        r.interpretation.issues.where(
          (issue) => issue.code == 'device_not_found',
        ),
        hasLength(1),
      );
    });
  });
}
