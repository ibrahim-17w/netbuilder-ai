import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/local_qa_gap_board.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/pkt/pkt_export_service.dart';
import 'package:net_builder/services/pkt/pkt_storage_preflight.dart';
import 'package:provider/provider.dart';

class _Preferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

String machineLog({
  bool complete = true,
  String result = 'success',
  bool skipped = false,
}) => [
  {
    'type': 'testStart',
    'test': {'id': 3, 'name': localQaScenarios.first.fixture},
  },
  {'type': 'testDone', 'testID': 3, 'result': result, 'skipped': skipped},
  {
    'type': 'testStart',
    'test': {'id': 4, 'name': 'unrecognized synthetic check'},
  },
  {'type': 'testDone', 'testID': 4, 'result': 'success'},
  if (complete) {'type': 'done', 'success': result == 'success'},
].map(jsonEncode).join('\n');

void main() {
  test(
    'Android local export gate refuses insufficient and unconfirmed storage before invoking saver',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'offline-storage-test-',
      );
      addTearDown(() => dir.deleteSync(recursive: true));
      final source = File('${dir.path}/fixture.bin');
      final original = Uint8List.fromList([10, 20, 30]);
      await source.writeAsBytes(original);
      var invoked = 0;
      Future<String?> mockSave({
        required String fileName,
        required Uint8List bytes,
        String? type,
        String? dialogTitle,
      }) async {
        invoked++;
        expect(bytes, original);
        return 'authorized-fixture-destination';
      }

      Future<PktExport> attempt(PktStorageRead read) =>
          PktExportService.saveToChosenFolder(
            source,
            suggestedName: 'demo.pkt',
            saveBytes: mockSave,
            androidWorkspaceCheck: read,
          );
      const budget = PktStoragePreflight.workspaceReserve + 6;
      final low = await attempt(
        () async => (available: budget - 1, writable: true),
      );
      expect(low.failed, isTrue);
      expect(low.prompted, isFalse);
      expect(low.message, contains('Not enough space'));
      final noAccess = await attempt(
        () async => (available: budget + 999, writable: false),
      );
      expect(noAccess.failed, isTrue);
      final unknown = await attempt(() async => null);
      expect(unknown.message, contains('did not start'));
      expect(invoked, 0);
      final ready = await attempt(
        () async => (available: budget, writable: true),
      );
      expect(ready.failed, isFalse);
      expect(
        ready.message,
        contains('selected destination has not been checked'),
      );
      expect(invoked, 1);
      expect(await source.readAsBytes(), original);
    },
  );

  test(
    'QA board counts only allowlisted outcomes, never skipped or interrupted as pass',
    () {
      final title = localQaScenarios.first.title;
      final success = reviewLocalQaMachineLog(machineLog());
      expect(success.recognized, 1);
      expect(success.signals[title], LocalQaSignal.passed);
      expect(success.signals.values, contains(LocalQaSignal.noFixture));
      expect(
        reviewLocalQaMachineLog(machineLog(complete: false)).signals[title],
        LocalQaSignal.notRun,
      );
      expect(
        reviewLocalQaMachineLog(machineLog(skipped: true)).signals[title],
        LocalQaSignal.notRun,
      );
      expect(
        reviewLocalQaMachineLog(machineLog(result: 'failure')).signals[title],
        LocalQaSignal.failed,
      );
      expect(
        () => reviewLocalQaMachineLog('x' * (1024 * 1024 + 1)),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'Labs opens local QA board and scrubs pasted log after a verified fixture',
    (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<MemoryService>.value(
          value: _Preferences(),
          child: MaterialApp(
            home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final route = find.byKey(const Key('open-local-qa-board'));
      await tester.ensureVisible(route);
      await tester.tap(route);
      await tester.pumpAndSettle();
      final input = find.byKey(const Key('qa-machine-log'));
      await tester.enterText(input, machineLog(result: 'failure'));
      final review = find.byKey(const Key('qa-review-log'));
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(find.textContaining('Failed fixture'), findsOneWidget);
      expect(find.textContaining('Passed local fixture'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
