// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

String fold(String value) => value
    .toLowerCase()
    .replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (m) => (m[0]!.codeUnitAt(0) - 0x660).toString(),
    )
    .replaceAll(RegExp(r'[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
    .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A]+'), ' ')
    .trim();

void main() {
  test('replay 24 novice seat conversations (32 turns) with real history', () async {
    if (Platform.environment['NETBUILDER_RUN_BENCH'] != '1') {
      // Opt-in: a plain `flutter test` must never rewrite a frozen archive.
      markTestSkipped(
        'Opt-in frozen benchmark replay: set NETBUILDER_RUN_BENCH=1. It reads '
        'its fixture from .dart_tool/ and rewrites that archive.',
      );
      return;
    }
    TestWidgetsFlutterBinding.ensureInitialized();
    final rows =
        jsonDecode(
              await File(
                'test/fixtures/netbuilder_wired_context_novel_20261224.json',
              ).readAsString(),
            )
            as List;
    final seen = <String>{};
    final old = <String>{};
    for (final p in [
      '.dart_tool/netbuilder_mass_20261224_verified_offline_1048/synthetic_replies.jsonl',
      '.dart_tool/netbuilder_holdout_20261224_baseline/synthetic_replies.jsonl',
    ]) {
      for (final line in await File(p).readAsLines()) {
        old.add(fold(jsonDecode(line)['prompt'] as String));
      }
    }
    final dir = Directory('.dart_tool/netbuilder_wired_context_novel_20261224')
      ..createSync(recursive: true);
    final out = File('${dir.path}/replies.jsonl').openWrite();
    var turns = 0, multiTurns = 0, repairs = 0;
    for (final d in rows) {
      final history = <ChatMessage>[];
      for (var i = 0; i < d['prompts'].length; i++) {
        final q = d['prompts'][i] as String;
        expect(old.contains(fold(q)), isFalse, reason: 'prior corpus overlap');
        expect(seen.add(fold(q)), isTrue, reason: d['id'] as String);
        final r = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
          history: List<ChatMessage>.unmodifiable(history),
        );
        if (r.repairedPlan != null) repairs++;
        if (i > 0) multiTurns++;
        out.writeln(
          jsonEncode({
            'id': d['id'],
            'turn': i + 1,
            'q': q,
            'expected': d['goals'][i],
            'historySize': history.length,
            'reply': r.text,
            'questions': r.questions,
            'intent': r.intent,
            'planRepair': r.repairedPlan != null,
          }),
        );
        history.add(ChatMessage(role: 'user', text: q));
        history.add(ChatMessage(role: 'model', text: r.text));
        expect(r.text.trim().isNotEmpty, isTrue);
        turns++;
      }
    }
    await out.close();
    expect(rows.length, 24);
    expect(turns, 32);
    expect(multiTurns, 8);
    expect(repairs, 0);
    print(
      'CONTEXT_EXECUTION $turns turns, $multiTurns followups, $repairs repairs',
    );
  });
}
