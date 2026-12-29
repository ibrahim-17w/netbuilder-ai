import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/chat_support_report.dart';
import 'package:net_builder/widgets/chat_support_report_dialog.dart';

const id = 'b444e2e8-420d-4d55-bad4-5fd17fc95b00';
const preview =
    'User:\nThe topology preview did not draw the expected interface.';

void main() {
  test('preview only includes recent chat text and removes credentials', () {
    final excerpt = ChatSupportReport.excerpt([
      const ChatMessage(role: 'system', text: 'private system content'),
      const ChatMessage(
        role: 'user',
        text:
            'router\npassword superSecret\nAuthorization: Bearer private-token',
      ),
      const ChatMessage(
        role: 'model',
        text:
            'checked\n-----BEGIN RSA PRIVATE KEY-----\nabcxyz\n-----END RSA PRIVATE KEY-----',
      ),
    ], arabic: false);
    expect(excerpt, contains('User:\nrouter'));
    expect(excerpt, contains('Assistant:\nchecked'));
    for (final forbidden in [
      'private system content',
      'superSecret',
      'private-token',
      'abcxyz',
    ]) {
      expect(excerpt, isNot(contains(forbidden)));
    }
    expect(ChatSupportReport.redact(excerpt), excerpt);
  });

  test(
    'recent excerpts respect size in UTF-8 without splitting characters',
    () {
      final excerpt = ChatSupportReport.excerpt(
        List.generate(
          25,
          (i) => ChatMessage(role: 'user', text: 'msg$i ${'👍' * 3999}'),
        ),
        arabic: false,
      );
      expect(ChatSupportReport.withinLimit(excerpt), isTrue);
      expect(excerpt, contains('msg24'));
      expect(excerpt, isNot(contains('msg0')));
      expect(excerpt, isNot(contains('\uFFFD')));
    },
  );

  test(
    'service posts only consent, reference and exact reviewed text',
    () async {
      final transport = MockClient((r) async {
        expect(r.url, ChatSupportReport.endpoint);
        expect(r.method, 'POST');
        expect(r.followRedirects, isFalse);
        expect(jsonDecode(r.body), {
          'consent': true,
          'reportId': id,
          'transcript': preview,
        });
        return http.Response(jsonEncode({'ok': true, 'id': id}), 201);
      });
      expect(
        await ChatSupportReport.send(
          transcript: preview,
          id: id,
          consent: true,
          client: transport,
        ),
        id,
      );
    },
  );

  test(
    'nothing leaves without consent or when sensitive text needs a second review',
    () async {
      var sent = 0;
      final transport = MockClient((_) async {
        sent++;
        return http.Response('{}', 500);
      });
      await expectLater(
        ChatSupportReport.send(
          transcript: preview,
          id: id,
          consent: false,
          client: transport,
        ),
        throwsFormatException,
      );
      await expectLater(
        ChatSupportReport.send(
          transcript: 'password sample123',
          id: id,
          consent: true,
          client: transport,
        ),
        throwsFormatException,
      );
      expect(sent, 0);
    },
  );

  test(
    'a generic success body or redirect cannot claim report receipt',
    () async {
      var count = 0;
      final transport = MockClient((_) async {
        count++;
        return count == 1
            ? http.Response('{"ok":true}', 200)
            : http.Response('', 302);
      });
      for (var i = 0; i < 2; i++) {
        await expectLater(
          ChatSupportReport.send(
            transcript: preview,
            id: id,
            consent: true,
            client: transport,
          ),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'website rejection identifies sensitive text without echoing it',
    () async {
      final transport = MockClient(
        (_) async =>
            http.Response('{"ok":false,"error":"review_required"}', 422),
      );
      await expectLater(
        ChatSupportReport.send(
          transcript: preview,
          id: id,
          consent: true,
          client: transport,
        ),
        throwsA(ChatSupportReportFailure.review),
      );
      expect(
        ChatSupportReport.redact('email: user@example.com'),
        'email: [redacted]',
      );
    },
  );

  test(
    'Arabic and generic credential labels are removed before request bytes',
    () async {
      const submitted =
          'كلمة المرور: syntheticArabic882\ntoken = syntheticToken883\npassword: [redacted].\nWarning: Basic syntheticAuth884';
      final reviewed = ChatSupportReport.redact(submitted);
      expect(reviewed, contains('Warning: [redacted]'));
      final transport = MockClient((request) async {
        for (final fragment in [
          'syntheticArabic882',
          'syntheticToken883',
          'syntheticAuth884',
        ]) {
          expect(request.body, isNot(contains(fragment)));
        }
        return http.Response(jsonEncode({'ok': true, 'id': id}), 200);
      });
      expect(
        await ChatSupportReport.send(
          transcript: reviewed,
          id: id,
          consent: true,
          client: transport,
        ),
        id,
      );
    },
  );

  Future<void> open(
    WidgetTester tester, {
    required Future<String> Function(String, String) send,
    bool Function()? canSend,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) => ChatSupportReportDialog(
                    initialText: preview,
                    canSend: canSend ?? () => true,
                    arabic: false,
                    submit: send,
                  ),
                ),
                child: const Text('Report'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
  }

  testWidgets('cancel does not send and the checked preview sends once', (
    tester,
  ) async {
    var sends = 0;
    Future<String> send(String actual, String id) async {
      sends++;
      expect(actual, preview);
      return id;
    }

    await open(tester, send: send);
    final button = find.byKey(const ValueKey('support-report-send'));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(sends, 0);
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(sends, 1);
    expect(button, findsNothing);
  });

  testWidgets('rechecks privacy settings before any network submission', (
    tester,
  ) async {
    var cloud = true;
    var sends = 0;
    await open(
      tester,
      canSend: () => cloud,
      send: (_, id) async {
        sends++;
        return id;
      },
    );
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    cloud = false;
    await tester.tap(find.byKey(const ValueKey('support-report-send')));
    await tester.pumpAndSettle();
    expect(sends, 0);
    expect(find.textContaining('privacy mode blocks'), findsOneWidget);
  });

  testWidgets(
    'edited credentials require fresh review and retries reuse reference',
    (tester) async {
      final refs = <String>[];
      await open(
        tester,
        send: (actual, id) async {
          expect(actual, 'password [redacted]');
          refs.add(id);
          if (refs.length == 1) throw StateError('unconfirmed');
          return id;
        },
      );
      await tester.enterText(find.byType(TextField), 'password openSesame');
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('support-report-send'));
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(refs, isEmpty);
      expect(find.textContaining('preview changed'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('did not confirm receipt'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(refs.length, 2);
      expect(refs.first, refs.last);
    },
  );
  testWidgets(
    'category-only reporting discards chat and requires consent again',
    (tester) async {
      final submitted = <String>[];
      await open(
        tester,
        send: (text, id) async {
          submitted.add(text);
          return id;
        },
      );
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('support-report-category-only')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Incorrect answer'));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('support-report-send'));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(submitted, ['Issue category: Incorrect answer']);
    },
  );
}
