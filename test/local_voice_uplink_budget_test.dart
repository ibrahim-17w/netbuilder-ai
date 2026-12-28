import 'package:net_builder/services/voice_upload_budget.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test(
    'voice budget generalizes to different wording and declines ambiguous inputs',
    () {
      const call = VoiceUploadBudget.answer;
      const q =
          '3 concurrent VoIP calls at 77.125 kbps upstream each, overhead included. How much upstream bandwidth do we need?';
      expect(
        call(q, arabic: false),
        startsWith('Reserve 231.375 kbps upstream.'),
      );
      const ar =
          '٣ مكالمات متزامنة، كل واحدة تستهلك ٧٧٫١٢٥ كيلوبت بالثانية رفع مع الترويسات. كم نحتاج للرفع؟';
      expect(
        call(ar, arabic: true),
        startsWith('الرفع المطلوب: 231.375 كيلوبت بالثانية.'),
      );
      expect(
        call(q.replaceFirst('3 concurrent', '0 concurrent'), arabic: false),
        startsWith('Reserve 0 kbps upstream.'),
      );
      for (final unsafe in [
        q.replaceFirst('kbps', 'kBps'),
        q
            .replaceFirst('including overhead', 'excluding overhead')
            .replaceFirst('overhead included', 'overhead unknown'),
        q.replaceFirst('upstream', 'downstream'),
        q.replaceFirst('concurrent', 'daily'),
        'Build a network: $q',
        '$q Configure QoS.',
      ]) {
        expect(call(unsafe, arabic: false), isNull, reason: unsafe);
      }
    },
  );

  test(
    '40 frozen voice upload questions use only simultaneous upstream demand',
    () {
      final rows =
          (jsonDecode(
                    File(
                      '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .where((r) => r['family'] == 'voice-uplink')
              .toList();
      expect(rows, hasLength(40));
      final misses = <String>[];
      for (final r in rows) {
        final q = r['prompt'] as String;
        final a = OfflineAssistantService.reply(
          rawText: q,
          normalized: CasualEnglish.normalize(q),
          target: 'packet-tracer',
        );
        final expected = r['lang'] == 'en'
            ? 'Reserve ${r['expected']} kbps upstream.'
            : 'الرفع المطلوب: ${r['expected']} كيلوبت بالثانية.';
        if (!a.text.startsWith(expected) ||
            a.intent != 'howto' ||
            a.repairedPlan != null) {
          misses.add(r['id'] as String);
        }
      }
      expect(misses, isEmpty, reason: '${40 - misses.length}/40 passed');
    },
  );
}
