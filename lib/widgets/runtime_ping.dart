import 'dart:io';
import 'package:flutter/material.dart';
import '../services/request_understanding/artifact_evidence_service.dart';
import '../services/pkt_build_job_service.dart';

/// Accept a complete lossless Packet Tracer PC transcript for one destination.
/// Never promote an old success when the latest command failed.
String? verifiedPingTarget(String text, Set<String> allowed) {
  final attempts = RegExp(
    r'^\s*(?:[A-Z]:\\>)?ping[ \t]+(?!statistics\b)(\S+)',
    caseSensitive: false,
    multiLine: true,
  ).allMatches(text);
  if (attempts.isEmpty) return null;
  final command = attempts.last;
  final target = command[1]!;
  if (!allowed.contains(target)) return null;
  final tail = text.substring(command.end);
  final ip = RegExp.escape(target);
  final replies = RegExp(
    '^Reply from $ip: bytes=[0-9]+ time[=<][0-9]+ms TTL=[0-9]+',
    multiLine: true,
    caseSensitive: false,
  ).allMatches(tail);
  if (replies.length != 4) return null;
  final stats = RegExp(
    'Ping statistics for $ip:'
    r'\s+Packets: Sent = 4, Received = 4, Lost = 0 \(0% loss\)',
    caseSensitive: false,
  ).firstMatch(tail);
  return stats != null && stats.start > replies.last.end ? target : null;
}

Future<void> checkRuntimePing(
  BuildContext context,
  PktBuildJobEntry entry,
  Set<String> addresses,
) async {
  final ar = Localizations.localeOf(context).languageCode == 'ar';
  String text = '';
  final target = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(ar ? 'فحص اتصال مباشر' : 'Check live ping'),
      content: Column(
        children: [
          Text(
            ar
                ? 'الصق نتيجة ping كاملة من حاسوب في هذا الملف. يُفحص مسار واحد فقط.'
                : 'Paste the full PC ping transcript from this file, including the command. This checks one destination using your supplied output.',
          ),
          TextField(
            minLines: 4,
            maxLines: 10,
            textDirection: TextDirection.ltr,
            onChanged: (v) => text = v,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: Text(ar ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(c, verifiedPingTarget(text, addresses) ?? ''),
          child: Text(ar ? 'تحقق' : 'Check'),
        ),
      ],
    ),
  );
  if (target == null || !context.mounted) return;
  String result = ar
      ? 'لم يتم التحقق. يجب أن تصل الردود الأربعة من عنوان في الخطة.'
      : 'Unverified. The last ping must show four replies from a planned address and zero loss.';
  if (target.isNotEmpty) {
    try {
      final current = await ArtifactEvidenceService.contentHash(
        File(entry.filePath),
      );
      result = current != entry.artifactHash
          ? (ar ? 'تغيّر الملف.' : 'File changed. Recheck the build.')
          : (ar
                ? 'تم التحقق من اتصال $target فقط حسب النص المقدم.'
                : 'Runtime verified for ping to $target only · 4/4 replies in supplied output. The file hash matches. Transcript origin is unconfirmed.');
    } on FileSystemException {
      result = ar ? 'تعذّرت قراءة الملف.' : 'Cannot read the saved file.';
    }
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(result),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(ar ? 'إغلاق' : 'Close'),
          ),
        ],
      ),
    );
  }
}
