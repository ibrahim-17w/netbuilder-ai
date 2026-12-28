import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/screens/build_workspace_screen.dart';
import 'package:net_builder/services/plan_drawing_audit.dart';
import 'package:net_builder/services/brief_evidence_review.dart';
import 'package:net_builder/services/settings_service.dart';

void main() {
  test(
    'receipt identifies exact modeled interface binding, mismatch, and absent evidence',
    () {
      final plan = NetworkIntent.parseSimple(
        'n',
        'Build 1 router, 1 switch and 2 PCs on LAN 192.168.8.0/24.',
      );
      final a = plan.addressing.firstWhere((x) => x.node == 'PC1');
      final rows = BriefEvidenceReview.check(
        plan,
        'PC1 ${a.iface} uses ${a.ipCidr}\nPC1 ${a.iface} uses 192.168.8.202/24\nR404 Port0 uses 192.168.8.1/24',
      );
      expect(rows.map((r) => r.state), [
        BriefEvidenceState.modeled,
        BriefEvidenceState.mismatch,
        BriefEvidenceState.unproven,
      ]);
      expect(rows[1].objects.single, contains(a.ipCidr));
    },
  );
  test(
    'pinned layout crowding is measured; alternatives preserve network and original pins',
    () {
      final plan = NetworkIntent.parseSimple(
        'n',
        '1 router, 1 switch and 4 PCs',
      );
      final p = plan.copyWith(
        layout: {for (final n in plan.nodes) n.name: const Offset(5, 9)},
      );
      final before = p.toJson(includeSecrets: false).toString();
      final original = PlanDrawingAudit.of(p, 'tree');
      final alternative = PlanDrawingAudit.of(
        p,
        'site-blocks',
        keepPins: false,
      );
      expect(original.cramped, greaterThan(0));
      expect(original.labels, greaterThan(0));
      expect(alternative.snapshot.spots.length, p.nodes.length);
      expect(alternative.cramped, lessThan(original.cramped));
      expect(p.toJson(includeSecrets: false).toString(), before);
    },
  );
  test(
    'address refusal compares prefix, VLAN and physical capacity without editing',
    () {
      final p = NetworkIntent.parseSimple(
        'n',
        'Build 1 router, 1 switch and 8 PCs on LAN 192.168.8.0/29.',
      );
      final reason = p.assumptions.join(' ');
      expect(p.nodes, isEmpty);
      expect(reason, contains('/28 supplies 14'));
      expect(reason, contains('separately addressed VLAN'));
      expect(reason, contains('physical ports only'));
    },
  );
  testWidgets(
    'workspace opens real plan receipt and staged offline service checks',
    (t) async {
      t.view.physicalSize = const Size(1350, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      SettingsService.mobileOverrideForTests = false;
      addTearDown(() => SettingsService.mobileOverrideForTests = null);
      final p = NetworkIntent.parseSimple(
        'n',
        '1 router, 1 switch, 2 PCs and 1 server',
      );
      final record = BuildRecord(
        projectName: 'n',
        instruction: 'HTTP on Nonexistent',
        intentJson: '{}',
        target: 'packet-tracer',
        createdAt: DateTime.utc(2026),
        status: 'planned',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuildWorkspaceScreen(
              record: record,
              intent: p,
              configText: '',
              monitorSidecar: false,
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('open-plan-engineering-review')));
      await t.pumpAndSettle();
      await t.tap(find.text('Preview device configurations'));
      await t.pumpAndSettle();
      expect(find.text('Staged device configurations'), findsOneWidget);
      await t.tap(find.text('R1').last);
      await t.pumpAndSettle();
      expect(find.text('Copy device configuration'), findsOneWidget);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      await t.tap(find.text('Requirement receipt'));
      await t.pumpAndSettle();
      expect(find.text('HTTP on Nonexistent'), findsOneWidget);
      expect(find.text('Unverified'), findsOneWidget);
      await t.tap(find.text('Requirement receipt'));
      await t.pumpAndSettle();
      await t.tap(find.text('Troubleshoot DHCP → DNS → web'));
      await t.pumpAndSettle();
      for (final r in ['Client', 'DHCP server', 'DNS server', 'Web server']) {
        await t.tap(find.byKey(ValueKey(r)));
        await t.pumpAndSettle();
        await t.tap(find.text(r == 'Client' ? 'PC1' : p.nodes.last.name).last);
        await t.pumpAndSettle();
      }
      await t.enterText(find.byType(TextField), 'store.lab');
      await t.ensureVisible(find.text('Check service chain'));
      await t.tap(find.text('Check service chain'));
      await t.pumpAndSettle();
      for (final proto in ['DHCP', 'DNS', 'HTTP']) {
        expect(find.textContaining('$proto · '), findsOneWidget);
      }
      expect(find.text('Check this first (read-only)'), findsOneWidget);
      expect(
        find.textContaining('whether it uses DHCP or a static address'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
}
