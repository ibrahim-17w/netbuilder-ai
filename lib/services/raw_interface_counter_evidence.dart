import 'interface_counter_trend.dart';

/// Adapts two named Cisco IOS show interfaces snapshots. Never runs commands.
abstract final class RawInterfaceCounterEvidence {
  static const _port = r'([A-Za-z][A-Za-z-]*\d[\d./:-]*)';
  static final _marker = RegExp(
    r'^(?:raw interface counters|عدادات الواجهة الخام)\s*:',
    caseSensitive: false,
  );
  static final _head = RegExp(
    r'^(?:raw interface counters|عدادات الواجهة الخام)\s*:$',
    caseSensitive: false,
  );
  static final _elapsed = RegExp(
    r'^elapsed seconds:\s*(\d{1,5})$',
    caseSensitive: false,
  );
  static final _epoch = RegExp(
    r'^(before|after) epoch:\s*([\w./:-]{1,64})$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(r'^([\w.-]{1,48})[>#]\s*(.*)$');
  static final _command = RegExp(
    '^show interfaces?\\s+$_port\$',
    caseSensitive: false,
  );
  static final _status = RegExp(
    '^$_port\\s+is\\s+(?:up|down|administratively down|reset),\\s+'
    r'line protocol is (?:up|down)(?:\s+\([A-Za-z0-9 _/-]+\))?$',
    caseSensitive: false,
  );
  static final _input = RegExp(
    r'^(\d{1,20})\s+input errors,\s*(\d{1,20})\s+CRC'
    r'(?:,\s+\d{1,20}\s+[a-z][a-z0-9 -]*)*$',
    caseSensitive: false,
  );
  static final _drops = RegExp(
    r'^(?:Input queue:\s+\d+/\d+/\d+(?:/\d+)?\s+'
    r'\(size/max/drops(?:/flushes)?\);\s+)?Total output drops:\s*(\d{1,20})$',
    caseSensitive: false,
  );
  static final _clear = RegExp(
    r'^Last clearing of "show interfaces?" counters\s+(never|\d{1,4}:\d\d:\d\d|(?:\d{1,4}[wdhms])+)$',
    caseSensitive: false,
  );
  static final _hms = RegExp(r'^(\d{1,4}):(\d\d):(\d\d)$');
  static final _max = (BigInt.one << 64) - BigInt.one;
  // Restrict incidental output to known classic IOS rows. Unknown platform
  // formats must not be mixed into an otherwise well-formed capture.
  static final _incidental = RegExp(
    r'^(?:Hardware is |Description: |Internet address is |Internet protocol processing |'
    r'Broadcast address is |MTU \d+ bytes|reliability \d+/\d+|'
    r'Encapsulation |Keepalive |(?:Full|Half|Auto)[ -]duplex|Auto-speed|'
    r'input flow-control |output flow-control |ARP type: |'
    r'Last input |Queueing strategy: |Output queue: |'
    r'\d+ (?:minute|second) (?:input|output) rate |'
    r'\d+ (?:packets input|packets output|no buffer|runts|giants|throttles|'
    r'watchdog|multicast|pause input|input pause|dribble condition|output errors|'
    r'unknown protocol drops|lost carrier|no carrier|pause output|output buffer failures)|'
    r'Received \d+ broadcasts|'
    r'Members in this channel:|'
    r'(?:media type|link type|speed|bandwidth) is )',
    caseSensitive: false,
  );

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 26000) return null;
    final lines = raw
        .split('\n')
        .map((s) => s.endsWith('\r') ? s.substring(0, s.length - 1) : s)
        .where((s) => s.trim().isNotEmpty && !s.trim().startsWith('```'))
        .toList();
    final start = lines.indexWhere((s) => _marker.hasMatch(s.trim()));
    if (start < 0) return null;
    String say(String en, String ar) => arabic ? ar : en;
    final help = say(
      'Use Raw interface counters:, Elapsed seconds: <N>, Before epoch: <generation> '
          'and After epoch: <generation>, then exactly two named IOS '
          'show interfaces <port> captures of the same device and interface. '
          'Use unknown for unverified continuity; do not mix platform formats or commands.',
      'استخدم «عدادات الواجهة الخام:» ثم Elapsed seconds وBefore epoch وAfter epoch '
          'ثم مخرجي IOS لأمر show interfaces <port> بنفس اسم الجهاز والواجهة. '
          'اكتب unknown عندما لا تكون استمرارية العداد مؤكدة؛ لا تخلط صيغ الأجهزة والأوامر.',
    );
    if (!_head.hasMatch(lines[start].trim()) ||
        (start != 0 &&
            !(start == 1 &&
                lines.first.length <= 150 &&
                (lines.first.trim().endsWith('?') ||
                    lines.first.trim().endsWith('؟')))) ||
        lines.length < start + 8 ||
        lines.length > 180) {
      return help;
    }
    final elapsedText = _elapsed.firstMatch(lines[start + 1].trim())?[1];
    final elapsed = elapsedText == null ? null : int.parse(elapsedText);
    final before = _epoch.firstMatch(lines[start + 2].trim());
    final after = _epoch.firstMatch(lines[start + 3].trim());
    if (elapsed == null ||
        elapsed < 1 ||
        elapsed > 86400 ||
        before == null ||
        before[1]!.toLowerCase() != 'before' ||
        after == null ||
        after[1]!.toLowerCase() != 'after') {
      return help;
    }
    final epochs = (before[2]!, after[2]!);
    final captures = <_Capture>[];
    _Capture? current;
    for (final original in lines.skip(start + 4)) {
      final line = original.trim();
      final prompt = _prompt.firstMatch(line);
      if (prompt != null) {
        final device = prompt[1]!;
        final command = prompt[2]!;
        if (command.isEmpty) {
          if (current == null ||
              device.toLowerCase() != current.device.toLowerCase()) {
            return help;
          }
          current = null;
          continue;
        }
        final show = _command.firstMatch(command);
        if (show == null || captures.length == 2) return help;
        current = _Capture(device, show[1]!, original);
        captures.add(current);
      } else {
        if (current == null || !current.read(original)) return help;
      }
    }
    if (captures.length != 2) return help;
    final a = captures[0], b = captures[1];
    if (a.device.toLowerCase() != b.device.toLowerCase() ||
        _canonical(a.port) != _canonical(b.port) ||
        a.status == null ||
        b.status == null) {
      return help;
    }
    final exactIdentity = '${a.device}/${_canonical(a.port)}';
    if (exactIdentity.length > 64) return help;
    final common = a.counts.keys.where(b.counts.containsKey).toList();
    if (common.isEmpty) {
      return say(
        'The captures identify the same port, but do not have a common supported '
            'Cisco counter row. Provide both original input-errors/CRC or Total output drops rows.',
        'اللقطتان للمنفذ نفسه لكن لا يوجد سطر عداد Cisco مدعوم ومشترك. '
            'أرسل سطري input-errors/CRC أو Total output drops من الطرفين.',
      );
    }
    final decreased = common.any((name) => b.counts[name]! < a.counts[name]!);
    final clearingMismatch = _clearMismatch(
      a.clearMarker,
      b.clearMarker,
      elapsed,
    );
    final continuity =
        epochs.$1 == epochs.$2 &&
        epochs.$1.toLowerCase() != 'unknown' &&
        !decreased &&
        !clearingMismatch;
    final result = <String>[
      say(
        'Named source: $exactIdentity. Reported interval: $elapsed seconds.',
        'المصدر المحدد: $exactIdentity. النافذة المعطاة: $elapsed ثانية.',
      ),
    ];
    if (!continuity) {
      result.add(
        say(
          'Counter continuity is not established, so no delta or rate is reported.'
              '${decreased ? ' At least one cumulative counter decreased.' : ''}'
              '${clearingMismatch ? ' The reported last-clear ages conflict with continuity.' : ''}'
              ' Check for a counter clear, reboot, wrap, or changed interface identity.',
          'استمرارية العدادات غير مؤكدة؛ لذلك لا نعرض الفرق أو المعدل.'
              '${decreased ? ' انخفض عداد تراكمي واحد على الأقل.' : ''}'
              '${clearingMismatch ? ' وقت تصفير العدادات يتعارض مع الاستمرارية.' : ''}'
              ' تحقق من التصفير أو إعادة التشغيل أو التفاف العداد أو تغيّر الواجهة.',
        ),
      );
    } else {
      final trend = InterfaceCounterTrend.reply(
        [
          'Interface counter trend:',
          'Elapsed seconds: $elapsed',
          for (final name in common)
            '$exactIdentity $name ${a.counts[name]} ${b.counts[name]} ${epochs.$1} ${epochs.$2}',
        ].join('\n'),
        arabic: arabic,
      );
      if (trend != null) result.add(trend);
    }
    final missing = {
      ...a.counts.keys,
      ...b.counts.keys,
    }.difference(common.toSet());
    if (missing.isNotEmpty) {
      result.add(
        say(
          'Not compared (missing on one side): ${missing.join(', ')}.',
          'لم تتم المقارنة لغياب العداد في لقطة: ${missing.join(', ')}.',
        ),
      );
    }
    result.add(
      say(
        'Relevant IOS source rows, as pasted:',
        'سطور IOS ذات الصلة كما وردت:',
      ),
    );
    for (final (label, capture) in [
      (say('Before', 'قبل'), a),
      (say('After', 'بعد'), b),
    ]) {
      result.add(
        '$label:\n```text\n${[capture.command, ...capture.source].join('\n')}\n```',
      );
    }
    return result.join('\n');
  }

  static bool _clearMismatch(String? before, String? after, int elapsed) {
    if (before == null || after == null) return false;
    if (before == 'never' || after == 'never') return before != after;
    int? seconds(String input) {
      final value = _hms.firstMatch(input);
      if (value == null) return null;
      final minutes = int.parse(value[2]!);
      final seconds = int.parse(value[3]!);
      if (minutes > 59 || seconds > 59) return null;
      return int.parse(value[1]!) * 3600 + minutes * 60 + seconds;
    }

    final first = seconds(before), last = seconds(after);
    return first != null && last != null && (last - first - elapsed).abs() > 2;
  }

  static String _canonical(String raw) {
    final lower = raw.toLowerCase();
    const short = {
      'gigabitethernet': 'gi',
      'tengigabitethernet': 'te',
      'fastethernet': 'fa',
      'ethernet': 'eth',
      'twentyfivegige': 'twe',
      'fortygigabitethernet': 'fo',
      'fortygige': 'fo',
      'hundredgige': 'hu',
      'port-channel': 'po',
      'loopback': 'lo',
      'serial': 'se',
      'vlan': 'vl',
    };
    for (final name in short.keys) {
      if (lower.startsWith(name)) {
        return short[name]! + lower.substring(name.length);
      }
    }
    return lower;
  }
}

final class _Capture {
  _Capture(this.device, this.port, this.command);

  final String device;
  final String port;
  final String command;
  final counts = <String, BigInt>{};
  final source = <String>[];
  String? status;
  String? clearMarker;

  bool read(String original) {
    final line = original.trim();
    if (RawInterfaceCounterEvidence._status.firstMatch(line) case final row?) {
      if (status != null ||
          RawInterfaceCounterEvidence._canonical(row[1]!) !=
              RawInterfaceCounterEvidence._canonical(port)) {
        return false;
      }
      status = line;
    } else if (status == null) {
      return false;
    } else if (RawInterfaceCounterEvidence._input.firstMatch(line)
        case final row?) {
      if (!_insert('input-errors', row[1]!) || !_insert('crc', row[2]!)) {
        return false;
      }
    } else if (RawInterfaceCounterEvidence._drops.firstMatch(line)
        case final row?) {
      if (!_insert('output-drops', row[1]!)) return false;
    } else if (RawInterfaceCounterEvidence._clear.firstMatch(line)
        case final row?) {
      if (clearMarker != null) return false;
      clearMarker = row[1]!.toLowerCase();
    } else {
      return RawInterfaceCounterEvidence._incidental.hasMatch(line);
    }
    source.add(original);
    return true;
  }

  bool _insert(String name, String raw) {
    final n = BigInt.parse(raw);
    if (n > RawInterfaceCounterEvidence._max || counts.containsKey(name)) {
      return false;
    }
    counts[name] = n;
    return true;
  }
}
