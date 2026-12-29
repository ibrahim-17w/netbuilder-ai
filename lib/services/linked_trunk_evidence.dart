import 'packet_tracer/catalog.dart' show ptPortName;
import 'trunk_output_diagnosis.dart';

typedef _End = ({String host, String port});

/// Offline comparison of two named, user-declared opposite trunk ports.
/// Never infers adjacency from matching port names, VLAN IDs or paste order.
abstract final class LinkedTrunkEvidence {
  static const _host = r'([A-Za-z0-9_][A-Za-z0-9_.-]{0,127})';
  static const _port =
      r'((?:Fa(?:stEthernet)?|Gi(?:g(?:abitEthernet)?)?|Te(?:nGigabitEthernet)?|Eth(?:ernet)?|Po(?:rt-channel)?)\d+(?:/\d+){0,3})';
  static final _link = RegExp(
    r'^(?:(?:physical\s+link|link|وصلة|الوصلة|رابط|الرابط)\s*:\s*)?' +
        _host +
        r'[\s:]+' +
        _port +
        r'\s*(?:<[-=]+>|↔|--+|\s+(?:connects\s+to|is\s+connected\s+to|متصل\s+بـ?|إلى)\s+)\s*' +
        _host +
        r'[\s:]+' +
        _port +
        r'\s*[.;]?$',
    caseSensitive: false,
  );
  static final _cli = RegExp(
    r'^' + _host + r'[>#]\s*show\s+interfaces?\s+trunk\s*$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(r'^[\w.-]+(?:\([^)]*\))?[>#]');
  static final _nativeHeader = RegExp(
    r'^Port\s+Mode\s+Encapsulation\s+Status\s+Native\s+vlan$',
    caseSensitive: false,
  );
  static final _sectionHeader = RegExp(
    r'^Port\s+Vlans\s+',
    caseSensitive: false,
  );
  static final _vlan = RegExp(
    r'\bvlans?[ \t]*[:#]?[ \t]*(\d+)\b',
    caseSensitive: false,
  );
  static final _arabicNumerals = RegExp('[\u0660-\u0669\u06f0-\u06f9]');
  static String _digits(String s) => s.replaceAllMapped(_arabicNumerals, (m) {
    final c = m[0]!.codeUnitAt(0);
    return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
  });
  static String _portKey(String s) =>
      ptPortName(s).replaceFirst(RegExp(r'^portchannel(?=\d)'), 'po');
  static String _label(_End e) => [e.host, e.port].join(' ');

  static String? reply(
    String raw, {
    required bool arabic,
    void Function(
      ({
        String left,
        String right,
        int vlan,
        bool bothForward,
        bool nativeKnown,
        bool nativeMismatch,
      }),
    )?
    onObserved,
  }) {
    if (!raw.contains('\n') ||
        raw.length > 64000 ||
        !raw.toLowerCase().contains('trunk')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim().replaceFirst(RegExp(r'^>\s+'), ''))
        .toList();
    final headers = [
      for (var i = 0; i < lines.length; i++)
        if (_cli.firstMatch(lines[i]) case final m?) (i, m[1]!.toLowerCase()),
    ];
    // Single-switch and generic educational prompts belong to other readers.
    if (headers.length < 2 ||
        !lines.any(
          (s) => _nativeHeader.hasMatch(s) || _sectionHeader.hasMatch(s),
        )) {
      return null;
    }
    final hint = say(
      'To compare both ends, give one explicit link (for example: Link: SW1 Gi0/1 <-> SW2 Gi0/2) and one named show interfaces trunk capture per switch. Two tables alone do not identify peers.',
      'لمقارنة الطرفين، حدّد وصلة واحدة مثل Link: SW1 Gi0/1 <-> SW2 Gi0/2 ثم أرفق مخرجات show interfaces trunk مرة واحدة باسم كل مبدّل. الجدولان وحدهما لا يحددان التناظر.',
    );
    final links = lines.map(_link.firstMatch).nonNulls.toList();
    if (headers.length != 2 || links.length != 1) return hint;
    final m = links.single;
    final ends = [(host: m[1]!, port: m[2]!), (host: m[3]!, port: m[4]!)];
    final hosts = ends.map((e) => e.host.toLowerCase()).toSet();
    if (hosts.length != 2 ||
        headers.map((h) => h.$2).toSet().length != 2 ||
        !headers.every((h) => hosts.contains(h.$2))) {
      return hint;
    }
    // Keep write requests read-only, using the same guard as single-switch capture review.
    if (TrunkOutputDiagnosis.maybeAnswer(raw, arabic: arabic)
        case final finding?
        when finding.state == TrunkObservationState.editRefused) {
      return finding.text;
    }
    final captures = <String, List<String>>{};
    final context = <String>[];
    String? active;
    for (final line in lines) {
      final cmd = _cli.firstMatch(line);
      if (cmd != null) {
        active = cmd[1]!.toLowerCase();
        captures[active] = [];
      } else if (line.startsWith('~~~') ||
          line.startsWith('\x60\x60\x60') ||
          _prompt.hasMatch(line) ||
          _link.hasMatch(line)) {
        active = null;
      } else if (active == null) {
        context.add(line);
      } else if (line.contains('?') ||
          line.contains('؟') ||
          _vlan.hasMatch(_digits(line))) {
        // A trailing question/selection is not a data row.
        context.add(line);
        active = null;
      } else {
        captures[active]!.add(line);
      }
    }
    final selection = _digits(context.join('\n'));
    final shorthandList = RegExp(
      r'\bvlans?[ \t]*[:#]?[ \t]*\d+[ \t]*(?:[-,\u060c\u2013\u2014/]|and|or|to|through|\u0648|\u0623\u0648|\u0625\u0644\u0649)[ \t]*\d+',
      caseSensitive: false,
    ).hasMatch(selection);
    final vlanIds = _vlan
        .allMatches(selection)
        .map((m) => int.tryParse(m[1]!) ?? -1)
        .toSet();
    if (shorthandList ||
        vlanIds.length > 1 ||
        vlanIds.any((v) => v < 1 || v > 4094)) {
      return say(
        'Specify one VLAN from 1–4094 for this link comparison.',
        'حدّد VLAN واحدة من 1 إلى 4094 لمقارنتها على طرفَي الوصلة.',
      );
    }
    final target = vlanIds.firstOrNull;
    final native = <int?>[];
    final states = <TrunkObservationState>[];
    final summaries = <String>[];
    for (final e in ends) {
      final block = captures[e.host.toLowerCase()]!;
      native.add(_native(block, e.port));
      if (target == null) continue;
      // The existing single-device interpreter already validates duplicates,
      // full section order and the allowed ⊇ active ⊇ forwarding invariant.
      String normPo(String s) => s.replaceFirst(
        RegExp(r'^port-channel(?=\d)', caseSensitive: false),
        'Po',
      );
      final finding = TrunkOutputDiagnosis.interpret(
        block.map(normPo).join('\n'),
        vlan: target,
        port: normPo(e.port),
        arabic: arabic,
      );
      states.add(finding.state);
      final text = switch (finding.state) {
        TrunkObservationState.notAllowed => say('not allowed', 'غير مسموح بها'),
        TrunkObservationState.allowedInactive => say(
          'allowed but inactive',
          'مسموح بها ولكنها غير نشطة',
        ),
        TrunkObservationState.activeNotForwarding => say(
          'active, but not listed as forwarding/not pruned',
          'نشطة، لكنها غير مدرجة ضمن شبكات التمرير غير المقلمة',
        ),
        TrunkObservationState.forwarding => say(
          'forwarding and not pruned',
          'تُمرّر ولم تُقلّم',
        ),
        _ => null,
      };
      final label = _label(e);
      if (text == null) {
        return say(
          'Cannot compare VLAN $target: incomplete, contradictory or unselected port data for $label. Paste one complete, fresh show interfaces trunk from each switch, including the named ports.',
          'تعذرت مقارنة VLAN $target: بيانات المنفذ $label ناقصة أو متناقضة أو غير محددة. أرسل مخرجات show interfaces trunk كاملة وحديثة من كل مبدّل، متضمنة المنفذين المحددين.',
        );
      }
      summaries.add('$label: $text');
    }
    final left = _label(ends.first), right = _label(ends.last);
    final a = native.first, b = native.last;
    final nativeStatement = a == null || b == null
        ? say(
            'Native VLAN comparison unavailable: both named ports need a unique trunking status row showing their native VLAN.',
            'تعذرت مقارنة VLAN الأصلية: يلزم صف حالة واحد لكل منفذ محدد يبيّن أن الربط trunking ويعرض VLAN الأصلية.',
          )
        : a == b
        ? say(
            'Native VLAN: both named ports report $a.',
            'VLAN الأصلية: كلا المنفذين يذكران $a.',
          )
        : say(
            'Native VLAN mismatch: $left reports $a; $right reports $b. Untagged traffic can be classified into different VLANs. This does not establish that all tagged traffic fails.',
            'اختلاف في VLAN الأصلية: يذكر $left القيمة $a ويذكر $right القيمة $b. قد تُصنّف الإطارات غير الموسومة في شبكتين مختلفتين؛ وهذا لا يثبت فشل كل الحركة الموسومة.',
          );
    if (target == null) {
      return '$nativeStatement\n${say('Name one VLAN to compare its allowed, active and forwarding state on this declared link.', 'حدّد VLAN واحدة لمقارنة السماح والنشاط والتمرير على طرفَي الوصلة المذكورة.')}';
    }
    final nativeEnd = a != null && b != null && (a == target) != (b == target)
        ? (a == target ? left : right)
        : null;
    final selectedNativeWarning = nativeEnd == null
        ? null
        : say(
            'VLAN $target is native only on $nativeEnd. Even if both tables '
                'list it as forwarding, verify native tagging at both endpoints '
                'before treating this service as working or changing the allow-list.',
            'VLAN $target \u0623\u0635\u0644\u064a\u0629 \u0639\u0644\u0649 $nativeEnd \u0641\u0642\u0637. '
                '\u062a\u062d\u0642\u0642 \u0645\u0646 \u0627\u0644\u0648\u0633\u0645 \u0639\u0644\u0649 \u0627\u0644\u0637\u0631\u0641\u064a\u0646 \u0642\u0628\u0644 \u0627\u0639\u062a\u0628\u0627\u0631 \u0627\u0644\u062e\u062f\u0645\u0629 \u0633\u0644\u064a\u0645\u0629.',
          );
    final idx = states.indexWhere((s) => s != TrunkObservationState.forwarding);
    onObserved?.call((
      left: '${ends.first.host}:${_portKey(ends.first.port)}',
      right: '${ends.last.host}:${_portKey(ends.last.port)}',
      vlan: target,
      bothForward: idx == -1,
      nativeKnown: a != null && b != null,
      nativeMismatch: nativeEnd != null,
    ));
    final conclusion = idx == -1
        ? say(
            'Both ports list VLAN $target as forwarding. That does not prove end-to-end delivery.',
            'كلا المنفذين يذكران تمرير VLAN $target. هذا لا يثبت وصول الحركة من المصدر إلى الوجهة.',
          )
        : say(
            'VLAN $target is not listed as forwarding at both ends. Check the reported state locally; these snapshots do not establish the sole cause of an outage.',
            'لا تظهر VLAN $target ضمن قائمة التمرير عند كلا الطرفين. تحقّق من الحالة في كل مبدّل؛ هذه اللقطات لا تثبت سبباً وحيداً للانقطاع.',
          );
    final next = [
      for (int i = 0; i < states.length; i++)
        switch (states[i]) {
          TrunkObservationState.notAllowed => [
            ends[i].host,
            'show running-config interface',
            ends[i].port,
          ].join(' '),
          TrunkObservationState.allowedInactive => [
            ends[i].host,
            'show vlan id',
            target,
          ].join(' '),
          TrunkObservationState.activeNotForwarding => [
            ends[i].host,
            'show spanning-tree vlan',
            target,
          ].join(' '),
          _ => '',
        },
    ].where((s) => s.isNotEmpty).join('; ');
    return [
      'VLAN $target',
      ...summaries,
      nativeStatement,
      ?selectedNativeWarning,
      conclusion,
      if (next.isNotEmpty)
        say('Next read-only checks: $next', 'خطوات التحقق للقراءة فقط: $next'),
    ].join('\n');
  }

  static int? _native(List<String> block, String port) {
    final starts = [
      for (var i = 0; i < block.length; i++)
        if (_nativeHeader.hasMatch(block[i])) i,
    ];
    if (starts.length != 1) return null;
    int? value;
    for (final line in block.skip(starts.single + 1)) {
      if (line.isEmpty) continue;
      if (_sectionHeader.hasMatch(line)) break;
      final parts = line.split(RegExp(r'\s+'));
      if (_portKey(parts.first) != _portKey(port)) continue;
      if (value != null ||
          parts.length != 5 ||
          parts[3].toLowerCase() != 'trunking') {
        return null;
      }
      value = int.tryParse(parts.last);
      if (value == null || value < 1 || value > 4094) return null;
    }
    return value;
  }
}
