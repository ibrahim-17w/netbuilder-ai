import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/ospf_neighbor_pair_evidence.dart';

void main() {
  const input = OspfNeighborPairEvidence.sample;
  String read(String text) => OspfNeighborPairEvidence.reply(text)!;
  test('ordinary OSPF concepts and unrelated captures fall through', () {
    expect(
      OspfNeighborPairEvidence.reply('Why is OSPF stuck in EXSTART?'),
      isNull,
    );
    expect(
      OspfNeighborPairEvidence.reply(
        'This contains OSPF adjacency pair but is not a header',
      ),
      isNull,
    );
  });
  test('process ID is local; EXSTART is not proof of MTU failure', () {
    final out = read(input);
    expect(out, contains('One snapshot does not prove'));
    expect(out, contains('DBD packets'));
    expect(out, contains('L4 (r1 gi0/0 interface)'));
    expect(out, contains('L7 (r2 gi0/1 neighbor)'));
  });
  test('local VRF context may differ between devices', () {
    final independent = input
        .split('\n')
        .map(
          (r) => r.startsWith('R2 ')
              ? r.replaceFirst('vrf=default', 'vrf=red')
              : r,
        )
        .join('\n');
    expect(read(independent), contains('DBD packets'));
    expect(
      read(
        input.replaceFirst(
          'neighbor: vrf=default pid=1',
          'neighbor: vrf=Blue pid=1',
        ),
      ),
      contains('same local VRF'),
    );
    expect(
      read(
        input.replaceFirst(
          'neighbor: vrf=default pid=1',
          'neighbor: vrf=default pid=8',
        ),
      ),
      contains('same local VRF'),
    );
  });
  test('area representation is normalized and timer mismatch is explicit', () {
    expect(
      read(input.replaceFirst('area=0 ', 'area=0.0.0.0 ')),
      contains('DBD packets'),
    );
    final changed = input
        .replaceFirst('area=0 ', 'area=0.0.0.12 ')
        .replaceFirst('hello=10 dead=40', 'hello=5 dead=20');
    final out = read(changed);
    for (final term in [
      'Confirmed OSPFv2 incompatibility',
      'area: 0.0.0.12 / 0',
      'Hello: 5 / 10',
      'Dead: 20 / 40',
    ]) {
      expect(out, contains(term));
    }
    expect(
      read(changed.replaceFirst('state=EXCHANGE', 'state=FULL')),
      contains('conflicts'),
    );
  });
  test(
    'both router IDs and both interface IPs must identify the named peer',
    () {
      expect(
        read(input.replaceFirst('ip=10.0.0.2 state', 'ip=10.0.0.3 state')),
        contains('do not identify reciprocal'),
      );
      expect(
        read(
          input.replaceFirst(
            'rid=2.2.2.2 ip=10.0.0.2 state',
            'rid=3.3.3.3 ip=10.0.0.2 state',
          ),
        ),
        contains('do not identify reciprocal'),
      );
      expect(
        read(input.replaceAll('ip=10.0.0.2', 'ip=10.0.0.1')),
        contains('distinct interface IPs'),
      );
      expect(
        read(input.replaceAll('rid=2.2.2.2', 'rid=1.1.1.1')),
        contains('router ID: 1.1.1.1 = 1.1.1.1'),
      );
    },
  );
  test('expected 2-WAY is constrained by broadcast and both local roles', () {
    final tw = input
        .replaceFirst('state=EXSTART', 'state=2-WAY')
        .replaceFirst('state=EXCHANGE', 'state=2WAY');
    expect(
      read(tw.replaceFirst('role=DR ', 'role=DROTHER ')),
      contains('is expected'),
    );
    expect(read(tw), isNot(contains('is expected')));
    expect(
      read(
        tw
            .replaceAll('net=broadcast role=DR ', 'net=p2p role=p2p ')
            .replaceAll('net=broadcast role=DROTHER ', 'net=p2p role=p2p '),
      ),
      isNot(contains('is expected')),
    );
  });
  test('states have different questions; FULL limited to adjacency', () {
    expect(
      read(input.replaceAll('EXSTART', 'FULL').replaceAll('EXCHANGE', 'FULL')),
      contains('does not prove end-to-end'),
    );
    expect(
      read(input.replaceAll('EXSTART', 'INIT').replaceAll('EXCHANGE', 'NONE')),
      contains('Hello list'),
    );
    expect(
      read(
        input.replaceAll('EXSTART', 'LOADING').replaceAll('EXCHANGE', 'FULL'),
      ),
      contains('remain outstanding'),
    );
  });
  test(
    'ambiguous interface, capture, unknown and malformed rows fail closed',
    () {
      expect(
        read(input.replaceFirst('R1 Gi0/0 neighbor:', 'R1 Gi0/9 neighbor:')),
        contains('two exact device interfaces'),
      );
      expect(
        read(input.replaceFirst('Window: same capture', 'Window: unknown')),
        contains('Example format'),
      );
      expect(
        read(input.replaceFirst('area=0 ', 'area=0 area=2 ')),
        contains('Example format'),
      );
      expect(
        read(input.replaceFirst('rid=1.1.1.1', 'rid=300.1.1.1')),
        contains('Example format'),
      );
      expect(
        read(input.replaceFirst('state=EXSTART', 'state=????')),
        contains('Example format'),
      );
      expect(
        read(input.replaceFirst('net=broadcast', 'net=nbma')),
        contains('supports broadcast'),
      );
    },
  );
  test('Arabic gives a localized question with traceable row numbers', () {
    final out = OspfNeighborPairEvidence.reply(input, arabic: true)!;
    expect(out, contains('سطور الدليل'));
    expect(out, contains('L6'));
    expect(out, contains('DBD'));
  });
}
