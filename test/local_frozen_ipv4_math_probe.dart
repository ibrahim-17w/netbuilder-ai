import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/ipv4_table_math.dart';

void main() {
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_hard_1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  for (final row in rows.where(
    (r) => const {'route-choice', 'dhcp-overlap'}.contains(r['family']),
  )) {
    test(row['id'] as String, () {
      final q = row['prompt'] as String;
      final result = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(result.repairedPlan, isNull);
      expect(result.intent, 'howto');
      if (row['family'] == 'dhcp-overlap') {
        expect(result.text, contains(row['n'].toString()));
        expect(result.text, contains(row['lang'] == 'ar' ? 'اتحاد' : 'union'));
      } else {
        expect(result.text, contains('/26'));
        expect(result.text, contains(row['lang'] == 'ar' ? 'عبر C' : 'via C'));
        expect(result.text, contains(row['lang'] == 'ar' ? 'أطول' : 'longest'));
      }
    });
  }
  test('reversed candidates and nonmatching narrower prefix', () {
    expect(
      Ipv4TableMath.answer(
        'Destination 10.9.1.20: 10.9.1.128/27 via D, 10.9.1.0/25 via B, 10.9.0.0/16 via A. Which route wins forwarding?',
        arabic: false,
      ),
      contains('/25 via B'),
    );
  });
  test('tie and no match do not guess', () {
    expect(
      Ipv4TableMath.answer(
        'Destination 10.9.1.20: 10.9.1.0/25 via B, 10.9.1.0/25 via C. Which route wins forwarding?',
        arabic: false,
      ),
      contains('cannot identify'),
    );
    expect(
      Ipv4TableMath.answer(
        'Destination 10.9.1.20: 10.9.2.0/25 via B, 10.9.3.0/25 via C. Which route wins forwarding?',
        arabic: false,
      ),
      contains('None'),
    );
  });
  test('clipped union and nested exclusions', () {
    expect(
      Ipv4TableMath.answer(
        'DHCP pool from 192.168.4.10 through 192.168.4.20. Exclude .4–.14, .11–.12, .18–.50. How many left?',
        arabic: false,
      ),
      contains('3 dynamic addresses'),
    );
  });
  test('incomplete and invalid not counted', () {
    expect(
      Ipv4TableMath.answer(
        'DHCP pool 192.168.4.0/27. Exclude .4–.14 and .18–.25. How many left?',
        arabic: false,
      ),
      isNull,
    );
    expect(
      Ipv4TableMath.answer(
        'DHCP pool 192.168.4.10 to 192.168.4.20. Exclude .14–.4 and .18–.26. How many left?',
        arabic: false,
      ),
      isNull,
    );
  });
}
