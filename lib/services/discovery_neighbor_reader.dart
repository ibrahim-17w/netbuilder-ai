typedef DiscoveryNeighborReport = ({
  String command,
  List<(String, String, String)> advertisements,
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
});

/// Reads discovery advertisements from IOS tables without making a topology
/// edit or treating a neighbor advertisement as proof of packet forwarding.
abstract final class DiscoveryNeighborReader {
  static final _prompt = RegExp(
    r'^(?:\S+[#>][ \t]*)?show[ \t]+(cdp|lldp)[ \t]+neighbors(?:[ \t]+(detail))?[ \t]*$',
    caseSensitive: false,
  );
  static final _brief = RegExp(
    r'^Device ID[ \t]+Local (?:Intf|Intrfce|Interface)[ \t]+(?:Hold[ -]?(?:tme|time)|Hldtme)[ \t]+Capability\b[^\r\n]*\bPort ID\b',
    caseSensitive: false,
  );
  static final _iface = RegExp(
    r'^[A-Za-z][A-Za-z0-9_.:/-]*(?:[ \t]+\d+(?:/\d+)+)?$',
  );
  static final _cdpPorts = RegExp(
    r'^Interface:[ \t]*([^,]+),[ \t]*Port ID \(outgoing port\):[ \t]*(.+)$',
    caseSensitive: false,
  );
  static final _name = RegExp(r'^Device ID:[ \t]*(.+)$', caseSensitive: false);
  static final _local = RegExp(
    r'^(?:Local Intf|Local Interface):[ \t]*(.+)$',
    caseSensitive: false,
  );
  static final _chassis = RegExp(
    r'^Chassis id:[ \t]*(.+)$',
    caseSensitive: false,
  );
  static final _port = RegExp(r'^Port id:[ \t]*(.+)$', caseSensitive: false);
  static final _sysName = RegExp(
    r'^System Name:[ \t]*(.+)$',
    caseSensitive: false,
  );

  static DiscoveryNeighborReport? analyze(String text) {
    final lines = text.split('\n').map((s) => s.trim()).toList();
    final prompts = lines
        .map(_prompt.firstMatch)
        .whereType<RegExpMatch>()
        .toList();
    final heads = lines.where(_brief.hasMatch).toList();
    final cdpDetail =
        lines.any(_name.hasMatch) && lines.any(_cdpPorts.hasMatch);
    final lldpDetail =
        lines.any(_chassis.hasMatch) &&
        lines.any(_local.hasMatch) &&
        lines.any(_port.hasMatch);
    final trulyEmpty = lines.any(
      (s) => RegExp(
        r'^(?:Total (?:cdp|lldp) entries displayed\s*:\s*0|%?[ \t]*No (?:CDP|LLDP) neighbors(?: found)?\.?)$',
        caseSensitive: false,
      ).hasMatch(s),
    );
    if (heads.isEmpty &&
        !cdpDetail &&
        !lldpDetail &&
        !(trulyEmpty && prompts.isNotEmpty)) {
      return null;
    }
    final endPrompt = RegExp(r'^\S+[#>](?:\s|$)');
    final firstInput = prompts.firstOrNull;
    final isLldp =
        firstInput?.group(1)?.toLowerCase() == 'lldp' ||
        lldpDetail ||
        (heads.firstOrNull?.toLowerCase().contains('local intf') ?? false) &&
            !(heads.firstOrNull?.toLowerCase().contains('platform') ?? false);
    final protocol = isLldp ? 'lldp' : 'cdp';
    final detail = firstInput?.group(2) != null || cdpDetail || lldpDetail;
    final suffix = detail ? ' detail' : '';
    final command = 'show $protocol neighbors$suffix';
    final en = <String>[];
    final ar = <String>[];
    final next = <String>[];
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    final rows = <(String, String, String)>{};
    DiscoveryNeighborReport report() => (
      advertisements: List.unmodifiable(rows),
      command: command,
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
    );
    final prompted = firstInput?.group(1)?.toLowerCase();
    final conflicting =
        (prompted == 'cdp' && lldpDetail) || (prompted == 'lldp' && cdpDetail);
    if (prompts.length > 1 ||
        heads.length > 1 ||
        (cdpDetail && lldpDetail) ||
        conflicting) {
      add(
        'The paste appears to contain more than one discovery capture. Paste one command result from one device.',
        'تبدو المخرجات مجمّعة من أكثر من لقطة اكتشاف. أرسل نتيجة أمر واحد من جهاز واحد.',
      );
      return report();
    }
    void save(String? local, String? id, String? port) {
      if (local == null || id == null || port == null) return;
      if (!_iface.hasMatch(local) ||
          id.isEmpty ||
          port.isEmpty ||
          id.length > 128 ||
          port.length > 128) {
        return;
      }
      rows.add((local, id, port));
    }

    if (detail) {
      final block = <String, String>{};
      void flush() {
        save(block['local'], block['name'] ?? block['chassis'], block['port']);
        block.clear();
      }

      for (final line in lines) {
        if (RegExp(r'^-{3,}$').hasMatch(line)) {
          flush();
        } else if (isLldp) {
          final local = _local.firstMatch(line)?.group(1);
          if (local != null) {
            if (block.containsKey('local')) flush();
            block['local'] = local;
          }
          final chassis = _chassis.firstMatch(line)?.group(1);
          final port = _port.firstMatch(line)?.group(1);
          final name = _sysName.firstMatch(line)?.group(1);
          if (chassis != null) {
            if (block.containsKey('chassis')) flush();
            block['chassis'] = chassis;
          }
          if (port != null) block['port'] = port;
          if (name != null &&
              !const {
                'not advertised',
                'not available',
                '-',
              }.contains(name.toLowerCase())) {
            block['name'] = name;
          }
        } else {
          final name = _name.firstMatch(line)?.group(1);
          if (name != null) {
            flush();
            block['name'] = name;
          }
          final ports = _cdpPorts.firstMatch(line);
          if (ports != null && block.containsKey('name')) {
            block['local'] = ports.group(1)!.trim();
            block['port'] = ports.group(2)!.trim();
          }
        }
      }
      flush();
    } else {
      for (final line in lines.skipWhile((s) => !_brief.hasMatch(s)).skip(1)) {
        if (endPrompt.hasMatch(line)) break;
        final cols = line.split(RegExp(r'[ \t]{2,}'));
        final expected = isLldp ? 5 : 6;
        if (cols.length != expected || int.tryParse(cols[2]) == null) continue;
        save(cols[1], cols[0], cols.last);
      }
    }
    if (rows.isEmpty) {
      add(
        'The capture contains no readable neighbor rows. Check whether discovery is enabled on both sides and whether the capture is complete; this does not establish a cable fault.',
        'لا توجد صفوف جيران قابلة للقراءة. تحقق من تفعيل الاكتشاف على الطرفين ومن اكتمال اللقطة؛ هذا لا يثبت وجود عطل في الكابل.',
      );
      next.add('show $protocol neighbors detail');
    } else {
      for (final (local, id, port) in rows.take(30)) {
        add(
          '$local sees $id on $port in this capture.',
          'تُظهر اللقطة أن $local يرى الجار $id على المنفذ $port.',
        );
      }
      if (rows.length > 30) {
        add(
          'Only the first 30 parsed entries are shown.',
          'تم عرض أول 30 إدخالاً مقروءاً فقط.',
        );
      }
      add(
        'This is an advertisement, not proof of IP reachability or that user traffic crossed the link.',
        'هذه إعلانات اكتشاف لا تثبت إمكانية الوصول عبر IP أو مرور حركة المستخدمين.',
      );
      final first = rows.first.$1.replaceAll(RegExp(r'\s+'), '');
      next.add('show interfaces $first');
      if (!detail) next.add('show $protocol neighbors detail');
    }
    return report();
  }
}
