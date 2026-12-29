import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/screens/topology_outline_screen.dart';
import 'package:net_builder/screens/vlan_tagging_lesson_screen.dart';
import 'package:net_builder/services/autopilot_service.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/plan_version_service.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _EmptyLessonPreferences extends MemoryService {
  @override
  Future<String?> readPref(String key) async => null;
}

const original = NetworkIntent(
  projectName: 'Compact offline acceptance',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'OldSwitch', type: 'switch', model: '2960-24TT'),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'g0/0',
      b: 'OldSwitch',
      bIf: 'f0/1',
      cable: 'copper',
      exactPorts: true,
    ),
  ],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.0.2.1/24'),
  ],
);

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  for (final arabic in [false, true]) {
    final language = arabic ? 'RTL Arabic' : 'LTR English';
    testWidgets('360px $language: edit, reopen on disk, and learn offline', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('nb-compact-offline-'),
      ))!;
      final path = '${dir.path}/acceptance.db';
      var openedDb = (await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(path);
        await MemoryService.createSchema(db);
        return db;
      }))!;
      var memory = MemoryService(injected: openedDb);
      final lessonPreferences = _EmptyLessonPreferences();
      addTearDown(lessonPreferences.dispose);
      addTearDown(() async {
        await openedDb.close();
        await dir.delete(recursive: true);
      });
      final outbound = <Uri>[];
      final client = MockClient((request) async {
        outbound.add(request.url);
        return http.Response('Offline acceptance: unexpected HTTP', 503);
      });
      addTearDown(client.close);
      BuildRecord? row;
      NetworkIntent current = original;

      Future<void> tap(Finder finder) async {
        expect(finder, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // Only these two launch buttons belong to the harness. The editor,
      // SQLite plan version service, lab list, and lesson are production.
      Future<void> showHost() async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<MemoryService>.value(value: memory),
              Provider<AutopilotService>.value(
                value: AutopilotService(c: client),
              ),
            ],
            child: MaterialApp(
              locale: Locale(arabic ? 'ar' : 'en'),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Column(
                    children: [
                      TextButton(
                        key: const Key('acceptance-open-plan'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TopologyPreviewScreen(
                              intent: current,
                              projectStorageId:
                                  row?.projectKey ?? 'compact-acceptance',
                              onIntentSaved: (intent) async {
                                try {
                                  final written =
                                      await PlanVersionService.saveEditedPlan(
                                        memory: memory,
                                        intent: intent,
                                        previous: row,
                                      );
                                  row = written;
                                } catch (e, st) {
                                  Error.throwWithStackTrace(e, st);
                                }
                              },
                            ),
                          ),
                        ),
                        child: Text(arabic ? 'افتح الخطة' : 'Open plan'),
                      ),
                      TextButton(
                        key: const Key('acceptance-open-practice'),
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                ChangeNotifierProvider<MemoryService>.value(
                                  value: lessonPreferences,
                                  child: Scaffold(
                                    body: LabsScreen(onUseBrief: (_, _) {}),
                                  ),
                                ),
                          ),
                        ),
                        child: Text(arabic ? 'التمارين' : 'Practice'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await http.runWithClient(() async {
        await showHost();
        await tap(find.byKey(const Key('acceptance-open-plan')));
        final canvas = find.byType(TopologyCanvas);
        final direction = arabic ? TextDirection.rtl : TextDirection.ltr;
        expect(Directionality.of(tester.element(canvas)), direction);
        await tap(find.byTooltip('More actions'));
        await tap(find.text('Add & Wire'));
        await tap(find.text('R1').last);
        await tester.enterText(
          field('Search models, names or cables'),
          '2960-24TT',
        );
        await tester.pumpAndSettle();
        await tap(find.text('2960-24TT').last);
        await tap(find.text('Use device'));
        expect(find.text('Review Add & Wire'), findsOneWidget);
        await tap(find.text('Add device and wire'));

        await tap(find.byTooltip('More actions'));
        await tap(find.text('Topology outline'));
        await tap(find.byKey(const ValueKey('outline-R1')));
        final exact = find.text(
          arabic ? 'افتح تفاصيل R1' : 'Open R1 inspector',
        );
        final outlineScroll = find.descendant(
          of: find.byType(TopologyOutlineScreen),
          matching: find.byType(Scrollable),
        );
        await tester.drag(outlineScroll.last, const Offset(0, -193));
        await tester.pumpAndSettle();
        await tap(exact);
        await tap(find.text('Edit device'));

        final ports = find.byWidgetPredicate(
          (w) => w is DropdownButtonFormField<String>,
        );
        await tap(ports);
        final exactPort = find
            .textContaining(
              RegExp(r'^(?:GigabitEthernet|gi|g)0/1$', caseSensitive: false),
            )
            .last;
        final portText = tester.widget<Text>(exactPort).data!;
        expect(ptPortName(portText), isNot(ptPortName('g0/0')));
        await tap(exactPort);
        await tester.enterText(
          field('IPv4 address / CIDR'),
          '198.51.100.19/27',
        );
        await tap(find.text('Save device'));

        final compactSave = find.byKey(const ValueKey('topology-compact-save'));
        final save = compactSave.evaluate().isNotEmpty
            ? compactSave
            : find.text(arabic ? 'حفظ' : 'Save');
        expect(save, findsOneWidget);
        await tap(save);
        // Drive real SQLite I/O without blocking the widget's draft scheduler.
        for (var tick = 0; tick < 100 && row == null; tick++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        expect(
          row,
          isNotNull,
          reason: 'Save must reach the SQLite version store.',
        );
        await tester.pumpAndSettle();
        expect(row, isNotNull);
        final savedId = row!.id;
        expect(row!.status, 'planned');
        expect(row!.success, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final reread = (await tester.runAsync(() async {
          await openedDb.close();
          openedDb = await databaseFactoryFfi.openDatabase(path);
          memory = MemoryService(injected: openedDb);
          return memory.latestBuildNamed(original.projectName);
        }))!;
        expect(reread.id, savedId);
        current = NetworkIntent.fromJson(
          jsonDecode(reread.intentJson) as Map<String, dynamic>,
        );
        expect(
          current.nodes.map((node) => node.name),
          containsAll(['R1', 'OldSwitch']),
        );
        expect(current.nodes, hasLength(3));
        expect(current.links, hasLength(2));
        expect(current.links.every((link) => link.exactPorts), isTrue);
        expect(
          current.links.where(
            (link) => link.a == 'OldSwitch' || link.b == 'OldSwitch',
          ),
          hasLength(1),
        );
        final addressByPort = {
          for (final address in current.addressing.where((a) => a.node == 'R1'))
            ptPortName(address.iface): address.ipCidr,
        };
        expect(addressByPort[ptPortName('g0/0')], '192.0.2.1/24');
        expect(addressByPort[ptPortName(portText)], '198.51.100.19/27');

        await showHost();
        await tap(find.byKey(const Key('acceptance-open-plan')));
        expect(find.byType(TopologyCanvas), findsOneWidget);
        await tap(find.byType(BackButton));
        await tap(find.byKey(const Key('acceptance-open-practice')));
        if (arabic) await tap(find.text('العربية'));
        await tap(
          find
              .text(
                arabic
                    ? 'مختبرات الأعطال التفاعلية'
                    : 'Interactive break-fix labs',
              )
              .first,
        );
        await tap(
          find
              .text(arabic ? 'تتبّع وسم الشبكة الافتراضية' : 'VLAN tagging lab')
              .first,
        );
        final lesson = find.byType(VlanTaggingLessonScreen);
        expect(lesson, findsOneWidget);
        expect(
          Directionality.of(
            tester.element(find.byKey(const Key('vlan-source'))),
          ),
          direction,
        );
        await tap(
          find
              .descendant(of: lesson, matching: find.byType(FilledButton))
              .first,
        );
        final outcome = find.textContaining(
          arabic ? 'لم يُرسل' : 'Not sent: VLAN is not allowed',
        );
        await tester.scrollUntilVisible(
          outcome,
          165,
          scrollable: find
              .descendant(of: lesson, matching: find.byType(Scrollable))
              .first,
        );
        expect(outcome.hitTestable(), findsOneWidget);
        expect(
          outbound,
          isEmpty,
          reason:
              'Both the engine provider and default HTTP client are instrumented.',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }, () => client);
    });
  }
}
