import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/lacp_raw_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const _raw = '''
LACP capture VLAN=283: WestStack Po23 <-> EastStack Po9
Captured WestStack at 2026-12-29T20:10:00Z
WestStack#show etherchannel summary
Flags: D - down        P - bundled in port-channel
       S - Layer2      U - in use
       M - not in use, minimum links not met
Group  Port-channel  Protocol    Ports
23     Po23(SM)        LACP      Gi1/0/47(P)
                                 Gi1/0/48(s)
WestStack#show running-config interface Port-channel23
Building configuration...
Current configuration : 118 bytes
!
interface Port-channel23
 switchport mode trunk
 switchport trunk allowed vlan 38,280-285
 port-channel min-links 2
end
Captured EastStack at 2026-12-29T20:10:40Z
EastStack#show etherchannel 9 summary
Group  Port-channel  Protocol    Ports
9      Po9(SD)         LACP      Gi1/0/47(P) Gi1/0/48(s)
EastStack#show running-config interface Port-channel9
!
interface Port-channel9
 switchport mode trunk
 switchport trunk allowed vlan 38
 port-channel min-links 2
end
''';

String _read(String text, {bool arabic = false}) =>
    LacpRawEvidence.reply(text, arabic: arabic)!;

void main() {
  test('incomplete config and unfamiliar member flags do not prove facts', () {
    final incomplete = _read(_raw.substring(0, _raw.lastIndexOf('end')));
    expect(
      incomplete,
      contains('configured trunk allow-list for VLAN 283 was not verified'),
    );
    expect(
      incomplete,
      isNot(contains('excluded by the configured allow-list')),
    );
    final unknownFlag = _read(
      _raw.replaceAll('Gi1/0/48(s)', 'Gi1/0/48(newFlag)'),
    );
    expect(unknownFlag, contains('Cisco M flag'));
    expect(unknownFlag, isNot(contains('below the configured minimum')));
  });

  test('raw LACP evidence stays read-only in offline chat', () {
    final reply = OfflineAssistantService.reply(
      rawText: _raw,
      normalized: _raw,
      target: 'packet-tracer',
    );
    expect(reply.text, contains('VLAN 283 is excluded'));
    expect(reply.readOnlyDiagnostics, isTrue);
    expect(reply.repairedPlan, isNull);
    expect(reply.repairedFixes, isEmpty);
  });

  test(
    'two current named raw captures separate the bundle and VLAN faults',
    () {
      final result = _read('Why is VLAN 283 still broken?\n$_raw');
      expect(result, contains('WestStack Po23 reports that the minimum links'));
      expect(result, contains('1 bundled, below the configured minimum of 2'));
      expect(result, contains('EastStack Po9 reports down'));
      expect(
        result,
        contains(
          'VLAN 283 is excluded by the configured allow-list on EastStack Po9',
        ),
      );
      expect(result, isNot(contains('allow-list on WestStack')));
      expect(result, contains('restriction remains after the bundle recovers'));
      expect(
        result,
        contains('do not establish why a member failed to bundle'),
      );
      expect(result, contains('or prove VLAN forwarding'));
    },
  );

  test('missing config never invents a threshold or allow-list', () {
    final result = _read(
      _raw
          .replaceAll(' port-channel min-links 2\n', '')
          .replaceFirst(' switchport trunk allowed vlan 38\n', ''),
    );
    expect(result, contains('Cisco M flag'));
    expect(result, contains('no explicit minimum-link value was verified'));
    expect(
      result,
      contains('configured trunk allow-list for VLAN 283 was not verified'),
    );
    expect(result, isNot(contains('excluded by the configured allow-list')));
    expect(result, isNot(contains('below the configured minimum')));
  });

  test('contradictory aggregate state stops the combined diagnosis', () {
    final result = _read(_raw.replaceFirst('Po23(SM)', 'Po23(SU)'));
    expect(result, contains('conflicting bundle'));
    expect(result, isNot(contains('excluded by')));
    final enough = _read(_raw.replaceFirst('Gi1/0/48(s)', 'Gi1/0/48(P)'));
    expect(enough, contains('conflicting bundle'));
  });

  test('missing peer row never supports a paired diagnosis', () {
    final result = _read(_raw.replaceFirst('Po9(SD)', 'Po10(SD)'));
    expect(result, contains('complete Layer 2 LACP summary row'));
    expect(result, isNot(contains('restriction remains')));
  });

  test(
    'stale window, invalid time, or wrong command provenance is rejected',
    () {
      for (final paste in [
        _raw.replaceFirst('20:10:40Z', '20:12:40Z'),
        _raw.replaceAll('12-29', '13-29'),
        _raw.replaceFirst(
          'EastStack#show etherchannel',
          'WrongStack#show etherchannel',
        ),
        _raw.replaceFirst(
          'interface Port-channel9\n!',
          'interface Port-channel10\n!',
        ),
        _raw.replaceFirst(
          'EastStack#show etherchannel 9 summary',
          'EastStack#show etherchannel 9 summary | include Po9',
        ),
      ]) {
        expect(_read(paste), contains('Paste one same-trunk capture'));
        expect(_read(paste), isNot(contains('excluded by')));
      }
    },
  );

  test('a wrong local config stanza never becomes VLAN evidence', () {
    final result = _read(
      _raw.replaceFirst(
        '!\ninterface Port-channel9\n',
        '!\ninterface Port-channel17\n',
      ),
    );
    expect(result, contains('EastStack Po9: the configured trunk allow-list'));
    expect(result, isNot(contains('excluded by')));
    expect(result, isNot(contains('EastStack Po9 reports down; 1 visible')));
  });

  test('unrelated paste is not consumed; Arabic keeps policy scope', () {
    expect(
      LacpRawEvidence.reply('show etherchannel summary', arabic: false),
      isNull,
    );
    final result = _read(_raw, arabic: true);
    expect(result, contains('EastStack Po9'));
    expect(result, contains('VLAN 283'));
    expect(result, contains('قائمة السماح'));
  });
}
