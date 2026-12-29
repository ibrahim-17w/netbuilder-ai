import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/discovery_plan_evidence.dart';

const _nodes = [
  NetNode(name: 'R1', type: 'router'),
  NetNode(name: 'S1', type: 'switch'),
];
const _edge = NetLink(a: 'R1', aIf: 'Gi0/0', b: 'S1', bIf: 'Gi0/1');
const _plan = NetworkIntent(
  projectName: 'discovery',
  nodes: _nodes,
  links: [_edge],
);
const _left = '''R1#show cdp neighbors detail
Device ID: S1
Interface: GigabitEthernet0/0, Port ID (outgoing port): GigabitEthernet0/1''';
const _right = '''S1#show lldp neighbors detail
Local Intf: Gi0/1
Chassis id: 000a.0f00.0102
Port id: Gi0/0
System Name: R1''';
const _empty = '''S1#show lldp neighbors
Total LLDP entries displayed: 0''';
String? _reply(
  String input, {
  NetworkIntent? plan = _plan,
  bool arabic = false,
}) => DiscoveryPlanEvidence.reply(input, arabic: arabic, plan: plan);
String _both({String a = _left, String b = _right, String selector = ''}) =>
    'Compare planned link: $selector\n$a\n$b';
void main() {
  test(
    'actual offline chat uses the current saved plan without proposing an edit',
    () {
      final raw = _both();
      final reply = OfflineAssistantService.reply(
        rawText: raw,
        normalized: raw,
        target: 'packet-tracer',
        plan: _plan,
      );
      expect(reply.text, contains('Both sides match'));
      expect(reply.readOnlyDiagnostics, isTrue);
      expect(reply.repairedPlan, isNull);
    },
  );

  test('generic advice/discovery paste belongs to its original reader', () {
    expect(_reply('show me discovery\n$_left'), isNull);
    expect(_reply(_left), isNull);
  });
  test('CDP and LLDP corroborate actual endpoints in either order', () {
    for (final raw in [_both(), _both(a: _right, b: _left)]) {
      final message = _reply(raw)!;
      expect(message, contains('Both sides match'));
      expect(message, contains('does not verify traffic forwarding'));
    }
  });
  test('brief IOS table parses spaced interface family and number', () {
    const brief = '''R1#show cdp neighbors
Device ID    Local Intrfce    Holdtme    Capability    Platform    Port ID
S1           Gig 0/0          152        S I           2960        Gig 0/1''';
    expect(_reply(_both(a: brief)), contains('Both sides match'));
  });
  test('empty opposite capture never establishes a disconnected cable', () {
    final msg = _reply(_both(b: _empty))!;
    expect(msg, contains('One side matches'));
    expect(msg, contains('do not prove a cable fault'));
  });
  test('wrong advertised interface gives observed versus expected', () {
    final msg = _reply(
      _both(b: _right.replaceAll('Port id: Gi0/0', 'Port id: Gi0/9')),
    )!;
    expect(msg, contains('observed R1 Gi0/9; expected R1 Gi0/0'));
    expect(msg, isNot(contains('Both sides match')));
  });
  test(
    'FQDN aliases, chassis IDs and dissimilar prefix names never equal a planned hostname without evidence',
    () {
      for (final id in ['R10', 'R1.example', 'not advertised']) {
        expect(
          _reply(
            _both(b: _right.replaceAll('System Name: R1', 'System Name: $id')),
          ),
          isNot(contains('Both sides match')),
        );
      }
    },
  );
  test('duplicate neighbors do not establish unique peer', () {
    final two =
        '$_left\nDevice ID: S2\nInterface: GigabitEthernet0/0, Port ID (outgoing port): Gi0/3';
    expect(_reply(_both(a: two)), contains('multiple advertisements'));
  });
  test(
    'ambiguous multi-links require explicit plan ports, reversed selector works too',
    () {
      const plan = NetworkIntent(
        projectName: 'multi',
        nodes: _nodes,
        links: [
          _edge,
          NetLink(a: 'S1', aIf: 'Fa0/2', b: 'R1', bIf: 'Gi0/1'),
        ],
      );
      expect(_reply(_both(), plan: plan), contains('ambiguous'));
      expect(
        _reply(
          _both(selector: 'S1 GigabitEthernet0/1 <-> R1 Gi0/0'),
          plan: plan,
        ),
        contains('Both sides match'),
      );
      expect(
        _reply(_both(selector: 'S1 Gi0/5 <-> R1 Gi0/0'), plan: plan),
        contains('do not identify'),
      );
    },
  );
  test('not-comparable planned interfaces and absent plan stay unknown', () {
    expect(_reply(_both(), plan: null), contains('Open the plan'));
    const plan = NetworkIntent(
      projectName: 'auto',
      nodes: _nodes,
      links: [NetLink(a: 'R1', aIf: 'auto', b: 'S1', bIf: 'auto')],
    );
    expect(_reply(_both(), plan: plan), contains('does not specify'));
    const noCable = NetworkIntent(projectName: 'no cable', nodes: _nodes);
    expect(_reply(_both(), plan: noCable), contains('no direct link'));
  });
  test(
    'missing labels, third commands and unmatched terminators cannot mix evidence',
    () {
      for (final raw in [
        _both(a: _left.replaceAll('R1#', '')),
        _both(b: _left),
        _both(a: '$_left\nR1#show interfaces'),
        _both(a: '$_left\nOther#'),
        _both(b: '$_right\n$_right'),
      ]) {
        expect(_reply(raw), contains('one complete'));
      }
    },
  );
  test('Arabic comparison and plan immutability', () {
    final before = _plan.toJson().toString();
    expect(
      _reply(
        _both().replaceFirst('Compare planned link:', 'قارن الوصلة المخططة:'),
        arabic: true,
      ),
      contains('تطابق الطرفان'),
    );
    expect(_plan.toJson().toString(), before);
  });
}
