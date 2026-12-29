import 'network_tools.dart';

/// Read-only DHCPv4 capacity reasoning from explicitly reported local ranges.
/// Never uses a peer's DHCP scope as capacity for the local server.
abstract final class DhcpCapacityEvidence {
  static final _marker = RegExp(
    r'^(?:dhcp(?:v4)? capacity|سعة dhcp(?:v4)?)\b',
    caseSensitive: false,
  );
  static final _head = RegExp(
    r'^(?:dhcp(?:v4)? capacity|سعة dhcp(?:v4)?)\s*:\s*([^/\s]+)/(\d{1,2})$',
    caseSensitive: false,
  );
  static final _field = RegExp(r'^([^:=]+)\s*[:=]\s*(.+)$');
  static final _ipv4 = RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$');
  static final _demand = RegExp(r'^\d{1,10}$');
  static const _aliases = {
    'pool': 'pool',
    'local pool': 'pool',
    'النطاق': 'pool',
    'النطاق المحلي': 'pool',
    'exclusions': 'exclude',
    'الاستثناءات': 'exclude',
    'bindings': 'bindings',
    'leases': 'bindings',
    'الإيجارات': 'bindings',
    'conflicts': 'conflicts',
    'التعارضات': 'conflicts',
    'inventory': 'inventory',
    'الجرد': 'inventory',
    'demand': 'demand',
    'الطلب': 'demand',
    'peer': 'peer',
    'النظير': 'peer',
    'peer pool': 'peerPool',
    'relay address': 'relay',
    'giaddr': 'relay',
    'selection': 'selection',
    'selection address': 'selectionAddress',
    'نطاق النظير': 'peerPool',
  };
  static const _none = {'none', 'لا يوجد', 'لا شيء'};
  static const _unknown = {'unknown', 'غير معروف', 'غير مؤكد'};
  static const _sameTime = {'same-time', 'نفس الوقت', 'الوقت نفسه'};
  static const _nonSynchronizing = {
    'unavailable non-synchronizing',
    'available non-synchronizing',
    'غير متاح ولا يزامن',
    'متاح ولا يزامن',
  };

  static String? revise(String raw, String correction) {
    final change = _field.firstMatch(_normalize(correction));
    if (change == null) return null;
    final key = _aliases[change[1]!.trim()];
    final value = change[2]!.trim();
    // Demand changes do not invalidate a historical inventory calculation.
    // Restoring "same-time" needs the complete inventory, not a toggle.
    final revisesSelection =
        key == 'selection' && const {'unknown', 'giaddr-only'}.contains(value);
    if (key != 'demand' &&
        !(key == 'inventory' && _unknown.contains(value)) &&
        !revisesSelection) {
      return null;
    }
    final lines = raw
        .split('\n')
        .map(_normalize)
        .where(
          (line) => line.isNotEmpty && !line.startsWith('\u0060\u0060\u0060'),
        )
        .toList();
    final start = lines.indexWhere(_marker.hasMatch);
    if (start < 0) return null;
    bool keep(String line) {
      final field = _aliases[_field.firstMatch(line)?[1]?.trim()];
      return field != key && !(revisesSelection && field == 'selectionAddress');
    }

    return [
      lines[start],
      ...lines.skip(start + 1).where(keep),
      '$key: $value',
    ].join('\n');
  }

  static String? reply(
    String raw, {
    required bool arabic,
    void Function()? onValid,
    void Function(
      ({
        String scope,
        String? giaddr,
        bool selected,
        int eligible,
        int? free,
        int demand,
      }),
    )?
    onObserved,
  }) {
    if (raw.length > 12000) return null;
    final lines = raw
        .split('\n')
        .map(_normalize)
        .where((line) => line.isNotEmpty && !line.startsWith('```'))
        .toList();
    final index = lines.indexWhere(_marker.hasMatch);
    if (index < 0) return null;
    String say(String en, String ar) => arabic ? ar : en;
    final hint = say(
      'Use one DHCP capacity: <IPv4 subnet/CIDR> block with Pool, '
          'Exclusions, Bindings, Conflicts, Demand and Inventory. Write inclusive '
          'full IPv4 ranges (start-end), individual IPs, or none. Use '
          'Inventory: same-time only for complete current Bindings and Conflicts. '
          'For an independent peer, use Peer: unavailable non-synchronizing and '
          'Peer pool: <ranges> when known. Peer capacity will not be borrowed.',
      'استخدم كتلة سعة DHCP: <شبكة IPv4/CIDR> مع النطاق والاستثناءات والإيجارات '
          'والتعارضات والطلب والجرد. اكتب مدى شاملاً بعناوين IPv4 كاملة أو عناوين '
          'مفردة أو لا يوجد. اكتب الجرد: نفس الوقت فقط إذا كانت الإيجارات '
          'والتعارضات كاملة وحديثة. يمكنك تحديد النظير: غير متاح ولا يزامن '
          'ونطاق النظير إن عُرف؛ لا تُحتسب سعة النظير.',
    );
    if (index != 0 &&
        !(index == 1 &&
            lines.first.length <= 150 &&
            (lines.first.endsWith('?') || lines.first.endsWith('؟')))) {
      return hint;
    }
    final head = _head.firstMatch(lines[index]);
    if (head == null) return hint;
    final base = _address(head[1]!);
    final bits = int.parse(head[2]!);
    if (base == null || bits < 1 || bits > 30) return hint;
    final size = 1 << (32 - bits);
    final last = base + size - 1;
    // Ordinary unicast broadcast subnets only, not /31 point-to-point,
    // multicast, loopback, or a scope crossing one of those ranges.
    if (base % size != 0 ||
        !_unicast(base + 1) ||
        !_unicast(last - 1) ||
        (base < 0x7f000000 && last >= 0x7f000000)) {
      return hint;
    }
    final attrs = <String, String>{};
    for (final line in lines.skip(index + 1)) {
      final m = _field.firstMatch(line);
      if (m == null) return hint;
      final key = _aliases[m[1]!.trim()];
      if (key == null || attrs.containsKey(key)) return hint;
      attrs[key] = m[2]!.trim();
    }
    final pool = _ranges(attrs['pool']);
    final excluded = _ranges(attrs['exclude']);
    final demandText = attrs['demand'];
    final inventory = attrs['inventory'];
    final peer = attrs['peer'];
    final peerPool = _ranges(attrs['peerPool']);
    final bindings = _ranges(attrs['bindings']);
    final conflicts = _ranges(attrs['conflicts']);
    bool malformed(String key, List<_Range>? value) {
      final raw = attrs[key];
      return raw != null && value == null && !_unknown.contains(raw);
    }

    if (pool == null ||
        pool.isEmpty ||
        excluded == null ||
        demandText == null ||
        !_demand.hasMatch(demandText) ||
        (inventory != null &&
            !_sameTime.contains(inventory) &&
            !_unknown.contains(inventory)) ||
        (peer != null &&
            !_nonSynchronizing.contains(peer) &&
            !_unknown.contains(peer)) ||
        (attrs.containsKey('peerPool') && !_nonSynchronizing.contains(peer)) ||
        malformed('peerPool', peerPool) ||
        malformed('bindings', bindings) ||
        malformed('conflicts', conflicts)) {
      return hint;
    }

    final relayText = attrs['relay'];
    final selectedText = attrs['selectionAddress'];
    final mode = attrs['selection'];
    final relay = relayText == null ? null : _address(relayText);
    final selected = selectedText == null ? null : _address(selectedText);
    if ((relayText != null && (relay == null || !_unicast(relay))) ||
        (selectedText != null && (selected == null || !_unicast(selected))) ||
        (mode != null &&
            !const {
              'giaddr-only',
              'link-selection',
              'unknown',
            }.contains(mode))) {
      return hint;
    }
    if ((mode == 'link-selection' && selected == null) ||
        (selectedText != null && mode != 'link-selection')) {
      return say(
        'Provide the effective selection address only with Selection: link-selection, when the server is known to honor that option.',
        'أرسل عنوان اختيار الشبكة الفعلي مع Selection: link-selection فقط عندما يكون معروفاً أن الخادم يأخذ هذا الخيار في الحسبان.',
      );
    }
    if (mode == 'giaddr-only' && relay == null) {
      return say(
        'Provide the nonzero server-side relay address (giaddr) for the reported transaction.',
        'أرسل عنوان المرحّل غير الصفري (giaddr) كما ظهر قرب الخادم للمعاملة المذكورة.',
      );
    }
    if (mode == 'giaddr-only' && (relay == base || relay == last)) {
      return say(
        'That giaddr is the expected subnet or broadcast address, not a usable relay interface address for that subnet. Confirm the capture and mask.',
        'هذا العنوان هو عنوان الشبكة المتوقعة أو عنوان البث، وليس عنوان واجهة ترحيل صالحاً فيها. تحقق من الالتقاط والقناع.',
      );
    }
    final activeSelection = mode == 'giaddr-only' ? relay : selected;
    final scopeKnown = activeSelection != null;
    final hasSelectionEvidence = mode != null || relayText != null;
    final expected = '${head[1]}/$bits';
    final inExpected =
        activeSelection != null &&
        activeSelection >= base &&
        activeSelection <= last;
    final appliesToClient =
        !hasSelectionEvidence || (mode == 'giaddr-only' && inExpected);
    onValid?.call();
    final demand = int.parse(demandText);
    final usable = _intersect(pool, [(low: base + 1, high: last - 1)]);
    final configured = _subtract(usable, excluded);
    final overlap = _intersect(configured, peerPool ?? const []);
    final eligible = _subtract(configured, overlap);
    final configuredCount = _count(configured);
    final eligibleCount = _count(eligible);
    final peerRangeUnknown = peer != null && peerPool == null;
    final measuredFree =
        onObserved != null &&
            _sameTime.contains(inventory) &&
            bindings != null &&
            conflicts != null &&
            !peerRangeUnknown
        ? eligibleCount -
              _count(_intersect(eligible, _merge([...bindings, ...conflicts])))
        : null;
    onObserved?.call((
      scope: expected,
      giaddr: relayText,
      selected: mode == 'giaddr-only' && inExpected,
      eligible: eligibleCount,
      free: measuredFree,
      demand: demand,
    ));

    final out = [
      if (hasSelectionEvidence)
        if (!scopeKnown)
          say(
            'The actual pool selection is not confirmed. A relay address by itself does not rule out link selection or a server policy. The counts below apply only to the expected pool.',
            'اختيار النطاق الفعلي غير مؤكّد. عنوان المرحّل وحده لا يستبعد خيار اختيار الرابط أو سياسة الخادم. الأعداد أدناه تخص النطاق المتوقع فقط.',
          )
        else if (mode == 'link-selection' && inExpected)
          say(
            selected == base
                ? 'The server-honored link selection points at the expected network address $expected. It identifies a link, not necessarily the exact allocation pool; confirm the server-selected pool.'
                : 'The server-honored link selection $selectedText falls in the expected range but is not its network address ($expected). Verify the effective subnet and server-selected pool.',
            selected == base
                ? 'اختيار الوصلة المعتمد لدى الخادم يشير إلى عنوان الشبكة المتوقع $expected، لكنه لا يحدد بالضرورة نطاق التخصيص الفعلي. تحقق من النطاق الذي اختاره الخادم.'
                : 'عنوان اختيار الوصلة $selectedText يقع ضمن المجال المتوقع لكنه ليس عنوان شبكته ($expected). تحقق من الشبكة ونطاق التخصيص الفعلي.',
          )
        else
          say(
            '${mode == 'link-selection' ? 'The server-honored link selection' : 'With the stated giaddr-only rule, the selection address'} '
                '${mode == 'link-selection' ? selectedText : relayText} is ${inExpected ? 'within' : 'outside'} the expected $expected.'
                '${inExpected ? '' : ' Free addresses here do not establish capacity for that client. Confirm the server-selected scope and ingress relay/VLAN before changing the pool.'}',
            '${mode == 'link-selection' ? 'حسب خيار اختيار الرابط الذي يأخذ به الخادم، العنوان' : 'حسب قاعدة giaddr المعطاة، العنوان'} '
                '${mode == 'link-selection' ? selectedText : relayText} ${inExpected ? 'داخل' : 'خارج'} الشبكة المتوقعة $expected.'
                '${inExpected ? '' : ' العناوين الحرة هنا لا تثبت وجود سعة لهذا العميل. تحقّق من النطاق الذي اختاره الخادم وواجهة المرحّل أو VLAN.'}',
          ),

      say(
        'Configured local pool after subnet clipping and exclusions: '
            '$configuredCount eligible addresses before inventory.',
        'النطاق المحلي بعد استبعاد العناوين خارج الشبكة والاستثناءات: '
            '$configuredCount عنواناً مؤهلاً قبل احتساب الجرد.',
      ),
      if (overlap.isNotEmpty)
        say(
          'Withheld ${_count(overlap)} address(es) overlapping the independent '
              'peer pool. Local eligible capacity: $eligibleCount. A peer being '
              'down does not transfer its address ownership or existing leases.',
          'استُبعد ${_count(overlap)} عنواناً مشتركاً مع نطاق النظير المستقل. '
              'السعة المحلية المؤهلة: $eligibleCount. تعطل النظير لا ينقل '
              'ملكية عناوينه أو إيجاراته الحالية.',
        ),
      if (peer != null)
        say(
          'No addresses from the peer pool are added to local capacity.'
              '${peerPool == null ? ' The peer’s range was not verified; verify non-overlap before relying on the result.' : ''}',
          'لم تُضَف عناوين من نطاق النظير إلى السعة المحلية.'
              '${peerPool == null ? ' لم يُثبَت نطاق النظير؛ تحقّق من عدم التداخل قبل الاعتماد على النتيجة.' : ''}',
        ),
    ];
    if (!_sameTime.contains(inventory) ||
        bindings == null ||
        conflicts == null) {
      out.add(
        say(
          'Configured-only ceiling: $eligibleCount address(es). Actual free '
              'capacity is unknown without complete, same-time local bindings and '
              'conflicts. Demand: $demand.'
              '${demand > eligibleCount ? ' Even the configured ceiling is short by ${demand - eligibleCount}.' : ' The configured ceiling is not evidence the demand can be met now.'}',
          'الحد الأقصى من الإعدادات فقط: $eligibleCount عنواناً. السعة الحرة الفعلية '
              'غير معروفة دون جرد كامل ومتزامن للإيجارات المحلية والتعارضات. الطلب: $demand.'
              '${demand > eligibleCount ? ' حتى السقف المضبوط يقل عن الطلب بـ ${demand - eligibleCount}.' : ' السقف المضبوط لا يثبت إمكانية تلبية الطلب الآن.'}',
        ),
      );
    } else {
      final occupied = _intersect(
        eligible,
        _merge([...bindings, ...conflicts]),
      );
      final free = _subtract(eligible, occupied);
      final occupiedCount = _count(occupied);
      final freeCount = _count(free);
      final sample = free.take(12).map(_rangeText).join(', ');
      out.add(
        peerRangeUnknown
            ? say(
                'At most $freeCount locally unoccupied addresses on the reported inventory. '
                    'Safe free capacity remains unverified until peer overlap is ruled out.',
                '\u062d\u062f \u0623\u0642\u0635\u0649 $freeCount \u0639\u0646\u0648\u0627\u0646\u064b\u0627. \u0627\u0644\u0633\u0639\u0629 \u0627\u0644\u0622\u0645\u0646\u0629 \u063a\u064a\u0631 \u0645\u0624\u0643\u0651\u062f\u0629 \u062d\u062a\u0649 \u0641\u062d\u0635 \u0627\u0644\u062a\u062f\u0627\u062e\u0644.',
              )
            : say(
                'Scoped readback: $eligibleCount eligible − $occupiedCount unique '
                    'occupied/conflict addresses = $freeCount free. Demand: $demand.'
                    '${free.isEmpty ? '' : ' Free address ranges: $sample${free.length > 12 ? ', …' : ''}.'}',
                'حسب الجرد المحدد: $eligibleCount مؤهلاً − $occupiedCount عنواناً '
                    'مشغولاً أو متعارضاً دون تكرار = $freeCount حراً. الطلب: $demand.'
                    '${free.isEmpty ? '' : ' نطاقات العناوين الحرة: $sample${free.length > 12 ? '، …' : ''}.'}',
              ),
      );
      out.add(
        demand > freeCount
            ? say(
                appliesToClient
                    ? 'Local capacity is short by ${demand - freeCount} address(es).'
                    : 'The expected pool alone is short by ${demand - freeCount} address(es); this does not establish a shortage in the client-selected pool.',
                appliesToClient
                    ? 'السعة المحلية أقل من الطلب بـ ${demand - freeCount} عنواناً.'
                    : 'النطاق المتوقع وحده ينقصه ${demand - freeCount} عنواناً؛ وهذا لا يثبت وجود نقص في النطاق الذي اختاره الخادم للعميل.',
              )
            : peerRangeUnknown
            ? say(
                'Do not conclude the demand can be met until the independent peer range is verified.',
                '\u0644\u0627 \u062a\u0641\u062a\u0631\u0636 \u062a\u0644\u0628\u064a\u0629 \u0627\u0644\u0637\u0644\u0628 \u0642\u0628\u0644 \u0627\u0644\u062a\u062d\u0642\u0642 \u0645\u0646 \u0646\u0637\u0627\u0642 \u0627\u0644\u0646\u0638\u064a\u0631.',
              )
            : !appliesToClient
            ? say(
                'The expected pool has enough addresses on the supplied counts. Whether the client can use that pool is a separate question.',
                'تكفي عناوين النطاق المتوقع بحسب الأعداد المعطاة، لكن إمكانية استخدام العميل لهذا النطاق مسألة أخرى.',
              )
            : say(
                'The local free count covers the stated demand with '
                    '${freeCount - demand} address(es) remaining, on the supplied facts.',
                'العناوين المحلية الحرة تكفي الطلب المذكور ويتبقى '
                    '${freeCount - demand} عنواناً حسب الأدلة المتاحة.',
              ),
      );
    }
    out.add(
      say(
        'This does not verify relay reachability, failover behavior, or a client '
            'receiving a lease. Do not clear bindings/conflicts or move another '
            'server’s range on the basis of these counts.',
        'هذا لا يثبت إمكانية الوصول عبر المرحّل أو نجاح التحويل الاحتياطي أو '
            'استلام العميل لإيجار. لا تمسح الإيجارات أو التعارضات ولا تنقل نطاق '
            'خادم آخر اعتماداً على هذه الأعداد.',
      ),
    );
    return out.join('\n');
  }

  static String _normalize(String input) => input
      .trim()
      .toLowerCase()
      .replaceAll('،', ',')
      .replaceAll(RegExp(r'[–—]'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });

  static int? _address(String raw) {
    if (!_ipv4.hasMatch(raw) ||
        raw.split('.').any((part) => part.length > 1 && part.startsWith('0'))) {
      return null;
    }
    return NetworkTools.ipToInt(raw);
  }

  static bool _unicast(int ip) =>
      (ip >> 24) > 0 && (ip >> 24) != 127 && (ip >> 24) < 224;

  static List<_Range>? _ranges(String? raw) {
    if (raw == null || _unknown.contains(raw)) return null;
    if (_none.contains(raw)) return const [];
    final parts = raw.split(',');
    if (parts.length > 128) return null;
    final ranges = <_Range>[];
    for (final value in parts) {
      final pair = value.split('-');
      if (pair.length > 2) return null;
      final low = _address(pair.first.trim());
      final high = _address(pair.last.trim());
      if (low == null || high == null || low > high) return null;
      ranges.add((low: low, high: high));
    }
    return _merge(ranges);
  }

  static List<_Range> _merge(List<_Range> ranges) {
    final ordered = ranges.toList()..sort((a, b) => a.low.compareTo(b.low));
    final result = <_Range>[];
    for (final next in ordered) {
      if (result.isEmpty || next.low > result.last.high + 1) {
        result.add(next);
      } else if (next.high > result.last.high) {
        result[result.length - 1] = (low: result.last.low, high: next.high);
      }
    }
    return result;
  }

  static List<_Range> _intersect(List<_Range> left, List<_Range> right) {
    final result = <_Range>[];
    for (var i = 0, j = 0; i < left.length && j < right.length;) {
      final a = left[i], b = right[j];
      final low = a.low > b.low ? a.low : b.low;
      final high = a.high < b.high ? a.high : b.high;
      if (low <= high) result.add((low: low, high: high));
      if (a.high < b.high) {
        i++;
      } else {
        j++;
      }
    }
    return result;
  }

  static List<_Range> _subtract(List<_Range> left, List<_Range> right) {
    final result = <_Range>[];
    for (final span in left) {
      var next = span.low;
      for (final cut in right) {
        if (cut.high < next) continue;
        if (cut.low > span.high) break;
        if (cut.low > next) result.add((low: next, high: cut.low - 1));
        if (cut.high >= span.high) {
          next = span.high + 1;
          break;
        }
        next = cut.high + 1;
      }
      if (next <= span.high) result.add((low: next, high: span.high));
    }
    return result;
  }

  static int _count(List<_Range> ranges) =>
      ranges.fold(0, (sum, span) => sum + span.high - span.low + 1);

  static String _rangeText(_Range span) {
    final low = NetworkTools.intToIp(span.low);
    if (span.low == span.high) return low;
    return '$low–${NetworkTools.intToIp(span.high)}';
  }
}

typedef _Range = ({int low, int high});
