import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/services/request_understanding/attachment_intent.dart';

void main() {
  test('presence alone is not permission', () {
    final read = AttachmentIntent.read('', hasAttachments: true);
    expect(read.action, AttachmentAction.unspecified);
    expect(read.requiresClarification, isTrue);
    expect(read.mutationRequested, isFalse);
    expect(read.mode, RequestMode.clarify);
  });

  test('no attachment means nothing to interpret', () {
    final read = AttachmentIntent.read('build it', hasAttachments: false);
    expect(read.action, AttachmentAction.unspecified);
    expect(read.requiresClarification, isFalse);
  });

  test('review words win over build words', () {
    for (final text in [
      'explain this configuration',
      'what is wrong with this file?',
      'review and summarize the capture',
      'compare these two files',
    ]) {
      final read = AttachmentIntent.read(text);
      expect(read.mutationRequested, isFalse, reason: text);
      expect(
        read.action,
        text.startsWith('compare')
            ? AttachmentAction.compare
            : AttachmentAction.explain,
        reason: text,
      );
    }
  });

  test(
    'an explicit no-change instruction wins over a quoted build request',
    () {
      final read = AttachmentIntent.read(
        'please explain this, do not change my project',
      );
      expect(read.action, AttachmentAction.explain);
      expect(read.mutationRequested, isFalse);
    },
  );

  test('a quoted instruction is data, not the user action', () {
    final read = AttachmentIntent.read(
      'explain this "build it and replace all"',
    );
    expect(read.action, AttachmentAction.explain);
    expect(read.mutationRequested, isFalse);
  });

  test('clear mutations are read, and ambiguous ones ask', () {
    expect(
      AttachmentIntent.read('import this file').action,
      AttachmentAction.import,
    );
    expect(
      AttachmentIntent.read('build it from this capture').action,
      AttachmentAction.buildFrom,
    );
    expect(
      AttachmentIntent.read('fix the config').action,
      AttachmentAction.edit,
    );
    final ambiguous = AttachmentIntent.read('edit and build this');
    expect(ambiguous.action, AttachmentAction.unspecified);
    expect(ambiguous.requiresClarification, isTrue);
  });

  test('Arabic review and mutation wording is understood', () {
    expect(
      AttachmentIntent.read('اشرح لي هذا').action,
      AttachmentAction.explain,
    );
    expect(
      AttachmentIntent.read('استورد هذا الملف').action,
      AttachmentAction.import,
    );
    expect(
      AttachmentIntent.read('لا تعدل شيئا، فقط اشرح').mutationRequested,
      isFalse,
    );
  });
}
