import 'labs/lab_evidence.dart';

/// Reads named, time-bounded Cisco IOS/IOS XE LACP evidence; never runs CLI.
abstract final class LacpRawEvidence {
  static final _marker = RegExp(r'^lacp capture\b', caseSensitive: false);
  static final _header = RegExp(
    r'^lacp capture vlan=(\d{1,4}):\s+([\w.-]{1,48})\s+Po(\d{1,5})\s+<->\s+([\w.-]{1,48})\s+Po(\d{1,5})$',
    caseSensitive: false,
  );
  static final _capture = RegExp(
    r'^captured ([\w.-]{1,48}) at (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(r'^([\w.-]{1,48})[>#]\s*(.*)$');
  static final _summary = RegExp(
    r'^show etherchannel(?:\s+(\d{1,5}))?\s+summary$',
    caseSensitive: false,
  );
  static final _config = RegExp(
    r'^show running-config interface\s+(?:port-channel|po)(\d{1,5})$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^\d+\s+Po(\d{1,5})\(([A-Za-z]+)\)\s+(\S+)(?:\s+(.*))?$',
    caseSensitive: false,
  );
  static final _member = RegExp(r'^[A-Za-z][\w./-]*\(([\w/-]+)\)$');
  static final _section = RegExp(r'^interface\s+(\S+)$', caseSensitive: false);
  static final _min = RegExp(r'^port-channel min-links (\d{1,2})$');
  static final _allow = RegExp(r'^(?:no )?switchport trunk allowed vlan\b');
  static final _absoluteAllow = RegExp(
    r'^(?:no switchport trunk allowed vlan|switchport trunk allowed vlan (?:all|none|except\s+.+|\d[\d, -]*))$',
  );

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 20000 || !raw.toLowerCase().contains('lacp capture')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('```'))
        .toList();
    final markers = [
      for (var i = 0; i < lines.length; i++)
        if (_marker.hasMatch(lines[i])) i,
    ];
    if (markers.isEmpty) return null;
    final hint = say(
      'Paste one same-trunk capture at a time: LACP capture VLAN=<id>: '
          '<switch> Po<id> <-> <switch> Po<id>. Start each side with '
          'Captured <switch> at <YYYY-MM-DDTHH:MM:SSZ> (within 60 seconds of '
          'each other). Include the matching switch prompt and output for '
          'show etherchannel summary and show running-config interface Port-channel<number>.',
      'أرسل أدلة وصلة LACP واحدة في كل مرة: '
          'LACP capture VLAN=<id>: <switch> Po<id> <-> <switch> Po<id>. '
          'ابدأ كل طرف بـ Captured <switch> at <YYYY-MM-DDTHH:MM:SSZ> '
          'بفارق لا يتجاوز 60 ثانية. أرفق اسم الجهاز مع أمر '
          'show etherchannel summary وأمر show running-config interface Port-channel<number> ومخرجاتهما.',
    );
    if (markers.length != 1) return hint;
    final start = markers.single;
    if (start != 0 &&
        !(start == 1 &&
            lines.first.length <= 150 &&
            (lines.first.endsWith('?') || lines.first.endsWith('؟')))) {
      return hint;
    }
    final h = _header.firstMatch(lines[start]);
    if (h == null) return hint;
    final vlan = int.parse(h[1]!);
    final left = _Capture(h[2]!, int.parse(h[3]!));
    final right = _Capture(h[4]!, int.parse(h[5]!));
    final sides = {
      left.name.toLowerCase(): left,
      right.name.toLowerCase(): right,
    };
    if (vlan < 1 ||
        vlan > 4094 ||
        sides.length != 2 ||
        left.port < 1 ||
        right.port < 1) {
      return hint;
    }
    _Capture? side;
    List<String>? output;
    for (final line in lines.skip(start + 1)) {
      final stamp = _capture.firstMatch(line);
      if (stamp != null) {
        side = sides[stamp[1]!.toLowerCase()];
        final utc = stamp[2]!.toUpperCase();
        final time = DateTime.tryParse(utc);
        // Dart accepts out-of-range day/month values by normalizing them.
        if (side == null ||
            side.time != null ||
            time == null ||
            time.toIso8601String() != utc.replaceFirst('Z', '.000Z')) {
          return hint;
        }
        side.time = time;
        output = null;
        continue;
      }
      final prompt = _prompt.firstMatch(line);
      if (prompt != null) {
        if (side == null ||
            prompt[1]!.toLowerCase() != side.name.toLowerCase()) {
          return hint;
        }
        final command = prompt[2]!.replaceAll(RegExp(r'\s+'), ' ');
        if (command.isEmpty) {
          output = null;
          continue;
        }
        final summary = _summary.firstMatch(command);
        final config = _config.firstMatch(command);
        if (summary != null &&
            (summary[1] == null || int.parse(summary[1]!) == side.port)) {
          if (side.summary != null) return hint;
          side.summary = output = [];
        } else if (config != null && int.parse(config[1]!) == side.port) {
          if (side.config != null) return hint;
          side.config = output = [];
        } else {
          return hint;
        }
      } else {
        if (output == null) return hint;
        output.add(line);
      }
    }
    final leftTime = left.time, rightTime = right.time;
    if (leftTime == null ||
        rightTime == null ||
        leftTime.difference(rightTime).inSeconds.abs() > 60) {
      return hint;
    }
    final out = <String>[];
    for (final side in [left, right]) {
      final label = '${side.name} Po${side.port}';
      final summary = _readSummary(side);
      if (summary == null) {
        return say(
          '$label needs its own complete Layer 2 LACP summary row. There is not enough evidence to compare the two ends.',
          'يلزم سطر LACP كامل للطبقة الثانية للطرف $label؛ لا تكفي الأدلة لمقارنة الطرفين.',
        );
      }
      final cfg = _readConfig(side, vlan);
      final count = summary.bundled;
      final min = cfg.minimum;
      final below = count != null && min != null ? count < min : null;
      if (summary.conflict ||
          (summary.up && below == true) ||
          (summary.minimumFlag && below == false)) {
        return say(
          '$label has conflicting bundle, member or minimum-link observations. '
              'Collect a fresh, complete capture before combining these findings.',
          'أدلة التجميع أو عدد الأعضاء أو الحد الأدنى متعارضة على $label. '
              'اجمع مخرجات حديثة وكاملة قبل ربط النتائج.',
        );
      }
      if (summary.minimumFlag) {
        out.add(
          say(
            '$label reports that the minimum links are not met (Cisco M flag).'
                '${below == true ? ' $count bundled, below the configured minimum of $min.' : ''}',
            '$label يشير إلى عدم بلوغ الحد الأدنى للوصلات (العلامة M).'
                '${below == true ? ' عدد الأعضاء المجمّعة $count وهو دون الحد الأدنى $min.' : ''}',
          ),
        );
      } else if (summary.down) {
        out.add(
          say(
            below == true
                ? '$label reports down; $count visible bundled members are below the configured minimum of $min.'
                : '$label reports down, but the capture does not establish a minimum-link failure.',
            below == true
                ? '$label متوقف؛ عدد الأعضاء المجمّعة الظاهر $count دون الحد الأدنى المضبوط $min.'
                : '$label متوقف، لكن الأدلة لا تثبت أن السبب هو الحد الأدنى للوصلات.',
          ),
        );
      }
      if (min == null) {
        out.add(
          say(
            '$label: no explicit minimum-link value was verified.',
            '$label: لم تُثبت قيمة صريحة للحد الأدنى للوصلات.',
          ),
        );
      }
      if (cfg.allowed == false) {
        out.add(
          say(
            'VLAN $vlan is excluded by the configured allow-list on $label. '
                'That restriction remains after the bundle recovers unless the intended policy changes.',
            'قائمة السماح المضبوطة على $label تستبعد VLAN $vlan. '
                'سيبقى هذا القيد بعد استعادة التجميع ما لم تتغير السياسة المقصودة.',
          ),
        );
      } else if (cfg.allowed == null) {
        out.add(
          say(
            '$label: the configured trunk allow-list for VLAN $vlan was not verified.',
            '$label: لم تُثبت قائمة السماح على الوصلة الجذعية لـ VLAN $vlan.',
          ),
        );
      }
    }
    out.add(
      say(
        'The captures do not establish why a member failed to bundle or prove VLAN forwarding. '
            'Compare both sides’ LACP member/partner status and active/forwarding VLAN lists. '
            'Keep the intended member minimum and unrelated VLAN permissions unchanged.',
        'هذه المخرجات لا تثبت سبب عدم انضمام عضو إلى التجميع ولا تمرير VLAN. '
            'قارن حالة أعضاء LACP والشركاء وقوائم VLAN النشطة والممرّرة على الطرفين. '
            'حافظ على الحد الأدنى المقصود وصلاحيات شبكات VLAN الأخرى.',
      ),
    );
    return out.join('\n');
  }

  static ({bool up, bool down, bool minimumFlag, bool conflict, int? bundled})?
  _readSummary(_Capture side) {
    final lines = side.summary;
    if (lines == null) return null;
    final rows = [
      for (var i = 0; i < lines.length; i++)
        if (_row.firstMatch(lines[i]) case final match?)
          if (int.parse(match[1]!) == side.port) (index: i, match: match),
    ];
    if (rows.length != 1) return null;
    final row = rows.single;
    final flags = row.match[2]!;
    if (!flags.contains('S') ||
        flags.contains('R') ||
        row.match[3]!.toLowerCase() != 'lacp') {
      return null;
    }
    final words = <String>[
      if (row.match[4] case final members?) ...members.split(RegExp(r'\s+')),
    ];
    for (final line in lines.skip(row.index + 1)) {
      if (_member.hasMatch(line.split(RegExp(r'\s+')).first)) {
        words.addAll(line.split(RegExp(r'\s+')));
      } else {
        break;
      }
    }
    var clean = words.isNotEmpty;
    var count = 0;
    final observed = <String>{};
    for (final word in words) {
      final match = _member.firstMatch(word);
      final status = match?[1]?.toLowerCase();
      if (status == null ||
          !observed.add(word.split('(').first.toLowerCase())) {
        clean = false;
      } else if (const {'p', 'bndl', 'bndl-act'}.contains(status)) {
        count++;
      } else if (!const {'d', 'i', 's', 'h', 'w', 'f', 'u'}.contains(status)) {
        clean = false;
      }
    }
    final up = flags.contains('U');
    final minimum = flags.contains('M');
    final down = flags.contains('D') || flags.contains('N') || minimum;
    return (
      up: up,
      down: down,
      minimumFlag: minimum,
      conflict: up && down,
      bundled: clean ? count : null,
    );
  }

  static ({int? minimum, bool? allowed}) _readConfig(_Capture side, int vlan) {
    final lines = side.config;
    const unknown = (minimum: null, allowed: null);
    if (lines == null || lines.isEmpty || lines.last.toLowerCase() != 'end') {
      return unknown;
    }
    final sections = lines.map(_section.firstMatch).nonNulls.toList();
    final iface = 'port-channel${side.port}';
    if (sections.length != 1 ||
        canonicalInterface(sections.single[1]!) != canonicalInterface(iface)) {
      return unknown;
    }
    final port = LabConfig.parse(
      lines.join('\n'),
    ).interfaces[canonicalInterface(iface)];
    if (port == null) return unknown;
    final commands = port.lines
        .map((line) => line.toLowerCase().replaceAll(RegExp(r'\s+'), ' '))
        .toList();
    final minimumCommands = commands
        .where(
          (line) =>
              line.startsWith('port-channel min-links') ||
              line.startsWith('no port-channel min-links'),
        )
        .toList();
    final minimumMatch = minimumCommands.length == 1
        ? _min.firstMatch(minimumCommands.single)
        : null;
    final parsed = minimumMatch == null ? null : int.parse(minimumMatch[1]!);
    final rules = commands.where(_allow.hasMatch).toList();
    final allowed =
        port.isTrunk &&
            rules.isNotEmpty &&
            _absoluteAllow.hasMatch(rules.first) &&
            port.trunkAllowListKnown
        ? (port.trunkAllowed?.contains(vlan) ?? true)
        : null;
    return (minimum: parsed == 0 ? null : parsed, allowed: allowed);
  }
}

final class _Capture {
  _Capture(this.name, this.port);

  final String name;
  final int port;
  DateTime? time;
  List<String>? summary;
  List<String>? config;
}
