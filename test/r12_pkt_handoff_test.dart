import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/screens/pkt_reopen_checklist.dart';
import 'package:net_builder/screens/lab_file_workspace.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bytes = Uint8List.fromList([52, 3, 9]);
  final hash = sha256.convert(bytes).toString();
  final evidence = LabEvidence(
    decoded: true,
    inventoryComplete: true,
    devices: const [],
    links: const [],
    artifactHash: hash,
  );
  final file = LabFileInspection('sample.pkt', bytes, evidence, {});
  test('failed replacement preserves last confirmed bytes and shelf', () async {
    SharedPreferences.setMockInitialValues({});
    final root = await Directory.systemTemp.createTemp('nb-verified-shelf-');
    try {
      await VerifiedPkt.keep(file, root: root);
      await expectLater(
        VerifiedPkt.keep(
          LabFileInspection('bad.pkt', Uint8List(1), evidence, {}),
          root: root,
        ),
        throwsA(isA<LabSubmitError>()),
      );
      expect((await VerifiedPkt.latest())?.name, 'sample.pkt');
      expect(
        await (await LabFileArchive.find(hash, root: root))!.readAsBytes(),
        bytes,
      );
    } finally {
      await root.delete(recursive: true);
    }
  });
  testWidgets('confirm only explicit observations; cancel has no effect', (
    t,
  ) async {
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showPktChecklist(context, file, false);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(result, false);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byType(Checkbox).at(i));
      await t.pump();
    }
    await t.tap(find.text('Keep verified copy'));
    await t.pumpAndSettle();
    expect(result, true);
  });
  testWidgets('actual file workspace exposes shelf, not during an exam', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: LabFileWorkspace()));
    await t.pumpAndSettle();
    expect(find.byTooltip('Last verified file'), findsOneWidget);
    await t.pumpWidget(
      const MaterialApp(home: LabFileWorkspace(starterOnly: true)),
    );
    await t.pumpAndSettle();
    expect(find.byTooltip('Last verified file'), findsNothing);
  });
}
