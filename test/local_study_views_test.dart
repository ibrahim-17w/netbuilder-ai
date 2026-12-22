import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/project_checks_screen.dart';
import 'package:net_builder/services/local_study_views.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:provider/provider.dart';

class _Prefs extends MemoryService {
  @override
  bool get ready => true;
  @override
  Future<String?> readPref(String k) async => null;
}

final plan = NetworkIntent.fromJson({
  'projectName': 'Study lab',
  'nodes': [
    {'name': 'R1', 'type': 'router', 'siteId': 'East'},
    {'name': 'R2', 'type': 'router', 'siteId': 'West'},
    {'name': 'PC1', 'type': 'pc', 'siteId': 'East'},
    {'name': 'Unknown owner', 'type': 'pc'},
  ],
  'links': [
    {'a': 'R1', 'aIf': 'Gi0/0', 'b': 'PC1', 'bIf': 'Fa0'},
    {'a': 'R1', 'aIf': 'Gi0/1', 'b': 'R2', 'bIf': 'Gi0/1'},
  ],
  'addressing': [
    {
      'node': 'R1',
      'iface': 'Gi0/0',
      'ipCidr': '192.0.2.1/24',
      'ip6Cidr': '2001:db8::1/64',
    },
  ],
  'routingInstances': [
    {
      'device': 'R1',
      'protocol': 'ospf',
      'staticRoutes': [
        {'prefix': '198.51.100.0', 'prefixLength': 24, 'nextHop': '192.0.2.2'},
      ],
    },
  ],
});

void main() {
  test('routes are scoped and branches use explicit ownership only', () {
    final rows = LocalStudyViews.routes(plan, 'R1');
    expect(rows.map((r) => r.prefix), [
      '192.0.2.0/24',
      '2001:db8::1/64',
      '198.51.100.0/24',
    ]);
    expect(rows.map((r) => r.kind), ['connected-v4', 'interface-v6', 'static']);
    expect(LocalStudyViews.routes(plan, 'R2'), isEmpty);
    expect(LocalStudyViews.branch(plan, 'East').names, {'R1', 'PC1'});
    expect(LocalStudyViews.branch(plan, 'East').boundary, 1);
  });
  for (final ar in [false, true]) {
    testWidgets(
      'compact routing, branch focus and glossary via Project Checks $ar',
      (t) async {
        t.view
          ..physicalSize = const Size(360, 800)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final mem = _Prefs();
        await t.pumpWidget(
          ChangeNotifierProvider<MemoryService>.value(
            value: mem,
            child: MaterialApp(
              locale: Locale(ar ? 'ar' : 'en'),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(
                  ctx,
                ).copyWith(textScaler: const TextScaler.linear(1.8)),
                child: child!,
              ),
              home: ProjectChecksScreen(
                record: BuildRecord(
                  projectName: 'Study lab',
                  instruction: '',
                  intentJson: jsonEncode(plan.toPlannerJson()),
                  target: 'packet-tracer',
                  createdAt: DateTime.now(),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final enter = find.byTooltip(ar ? 'عروض الدراسة' : 'Study views');

        await t.tap(enter);
        await t.pumpAndSettle();
        await t.tap(find.byType(DropdownButtonFormField<String>));
        await t.pumpAndSettle();
        await t.tap(find.text('R1').last);
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text('192.0.2.0/24'),
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        final ipv4 = t.widget<Text>(find.text('192.0.2.0/24'));
        expect(ipv4.textDirection, TextDirection.ltr);
        await t.drag(find.byType(Scrollable).first, const Offset(0, 650));
        await t.pumpAndSettle();
        await t.tap(find.text(ar ? 'عرض الفرع' : 'Branch focus'));
        await t.pumpAndSettle();
        await t.tap(find.byType(DropdownButtonFormField<String>));
        await t.pumpAndSettle();
        await t.tap(find.text('East').last);
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.byType(TopologyCanvas),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        final topo = t.widget<TopologyCanvas>(find.byType(TopologyCanvas));
        expect(topo.allowNodeDrag, isFalse);
        expect(topo.intent.nodes.map((n) => n.name), ['R1', 'PC1']);
        expect(plan.nodes, hasLength(4));
        await t.drag(find.byType(Scrollable).first, const Offset(0, 650));
        await t.pumpAndSettle();
        await t.tap(find.text(ar ? 'قاموس المصطلحات' : 'Glossary'));
        await t.pumpAndSettle();
        await t.enterText(
          find.byType(TextField),
          ar ? 'المسافة' : 'Administrative',
        );
        await t.pumpAndSettle();
        expect(
          find.text(ar ? 'المسافة الإدارية' : 'Administrative distance'),
          findsOneWidget,
        );
        expect(
          find.text(ar ? 'Administrative distance' : 'المسافة الإدارية'),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
