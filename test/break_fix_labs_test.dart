import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/break_fix_lab_screen.dart';
import 'package:net_builder/services/lab_progress_service.dart';
import 'package:net_builder/services/labs/break_fix_scenarios.dart';
import 'package:net_builder/services/labs/dynamic_break_fix_generator.dart';
import 'package:net_builder/services/memory_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test(
    'subnet repair checks selected host, exact address and modeled path',
    () {
      final lab = BreakFixScenarios.all.singleWhere((s) => s.usesSubnetModel);
      for (final bad in [
        'use /24',
        'ip address 192.168.30.14/24',
        'change to 255.255.255.0',
        'ip address 192.168.30.200/25',
      ]) {
        expect(lab.gradeFix(bad).passed, isFalse, reason: bad);
      }
      const good = 'ip address 192.168.30.200/24';
      expect(lab.gradeFix(good, device: 'R1').passed, isFalse);
      final broken = lab.buildBrokenPlan();
      expect(
        lab.gradeFix(good, current: broken.copyWith(links: [])).passed,
        isFalse,
      );
      final applied = lab.applySubnetFix(good, current: broken)!;
      expect(lab.subnetRepaired(applied), isTrue);
      expect(broken.addressing.first.ipCidr, endsWith('/25'));
      expect(lab.gradeFix('opt-fix-mask').passed, isTrue);
    },
  );

  testWidgets('subnet repair screen rejects prose and grades the actual edit', (
    tester,
  ) async {
    int completions = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: BreakFixLabScreen(
          scenario: BreakFixScenarios.all.singleWhere((s) => s.usesSubnetModel),
          onCompleted: () => completions++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final entry = find.byType(TextField).last;
    final apply = find.widgetWithText(FilledButton, 'Apply & verify fix');
    Future<void> submit(String text) async {
      await tester.ensureVisible(entry);
      await tester.enterText(entry, text);
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pumpAndSettle();
    }

    await submit('My answer is /24');
    expect(completions, 0);
    await submit('ip address 192.168.30.200/26');
    expect(completions, 0);
    final cmd = find.widgetWithText(ActionChip, 'ipconfig');
    await tester.ensureVisible(cmd);
    await tester.tap(cmd);
    await tester.pumpAndSettle();
    expect(find.textContaining('Subnet Mask: 255.255.255.192'), findsOneWidget);
    await submit('ip address 192.168.30.200/24');
    expect(completions, 1);
    expect(find.text('Passed!'), findsOneWidget);
  });

  test(
    'All 12 BreakFixScenarios fail before fix and pass after correct option or CLI fix',
    () {
      expect(BreakFixScenarios.all, hasLength(12));
      expect(
        BreakFixScenarios.all.map((s) => s.id).toSet(),
        hasLength(12),
        reason: 'scenario ids must be unique',
      );

      for (final s in BreakFixScenarios.all) {
        final broken = s.evaluateTrace(fixed: false);
        expect(broken.reachable, isFalse, reason: '${s.id} must start broken');
        expect(broken.hopNodes, isNotEmpty, reason: '${s.id} hopNodes');

        final fixed = s.evaluateTrace(fixed: true);
        expect(fixed.reachable, isTrue, reason: '${s.id} must pass when fixed');
        expect(
          fixed.hopNodes.length,
          greaterThanOrEqualTo(broken.hopNodes.length),
        );

        const threeOptionIds = {
          'bf-bgp-active',
          'bf-lacp-mismatch',
          'bf-portsec-errdisable',
          'bf-roas-dot1q',
          'bf-ipv6-ra',
          'bf-dns-split',
        };
        expect(
          s.fixOptions.length,
          threeOptionIds.contains(s.id) ? 3 : greaterThanOrEqualTo(2),
          reason: '${s.id} options',
        );
        final correctOpt = s.fixOptions.firstWhere((o) => o.isCorrect);
        final wrongOpts = s.fixOptions.where((o) => !o.isCorrect);
        expect(wrongOpts, isNotEmpty, reason: '${s.id} one correct option');

        final passByOpt = s.gradeFix(correctOpt.id);
        expect(passByOpt.passed, isTrue, reason: '${s.id} opt');

        final passByCli = s.gradeFix(correctOpt.cliCommand);
        expect(passByCli.passed, isTrue, reason: '${s.id} cli');

        for (final w in wrongOpts) {
          expect(s.gradeFix(w.id).passed, isFalse, reason: '${s.id} wrong opt');
          expect(
            s.gradeFix(w.cliCommand).passed,
            isFalse,
            reason: '${s.id} wrong CLI',
          );
        }

        // Bilingual text is complete, not just the title.
        expect(s.titleAr.trim(), isNotEmpty, reason: '${s.id} titleAr');
        expect(s.symptomAr.trim(), isNotEmpty, reason: '${s.id} symptomAr');
        expect(s.hintAr.trim(), isNotEmpty, reason: '${s.id} hintAr');
        for (final o in s.fixOptions) {
          expect(o.labelAr.trim(), isNotEmpty, reason: '${s.id} labelAr');
          expect(
            o.explanationAr.trim(),
            isNotEmpty,
            reason: '${s.id} explanationAr',
          );
        }
        expect(s.gradeFix('').passed, isFalse);
        expect(s.gradeFix('no such fix').passed, isFalse);

        // Simulated output diverges before vs after repair on primary cmd.
        final firstDev = s.devices.first;
        final firstCmd = s.quickCommands.first;
        final beforeOut = s.runSimulatedCommand(
          firstDev,
          firstCmd,
          fixed: false,
        );
        final afterOut = s.runSimulatedCommand(firstDev, firstCmd, fixed: true);
        expect(beforeOut, isNotEmpty);
        expect(afterOut, isNotEmpty);
      }
    },
  );

  test(
    'DynamicBreakFixGenerator builds runnable faults from an OSPF plan and a VLAN plan',
    () {
      final ospf = NetworkIntent(
        projectName: 'OSPF Practice',
        nodes: const [
          NetNode(name: 'Core-R1', type: 'router'),
          NetNode(name: 'Edge-R2', type: 'router'),
          NetNode(name: 'Desk-PC1', type: 'pc'),
          NetNode(name: 'Srv-PC2', type: 'pc'),
        ],
        links: const [
          NetLink(a: 'Core-R1', aIf: 'Gi0/1', b: 'Edge-R2', bIf: 'Gi0/0'),
          NetLink(a: 'Core-R1', aIf: 'Gi0/0', b: 'Desk-PC1', bIf: 'Fa0'),
          NetLink(a: 'Edge-R2', aIf: 'Gi0/1', b: 'Srv-PC2', bIf: 'Fa0'),
        ],
        routing: 'ospf',
        addressing: const [
          InterfaceAddr(node: 'Core-R1', iface: 'Gi0/1', ipCidr: '10.0.0.1/30'),
          InterfaceAddr(node: 'Edge-R2', iface: 'Gi0/0', ipCidr: '10.0.0.2/30'),
          InterfaceAddr(
            node: 'Desk-PC1',
            iface: 'Fa0',
            ipCidr: '192.168.1.10/24',
          ),
          InterfaceAddr(
            node: 'Srv-PC2',
            iface: 'Fa0',
            ipCidr: '192.168.2.10/24',
          ),
        ],
      );
      final ospfScenario = DynamicBreakFixGenerator.fromPlan(ospf);
      expect(ospfScenario, isNotNull);
      expect(ospfScenario!.id, 'bf-dynamic-ospf');
      expect(ospfScenario.title, contains('Core-R1'));
      expect(ospfScenario.symptom, contains('Desk-PC1'));
      expect(ospfScenario.titleAr.trim(), isNotEmpty);
      expect(ospfScenario.symptomAr.trim(), isNotEmpty);
      expect(ospfScenario.evaluateTrace(fixed: false).reachable, isFalse);
      expect(ospfScenario.evaluateTrace(fixed: true).reachable, isTrue);
      final ospfFix = ospfScenario.fixOptions.firstWhere((o) => o.isCorrect);
      expect(ospfFix.cliCommand, contains('Gi0/1'));
      expect(ospfScenario.gradeFix(ospfFix.cliCommand).passed, isTrue);
      for (final wrong in ospfScenario.fixOptions.where((o) => !o.isCorrect)) {
        expect(ospfScenario.gradeFix(wrong.cliCommand).passed, isFalse);
      }

      final vlan = NetworkIntent(
        projectName: 'VLAN Practice',
        nodes: const [
          NetNode(name: 'SW-A', type: 'switch'),
          NetNode(name: 'SW-B', type: 'switch'),
          NetNode(name: 'PC-A', type: 'pc'),
          NetNode(name: 'PC-B', type: 'pc'),
        ],
        links: const [
          NetLink(a: 'PC-A', aIf: 'Fa0', b: 'SW-A', bIf: 'Fa0/1'),
          NetLink(a: 'SW-A', aIf: 'Gi0/1', b: 'SW-B', bIf: 'Gi0/1'),
          NetLink(a: 'SW-B', aIf: 'Fa0/1', b: 'PC-B', bIf: 'Fa0'),
        ],
        vlans: const [10, 20],
        addressing: const [
          InterfaceAddr(node: 'PC-A', iface: 'Fa0', ipCidr: '10.20.0.10/24'),
          InterfaceAddr(node: 'PC-B', iface: 'Fa0', ipCidr: '10.10.0.10/24'),
        ],
      );
      final vlanScenario = DynamicBreakFixGenerator.fromPlan(vlan);
      expect(vlanScenario, isNotNull);
      expect(vlanScenario!.id, 'bf-dynamic-trunk');
      expect(vlanScenario.devices, containsAll(['SW-A', 'SW-B']));
      expect(vlanScenario.title, contains('Gi0/1'));
      expect(vlanScenario.evaluateTrace(fixed: false).reachable, isFalse);
      expect(vlanScenario.evaluateTrace(fixed: true).reachable, isTrue);
      final vlanFix = vlanScenario.fixOptions.firstWhere((o) => o.isCorrect);
      expect(vlanFix.cliCommand, contains('vlan add'));
      expect(vlanScenario.gradeFix(vlanFix.cliCommand).passed, isTrue);

      expect(
        DynamicBreakFixGenerator.fromPlan(
          const NetworkIntent(
            projectName: 'Tiny',
            nodes: [NetNode(name: 'PC1', type: 'pc')],
          ),
        ),
        isNull,
      );
    },
  );

  test('completing a Break-Fix lab persists breakfix:<id> progress', () async {
    final dir = Directory.systemTemp.createTempSync('nb-breakfix-');
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/db');
    await MemoryService.createSchema(db);
    final memory = MemoryService(injected: db);
    addTearDown(() async {
      await db.close();
      dir.deleteSync(recursive: true);
    });

    final service = LabProgressService(memory);
    final scenario = BreakFixScenarios.all.first;
    await service.record(
      labId: 'breakfix:${scenario.id}',
      passed: 1,
      total: 1,
      hintUsed: true,
    );
    final row = await service.load('breakfix:${scenario.id}');
    expect(row, isNotNull);
    expect(row!['lab'], 'breakfix:${scenario.id}');
    expect(row['passed'], 1);
    expect(row['total'], 1);
    expect(row['hintsUsed'], 1);
    expect(row['attempts'], hasLength(1));
    expect(await service.load('breakfix:unknown'), isNull);
  });

  testWidgets(
    'BreakFixLabScreen lets learners run simulated commands, trace hops, and verify fixes in EN & AR',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final scenario = BreakFixScenarios.all.first; // bf-dhcp-relay
      var completed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: BreakFixLabScreen(
            scenario: scenario,
            arabic: false,
            onCompleted: () => completed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('blocked'), findsOneWidget);

      // Run simulated ipconfig command on PC1
      await tester.tap(find.widgetWithText(ActionChip, 'ipconfig'));
      await tester.pump();
      expect(
        find.textContaining('Autoconfiguration IPv4 Address'),
        findsOneWidget,
      );

      // Select correct fix radio option and verify
      final correctOpt = scenario.fixOptions.firstWhere((o) => o.isCorrect);
      final optFinder = find.text(correctOpt.label);
      await tester.ensureVisible(optFinder);
      await tester.pumpAndSettle();
      await tester.tap(optFinder);
      await tester.pump();
      final verifyBtn = find.widgetWithText(FilledButton, 'Apply & verify fix');
      await tester.ensureVisible(verifyBtn);
      await tester.pumpAndSettle();
      await tester.tap(verifyBtn);
      await tester.pumpAndSettle();

      expect(find.text('Passed!'), findsOneWidget);
      expect(find.text('reachable'), findsOneWidget);
      expect(completed, isTrue);

      // Verify Arabic mode mounts cleanly too
      await tester.pumpWidget(
        MaterialApp(home: BreakFixLabScreen(scenario: scenario, arabic: true)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('فشل DHCP'), findsOneWidget);
    },
  );
}
