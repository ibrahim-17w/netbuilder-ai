/// Reads pasted IOS XE show policy-map interface counters for one named class.
/// Never reads a device or modifies a plan. Output grammar is based on Cisco
/// IOS XE ASR interface-drop troubleshooting guidance, document 224129.
abstract final class QosPolicyCounterEvidence {
  static final _title = RegExp(
    r'^(?:qos counter evidence|أدلة عدادات جودة الخدمة)\s*:\s*$',
    caseSensitive: false,
  );
  static final _capture = RegExp(
    r'^capture\s+([ab]):\s+([a-z0-9_.-]{1,80})\s+(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z)$',
    caseSensitive: false,
  );
  static final _klass = RegExp(
    r'^class:\s*([a-z0-9_.-]{1,80})$',
    caseSensitive: false,
  );
  static final _continuity = RegExp(
    r'^continuity:\s*(confirmed|unknown|reset)$',
    caseSensitive: false,
  );
  static final _interface = RegExp(
    r'^(?:(?:interface\s*:\s*)?)(gigabitethernet|gi|tengigabitethernet|te|fastethernet|fa|ethernet|eth|port-channel|po|tunnel|tu|vlan)\s*(\d+(?:/\d+){0,3}(?:\.\d+)?)$',
    caseSensitive: false,
  );
  static final _policy = RegExp(
    r'^service-policy\s+(input|output):\s*([a-z0-9_.-]{1,96})$',
    caseSensitive: false,
  );
  static final _classMap = RegExp(
    r'^class-map:\s*([a-z0-9_.-]{1,80})\s*\((match-any|match-all)\)$',
    caseSensitive: false,
  );
  static final _queue = RegExp(
    r'^\(queue depth/total drops/no-buffer drops\)\s+(\d{1,20})/(\d{1,20})/(\d{1,20})$',
    caseSensitive: false,
  );
  static final _priority = RegExp(
    r'^priority:\s*[^,]{1,60},\s*b/w exceed drops:\s*(\d{1,20})$',
    caseSensitive: false,
  );
  static final _count = RegExp(
    r'^(\d{1,20})\s+packets,\s+(\d{1,20})\s+bytes$',
    caseSensitive: false,
  );
  static final _output = RegExp(
    r'^\(pkts output/bytes output\)\s+(\d{1,20})/(\d{1,20})$',
    caseSensitive: false,
  );
  static final _match = RegExp(
    r'^(?:match:|queue limit|police:|shape:|bandwidth\s|priority:)',
    caseSensitive: false,
  );
  static final _maxCounter = BigInt.parse('18446744073709551615');
  static const _aliases = {
    'gigabitethernet': 'gi',
    'tengigabitethernet': 'te',
    'fastethernet': 'fa',
    'ethernet': 'eth',
    'port-channel': 'po',
    'tunnel': 'tu',
  };
  static const _en = {
    'matched': 'matched packets',
    'bytes': 'matched bytes',
    'out': 'output packets',
    'outBytes': 'output bytes',
    'total': 'queue total drops',
    'buffer': 'queue no-buffer drops',
    'excess': 'priority bandwidth-exceed drops',
  };
  static const _ar = {
    'matched': 'حزم مطابقة',
    'bytes': 'بايتات مطابقة',
    'out': 'حزم خرجت',
    'outBytes': 'بايتات خرجت',
    'total': 'إجمالي إسقاطات الطابور',
    'buffer': 'إسقاطات نفاد الذاكرة المؤقتة',
    'excess': 'إسقاطات تجاوز عرض نطاق الأولوية',
  };

  static String? reply(String raw, {required bool arabic}) {
    String t(String en, String ar) => arabic ? ar : en;
    final split = raw.indexOf('\n');
    if (!_title.hasMatch((split < 0 ? raw : raw.substring(0, split)).trim())) {
      return null;
    }
    String guide() => t(
      'Use Class: VOICE, optionally Continuity: confirmed|unknown|reset, then Capture A: R1 2026-12-29T09:00:00Z followed by the complete show policy-map interface output. For comparison, add Capture B with a later UTC timestamp. Confirm continuity only when the policy/class configuration and counter epoch did not change.',
      'اكتب Class: VOICE، ثم اختيارياً Continuity: confirmed|unknown|reset. ابدأ القراءة بـ Capture A: R1 2026-12-29T09:00:00Z وألصق خرج show policy-map interface كاملاً. للمقارنة أضف Capture B بوقت UTC أحدث. أكّد الاستمرارية فقط إن لم يتغيّر إعداد الفئة والسياسة أو تُصفّر العدادات.',
    );
    if (raw.length > 24000 || split < 0) return guide();
    final blocks = <_Capture>[];
    String? wanted;
    String? continuity;
    for (final sourceLine in raw.split('\n').skip(1)) {
      final line = sourceLine.trim();
      if (line.isEmpty) continue;
      final capture = _capture.firstMatch(line);
      if (capture != null) {
        final iso = capture[3]!.toUpperCase();
        final time = DateTime.tryParse(iso);
        if (time == null ||
            time.year < 1 ||
            time.year > 9998 ||
            time.toIso8601String() != iso.replaceFirst('Z', '.000Z') ||
            capture[1]!.toLowerCase() != (blocks.isEmpty ? 'a' : 'b') ||
            blocks.length >= 2) {
          return guide();
        }
        blocks.add(_Capture(capture[2]!, time));
      } else if (blocks.isEmpty) {
        final c = _klass.firstMatch(line);
        final k = _continuity.firstMatch(line);
        if (c != null && wanted == null) {
          wanted = c[1];
        } else if (k != null && continuity == null) {
          continuity = k[1]!.toLowerCase();
        } else {
          return guide();
        }
      } else if (blocks.last.lines.length < 260) {
        blocks.last.lines.add(line);
      } else {
        return guide();
      }
    }
    if (wanted == null || blocks.isEmpty) return guide();
    final snapshots = blocks.map((block) => _read(block, wanted!)).toList();
    if (snapshots.any((snapshot) => snapshot == null)) {
      return t(
        'Capture incomplete, ambiguous or unsupported. Paste one full interface, policy and unambiguous class per block. Nested policies and missing class counters are not compared.',
        'القراءة ناقصة أو ملتبسة أو غير مدعومة. ألصق واجهة وسياسة وفئة واحدة واضحة في كل كتلة. لا نقارن السياسات المتداخلة أو العدادات الناقصة.',
      );
    }
    final a = snapshots.first!;
    final b = snapshots.length == 2 ? snapshots.last! : null;
    final labels = arabic ? _ar : _en;
    String description(String tag, _Snapshot s) =>
        '$tag · ${s.device} ${s.iface} ${s.direction} / ${s.policy} / ${s.name}\n'
        '${s.values.entries.map((e) => '${labels[e.key]}: ${e.value}').join(' · ')}'
        '${s.depth == null ? '' : ' · ${t('queue depth (instant)', 'عمق الطابور اللحظي')}: ${s.depth}'}';
    final answer = <String>[
      description('A', a),
      if (b != null) description('B', b),
    ];
    if (b == null) {
      answer.add(
        t(
          'One cumulative snapshot; no change over time can be inferred.',
          'لقطة تراكمية واحدة؛ لا يمكن تحديد التغيّر مع الزمن.',
        ),
      );
    } else if (a.scope != b.scope ||
        a.selectors != b.selectors ||
        a.values.keys.toSet().difference(b.values.keys.toSet()).isNotEmpty ||
        b.values.keys.toSet().difference(a.values.keys.toSet()).isNotEmpty) {
      answer.add(
        t(
          'Scope or reported counters differ; no interval comparison.',
          'نطاق القراءتين أو العدادات مختلف؛ لا توجد مقارنة زمنية.',
        ),
      );
    } else if (!b.time.isAfter(a.time)) {
      answer.add(
        t(
          'Capture B must be later than capture A; no interval comparison.',
          'يجب أن تكون القراءة B أحدث من A؛ لا توجد مقارنة زمنية.',
        ),
      );
    } else if (a.values.entries.any((e) => b.values[e.key]! < e.value)) {
      answer.add(
        t(
          'A counter fell. Reset, rollover, or incompatible readings are possible; no delta reported.',
          'انخفض أحد العدادات. قد يكون صُفّر أو التفّ أو اختلفت القراءتان؛ لم يُحسب فرق.',
        ),
      );
    } else if (continuity != 'confirmed') {
      answer.add(
        t(
          'Counter continuity is not confirmed. No delta reported.',
          'استمرارية العدادات غير مؤكدة؛ لم يُحسب فرق.',
        ),
      );
    } else {
      final seconds = b.time.difference(a.time).inSeconds;
      final deltas = a.values.entries.map(
        (e) => '${labels[e.key]}: +${b.values[e.key]! - e.value}',
      );
      answer.add(
        t(
          'Change over $seconds seconds: ${deltas.join(' · ')}',
          'التغيّر خلال $seconds ثانية: ${deltas.join(' · ')}',
        ),
      );
    }
    answer.add(
      t(
        'These are counters for this class and direction, not proof of which flow was affected or why. Do not add total, no-buffer, and priority drops together. Correlate the same time window with traffic classification and measured symptoms; no network changes were made.',
        'هذه عدادات للفئة والاتجاه المحدّدين، ولا تثبت أي تدفّق تضرّر أو سبب ذلك. لا تجمع إجمالي الإسقاطات وإسقاطات نفاد الذاكرة وتجاوز الأولوية. قارِن التصنيف والأعراض المقاسة في الفترة نفسها؛ لم يُغيّر أي إعداد للشبكة.',
      ),
    );
    return answer.join('\n');
  }

  static _Snapshot? _read(_Capture capture, String wanted) {
    String? iface, direction, policy, selected, mode;
    String? currentClass;
    var classMatches = 0;
    final selectors = <String>[];
    var badValue = false;
    final values = <String, BigInt>{};
    BigInt? depth;
    bool add(String key, String raw) {
      final count = BigInt.tryParse(raw);
      if (count == null || count > _maxCounter || values.containsKey(key)) {
        return false;
      }
      values[key] = count;
      return true;
    }

    for (final line in capture.lines) {
      final i = _interface.firstMatch(line);
      if (i != null) {
        if (iface != null || direction != null) return null;
        final kind = i[1]!.toLowerCase();
        iface = '${_aliases[kind] ?? kind}${i[2]}';
        continue;
      }
      final p = _policy.firstMatch(line);
      if (p != null) {
        if (policy != null || iface == null) return null;
        direction = p[1]!.toLowerCase();
        policy = p[2]!;
        continue;
      }
      if (line.toLowerCase().startsWith('service-policy')) return null;
      final c = _classMap.firstMatch(line);
      if (c != null) {
        if (policy == null) return null;
        currentClass = c[1]!;
        if (currentClass == wanted) {
          classMatches++;
          selected = currentClass;
          mode = c[2]!.toLowerCase();
        }
        continue;
      }
      if (line.toLowerCase().startsWith('class-map')) return null;
      if (currentClass != wanted) continue;
      final q = _queue.firstMatch(line);
      final priority = _priority.firstMatch(line);
      final matched = _count.firstMatch(line);
      final output = _output.firstMatch(line);
      if (_match.hasMatch(line)) {
        selectors.add(
          line.toLowerCase().replaceFirst(
            RegExp(r',\s*b/w exceed drops:.*$'),
            '',
          ),
        );
      }
      if (q != null) {
        if (depth != null || !add('total', q[2]!) || !add('buffer', q[3]!)) {
          return null;
        }
        depth = BigInt.tryParse(q[1]!);
        if (depth == null || depth > _maxCounter) return null;
      } else if (priority != null) {
        if (!add('excess', priority[1]!)) return null;
      } else if (matched != null) {
        if (!add('matched', matched[1]!) || !add('bytes', matched[2]!)) {
          return null;
        }
      } else if (output != null) {
        if (!add('out', output[1]!) || !add('outBytes', output[2]!)) {
          return null;
        }
      } else if (line.toLowerCase().contains(
            'queue depth/total drops/no-buffer drops',
          ) ||
          line.toLowerCase().contains('priority:') &&
              line.toLowerCase().contains('b/w exceed drops:')) {
        badValue = true;
      }
    }
    if (badValue ||
        classMatches != 1 ||
        iface == null ||
        policy == null ||
        direction == null ||
        selected == null ||
        mode == null ||
        !(values.containsKey('total') || values.containsKey('excess'))) {
      return null;
    }
    return _Snapshot(
      device: capture.device,
      iface: iface,
      direction: direction,
      policy: policy,
      name: selected,
      mode: mode,
      time: capture.time,
      selectors: selectors.join('\n'),
      values: values,
      depth: depth,
    );
  }
}

class _Capture {
  _Capture(this.device, this.time);
  final String device;
  final DateTime time;
  final List<String> lines = [];
}

class _Snapshot {
  const _Snapshot({
    required this.device,
    required this.iface,
    required this.direction,
    required this.policy,
    required this.name,
    required this.mode,
    required this.time,
    required this.selectors,
    required this.values,
    required this.depth,
  });
  final String device, iface, direction, policy, name, mode, selectors;
  final DateTime time;
  final Map<String, BigInt> values;
  final BigInt? depth;
  (String, String, String, String, String, String) get scope =>
      (device, iface, direction, policy, name, mode);
}
