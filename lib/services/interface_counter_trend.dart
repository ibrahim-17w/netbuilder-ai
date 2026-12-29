/// Computes per-counter changes only for comparable, typed snapshot rows.
abstract final class InterfaceCounterTrend {
  static final _field = RegExp(
    r'^([A-Za-z0-9][A-Za-z0-9_.:/-]{0,63})\s+'
    r'(crc|input-errors|output-drops|fec-uncorrectable)\s+'
    r'(\d{1,20})\s+(\d{1,20})\s+'
    r'([A-Za-z0-9_.:/-]{1,64})\s+([A-Za-z0-9_.:/-]{1,64})$',
    caseSensitive: false,
  );
  static final _period = RegExp(
    r'^elapsed seconds:\s*(\d{1,7})$',
    caseSensitive: false,
  );
  static final _max = (BigInt.one << 64) - BigInt.one;

  static String? reply(String raw, {required bool arabic}) {
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final start = lines.indexWhere(
      (s) => s.toLowerCase() == 'interface counter trend:',
    );
    if (start < 0 ||
        start > 1 ||
        (start == 1 && !RegExp(r'^.{1,160}[?؟]$').hasMatch(lines.first))) {
      return null;
    }
    final help = say(
      'Use elapsed seconds, then one row per counter: stable-device/interface counter before after epoch-before epoch-after. Epoch must change with a reset, counter clear, or identity change; use unknown if not verified.',
      'أدخل المدة بالثواني ثم سطراً لكل عدّاد: معرّف الجهاز/الواجهة، نوع العدّاد، القيمة قبل وبعد، ومعرّفا فترة العدّ. يجب أن يتغير المعرّف عند تصفير العدّاد أو تغيير الهوية؛ اكتب unknown عند عدم التحقق.',
    );
    if (lines.length < start + 3 || lines.length > start + 34) return help;
    final elapsed = int.tryParse(
      _period.firstMatch(lines[start + 1])?[1] ?? '',
    );
    if (elapsed == null || elapsed < 1 || elapsed > 86400) return help;
    final seen = <(String, String)>{};
    final rows = <({String id, String counter, BigInt? delta})>[];
    for (final line in lines.skip(start + 2)) {
      final m = _field.firstMatch(line);
      if (m == null) return help;
      final id = m[1]!;
      final counter = m[2]!.toLowerCase();
      final before = BigInt.parse(m[3]!);
      final after = BigInt.parse(m[4]!);
      if (!id.contains('/') ||
          id.startsWith('/') ||
          id.endsWith('/') ||
          !seen.add((id.toLowerCase(), counter)) ||
          before > _max ||
          after > _max) {
        return help;
      }
      final epoch = m[5]!;
      final consistent =
          epoch == m[6] && epoch.toLowerCase() != 'unknown' && after >= before;
      rows.add((
        id: id,
        counter: counter,
        delta: consistent ? after - before : null,
      ));
    }
    rows.sort((a, b) {
      if (a.counter != b.counter) return a.counter.compareTo(b.counter);
      return (b.delta ?? -BigInt.one).compareTo(a.delta ?? -BigInt.one);
    });
    return [
      for (final row in rows)
        if (row.delta == null)
          say(
            '${row.id} ${row.counter}: no rate. The samples may cross a reset, wrap, counter clear, or identity change.',
            '${row.id} ${row.counter}: لا معدل؛ قد تتضمن العينتان تصفيراً أو التفافاً للعدّاد أو تغيراً في الهوية.',
          )
        else
          say(
            '${row.id} ${row.counter}: +${row.delta} over $elapsed s (${(row.delta!.toDouble() * 60 / elapsed).toStringAsFixed(2)}/min).',
            '${row.id} ${row.counter}: +${row.delta} خلال $elapsed ثانية (${(row.delta!.toDouble() * 60 / elapsed).toStringAsFixed(2)}/دقيقة).',
          ),
      say(
        'Compare rates only for the same counter type. Growth identifies where to look first, not the cause; zero growth applies only to this interval.',
        'قارن المعدلات للعدّادات من النوع نفسه فقط. الزيادة تحدد أين تبدأ الفحص، لا سبب العطل؛ وعدم الزيادة يخص هذه الفترة فقط.',
      ),
    ].join('\n');
  }
}
