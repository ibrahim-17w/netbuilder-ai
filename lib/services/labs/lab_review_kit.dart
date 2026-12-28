import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../pkt_analysis_chat.dart';

class LabPairIntent {
  const LabPairIntent(this.from, this.to, {required this.allow});
  final String from, to;
  final bool allow;
  List<Object> get json => [from, to, allow];
  static LabPairIntent? read(Object? value) {
    if (value is! List ||
        value.length != 3 ||
        value[0] is! String ||
        value[1] is! String ||
        value[2] is! bool) {
      return null;
    }
    final a = value[0] as String, b = value[1] as String;
    if (a.isEmpty || b.isEmpty || a == b) return null;
    return LabPairIntent(a, b, allow: value[2] as bool);
  }
}

enum LabPairOutcome { matches, differs, unknown }

class LabReviewKit {
  static bool hasIdentity(String s) =>
      RegExp(r'^[a-f0-9]{64}$', caseSensitive: false).hasMatch(s);
  static String _key(String original) => 'lab_pair_intents_v1:$original';
  static Future<List<LabPairIntent>> load(String original) async {
    if (!hasIdentity(original)) return [];
    final raw = (await SharedPreferences.getInstance()).getString(
      _key(original),
    );
    if (raw == null) return [];
    try {
      final data = jsonDecode(raw);
      if (data is List) {
        return data.map(LabPairIntent.read).whereType<LabPairIntent>().toList();
      }
    } on FormatException {
      return [];
    }
    return [];
  }

  static Future<bool> save(String original, List<LabPairIntent> checks) async {
    if (!hasIdentity(original)) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(
      _key(original),
      jsonEncode(checks.map((x) => x.json).toList()),
    );
  }

  static LabPairOutcome evaluate(
    Map<String, dynamic> snapshot,
    LabPairIntent intent,
  ) {
    final names = [
      for (final d in (snapshot['devices'] as List? ?? []))
        if (d is Map) '${d['name']}'.trim().toLowerCase(),
    ];
    for (final name in [intent.from, intent.to]) {
      if (names.where((n) => n == name.trim().toLowerCase()).length != 1) {
        return LabPairOutcome.unknown;
      }
    }
    final status = PktAnalysisChat.checkPing(
      snapshot,
      source: intent.from,
      destination: intent.to,
    ).pingStatus;
    if (status == PktPingStatus.inconclusive) return LabPairOutcome.unknown;
    return ((status == PktPingStatus.likelyReachable) == intent.allow)
        ? LabPairOutcome.matches
        : LabPairOutcome.differs;
  }

  // A report is composed from allowlisted fields. Do not redact a raw text dump.
  static String handoff({
    required String hash,
    required int devices,
    required int links,
    required List<LabPairIntent> pairs,
    required List<LabPairOutcome> outcomes,
    required bool arabic,
  }) {
    String t(String en, String ar) => arabic ? ar : en;
    final aliases = <String, int>{};
    String endpoint(String s) =>
        'E${aliases.putIfAbsent(s, () => aliases.length + 1)}';
    final fingerprint = RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash)
        ? hash.substring(0, 12)
        : t('unavailable', 'غير متوفر');
    final rows = <String>[
      t(
        '# NetBuilder local troubleshooting handoff',
        '# تقرير تشخيص محلي من NetBuilder',
      ),
      '${t("Revision fingerprint", "بصمة النسخة")}: $fingerprint',
      '${t("Devices", "الأجهزة")}: $devices; ${t("cables", "الكابلات")}: $links',
      t(
        'Source: saved file only. No packets sent.',
        'المصدر: الملف المحفوظ فقط. لم يتم إرسال حزم.',
      ),
      for (var i = 0; i < pairs.length; i++)
        '${endpoint(pairs[i].from)} -> ${endpoint(pairs[i].to)}: ${pairs[i].allow ? t("expected allowed", "المتوقع: مسموح") : t("expected isolated", "المتوقع: معزول")} / ${switch (i < outcomes.length ? outcomes[i] : LabPairOutcome.unknown) {
          LabPairOutcome.matches => t("matches offline", "يطابق التقدير المحلي"),
          LabPairOutcome.differs => t("differs offline", "يخالف التقدير المحلي"),
          _ => t("not established", "غير مثبت"),
        }}',
      t(
        'Runtime: not checked by this report. Next: verify each expected outcome in Packet Tracer.',
        'لم يتحقق التقرير من التشغيل. تحقّق من كل نتيجة متوقعة في Packet Tracer.',
      ),
    ];
    return '${rows.join("\n")}\n';
  }
}
