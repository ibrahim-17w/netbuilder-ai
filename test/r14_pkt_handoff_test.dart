import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_file_workspace.dart';
import 'package:net_builder/screens/local_pkt_search.dart';
import 'package:net_builder/services/labs/lab_evidence.dart';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt_handoff_receipt.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'receipts never conflate accepted, canceled or unavailable platform result',
    () {
      expect(
        pktShareOutcome(ShareResultStatus.success),
        PktHandoffOutcome.platformAccepted,
      );
      expect(
        pktShareOutcome(ShareResultStatus.dismissed),
        PktHandoffOutcome.platformDismissed,
      );
      expect(
        pktShareOutcome(ShareResultStatus.unavailable),
        PktHandoffOutcome.platformUnconfirmed,
      );
    },
  );

  test('exact fingerprint catches a same-length replacement', () async {
    final folder = await Directory.systemTemp.createTemp('nb-r14-hash-');
    try {
      final path = '${folder.path}/test.pkt';
      final bytes = Uint8List.fromList([2, 3, 4]);
      await File(path).writeAsBytes(bytes);
      final inspection = LabFileInspection(
        'test.pkt',
        bytes,
        LabEvidence(
          decoded: true,
          inventoryComplete: true,
          devices: const [],
          links: const [],
          artifactHash: sha256.convert(bytes).toString(),
        ),
        {},
      );
      expect(await pktHandoffMatches(inspection, path), isTrue);
      await File(path).writeAsBytes([7, 3, 4]);
      expect(await pktHandoffMatches(inspection, path), isFalse);
    } finally {
      await folder.delete(recursive: true);
    }
  });

  testWidgets('compact local search filters full hash, revision and filename', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 660);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    LocalPktHit? selected;
    final targetHash = 'a' * 60 + '0f19';
    final records = [
      const LocalPktHit(name: 'Target.pkt', hash: '', revision: 'rev-test'),
      LocalPktHit(name: 'First.pkt', hash: targetHash, revision: 'rev-alpha'),
      LocalPktHit(name: 'Second.pkt', hash: 'b' * 64, revision: 'rev-beta'),
    ].skip(1).toList();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                selected = await searchLocalPkt(context, records, false),
            child: const Text('Find'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    for (final term in ['First.PKT', 'ALPHA', targetHash, '0F19']) {
      await tester.enterText(find.byType(TextField), term);
      await tester.pumpAndSettle();
      expect(find.text('First.pkt'), findsOneWidget);
      expect(find.text('Second.pkt'), findsNothing);
    }
    await tester.tap(find.text('First.pkt'));
    await tester.pumpAndSettle();
    expect(selected?.hash, targetHash);
  });

  testWidgets(
    'real workspace reopens locally, records fake platform outcome, refuses changed source',
    (tester) async {
      final sample = File('assets/labs/starter-trunk-repair.pkt');
      final fixture = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('nb-r14-source-');
        final copied = await sample.copy('${dir.path}/example.pkt');
        return (dir: dir, copied: copied);
      });
      addTearDown(() => fixture!.dir.delete(recursive: true));
      final file = fixture!.copied;
      var shares = 0;
      var packs = 0;
      Future<void> waitFor(Finder finder) async {
        await tester.runAsync(() async {
          for (var i = 0; i < 120; i++) {
            await tester.pump(const Duration(milliseconds: 25));
            if (finder.evaluate().isNotEmpty) return;
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
          fail('Missing $finder');
        });
        await tester.pumpAndSettle();
      }

      Future<void> press(String label) async {
        final action = find.text(label);
        await tester.ensureVisible(action);
        await tester.tap(action);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: LabFileWorkspace(
            initialPath: file.path,
            shareFile: (params) async {
              if (params.fileNameOverrides?.first == "review.json") {
                expect(params.files, hasLength(1));
                final manifest =
                    jsonDecode(
                          utf8.decode(await params.files!.first.readAsBytes()),
                        )
                        as Map;
                expect(manifest["originalAttached"], false);
                expect(manifest["checks"], isEmpty);
                expect(manifest.keys.toSet(), {
                  "format",
                  "fileSha256",
                  "assumptions",
                  "originalAttached",
                  "checks",
                });
                packs++;
                return const ShareResult("preview", ShareResultStatus.success);
              }
              shares++;
              return const ShareResult('fake', ShareResultStatus.success);
            },
          ),
        ),
      );
      await waitFor(find.text('Reopen locally'));
      await press('Share review pack');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await press('Share selection');
      await tester.runAsync(() async {
        for (var i = 0; i < 150 && packs == 0; i++) {
          await tester.pump(const Duration(milliseconds: 25));
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      });
      expect(packs, 1);
      await waitFor(find.text('Reopen locally'));
      await press('Reopen locally');
      await waitFor(find.textContaining('Reopened in NetBuilder.'));
      await press('Share file');
      await waitFor(find.textContaining('platform reported a share handoff'));
      expect(
        find.textContaining('Opening in the target app is not verified'),
        findsOneWidget,
      );
      expect(shares, 1);

      await tester.runAsync(() async {
        final bytes = await file.readAsBytes();
        bytes[0] = bytes[0] ^ 1;
        await file.writeAsBytes(bytes);
      });
      await press('Share file');
      await waitFor(find.textContaining('This exact file revision changed'));
      expect(shares, 1);
      expect(find.byKey(const Key('pkt-handoff-receipt')), findsNothing);
    },
  );
}
