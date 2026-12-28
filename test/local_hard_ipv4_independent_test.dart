// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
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
    (r) => const {'route-choice', 'dhcp-overlap'}.contains(r['family']),
  )) {
    test(row['id'] as String, () {
      final q = row['prompt'] as String;
      final result = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      print(
        'CAPTURE ${base64.encode(utf8.encode(jsonEncode({'id': row['id'], 'answer': result.text, 'intent': result.intent, 'repair': result.repairedPlan != null})))}',
      );
    });
  }
}
