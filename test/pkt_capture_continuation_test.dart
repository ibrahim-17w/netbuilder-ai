import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/pkt_capture_continuation.dart';

void main() {
  const user = ChatMessage(
    role: 'user',
    text: 'Analyze this capture offline: lab.pkt',
    createdAt: 'u',
  );
  final assistant = ChatMessage(
    role: 'model',
    text: 'Audited',
    createdAt: 'm',
    actions: [
      ChatAction(
        kind: 'pkt_import_plan',
        summary: 'Import',
        payload: {'path': 'a/lab.pkt', 'name': 'lab.pkt'},
      ),
    ],
  );
  final saved = jsonEncode({
    'version': 1,
    'name': 'lab.pkt',
    'path': 'a/lab.pkt',
    'findings': [
      {'text': 'Two saved ports disagree.'},
    ],
  });
  String? reply(String text, List<ChatMessage> history, {String? capture}) =>
      PktCaptureContinuation.answer(
        text: text,
        attachments: const [],
        history: history,
        captureJson: capture ?? saved,
      );
  test('continuation uses a bounded factual saved finding', () {
    expect(
      reply('why is this happening?', [user, assistant]),
      contains('Two saved ports disagree.'),
    );
    expect(reply('ليش هيك؟', [user, assistant]), contains('المشكلة المسجلة'));
  });
  test(
    'no old or unrelated assistant, question, snapshot, or edit inherits audit',
    () {
      expect(reply('why is this happening?', [assistant]), isNull);
      expect(reply('why is this happening?', [user, assistant, user]), isNull);
      expect(
        reply(
          'why is this happening?',
          [user, assistant],
          capture: saved.replaceAll('a/lab.pkt', 'b/lab.pkt'),
        ),
        isNull,
      );
      expect(
        reply('why is this happening? fix it now', [user, assistant]),
        isNull,
      );
      expect(reply('why is my app crashing?', [user, assistant]), isNull);
    },
  );
}
