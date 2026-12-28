import 'packet_tracer/catalog.dart' show ptPortName;

enum TrunkObservationState {
  notAllowed,
  allowedInactive,
  activeNotForwarding,
  forwarding,
  incomplete,
  conflicting,
  selectionNeeded,
  editRefused,
}

class TrunkOutputFinding {
  final TrunkObservationState state;
  final String text;
  final String? port, nextCommand;
  final int? vlan;
  const TrunkOutputFinding(
    this.state,
    this.text, {
    this.port,
    this.vlan,
    this.nextCommand,
  });
}

/// Stricter than the legacy LabShowOutput teaching preview: all three
/// sections are necessary before characterizing a selected VLAN.
abstract final class TrunkOutputDiagnosis {
  static const _show = 'show interfaces trunk';
  static final _header = RegExp(r'^port\s+vlans\s+(.+)$', caseSensitive: false);
  static final _statusHeader = RegExp(
    r'^port\s+mode\s+encapsulation\s+status\s+native\s+vlan$',
    caseSensitive: false,
  );
  static const _sections = [
    'allowed on trunk',
    'allowed and active in management domain',
    'in spanning tree forwarding state and not pruned',
  ];
  static const _portPattern =
      r'(?:fa(?:stethernet)?|gi(?:g(?:abitethernet)?)?|te(?:ngigabitethernet)?|eth(?:ernet)?|po(?:rt-channel)?)\d+(?:/\d+){0,3}(?:\.\d+)?';
  static final _port = RegExp(r'^' + _portPattern + r'$', caseSensitive: false);
  static final _inlinePort = RegExp(
    r'\b' + _portPattern + r'\b',
    caseSensitive: false,
  );
  static final _showLine = RegExp(
    r'^(?:[\w.-]+[>#]\s*)?show\s+interfaces?\s+trunk\s*$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(r'^[\w.-]+(?:\([^)]+\))?[>#]\s*$');
  static final _fence = RegExp(r'^\x60{3}');
  static final _vlan = RegExp(
    r'\bvlan\s*[:#]?\s*(\d{1,5})\b',
    caseSensitive: false,
  );
  static final _edit = RegExp(
    r'\b(?:fix|apply|change|modify|edit|configure|enable|remove|add)\s+(?:this|the|it|my|vlan\s*\d+|trunk|port|now|on\b)'
    r'|(?:^|[.;\n]\s*|\b(?:please|can you|could you|then|and)\s+)allow\s+(?:this|the|vlan\s*\d+|trunk|port)\b'
    r'|(?:^|\n)\s*(?:(?:\S+#\s*)?conf(?:igure)?\s+t(?:erminal)?|(?:no\s+)?switchport\s+trunk\b|write\s+memory\b|copy\s+running-config)\b'
    r'|(?:طبّ?ق|صلّ?ح|أصلح|عدّ?ل|أضف|اضف|احذف|غيّر|فعّل|اسمح)\s+(?:هذا|ذلك|الشبكة|الترانك|المنفذ|(?:vlan\s*)?\d+|بـ|بـ?\s*vlan)',
    caseSensitive: false,
  );

  /// Claim actual pasted trunk tables, not generic questions about the CLI.
  static TrunkOutputFinding? maybeAnswer(
    String request, {
    bool arabic = false,
  }) {
    final lines = request.split('\n').map(_clean);
    if (!lines.any((l) => _header.hasMatch(l) || _statusHeader.hasMatch(l))) {
      return null;
    }
    if (_edit.hasMatch(_asciiDigits(request))) return _refusal(arabic);
    final vlans = {
      for (final m in _vlan.allMatches(_asciiDigits(request))) int.parse(m[1]!),
    };
    if (vlans.length != 1) {
      return _message(
        TrunkObservationState.selectionNeeded,
        arabic,
        'Name exactly one VLAN (1–4094) to check in the pasted trunk output.',
        'حدّد رقم VLAN واحدًا فقط (من 1 إلى 4094) لفحصه في المخرجات الملصقة.',
      );
    }
    final ports = <String, String>{};
    var data = false;
    for (final line in lines) {
      if (_header.hasMatch(line) ||
          _statusHeader.hasMatch(line) ||
          _showLine.hasMatch(line)) {
        data = true;
      }
      if (_fence.hasMatch(line) || _prompt.hasMatch(line)) {
        data = false;
        continue;
      }
      if (!data || line.contains('?') || line.contains('؟')) {
        for (final m in _inlinePort.allMatches(line)) {
          ports[ptPortName(m[0]!)] = m[0]!;
        }
      }
    }
    if (ports.length > 1) {
      return _message(
        TrunkObservationState.selectionNeeded,
        arabic,
        'Name the one trunk interface you want checked.',
        'حدّد منفذ ترانك واحدًا تريد فحصه.',
        vlan: vlans.single,
      );
    }
    return interpret(
      request,
      vlan: vlans.single,
      port: ports.values.firstOrNull,
      arabic: arabic,
    );
  }

  static TrunkOutputFinding _refusal(bool ar) => _message(
    TrunkObservationState.editRefused,
    ar,
    'Pasted output does not authorize a change. No command was sent and no file was edited. Ask for a read-only diagnosis of one VLAN first.',
    'المخرجات الملصقة ليست إذنًا بالتعديل. لم يُرسَل أي أمر ولم يُعدَّل أي ملف. اطلب أولًا تشخيص VLAN واحدة للقراءة فقط.',
  );

  static TrunkOutputFinding interpret(
    String output, {
    required int vlan,
    String? port,
    bool arabic = false,
  }) {
    if (_edit.hasMatch(_asciiDigits(output))) return _refusal(arabic);
    final selected = port?.trim();
    if (vlan < 1 ||
        vlan > 4094 ||
        (selected != null && !_port.hasMatch(selected))) {
      return _message(
        TrunkObservationState.selectionNeeded,
        arabic,
        'Choose a VLAN from 1–4094 and, for a multi-port table, one valid interface.',
        'اختر رقم VLAN من 1 إلى 4094، وحدّد منفذًا صالحًا إذا تضمّن الجدول عدة منافذ.',
      );
    }
    TrunkOutputFinding incomplete() => _message(
      TrunkObservationState.incomplete,
      arabic,
      'The pasted trunk output is incomplete or unreadable. Paste all three sections from one switch: allowed, allowed and active, and forwarding/not pruned.',
      'مخرجات الترانك الملصقة ناقصة أو غير مقروءة. ألصق الأقسام الثلاثة من سويتش واحد: المسموح بها، والمسموح بها والنشطة، والتي في حالة تمرير وغير مستبعدة.',
      vlan: vlan,
      port: selected,
      command: _show,
    );
    TrunkOutputFinding conflict() => _message(
      TrunkObservationState.conflicting,
      arabic,
      'The pasted sections conflict or contain duplicate rows. Paste one fresh trunk table from one switch without combining outputs.',
      'الأقسام الملصقة متعارضة أو تحتوي على صفوف مكرّرة. ألصق جدول ترانك جديدًا من سويتش واحد فقط دون دمج المخرجات.',
      vlan: vlan,
      port: selected,
      command: _show,
    );
    if (output.length > 32000) return incomplete();
    final tables = <String, Map<String, Set<int>>>{};
    final names = <String, String>{};
    Map<String, String>? status;
    String? section;
    bool started = false, ended = false;
    var showCommands = 0;
    for (final raw in output.split('\n')) {
      final line = _clean(raw);
      if (line.isEmpty) continue;
      if (_fence.hasMatch(line) || _prompt.hasMatch(line)) {
        if (started) ended = true;
        continue;
      }
      if (_showLine.hasMatch(line)) {
        if (++showCommands > 1 || started) return conflict();
        continue;
      }
      if (_statusHeader.hasMatch(line)) {
        if (started) return conflict();
        status = {};
        section = 'status';
        started = true;
        continue;
      }
      final header = _header.firstMatch(line);
      if (header != null) {
        final name = header[1]!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        if (ended || tables.containsKey(name)) return conflict();
        if (tables.length >= _sections.length ||
            name != _sections[tables.length]) {
          return incomplete();
        }
        tables[name] = {};
        section = name;
        started = true;
        continue;
      }
      if (!started || ended) continue;
      if (line.contains('?') || line.contains('؟')) {
        ended = true;
        continue;
      }
      final space = line.indexOf(RegExp(r'\s'));
      if (space < 1 || section == null) return incomplete();
      final name = line.substring(0, space),
          rest = line.substring(space).trim();
      if (!_port.hasMatch(name)) return incomplete();
      final key = ptPortName(name);
      names.putIfAbsent(key, () => name);
      if (section == 'status') {
        final row = rest.split(RegExp(r'\s+'));
        if (row.length != 4 || _validVlan(row.last) == null) {
          return incomplete();
        }
        if (status!.containsKey(key)) return conflict();
        status[key] = row[2].toLowerCase();
      } else {
        final values = _readSet(rest);
        if (values == null) return incomplete();
        final table = tables[section]!;
        if (table.containsKey(key)) return conflict();
        table[key] = values;
      }
    }
    final a = tables[_sections[0]],
        b = tables[_sections[1]],
        c = tables[_sections[2]];
    if (a == null || b == null || c == null || a.isEmpty) return incomplete();
    final keys = a.keys;
    if (keys.length != b.length ||
        keys.length != c.length ||
        (status != null && keys.length != status.length) ||
        keys.any(
          (k) =>
              !b.containsKey(k) ||
              !c.containsKey(k) ||
              (status != null && !status.containsKey(k)),
        )) {
      return incomplete();
    }
    for (final k in keys) {
      if (!a[k]!.containsAll(b[k]!) ||
          !b[k]!.containsAll(c[k]!) ||
          (status != null && status[k] != 'trunking')) {
        return conflict();
      }
    }
    final key = selected != null
        ? ptPortName(selected)
        : keys.length == 1
        ? keys.single
        : null;
    if (key == null || !a.containsKey(key)) {
      final available = keys.map((e) => names[e]).take(12).join(', ');
      return _message(
        TrunkObservationState.selectionNeeded,
        arabic,
        'Choose one interface present in all three sections: $available.',
        'اختر منفذًا واحدًا موجودًا في الأقسام الثلاثة: $available.',
        vlan: vlan,
        port: selected,
      );
    }
    final name = names[key]!;
    final (state, en, ar, command) = !a[key]!.contains(vlan)
        ? (
            TrunkObservationState.notAllowed,
            'The paste does not list VLAN $vlan in the allowed set on $name. Verify the exact interface setting before proposing any change.',
            'لا تدرج المخرجات الملصقة VLAN $vlan ضمن القائمة المسموحة على $name. تحقّق من إعداد المنفذ قبل اقتراح أي تعديل.',
            'show running-config interface $name',
          )
        : !b[key]!.contains(vlan)
        ? (
            TrunkObservationState.allowedInactive,
            'VLAN $vlan is allowed on $name, but the paste does not list it as active on this switch. Check the VLAN database.',
            'إن VLAN $vlan مسموح بها على $name، لكن المخرجات لا تعرضها كنشطة على هذا السويتش. افحص قاعدة بيانات VLAN.',
            'show vlan id $vlan',
          )
        : !c[key]!.contains(vlan)
        ? (
            TrunkObservationState.activeNotForwarding,
            'VLAN $vlan is allowed and active on $name but not in the forwarding/not-pruned list. Check its spanning-tree state before inferring pruning.',
            'إن VLAN $vlan مسموح بها ونشطة على $name، لكنها ليست ضمن قائمة التمرير دون استبعاد. افحص حالة الشجرة الممتدة قبل افتراض استبعادها.',
            'show spanning-tree vlan $vlan',
          )
        : (
            TrunkObservationState.forwarding,
            'The paste shows VLAN $vlan forwarding and not pruned on $name. This does not prove end-to-end delivery. Check the recorded peer port on the neighboring switch next.',
            'تعرض المخرجات الملصقة VLAN $vlan في حالة تمرير ودون استبعاد على $name. هذا لا يثبت وصول الحزمة؛ افحص المنفذ المقابل على السويتش المجاور.',
            _show,
          );
    return _message(
      state,
      arabic,
      en,
      ar,
      port: name,
      vlan: vlan,
      command: command,
    );
  }

  static String _clean(String line) =>
      line.trim().replaceFirst(RegExp(r'^>\s*'), '');
  static String _asciiDigits(String text) =>
      text.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });
  static int? _validVlan(String s) {
    final n = int.tryParse(s);
    return n != null && n >= 1 && n <= 4094 ? n : null;
  }

  static Set<int>? _readSet(String text) {
    final s = text.toLowerCase();
    if (s == 'none') return {};
    if (s == 'all') return {for (var n = 1; n <= 4094; n++) n};
    final out = <int>{};
    for (final item in s.split(',')) {
      final match = RegExp(
        r'^(\d{1,4})(?:\s*-\s*(\d{1,4}))?$',
      ).firstMatch(item.trim());
      if (match == null) return null;
      final first = _validVlan(match[1]!),
          last = _validVlan(match[2] ?? match[1]!);
      if (first == null || last == null || last < first) return null;
      for (var n = first; n <= last; n++) {
        out.add(n);
      }
    }
    return out;
  }

  static TrunkOutputFinding _message(
    TrunkObservationState state,
    bool ar,
    String en,
    String ara, {
    int? vlan,
    String? port,
    String? command,
  }) => TrunkOutputFinding(
    state,
    [
      ar ? ara : en,
      if (command != null)
        ar
            ? 'التحقّق التالي للقراءة فقط: $command'
            : 'Next read-only check: $command',
    ].join('\n'),
    port: port,
    vlan: vlan,
    nextCommand: command,
  );
}
