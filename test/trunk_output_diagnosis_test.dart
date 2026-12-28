import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/trunk_output_diagnosis.dart';

const allowed = 'Port        Vlans allowed on trunk';
const active = 'Port        Vlans allowed and active in management domain';
const forwarding =
    'Port        Vlans in spanning tree forwarding state and not pruned';

String capture(
  String a,
  String b,
  String c, {
  bool peers = false,
  String status = 'trunking',
}) => [
  'Lab-SW1#show interfaces trunk',
  'Port        Mode         Encapsulation  Status        Native vlan',
  'Gi0/1       on           802.1q         $status      1',
  if (peers) 'Gi0/2 on 802.1q trunking 1',
  '',
  allowed,
  'Gi0/1 $a',
  if (peers) 'Gi0/2 all',
  '',
  active,
  'GigabitEthernet0/1 $b',
  if (peers) 'Gi0/2 20',
  '',
  forwarding,
  'Gi0/1 $c',
  if (peers) 'Gi0/2 20',
].join('\n');

void main() {
  test('asking why output does not allow a VLAN is read-only, not an edit', () {
    final output = capture('10', '10', '10');
    final observed = TrunkOutputDiagnosis.maybeAnswer(
      "Why doesn't Gi0/1 allow VLAN 20?\n$output",
    );
    expect(observed?.state, TrunkObservationState.notAllowed);
    expect(observed?.nextCommand, 'show running-config interface Gi0/1');
    final requestedWrite = TrunkOutputDiagnosis.maybeAnswer(
      'Please allow VLAN 20 on Gi0/1.\n$output',
    );
    expect(requestedWrite?.state, TrunkObservationState.editRefused);
    expect(requestedWrite?.nextCommand, isNull);
  });

  test(
    'separates the four possible saved observations and gives one next check',
    () {
      for (final (rows, state, command) in [
        (
          ('10,30-40', '10', 'none'),
          TrunkObservationState.notAllowed,
          'show running-config interface Gi0/1',
        ),
        (
          ('1-4094', '10,21', '10'),
          TrunkObservationState.allowedInactive,
          'show vlan id 20',
        ),
        (
          ('10-25', '10, 20', '10'),
          TrunkObservationState.activeNotForwarding,
          'show spanning-tree vlan 20',
        ),
        (
          ('1-4094', '10,20-30', '20'),
          TrunkObservationState.forwarding,
          'show interfaces trunk',
        ),
      ]) {
        final found = TrunkOutputDiagnosis.interpret(
          capture(rows.$1, rows.$2, rows.$3),
          vlan: 20,
          port: 'gigabitethernet0/1',
        );
        expect(found.state, state, reason: found.text);
        expect(found.port, 'Gi0/1');
        expect(found.vlan, 20);
        expect(found.nextCommand, command);
        expect(found.text, contains('VLAN 20'));
      }
      final f = TrunkOutputDiagnosis.interpret(
        capture('all', '20', '20'),
        vlan: 20,
      );
      expect(f.text, contains('does not prove end-to-end delivery'));
    },
  );

  test('requires three complete, mutually consistent sections', () {
    for (final (output, state) in [
      ('$allowed\nGi0/1 10', TrunkObservationState.incomplete),
      (capture('10', '20', '20'), TrunkObservationState.conflicting),
      (capture('10,20', '10', '20'), TrunkObservationState.conflicting),
      (
        capture('20', '20', '20', status: 'not-trunking'),
        TrunkObservationState.conflicting,
      ),
      (capture('1-5000', '20', '20'), TrunkObservationState.incomplete),
      (
        capture('1-4094', '20', '20').replaceFirst('GigabitEthernet0/1 20', ''),
        TrunkObservationState.incomplete,
      ),
      (
        '${capture('20', '20', '20')}\n${capture('20', '20', '20')}',
        TrunkObservationState.conflicting,
      ),
      (
        capture('20', '20', '20').replaceAll('Gi0/1 20', 'Gi0/1 20\nGi0/1 20'),
        TrunkObservationState.conflicting,
      ),
    ]) {
      final r = TrunkOutputDiagnosis.interpret(output, vlan: 20);
      expect(r.state, state, reason: r.text);
      expect(r.nextCommand, 'show interfaces trunk');
    }
  });

  test('does not silently select a port or route generic CLI questions', () {
    expect(
      TrunkOutputDiagnosis.maybeAnswer('How does show interfaces trunk work?'),
      isNull,
    );
    final output = capture('20', '20', '20', peers: true);
    final unknown = TrunkOutputDiagnosis.maybeAnswer(
      'Check VLAN 20.\n$output',
    )!;
    expect(unknown.state, TrunkObservationState.selectionNeeded);
    expect(unknown.text, contains('Gi0/1, Gi0/2'));
    expect(
      TrunkOutputDiagnosis.maybeAnswer(
        'Check VLAN 20 on Gi0/1.\n$output',
      )?.port,
      'Gi0/1',
    );
    expect(
      TrunkOutputDiagnosis.maybeAnswer(
        'Check VLAN 20 and VLAN 30.\n$output',
      )?.state,
      TrunkObservationState.selectionNeeded,
    );
    expect(
      TrunkOutputDiagnosis.interpret(output, vlan: 0).state,
      TrunkObservationState.selectionNeeded,
    );
    expect(
      TrunkOutputDiagnosis.interpret(output, vlan: 20, port: 'Gi0/8').state,
      TrunkObservationState.selectionNeeded,
    );
  });

  test('Arabic-Indic VLAN and English/Arabic edit refusals remain read-only', () {
    final output = capture('20', '20', '10')
        .replaceFirst(
          '$active\nGigabitEthernet0/1 20',
          '$active\nGigabitEthernet0/1 10,20',
        )
        .replaceFirst('Gi0/1 20', 'Gi0/1 10,20');
    final result = TrunkOutputDiagnosis.maybeAnswer(
      'هل VLAN ٢٠ تمرّ عبر Gi0/1؟\n$output',
      arabic: true,
    )!;
    expect(
      result.state,
      TrunkObservationState.activeNotForwarding,
      reason: result.text,
    );
    expect(result.text, contains('للقراءة فقط'));
    for (final ask in [
      'Please add VLAN 20 on Gi0/1',
      'أضف VLAN ٢٠ على Gi0/1',
      'عدّل المنفذ للسماح بـ VLAN 20',
      'execute for VLAN 20:\nconfigure terminal\nswitchport trunk allowed vlan add 20',
    ]) {
      final r = TrunkOutputDiagnosis.maybeAnswer(
        '$ask\n$output',
        arabic: true,
      )!;
      expect(r.state, TrunkObservationState.editRefused, reason: r.text);
      expect(r.nextCommand, isNull);
    }
  });
}
