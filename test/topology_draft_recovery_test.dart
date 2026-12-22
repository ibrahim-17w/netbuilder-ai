import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/design_comparison.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:net_builder/services/topology_draft_store.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _plan = NetworkIntent(
  projectName: 'Shared display name',
  nodes: [NetNode(name: 'PC1', type: 'pc')],
);
const _scope = 'project:test-one';
const _point = Offset(71, 39);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LayoutPreferenceService.resetForTests();
  });

  test(
    'exact-base recovery never overwrites a differently based draft',
    () async {
      final store = TopologyDraftStore();
      final changed = _plan.copyWith(layout: const {'PC1': _point});
      expect(await store.write(_scope, 'base-A', changed), DraftWrite.saved);
      expect(await store.read(_scope, 'base-B'), isNull);
      expect(await store.read('project:test-two', 'base-A'), isNull);
      expect(
        await store.write(_scope, 'base-B', _plan),
        DraftWrite.differentBase,
      );
      await store.discard(_scope, 'base-B');
      expect((await store.read(_scope, 'base-A'))?.layout['PC1'], _point);
      await store.discard(_scope, 'base-A');
      expect(await store.read(_scope, 'base-A'), isNull);
    },
  );

  test('sensitive plan cannot be put in draft preferences', () async {
    const secret = NetworkIntent(
      projectName: 'Practice',
      security: SecurityIntent(enableSecret: 'fixture-only-sensitive-value'),
    );
    final store = TopologyDraftStore();
    expect(
      await store.write(_scope, 'base-A', secret),
      DraftWrite.sensitiveOrLarge,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('same display name does not share drawing data or A/B slots', () async {
    final one = DesignComparisonStore(scope: 'chat:one');
    final two = DesignComparisonStore(scope: 'chat:two');
    await LayoutPreferenceService.remember(_plan.projectName, const {
      'PC1': _point,
    });
    expect(
      await LayoutPreferenceService.mergeScoped(_plan, 'chat:one'),
      isEmpty,
    );
    expect(await LayoutPreferenceService.legacyCopyCandidate(_plan), {
      'PC1': _point,
    });
    await LayoutPreferenceService.rememberScoped('chat:one', const {
      'PC1': _point,
    });
    expect(
      await LayoutPreferenceService.mergeScoped(_plan, 'chat:two'),
      isEmpty,
    );
    expect(await LayoutPreferenceService.mergeScoped(_plan, 'chat:one'), {
      'PC1': _point,
    });
    final generic = DesignComparisonStore();
    final snap = DesignSnapshot.capture(_plan);
    await generic.save(DesignSlot.a, snap);
    expect(await one.read(DesignSlot.a), isNull);
    expect(
      await two.legacyMatch(DesignSlot.a, _plan.copyWith(routing: 'ospf')),
      isNull,
    );
    expect(await one.legacyMatch(DesignSlot.a, _plan), isNotNull);
    await one.save(DesignSlot.a, snap);
    expect(await two.read(DesignSlot.a), isNull);
    expect(await generic.read(DesignSlot.a), isNotNull);
  });

  Future<void> open(
    WidgetTester tester,
    Future<void> Function(NetworkIntent) save, {
    bool boot = false,
  }) async {
    if (boot) {
      await tester.binding.setSurfaceSize(const Size(1000, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TopologyPreviewScreen(
                      intent: _plan,
                      projectStorageId: _scope,
                      onIntentSaved: save,
                    ),
                  ),
                ),
                child: const Text('Open topology'),
              ),
            ),
          ),
        ),
      );
    }
    await tester.tap(find.text('Open topology'));
    await tester.pumpAndSettle();
  }

  void edit(WidgetTester tester) {
    tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).onLayoutChanged!(
      {'PC1': _point},
    );
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Back').first);
    await tester.pumpAndSettle();
  }

  testWidgets('back keeps editing, discards, or saves via actual preview', (
    tester,
  ) async {
    NetworkIntent? saved;
    Future<void> save(NetworkIntent p) async => saved = p;
    await open(tester, save, boot: true);
    edit(tester);
    await tester.pump(const Duration(milliseconds: 250));
    await back(tester);
    expect(find.text('Unsaved topology changes'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(TopologyPreviewScreen), findsOneWidget);
    await back(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(TopologyPreviewScreen), findsNothing);
    expect(saved, isNull);
    expect(
      await TopologyDraftStore().read(_scope, _plan.buildRevision),
      isNull,
    );
    await open(tester, save);
    edit(tester);
    await back(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(saved?.layout['PC1'], _point);
    expect(find.byType(TopologyPreviewScreen), findsNothing);
  });

  testWidgets('saved recovery opens only on request; failed save stays open', (
    tester,
  ) async {
    final changed = _plan.copyWith(layout: const {'PC1': _point});
    await TopologyDraftStore().write(_scope, _plan.buildRevision, changed);
    await open(
      tester,
      (p) async => throw StateError('synthetic failure'),
      boot: true,
    );
    expect(find.text('Recover local draft'), findsOneWidget);
    expect(
      tester.widget<TopologyCanvas>(find.byType(TopologyCanvas)).layout?['PC1'],
      isNot(_point),
    );
    await tester.tap(find.text('Recover local draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recover draft'));
    await tester.pumpAndSettle();
    await back(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TopologyPreviewScreen), findsOneWidget);
    expect(find.text('Plan not saved'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Plan not saved'), findsOneWidget);
    await tester.tap(find.text('Save a copy'));
    await tester.pumpAndSettle();
    expect(find.byType(TopologyPreviewScreen), findsOneWidget);
    final entries = await TopologyDraftStore().listRecovery();
    final copy = entries.singleWhere((row) => row.isCopy);
    expect(copy.plan.layout['PC1'], _point);
    expect(copy.plan.nodes.map((n) => n.name), ['PC1']);
    expect(copy.plan.projectName, isNot(_plan.projectName));
    expect(entries.where((e) => e.isDraft).single.plan.layout['PC1'], _point);
  });
}
