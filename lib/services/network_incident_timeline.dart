/// Compares explicitly supplied events; offset = device clock minus reference UTC.
abstract final class NetworkIncidentTimeline {
  static final _header = RegExp(
    r'^(?:incident timeline|network incident timeline|خط زمني للحادث|الخط الزمني للحادث)\s*[:：]?$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^(?:event|حدث)\s*:?\s+([a-z0-9_.-]{1,40})\s+([a-z0-9_.:/-]{1,80})\s+'
    r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z)\s+'
    r'([a-z0-9_-]{1,48})\s+offset=(unknown|[+-]?\d{1,6}s)\s+'
    r'uncertainty=(unknown|\d{1,6}s)$',
    caseSensitive: false,
  );

  static const _example =
      'event A R1 2026-12-29T10:00:00Z link-down offset=+3s uncertainty=1s';

  static String? reply(String raw, {required bool arabic}) {
    final firstBreak = raw.indexOf('\n');
    final first = firstBreak < 0 ? raw : raw.substring(0, firstBreak);
    if (!_header.hasMatch(first.trim())) return null;

    String help(String en, String ar) =>
        '${arabic ? ar : en}\n$_example\n${arabic ? 'الإزاحة هي قراءة الجهاز ناقص الزمن المرجعي. أدخل unknown إذا كانت الإزاحة أو دقتها مجهولة.' : 'Offset is the device clock minus reference UTC, not the time-zone offset. Use unknown for an unknown offset or uncertainty.'}';
    if (raw.length > 12000) {
      return help(
        'Input is too long; supply 2–12 event rows.',
        'النص طويل. أدخل من سطرين إلى 12 سطر أحداث.',
      );
    }
    final lines = raw
        .split('\n')
        .skip(1)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.length < 2 || lines.length > 12) {
      return help(
        'Supply 2–12 event rows, each with a unique event ID.',
        'أدخل من سطرين إلى 12 سطر أحداث، مع معرّف فريد لكل حدث.',
      );
    }
    final events = <_IncidentEvent>[];
    final ids = <String>{};
    for (var i = 0; i < lines.length; i++) {
      final row = _row.firstMatch(lines[i]);
      final deviceTime = row == null ? null : _strictUtc(row[3]!);
      if (row == null || deviceTime == null) {
        return help(
          'Invalid event row ${i + 1}; no timeline was calculated.',
          'سطر الحدث ${i + 1} غير صالح. لم يُحسب الخط الزمني.',
        );
      }
      final id = row[1]!;
      if (!ids.add(id.toLowerCase())) {
        return help(
          'Duplicate event ID $id; use different IDs.',
          'معرّف الحدث $id مكرر. استخدم معرّفات مختلفة.',
        );
      }
      final offset = _seconds(row[5]!);
      final radius = _seconds(row[6]!);
      final center = offset == null || radius == null
          ? null
          : deviceTime.subtract(Duration(seconds: offset));
      final delta = Duration(seconds: radius ?? 0);
      events.add(
        _IncidentEvent(
          id,
          row[2]!,
          row[4]!,
          center?.subtract(delta),
          center?.add(delta),
        ),
      );
    }

    // Do not sort by raw clock time. Overlapping intervals form a partial order:
    // two ambiguous events can both unambiguously precede a third.
    events.sort((a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()));
    final out = <String>[
      arabic
          ? 'نافذة الزمن المرجعي UTC لكل حدث (مرتبة حسب المعرّف، وليس الزمن):'
          : 'Reference UTC window per event (listed by ID, not time):',
      for (final e in events)
        '${e.id} [${e.device}, ${e.status}]: ${e.early == null ? (arabic ? 'غير معروف: مرجع الساعة أو عدم اليقين مفقود.' : 'unknown: missing clock offset or uncertainty.') : '${e.early!.toIso8601String()} .. ${e.late!.toIso8601String()}'}',
      arabic ? 'العلاقة الزمنية بين الأحداث:' : 'Time order between events:',
    ];
    for (var i = 0; i < events.length; i++) {
      final a = events[i];
      for (final b in events.skip(i + 1)) {
        if (a.early == null || b.early == null) {
          out.add(
            arabic
                ? '${a.id} / ${b.id}: ترتيب غير معروف (مرجع ساعة غير مؤكد).'
                : '${a.id} / ${b.id}: order unknown (uncalibrated clock).',
          );
        } else if (a.late!.isBefore(b.early!)) {
          out.add(arabic ? '${a.id} قبل ${b.id}.' : '${a.id} before ${b.id}.');
        } else if (b.late!.isBefore(a.early!)) {
          out.add(arabic ? '${b.id} قبل ${a.id}.' : '${b.id} before ${a.id}.');
        } else {
          out.add(
            arabic
                ? '${a.id} / ${b.id}: لا يمكن الجزم بالترتيب؛ النافذتان تتداخلان أو تتلامسان.'
                : '${a.id} / ${b.id}: order uncertain; windows overlap or touch.',
          );
        }
      }
    }
    out.add(
      arabic
          ? 'الأسبقية الزمنية لا تثبت السببية.'
          : 'Earlier does not mean causal; this timeline does not establish a root cause.',
    );
    return out.join('\n');
  }

  static int? _seconds(String raw) => raw.toLowerCase() == 'unknown'
      ? null
      : int.parse(raw.substring(0, raw.length - 1));

  static DateTime? _strictUtc(String raw) {
    final s = raw.toUpperCase();
    final t = DateTime.tryParse(s);
    if (t == null || !t.isUtc || t.year < 1 || t.year > 9998) return null;
    // DateTime.tryParse otherwise normalizes February 30 and 25:62:03.
    if (t.toIso8601String().substring(0, 19) != s.substring(0, 19)) return null;
    return t;
  }
}

class _IncidentEvent {
  const _IncidentEvent(
    this.id,
    this.device,
    this.status,
    this.early,
    this.late,
  );
  final String id;
  final String device;
  final String status;
  final DateTime? early;
  final DateTime? late;
}
