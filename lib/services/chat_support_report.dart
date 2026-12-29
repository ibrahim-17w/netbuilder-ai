import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import 'stored_privacy.dart';

enum ChatSupportReportFailure implements Exception {
  review,
  tooLarge,
  rateLimited,
  unconfirmed,
}

class ChatSupportReport {
  static final endpoint = Uri.https(
    'netbuilder.vercel.app',
    '/api/chat-report',
  );
  static const maxChars = 6000;
  static const maxBytes = 16000;
  static const excerptMessages = 10;
  static const _redacted = '[redacted]';

  static final _privateBlock = RegExp(
    r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z0-9 ]*PRIVATE KEY-----|$)',
    caseSensitive: false,
  );
  static final _credential = RegExp(
    r'''(?:\b(?:authorization|proxy-authorization|cookie|set-cookie|api[-_ ]?key|(?:(?:access|refresh|auth|id)[-_ ]?)?token|client[-_ ]?secret|password|passphrase|passwd|psk|community[-_ ]?string)\b|كلمة[ \t]+(?:المرور|السر)|مفتاح[ \t]+(?:واجهة[ \t]+البرمجة|API))[ \t]*["']?[ \t]*[:=][ \t]*[^\r\n]+''',
    caseSensitive: false,
  );
  static final _knownToken = RegExp(
    r'\b(?:(?:Bearer|Basic)[ \t]+[A-Za-z0-9_.~+/=-]+|(?:sk-[A-Za-z0-9_-]{12,}|AIza[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{14,}|github_pat_[A-Za-z0-9_]{14,}|xox[baprs]-[A-Za-z0-9-]{12,}|(?:AKIA|ASIA)[A-Z0-9]{16}))\b',
    caseSensitive: false,
  );
  static final _email = RegExp(
    r'(?<![\p{L}\p{N}.+_-])[\p{L}\p{N}.+_-]{1,254}@[\p{L}\p{N}-]{1,63}(?:\.[\p{L}\p{N}-]{1,63}){0,12}\.[\p{L}]{2,63}',
    unicode: true,
  );
  static final _uriUserInfo = RegExp(
    r'\b([a-z][a-z0-9+.-]{0,31}://)[^\s/@]+@',
    caseSensitive: false,
  );
  static final _path = RegExp(
    r'''(?:[A-Z]:\\(?:Users|Documents and Settings)\\[^\r\n"<>|]+|/(?:home|Users)/[^\r\n"'<> ]+)''',
    caseSensitive: false,
  );

  static String redact(String value) {
    final safe = value
        .replaceAll(_privateBlock, _redacted)
        .replaceAll(_credential, _redacted)
        .replaceAll(_knownToken, _redacted)
        .replaceAll(_email, _redacted)
        .replaceAllMapped(_uriUserInfo, (m) => '${m[1]}$_redacted@')
        .replaceAll(_path, _redacted)
        .replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]'), '');
    return (StoredPrivacy.redact(safe) as String).trim();
  }

  static String excerpt(List<ChatMessage> messages, {required bool arabic}) {
    final selected = messages.reversed
        .where(
          (m) =>
              (m.role == 'user' || m.role == 'model') &&
              m.text.trim().isNotEmpty,
        )
        .take(excerptMessages);
    final parts = <String>[];
    for (final message in selected) {
      // Redact the complete message before clipping, so a truncated key block
      // or escaped configuration cannot reveal the clipped secret.
      final label = message.isUser
          ? (arabic ? 'المستخدم' : 'User')
          : (arabic ? 'المساعد' : 'Assistant');
      final piece = '$label:\n${_clip(redact(message.text), 1800, 5500)}';
      final proposed = [piece, ...parts].join('\n\n');
      if (!withinLimit(proposed)) break;
      parts.insert(0, piece);
    }
    return parts.join('\n\n');
  }

  static String _clip(String value, int maxUnits, int maxUtf8) {
    final s = StringBuffer();
    var units = 0;
    var bytes = 0;
    for (final point in value.runes) {
      final addUnits = point <= 0xffff ? 1 : 2;
      final addBytes = point <= 0x7f
          ? 1
          : point <= 0x7ff
          ? 2
          : point <= 0xffff
          ? 3
          : 4;
      if (units + addUnits > maxUnits || bytes + addBytes > maxUtf8) {
        s.write('…');
        break;
      }
      s.writeCharCode(point);
      units += addUnits;
      bytes += addBytes;
    }
    return s.toString();
  }

  static bool withinLimit(String text) =>
      text.length <= maxChars && utf8.encode(text).length <= maxBytes;
  static String newId() => const Uuid().v4();

  static Future<String> send({
    required String transcript,
    required String id,
    required bool consent,
    http.Client? client,
  }) async {
    if (!consent ||
        !RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ).hasMatch(id) ||
        transcript.trim().length < 3 ||
        !withinLimit(transcript) ||
        transcript != redact(transcript)) {
      throw const FormatException(
        'The report needs a valid, redacted preview.',
      );
    }
    final transport = client ?? http.Client();
    try {
      return await (() async {
        final request = http.Request('POST', endpoint)
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json; charset=utf-8'
          ..body = jsonEncode({
            'consent': true,
            'reportId': id,
            'transcript': transcript,
          });
        final response = await transport.send(request);
        final bytes = <int>[];
        await for (final chunk in response.stream) {
          if (bytes.length + chunk.length > 4096) {
            throw const FormatException('Unexpected server response.');
          }
          bytes.addAll(chunk);
        }
        final decoded = jsonDecode(utf8.decode(bytes));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final code = decoded is Map ? decoded['error'] : null;
          throw switch ((response.statusCode, code)) {
            (422, 'review_required') => ChatSupportReportFailure.review,
            (413, _) => ChatSupportReportFailure.tooLarge,
            (429, _) => ChatSupportReportFailure.rateLimited,
            _ => ChatSupportReportFailure.unconfirmed,
          };
        }
        if (decoded is! Map || decoded['ok'] != true || decoded['id'] != id) {
          throw const FormatException('The server did not confirm the report.');
        }
        return id;
      })().timeout(const Duration(seconds: 18));
    } finally {
      if (client == null) transport.close();
    }
  }
}
