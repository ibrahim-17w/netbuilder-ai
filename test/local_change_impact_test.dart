import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/screens/local_change_impact_views.dart';
import 'package:net_builder/screens/topology_outline_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/topology_draft_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/local_change_impact.dart';
import 'package:net_builder/services/modeled_check_details.dart';
import 'package:net_builder/services/offline_project_checks.dart';
import 'package:net_builder/services/project_checks.dart';
import 'package:net_builder/services/outage_impact.dart';

final plan = NetworkIntent(
  projectName: 'Local test',
  nodes: const [
    NetNode(name: 'A', type: 'pc'),
    NetNode(name: 'B', type: 'pc'),
    NetNode(name: 'Core', type: 'switch'),
    NetNode(name: 'Access', type: 'switch'),
  ],
  links: const [
    NetLink(a: 'A', aIf: 'Fa0', b: 'Access', bIf: 'Fa0/1', cable: 'copper'),
    NetLink(
      a: 'Access',
      aIf: 'Fa0/2',
      b: 'Core',
      bIf: 'Fa0/2',
      cable: 'copper',
    ),
    NetLink(
      a: 'Access',
      aIf: 'Fa0/3',
      b: 'Core',
      bIf: 'Fa0/3',
      cable: 'copper',
    ),
    NetLink(a: 'Core', aIf: 'Fa0/4', b: 'B', bIf: 'Fa0', cable: 'copper'),
  ],
  addressing: const [
    InterfaceAddr(node: 'A', iface: 'Fa0', ipCidr: '192.168.1.2/26'),
    InterfaceAddr(node: 'B', iface: 'Fa0', ipCidr: '192.168.1.3/26'),
  ],
);
void main() {
  test(
    'split parent across distinct overlaps, do not label shared subnet overlap',
    () {
      final mixed = plan.copyWith(
        addressing: [
          ...plan.addressing,
          const InterfaceAddr(
            node: 'Core',
            iface: 'Vlan1',
            ipCidr: '192.168.1.1/27',
          ),
        ],
      );
      final result = CidrOccupation.inspect(mixed, '192.168.1.0/24')!;
      expect(result.spans.map((r) => r.use), [
        CidrUse.overlapping,
        CidrUse.occupied,
        CidrUse.unlisted,
      ]);
      expect(result.owners['192.168.1.0/26'], hasLength(2));
      expect(CidrOccupation.inspect(mixed, 'bad'), isNull);
    },
  );
  test('tracks changed client, explicit router and stale saved test', () {
    final changed = plan.copyWith(
      addressing: [
        plan.addressing.first,
        const InterfaceAddr(node: 'B', iface: 'Fa0', ipCidr: '192.168.1.4/26'),
      ],
      routingInstances: [
        const RoutingInstanceConfig(device: 'Core', protocol: 'ospf'),
      ],
    );
    final checks = [
      ProjectCheck(
        id: 'p',
        source: 'A',
        destination: 'B',
        testedRevision: plan.revision,
        status: 'pass',
      ),
    ];
    final r = LocalEditImpact.compare(plan, changed, checks: checks);
    expect(r.changedClients, contains('B'));
    expect(r.changedRoutes, ['Core']);
    expect(r.checksToRepeat, hasLength(1));
    expect(
      LocalEditImpact.compare(plan, plan, checks: checks).needsReview,
      isFalse,
    );
  });
  test(
    'contrasts expected reachability and required isolation without writes',
    () {
      final savedChecks = [
        const ProjectCheck(id: 'reach', source: 'A', destination: 'B'),
        const ProjectCheck(
          id: 'block',
          source: 'A',
          destination: 'B',
          allow: false,
        ),
      ];
      final draft = plan.copyWith(
        links: plan.links.where((link) => link.b != 'B').toList(),
      );
      final beforeState = plan.buildRevision;
      final draftState = draft.buildRevision;
      final checkState = savedChecks.map((row) => row.toJson()).toList();
      final result = LocalEditImpact.compare(plan, draft, checks: savedChecks);
      final reachable = result.modeledChecks.first;
      final blocked = result.modeledChecks.last;
      expect(reachable.change, LocalCheckChange.changed);
      expect(reachable.saved, ModeledCheckOutcome.matches);
      expect(reachable.draft, ModeledCheckOutcome.differs);
      expect(blocked.change, LocalCheckChange.changed);
      expect(blocked.saved, ModeledCheckOutcome.differs);
      expect(blocked.draft, ModeledCheckOutcome.matches);
      expect(plan.buildRevision, beforeState);
      expect(draft.buildRevision, draftState);
      expect(savedChecks.map((row) => row.toJson()).toList(), checkState);
    },
  );

  test(
    'keeps unchanged distinct from an endpoint the draft no longer defines',
    () {
      const row = ProjectCheck(id: 'reach', source: 'A', destination: 'B');
      final sameFlow = plan.copyWith(
        addressing: [
          plan.addressing.first,
          const InterfaceAddr(
            node: 'B',
            iface: 'Fa0',
            ipCidr: '192.168.1.4/26',
          ),
        ],
      );
      final unchanged = LocalEditImpact.compare(
        plan,
        sameFlow,
        checks: [row],
      ).modeledChecks.single;
      expect(unchanged.change, LocalCheckChange.unchanged);
      expect(unchanged.draft, ModeledCheckOutcome.matches);
      final removed = plan.copyWith(
        nodes: plan.nodes.where((node) => node.name != 'B').toList(),
        links: plan.links.where((link) => link.b != 'B').toList(),
        addressing: [plan.addressing.first],
      );
      final unknown = LocalEditImpact.compare(
        plan,
        removed,
        checks: [row],
      ).modeledChecks.single;
      expect(unknown.saved, ModeledCheckOutcome.matches);
      expect(unknown.draft, ModeledCheckOutcome.notEvaluated);
      expect(unknown.change, LocalCheckChange.unknown);
      expect(
        LocalEditImpact.compare(plan, plan, checks: [row]).modeledChecks,
        isEmpty,
      );
    },
  );

  test(
    'uses only safe existing named administrative and route expectations',
    () {
      final saved = NetworkIntent(
        projectName: 'Named observations',
        nodes: const [NetNode(name: 'R1', type: 'router')],
        addressing: const [
          InterfaceAddr(node: 'R1', iface: 'G0/0', ipCidr: '192.0.2.1/24'),
        ],
        interfaces: const [
          InterfaceConfig(device: 'R1', iface: 'G0/0', shutdown: false),
        ],
      );
      final draft = saved.copyWith(
        addressing: const [
          InterfaceAddr(node: 'R1', iface: 'G0/1', ipCidr: '192.0.2.1/24'),
        ],
        interfaces: const [
          InterfaceConfig(device: 'R1', iface: 'G0/0', shutdown: true),
        ],
      );
      const checks = [
        ProjectCheck(
          id: 'admin',
          source: 'R1',
          destination: 'G0/0',
          kind: modeledAdminCheck,
          name: 'Keep front port enabled',
        ),
        ProjectCheck(
          id: 'route',
          source: 'R1',
          destination: '192.0.2.50',
          kind: modeledRouteCheck,
          expectedPort: 'G0/0',
          name: 'Front egress',
        ),
        ProjectCheck(
          id: 'http',
          source: 'R1',
          destination: '192.0.2.50',
          kind: 'http',
          name: 'No live service check',
        ),
      ];
      final preview = LocalEditImpact.compare(
        saved,
        draft,
        checks: checks,
      ).modeledChecks;
      expect(preview.take(2).map((row) => row.change), [
        LocalCheckChange.changed,
        LocalCheckChange.changed,
      ]);
      expect(
        preview.take(2).map((row) => row.saved),
        everyElement(ModeledCheckOutcome.matches),
      );
      expect(
        preview.take(2).map((row) => row.draft),
        everyElement(ModeledCheckOutcome.differs),
      );
      expect(preview.last.change, LocalCheckChange.unknown);
      expect(preview.last.note, contains('no offline preview'));
    },
  );

  test('limits check count and declines model work for a large topology', () {
    final savedChecks = [
      for (var i = 0; i < LocalEditImpact.maxModeledChecks + 2; i++)
        ProjectCheck(id: 'reach-$i', source: 'A', destination: 'B'),
    ];
    final draft = plan.copyWith(links: plan.links.take(3).toList());
    final bounded = LocalEditImpact.compare(plan, draft, checks: savedChecks);
    expect(
      bounded.modeledChecks.where((r) => r.change == LocalCheckChange.changed),
      hasLength(LocalEditImpact.maxModeledChecks),
    );
    expect(bounded.modeledChecks.last.note, contains('comparison limit'));
    final big = draft.copyWith(
      nodes: [
        ...draft.nodes,
        for (var i = 0; i < 81; i++) NetNode(name: 'Spare$i', type: 'pc'),
      ],
    );
    final large = LocalEditImpact.compare(plan, big, checks: savedChecks);
    expect(
      large.modeledChecks.map((r) => r.change),
      everyElement(LocalCheckChange.unknown),
    );
    expect(large.modeledChecks.first.note, contains('too large'));
    expect(large.reconsiderClients, isNotEmpty);
  });

  testWidgets('existing save-impact dialog labels outcomes as offline only', (
    t,
  ) async {
    final draft = plan.copyWith(links: plan.links.take(3).toList());
    final result = LocalEditImpact.compare(
      plan,
      draft,
      checks: [const ProjectCheck(id: 'reach', source: 'A', destination: 'B')],
    );
    bool? proceeded;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                proceeded = await showLocalChangeImpact(context, result),
            child: const Text('Review'),
          ),
        ),
      ),
    );
    await t.tap(find.text('Review'));
    await t.pumpAndSettle();
    expect(find.text('Saved project check expectations'), findsOneWidget);
    expect(find.text('Changed (1)'), findsOneWidget);
    expect(
      find.textContaining(
        'Saved: Matches expectation · Draft: Differs from expectation',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'no packets were sent and no live service was verified',
      ),
      findsOneWidget,
    );
    expect(proceeded, isNull);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(proceeded, isFalse);
  });
  test('compares primary then both uplinks on copies only', () {
    final choices = OutageImpact(
      plan,
    ).cases.where((c) => c.linkIndex != null).toList();
    final result = testBackupIntent(
      plan,
      primary: choices.first,
      backup: choices.last,
      from: 'A',
      to: 'B',
    );
    expect(result, isNotNull);
    expect(result!.baseline, true);
    expect(result.withoutEither, false);
    expect(plan.links, hasLength(4));
  });
  testWidgets('outline browser responds to keyboard without canvas', (t) async {
    await t.pumpWidget(MaterialApp(home: TopologyOutlineScreen(plan: plan)));
    await t.tap(find.byTooltip('Browse matching devices with keyboard'));
    await t.pumpAndSettle();
    expect(find.text('A (1 of 4)'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    expect(find.text('B (2 of 4)'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.end);
    await t.pumpAndSettle();
    expect(find.text('Access (4 of 4)'), findsOneWidget);
  });
  testWidgets('allocation labels remain legible without the color bar', (
    t,
  ) async {
    await t.pumpWidget(MaterialApp(home: CidrMapScreen(plan: plan)));
    await t.enterText(find.byType(TextField), '192.168.1.0/24');
    await t.pumpAndSettle();
    await t.tap(find.text('Show allocation map'));
    await t.pumpAndSettle();
    expect(find.text('Unlisted'), findsOneWidget);
    expect(find.text('One recorded subnet'), findsOneWidget);
  });
  testWidgets('pre-save impact makes no change before the user confirms', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(1000, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const scope = 'project:impact-confirmation';
    final draft = plan.copyWith(
      addressing: [
        plan.addressing.first,
        const InterfaceAddr(node: 'B', iface: 'Fa0', ipCidr: '192.168.1.4/26'),
      ],
    );
    await TopologyDraftStore().write(scope, plan.buildRevision, draft);
    var saves = 0;
    await t.pumpWidget(
      MaterialApp(
        home: TopologyPreviewScreen(
          intent: plan,
          projectStorageId: scope,
          projectDraftBase: plan.buildRevision,
          onIntentSaved: (_) async {
            saves++;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> hit(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await hit(find.text('Recover local draft'));
    await hit(find.text('Recover draft'));
    await hit(find.byIcon(Icons.save_outlined));
    expect(find.text('Review edit impact'), findsOneWidget);
    expect(saves, 0);
    await hit(find.text('Keep editing').last);
    expect(saves, 0);
    await hit(find.byIcon(Icons.save_outlined));
    await hit(find.text('Continue to save'));
    expect(saves, 1);
  });
}
