import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/request_understanding/campus_scope_clarifier.dart';

void main() {
  const input = '''Build exactly 12 devices with a serial ring.
Main Office: 3 PCs, 1 switch, 1 router and 1 server.
Lab:
- 4 PCs
- 1 switch
- 1 router
Main Office:
- VLAN 10: Lab users, 3 PCs, 10.0.1.0/24
''';
  test(
    'named counts are computed and VLAN restatements are not double counted',
    () {
      final result = CampusScopeClarifier.unsupportedExactCampus(input);
      expect(result, contains('12 devices'));
      expect(result, contains('Main Office: 3 PCs'));
      expect(result, contains('Lab: 4 PCs'));
      expect(result, isNot(contains('add up')));
    },
  );
  test('conflicting exact inventory is explained rather than rounded', () {
    final result = CampusScopeClarifier.unsupportedExactCampus(
      input.replaceFirst('12 devices', '15 devices'),
    );
    expect(result, contains('add up to 12 devices, not the requested 15'));
  });
  test(
    'ordinary serial help, redraw and non-ring builds keep their previous handlers',
    () {
      expect(
        CampusScopeClarifier.unsupportedExactCampus(
          input.replaceFirst('Build', 'Rearrange'),
        ),
        isNull,
      );
      expect(
        CampusScopeClarifier.unsupportedExactCampus(
          input.replaceFirst('serial ring', 'serial line'),
        ),
        isNull,
      );
      expect(
        CampusScopeClarifier.unsupportedExactCampus(
          'How do I cable a serial ring?',
        ),
        isNull,
      );
    },
  );
}
