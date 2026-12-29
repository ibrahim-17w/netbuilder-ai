import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/linked_trunk_evidence.dart';

String _cap(
  String host,
  String port, {
  String allowed = '1-40',
  String active = '20',
  String forwarding = '20',
  String? native = '1',
  String extra = '',
}) => [
  '$host#show interfaces trunk',
  if (native != null) ...[
    'Port Mode Encapsulation Status Native vlan',
    '$port on 802.1q trunking $native',
  ],
  'Port Vlans allowed on trunk',
  '$port $allowed',
  'Port Vlans allowed and active in management domain',
  '$port $active',
  'Port Vlans in spanning tree forwarding state and not pruned',
  '$port $forwarding',
  if (extra.isNotEmpty) extra,
].join('\n');

const link = 'Link: SW-A Gi0/1 <-> SW-B Gi0/7';
String _ask(
  String q,
  String a,
  String b, {
  String topology = link,
  bool ar = false,
}) => LinkedTrunkEvidence.reply('$q\n$topology\n$a\n$b', arabic: ar)!;
void main() {
  final a = _cap('SW-A', 'Gi0/1');
  final b = _cap('SW-B', 'GigabitEthernet0/7');
  test('unrelated single-switch capture is not claimed', () {
    expect(
      LinkedTrunkEvidence.reply('VLAN 20\n$link\n$a', arabic: false),
      isNull,
    );
  });
  test('opposite named ports matched by host, never paste order', () {
    final msg = _ask(
      'Compare VLAN 20',
      _cap('SW-B', 'Gi0/7', allowed: '30', active: '30', forwarding: '30'),
      a,
    );
    expect(msg, contains('SW-A Gi0/1: forwarding and not pruned'));
    expect(msg, contains('SW-B Gi0/7: not allowed'));
    expect(msg, contains('SW-B show running-config interface Gi0/7'));
  });
  test('discriminates inactive and active but not forwarding', () {
    final msg = _ask(
      'VLAN 20',
      _cap('SW-A', 'Gi0/1', active: 'none', forwarding: 'none'),
      _cap('SW-B', 'Gi0/7', forwarding: 'none'),
    );
    expect(msg, contains('SW-A Gi0/1: allowed but inactive'));
    expect(
      msg,
      contains('SW-B Gi0/7: active, but not listed as forwarding/not pruned'),
    );
    expect(msg, contains('SW-A show vlan id 20'));
    expect(msg, contains('SW-B show spanning-tree vlan 20'));
  });
  test('does not confuse native disagreement with tagged VLAN state', () {
    final msg = _ask('Compare VLAN 20', a, _cap('SW-B', 'Gi0/7', native: '99'));
    expect(msg, contains('SW-A Gi0/1 reports 1; SW-B Gi0/7 reports 99'));
    expect(msg, contains('Both ports list VLAN 20 as forwarding'));
    expect(msg, contains('does not prove end-to-end delivery'));
  });
  test('calls out when disagreement applies to the selected VLAN', () {
    final msg = _ask('Compare VLAN 20', _cap('SW-A', 'Gi0/1', native: '20'), b);
    expect(msg, contains('VLAN 20 is native only on SW-A Gi0/1'));
    expect(msg, contains('verify native tagging at both endpoints'));
    expect(msg, contains('Both ports list VLAN 20 as forwarding'));
    final unrelated = _ask(
      'Compare VLAN 20',
      a,
      _cap('SW-B', 'Gi0/7', native: '99'),
    );
    expect(unrelated, isNot(contains('VLAN 20 is native only')));
  });
  test('native-only query and status-only captures', () {
    String state(String device, int vid) =>
        '$device#show interfaces trunk\nPort Mode Encapsulation Status Native vlan\nGi0/1 on 802.1q trunking $vid';
    final msg = _ask(
      'Compare native VLAN',
      state('SW-A', 1),
      state('SW-B', 100),
      topology: 'SW-A Gi0/1 is connected to SW-B Gi0/1',
    );
    expect(msg, contains('Native VLAN mismatch'));
    expect(msg, contains('Name one VLAN'));
    expect(msg, isNot(contains('Both ports list')));
  });
  test('scope guard: missing, conflicting, or same-device mapping', () {
    for (final topology in [
      '',
      'SW-A Gi0/1 <-> SW-X Gi0/7',
      'SW-A Gi0/1 <-> SW-A Gi0/7',
      '$link\n$link',
    ]) {
      final msg = _ask('VLAN 20', a, b, topology: topology);
      expect(msg, contains('one explicit link'));
      expect(msg, isNot(contains('as forwarding')));
    }
    expect(_ask('VLAN 20', a, '$a\n$b'), contains('one explicit link'));
  });
  test(
    'incomplete sections, wrong port or inconsistent sections cannot support a joint conclusion',
    () {
      for (final malformed in [
        _cap('SW-B', 'Gi0/1'),
        _cap('SW-B', 'Gi0/7', active: 'none'),
        b.replaceFirst('Port Vlans allowed on trunk', 'Port What'),
      ]) {
        final msg = _ask('VLAN 20', a, malformed);
        expect(msg, contains('Cannot compare VLAN 20'));
        expect(msg, isNot(contains('Both ports list')));
      }
    },
  );
  test('missing native rows never substitute the default VLAN', () {
    final msg = _ask('VLAN 20', a, _cap('SW-B', 'Gi0/7', native: null));
    expect(msg, contains('Native VLAN comparison unavailable'));
    expect(msg, contains('Both ports list VLAN 20 as forwarding'));
  });
  test('explicit competing or invalid VLAN choices request clarification', () {
    for (final query in [
      'VLAN 20 and VLAN 21',
      'VLAN 4095',
      'VLAN 0',
      'VLAN 20,30',
      'VLANs 20\u201330',
      'VLAN 20 and 30',
      'VLAN 123456',
      'VLAN 987654321987654321987654321',
    ]) {
      expect(_ask(query, a, b), contains('Specify one VLAN'));
    }
  });
  test('accepts Markdown quotes, Arabic-Indic selector and Arabic output', () {
    final msg = LinkedTrunkEvidence.reply(
      'قارن VLAN ٢٠\n$link\n$a\n$b'.split('\n').map((s) => '> $s').join('\n'),
      arabic: true,
    )!;
    expect(msg, contains('VLAN 20'));
    expect(msg, contains('كلا المنفذين'));
    expect(msg, isNot(contains('Both ports')));
  });
  test('never edits for pasted write requests', () {
    expect(
      _ask('Please allow VLAN 20 on the trunk.', a, b),
      contains('No command was sent'),
    );
  });
  test('different names for the same Port-channel', () {
    final msg = _ask(
      'VLAN 20',
      _cap('SW-A', 'Port-channel1'),
      _cap('SW-B', 'Po4'),
      topology: 'SW-A Po1 <-> SW-B Port-channel4',
    );
    expect(msg, contains('Both ports list VLAN 20 as forwarding'));
    expect(msg, contains('both named ports report 1'));
  });
  test('does not borrow rows from an unrelated intervening command', () {
    final msg = _ask(
      'VLAN 20',
      a,
      'SW-B#show interfaces trunk\nSW-B#show other\n${b.split('\n').skip(1).join('\n')}',
    );
    expect(msg, contains('Cannot compare VLAN 20'));
  });
}
