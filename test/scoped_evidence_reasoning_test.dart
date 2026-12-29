import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/scoped_evidence_reasoning.dart';

const _time = '2026-12-29T12:00:00Z';
const _scope =
    'Evidence review: xid=0x41 chaddr=02:00:00:00:00:41 relay=R1 giaddr=192.0.2.1 server=DHCP1 server-ip=198.51.100.5 return=R2 vlan=41 vrf=USERS link=SW1:Gi0/1,SW2:Gi0/2 at=$_time';
const _p = 'xid=0x41 chaddr=02:00:00:00:00:41';
const _offer =
    'OFFER $_p giaddr=192.0.2.1 server-id=198.51.100.5 yiaddr=192.0.2.88';
String block(
  String id,
  String kind,
  String device,
  String body, {
  String vrf = 'USERS',
  String time = _time,
  String platform = 'ios',
  int vlan = 41,
}) =>
    'Evidence $id: $kind device=$device vlan=$vlan vrf=$vrf at=$time platform=$platform version=15.2(7)E\n$body';

String relay({bool arrived = false}) =>
    '''
DHCPv4 client-link vlan41:
DISCOVER $_p giaddr=0.0.0.0
${arrived ? _offer : ''}
DHCPv4 server-link uplink:
DISCOVER $_p giaddr=192.0.2.1
$_offer
''';

const _pool = '''
DHCP capacity: 192.0.2.0/24
Pool: 192.0.2.68-192.0.2.100
Exclusions: none
Bindings: 192.0.2.68-192.0.2.77
Conflicts: 192.0.2.78
Demand: 20
Inventory: same-time
Relay address: 192.0.2.1
Selection: giaddr-only
''';

String trunk({String forward = 'none', String native = '1'}) =>
    '''
VLAN 41
Link: SW1 Gi0/1 <-> SW2 Gi0/2
SW1#show interfaces trunk
Port Mode Encapsulation Status Native vlan
Gi0/1 on 802.1q trunking 1
Port Vlans allowed on trunk
Gi0/1 41
Port Vlans allowed and active in management domain
Gi0/1 41
Port Vlans in spanning tree forwarding state and not pruned
Gi0/1 41
SW2#show interfaces trunk
Port Mode Encapsulation Status Native vlan
Gi0/2 on 802.1q trunking $native
Port Vlans allowed on trunk
Gi0/2 41
Port Vlans allowed and active in management domain
Gi0/2 41
Port Vlans in spanning tree forwarding state and not pruned
Gi0/2 $forward
''';

const _returnBody = '''
Flow VRF USERS: R1 192.0.2.1 -> R2 198.51.100.5
R1#show ip route vrf USERS 198.51.100.5
Routing Table: USERS
Routing entry for 198.51.100.0/24
 Known via "static", distance 1, metric 0
 Routing Descriptor Blocks:
   * 203.0.113.44
R2#show ip route vrf USERS 192.0.2.1
Routing Table: USERS
% Network not in table
''';

String ask(List<String> parts, {bool arabic = false}) =>
    ScopedEvidenceReasoning.reply(
      [_scope, ...parts].join('\n'),
      arabic: arabic,
    )!;

void main() {
  test(
    'composes four independent layers without claiming traffic delivery',
    () {
      final raw = [
        _scope,
        block('r', 'relay', 'R1', relay()),
        block('p', 'pool', 'DHCP1', _pool, platform: 'other'),
        block('t', 'trunk', 'SW1', trunk()),
        block('u', 'return', 'R2', _returnBody),
      ].join('\n');
      final result = OfflineAssistantService.reply(
        rawText: raw,
        normalized: raw,
        target: 'packet-tracer',
      );
      expect(result.readOnlyDiagnostics, isTrue);
      expect(result.repairedPlan, isNull);
      expect(result.text, contains('22 free / 33 eligible'));
      expect(result.text, contains('does not list VLAN 41'));
      expect(result.text, contains('[dhcp.offer-to-relay-route; r, u]'));
      expect(result.text, contains('[dhcp.vlan-return-obstacle; r, t]'));
      expect(result.text, contains('[dhcp.capacity-vs-delivery; r, p]'));
      expect(
        result.text,
        contains('not proof the captured packet was dropped'),
      );
    },
  );
  test(
    'wrong device, VRF, VLAN, wrong owner and stale/future cannot be joined',
    () {
      final s = ask([
        block('r', 'relay', 'R1', relay()),
        block('w1', 'pool', 'DHCP2', _pool),
        block('w2', 'return', 'R2', _returnBody, vrf: 'users'),
        block('w3', 'trunk', 'SW1', trunk(), vlan: 42),
        block('w4', 'return', 'R2', _returnBody, time: '2026-12-29T11:57:59Z'),
        block('w5', 'return', 'R2', _returnBody, time: '2026-12-29T12:00:01Z'),
      ]);
      for (final id in ['w1', 'w2', 'w3', 'w4', 'w5']) {
        expect(
          s,
          contains('[$id] Different device, VLAN, VRF or capture window'),
        );
      }
      expect(s, isNot(contains('dhcp.offer-to-relay-route')));
    },
  );
  test(
    'inner payload must match transaction, route destination and exact trunk ports',
    () {
      final s = ask([
        block('r', 'relay', 'R1', relay().replaceAll(':41', ':42')),
        block(
          'u',
          'return',
          'R2',
          _returnBody.replaceAll('192.0.2.1', '192.0.2.2'),
        ),
        block('t', 'trunk', 'SW1', trunk().replaceAll('Gi0/2', 'Gi0/8')),
      ]);
      expect(s, contains('[r] Need one matching client/xid'));
      expect(s, contains('[u] Need the exact VRF lookups'));
      expect(s, contains('[t] Need both declared trunk ports'));
      expect(s, contains('None scoped tightly enough'));
    },
  );
  test('already matched client OFFER defeats an offer-loss deduction', () {
    final s = ask([
      block('r', 'relay', 'R1', relay(arrived: true)),
      block('u', 'return', 'R2', _returnBody),
      block('t', 'trunk', 'SW1', trunk()),
    ]);
    expect(s, contains('dhcp.client-offer-not-lease'));
    expect(s, isNot(contains('dhcp.offer-to-relay-route')));
    expect(s, isNot(contains('dhcp.vlan-return-obstacle')));
    expect(s, contains('An ACK alone does not prove'));
  });
  test(
    'expected-only pool and same-scope duplicate captures are unconsumed',
    () {
      final s = ask([
        block('r', 'relay', 'R1', relay()),
        block(
          'p',
          'pool',
          'DHCP1',
          _pool.replaceFirst('giaddr-only', 'unknown'),
        ),
        block('u', 'return', 'R2', _returnBody),
        block('u2', 'return', 'R2', _returnBody),
      ]);
      expect(s, contains('[p] Need matching giaddr-only selection'));
      expect(s, contains('[u2] More than one eligible block'));
      expect(s, isNot(contains('dhcp.offer-to-relay-route')));
      expect(s, isNot(contains('dhcp.capacity-vs-delivery')));
    },
  );
  test(
    'native exception and unverified platform remain visible, not asserted',
    () {
      final s = ask([
        block('t', 'trunk', 'SW1', trunk(forward: '41', native: '41')),
        block('u', 'return', 'R2', _returnBody, platform: 'other'),
        block('m', 'dns', 'R1', 'unrelated packet names'),
      ]);
      expect(s, contains('Native tagging remains unverified'));
      expect(s, contains('[u] This platform/output combination'));
      expect(s, contains('[m] Unsupported evidence kind'));
      expect(s, contains('No cross-layer conclusion'));
      final ar = ask([block('r', 'relay', 'R1', relay())], arabic: true);
      expect(ar, contains('حقائق من الأدلة'));
      expect(ar, contains('لم يُرسل أي طلب'));
    },
  );
  test(
    'unscoped input falls through and a malformed explicit request gets its guide',
    () {
      expect(
        ScopedEvidenceReasoning.reply('Does my VLAN need DHCP?', arabic: false),
        isNull,
      );
      expect(
        ScopedEvidenceReasoning.reply('Evidence review:', arabic: false),
        contains('Use Evidence review:'),
      );
    },
  );
}
