import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/offline_service_checks.dart';
import 'package:net_builder/widgets/offline_lab_dialog.dart';

const lab = NetworkIntent(
  projectName: 'Service lab',
  nodes: [
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
    NetNode(
      name: 'Server',
      type: 'server',
      services: ['dns', 'http'],
      serviceRules: {
        'dns': {
          'records': [
            {'name': 'lab.example', 'address': '192.0.2.3'},
          ],
        },
      },
    ),
  ],
  links: [NetLink(a: 'PC1', aIf: 'f0', b: 'Server', bIf: 'f0')],
  addressing: [
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.0.2.2/24'),
    InterfaceAddr(node: 'Server', iface: 'f0', ipCidr: '192.0.2.3/24'),
  ],
);

void main() {
  test('ping never creates DHCP or HTTP evidence, explicit DNS is modeled', () {
    OfflineServiceResult check(OfflineService s) => checkOfflineService(
      plan: lab,
      source: 'PC1',
      target: 'Server',
      service: s,
      record: 'lab.example.',
    );
    expect(check(OfflineService.dhcp).evidence, OfflineEvidence.unknown);
    expect(check(OfflineService.http).evidence, OfflineEvidence.unknown);
    expect(check(OfflineService.dns).evidence, OfflineEvidence.modeled);
    final comparison = replayOfflineLinkLoss(
      plan: lab,
      from: 'PC1',
      to: 'Server',
      linkIndex: 0,
    );
    expect(comparison.baseline.reachable, isTrue);
    expect(comparison.replay.reachable, isFalse);
    expect(lab.links, hasLength(1));
  });

  test('timeout or absent link is not evidence of an isolation policy', () {
    OfflineServiceResult check(NetworkIntent plan) => checkOfflineService(
      plan: plan,
      source: 'pc1',
      target: 'Server',
      service: OfflineService.isolation,
    );
    expect(check(lab).evidence, OfflineEvidence.absent);
    final disconnected = check(lab.copyWith(links: const []));
    expect(disconnected.evidence, OfflineEvidence.unknown);
    expect(disconnected.detail, contains('not proof of isolation'));
  });

  test('named DNS evidence answers the exact IPv4 expectation, not HTTP', () {
    OfflineServiceResult check(String address) => checkOfflineService(
      plan: lab,
      source: 'pc1',
      target: 'server',
      service: OfflineService.dns,
      record: 'Lab.Example.',
      expectedAddress: address,
    );
    expect(check('192.0.2.3').evidence, OfflineEvidence.modeled);
    expect(check('192.0.2.4').evidence, OfflineEvidence.absent);
    expect(check('300.0.0.1').evidence, OfflineEvidence.unknown);
    expect(check('192.0.2.3').detail, contains('HTTP service were not tested'));
  });

  testWidgets(
    'offline link replay displays both outcomes without mutating plan',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: OfflineLabDialog(
            plan: lab,
            from: 'PC1',
            to: 'Server',
            linkReplay: true,
          ),
        ),
      );
      await tester.tap(find.text('Compare paths'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Baseline: Reachable'), findsOneWidget);
      expect(
        find.textContaining('Without selected link: Not reachable'),
        findsOneWidget,
      );
      expect(lab.links, hasLength(1));
    },
  );

  testWidgets('offline service check labels an unobserved lease unknown', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OfflineLabDialog(
          plan: lab,
          from: 'PC1',
          to: 'Server',
          linkReplay: false,
        ),
      ),
    );
    await tester.tap(find.text('Check evidence'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unknown / not modeled'), findsOneWidget);
  });
}
