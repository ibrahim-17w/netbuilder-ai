import 'network_tools.dart';

enum _IosRouteState { discard, missing, selected, unknown }

/// Reads two address-specific IOS lookups only when both router roles are
/// explicitly labeled. It does not run commands or modify a lab.
abstract final class IosRoutePairEvidence {
  static final _vrfMarker = RegExp(r'^Flow VRF\b', caseSensitive: false);
  static final _vrfFlow = RegExp(
    r'^Flow VRF ([\w.-]{1,48}):\s*([\w.-]{1,48})\s+([\d.]+)\s+(?:->|\u2192)\s+([\w.-]{1,48})\s+([\d.]+)$',
    caseSensitive: false,
  );
  static final _vrfCommand = RegExp(
    r'^([\w.-]{1,48})[>#]\s*show ip route vrf ([\w.-]{1,48})\s+([\d.]+)$',
    caseSensitive: false,
  );
  static final _devicePrompt = RegExp(r'^[\w.-]+[>#]');
  static final _flow = RegExp(
    r'^Flow:\s+([\w.-]{1,48})\s+([\d.]+)\s+(?:->|\u2192)\s+([\w.-]{1,48})\s+([\d.]+)$',
    caseSensitive: false,
  );
  static final _command = RegExp(
    r'^([\w.-]{1,48})[>#]\s*show ip route\s+([\d.]+)$',
    caseSensitive: false,
  );
  static final _otherLookup = RegExp(
    r'^[\w.-]+[>#]\s*show ip route\b',
    caseSensitive: false,
  );
  static final _route = RegExp(
    r'^Routing entry for ([\d.]+)/(\d{1,2})(?:, supernet)?$',
    caseSensitive: false,
  );
  static final _static = RegExp(
    r'^Known via "static"(?:,|$)',
    caseSensitive: false,
  );
  static final _next = RegExp(r'^\*\s+(.*)$');
  static final _protocol = RegExp(
    r'^Known via "[\w -]+"(?:,|$)',
    caseSensitive: false,
  );
  static final _null0 = RegExp(
    r'^(?:directly connected,\s+via\s+)?null\s*0(?:,.*)?$',
    caseSensitive: false,
  );
  static final _direct = RegExp(
    r'^directly connected,\s+via\s+([a-zA-Z][\w./-]*)(?:,.*)?$',
    caseSensitive: false,
  );
  static final _nextIp = RegExp(r'^([\d.]+)(?:[\s,]|$)');
  static final _hostIp = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');

  static String? reply(
    String raw, {
    required bool arabic,
    void Function(
      ({
        String vrf,
        String left,
        String from,
        String right,
        String to,
        String reverse,
      }),
    )?
    onObservedVrf,
  }) {
    if (raw.length > 20000 ||
        !raw.contains('\n') ||
        (!raw.toLowerCase().contains('flow:') &&
            !raw.toLowerCase().contains('flow vrf')) ||
        !raw.toLowerCase().contains('show ip route')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw.split('\n').map((line) => line.trim()).toList();
    final vrf = _vrfReply(lines, arabic: arabic, onObserved: onObservedVrf);
    if (vrf != null) return vrf;
    final flows = lines.map(_flow.firstMatch).nonNulls.toList();
    final hint = say(
      'Use Flow: source-gateway source-IP -> destination-gateway destination-IP, '
          'then paste one named IOS show ip route lookup for the opposite host '
          'on each gateway. Compare the actual routing contexts before drawing a conclusion.',
      '\u0623\u0631\u0633\u0644 \u0648\u0635\u0641 \u0627\u0644\u062a\u062f\u0641\u0642 \u0628\u0627\u0633\u0645\u064e\u064a \u0627\u0644\u0645\u0648\u062c\u0651\u0647\u064a\u0646 \u0648\u0639\u0646\u0648\u0627\u0646\u064e\u064a \u0627\u0644\u0637\u0631\u0641\u064a\u0646\u060c \u062b\u0645 \u0646\u0627\u062a\u062c show ip route \u0627\u0644\u0643\u0627\u0645\u0644 \u0644\u0643\u0644 \u0648\u062c\u0647\u0629\u060c \u0636\u0645\u0646 \u0633\u064a\u0627\u0642 \u0627\u0644\u062a\u0648\u062c\u064a\u0647 \u0646\u0641\u0633\u0647.',
    );
    if (flows.length != 1) return hint;
    final flow = flows.single;
    final left = flow[1]!, from = flow[2]!, right = flow[3]!, to = flow[4]!;
    if (_ip(from) == null ||
        _ip(to) == null ||
        _ip(from) == _ip(to) ||
        left.toLowerCase() == right.toLowerCase()) {
      return hint;
    }
    final blocks = <String, List<String>>{};
    String? active;
    for (final line in lines) {
      final command = _command.firstMatch(line);
      if (command != null) {
        final owner = command[1]!.toLowerCase();
        final expected = owner == left.toLowerCase()
            ? to
            : owner == right.toLowerCase()
            ? from
            : null;
        if (expected == null ||
            _ip(command[2]!) != _ip(expected) ||
            blocks.containsKey(owner)) {
          return hint;
        }
        active = owner;
        blocks[owner] = [];
      } else if (_otherLookup.hasMatch(line)) {
        // Unsupported selectors cannot be silently merged with default lookups.
        return hint;
      } else if (RegExp(r'^[\w.-]+[>#]').hasMatch(line) ||
          line.startsWith('\u0060\u0060\u0060') ||
          _flow.hasMatch(line)) {
        active = null;
      } else if (active != null && line.isNotEmpty) {
        blocks[active]!.add(line);
      }
    }
    if (blocks.length != 2) return hint;
    final forward = _state(blocks[left.toLowerCase()]!, to);
    final reverse = _state(blocks[right.toLowerCase()]!, from);
    String explain(_IosRouteState state) => switch (state) {
      _IosRouteState.missing => say(
        'the router reports no route in this lookup context.',
        '\u0627\u0644\u0645\u0648\u062c\u0651\u0647 \u064a\u0628\u0644\u0651\u063a \u0623\u0646 \u0627\u0644\u0648\u062c\u0647\u0629 \u0644\u064a\u0633\u062a \u0641\u064a \u062c\u062f\u0648\u0644 \u0627\u0644\u062a\u0648\u062c\u064a\u0647 \u0636\u0645\u0646 \u0647\u0630\u0627 \u0627\u0644\u0633\u064a\u0627\u0642.',
      ),
      _IosRouteState.discard => say(
        'the selected static route points to Null0 (discard).',
        '\u0627\u0644\u0645\u0633\u0627\u0631 \u0627\u0644\u0645\u062e\u062a\u0627\u0631 \u064a\u0634\u064a\u0631 \u0625\u0644\u0649 Null0 \u0628\u062f\u0644\u0627\u064b \u0645\u0646 \u0625\u0639\u0627\u062f\u0629 \u0627\u0644\u062a\u0648\u062c\u064a\u0647.',
      ),
      _IosRouteState.selected => say(
        'a matching selection is shown; forwarding is not proved.',
        '\u0638\u0647\u0631 \u0645\u0633\u0627\u0631 \u0645\u0637\u0627\u0628\u0642 \u0644\u0643\u0646 \u0630\u0644\u0643 \u0644\u0627 \u064a\u062b\u0628\u062a \u0646\u062c\u0627\u062d \u0625\u0631\u0633\u0627\u0644 \u0627\u0644\u062d\u0632\u0645.',
      ),
      _IosRouteState.unknown => say(
        'not enough consistent output to verify the selected route.',
        '\u0644\u0627 \u064a\u0643\u0641\u064a \u0627\u0644\u0645\u0642\u062a\u0637\u0641 \u0644\u062a\u0623\u0643\u064a\u062f \u0627\u0644\u0645\u0633\u0627\u0631 \u0627\u0644\u0645\u062e\u062a\u0627\u0631.',
      ),
    };
    final f = forward == _IosRouteState.discard,
        r = reverse == _IosRouteState.discard;
    return [
      '$left -> $to: ${explain(forward)}',
      '$right -> $from: ${explain(reverse)}',
      if (f && r)
        say(
          'The pasted lookups show a discard in both directions.',
          '\u064a\u0639\u0631\u0636 \u0627\u0644\u0645\u0648\u062c\u0651\u0647\u0627\u0646 \u0645\u0633\u0627\u0631\u0627\u062a \u0625\u0633\u0642\u0627\u0637 \u0641\u064a \u0627\u0644\u0627\u062a\u062c\u0627\u0647\u064a\u0646.',
        )
      else if (f)
        say(
          'The forward lookup selects a discard; this is not evidence the return side caused the loss.',
          '\u0627\u0644\u062f\u0644\u064a\u0644 \u064a\u0634\u064a\u0631 \u0625\u0644\u0649 \u0625\u0633\u0642\u0627\u0637 \u0641\u064a \u0627\u062a\u062c\u0627\u0647 \u0627\u0644\u0630\u0647\u0627\u0628 \u0636\u0645\u0646 \u062c\u062f\u0648\u0644 \u0627\u0644\u062a\u0648\u062c\u064a\u0647 \u0627\u0644\u0645\u0639\u0631\u0648\u0636.',
        )
      else if (r)
        say(
          'The return lookup selects a discard; this is not evidence the forward side caused the loss.',
          '\u0627\u0644\u062f\u0644\u064a\u0644 \u064a\u0634\u064a\u0631 \u0625\u0644\u0649 \u0625\u0633\u0642\u0627\u0637 \u0641\u064a \u0627\u062a\u062c\u0627\u0647 \u0627\u0644\u0639\u0648\u062f\u0629 \u0636\u0645\u0646 \u062c\u062f\u0648\u0644 \u0627\u0644\u062a\u0648\u062c\u064a\u0647 \u0627\u0644\u0645\u0639\u0631\u0648\u0636.',
        ),
      say(
        'Read-only comparison of the two pasted contexts. Verify the active policy and live traffic before making any change.',
        '\u0647\u0630\u0647 \u0645\u0642\u0627\u0631\u0646\u0629 \u0644\u0644\u0645\u062e\u0631\u062c\u0627\u062a \u0641\u0642\u0637\u060c \u0648\u0644\u064a\u0633\u062a \u0627\u062e\u062a\u0628\u0627\u0631 \u0627\u062a\u0635\u0627\u0644 \u0648\u0644\u0627 \u0625\u0630\u0646\u0627\u064b \u0628\u062a\u063a\u064a\u064a\u0631 \u0627\u0644\u0625\u0639\u062f\u0627\u062f\u0627\u062a.',
      ),
    ].join('\n');
  }

  static String? _vrfReply(
    List<String> lines, {
    required bool arabic,
    void Function(
      ({
        String vrf,
        String left,
        String from,
        String right,
        String to,
        String reverse,
      }),
    )?
    onObserved,
  }) {
    final declarations = lines.where(_vrfMarker.hasMatch).toList();
    if (declarations.isEmpty) return null;
    String say(String en, String ar) => arabic ? ar : en;
    final hint = say(
      'Give one exact forward and one exact return lookup in the declared VRF. '
          'Use Flow VRF <name>: <source gateway> <source IP> -> '
          '<destination gateway> <destination IP>, then paste the named '
          'show ip route vrf outputs, including any Routing Table line.',
      'أرسل بحثاً دقيقاً للذهاب وآخر للعودة ضمن VRF المحددة. استخدم '
          'Flow VRF <name>: <source gateway> <source IP> -> '
          '<destination gateway> <destination IP> ثم مخرجات show ip route vrf '
          'مع أسماء الموجّهات وسطر Routing Table إن وجد.',
    );
    if (declarations.length != 1 || lines.any(_flow.hasMatch)) return hint;
    final flow = _vrfFlow.firstMatch(declarations.single);
    if (flow == null) return hint;
    final context = flow[1]!,
        left = flow[2]!,
        from = flow[3]!,
        right = flow[4]!,
        to = flow[5]!;
    if (_ip(from) == null ||
        _ip(to) == null ||
        _ip(from) == _ip(to) ||
        left.toLowerCase() == right.toLowerCase()) {
      return hint;
    }
    final rows = <String, List<String>>{};
    String? active;
    for (final line in lines) {
      final cmd = _vrfCommand.firstMatch(line);
      if (cmd != null) {
        active = null;
        // VRF names are compared exactly; do not borrow another table.
        if (cmd[2] != context) continue;
        final owner = cmd[1]!.toLowerCase();
        final target = owner == left.toLowerCase()
            ? to
            : owner == right.toLowerCase()
            ? from
            : null;
        if (target == null ||
            _ip(cmd[3]!) != _ip(target) ||
            rows.containsKey(owner)) {
          return hint;
        }
        active = owner;
        rows[owner] = [];
      } else if (_command.hasMatch(line)) {
        active = null; // A global comparison is separate.
      } else if (_otherLookup.hasMatch(line)) {
        return hint; // Do not hide an unsupported selector.
      } else if (_vrfMarker.hasMatch(line) ||
          line.startsWith('\u0060\u0060\u0060') ||
          _devicePrompt.hasMatch(line)) {
        active = null;
      } else if (active != null && line.isNotEmpty) {
        rows[active]!.add(line);
      }
    }
    if (rows.length != 2) return hint;
    _IosRouteState read(String owner, String target) {
      final block = rows[owner.toLowerCase()]!;
      final tables = block
          .where((s) => s.toLowerCase().startsWith('routing table:'))
          .toList();
      if (tables.length > 1 ||
          (tables.isNotEmpty &&
              tables.single.substring(14).trim() != context)) {
        return _IosRouteState.unknown;
      }
      return _state(block.where((s) => !tables.contains(s)).toList(), target);
    }

    String describe(String owner, String target, {required bool forward}) {
      final state = read(owner, target);
      final direction = forward ? 'Forward' : 'Return';
      final arDirection = forward ? 'الذهاب' : 'العودة';
      if (state == _IosRouteState.missing) {
        return say(
          '$direction lookup in VRF $context is missing on $owner for $target.',
          'لا يوجد مسار $arDirection ضمن VRF $context على $owner للعنوان $target.',
        );
      }
      final why = switch (state) {
        _IosRouteState.discard => say(
          'selects a static discard (Null0).',
          'يختار مسار إسقاط ثابت (Null0).',
        ),
        _IosRouteState.selected => say(
          'shows a matching route, not proof of forwarding.',
          'يعرض مساراً مطابقاً ولا يثبت التمرير.',
        ),
        _ => say(
          'not enough consistent output to confirm the decision.',
          'لا توجد مخرجات متسقة كافية لتأكيد القرار.',
        ),
      };
      return say(
        '$direction lookup in VRF $context on $owner for $target: $why',
        'بحث $arDirection ضمن VRF $context على $owner للعنوان $target: $why',
      );
    }

    final reverse = read(right, from);
    if (reverse != _IosRouteState.unknown) {
      onObserved?.call((
        vrf: context,
        left: left,
        from: from,
        right: right,
        to: to,
        reverse: reverse.name,
      ));
    }
    return [
      describe(left, to, forward: true),
      describe(right, from, forward: false),
      say(
        'Other routing tables are not evidence for VRF $context. A missing route '
            'does not authorize route leaking. Confirm the intended service access and '
            'check the next hop within VRF $context before proposing a change.',
        'جداول التوجيه الأخرى ليست دليلاً على VRF $context. غياب المسار لا يبرّر '
            'تبادل المسارات بين الجداول. تحقّق من الوصول المسموح للخدمة ومن القفزة التالية '
            'داخل VRF $context قبل اقتراح أي تغيير.',
      ),
    ].join('\n');
  }

  static int? _ip(String text) =>
      _hostIp.hasMatch(text) ? NetworkTools.ipToInt(text) : null;

  static _IosRouteState _state(List<String> block, String target) {
    if (block.length == 1 &&
        block.single.toLowerCase() == '% network not in table') {
      return _IosRouteState.missing;
    }
    final routes = block.map(_route.firstMatch).nonNulls.toList();
    if (routes.length != 1) return _IosRouteState.unknown;
    final prefix = routes.single;
    if (_ip(prefix[1]!) == null ||
        !NetworkTools.contains('${prefix[1]}/${prefix[2]}', target)) {
      return _IosRouteState.unknown;
    }
    if (block.where(_protocol.hasMatch).length != 1) {
      return _IosRouteState.unknown;
    }
    final headers = block
        .where((line) => line == 'Routing Descriptor Blocks:')
        .toList();
    if (headers.length != 1) return _IosRouteState.unknown;
    final descriptors = block.skip(block.indexOf(headers.single) + 1).toList();
    // The asterisk does not rule out other installed paths. Only assert a
    // unique decision when the complete visible descriptor block has one
    // path row and its metric line, with no unstarred alternatives.
    final metric = RegExp(
      r'^Route metric is \d+, traffic share count is \d+$',
      caseSensitive: false,
    );
    if (descriptors.length != 2 ||
        !_next.hasMatch(descriptors.first) ||
        !metric.hasMatch(descriptors.last)) {
      return _IosRouteState.unknown;
    }
    final next = _next.firstMatch(descriptors.first)![1]!;
    if (_null0.hasMatch(next)) {
      return block.where(_static.hasMatch).length == 1
          ? _IosRouteState.discard
          : _IosRouteState.unknown;
    }
    final nextIp = _nextIp.firstMatch(next);
    if (_direct.hasMatch(next) || (nextIp != null && _ip(nextIp[1]!) != null)) {
      return _IosRouteState.selected;
    }
    return _IosRouteState.unknown;
  }
}
