/// Read-only, user-mapped optical receive lane/counter comparison.
/// Module thresholds are supplied by the user, never inferred from optic type.
abstract final class OpticLaneEvidence {
  static const _endpoint =
      r'([\w.-]{1,48})\s+([a-z][\w./:-]{0,31})\s+lane=(\d{1,3})';
  static const _identity = r'([\w.-]{1,64})';
  static const _power = r'([+-]?\d{1,3}(?:\.\d{1,3})?)';
  static const _utc = r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)';
  static final _marker = RegExp(
    r'^(?:optic lanes|مسارات الألياف)\s*:',
    caseSensitive: false,
  );
  static final _header = RegExp(
    '^(?:optic lanes|مسارات الألياف)\\s*:\\s*$_endpoint\\s+<->\\s+$_endpoint\$',
    caseSensitive: false,
  );
  static final _asOf = RegExp('^as of\\s*:\\s*$_utc\$', caseSensitive: false);
  static final _rx = RegExp(
    '^rx\\s*:\\s*$_endpoint\\s+module=$_identity\\s+'
    'power=$_power\\s+low=$_power\\s+high=$_power\\s+dBm\\s+at=$_utc\$',
    caseSensitive: false,
  );
  static final _counter = RegExp(
    '^counter\\s*:\\s*$_endpoint\\s+module=$_identity\\s+'
    r'kind=(rx-fec-corrected|rx-fec-uncorrectable|rx-pcs-symbol-errors)\s+'
    r'unit=(codewords|symbols)\s+'
    'generation=$_identity\\s+'
    r'count=(\d{1,20})\s+'
    'at=$_utc\$',
    caseSensitive: false,
  );
  static const _rxFreshSeconds = 120;
  static const _maxRxSkewSeconds = 60;
  static const _maxIntervalSeconds = 600;
  static final _maxCounter = BigInt.parse('18446744073709551615');

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 16000) return null;
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('```'))
        .toList();
    final index = lines.indexWhere(_marker.hasMatch);
    if (index < 0) return null;
    String say(String en, String ar) => arabic ? ar : en;
    final format = say(
      'Use one mapped capture: Optic lanes: <device> <port> lane=<n> <-> '
          '<device> <port> lane=<n>, and As of: <YYYY-MM-DDTHH:MM:SSZ>. '
          'Add both Rx rows with module, power, low, high (dBm, same module '
          'threshold category), and at. To correlate, add two same-receive-lane '
          'Counter rows with module, kind, unit, generation, count and at. '
          'Do not substitute a port aggregate or an unmapped PCS lane.',
      'أرسل لقطة واحدة تربط الطرفين: Optic lanes: <device> <port> lane=<n> <-> '
          '<device> <port> lane=<n> ثم As of: <YYYY-MM-DDTHH:MM:SSZ>. '
          'أضف سطر Rx لكل طرف مع module وpower وlow وhigh بوحدة dBm ومن فئة حدود واحدة، ثم at. '
          'للمقارنة استخدم سطري Counter من مسار الاستقبال نفسه مع module وkind وunit '
          'وgeneration وcount وat. لا تستخدم عداد المنفذ المجمّع أو مسار PCS غير مربوط.',
    );
    if (index != 0 &&
        !(index == 1 &&
            lines.first.length <= 150 &&
            (lines.first.endsWith('?') || lines.first.endsWith('؟')))) {
      return format;
    }
    final header = _header.firstMatch(lines[index]);
    if (header == null) return format;
    final left = _lane(header, 1);
    final right = _lane(header, 4);
    if (left.device == right.device && left.port == right.port) return format;

    DateTime? asOf;
    final readings = <_Lane, _Rx>{};
    final counters = <(_Lane, String), List<_Count>>{};
    for (final line in lines.skip(index + 1)) {
      if (_asOf.firstMatch(line) case final time?) {
        if (asOf != null) return format;
        asOf = _time(time[1]!);
        if (asOf == null) return format;
      } else if (_rx.firstMatch(line) case final row?) {
        final lane = _lane(row, 1);
        final power = _dbm(row[5]!);
        final low = _dbm(row[6]!);
        final high = _dbm(row[7]!);
        final time = _time(row[8]!);
        if ((lane != left && lane != right) ||
            readings.containsKey(lane) ||
            power == null ||
            low == null ||
            high == null ||
            low >= high ||
            time == null) {
          return format;
        }
        readings[lane] = (
          module: row[4]!,
          power: power,
          low: low,
          high: high,
          at: time,
        );
      } else if (_counter.firstMatch(line) case final row?) {
        final lane = _lane(row, 1);
        final time = _time(row[9]!);
        final count = BigInt.parse(row[8]!);
        final kind = row[5]!.toLowerCase();
        final unit = row[6]!.toLowerCase();
        if ((lane != left && lane != right) ||
            time == null ||
            count > _maxCounter ||
            (kind == 'rx-pcs-symbol-errors'
                ? unit != 'symbols'
                : unit != 'codewords')) {
          return format;
        }
        counters.putIfAbsent((lane, kind), () => []).add((
          module: row[4]!,
          unit: unit,
          generation: row[7]!,
          count: count,
          at: time,
        ));
      } else {
        return format;
      }
    }
    if (asOf == null || readings.length != 2) return format;
    final l = readings[left]!;
    final r = readings[right]!;
    final now = asOf;
    bool fresh(DateTime time) =>
        !time.isAfter(now) && now.difference(time).inSeconds <= _rxFreshSeconds;
    final comparableRx =
        fresh(l.at) &&
        fresh(r.at) &&
        l.at.difference(r.at).inSeconds.abs() <= _maxRxSkewSeconds;
    final out = <String>[];
    if (!comparableRx) {
      out.add(
        say(
          'The pair is not fresh and time-aligned for correlation: each Rx reading '
              'must be no more than 120 seconds before the supplied As of time, '
              'and the two Rx readings must be within 60 seconds of each other.',
          'قراءات الاستقبال ليست حديثة ومتزامنة بما يكفي للربط: يجب ألا تسبق كل قراءة '
              'وقت As of المعطى بأكثر من 120 ثانية، وألا يزيد الفرق بين القراءتين عن 60 ثانية.',
        ),
      );
    }
    final mapped = [(left, right, l), (right, left, r)];
    for (final (local, remote, reading) in mapped) {
      final here = _label(local);
      final there = _label(remote);
      final relation = reading.power < reading.low
          ? say(
              '${_text(reading.low - reading.power)} dB below its stated low bound',
              'أقل من الحد الأدنى المعطى بمقدار ${_text(reading.low - reading.power)} dB',
            )
          : reading.power > reading.high
          ? say(
              '${_text(reading.power - reading.high)} dB above its stated high bound',
              'أعلى من الحد الأعلى المعطى بمقدار ${_text(reading.power - reading.high)} dB',
            )
          : reading.power == reading.low || reading.power == reading.high
          ? say('at a stated bound', 'عند أحد الحدين المعطيين')
          : say(
              'within its stated bounds at that sample',
              'ضمن الحدين المعطيين في تلك العينة',
            );
      out.add(
        say(
          'Mapped direction $there -> $here: Rx ${_text(reading.power)} dBm, '
              '$relation (module ${reading.module}, ${_text(reading.low)} to ${_text(reading.high)} dBm).',
          'الاتجاه المربوط $there -> $here: الاستقبال ${_text(reading.power)} dBm، '
              '$relation (الوحدة ${reading.module}، من ${_text(reading.low)} إلى ${_text(reading.high)} dBm).',
        ),
      );
      for (final entry in counters.entries.where((e) => e.key.$1 == local)) {
        final kind = entry.key.$2;
        final samples = entry.value..sort((a, b) => a.at.compareTo(b.at));
        if (samples.length != 2) {
          out.add(
            say(
              '$here $kind: provide exactly two samples from the same counter.',
              '$here $kind: أرسل عينتين فقط من العداد نفسه.',
            ),
          );
          continue;
        }
        final first = samples.first;
        final last = samples.last;
        final span = last.at.difference(first.at).inSeconds;
        if (first.generation.toLowerCase() == 'unknown' ||
            first.generation != last.generation ||
            first.module != last.module ||
            last.module != reading.module ||
            first.unit != last.unit ||
            span <= 0 ||
            span > _maxIntervalSeconds ||
            !fresh(last.at) ||
            last.count < first.count) {
          out.add(
            say(
              '$here $kind has no usable delta. Verify module, counter generation, '
                  'units, time window and any reset, wrap or module swap.',
              '$here $kind لا يعطي فرقاً صالحاً. تحقق من الوحدة وجيل العداد ووحدته '
                  'والنافذة الزمنية وأي تصفير أو التفاف أو تبديل للوحدة.',
            ),
          );
          continue;
        }
        final delta = last.count - first.count;
        out.add(
          say(
            '$here $kind delta: +$delta ${last.unit} in $span s.',
            '$here $kind: زاد بمقدار $delta ${last.unit} خلال $span ثانية.',
          ),
        );
        if (!comparableRx ||
            reading.at.isBefore(first.at) ||
            reading.at.isAfter(last.at)) {
          out.add(
            say(
              'Do not correlate that delta with this optical sample: the aligned '
                  'counter interval must contain the Rx sample.',
              'لا تربط هذا الفرق بالعينة الضوئية: يجب أن تقع عينة الاستقبال داخل نافذة العداد المتزامنة.',
            ),
          );
          continue;
        }
        if (delta > BigInt.zero &&
            (reading.power < reading.low || reading.power > reading.high)) {
          out.add(
            say(
              'Out-of-bounds Rx and an increasing receiver-side counter coexist '
                  'on this lane in the observed interval; this is not proof that one caused the other.',
              'ظهرت قراءة استقبال خارج الحدود وازداد عداد الاستقبال على هذا المسار '
                  'في النافذة المرصودة؛ هذا لا يثبت أن أحدهما سبّب الآخر.',
            ),
          );
        } else if (delta > BigInt.zero) {
          out.add(
            say(
              'The counter increased, but this Rx sample does not show an '
                  'out-of-bounds optical reading. It does not clear the link.',
              'ازداد العداد، لكن عينة الاستقبال لا تظهر تجاوز الحدود ولا تثبت سلامة الوصلة.',
            ),
          );
        }
      }
    }
    if (counters.isEmpty) {
      out.add(
        say(
          'No paired lane counter samples were supplied; power alone cannot identify an error cause.',
          'لم تُقدَّم عينتان لعداد المسار؛ القدرة الضوئية وحدها لا تحدد سبب الأخطاء.',
        ),
      );
    }
    out.add(
      say(
        'Bounds apply only to the supplied module readings. Corrected FEC counts '
            'are not packet drops. Compare read-only Rx trends, alarm thresholds, '
            'and receiver FEC/PCS counters on the stated mapping before attributing '
            'the fault or changing anything.',
        'الحدود تخص قراءات الوحدات المعطاة فقط. عدادات FEC المصححة ليست حزمًا مفقودة. '
            'قارن اتجاه قراءات الاستقبال وحدود الإنذار وعدادات FEC وPCS للقراءة فقط '
            'ضمن الربط المذكور قبل نسبة العطل إلى سبب أو تغيير أي شيء.',
      ),
    );
    return out.join('\n');
  }

  static _Lane _lane(RegExpMatch row, int offset) => (
    device: row[offset]!.toLowerCase(),
    port: row[offset + 1]!.toLowerCase(),
    lane: int.parse(row[offset + 2]!),
  );

  static String _label(_Lane lane) =>
      '${lane.device} ${lane.port} lane ${lane.lane}';

  static DateTime? _time(String raw) {
    final value = raw.toUpperCase();
    final time = DateTime.tryParse(value);
    return time != null &&
            time.toIso8601String() == value.replaceFirst('Z', '.000Z')
        ? time
        : null;
  }

  static int? _dbm(String raw) {
    final signed = raw.startsWith('-');
    final parts = raw.replaceFirst(RegExp(r'^[+-]'), '').split('.');
    final fraction = parts.length == 2
        ? int.parse(parts.last.padRight(3, '0'))
        : 0;
    final magnitude = int.parse(parts.first) * 1000 + fraction;
    final power = signed ? -magnitude : magnitude;
    return power >= -100000 && power <= 50000 ? power : null;
  }

  static String _text(int milli) {
    final absolute = milli.abs();
    final rest = (absolute % 1000)
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '${milli < 0 ? '-' : ''}${absolute ~/ 1000}${rest.isEmpty ? '' : '.$rest'}';
  }
}

typedef _Lane = ({String device, String port, int lane});
typedef _Rx = ({String module, int power, int low, int high, DateTime at});
typedef _Count = ({
  String module,
  String unit,
  String generation,
  BigInt count,
  DateTime at,
});
