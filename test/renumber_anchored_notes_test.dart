import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/services/anchored_topology_note.dart';
import 'package:net_builder/services/ip_renumber_review.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const plan = NetworkIntent(
  projectName: 'Renumber lab',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(
      name: 'PC1',
      type: 'pc',
      model: 'PC-PT',
      serviceRules: {
        'dhcp': {'gateway': '192.168.1.1'},
      },
    ),
  ],
  links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'PC1', bIf: 'f0', cable: 'copper')],
  addressing: [
    InterfaceAddr(
      node: 'R1',
      iface: 'Gi0/0',
      ipCidr: '192.168.1.1/24',
      ip6Cidr: '2001:db8::1/64',
    ),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.2/24'),
  ],
  notes: ['pt-note:550,100:Loose%20note'],
);
Future<void> start(WidgetTester t, [NetworkIntent shown = plan]) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1400, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: TopologyPreviewScreen(intent: shown)));
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String name) async {
  await t.tap(find.byTooltip('More actions'));
  await t.pumpAndSettle();
  final f = find.text(name);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test('renumber rejects IPv4 network and broadcast addresses', () {
    for (final ip in ['172.20.0.0/24', '172.20.0.255/24']) {
      final review = IpRenumberReview.inspect(
        plan,
        plan.addressing.first,
        ip,
        ipv6: false,
      );
      expect(review.result.plan, isNull);
      expect(review.result.errors.single, contains('usable host'));
    }
  });

  testWidgets(
    'canvas anchor follows the device; old loose annotations stay fixed',
    (t) async {
      final note = AnchoredTopologyNote(
        'R1',
        'Gi0/0',
        'Physical port note',
        const Offset(120, 100),
      );
      final annotated = plan.copyWith(notes: [note.encode()]);
      Future<TopologyDiagramPainter> paint(Offset position) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TopologyCanvas(
                intent: annotated,
                layout: {'R1': position, 'PC1': const Offset(540, 320)},
                canvasNotes: const [(text: 'Loose', pos: Offset(400, 120))],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        return t
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<TopologyDiagramPainter>()
            .first;
      }

      final first = await paint(const Offset(120, 100));
      final after = await paint(const Offset(180, 130));
      Offset position(TopologyDiagramPainter painter, String text) =>
          painter.canvasNotes.singleWhere((row) => row.text.contains(text)).pos;
      final oldRel =
          position(first, 'Physical port note') - position(first, 'Loose');
      final newRel =
          position(after, 'Physical port note') - position(after, 'Loose');
      expect(newRel - oldRel, const Offset(60, 30));
    },
  );

  test('IPv6 review leaves IPv4 and other structured rows unchanged', () {
    final report = IpRenumberReview.inspect(
      plan,
      plan.addressing.first,
      '2001:db8:1::4/64',
      ipv6: true,
    );
    expect(report.result.errors, isEmpty);
    expect(report.result.plan!.addressing.first.ipCidr, '192.168.1.1/24');
    expect(report.result.plan!.addressing.first.ip6Cidr, '2001:db8:1::4/64');
    expect(report.result.plan!.nodes, plan.nodes);
    final wrongFamily = IpRenumberReview.inspect(
      plan,
      plan.addressing.first,
      '10.20.0.1/24',
      ipv6: true,
    );
    expect(wrongFamily.result.plan, isNull);
  });

  testWidgets(
    'IP renumber reviews exact changes and warnings; Cancel and one Undo work',
    (t) async {
      await start(t);
      NetworkIntent current() =>
          t.widget<TopologyCanvas>(find.byType(TopologyCanvas)).intent;
      Future<void> review() async {
        await menu(t, 'IP renumber preview');
        await t.tap(find.byType(DropdownButtonFormField<InterfaceAddr>));
        await t.pumpAndSettle();
        await t.tap(find.text('R1 Gi0/0').last);
        await t.pumpAndSettle();
        await t.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          '172.20.0.1/24',
        );
        await t.tap(find.text('Review renumbering'));
        await t.pumpAndSettle();
        expect(find.textContaining('Explicit gateway'), findsOneWidget);
        expect(
          find.textContaining('Previously on this subnet: PC1 f0'),
          findsOneWidget,
        );
        expect(current().addressing.first.ipCidr, '192.168.1.1/24');
      }

      await review();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(current().addressing.first.ipCidr, '192.168.1.1/24');
      await review();
      await t.tap(find.text('Apply interface change'));
      await t.pumpAndSettle();
      expect(current().addressing.first.ipCidr, '172.20.0.1/24');
      expect(current().nodes.last.serviceRules, plan.nodes.last.serviceRules);
      await t.tap(find.byTooltip('Undo'));
      await t.pumpAndSettle();
      expect(current().addressing.first.ipCidr, '192.168.1.1/24');
    },
  );

  testWidgets(
    'real device inspector attaches a port note; round-trip preserves loose notes',
    (t) async {
      await start(t);
      await menu(t, 'Topology outline');
      await t.tap(find.text('R1'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open R1 inspector'));
      await t.pumpAndSettle();
      await t.tap(find.text('Attach device or port note'));
      await t.pumpAndSettle();
      await t.tap(find.byType(DropdownButtonFormField<String>));
      await t.pumpAndSettle();
      final firstPort = find.text('GigabitEthernet0/0');
      await t.tap(
        firstPort.evaluate().isEmpty ? find.text('Gi0/0').last : firstPort.last,
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Gateway to student lab',
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Attach note'));
      await t.pumpAndSettle();
      final edited = t
          .widget<TopologyCanvas>(find.byType(TopologyCanvas))
          .intent;
      final restored = NetworkIntent.fromJson(edited.toJson());
      final note = restored.notes
          .map(AnchoredTopologyNote.decode)
          .whereType<AnchoredTopologyNote>()
          .single;
      expect(note.attached(restored), isTrue);
      expect(note.port, isNotNull);
      expect(restored.notes, contains('pt-note:550.0,100.0:Loose%20note'));
      await menu(t, 'Anchored notes');
      expect(find.textContaining('Gateway to student lab'), findsOneWidget);
    },
  );

  testWidgets('an orphan remains explicit if a same-named port comes back', (
    t,
  ) async {
    final note = AnchoredTopologyNote(
      'R1',
      'Gi0/0',
      'Original owner',
      const Offset(100, 80),
    );
    final deleted = AnchoredTopologyNote.reconcile(
      plan.copyWith(nodes: [plan.nodes.last], notes: [note.encode()]),
    );
    final recreated = deleted.copyWith(nodes: plan.nodes);
    await start(t, recreated);
    await menu(t, 'Anchored notes');
    expect(find.textContaining('Orphaned note'), findsOneWidget);
    expect(find.textContaining('Former target: R1'), findsOneWidget);
  });
}
