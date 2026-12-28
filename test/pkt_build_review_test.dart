import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/build_workspace_screen.dart';
import 'package:net_builder/services/pkt_build_job_service.dart';
import 'package:net_builder/services/request_understanding/build_readiness.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/widgets/pkt_build_review.dart';

const plan = NetworkIntent(
  projectName: 'Training lab',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: [
    NetLink(
      a: 'R1',
      aIf: 'Gi0/0',
      b: 'SW1',
      bIf: 'Gi0/1',
      cable: 'straight',
      exactPorts: true,
    ),
    NetLink(
      a: 'SW1',
      aIf: 'Fa0/2',
      b: 'PC1',
      bIf: 'Fa0',
      cable: 'straight',
      exactPorts: true,
    ),
  ],
  vlans: [20],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '10.0.20.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'Fa0', ipCidr: '10.0.20.20/24'),
  ],
  notes: ['layout: tree', 'SECRET_MUST_NOT_RENDER'],
);

void main() {
  const approve = ValueKey('approve-pkt-build');
  setUp(() => SettingsService.mobileOverrideForTests = true);
  tearDown(() => SettingsService.mobileOverrideForTests = null);

  void phone(WidgetTester tester) {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
  }

  for (final (width, height, scale) in [
    (320.0, 640.0, 1.0),
    (390.0, 844.0, 1.6),
  ]) {
    testWidgets(
      'phone workspace opens review and Cancel starts no job ($width @ $scale)',
      (tester) async {
        phone(tester);
        tester.view.physicalSize = Size(width, height);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final before = PktBuildJobService.instance.currentJobId;
        final record = BuildRecord(
          projectName: plan.projectName,
          instruction: '1 router, 1 switch, 1 PC',
          intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
          target: 'packet-tracer',
          status: 'planned',
          success: false,
          createdAt: DateTime.utc(2026, 10, 1),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildWorkspaceScreen(
                record: record,
                intent: plan,
                configText: '',
                monitorSidecar: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byTooltip('Engineering review').hitTestable(),
          findsOneWidget,
        );
        expect(find.text('Plan').hitTestable(), findsOneWidget);
        expect(find.text('Build').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Build'));
        await tester.pumpAndSettle();
        final buildButton = find.text('Build and save .pkt');
        await tester.ensureVisible(buildButton);
        await tester.tap(buildButton);
        await tester.pumpAndSettle();
        expect(find.text('Review .pkt build'), findsOneWidget);
        expect(find.textContaining('R1 — router · 2911'), findsOneWidget);
        expect(find.textContaining('R1: Gi0/0 ↔ SW1: Gi0/1'), findsOneWidget);
        expect(find.textContaining('SECRET_MUST_NOT_RENDER'), findsNothing);
        expect(find.byKey(approve), findsOneWidget);
        expect(PktBuildJobService.instance.currentJobId, before);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Review .pkt build'), findsNothing);
        expect(find.text('Build and save .pkt'), findsOneWidget);
        expect(PktBuildJobService.instance.currentJobId, before);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Arabic review is RTL and only its explicit button returns approval',
    (tester) async {
      phone(tester);
      bool? consent;
      final readiness = BuildReadiness.evaluate(
        plan: plan,
        target: 'packet-tracer',
      );
      expect(readiness.canBuild, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () async {
                    consent = await PktBuildReview.show(
                      context,
                      plan: plan,
                      readiness: readiness,
                      arabic: true,
                    );
                  },
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final title = find.text('مراجعة إنشاء ملف .pkt');
      expect(title, findsOneWidget);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      expect(consent, isNull);
      await tester.tap(find.byKey(approve));
      await tester.pumpAndSettle();
      expect(consent, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('missing template names the issue and offers no build action', (
    tester,
  ) async {
    phone(tester);
    final invalid = plan.copyWith(
      nodes: [
        const NetNode(
          name: 'R1',
          type: 'router',
          model: 'No-Such-Exact-Model',
          exactModel: true,
        ),
        ...plan.nodes.skip(1),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PktBuildReview(
          plan: invalid,
          readiness: BuildReadiness.evaluate(
            plan: invalid,
            target: 'packet-tracer',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Fix before building'), findsOneWidget);
    expect(find.textContaining('No-Such-Exact-Model'), findsWidgets);
    expect(find.byKey(approve), findsNothing);
  });
}
