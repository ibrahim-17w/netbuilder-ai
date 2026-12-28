import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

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
    (r) => const {'undersized'}.contains(r['family']),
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
      expect(
        result.text,
        allOf(contains('/26'), contains('/27'), contains('96'), contains('64')),
      );
    });
  }
}
