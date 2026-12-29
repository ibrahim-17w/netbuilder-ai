import 'dart:convert';
import 'dart:io';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/named_project_check_dialog.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/modeled_check_details.dart';
import 'package:net_builder/services/modeled_route_decision.dart';
import 'package:net_builder/services/offline_project_checks.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/project_package.dart';

final _plan = NetworkIntent.fromJson({
  'nodes': [
    {'name': 'R1', 'type': 'router'},
  ],
  'addressing': [
    {'node': 'R1', 'iface': 'G0/0', 'ipCidr': '192.0.2.1/24'},
    {'node': 'R1', 'iface': 'G0/1', 'ipCidr': '198.51.100.1/24'},
  ],
  'interfaces': [
    {'device': 'R1', 'iface': 'G0/0', 'shutdown': false},
  ],
});

NetworkIntent _withRoutes([int? tieDistance]) => _plan.copyWith(
  routingInstances: [
    RoutingInstanceConfig(
      device: 'R1',
      staticRoutes: [
        const StaticRouteConfig(
          prefix: '0.0.0.0',
          prefixLength: 0,
          nextHop: '192.0.2.2',
          administrativeDistance: 1,
        ),
        const StaticRouteConfig(
          prefix: '203.0.113.0',
          nextHop: '198.51.100.2',
          administrativeDistance: 5,
        ),
        StaticRouteConfig(
          prefix: '203.0.113.0',
          nextHop: '192.0.2.2',
          administrativeDistance: tieDistance,
        ),
      ],
    ),
  ],
);

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  testWidgets('Project Checks creates and runs a named interface check', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('nb-r11-checks-');
    final db = (await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
      await MemoryService.createSchema(db);
      return db;
    }))!;
    final memory = MemoryService(injected: db);
    addTearDown(() => db.close());
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: memory,
        child: MaterialApp(
          home: ProjectChecksScreen(
            record: BuildRecord(
              projectName: 'R11 named checks',
              instruction: '',
              intentJson: jsonEncode(_plan.toPlannerJson()),
              target: 'packet-tracer',
              createdAt: DateTime.now(),
            ),
          ),
        ),
      ),
    );
    Future<void> settleIo() async {
      final deadline = Stopwatch()..start();
      final loading = find.byType(LinearProgressIndicator);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      // Keep giving real SQLite IO time while pumping frames. An indeterminate
      // progress bar otherwise never settles in Flutter's fake clock.
      do {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      } while (loading.evaluate().isNotEmpty &&
          deadline.elapsed < const Duration(seconds: 10));
      expect(loading, findsNothing, reason: 'Project Checks IO did not finish');
      await tester.pumpAndSettle();
    }

    await settleIo();
    await tester.tap(find.text('Add named offline check'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'First uplink admin');
    await tester.pumpAndSettle();
    final fields = find.byType(DropdownButtonFormField<String>);
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('R1').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(fields.at(2));
    await tester.tap(fields.at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gigabitethernet0/0').last);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save named check'));
    });
    await settleIo();
    // The screen is a lazy list. In the default test window the saved check's
    // card is below the fold until it is scrolled to, as a person would.
    final scrollable = find
        .descendant(
          of: find.byType(ProjectChecksScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('First uplink admin'),
      200,
      scrollable: scrollable,
    );
    expect(find.text('First uplink admin'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Run offline checks'),
      -200,
      scrollable: scrollable,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Run offline checks'));
    });
    await settleIo();
    await tester.scrollUntilVisible(
      find.text('Modeled: matches expectation'),
      200,
      scrollable: scrollable,
    );
    expect(find.text('Modeled: matches expectation'), findsOneWidget);
    final liveRun = find.widgetWithText(OutlinedButton, 'Run in Packet Tracer');
    await tester.scrollUntilVisible(liveRun, -200, scrollable: scrollable);
    expect(tester.widget<OutlinedButton>(liveRun).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('portable named checks preserve intent, not verification', () {
    final plan = _withRoutes(9);
    final row = ProjectChecks.createNamed(
      plan,
      name: 'Portable route check',
      kind: modeledRouteCheck,
      device: 'R1',
      subject: '203.0.113.5',
      expectedPort: 'G0/1',
    );
    final imported = ProjectPackage.inspect(
      ProjectPackage.encode(plan, checks: [row]),
    ).checks.single;
    expect(imported.name, row.name);
    expect(imported.kind, row.kind);
    expect(imported.expectedPort, row.expectedPort);
    expect(imported.testedRevision, isEmpty);
    expect(imported.status, 'unverified');
    expect(imported.id, isNot(row.id));
  });

  testWidgets('IPv4 route can be explained before saving via check creation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NamedProjectCheckDialog(plan: _withRoutes(9))),
      ),
    );
    await tester.tap(find.text('Interface administrative setting'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IPv4 route egress').last);
    await tester.pumpAndSettle();
    final device = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Routing device',
    );
    await tester.tap(device);
    await tester.pumpAndSettle();
    await tester.tap(find.text('R1').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '203.0.113.5');
    await tester.pumpAndSettle();
    final explain = find.text('Explain route selection');
    await tester.ensureVisible(explain);
    await tester.tap(explain);
    await tester.pumpAndSettle();
    expect(find.textContaining('Longest matching prefix /24'), findsOneWidget);
  });

  test(
    'longest prefix, then explicit distance; never invent missing distance or ECMP',
    () {
      final win = ModeledRouteDecision.explain(
        _withRoutes(9),
        'R1',
        '203.0.113.42',
      );
      expect(win.egress, 'gigabitethernet0/1');
      expect(win.explanation, contains('administrative distance 5'));
      expect(win.explanation, contains('0.0.0.0/0'));
      expect(
        ModeledRouteDecision.explain(
          _withRoutes(),
          'R1',
          '203.0.113.42',
        ).egress,
        isNull,
      );
      expect(
        ModeledRouteDecision.explain(
          _withRoutes(5),
          'R1',
          '203.0.113.42',
        ).egress,
        isNull,
      );
      expect(
        ModeledRouteDecision.explain(
          _withRoutes(9),
          'R1',
          'example.test',
        ).egress,
        isNull,
      );
    },
  );

  test('admin check distinguishes enabled, mismatch, and no evidence', () {
    ProjectCheck row(String port, {bool allow = true}) =>
        ProjectChecks.createNamed(
          _plan,
          name: 'Admin state',
          kind: modeledAdminCheck,
          device: 'R1',
          subject: port,
          allow: allow,
        );
    expect(
      OfflineProjectChecks.evaluate(row('g0/0'), _plan),
      ModeledCheckOutcome.matches,
    );
    expect(
      OfflineProjectChecks.evaluate(row('g0/0', allow: false), _plan),
      ModeledCheckOutcome.differs,
    );
    expect(
      OfflineProjectChecks.evaluate(row('g0/1'), _plan),
      ModeledCheckOutcome.notEvaluated,
    );
  });

  test('named route check round trips and cannot receive native evidence', () {
    final plan = _withRoutes(9);
    final row = ProjectChecks.createNamed(
      plan,
      name: 'Specific egress',
      kind: modeledRouteCheck,
      device: 'R1',
      subject: '203.0.113.5',
      expectedPort: 'G0/1',
    );
    final restored = ProjectCheck.fromJson(row.toJson());
    expect(restored.label, 'Specific egress');
    expect(
      OfflineProjectChecks.evaluate(restored, plan),
      ModeledCheckOutcome.matches,
    );
    expect(ProjectChecks.request(plan, [restored])['customChecks'], isEmpty);
    expect(
      identical(
        ProjectChecks.applyReport(restored, plan, {
          'tests': [
            {'checkId': restored.id, 'status': 'passed', 'evidence': 'Bogus'},
          ],
        }),
        restored,
      ),
      isTrue,
    );
  });
}
