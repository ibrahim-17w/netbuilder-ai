import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/pkt/pkt_config_diff.dart';
import 'package:net_builder/widgets/chat_action_card.dart';

void main() {
  test(
    'PktConfigDiff separates additions, no-removals, host/server ops, and redacts secrets',
    () {
      final diffs = PktConfigDiff.preview([
        {
          'device': 'R1',
          'fix_cli': [
            'no shutdown',
            'no ip domain-lookup',
            'username admin secret SuperSecret99!',
            'ip nat inside',
          ],
        },
        {
          'device': 'PC1',
          'host_port': {
            'interface': 'FastEthernet0',
            'ip': '192.168.10.10',
            'mask': '255.255.255.0',
            'gateway': '192.168.10.1',
          },
        },
        {
          'device': 'SRV1',
          'server_service': {
            'service': 'dhcp',
            'poolName': 'LAN_POOL',
            'startIp': '192.168.10.50',
            'gateway': '192.168.10.1',
          },
        },
      ]);

      expect(diffs, hasLength(3));
      final r1 = diffs[0];
      expect(r1.device, 'R1');
      expect(r1.removals, contains('no ip domain-lookup'));
      expect(r1.additions, contains('ip nat inside'));
      expect(r1.additions.join('\n'), isNot(contains('SuperSecret99!')));

      final pc1 = diffs[1];
      expect(
        pc1.additions,
        contains(
          'interface FastEthernet0: ip address 192.168.10.10 255.255.255.0',
        ),
      );
      expect(pc1.additions, contains('default-gateway 192.168.10.1'));

      final srv1 = diffs[2];
      expect(srv1.additions.single, contains('service dhcp pool=LAN_POOL'));
    },
  );

  testWidgets(
    'ChatActionCard renders collapsible CLI diff preview for pkt_fix',
    (tester) async {
      final action = ChatAction(
        kind: 'pkt_fix',
        summary: 'Enable OSPF on R1',
        payload: {
          'path': 'lab.pkt',
          'name': 'lab.pkt',
          'fixes': [
            {
              'device': 'R1',
              'fix_cli': ['router ospf 1', 'no shutdown'],
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatActionCard(
              action: action,
              done: false,
              busy: false,
              target: 'packet-tracer',
              currentPlan: null,
              ptInstalled: false,
              blockReason: null,
              expiredBuildCard: false,
              chooseDesignFirst: false,
              repairWouldHelp: false,
              blockingFindings: const [],
              onApprove: () {},
              onChooseDesign: () {},
              onFixPlan: () {},
              onShowBlockers: () {},
              onApplyFindingFix: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Preview CLI diff (1 device)'), findsOneWidget);
      await tester.tap(find.text('Preview CLI diff (1 device)'));
      await tester.pumpAndSettle();

      expect(find.text('+ router ospf 1'), findsOneWidget);
      expect(find.text('- no shutdown'), findsOneWidget);
    },
  );
}
