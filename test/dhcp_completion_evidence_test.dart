import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/dhcp_completion_evidence.dart';

const ids = 'xid=0x23 chaddr=02:00:00:00:00:23';
const header = 'DHCP lease trace: $ids';
const srv = 'server-id=192.0.2.1';
const ip = '192.0.2.22';
const d = 'client DISCOVER $ids';
const o = 'server OFFER $ids $srv yiaddr=$ip';
const r = 'client REQUEST $ids $srv requested-ip=$ip ciaddr=0.0.0.0';
const a = 'server ACK $ids $srv yiaddr=$ip lease=7200';
const n = 'client NAK $ids $srv yiaddr=0.0.0.0';

String read(List<String> lines, {bool arabic = false}) =>
    DhcpCompletionEvidence.reply(
      [header, ...lines].join('\n'),
      arabic: arabic,
    )!;
void main() {
  test('only explicit scoped initial-lease traces are claimed', () {
    expect(
      DhcpCompletionEvidence.reply('Why does DHCP fail?', arabic: false),
      isNull,
    );
    expect(
      DhcpCompletionEvidence.reply(
        'DHCPv4 client-link vlan2:\n$d',
        arabic: false,
      ),
      isNull,
    );
    expect(
      DhcpCompletionEvidence.reply('DHCP lease trace:\n$r\n$a', arabic: false),
      contains('Cannot correlate'),
    );
    expect(read([]), contains('No packets match'));
  });
  test(
    'normal DORA reports where ACK was captured, not an installed lease',
    () {
      final s = read([d, o, r, a.replaceFirst('0x23', '0x00000023')]);
      for (final v in [
        '192.0.2.1 for 192.0.2.22',
        'matching prior OFFER was captured',
        'server-side only',
        '7200 s',
        'does not prove client acceptance',
      ]) {
        expect(s, contains(v));
      }
      final c = read([d, o, r, a, a.replaceFirst('server ACK', 'client ACK')]);
      expect(c, contains('client-side'));
      expect(c, contains('installed address'));
      final ar = read([o, r, a], arabic: true);
      expect(ar, contains('قبول العميل'));
      expect(ar, contains('7200 ثانية'));
    },
  );
  test('foreign client, xid and server never complete the request', () {
    for (final wrong in [
      a.replaceFirst('0x23', '0x24'),
      a.replaceFirst(':23', ':24'),
      a.replaceFirst(srv, 'server-id=192.0.2.2'),
    ]) {
      expect(read([o, r, wrong]), contains('No matching ACK/NAK'));
    }
    expect(
      read([r, a.replaceFirst(srv, 'server-id=192.0.2.9')]),
      contains('different server'),
    );
    expect(read([r.replaceFirst(':23', ':24')]), contains('No packets match'));
  });
  test('an offer, even from the right server, is not a request', () {
    expect(read([d, o]), contains('does not identify the chosen server'));
    expect(read([o, a]), contains('without a preceding'));
    expect(read([r, o, a]), contains('prior OFFER was not captured'));
    expect(
      read([o.replaceFirst('yiaddr=$ip', 'yiaddr=192.0.2.33'), r, a]),
      contains('prior OFFER was not captured'),
    );
    expect(
      read([o.replaceFirst(srv, 'server-id=192.0.2.29'), o, r, a]),
      contains('matching prior OFFER was captured'),
    );
  });
  test(
    'matches a selected-server NAK, but cannot infer a reason or delivery',
    () {
      final s = read([o, r, n.replaceFirst('client NAK', 'server NAK')]);
      expect(s, contains('server rejected'));
      expect(s, contains('whether the NAK reached'));
      expect(s, contains('cause is not shown'));
      expect(read([o, r, n]), contains('subsequent client discovery'));
      expect(
        read([o, r, n.replaceFirst(_zero, '192.0.2.22')]),
        contains('Cannot correlate'),
      );
      expect(read([o, r, '$n lease=8']), contains('Cannot correlate'));
    },
  );
  test('malformed or contradictory lease semantics are not counted', () {
    for (final lease in ['0', '4294967296', '-1', 'abc']) {
      expect(
        read([r, a.replaceFirst('lease=7200', 'lease=$lease')]),
        contains('No success inferred'),
      );
    }
    expect(
      read([r, a.replaceFirst(' lease=7200', '')]),
      contains('No success inferred'),
    );
    expect(
      read([r, a.replaceFirst('yiaddr=$ip', 'yiaddr=192.0.2.33')]),
      contains('No success inferred'),
    );
    expect(
      read([r, a.replaceFirst('lease=7200', 'lease=4294967295')]),
      contains('infinite'),
    );
    expect(read([r, a, n]), contains('Conflicting'));
    expect(
      read([r, a, a.replaceFirst('7200', '3600')]),
      contains('Conflicting'),
    );
    expect(
      read([r, r.replaceFirst(ip, '192.0.2.44'), a]),
      contains('Conflicting'),
    );
  });
  test(
    'does not confuse renewal, reboot, unobserved response or relay loss',
    () {
      expect(
        read(['client REQUEST $ids ciaddr=$ip', a]),
        contains('Do not interpret renewal'),
      );
      expect(
        read([r.replaceFirst('$srv ', ''), a]),
        contains('Do not interpret renewal'),
      );
      expect(read([r]), contains('whether the REQUEST reached'));
      expect(
        read([r.replaceFirst('client', 'server')]),
        contains('response capture'),
      );
    },
  );
  test(
    'rejects malformed, duplicate or unsupported fields and oversized traces',
    () {
      expect(read(['$r $srv']), contains('Cannot correlate'));
      expect(read([r, '$a lease=1']), contains('Cannot correlate'));
      expect(read([r, 'client RELEASE $ids']), contains('Cannot correlate'));
      expect(
        read([r.replaceFirst('02:00', 'ff:00')]),
        contains('Cannot correlate'),
      );
      expect(
        read([r.replaceFirst(srv, 'server-id=240.0.0.1')]),
        contains('SELECTING request needs'),
      );
      expect(read(List.filled(101, r)), contains('Cannot correlate'));
    },
  );
}

const _zero = '0.0.0.0';
