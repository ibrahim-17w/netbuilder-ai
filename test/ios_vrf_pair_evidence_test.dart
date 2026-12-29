import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

const _flow = '''
Flow VRF BLUE: ShopEdge 192.0.2.34 -> ServiceEdge 198.51.100.77
ShopEdge#show ip route vrf BLUE 198.51.100.77
Routing Table: BLUE
% Network not in table
ServiceEdge#show ip route vrf BLUE 192.0.2.34
Routing Table: BLUE
Routing entry for 192.0.2.0/25
  Known via "static", distance 1, metric 0
  Routing Descriptor Blocks:
    * 203.0.113.44
      Route metric is 0, traffic share count is 1
''';
const _comparison = '''
ShopEdge#show ip route 198.51.100.77
Routing entry for 198.51.100.0/24
  Known via "static", distance 1, metric 0
  Routing Descriptor Blocks:
    * 203.0.113.81
      Route metric is 0, traffic share count is 1
ServiceEdge#show ip route vrf GREEN 192.0.2.34
Routing Table: GREEN
Routing entry for 192.0.2.0/25
  Known via "static", distance 1, metric 0
  Routing Descriptor Blocks:
    * 203.0.113.62
      Route metric is 0, traffic share count is 1
''';

AssistantReply _review(String text) => OfflineAssistantService.reply(
  rawText: text,
  normalized: text,
  target: 'packet-tracer',
);

void main() {
  test('global and other tenant routes do not repair a missing BLUE route', () {
    final result = _review('$_flow\n$_comparison');
    expect(
      result.text,
      contains('Forward lookup in VRF BLUE is missing on ShopEdge'),
    );
    expect(result.text, contains('Return lookup in VRF BLUE on ServiceEdge'));
    expect(
      result.text,
      contains('Other routing tables are not evidence for VRF BLUE'),
    );
    expect(result.text, contains('does not authorize route leaking'));
    expect(result.text, isNot(contains('203.0.113.62')));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
  });
  test('a mismatched table header is not a positive decision', () {
    final result = _review(
      _flow.replaceFirst('Routing Table: BLUE', 'Routing Table: GREEN'),
    );
    expect(result.text, contains('not enough consistent output'));
    expect(result.text, isNot(contains('is missing on ShopEdge')));
  });
  test('borrowing the other VRF return is not a valid direction pair', () {
    final result = _review(
      '${_flow.split('ServiceEdge#').first}\n$_comparison',
    );
    expect(
      result.text,
      contains('one exact forward and one exact return lookup'),
    );
    expect(result.text, isNot(contains('is missing on ShopEdge')));
    expect(result.repairedPlan, isNull);
  });

  test('unsupported selectors cannot substitute for a named lookup', () {
    final result = _review(
      _flow.replaceFirst(
        'show ip route vrf BLUE 198.51.100.77',
        'show ip route vrf BLUE 198.51.100.77 longer-prefixes',
      ),
    );
    expect(
      result.text,
      contains('one exact forward and one exact return lookup'),
    );
    expect(result.text, isNot(contains('is missing on ShopEdge')));
  });

  test('Arabic diagnosis preserves the intended VRF and evidence boundary', () {
    final result = _review(
      'هل يوجد مسار في الجدول الخاص؟\n$_flow\n$_comparison',
    );
    expect(result.text, contains('لا يوجد مسار الذهاب ضمن VRF BLUE'));
    expect(result.text, contains('غياب المسار لا يبرّر'));
    expect(result.readOnlyDiagnostics, isTrue);
    expect(result.repairedPlan, isNull);
  });

  test(
    'IOS labels a static default supernet without invalidating the lookup',
    () {
      final result = _review(
        _flow.replaceFirst(
          'Routing entry for 192.0.2.0/25',
          'Routing entry for 0.0.0.0/0, supernet',
        ),
      );
      expect(
        result.text,
        contains('shows a matching route, not proof of forwarding'),
      );
      expect(result.text, isNot(contains('not enough consistent output')));
    },
  );

  test('similarly named but differently cased VRF is not borrowed', () {
    final result = _review(
      _flow.replaceFirst(
        'ServiceEdge#show ip route vrf BLUE',
        'ServiceEdge#show ip route vrf blue',
      ),
    );
    expect(
      result.text,
      contains('one exact forward and one exact return lookup'),
    );
    expect(result.text, isNot(contains('is missing on ShopEdge')));
  });
}
