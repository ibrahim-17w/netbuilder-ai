import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/nat_return_evidence.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const scope =
    'NAT return review: Edge1 network=lab vrf=BLUE at=2026-12-29T12:00:40Z';
const flow =
    'Inside flow: tcp 192.0.2.10:50400 -> 198.51.100.9:443 at=2026-12-29T12:00:00Z';
const meta = 'NAT table: network=lab at=2026-12-29T12:00:10Z';
const cli = 'Edge1#show ip nat translations vrf BLUE';
const glossary =
    'Pro Inside global        Inside local       Outside local      Outside global';
const row =
    'tcp 203.0.113.20:62000 192.0.2.10:50400 198.51.100.9:443 198.51.100.99:8443';
const outside =
    'Outside reply: device=Edge1 network=lab vrf=BLUE at=2026-12-29T12:00:15Z tcp 198.51.100.99:8443 -> 203.0.113.20:62000';
const inside =
    'Inside reply: device=Edge1 network=lab vrf=BLUE at=2026-12-29T12:00:16Z tcp 198.51.100.9:443 -> 192.0.2.10:50400';

String doc(List<String> rows) =>
    [scope, flow, meta, cli, glossary, ...rows].join('\n');
String ask(List<String> rows, {bool ar = false}) =>
    NatReturnEvidence.reply(doc(rows), arabic: ar)!;

void main() {
  test(
    'exact table distinguishes outside-global return and inside rewrite, not arrival',
    () {
      final result = OfflineAssistantService.reply(
        rawText: doc([row]),
        normalized: doc([row]),
        target: 'packet-tracer',
      );
      expect(result.readOnlyDiagnostics, isTrue);
      expect(result.repairedPlan, isNull);
      expect(
        result.text,
        contains(
          'outside reverse tuple: tcp 198.51.100.99:8443 -> 203.0.113.20:62000',
        ),
      );
      expect(
        result.text,
        contains(
          'inside reverse tuple after translation: tcp 198.51.100.9:443 -> 192.0.2.10:50400',
        ),
      );
      expect(result.text, contains('does not prove a reply returned'));
      expect(
        result.text,
        isNot(contains('observed at the outside capture point')),
      );
    },
  );
  test(
    'only exact protocol, endpoint and ports illuminate the captured direction',
    () {
      final both = ask([row, outside, inside]);
      expect(both, contains('observed at the outside capture point'));
      expect(both, contains('observed at the inside capture point'));
      expect(both, contains('do not prove packet identity'));
      final wrong = ask([
        row,
        outside.replaceFirst('8443', '443'),
        inside.replaceFirst(' tcp ', ' udp '),
      ]);
      expect(wrong, contains('observed outside reply tuple does not match'));
      expect(wrong, contains('observed inside reply tuple does not match'));
    },
  );
  test('device, vrf, network, and timestamp must match', () {
    for (final replacement in [
      'Edge2#show ip nat translations vrf BLUE',
      'Edge1#show ip nat translations vrf blue',
    ]) {
      final result = NatReturnEvidence.reply(
        doc([row]).replaceFirst(cli, replacement),
        arabic: false,
      )!;
      expect(result, contains('different device, network, VRF or time window'));
    }
    expect(
      NatReturnEvidence.reply(
        doc([row]).replaceFirst(
          meta,
          'NAT table: network=other at=2026-12-29T12:00:10Z',
        ),
        arabic: false,
      ),
      contains('different device, network, VRF or time window'),
    );
    expect(
      NatReturnEvidence.reply(
        doc([
          row,
        ]).replaceFirst(meta, 'NAT table: network=lab at=2026-12-29T11:59:10Z'),
        arabic: false,
      ),
      contains('different device, network, VRF or time window'),
    );
    expect(
      ask([row, outside.replaceFirst('vrf=BLUE', 'vrf=GREEN')]),
      contains('not used'),
    );
    expect(
      ask([row, outside.replaceFirst('12:00:15Z', '11:59:50Z')]),
      contains('not used'),
    );
  });
  test(
    'other packets and contradictory observations cannot assert a unique return',
    () {
      expect(
        ask([row, outside, outside]),
        contains('Multiple scoped outside reply rows'),
      );
      expect(
        ask([row, outside, inside.replaceFirst('12:00:16Z', '12:00:12Z')]),
        contains('inside observation precedes'),
      );
      final ambiguous = ask([
        row,
        row.replaceFirst('192.0.2.10:50400', '192.0.2.11:50200'),
        outside,
        inside,
      ]);
      expect(
        ambiguous,
        contains('outside reverse tuple matches more than one'),
      );
      expect(ambiguous, isNot(contains('Expected inside reverse tuple')));
      expect(
        ambiguous,
        contains(
          'attribution to this ambiguous outside translation is not established',
        ),
      );
      expect(ask([row, row]), contains('Multiple translation rows match'));
    },
  );
  test(
    'incomplete, unsupported or unrelated rows never produce false matches',
    () {
      expect(
        ask([row.replaceFirst(':62000', ':62001')]),
        contains('203.0.113.20:62001'),
      );
      expect(
        ask([row.replaceFirst('tcp', 'udp')]),
        contains('No exact tcp translation'),
      );
      expect(
        ask([row, 'Total number of translations: 2']),
        contains('ambiguous or incomplete'),
      );
      expect(
        ask([row, row.replaceFirst('192.0.2.10:50400', '192.0.2.10:65536')]),
        contains('ambiguous or incomplete'),
      );
      expect(
        ask(['--- 203.0.113.33 192.0.2.33 --- ---', row]),
        contains('1 address-only or non-TCP/UDP row'),
      );
      expect(
        NatReturnEvidence.reply('show ip nat translations', arabic: false),
        isNull,
      );
      expect(ask([row], ar: true), contains('لا يثبت إدخال جدول NAT'));
    },
  );
}
