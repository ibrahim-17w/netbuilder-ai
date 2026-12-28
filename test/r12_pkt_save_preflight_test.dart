import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/topology_draft_store.dart';
import 'package:net_builder/widgets/pkt_plan_save_preflight.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = NetworkIntent(
  projectName: 'Test',
  nodes: [NetNode(name: 'PC1', type: 'pc')],
);
final _incompatible = _base.copyWith(
  nodes: const [NetNode(name: 'PC1', type: 'pc', model: 'Nonexistent-R12')],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'reports a known blocking template gap only for explicit .pkt target',
    () {
      expect(pktPlanSaveMismatches(_incompatible, null), isEmpty);
      expect(pktPlanSaveMismatches(_incompatible, 'gns3'), isEmpty);
      expect(pktPlanSaveMismatches(_base, 'packet-tracer'), isEmpty);
      expect(
        pktPlanSaveMismatches(_incompatible, 'pt'),
        contains(contains('No buildable pc template')),
      );
      final fitsFile = _base.copyWith(
        nodes: List.generate(51, (i) => NetNode(name: 'PC$i', type: 'pc')),
      );
      expect(pktPlanSaveMismatches(fitsFile, 'pt'), isEmpty);
    },
  );

  testWidgets('unresolved brief can cancel or explicitly save draft', (
    tester,
  ) async {
    const scope = 'project:unresolved';
    var saves = 0;
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await TopologyDraftStore().write(
      scope,
      _base.buildRevision,
      _incompatible.copyWith(questions: ['Which department should own PC1?']),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TopologyPreviewScreen(
          intent: _base,
          projectStorageId: scope,
          projectDraftBase: _base.buildRevision,
          onIntentSaved: (_) async {
            saves++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recover local draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recover draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Which department should own PC1?'), findsOneWidget);
    await tester.tap(find.text('Keep editing').last);
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save with open questions'));
    await tester.pumpAndSettle();
    expect(saves, 1);
  });
  for (final target in <String?>['packet-tracer', null]) {
    testWidgets('draft save scopes .pkt review: $target', (tester) async {
      const scope = 'project:preflight-fixture';
      var saves = 0;
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await TopologyDraftStore().write(
        scope,
        _base.buildRevision,
        _incompatible,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            intent: _base,
            projectStorageId: scope,
            projectDraftBase: _base.buildRevision,
            artifactTarget: target,
            onIntentSaved: (_) async {
              saves++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recover local draft'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recover draft'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.save_outlined));
      await tester.pumpAndSettle();
      if (target != null) {
        expect(saves, 0);
        expect(find.text('.pkt compatibility'), findsOneWidget);
        expect(find.textContaining('Nonexistent-R12'), findsWidgets);
        await tester.tap(find.text('Keep editing').last);
        await tester.pumpAndSettle();
        expect(saves, 0);
        await tester.tap(find.byIcon(Icons.save_outlined));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save plan only'));
        await tester.pumpAndSettle();
      } else {
        expect(find.text('.pkt compatibility'), findsNothing);
      }
      expect(saves, 1);
    });
  }
}
