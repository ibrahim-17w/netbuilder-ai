import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/screens/modeled_what_if_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/modeled_flow_comparison.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'r10_offline_lessons_test.dart' show fixture, tap;

void main() {
  test('the same directed model flow reports its first difference', () {
    final raw = jsonEncode(fixture.toJson());
    final straight = fixture.copyWith(links: [fixture.links[0]]);
    final alternate = fixture.copyWith(
      links: [fixture.links[1], fixture.links[2]],
    );
    final result = ModeledFlowComparison.run(straight, alternate, 'A', 'B');
    expect(result.firstHopChange?.number, 1);
    expect(result.firstHopChange?.before?.to, 'B');
    expect(result.firstHopChange?.after?.to, 'C');
    final missing = ModeledFlowComparison.withoutDevice(fixture, 'B');
    expect(
      missing.links.every((link) => link.a != 'B' && link.b != 'B'),
      isTrue,
    );
    expect(ModeledFlowComparison.run(fixture, missing, 'A', 'B').after, isNull);
    expect(
      ModeledFlowComparison.run(fixture, fixture, 'A', 'B').firstHopChange,
      isNull,
    );
    expect(jsonEncode(fixture.toJson()), raw);
  });

  testWidgets(
    'real compact More action opens the scratch mode with no save or traffic',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var saves = 0, requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('unexpected', 503);
      });
      addTearDown(client.close);
      final plan = fixture.copyWith(links: [fixture.links[0]]);
      final raw = jsonEncode(plan.toJson());
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: TopologyPreviewScreen(
              intent: plan,
              onIntentSaved: (_) async {
                saves++;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('More actions'));
        await tap(tester, find.text('Modeled path what-if'));
        expect(find.byType(ModeledWhatIfScreen), findsOneWidget);
        await tap(tester, find.text('Flow source'));
        await tap(tester, find.text('A').last);
        await tap(tester, find.text('Flow destination'));
        await tap(tester, find.text('B').last);
        await tap(tester, find.text('Cable to mask'));
        await tap(tester, find.textContaining('1. A f0/1').last);
        expect(find.text('First differing modeled hop: 1'), findsOneWidget);
        expect(
          find.text('Masked: No modeled hop at this position'),
          findsOneWidget,
        );
        await tap(tester, find.text('Restore selected cable on scratch copy'));
        expect(find.textContaining('Restored:'), findsWidgets);
        await tap(tester, find.byType(BackButton));
        expect(find.byType(TopologyPreviewScreen), findsOneWidget);
        expect(jsonEncode(plan.toJson()), raw);
        expect(saves, 0);
        expect(requests, 0);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
}
