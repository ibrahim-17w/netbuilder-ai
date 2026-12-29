// Junos "show interfaces diagnostics optics", documented lane output and
// transceiver-level Rx thresholds, Juniper AI/ML Telemetry Reference Guide p. 26:
// https://www.juniper.net/documentation/us/en/software/nce/nce-512-ai-ml-telemetry-reference-guide/nce-512-ai-ml-telemetry-reference-guide.pdf#page=26
// This reader does not contact a switch, modify a lab or correlate samples.
class RawOpticLaneReader {
  static final _marker = RegExp(
    r'^(?:read junos optics|قراءة بصريات Junos)\s*:?$',
    caseSensitive: false,
  );
  static const _port = r'(?:et|xe|ge)-\d+/\d+/\d+(?::\d+)?';
  static final _physical = RegExp(r'^Physical interface:\s*(' + _port + r')$');
  static final _command = RegExp(
    r'^(?:[\w.@/-]+>\s*)?show interfaces diagnostics optics(?:\s+(' +
        _port +
        r'))?$',
  );
  static final _prompt = RegExp(r'^[\w.@/-]+[>#](?:\s*\S.*)?$');
  static final _lane = RegExp(r'^Lane\s+(\d{1,2})\s*:?$');
  static final _threshold = RegExp(
    r'^Laser rx power (high|low) (alarm|warning) threshold\s*:\s*(.+)$',
  );
  static final _rx = RegExp(r'^Laser receiver power\s*:\s*(.+)$');
  static const _order = [
    'low alarm',
    'low warning',
    'high warning',
    'high alarm',
  ];
  static const _arLabels = [
    'إنذار الانخفاض',
    'تحذير الانخفاض',
    'تحذير الارتفاع',
    'إنذار الارتفاع',
  ];

  static String? reply(String raw, {required bool arabic}) {
    final nl = raw.indexOf('\n');
    if (!_marker.hasMatch((nl == -1 ? raw : raw.substring(0, nl)).trim())) {
      return null;
    }
    String t(String en, String ar) => arabic ? ar : en;
    final help = t(
      'Paste one Junos show interfaces diagnostics optics capture with its Physical interface header and the Lane and Laser receiver power rows. Include the transceiver’s Laser rx power threshold rows if available.',
      'ألصق لقطة واحدة من أمر Junos: show interfaces diagnostics optics، مع سطر Physical interface وأسطر Lane وLaser receiver power. أرفق أسطر حدود Laser rx power إن ظهرت.',
    );
    if (nl == -1 || raw.length > 64000) return help;
    final cut = _parse(raw.substring(nl + 1));
    if (cut == null || cut.lanes.isEmpty) return help;
    final evidence = StringBuffer(
      t(
        'Junos optics snapshot for ${cut.port} (receive power):',
        'لقطة بصريات Junos للمنفذ ${cut.port} (قدرة الاستقبال):',
      ),
    );
    final bad = _order
        .map((key) => cut.bounds[key]?.value)
        .nonNulls
        .toList(growable: false);
    var invalid = cut.badBounds;
    for (var i = 1; i < bad.length; i++) {
      if (bad[i - 1] > bad[i]) invalid = true;
    }
    final labels = arabic ? _arLabels : _order;
    for (final entry in cut.lanes.entries) {
      final lane = t('Lane ${entry.key}', 'المسار ${entry.key}');
      final sample = entry.value;
      final rx = sample.rx;
      if (rx == null || sample.ambiguous) {
        evidence.write(
          t(
            '\n- $lane: no unambiguous Rx reading.',
            '\n- $lane: لا توجد قراءة استقبال واضحة.',
          ),
        );
        continue;
      }
      evidence.write(
        '\n- $lane: ${rx.display} dBm [${t('line', 'السطر')} ${rx.line}].',
      );
      if (invalid || cut.bounds.isEmpty) continue;
      final comparisons = <String>[];
      for (var i = 0; i < _order.length; i++) {
        final bound = cut.bounds[_order[i]];
        if (bound == null) continue;
        final low = i < 2;
        if (rx.value < bound.value && low) {
          comparisons.add(t('below ${labels[i]}', 'أقل من حد ${labels[i]}'));
        } else if (rx.value > bound.value && !low) {
          comparisons.add(t('above ${labels[i]}', 'أعلى من حد ${labels[i]}'));
        } else if (rx.value == bound.value) {
          comparisons.add(t('at ${labels[i]}', 'عند حد ${labels[i]}'));
        }
      }
      if (comparisons.isEmpty) {
        evidence.write(
          t(
            ' No crossing of the shown bounds.',
            ' لم تتجاوز القراءة الحدود الظاهرة.',
          ),
        );
      } else {
        evidence.write(' ${comparisons.join(arabic ? '، ' : '; ')}.');
      }
    }
    if (invalid) {
      evidence.write(
        t(
          '\nNo threshold conclusion: the Rx threshold rows are invalid or contradict each other.',
          '\nلا يمكن تفسير الحدود: أسطر حدود الاستقبال غير صالحة أو متعارضة.',
        ),
      );
    } else if (cut.bounds.isEmpty) {
      evidence.write(
        t(
          '\nNo usable transceiver Rx thresholds were shown; the readings alone cannot be marked normal or out of range.',
          '\nلم تظهر حدود استقبال صالحة للمحوّل؛ لا يمكن وصف القراءات وحدها بأنها طبيعية أو خارج النطاق.',
        ),
      );
    } else {
      evidence.write(
        t(
          '\nShown transceiver Rx bounds:',
          '\nحدود الاستقبال الظاهرة للمحوّل:',
        ),
      );
      for (var i = 0; i < _order.length; i++) {
        final bound = cut.bounds[_order[i]];
        if (bound == null) continue;
        evidence.write(
          ' ${labels[i]} ${bound.display} dBm [${t('line', 'السطر')} ${bound.line}];',
        );
      }
      if (cut.bounds.length < _order.length) {
        evidence.write(
          t(
            ' Missing bounds were not inferred.',
            ' لم تُستنتج الحدود الناقصة.',
          ),
        );
      }
    }
    evidence.write(
      t(
        '\nLine numbers start after the request header. This pasted snapshot does not establish the current link state or the cause of any errors.',
        '\nتبدأ أرقام الأسطر بعد عنوان الطلب. هذه اللقطة لا تثبت حالة الرابط الحالية أو سبب أي أخطاء.',
      ),
    );
    return evidence.toString();
  }

  static _OpticsCapture? _parse(String body) {
    final lines = body.split('\n');
    final lanes = <int, _OpticLane>{};
    final bounds = <String, _OpticValue>{};
    String? port, commandPort;
    int? active;
    var sawCommand = false;
    var badBounds = false;
    var ended = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      final command = _command.firstMatch(line);
      if (command != null) {
        if (sawCommand || port != null || ended) return null;
        sawCommand = true;
        commandPort = command[1];
        continue;
      }
      if (_prompt.hasMatch(line) || line.startsWith('show interfaces ')) {
        if (port == null) return null;
        ended = true;
        active = null;
        continue;
      }
      final header = _physical.firstMatch(line);
      if (header != null) {
        if (port != null || ended) return null;
        port = header[1];
        if (commandPort != null && port != commandPort) return null;
        continue;
      }
      if (port == null || ended) continue;
      final heading = _lane.firstMatch(line);
      if (heading != null) {
        active = int.parse(heading[1]!);
        if (lanes.containsKey(active) || lanes.length >= 16) return null;
        lanes[active] = _OpticLane();
        continue;
      }
      if (line.startsWith('Lane ') && !line.contains(':')) {
        active = null;
        continue;
      }
      final threshold = _threshold.firstMatch(line);
      if (threshold != null) {
        // The documented command prints transceiver-wide bounds above the lanes.
        // Do not repurpose later/unknown threshold scope as a shared bound.
        if (lanes.isNotEmpty) {
          badBounds = true;
          continue;
        }
        final key = '${threshold[1]} ${threshold[2]}';
        final reading = _OpticValue.parse(threshold[3]!, i + 1);
        if (reading == null ||
            !reading.value.isFinite ||
            bounds.containsKey(key)) {
          badBounds = true;
        } else {
          bounds[key] = reading;
        }
        continue;
      }
      final rx = _rx.firstMatch(line);
      if (rx == null || active == null) continue;
      final lane = lanes[active]!;
      if (lane.sawRx) lane.ambiguous = true;
      lane.sawRx = true;
      lane.rx = _OpticValue.parse(rx[1]!, i + 1);
    }
    if (port == null) return null;
    return _OpticsCapture(port, lanes, bounds, badBounds);
  }
}

class _OpticsCapture {
  final String port;
  final Map<int, _OpticLane> lanes;
  final Map<String, _OpticValue> bounds;
  final bool badBounds;
  const _OpticsCapture(this.port, this.lanes, this.bounds, this.badBounds);
}

class _OpticLane {
  _OpticValue? rx;
  bool sawRx = false;
  bool ambiguous = false;
}

class _OpticValue {
  static final _pattern = RegExp(
    r'^(?:\d+(?:\.\d+)?\s*mW\s*/\s*)?'
    r'([+-]?\d+(?:\.\d+)?|-\s*Inf)\s*dBm$',
  );
  final double value;
  final String display;
  final int line;
  const _OpticValue(this.value, this.display, this.line);

  static _OpticValue? parse(String text, int line) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final display = match[1]!.replaceAll(RegExp(r'\s+'), '');
    final value = display == '-Inf'
        ? double.negativeInfinity
        : double.tryParse(display);
    if (value == null || (!value.isFinite && display != '-Inf')) return null;
    return _OpticValue(value, display, line);
  }
}
