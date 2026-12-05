import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/diagnosis_case.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/session_state.dart';

/// The case file: what was already checked survives a reopen, and "I already
/// did that" moves to the next read-only check instead of restarting.
void main() {
  DiagnosisCase sample() => const DiagnosisCase().add(
    const DiagnosisCheck(
      command: 'show ip interface brief',
      findings: ['GigabitEthernet0/1 is down/down.'],
      nextCommands: ['show interfaces GigabitEthernet0/1'],
      at: '2026-12-05T10:00:00.000Z',
    ),
  );

  test('a case round-trips through JSON', () {
    final decoded = DiagnosisCase.decode(sample().encode());
    expect(decoded.checks, hasLength(1));
    expect(decoded.checks.single.command, 'show ip interface brief');
    expect(decoded.checkedCommands, ['show ip interface brief']);
    expect(decoded.nextCommand, 'show interfaces GigabitEthernet0/1');
  });

  test('the case is capped at the newest checks', () {
    var c = const DiagnosisCase();
    for (var i = 0; i < DiagnosisCase.maxChecks + 5; i++) {
      c = c.add(
        DiagnosisCheck(
          command: 'check $i',
          findings: const [],
          nextCommands: const [],
        ),
      );
    }
    expect(c.checks, hasLength(DiagnosisCase.maxChecks));
    expect(c.checks.last.command, 'check ${DiagnosisCase.maxChecks + 4}');
    expect(c.checks.first.command, 'check 5');
  });

  test('the case survives a session save and reopen', () {
    final state = SessionState(diagnosisCaseJson: sample().encode());
    final reopened = SessionState.decode(state.encode());
    expect(reopened.diagnosisCaseJson, state.diagnosisCaseJson);
    expect(
      DiagnosisCase.decode(reopened.diagnosisCaseJson).nextCommand,
      'show interfaces GigabitEthernet0/1',
    );
  });

  test('"I already did that" names the next check from the case', () {
    final reply = OfflineAssistantService.reply(
      rawText: 'i already did that',
      normalized: CasualEnglish.normalize('i already did that'),
      target: 'packet-tracer',
      diagnosisCase: sample(),
    );
    expect(reply.text, contains('show ip interface brief'));
    expect(reply.text, contains('show interfaces GigabitEthernet0/1'));
  });

  test('without a case the same turn is not answered from one', () {
    final reply = OfflineAssistantService.reply(
      rawText: 'i already did that',
      normalized: CasualEnglish.normalize('i already did that'),
      target: 'packet-tracer',
    );
    expect(reply.text, isNot(contains('show interfaces GigabitEthernet0/1')));
  });
}
