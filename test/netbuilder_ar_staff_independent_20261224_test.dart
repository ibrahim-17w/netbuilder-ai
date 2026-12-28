import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('replay exactly ten archived Arabic staff Wi-Fi prompts', () async {
    if (Platform.environment['NETBUILDER_RUN_BENCH'] != '1') {
      // Opt-in: a plain `flutter test` must never rewrite a frozen archive.
      markTestSkipped(
        'Opt-in frozen benchmark replay: set NETBUILDER_RUN_BENCH=1. It reads '
        'its fixture from .dart_tool/ and rewrites that archive.',
      );
      return;
    }
    final file = File(
      '.dart_tool/netbuilder_holdout_20261224_after_port_measure_advice_consolidated/synthetic_replies.jsonl',
    );
    final rows = (await file.readAsLines())
        .map((x) => jsonDecode(x))
        .where((x) => x['family'] == 'staff-ssid' && x['lang'] == 'ar')
        .toList();
    expect(rows.length, 10);
    final dir = Directory('.dart_tool/netbuilder_ar_staff_independent_20261224')
      ..createSync(recursive: true);
    final sink = File('${dir.path}/replies.jsonl').openWrite();
    int repairs = 0;
    for (final row in rows) {
      final q = row['prompt'] as String;
      final reply = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      if (reply.repairedPlan != null) repairs++;
      expect(reply.text.trim().isNotEmpty, isTrue);
      sink.writeln(
        jsonEncode({
          'id': row['id'],
          'prompt': q,
          'goal': row['goal'],
          'intent': reply.intent,
          'text': reply.text,
          'questions': reply.questions,
          'planRepair': reply.repairedPlan != null,
        }),
      );
    }
    await sink.close();
    expect(repairs, 0);
  });
}
