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
import 'package:net_builder/services/modeled_route_decision.dart';
import 'package:net_builder/services/packet_tracer/hardware_check.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/services/wired_preflight.dart';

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
    'thirty distinct bilingual recipes match catalog ports and honest file labels',
    () {
      final catalog = BuildRecipeCatalog.all;
      expect(catalog, hasLength(30));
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
    'a more-specific connected route on the wrong port cannot prove IPv4 delivery',
    () {
      final original = recipe('dual-stack-static-return').plan;
      final changed = original.copyWith(
        nodes: [
          ...original.nodes,
          const NetNode(name: 'OtherSwitch', type: 'switch', model: '2960'),
        ],
        links: [
          ...original.links,
          const NetLink(a: 'R2', aIf: 'g0/2', b: 'OtherSwitch', bIf: 'f0/1'),
        ],
        addressing: [
          ...original.addressing,
          const InterfaceAddr(node: 'R2', iface: 'g0/2', ipCidr: '10.2.0.7/31'),
        ],
      );
      final decision = ModeledRouteDecision.explain(changed, 'R2', '10.2.0.6');
      expect(
        NetworkIntent.ifaceKey(decision.egress ?? ''),
        NetworkIntent.ifaceKey('g0/2'),
      );
      expect(decision.nextHop, isNull);
      final verdict = TopologyReasoner.explain(
        plan: changed,
        from: 'R1',
        to: 'R3',
        target: 'can R1 ping 10.2.0.6',
      );
      expect(verdict.reachable, isNull);
      expect(verdict.ladder.last.atDevice, 'R2');
      expect(
        verdict.ladder.last.detail,
        contains('outside the verified forwarding path'),
      );
      final router = DeviceCliSession(intent: changed, deviceName: 'R1')
        ..handle('enable');
      expect(output(router, 'ping 10.2.0.6'), contains('0 percent (0/5)'));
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

  ReachabilityVerdict between(NetworkIntent plan, String from, String to) =>
      TopologyReasoner.explain(
        plan: plan,
        from: from,
        to: to,
        target: 'packet-tracer',
      );

  test(
    'shutting down an access port leaves the cable and stops only that path',
    () {
      final lab = recipe('switch-port-recovery');
      final sw = cli(lab, 'SW1', privileged: true)
        ..handle('configure terminal')
        ..handle('interface f0/2');
      expect(between(sw.intent, 'PC1', 'PC2').reachable, isTrue);
      final down = sw.handle('shutdown').updatedIntent!;
      expect(down.links, lab.plan.links);
      expect(down.interfaceConfigFor('SW1', 'f0/1')?.shutdown, isNot(true));
      final blocked = between(down, 'PC1', 'PC2');
      expect(blocked.reachable, isFalse);
      expect(blocked.ladder.last.detail, contains('shutdown'));
      expect(
        between(
          sw.handle('no shutdown').updatedIntent!,
          'PC1',
          'PC2',
        ).reachable,
        isTrue,
      );
    },
  );

  test(
    'asymmetrical trunk only blocks the absent VLAN and a one-sided repair works',
    () {
      final lab = recipe('trunk-allow-intersection');
      final sw = cli(lab, 'SW2', privileged: true);
      final good = between(sw.intent, 'PC1', 'PC2');
      final blocked = between(sw.intent, 'PC3', 'PC4');
      expect(good.reachable, isTrue);
      expect(blocked.reachable, isFalse);
      expect(blocked.ladder.last.detail, contains('does not allow VLAN 20'));
      sw.handle('configure terminal');
      sw.handle('interface g0/1');
      final repaired = sw
          .handle('switchport trunk allowed vlan 10,20')
          .updatedIntent!;
      expect(between(repaired, 'PC3', 'PC4').reachable, isTrue);
    },
  );

  test('native VLAN disagreement is separate from the modeled tagged path', () {
    final lab = recipe('native-vlan-note');
    final sw2 = cli(lab, 'SW2', privileged: true);
    final result = between(lab.plan, 'PC1', 'PC2');
    expect(result.reachable, isTrue);
    expect(
      result.ladder.map((row) => row.detail).join(' '),
      contains('Native VLAN mismatch'),
    );
    sw2.handle('configure terminal');
    sw2.handle('interface g0/1');
    final repaired = sw2
        .handle('switchport trunk native vlan 99')
        .updatedIntent!;
    final now = between(repaired, 'PC1', 'PC2');
    expect(now.reachable, isTrue);
    expect(
      now.ladder.map((row) => row.detail).join(' '),
      isNot(contains('Native VLAN mismatch')),
    );
  });

  test(
    'restoring hello traffic on a passive transit port does not change area',
    () {
      final lab = recipe('ospf-passive-recovery');
      final r2 = cli(lab, 'R2', privileged: true);
      String table() => output(r2, 'show ip ospf neighbor');
      expect(RegExp('FULL/').allMatches(table()), hasLength(1));
      expect(table(), contains('passive'));
      for (final command in [
        'configure terminal',
        'router ospf 1',
        'no passive-interface g0/1',
        'end',
      ]) {
        r2.handle(command);
      }
      expect(RegExp('FULL/').allMatches(table()), hasLength(2));
      expect(
        r2.intent.routingInstanceFor('R2')?.ospfInterfaceAreas,
        lab.plan.routingInstanceFor('R2')?.ospfInterfaceAreas,
      );
    },
  );

  test(
    'adjacent routed prefix ranges pass and changing only the mask detects overlap',
    () {
      final lab = recipe('overlapping-routed-masks');
      expect(
        WiredPreflight.inspect(
          lab.plan,
        ).where((issue) => issue.reason.contains('overlap')),
        isEmpty,
      );
      final broken = lab.plan.copyWith(
        addressing: [
          for (final addr in lab.plan.addressing)
            if (addr.node == 'R1' && addr.iface == 'g0/0')
              const InterfaceAddr(
                node: 'R1',
                iface: 'g0/0',
                ipCidr: '192.168.98.1/24',
              )
            else
              addr,
        ],
      );
      final overlap = WiredPreflight.inspect(
        broken,
      ).where((issue) => issue.reason.contains('overlap')).single;
      expect(overlap.nodes, {'R1'});
      expect(overlap.reason, contains('192.168.98.1/24'));
      expect(overlap.reason, contains('192.168.98.129/25'));
    },
  );

  test(
    'a later broad permit cannot override an earlier matching ICMP deny',
    () {
      final plan = recipe('acl-first-match').plan;
      final wrong = between(plan, 'PC1', 'PC2');
      expect(wrong.reachable, isFalse);
      expect(wrong.ladder.last.check, 'ACL');
      expect(wrong.ladder.last.detail, contains('LAB-ICMP'));
      final acl = plan.accessLists.single;
      final reordered = plan.copyWith(
        accessLists: [acl.copyWith(rules: acl.rules.reversed.toList())],
      );
      expect(between(reordered, 'PC1', 'PC2').reachable, isTrue);
    },
  );

  test(
    'the switch triangle reports an alternate while the hosts remain reachable',
    () {
      final lab = recipe('stp-alternate');
      final root = cli(lab, 'SW1', privileged: true),
          peer = cli(lab, 'SW2', privileged: true);
      expect(
        output(root, 'show spanning-tree'),
        contains('This bridge is the root'),
      );
      final alt = output(peer, 'show spanning-tree');
      expect(alt, matches(RegExp(r'g0/2[^\n]*Altr\s+BLK')));
      expect(between(lab.plan, 'PC1', 'PC2').reachable, isTrue);
    },
  );

  test('substituting fiber fails the copper endpoint media check', () {
    final plan = recipe('copper-versus-fiber').plan;
    final good = plan.links.single;
    expect(PtHardwareCheck.inspect(plan).where((f) => f.blocking), isEmpty);
    final broken = plan.copyWith(
      links: [
        NetLink(
          a: good.a,
          aIf: good.aIf,
          b: good.b,
          bIf: good.bIf,
          exactPorts: true,
          cable: 'fiber',
        ),
      ],
    );
    final findings = PtHardwareCheck.inspect(
      broken,
    ).where((f) => f.blocking).map((f) => f.message.toLowerCase());
    expect(findings, anyElement(contains('fiber')));
  });

  test('an exact base 2911 pin cannot provide Serial0/0/0', () {
    final plan = recipe('serial-module-required').plan;
    expect(PtHardwareCheck.inspect(plan).where((f) => f.blocking), isEmpty);
    final withoutModule = plan.copyWith(
      nodes: [
        for (final n in plan.nodes)
          if (n.name == 'R1')
            const NetNode(
              name: 'R1',
              model: '2911',
              type: 'router',
              exactModel: true,
              variantKey: '2911',
            )
          else
            n,
      ],
    );
    final findings = PtHardwareCheck.inspect(
      withoutModule,
    ).where((f) => f.blocking).map((f) => f.message);
    expect(findings, anyElement(contains('R1: pinned variant "2911"')));
  });

  test(
    'a more specific installed static route wins before default route distance',
    () {
      final lab = recipe('longest-prefix-default');
      final specific = ModeledRouteDecision.explain(
        lab.plan,
        'R2',
        '192.0.2.7',
      );
      final otherwise = ModeledRouteDecision.explain(
        lab.plan,
        'R2',
        '203.0.113.7',
      );
      expect(specific.egress, 'gigabitethernet0/0');
      expect(otherwise.egress, 'gigabitethernet0/1');
    },
  );

  test(
    'a client rejects two ambiguous pools and receives a lease with one matching server',
    () {
      final lab = recipe('dhcp-competing-scopes');
      expect(
        output(cli(lab, 'PC1'), 'ipconfig /renew'),
        contains('Multiple DHCP pools'),
      );
      final repaired = lab.plan.copyWith(
        nodes: [
          for (final n in lab.plan.nodes)
            if (n.name == 'DHCP-B')
              NetNode(
                name: n.name,
                type: n.type,
                model: n.model,
                exactModel: n.exactModel,
              )
            else
              n,
        ],
      );
      final pc = DeviceCliSession(intent: repaired, deviceName: 'PC1');
      expect(output(pc, 'ipconfig /renew'), isEmpty);
      expect(output(pc, 'ipconfig /all'), contains('192.168.95.50'));
    },
  );

  test(
    'an invalid static next hop stays in config but never reaches the route table',
    () {
      final r2 = cli(recipe('invalid-static-next-hop'), 'R2', privileged: true);
      expect(
        output(r2, 'show running-config'),
        contains('ip route 198.51.100.0 255.255.255.0 10.1.99.1'),
      );
      expect(
        output(r2, 'show ip route static'),
        isNot(contains('198.51.100.0')),
      );
      for (final command in [
        'configure terminal',
        'no ip route 198.51.100.0 255.255.255.0 10.1.99.1',
        'ip route 198.51.100.0 255.255.255.0 10.0.23.2',
        'end',
      ]) {
        r2.handle(command);
      }
      expect(output(r2, 'show ip route static'), contains('198.51.100.0'));
    },
  );

  test(
    'a local peer remains reachable while a wrong-subnet gateway blocks remote traffic',
    () {
      final plan = recipe('gateway-versus-same-lan').plan;
      expect(between(plan, 'PC1', 'PC3').reachable, isTrue);
      final v = between(plan, 'PC1', 'PC2');
      expect(v.reachable, isFalse);
      expect(v.ladder.last.check, 'Gateway');
      expect(v.ladder.last.detail, contains('192.168.199.1'));
    },
  );

  test('a copied cable cannot occupy another port that is already in use', () {
    final plan = recipe('port-occupancy').plan;
    final broken = plan.copyWith(
      links: [
        for (final link in plan.links)
          if (link.b == 'PC3')
            const NetLink(
              a: 'SW1',
              aIf: 'f0/2',
              b: 'PC3',
              bIf: 'f0',
              exactPorts: true,
            )
          else
            link,
      ],
    );
    final blockers = PtHardwareCheck.inspect(
      broken,
    ).where((b) => b.blocking).map((b) => b.message);
    expect(
      blockers,
      anyElement(contains('SW1 f0/2 already carries another cable')),
    );
    expect(PtHardwareCheck.inspect(plan).where((b) => b.blocking), isEmpty);
  });

  test(
    'HSRP participants share the expected gateway without claiming an elected active router',
    () {
      final lab = recipe('hsrp-address-vs-physical');
      final routes = between(lab.plan, 'PC1', 'PC2');
      expect(
        routes.ladder.firstWhere((s) => s.check == 'Gateway').detail,
        contains('192.168.81.1'),
      );
      for (final (router, priority) in [('R1', 110), ('R3', 100)]) {
        final report = output(
          cli(lab, router, privileged: true),
          'show standby',
        );
        expect(report, contains('Virtual IP address is 192.168.81.1'));
        expect(report, contains('Priority $priority'));
        expect(report, isNot(contains('State is Active')));
      }
    },
  );

  test(
    'filtering the MAC table by VLAN 20 only returns those physical ports',
    () {
      final sw = cli(recipe('mac-vlan-scope'), 'SW1', privileged: true);
      final rows = output(
        sw,
        'show mac address-table vlan 20',
      ).split('\n').where((l) => l.contains('DYNAMIC')).toList();
      expect(rows, hasLength(2));
      expect(rows.every((l) => l.trimLeft().startsWith('20')), isTrue);
      final text = rows.join('\n').toLowerCase();
      expect(text, matches(RegExp(r'fa?0/2\b')));
      expect(text, matches(RegExp(r'fa?0/4\b')));
      expect(text, isNot(matches(RegExp(r'fa?0/[13]\b'))));
    },
  );

  test('reload drops the unsaved name but restores the startup name', () {
    final sw = cli(recipe('startup-restore'), 'SW1', privileged: true);
    expect(output(sw, 'show startup-config'), contains('not present'));
    for (final command in [
      'configure terminal',
      'hostname LAB-SAVED',
      'end',
      'copy running-config startup-config',
      'configure terminal',
      'hostname LAB-TEMP',
      'end',
    ]) {
      sw.handle(command);
    }
    expect(output(sw, 'show running-config'), contains('LAB-TEMP'));
    expect(output(sw, 'show startup-config'), contains('LAB-SAVED'));
    expect(output(sw, 'reload'), contains('Reload simulated'));
    sw.handle('enable');
    expect(output(sw, 'show running-config'), contains('LAB-SAVED'));
    expect(output(sw, 'show running-config'), isNot(contains('LAB-TEMP')));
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
