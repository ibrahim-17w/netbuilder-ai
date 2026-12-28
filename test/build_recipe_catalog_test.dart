import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/build_recipes_screen.dart';
import 'package:net_builder/screens/build_workspace_screen.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/labs/build_recipe_catalog.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/labs/lab_file_tools.dart';
import 'package:net_builder/services/packet_tracer/hardware_check.dart';
import 'package:net_builder/services/topology_reasoner.dart';

BuildRecipe recipe(String id) =>
    BuildRecipeCatalog.all.singleWhere((recipe) => recipe.id == id);

DeviceCliSession cli(
  BuildRecipe recipe,
  String device, {
  bool privileged = false,
}) {
  final session = DeviceCliSession(intent: recipe.plan, deviceName: device);
  if (privileged) session.handle('enable');
  return session;
}

String output(DeviceCliSession cli, String command) =>
    cli.handle(command).lines.join('\n');

void main() {
  test(
    'thirteen distinct bilingual recipes match catalog ports and honest file labels',
    () {
      final catalog = BuildRecipeCatalog.all;
      expect(catalog, hasLength(13));
      expect(
        catalog.map((recipe) => recipe.id).toSet(),
        hasLength(catalog.length),
      );
      expect(
        catalog.map((recipe) => recipe.plan.revision).toSet(),
        hasLength(catalog.length),
      );
      for (final recipe in catalog) {
        expect(recipe.titleAr, isNot(recipe.title));
        expect(recipe.goalAr, isNot(recipe.goal));
        expect(recipe.limitAr, isNot(recipe.limit));
        expect(
          recipe.plan.links.every((link) => link.exactPorts),
          isTrue,
          reason: recipe.id,
        );
        for (final node in recipe.plan.nodes) {
          expect(
            PtHardwareCheck.variantsForNode(node),
            isNotEmpty,
            reason: '${recipe.id}/${node.name}',
          );
        }
        expect(
          PtHardwareCheck.inspect(recipe.plan).where((e) => e.blocking),
          isEmpty,
          reason: recipe.id,
        );
        expect(
          recipe.findings.where((e) => e.severity == 'error'),
          isEmpty,
          reason: recipe.id,
        );
        expect(recipe.targetCapabilities, isNotEmpty);
        expect(
          recipe.exportNotes.join(' '),
          contains('does not deploy or verify'),
        );
        if (recipe.fileLabId case final id?) {
          expect(recipe.fileSupport, RecipeFileSupport.workedExample);
          expect(
            LabFileTools.canGenerateExample(GradedLabCatalog.byId(id)!),
            isTrue,
          );
        } else {
          expect(recipe.fileSupport, isNot(RecipeFileSupport.workedExample));
        }
      }
    },
  );

  test(
    'trunk carries both VLANs, and no routing crosses the VLAN boundary',
    () {
      final lab = recipe('trunk');
      final router = cli(lab, 'SW1', privileged: true);
      final trunk = output(router, 'show interfaces trunk');
      expect(trunk, contains('10,20'));
      for (final (peer, result) in [('PC2', true), ('PC4', false)]) {
        final v = TopologyReasoner.explain(
          plan: lab.plan,
          from: 'PC1',
          to: peer,
          target: 'packet-tracer',
        );
        expect(
          v.reachable,
          result,
          reason: v.ladder.map((s) => s.detail).join('\n'),
        );
      }
    },
  );

  test(
    'local router DHCP issues two unique addresses listed by the same router',
    () {
      final lab = recipe('local-dhcp');
      final first = cli(lab, 'PC1'), second = cli(lab, 'PC2');
      expect(output(first, 'ipconfig /renew'), isEmpty);
      expect(output(second, 'ipconfig /renew'), isEmpty);
      final a = output(first, 'ipconfig /all'),
          b = output(second, 'ipconfig /all');
      expect(a, contains('192.168.50.1'));
      expect(b, contains('192.168.50.1'));
      final bindings = output(
        cli(lab, 'R1', privileged: true),
        'show ip dhcp binding',
      );
      expect(bindings.toLowerCase(), contains('pc1'));
      expect(bindings.toLowerCase(), contains('pc2'));
      expect(
        RegExp(
          r'192\.168\.50\.\d+',
        ).allMatches(bindings).map((m) => m.group(0)).toSet(),
        hasLength(2),
      );
    },
  );

  test(
    'relay design pairs the client link and scope with the correct server and gateway',
    () {
      final lab = recipe('relay');
      final payload = PacketTracerAdapter.autopilotPlan(lab.plan);
      final steps = (payload['steps'] as List).cast<Map>();
      expect(lab.goal, contains('ip helper-address 192.168.70.2 on R1 G0/0'));
      expect(
        lab.plan.addressing.singleWhere((row) => row.node == 'DHCP-SRV').ipCidr,
        '192.168.70.2/24',
      );
      expect(
        lab.plan.links.any(
          (link) => link.a == 'R1' && link.aIf == 'g0/0' && link.b == 'SW1',
        ),
        isTrue,
      );
      final services = steps.singleWhere(
        (s) => s['action'] == 'config_servers',
      )['servers'];
      expect(services.toString(), contains('192.168.60.50'));
      expect(services.toString(), contains('192.168.60.1'));
    },
  );

  test('OSPF uses one area with end-to-end IPv4 on Ethernet and serial', () {
    for (final id in ['ethernet-ospf', 'serial-ospf']) {
      final lab = recipe(id);
      expect(
        output(cli(lab, 'R1', privileged: true), 'show ip ospf neighbor'),
        contains('FULL'),
      );
      final v = TopologyReasoner.explain(
        plan: lab.plan,
        from: 'PC1',
        to: 'PC2',
        target: 'packet-tracer',
      );
      expect(
        v.reachable,
        isTrue,
        reason: '$id: ${v.ladder.map((s) => s.detail).join('\n')}',
      );
      if (id == 'serial-ospf') {
        final link = lab.plan.links.singleWhere((link) => link.isSerial);
        expect(link.dceEnd, 'a');
        final configs = PacketTracerAdapter.deviceConfigs(lab.plan);
        expect(configs['R1'], contains('clock rate 64000'));
        expect(configs['R2'], isNot(contains('clock rate')));
      }
    }
  });

  test('both address families reach the modeled peer on the same cable', () {
    final router = cli(recipe('dual-stack'), 'R1', privileged: true);
    expect(output(router, 'ping 10.1.0.2'), contains('100 percent'));
    expect(
      output(router, 'show ipv6 interface brief'),
      contains('2001:db8:10::1'),
    );
    expect(
      output(router, 'ping ipv6 2001:db8:10::2'),
      contains('Simulated IPv6 echo reply'),
    );
  });

  test(
    'static routing requires a route that covers the actual replying PC',
    () {
      final lab = recipe('ipv4-static-return');
      ReachabilityVerdict ping(NetworkIntent plan) => TopologyReasoner.explain(
        plan: plan,
        from: 'PC1',
        to: 'PC2',
        target: 'packet-tracer',
      );
      expect(ping(lab.plan).reachable, isTrue);
      final withoutReturn = lab.plan.copyWith(
        routingInstances: [
          for (final route in lab.plan.routingInstances)
            if (route.device == 'R2')
              route.copyWith(
                staticRoutes: route.staticRoutes
                    .where((r) => r.prefixLength == 32)
                    .toList(),
              )
            else
              route,
        ],
      );
      expect(ping(withoutReturn).reachable, isFalse);
      expect(ping(withoutReturn).ladder.last.detail, contains('R2'));
    },
  );

  test('router-on-a-stick exports both tags and separate host gateways', () {
    final lab = recipe('router-on-a-stick');
    expect(
      output(cli(lab, 'PC1'), 'ipconfig /all'),
      matches(RegExp(r'Default Gateway[^\n]*\n +192\.168\.10\.1\n')),
    );
    expect(
      output(cli(lab, 'PC2'), 'ipconfig /all'),
      matches(RegExp(r'Default Gateway[^\n]*\n +192\.168\.20\.1\n')),
    );
    final config = PacketTracerAdapter.deviceConfigs(lab.plan);
    expect(config['R1'], contains('encapsulation dot1Q 10'));
    expect(config['R1'], contains('encapsulation dot1Q 20'));
    expect(config['SW1'], contains('switchport mode trunk'));
  });

  test(
    'DNS and HTTP design exports the intended resolver, record and web service',
    () {
      final lab = recipe('dns-http');
      final dns = PacketTracerAdapter.serverServices(lab.plan, 'DNS1');
      final site = PacketTracerAdapter.serverServices(lab.plan, 'WEB1');
      expect(dns['dns']?['records'], [
        {'name': 'intranet.example', 'address': '192.168.93.20'},
      ]);
      expect(site['http']?['on'], isTrue);
      final pc = cli(lab, 'PC1');
      expect(output(pc, 'ipconfig /all'), contains('192.168.93.53'));
      expect(output(pc, 'ping 192.168.93.20'), contains('Reply'));
    },
  );

  test(
    'through a router, a working IPv4 path does not replace IPv6’s return route',
    () {
      final lab = recipe('dual-stack-static-return');
      const ip4 = 'ping 10.2.0.6', ip6 = 'ping ipv6 2001:db8:b::2';
      final first = cli(lab, 'R1', privileged: true);
      expect(output(first, ip4), contains('100 percent'));
      expect(output(first, ip6), contains('paths verified'));
      final remove = cli(lab, 'R3', privileged: true)
        ..handle('configure terminal');
      final update = remove
          .handle('no ipv6 route 2001:db8:a::/64 2001:db8:b::1')
          .updatedIntent;
      expect(update, isNotNull);
      final changed = DeviceCliSession(intent: update!, deviceName: 'R1')
        ..handle('enable');
      expect(output(changed, ip4), contains('100 percent'));
      expect(output(changed, ip6), contains('return path'));
    },
  );

  test(
    'area border keeps the good adjacency when the second area mismatches',
    () {
      final lab = recipe('ospf-area-border');
      final r2 = cli(lab, 'R2', privileged: true);
      final good = output(r2, 'show ip ospf neighbor');
      expect(RegExp('FULL/').allMatches(good), hasLength(2));
      final changed = lab.plan.copyWith(
        routingInstances: [
          for (final i in lab.plan.routingInstances)
            if (i.device == 'R3')
              i.copyWith(ospfAreas: [20], ospfInterfaceAreas: {'g0/0': 20})
            else
              i,
        ],
      );
      final broken = DeviceCliSession(intent: changed, deviceName: 'R2')
        ..handle('enable');
      final neighbors = output(broken, 'show ip ospf neighbor');
      expect(RegExp('FULL/').allMatches(neighbors), hasLength(1));
      expect(neighbors, contains('area mismatch'));
      final cfg = PacketTracerAdapter.deviceConfigs(lab.plan)['R2'];
      expect(cfg, contains('network 10.0.12.2 0.0.0.0 area 0'));
      expect(cfg, contains('network 10.0.23.1 0.0.0.0 area 10'));
    },
  );

  test(
    'excluded addresses leave two leases; release lets a third client join',
    () {
      final lab = recipe('dhcp-exhaustion');
      final cfg = PacketTracerAdapter.deviceConfigs(lab.plan)['R1'];
      expect(
        cfg,
        contains('ip dhcp excluded-address 192.168.97.1 192.168.97.4'),
      );
      final first = cli(lab, 'PC1'),
          second = cli(lab, 'PC2'),
          last = cli(lab, 'PC3');
      expect(output(first, 'ipconfig /renew'), isEmpty);
      expect(output(second, 'ipconfig /renew'), isEmpty);
      expect(output(first, 'ipconfig /all'), contains('192.168.97.5'));
      expect(output(second, 'ipconfig /all'), contains('192.168.97.6'));
      expect(output(last, 'ipconfig /renew'), contains('pool exhausted'));
      expect(output(first, 'ipconfig /release'), isEmpty);
      expect(output(last, 'ipconfig /renew'), isEmpty);
      expect(output(last, 'ipconfig /all'), contains('192.168.97.5'));
    },
  );

  test('floating backup is selected only while the OSPF port is down', () {
    final s = cli(recipe('floating-backup'), 'R1', privileged: true);
    String table() => output(
      s,
      'show ip route',
    ).split('\n').where((line) => line.contains('192.0.2.0')).join(' ');
    expect(table(), contains('[110/'));
    expect(table(), contains('via 10.0.0.2'));
    for (final cmd in [
      'configure terminal',
      'interface g0/0',
      'shutdown',
      'end',
    ]) {
      s.handle(cmd);
    }
    expect(table(), contains('[200/0] via 10.0.0.6'));
    for (final cmd in [
      'configure terminal',
      'interface g0/1',
      'shutdown',
      'end',
    ]) {
      s.handle(cmd);
    }
    expect(table(), isEmpty);
    for (final cmd in [
      'configure terminal',
      'interface g0/0',
      'no shutdown',
      'end',
    ]) {
      s.handle(cmd);
    }
    expect(table(), contains('[110/'));
    expect(table(), contains('via 10.0.0.2'));
  });
  testWidgets(
    'phone-sized EN and Arabic catalogs list exact scope and open recipe details',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(home: BuildRecipesScreen(arabic: false)),
      );
      await tester.tap(find.text('Two switches, two VLANs'));
      await tester.pumpAndSettle();
      expect(find.text('Open topology'), findsOneWidget);
      expect(find.text('show interfaces trunk'), findsOneWidget);
      expect(find.text('Open related file lab'), findsNothing);
      await tester.pumpWidget(
        const MaterialApp(home: BuildRecipesScreen(arabic: true)),
        duration: const Duration(milliseconds: 100),
      );
      expect(find.text('وصفات بناء الشبكات دون إنترنت'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'only the supported DHCP recipe opens an isolated unsaved draft',
    (tester) async {
      expect(
        BuildRecipeCatalog.all.where((r) => r.canOpenPktDraft).map((r) => r.id),
        ['local-dhcp'],
        reason: [
          for (final issue in recipe('local-dhcp').findings) issue.message,
          for (final capability in recipe('local-dhcp').targetCapabilities)
            if (!capability.generate.isSupported) capability.generate.reason,
        ].join('; '),
      );
      await tester.pumpWidget(
        const MaterialApp(home: BuildRecipesScreen(arabic: false)),
      );
      await tester.tap(find.text('Router hands out addresses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use as draft'));
      await tester.pumpAndSettle();
      final draft = tester.widget<BuildWorkspaceScreen>(
        find.byType(BuildWorkspaceScreen),
      );
      expect(draft.record.id, isNull);
      expect(draft.record.status, 'planned');
      expect(draft.record.success, isFalse);
      expect(draft.record.projectKey, startsWith('recipe-draft:local-dhcp:'));
      expect(draft.intent.revision, recipe('local-dhcp').plan.revision);
      expect(identical(draft.intent, recipe('local-dhcp').plan), isFalse);
      expect(draft.monitorSidecar, isFalse);
      expect(draft.onIntentChanged, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
