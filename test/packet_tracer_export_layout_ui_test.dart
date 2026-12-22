import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';

NetworkIntent fixture() => NetworkIntent.parseSimple(
  'Campus rehearsal',
  '1 router, 2 switches, 6 PCs',
).copyWith(notes: ['layout: radial'], layout: const {'R1': Offset(90, 410)});

void main() {
  testWidgets(
    'organize action is explicit and one Undo restores the former drawing',
    (tester) async {
      final original = fixture();
      NetworkIntent? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            intent: original,
            onIntentSaved: (plan) async {
              saved = plan;
            },
          ),
        ),
      );
      Future<void> dialog() async {
        await tester.tap(find.byTooltip('More actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Organize for Packet Tracer'));
        await tester.pumpAndSettle();
      }

      await dialog();
      expect(find.textContaining('preview-only'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsNothing);
      await dialog();
      await tester.tap(find.text('Apply device lanes'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved?.layout, original.layout);
      expect(tester.takeException(), isNull);
    },
  );
}
