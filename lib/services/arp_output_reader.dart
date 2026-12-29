typedef ArpOutputReport = ({
  String command,
  String vendor,
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
});

abstract final class ArpOutputReader {
  static const _v4 = r'\d{1,3}(?:\.\d{1,3}){3}';
  static const _mac =
      r'(?:[a-f0-9]{4}(?:\.[a-f0-9]{4}){2}|[a-f0-9]{2}(?:[:-][a-f0-9]{2}){5})';
  static final _iosHeader = RegExp(
    r'^Protocol\s+Address\s+Age\s*\(min\)\s*Hardware Addr\s+Type\s+Interface\b',
    caseSensitive: false,
  );
  static final _winHeader = RegExp(
    r'^Internet Address\s+Physical Address\s+Type\b',
    caseSensitive: false,
  );
  static final _ios = RegExp(
    r'^Internet\s+('
    '$_v4'
    r')\s+(?:\d+|-)\s+('
    '$_mac'
    r'|Incomplete)\s+ARPA(?:\s+([A-Za-z][A-Za-z0-9_./:-]*))?$',
    caseSensitive: false,
  );
  static final _adapter = RegExp(
    r'^Interface:\s+('
    '$_v4'
    r')\s+---\s+0x[0-9a-f]+$',
    caseSensitive: false,
  );
  static final _windowRow = RegExp(
    '^($_v4)'
    r'\s+'
    '($_mac)'
    r'\s+(dynamic|static)$',
    caseSensitive: false,
  );
  static final _linux = RegExp(
    '^($_v4)'
    r'\s+dev\s+([A-Za-z0-9][A-Za-z0-9_.:-]*)\s+'
    r'(?:lladdr\s+('
    '$_mac'
    r')\s+)?(?:(?:router|extern_learn|extern_valid|offload|managed)\s+)*'
    r'(REACHABLE|STALE|DELAY|PROBE|INCOMPLETE|FAILED|PERMANENT|NOARP)$',
    caseSensitive: false,
  );
  static final _iosVrf = RegExp(
    r'^(?:Routing Table|VRF):\s*([A-Za-z0-9_.:-]+)$',
    caseSensitive: false,
  );

  static String? _ipKey(String value) {
    final octets = value.split('.');
    if (octets.length != 4) return null;
    final numbers = octets.map(int.tryParse).toList();
    if (numbers.any((n) => n == null || n < 0 || n > 255)) return null;
    return numbers.join('.');
  }

  static ArpOutputReport? analyze(String text) {
    final lines = text.split('\n').map((s) => s.trim()).toList();
    final ios = lines.any(_iosHeader.hasMatch) || lines.any(_ios.hasMatch);
    final windows =
        lines.any(_winHeader.hasMatch) || lines.any(_adapter.hasMatch);
    final linux = lines.any(_linux.hasMatch);
    final platforms = (ios ? 1 : 0) + (windows ? 1 : 0) + (linux ? 1 : 0);
    if (platforms == 0) return null;
    final command = ios
        ? 'show ip arp'
        : windows
        ? 'arp -a'
        : 'ip -4 neigh show';
    final vendor = platforms > 1
        ? 'Mixed output'
        : ios
        ? 'Cisco IOS'
        : windows
        ? 'Windows'
        : 'Linux';
    final en = <String>[];
    final ar = <String>[];
    final next = <String>{};
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    ArpOutputReport report() => (
      command: command,
      vendor: vendor,
      findings: en,
      arabicFindings: ar,
      nextCommands: next.toList(),
    );
    if (platforms > 1) {
      add(
        'This paste combines different ARP output formats. Compare one device and capture at a time.',
        'تجمع المخرجات صيغاً مختلفة لجداول ARP. افحص لقطة واحدة من جهاز واحد في كل مرة.',
      );
      return report();
    }

    final entries = <(String, String, String, String?, String, String?)>{};
    final mappings = <(String, String, String), Set<String>>{};
    var scope = '';
    for (final line in lines) {
      String? ip, mac, iface;
      var state = '';
      if (windows) {
        final adapter = _adapter.firstMatch(line)?.group(1);
        if (adapter != null) {
          scope = _ipKey(adapter) ?? '';
          continue;
        }
        final m = _windowRow.firstMatch(line);
        if (m == null) continue;
        ip = m.group(1);
        mac = m.group(2);
        state = m.group(3)!.toUpperCase();
      } else if (ios) {
        final vrf = _iosVrf.firstMatch(line)?.group(1);
        if (vrf != null) {
          scope = vrf;
          continue;
        }
        final m = _ios.firstMatch(line);
        if (m == null) continue;
        ip = m.group(1);
        mac = m.group(2);
        iface = m.group(3);
        if (mac?.toLowerCase() == 'incomplete') {
          mac = null;
          state = 'INCOMPLETE';
        }
      } else {
        final m = _linux.firstMatch(line);
        if (m == null) continue;
        ip = m.group(1);
        iface = m.group(2);
        mac = m.group(3);
        state = m.group(4)!.toUpperCase();
      }
      final key = ip == null ? null : _ipKey(ip);
      if (key == null) continue;
      final int first = int.parse(key.split('.').first);
      final special =
          first >= 224 && first <= 239 ||
          key == '255.255.255.255' ||
          mac?.replaceAll(RegExp(r'[.:-]'), '').toLowerCase() == 'ffffffffffff';
      if (special) state = 'GROUP';
      final keyInterface = iface ?? '';
      entries.add((key, scope, keyInterface, mac, state, iface));
      if (mac != null &&
          !special &&
          state != 'FAILED' &&
          state != 'INCOMPLETE') {
        final canonical = mac.toLowerCase().replaceAll(RegExp(r'[.:-]'), '');
        mappings
            .putIfAbsent((key, scope, keyInterface), () => {})
            .add(canonical);
      }
    }
    if (entries.isEmpty) {
      add(
        'No readable entries were shown. A missing ARP row alone does not prove failure.',
        'لا تظهر إدخالات مقروءة. غياب إدخال ARP وحده لا يثبت وجود عطل.',
      );
      next.add(command);
      return report();
    }

    final seen = <(String, String, String)>{};
    for (final (ip, table, keyIface, mac, state, iface) in entries.take(40)) {
      final place = windows && table.isNotEmpty
          ? ' on adapter $table'
          : iface != null
          ? ' on $iface'
          : '';
      final placeAr = windows && table.isNotEmpty
          ? ' على المحوّل $table'
          : iface != null
          ? ' على $iface'
          : '';
      final scopeText = ios && table.isNotEmpty ? ' (VRF $table)' : '';
      final label = '$ip$place$scopeText';
      final labelAr = '$ip$placeAr$scopeText';
      final key = (ip, table, keyIface);
      final conflict = (mappings[key]?.length ?? 0) > 1;
      if (conflict) {
        if (seen.add(key)) {
          add(
            '$label has conflicting mappings in the pasted scope. Compare one capture from the same device and interface; this does not prove a duplicate IP.',
            'تظهر لـ $label روابط عناوين متعارضة. قارن لقطة واحدة من الجهاز والواجهة نفسيهما؛ هذا لا يثبت تكرار عنوان IP.',
          );
        }
        continue;
      }
      final (finding, arabic) = switch (state) {
        'GROUP' => (
          'multicast or broadcast entry, not evidence that a host replied',
          'إدخال بث متعدد أو عام، وليس دليلاً على رد جهاز',
        ),
        'INCOMPLETE' => (
          'resolution not complete in this capture',
          'لم يكتمل اكتشاف عنوان طبقة الوصلة في اللقطة',
        ),
        'FAILED' => (
          'neighbor check failed in this capture; the cause is not shown',
          'فشل التحقق من الجار في اللقطة؛ السبب غير مثبت',
        ),
        'STALE' => (
          'cached mapping $mac; STALE is not a failure by itself',
          'ربط مخزّن $mac؛ حالة STALE لا تعني عطلاً بحد ذاتها',
        ),
        _ => (
          'cached mapping $mac, not proof of current end-to-end connectivity',
          'ربط مخزّن $mac، وليس دليلاً على اتصال حالي بين الطرفين',
        ),
      };
      if (mac == null && !const {'FAILED', 'INCOMPLETE'}.contains(state)) {
        add(
          '$label: no link-layer address shown ($state).',
          '$labelAr: لا يظهر عنوان طبقة وصلة ($state).',
        );
      } else {
        add('$label: $finding.', '$labelAr: $arabic.');
      }
      if (linux && iface != null && next.isEmpty) {
        next.add('ip -4 neigh show dev $iface');
      }
      if (ios && table.isNotEmpty && next.isEmpty) {
        next.add('show ip arp vrf $table');
      }
    }
    if (entries.length > 40) {
      add(
        'Only the first 40 parsed entries are shown.',
        'تم عرض أول 40 إدخالاً مقروءاً فقط.',
      );
    }
    if (next.isEmpty) next.add(command);
    return report();
  }
}
