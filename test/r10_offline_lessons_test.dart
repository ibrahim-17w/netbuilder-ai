import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/interface_state_lesson_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/screens/unplugged_link_screen.dart';
import 'package:net_builder/services/labs/unplugged_link_exercise.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _LocalLabPreferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

const fixture = NetworkIntent(
  projectName: 'Offline cabling lesson',
  nodes: [
    NetNode(name: 'A', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'B', type: 'switch', model: '2960-24TT'),
    NetNode(name: 'C', type: 'switch', model: '2960-24TT'),
  ],
  links: [
    NetLink(
      a: 'A',
      b: 'B',
      aIf: 'f0/1',
      bIf: 'f0/1',
      cable: 'copper',
      exactPorts: true,
    ),
    NetLink(
      a: 'A',
      b: 'C',
      aIf: 'f0/2',
      bIf: 'f0/1',
      cable: 'copper',
      exactPorts: true,
    ),
    NetLink(
      a: 'B',
      b: 'C',
      aIf: 'f0/2',
      bIf: 'f0/2',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
);

Future<void> tap(WidgetTester tester, Finder item) async {
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('actual Practice menu opens the interface lesson offline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = _LocalLabPreferences();
    addTearDown(memory.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(body: LabsScreen(onUseBrief: (_, _) {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Interactive break-fix labs').first);
    await tap(tester, find.text('Read an interface state').first);
    expect(find.byType(InterfaceStateLessonScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'alternative and failed paths do not mutate input or remove parallel links',
    () {
      final raw = jsonEncode(fixture.toJson());
      final ring = UnpluggedLinkExercise(fixture);
      expect(ring.path('A', 'B'), ['A', 'B']);
      expect(ring.path('A', 'B', omittedCable: 0), ['A', 'C', 'B']);
      final bridge = UnpluggedLinkExercise(
        fixture.copyWith(links: [fixture.links[0]]),
      );
      expect(bridge.path('A', 'B', omittedCable: 0), isEmpty);
      final parallel = UnpluggedLinkExercise(
        fixture.copyWith(
          links: [
            fixture.links[0],
            const NetLink(
              a: 'A',
              b: 'B',
              aIf: 'f0/7',
              bIf: 'f0/7',
              cable: 'copper',
              exactPorts: true,
            ),
          ],
        ),
      );
      expect(parallel.path('A', 'B', omittedCable: 1), ['A', 'B']);
      expect(parallel.path('A', 'Z'), isEmpty);
      final nonNetworkLinks = UnpluggedLinkExercise(
        fixture.copyWith(
          links: const [
            NetLink(
              a: 'A',
              aIf: 'console',
              b: 'B',
              bIf: 'rs232',
              cable: 'console',
            ),
            NetLink(
              a: 'B',
              aIf: 'wlan0',
              b: 'C',
              bIf: 'wlan0',
              cable: 'wireless',
            ),
          ],
        ),
      );
      expect(nonNetworkLinks.cables, isEmpty);
      expect(nonNetworkLinks.path('A', 'C'), isEmpty);
      expect(jsonEncode(fixture.toJson()), raw);
      final oversized = fixture.copyWith(
        nodes: List.generate(501, (i) => NetNode(name: 'N$i', type: 'pc')),
      );
      expect(UnpluggedLinkExercise(oversized).supported, isFalse);
    },
  );

  testWidgets(
    'actual open preview compares one cable loss with no save and no HTTP',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var saves = 0;
      var network = 0;
      final client = MockClient((request) async {
        network++;
        return http.Response('Unexpected network use', 503);
      });
      addTearDown(client.close);
      final raw = jsonEncode(fixture.toJson());
      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: TopologyPreviewScreen(
              intent: fixture,
              onIntentSaved: (_) async {
                saves++;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('More actions'));
        await tap(tester, find.text('What if one cable is unplugged?'));
        expect(find.byType(UnpluggedLinkScreen), findsOneWidget);
        await tap(tester, find.byKey(const Key('what-if-source')));
        await tap(tester, find.text('A').last);
        await tap(tester, find.byKey(const Key('what-if-destination')));
        await tap(tester, find.text('B').last);
        await tap(tester, find.byKey(const Key('what-if-link')));
        await tap(tester, find.text('A f0/1 ↔ B f0/1').last);
        await tap(tester, find.byKey(const Key('what-if-compare')));
        expect(find.text('A → B'), findsOneWidget);
        expect(find.text('A → C → B'), findsOneWidget);
        await tap(tester, find.byType(BackButton));
        expect(find.byType(TopologyPreviewScreen), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(jsonEncode(fixture.toJson()), raw);
        expect(saves, 0);
        expect(network, 0);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets(
    'Arabic lesson keeps sample CLI LTR and separates three down states',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(home: InterfaceStateLessonScreen(arabic: true)),
      );
      final output = find.byKey(const Key('interface-state-output'));
      expect(
        tester.widget<SelectableText>(output).textDirection,
        TextDirection.ltr,
      );
      expect(Directionality.of(tester.element(output)), TextDirection.rtl);
      expect(
        tester.widget<SelectableText>(output).data,
        contains('administratively down'),
      );
      await tap(
        tester,
        find.byKey(const ValueKey('interface-state-carrierAbsent')),
      );
      await tap(tester, find.byKey(const Key('interface-state-check')));
      await tester.ensureVisible(
        find.byKey(const Key('interface-state-resolution')),
      );
      expect(find.text('راجع الحالتين مجدداً'), findsOneWidget);
      await tap(
        tester,
        find.byKey(const ValueKey('interface-state-adminDisabled')),
      );
      await tap(tester, find.byKey(const Key('interface-state-check')));
      expect(find.text('صحيح'), findsOneWidget);
      await tap(tester, find.byKey(const Key('interface-state-sample')));
      await tap(tester, find.text('2 · GigabitEthernet0/2').last);
      expect(
        tester.widget<SelectableText>(output).data,
        isNot(contains('administratively')),
      );
      expect(find.byKey(const Key('interface-state-resolution')), findsNothing);
      await tap(tester, find.byKey(const Key('interface-state-sample')));
      await tap(tester, find.text('3 · Serial0/0/0').last);
      expect(
        tester.widget<SelectableText>(output).data,
        contains('is up, line protocol is down'),
      );
      await tap(
        tester,
        find.byKey(const ValueKey('interface-state-lineProtocolDown')),
      );
      await tap(tester, find.byKey(const Key('interface-state-check')));
      expect(find.text('صحيح'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
