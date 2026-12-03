import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/plan_operation.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';
import 'package:net_builder/services/validator_service.dart';

import 'fixtures.dart';

void main() {
  test('A15 the coordinator uses the stable total-reduction policy', () {
    const brief = '2 routers, 2 switches, 10 PCs, 2 servers';
    const request = 'make it 5 PCs';
    final base = NetworkIntent.parseSimple('P1', brief);
    final legacy = NetworkIntent.followUp(
      previous: base,
      previousBrief: brief,
      brief: request,
      parsed: NetworkIntent.parseSimple('chat', request),
      project: 'chat',
    );

    final outcome = RequestCoordinator.coordinate(
      text: request,
      turnId: 'turn-15',
      conversationId: 'P1',
      projectId: 'P1',
      target: 'gns3',
      base: base,
      legacyCandidate: legacy.plan,
      legacyBrief: request,
    );

    expect(
      outcome.isBlocked,
      isFalse,
      reason: outcome.interpretation.issues
          .map((issue) => '${issue.code}: ${issue.message}')
          .join('\n'),
    );
    expect(
      outcome.candidate!.nodes
          .where((node) => node.type == 'pc')
          .map((node) => node.name),
      ['PC1', 'PC2', 'PC3', 'PC4', 'PC5'],
    );
    expect(
      outcome.changeSet?.operations.single.kind,
      PlanOperationKind.setDeviceCount,
    );
    expect(base.nodes.where((node) => node.type == 'pc'), hasLength(10));
  });

  test('A36 Arabic site edit keeps HQ intact and edits only branch two', () {
    final original = basePlan();
    final base = original.copyWith(
      nodes: [
        for (final node in original.nodes)
          NetNode(
            name: node.name,
            type: node.type,
            model: node.model,
            exactModel: node.exactModel,
            modules: node.modules,
            mgmtIp: node.mgmtIp,
            siteId:
                node.name == 'R1' ||
                    node.name == 'SW1' ||
                    node.name == 'SRV1' ||
                    (node.name.startsWith('PC') &&
                        (int.tryParse(node.name.substring(2)) ?? 99) <= 5)
                ? 'hq'
                : 'branch#2',
            services: node.services,
            serviceRules: node.serviceRules,
          ),
      ],
    );
    const request = 'ضيف ٣ PCs عالفرع التاني وخلي HQ متل ما هو';

    final outcome = RequestCoordinator.coordinate(
      text: request,
      turnId: 'turn-36',
      conversationId: 'P1',
      projectId: 'P1',
      target: 'gns3',
      base: base,
      legacyCandidate: null,
      legacyBrief: request,
    );

    expect(
      outcome.isBlocked,
      isFalse,
      reason: outcome.interpretation.issues
          .map((issue) => '${issue.code}: ${issue.message}')
          .join('\n'),
    );
    final added = outcome.candidate!.nodes
        .where((node) => ['PC11', 'PC12', 'PC13'].contains(node.name))
        .toList();
    expect(added, hasLength(3));
    expect(added.every((node) => node.siteId == 'branch#2'), isTrue);
    expect(
      outcome.candidate!.nodes
          .where((node) => node.siteId == 'hq')
          .map((node) => node.toJson()),
      base.nodes
          .where((node) => node.siteId == 'hq')
          .map((node) => node.toJson()),
    );
    expect(
      outcome.candidate!.addressing.where(
        (row) => added.any((node) => node.name == row.node),
      ),
      hasLength(3),
    );
    expect(base.nodes, hasLength(original.nodes.length));
  });

  test(
    'A41 coordinator assigns services to the named and unique other server',
    () {
      final original = NetworkIntent.parseSimple(
        'P1',
        '2 routers, 2 switches, 10 PCs, 2 servers',
      );
      final base = original.copyWith(
        nodes: [
          for (final node in original.nodes)
            if (node.type == 'server')
              NetNode(
                name: node.name,
                type: node.type,
                model: node.model,
                exactModel: node.exactModel,
                modules: node.modules,
              )
            else
              node,
        ],
      );
      const request = 'make SRV1 DHCP and another server DNS';
      final parsed = NetworkIntent.parseSimple('P1', request);
      final legacy = NetworkIntent.followUp(
        previous: base,
        previousBrief: '2 routers, 2 switches, 10 PCs, 2 servers',
        brief: request,
        parsed: parsed,
        project: 'P1',
      );
      final outcome = RequestCoordinator.coordinate(
        text: request,
        turnId: 'turn-41',
        conversationId: 'P1',
        projectId: 'P1',
        target: 'gns3',
        base: base,
        legacyCandidate: legacy.plan,
        legacyBrief: request,
      );

      expect(
        outcome.isBlocked,
        isFalse,
        reason:
            '${outcome.interpretation.issues.map((issue) => '${issue.code}: ${issue.message}').join('\n')}\nlegacy: ${legacy.plan.toPlannerJson()}',
      );
      expect(outcome.disposition.name, 'commit');
      expect(
        outcome.candidate!.nodes
            .where((node) => node.type == 'server')
            .map((node) => node.name),
        ['SRV1', 'SRV2'],
      );
      expect(_node(outcome.candidate!, 'SRV1').services, ['dhcp']);
      expect(_node(outcome.candidate!, 'SRV2').services, ['dns']);
      expect(
        base.nodes
            .where((node) => node.type == 'server')
            .every((node) => node.services.isEmpty),
        isTrue,
      );
    },
  );

  test('A42 coordinator applies a grounded rename as one candidate', () {
    final base = basePlan();
    const request = 'rename R1 to Edge1';

    final outcome = RequestCoordinator.coordinate(
      text: request,
      turnId: 'turn-42',
      conversationId: 'P1',
      projectId: 'P1',
      target: 'gns3',
      base: base,
      legacyCandidate: null,
      legacyBrief: request,
    );

    expect(
      outcome.isBlocked,
      isFalse,
      reason: '${outcome.interpretation.issues}',
    );
    expect(outcome.disposition.name, 'commit');
    expect(
      outcome.changeSet!.operations.single.kind,
      PlanOperationKind.renameDevice,
    );
    expect(
      outcome.candidate!.nodes.any((node) => node.name == 'Edge1'),
      isTrue,
    );
    expect(
      outcome.candidate!.links.where(
        (link) => link.a == 'Edge1' || link.b == 'Edge1',
      ),
      hasLength(2),
    );
    expect(
      outcome.candidate!.addressing.where((row) => row.node == 'Edge1'),
      hasLength(2),
    );
  });

  group('an edit keeps the lab it was said about', () {
    const brief = '2 routers, 2 switches, 10 PCs; use static routing';
    RequestCoordinatorOutcome edit(NetworkIntent base, String text) {
      final legacy = NetworkIntent.followUp(
        previous: base,
        previousBrief: brief,
        brief: text,
        parsed: NetworkIntent.parseSimple('P1', text),
        project: 'P1',
      );
      return RequestCoordinator.coordinate(
        text: text,
        turnId: 'turn-edit-${text.hashCode}',
        conversationId: 'P1',
        projectId: 'P1',
        target: 'packet-tracer',
        base: base,
        legacyCandidate: legacy.plan,
        legacyBrief: legacy.brief,
        baseBrief: brief,
      );
    }

    test('growing a count commits instead of holding the turn', () {
      final base = NetworkIntent.parseSimple('P1', brief);
      final outcome = edit(base, 'make it 30 PCs');

      expect(
        outcome.isBlocked,
        isFalse,
        reason: outcome.interpretation.issues
            .map((issue) => '${issue.code}: ${issue.message}')
            .join('\n'),
      );
      final candidate = outcome.candidate!;
      expect(candidate.nodes.where((node) => node.type == 'pc'), hasLength(30));
      for (final type in const ['router', 'switch', 'server']) {
        expect(
          candidate.nodes.where((node) => node.type == type).length,
          base.nodes.where((node) => node.type == type).length,
          reason: 'the edit never mentioned the ${type}s',
        );
      }
    });

    test('"remove 2 pcs" subtracts and keeps everything else', () {
      final base = basePlan();
      final outcome = edit(base, 'remove 2 pcs');

      expect(outcome.isBlocked, isFalse);
      final candidate = outcome.candidate!;
      expect(candidate.nodes.where((node) => node.type == 'pc'), hasLength(8));
      for (final type in const ['router', 'switch', 'server']) {
        expect(
          candidate.nodes.where((node) => node.type == type).length,
          base.nodes.where((node) => node.type == type).length,
          reason: 'removing PCs is not removing the ${type}s',
        );
      }
      expect(candidate.routing, base.routing);
    });
  });

  test('A50 coordinator holds a printer addition when SRV9 is unresolved', () {
    final base = basePlan();
    const request = 'add a printer and change only SRV9 to DNS';

    final outcome = RequestCoordinator.coordinate(
      text: request,
      turnId: 'turn-50',
      conversationId: 'P1',
      projectId: 'P1',
      target: 'gns3',
      base: base,
      legacyCandidate: null,
      legacyBrief: request,
    );

    expect(outcome.isBlocked, isTrue);
    expect(outcome.candidate, isNull);
    expect(outcome.changeSet, isNull);
    expect(
      outcome.interpretation.operations.map((operation) => operation.kind),
      containsAll([
        PlanOperationKind.addDevices,
        PlanOperationKind.assignService,
      ]),
    );
    expect(base.nodes.any((node) => node.type == 'printer'), isFalse);
    expect(base.nodes.where((node) => node.type == 'server'), hasLength(2));
  });

  group('expanding an imported L2 .pkt plan', () {
    const base = NetworkIntent(
      projectName: 'labs-campus-vlan-build-topology',
      routing: 'static',
      planningSource: 'packet-tracer-import',
      nodes: [
        NetNode(
          name: 'SW1',
          type: 'switch',
          model: '2960-24TT',
          exactModel: true,
        ),
        NetNode(
          name: 'PC-STAFF-1',
          type: 'pc',
          model: 'PC-PT',
          exactModel: true,
        ),
        NetNode(
          name: 'PC-GUEST-1',
          type: 'pc',
          model: 'PC-PT',
          exactModel: true,
        ),
        NetNode(
          name: 'SW2',
          type: 'switch',
          model: '2960-24TT',
          exactModel: true,
        ),
        NetNode(
          name: 'PC-STAFF-2',
          type: 'pc',
          model: 'PC-PT',
          exactModel: true,
        ),
        NetNode(
          name: 'PC-GUEST-2',
          type: 'pc',
          model: 'PC-PT',
          exactModel: true,
        ),
      ],
      links: [
        NetLink(
          a: 'SW1',
          aIf: 'FastEthernet0/24',
          b: 'SW2',
          bIf: 'FastEthernet0/24',
        ),
        NetLink(
          a: 'SW1',
          aIf: 'FastEthernet0/1',
          b: 'PC-STAFF-1',
          bIf: 'FastEthernet0',
        ),
        NetLink(
          a: 'SW1',
          aIf: 'FastEthernet0/2',
          b: 'PC-GUEST-1',
          bIf: 'FastEthernet0',
        ),
        NetLink(
          a: 'SW2',
          aIf: 'FastEthernet0/1',
          b: 'PC-STAFF-2',
          bIf: 'FastEthernet0',
        ),
        NetLink(
          a: 'SW2',
          aIf: 'FastEthernet0/2',
          b: 'PC-GUEST-2',
          bIf: 'FastEthernet0',
        ),
      ],
    );
    const baseBrief = 'the file labs-campus-vlan-build-topology.pkt';

    test(
      'multi-device plus AAA/DHCP/HTTP service rebuild commits a valid plan',
      () {
        const request =
            'make it 20 pc and 2 switches and 3 routers and an AAA server '
            'name admina password secret123 and dhcp server and http server';
        final parsed = NetworkIntent.parseSimple('chat', request);
        final legacy = NetworkIntent.followUp(
          previous: base,
          previousBrief: baseBrief,
          brief: request,
          parsed: parsed,
          project: 'chat',
        );
        final outcome = RequestCoordinator.coordinate(
          text: request,
          turnId: 'turn-import-full',
          conversationId: 'default',
          projectId: 'default',
          target: 'packet-tracer',
          base: base,
          legacyCandidate: legacy.plan,
          legacyBrief: legacy.brief,
          baseBrief: baseBrief,
        );

        expect(
          outcome.isBlocked,
          isFalse,
          reason: outcome.interpretation.issues
              .map((issue) => '${issue.code}: ${issue.message}')
              .join('\n'),
        );
        final candidate = outcome.candidate!;
        expect(candidate.nodes.where((n) => n.type == 'pc'), hasLength(20));
        expect(candidate.nodes.where((n) => n.type == 'switch'), hasLength(2));
        expect(candidate.nodes.where((n) => n.type == 'router'), hasLength(3));
        expect(candidate.security.aaa, isTrue);
        expect(candidate.security.aaaUsername, 'admina');
        expect(candidate.security.aaaAccountPassword, 'secret123');
        expect(candidate.nodes.any((n) => n.services.contains('dhcp')), isTrue);
        expect(candidate.nodes.any((n) => n.services.contains('http')), isTrue);
        final blocking = ValidatorService.validate(
          candidate,
          target: 'packet-tracer',
        ).where((finding) => finding.blocks);
        expect(blocking, isEmpty);
      },
    );

    test(
      'pure device count expansion pins unchanged switches in tally and commits',
      () {
        const request = 'make it 20 pc and 2 switches and 3 routers';
        final parsed = NetworkIntent.parseSimple('chat', request);
        final legacy = NetworkIntent.followUp(
          previous: base,
          previousBrief: baseBrief,
          brief: request,
          parsed: parsed,
          project: 'chat',
        );
        final outcome = RequestCoordinator.coordinate(
          text: request,
          turnId: 'turn-import-counts',
          conversationId: 'default',
          projectId: 'default',
          target: 'packet-tracer',
          base: base,
          legacyCandidate: legacy.plan,
          legacyBrief: legacy.brief,
          baseBrief: baseBrief,
        );

        expect(
          outcome.isBlocked,
          isFalse,
          reason: outcome.interpretation.issues
              .map((issue) => '${issue.code}: ${issue.message}')
              .join('\n'),
        );
        final candidate = outcome.candidate!;
        expect(candidate.nodes.where((n) => n.type == 'pc'), hasLength(20));
        expect(candidate.nodes.where((n) => n.type == 'switch'), hasLength(2));
        expect(candidate.nodes.where((n) => n.type == 'router'), hasLength(3));
      },
    );
  });
}

NetNode _node(NetworkIntent plan, String name) =>
    plan.nodes.singleWhere((node) => node.name == name);
