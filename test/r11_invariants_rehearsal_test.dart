import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/design_invariant_review.dart';
import 'package:net_builder/services/local_rehearsal.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _plan = NetworkIntent(
  projectName: 'Two offices',
  nodes: [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'R2', type: 'router'),
  ],
  links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'R2', bIf: 'Gi0/1')],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '192.0.2.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
  ],
);

Future<void> open(WidgetTester t, void Function(NetworkIntent) saved) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      home: TopologyPreviewScreen(
        intent: _plan,
        projectStorageId: 'project:r11-test',
        startInEditMode: true,
        onIntentSaved: (p) async => saved(p),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String item) async {
  await t.tap(find.byTooltip('More actions'));
  await t.pumpAndSettle();
  await t.ensureVisible(find.text(item));
  await t.tap(find.text(item));
  await t.pumpAndSettle();
}

Future<void> removeRouter(WidgetTester t) async {
  t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).onNodeSecondaryTap!(
    'R1',
    const Offset(500, 350),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('Remove device'));
  await t.pumpAndSettle();
  await t.tap(find.text('Remove'));
  await t.pumpAndSettle();
}

Future<void> namedCheckpoint(WidgetTester t, String name) async {
  await t.tap(find.text('Add checkpoint'));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField), name);
  await t.tap(find.text('Save checkpoint'));
  await t.pumpAndSettle();
}

void main() {
  test(
    'family-specific address loss, reversed cable is same, flags are independent',
    () {
      final draft = _plan.copyWith(
        links: const [NetLink(a: 'R2', aIf: 'Gi0/1', b: 'R1', bIf: 'Gi0/0')],
        addressing: const [
          InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.0.2.1/24'),
        ],
      );
      final result = DesignInvariantReview.losses(
        _plan,
        draft,
        DesignInvariant.values.toSet(),
      );
      expect(result.single.kind, DesignInvariant.addresses);
      expect(result.single.detail, contains('2001:db8::1/64'));
      expect(
        DesignInvariantReview.losses(_plan, draft, {DesignInvariant.cables}),
        isEmpty,
      );
    },
  );

  test(
    'mutable rehearsal changes cannot alias source or earlier checkpoint',
    () {
      final original = [1];
      final scratch = LocalRehearsal(original, copy: List<int>.of);
      final a = scratch.addCheckpoint('first');
      scratch.edit((x) => x..add(2));
      scratch.addCheckpoint('second');
      scratch.working.add(99);
      expect(scratch.working, [1, 2]);
      scratch.restore(a);
      expect(scratch.working, [1]);
      expect(scratch.checkpoints.map((c) => c.name), ['first', 'second']);
      expect(original, [1]);
      scratch.discard();
      expect(() => scratch.working, throwsStateError);
    },
  );

  testWidgets(
    'actual save waits for opted-in changes; cancel never invokes save',
    (t) async {
      final saved = <NetworkIntent>[];
      await open(t, saved.add);
      await menu(t, 'Design invariants');
      final choice = find.widgetWithText(
        CheckboxListTile,
        'Keep existing devices',
      );
      expect(t.widget<CheckboxListTile>(choice).value, false);
      await t.tap(choice);
      await t.tap(find.text('Use warnings'));
      await t.pumpAndSettle();
      expect(await DesignInvariantReview.read('project:r11-test'), {
        DesignInvariant.devices,
      });
      expect(await DesignInvariantReview.read('project:other'), isEmpty);
      await removeRouter(t);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('Review design changes'), findsOneWidget);
      await t.tap(find.text('Keep editing'));
      await t.pumpAndSettle();
      expect(saved, isEmpty);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save anyway'));
      await t.pumpAndSettle();
      expect(saved.single.nodes.map((e) => e.name), ['R2']);
    },
  );

  testWidgets(
    'rehearsal edit, ordered checkpoints, restore and discard leave topology unchanged',
    (t) async {
      final saved = <NetworkIntent>[];
      await open(t, saved.add);
      await menu(t, 'Scratch rehearsal');
      await namedCheckpoint(t, 'Before change');
      await t.tap(find.text('Plan down').first);
      await t.pumpAndSettle();
      expect(find.text('Planned down'), findsOneWidget);
      await namedCheckpoint(t, 'After change');
      final first = find.widgetWithText(ListTile, 'Before change');
      final second = find.widgetWithText(ListTile, 'After change');
      expect(t.getTopLeft(first).dy, lessThan(t.getTopLeft(second).dy));
      await t.tap(find.descendant(of: first, matching: find.text('Restore')));
      await t.pumpAndSettle();
      expect(find.text('Planned down'), findsNothing);
      await t.tap(find.descendant(of: second, matching: find.text('Restore')));
      await t.pumpAndSettle();
      expect(find.text('Planned down'), findsOneWidget);
      await t.tap(find.text('Discard rehearsal'));
      await t.pumpAndSettle();
      await t.tap(find.text('Keep rehearsing'));
      await t.pumpAndSettle();
      expect(find.text('Planned down'), findsOneWidget);
      await t.tap(find.text('Discard rehearsal'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Discard rehearsal'));
      await t.pumpAndSettle();
      expect(
        t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).intent.interfaces,
        isEmpty,
      );
      expect(saved, isEmpty);
    },
  );
}
