/// Read-only DHCPv4 lease calculations for one stated client binding.
/// Defaults and phase transitions follow RFC 2131, section 4.4.5.
abstract final class DhcpLeaseTimeline {
  static const _maxFiniteSeconds = 4294967294;
  static final _header = RegExp(
    r'^(?:dhcp(?:v4)? (?:lease )?timeline|توقيت إيجار dhcp|الجدول الزمني لإيجار dhcp):?$',
    caseSensitive: false,
  );
  static final _field = RegExp(r'^([^:=]+)\s*[:=]\s*(.+)$');
  static final _wallTime = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$');
  static final _datedTime = RegExp(
    r'^(\d{4})-(\d\d)-(\d\d)[T ](\d\d):(\d\d)(?::(\d\d))?(Z|[+-](\d\d):(\d\d))$',
    caseSensitive: false,
  );
  static final _durationPart = RegExp(
    r'^(\d{1,10})\s*([a-z]+|[\u0600-\u06ff]+)',
  );
  static const _fields = {
    'ack': 'ack',
    'lease start': 'start',
    'last ack': 'ack',
    'وقت ack': 'ack',
    'وقت الإقرار': 'ack',
    'lease': 'lease',
    'lease duration': 'lease',
    'مدة الإيجار': 'lease',
    'observed': 'observed',
    'observation': 'observed',
    'وقت الرصد': 'observed',
    'وقت الملاحظة': 'observed',
    'timers': 'timers',
    'المؤقتات': 'timers',
    't1': 't1',
    't2': 't2',
    'latest ack': 'latest',
    'أحدث ack': 'latest',
    'أحدث إقرار': 'latest',
    'renewal': 'renewal',
    'التجديد': 'renewal',
  };
  static const _defaultValues = {'default', 'defaults', 'افتراضي', 'افتراضية'};
  static const _unknownValues = {
    'unknown',
    'unconfirmed',
    'مجهول',
    'غير معروف',
    'غير مؤكد',
  };
  static const _confirmedValues = {'confirmed', 'yes', 'مؤكد', 'مؤكدة', 'نعم'};
  static const _failedValues = {
    'failed',
    'unanswered',
    'no ack',
    'فشل',
    'بلا إقرار',
  };

  static String? revise(String raw, String correction) {
    final target = _field.firstMatch(correction);
    if (target == null) return null;
    final key = _fields[_normalize(target[1]!)];
    // A new binding needs its own timeline (duration, options and timebase).
    if (!const {'observed', 't1', 't2', 'latest', 'renewal'}.contains(key)) {
      return null;
    }
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where(
          (line) => line.isNotEmpty && !line.startsWith('\u0060\u0060\u0060'),
        )
        .toList();
    final i = lines.indexWhere(_header.hasMatch);
    if (i < 0) return null;
    final updated = <String>[lines[i]];
    for (final line in lines.skip(i + 1)) {
      final f = _field.firstMatch(line);
      if (f == null) return null;
      final k = _fields[_normalize(f[1]!)];
      if (k == key ||
          (key == 'observed' && (k == 'latest' || k == 'renewal'))) {
        continue;
      }
      if ((key == 't1' || key == 't2') &&
          k == 'timers' &&
          _defaultValues.contains(_normalize(f[2]!))) {
        updated.add(key == 't1' ? 'T2: default' : 'T1: default');
      } else {
        updated.add(line);
      }
    }
    updated.add(correction);
    return updated.join('\n');
  }

  static String? reply(
    String raw, {
    required bool arabic,
    void Function()? onValid,
  }) {
    if (raw.length > 8192) return null;
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('```'))
        .toList();
    final index = lines.indexWhere(_header.hasMatch);
    if (index < 0) return null;
    String say(String en, String ar) => arabic ? ar : en;
    final format = say(
      'Use one “DHCP timeline” with ACK: <time>, Lease: <duration such as 8h>, '
          'Observed: <time>. Use Timers: defaults only if options 58/59 were '
          'absent, or report T1/T2 as offsets from ACK. Optional: Latest ACK: '
          'confirmed or unknown; Renewal: failed or unknown. Use dated ISO-8601 '
          'timestamps with zones if the times cross midnight.',
      'استخدم «توقيت إيجار DHCP» مع ACK: <الوقت>، مدة الإيجار: <مثل 8h>، '
          'وقت الرصد: <الوقت>. استخدم المؤقتات: افتراضية فقط إن غاب الخياران 58 و59، '
          'أو أرسل T1 وT2 كمدتين من وقت الإقرار. يمكنك إضافة أحدث إقرار: مؤكد أو غير مؤكد '
          'والتجديد: فشل أو غير معروف. استخدم تاريخاً ومنطقة زمنية إذا عبرت الأوقات منتصف الليل.',
    );
    if (index != 0 &&
        !(index == 1 &&
            lines.first.length <= 160 &&
            (lines.first.endsWith('?') || lines.first.endsWith('؟')))) {
      return format;
    }
    final values = <String, String>{};
    for (final line in lines.skip(index + 1)) {
      final field = _field.firstMatch(line);
      if (field == null) return format;
      final name = _fields[_normalize(field[1]!)];
      if (name == null || values.containsKey(name)) return format;
      values[name] = _normalize(field[2]!);
    }
    if (values.containsKey('ack') && values.containsKey('start')) return format;
    final ack = _clock(values['start'] ?? values['ack']);
    final observed = _clock(values['observed']);
    final lease = _duration(values['lease']);
    if (ack == null ||
        observed == null ||
        lease == null ||
        lease == Duration.zero) {
      return format;
    }
    if (ack.dated != observed.dated || observed.time.isBefore(ack.time)) {
      return say(
        'The ACK and observation cannot be ordered safely. Give both with dates '
            'and timezone offsets, in particular if observation was after midnight.',
        'تعذّر ترتيب وقت الإقرار والرصد بأمان. أرسل التاريخ والمنطقة الزمنية لكل وقت، '
            'خصوصاً إذا كان الرصد بعد منتصف الليل.',
      );
    }
    final allDefault = _defaultValues.contains(values['timers']);
    if ((values.containsKey('timers') &&
            !allDefault &&
            !_unknownValues.contains(values['timers'])) ||
        (allDefault &&
            (values.containsKey('t1') || values.containsKey('t2'))) ||
        (values.containsKey('latest') &&
            !_confirmedValues.contains(values['latest']) &&
            !_unknownValues.contains(values['latest'])) ||
        (values.containsKey('renewal') &&
            !_failedValues.contains(values['renewal']) &&
            !_unknownValues.contains(values['renewal']))) {
      return format;
    }
    final leaseUs = lease.inMicroseconds;
    final defaultT1 = Duration(microseconds: leaseUs ~/ 2);
    final defaultT2 = Duration(microseconds: leaseUs ~/ 8 * 7);
    Duration? known(String key, Duration standard) {
      final value = values[key];
      if (allDefault || _defaultValues.contains(value)) return standard;
      if (value == null || _unknownValues.contains(value)) return null;
      return _duration(value);
    }

    final t1 = known('t1', defaultT1);
    final t2 = known('t2', defaultT2);
    bool invalidValue(String key, Duration? parsed) {
      final value = values[key];
      return value != null &&
          !_unknownValues.contains(value) &&
          (parsed == null || parsed <= Duration.zero || parsed >= lease);
    }

    if (invalidValue('t1', t1) ||
        invalidValue('t2', t2) ||
        (t1 != null && t2 != null && t1 >= t2)) {
      return say(
        'The reported timer offsets do not satisfy 0 < T1 < T2 < lease duration. '
            'Verify DHCP options 58/59 from the ACK; no phase was inferred.',
        'قيم المؤقتات لا تحقق 0 < T1 < T2 < مدة الإيجار. '
            'تحقق من الخيارين 58 و59 في رسالة الإقرار؛ لم تُستنتج مرحلة.',
      );
    }

    onValid?.call();
    final expiresAt = ack.time.add(lease);
    final t1At = t1 == null ? null : ack.time.add(t1);
    final t2At = t2 == null ? null : ack.time.add(t2);
    final now = observed.time;
    String time(DateTime point) => _display(point, ack.dated, ack.time);
    final latestConfirmed = _confirmedValues.contains(values['latest']);
    final assumptions = !latestConfirmed
        ? say(
            'Phase statements apply only if no newer valid ACK reset the lease.',
            'تنطبق المرحلة فقط إذا لم تُجدّد رسالة إقرار أحدث وصحيحة الإيجار.',
          )
        : null;
    String milestone(String key, DateTime? actual, Duration standard) {
      if (actual != null) return '$key: ${time(actual)}';
      if ((key == 'T1' && t2 != null && standard >= t2) ||
          (key == 'T2' && t1 != null && standard <= t1)) {
        return say(
          '$key unverified; the default would conflict with the reported timer.',
          '$key غير مؤكّد؛ القيمة الافتراضية تتعارض مع المؤقت المذكور.',
        );
      }
      final hypothetical = time(ack.time.add(standard));
      return say(
        '$key unverified (default estimate only: $hypothetical).',
        '$key غير مؤكّد (تقدير افتراضي فقط: $hypothetical).',
      );
    }

    final phase = !now.isBefore(expiresAt)
        ? say(
            'The stated lease reaches or passes expiry at observation. Without a '
                'new valid ACK, the client must stop using that leased address.',
            'بلغ الإيجار المذكور نهايته أو تجاوزها عند الرصد. دون إقرار جديد صالح '
                'يجب على العميل التوقف عن استخدام ذلك العنوان.',
          )
        : t2At != null && !now.isBefore(t2At)
        ? say(
            'The observation is in the rebinding window for this lease. If still '
                'unacknowledged, the client attempts broadcast DHCPREQUEST.',
            'يقع الرصد ضمن نافذة إعادة الارتباط لهذا الإيجار. إذا لم يصل إقرار، '
                'يحاول العميل بث DHCPREQUEST.',
          )
        : t1At != null && now.isBefore(t1At)
        ? say(
            'The observation is before the scheduled renewal time.',
            'وقت الرصد يسبق موعد التجديد المجدول.',
          )
        : t1At != null && t2At != null
        ? say(
            'The observation is in the renewal window for this lease; renewal '
                'normally tries unicast to the original server before rebinding.',
            'يقع الرصد ضمن نافذة التجديد لهذا الإيجار؛ يبدأ التجديد عادةً بطلب '
                'أحادي الإرسال إلى الخادم الأصلي قبل إعادة الارتباط.',
          )
        : say(
            'The observation is before the stated expiry, but the missing timer '
                'evidence prevents identifying the exact phase. Verify options 58/59.',
            'الرصد يسبق نهاية الإيجار المذكورة، لكن غياب قيم المؤقتات يمنع تحديد '
                'المرحلة بدقة. تحقق من الخيارين 58 و59.',
          );
    return [
      say(
        values.containsKey('start')
            ? 'Schedule from the supplied lease start at ${time(ack.time)}:'
            : 'Schedule estimated from the ACK at ${time(ack.time)}. Use the client lease start for exact timing if it differs:',
        values.containsKey('start')
            ? 'جدول مواعيد الإيجار انطلاقاً من وقت البداية المعطى ${time(ack.time)}:'
            : 'الجدول تقديري بناءً على ACK عند ${time(ack.time)}. استخدم بداية الإيجار لدى العميل إن اختلفت:',
      ),

      if (allDefault ||
          _defaultValues.contains(values['t1']) ||
          _defaultValues.contains(values['t2']))
        say(
          'Default timers are nominal; real clients can apply timing variation.',
          'المؤقّتات الافتراضية اسمية؛ قد يختلف التوقيت الفعلي على العميل.',
        ),
      milestone('T1', t1At, defaultT1),
      milestone('T2', t2At, defaultT2),
      say('Expiry: ${time(expiresAt)}.', 'انتهاء الإيجار: ${time(expiresAt)}.'),
      say(
        'Calculated window, not observed client state:',
        'النافذة المحسوبة، لا حالة العميل المرصودة:',
      ),
      phase,
      ?assumptions,
      if (_failedValues.contains(values['renewal']))
        say(
          'A failed renewal alone does not terminate a still-valid lease. A timeout is not the same as a valid DHCPNAK.',
          'فشل التجديد وحده لا ينهي إيجاراً ما زال صالحاً.',
        ),
      say(
        'Calculated milestones are not a packet trace. They do not rule out a NAK or release. Check the latest matching '
            'DHCPACK and the client’s actual state before assuming a loss or changing anything.',
        'هذه المواعيد المحسوبة ليست التقاطاً للحزم. تحقق من أحدث DHCPACK مطابق '
            'وحالة العميل الفعلية قبل افتراض الانقطاع أو تغيير أي إعدادات.',
      ),
    ].join('\n');
  }

  static String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
        final digit = match[0]!.codeUnitAt(0);
        return (digit - (digit >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });

  static Duration? _duration(String? input) {
    if (input == null || input.isEmpty) return null;
    const units = {
      'd': 86400,
      'day': 86400,
      'days': 86400,
      'يوم': 86400,
      'أيام': 86400,
      'h': 3600,
      'hour': 3600,
      'hours': 3600,
      'س': 3600,
      'ساعة': 3600,
      'ساعات': 3600,
      'm': 60,
      'min': 60,
      'minute': 60,
      'minutes': 60,
      'د': 60,
      'دقيقة': 60,
      'دقائق': 60,
      's': 1,
      'sec': 1,
      'second': 1,
      'seconds': 1,
      'ث': 1,
      'ثانية': 1,
      'ثوان': 1,
    };
    final seen = <int>{};
    var rest = input;
    var result = 0;
    while (rest.isNotEmpty) {
      final part = _durationPart.firstMatch(rest);
      if (part == null) return null;
      final unit = units[part[2]];
      if (unit == null || !seen.add(unit)) return null;
      result += int.parse(part[1]!) * unit;
      if (result > _maxFiniteSeconds) return null;
      rest = rest.substring(part.end).trim();
    }
    return Duration(seconds: result);
  }

  static ({DateTime time, bool dated})? _clock(String? raw) {
    if (raw == null) return null;
    final plain = _wallTime.firstMatch(raw);
    if (plain != null) {
      final hour = int.parse(plain[1]!);
      final minute = int.parse(plain[2]!);
      final second = int.parse(plain[3] ?? '0');
      if (hour > 23 || minute > 59 || second > 59) return null;
      return (
        time: DateTime.utc(2000, 1, 1, hour, minute, second),
        dated: false,
      );
    }
    final value = raw.toUpperCase();
    final dated = _datedTime.firstMatch(value);
    if (dated == null) return null;
    final year = int.parse(dated[1]!);
    final month = int.parse(dated[2]!);
    final day = int.parse(dated[3]!);
    final hour = int.parse(dated[4]!);
    final minute = int.parse(dated[5]!);
    final second = int.parse(dated[6] ?? '0');
    final zoneHour = int.parse(dated[8] ?? '0');
    final zoneMinute = int.parse(dated[9] ?? '0');
    final normalized = DateTime.utc(year, month, day, hour, minute, second);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day ||
        hour > 23 ||
        minute > 59 ||
        second > 59 ||
        zoneHour > 14 ||
        zoneMinute > 59 ||
        (zoneHour == 14 && zoneMinute != 0)) {
      return null;
    }
    final time = DateTime.tryParse(value);
    return time == null ? null : (time: time, dated: true);
  }

  static String _display(DateTime point, bool dated, DateTime ack) {
    final iso = point.toIso8601String().replaceFirst('.000Z', 'Z');
    if (dated) return iso;
    final days = DateTime.utc(
      point.year,
      point.month,
      point.day,
    ).difference(DateTime.utc(ack.year, ack.month, ack.day)).inDays;
    final clock = iso.substring(11, iso.length - 1);
    return days == 0 ? clock : '$clock (+${days}d)';
  }
}
