import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/lab_whiteboard_screen.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:provider/provider.dart';

void main() {
  final lab = GradedLabCatalog.byId('labs-campus-vlan-build')!;
  const reference = Key('lab-whiteboard-reference');
  const scratch = ValueKey('lab-whiteboard-scratch-0');
  const entry = Key('open-lab-whiteboard');

  Future<void> start(
    WidgetTester tester,
    Size size, {
    bool arabic = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final memory = MemoryService();
    addTearDown(memory.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: LabChallengeScreen(lab: lab, arabic: arabic),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(entry));
    await tester.tap(find.byKey(entry));
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester tester, String kind) async {
    await tester.tap(find.byKey(const Key('lab-whiteboard-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('lab-whiteboard-kind-$kind')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'desktop real lab entry opens fixed reference and blank scratch',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await start(tester, const Size(1120, 800));
      final refFinder = find.byKey(reference);
      final scFinder = find.byKey(scratch);
      TopologyCanvas ref() => tester.widget<TopologyCanvas>(refFinder);
      TopologyCanvas sc() => tester.widget<TopologyCanvas>(scFinder);
      expect(
        tester.getRect(refFinder).right,
        lessThanOrEqualTo(tester.getRect(scFinder).left),
      );
      expect(ref().intent.nodes, hasLength(6));
      expect(ref().intent.addressing, isEmpty);
      expect(ref().intent.vlans, isEmpty);
      expect(ref().allowNodeDrag, isFalse);
      expect(sc().intent.nodes, isEmpty);
      expect(find.text('Submit a saved .pkt'), findsNothing);
      await add(tester, 'router');
      await add(tester, 'switch');
      expect(sc().intent.nodes.map((node) => node.name), ['R1', 'SW1']);
      await tester.tap(find.byKey(const Key('lab-whiteboard-connect')));
      await tester.pumpAndSettle();
      final router = find.descendant(
        of: scFinder,
        matching: find.bySemanticsLabel(RegExp(r'\bR1\b')),
      );
      expect(router, findsOneWidget);
      await tester.tap(router);
      await tester.pumpAndSettle();
      expect(sc().intent.links, hasLength(1));
      expect(sc().intent.links.single.a, 'SW1');
      expect(sc().intent.links.single.b, 'R1');

      await tester.tap(find.byTooltip('Remove selected device'));
      await tester.pumpAndSettle();
      expect(sc().intent.nodes, hasLength(1));
      expect(sc().intent.links, isEmpty);
      expect(ref().intent.nodes, hasLength(6));
      expect(ref().intent.links, hasLength(5));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(entry));
      await tester.pumpAndSettle();
      expect(sc().intent.nodes, isEmpty);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    '360px Arabic tabs retain scratch while viewing reference and hints',
    (tester) async {
      await start(tester, const Size(360, 740), arabic: true);
      expect(find.byType(LabWhiteboardScreen), findsOneWidget);
      expect(find.byKey(reference), findsNothing);
      expect(find.byKey(scratch), findsOneWidget);
      await add(tester, 'pc');
      await tester.tap(find.text('المرجع'));
      await tester.pumpAndSettle();
      expect(find.byKey(reference).hitTestable(), findsOneWidget);
      expect(find.byKey(scratch).hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('تلميحات الرسم'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tapAt(const Offset(8, 80));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('الرسم'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TopologyCanvas>(find.byKey(scratch))
            .intent
            .nodes
            .single
            .name,
        'PC1',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
