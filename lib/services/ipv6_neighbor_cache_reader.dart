import 'ipv6_tools.dart';

typedef NeighborCacheReport = ({
  String command,
  String vendor,
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
});

/// Read-only IPv6 Neighbor Unreachability Detection evidence (RFC 4861).
abstract final class Ipv6NeighborCacheReader {
  static final _header = RegExp(
    r'^\s*IPv6 Address[ \t]+Age[ \t]+Link-layer Addr[ \t]+State[ \t]+Interface\b',
    caseSensitive: false,
  );
  static final _cisco = RegExp(
    r'^(\S+)\s+(?:\d+|-)\s+(?:[0-9a-f.:-]+|Incomplete|-)\s+'
    r'(REACH|REACHABLE|STALE|DELAY|PROBE|INCMP|INCOMPLETE|FAILED)\s+'
    r'([A-Za-z][A-Za-z0-9_./:-]*)$',
    caseSensitive: false,
  );
  static final _linux = RegExp(
    r'^(\S+)\s+dev\s+([A-Za-z0-9][A-Za-z0-9_.:-]*)\s+'
    r'(?:lladdr\s+[0-9a-f:]+\s+)?(?:(?:router|extern_learn|extern_valid|offload|managed)\s+)*'
    r'(REACHABLE|STALE|DELAY|PROBE|INCOMPLETE|FAILED|PERMANENT|NOARP)\s*$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(
    r'^(?:[^\r\n]*[#$][ \t]+)?ip[ \t]+-6[ \t]+(?:neigh|neighbor)(?:[ \t]+show)?'
    r'(?:[ \t]+dev[ \t]+[A-Za-z0-9_.:-]+)?$',
    caseSensitive: false,
  );

  static NeighborCacheReport? analyze(String text) {
    final lines = text.split('\n').map((line) => line.trim()).toList();
    final headers = lines.where(_header.hasMatch).length;
    final linux = lines
        .map(_linux.firstMatch)
        .whereType<RegExpMatch>()
        .where((m) => Ipv6Tools.parse(m.group(1)!) != null)
        .toList();
    final prompts = lines.where(_prompt.hasMatch).length;
    final cisco = headers > 0;
    if (!cisco && linux.isEmpty && (prompts == 0 || lines.length == 1)) {
      return null;
    }
    final both = cisco && (linux.isNotEmpty || prompts > 0);
    final command = both
        ? 'IPv6 neighbor cache'
        : cisco
        ? 'show ipv6 neighbors'
        : 'ip -6 neigh show';
    final vendor = both
        ? 'Mixed output'
        : cisco
        ? 'Cisco IOS'
        : 'Linux';
    final en = <String>[];
    final ar = <String>[];
    final next = <String>[];
    NeighborCacheReport report() => (
      command: command,
      vendor: vendor,
      findings: en,
      arabicFindings: ar,
      nextCommands: next,
    );
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    if (both || headers > 1 || prompts > 1) {
      add(
        'The paste combines neighbor tables. Paste one device and one capture at a time.',
        'تجمع المخرجات جداول جيران مختلفة. أرسل لقطة واحدة من جهاز واحد في كل مرة.',
      );
      return report();
    }

    final rows = <(String, String, String)>[];
    final states = <(String, String), String>{};
    final stop = RegExp(r'^\S+[#>](?:\s|$)');
    final matches = cisco
        ? lines
              .skipWhile((line) => !_header.hasMatch(line))
              .skip(1)
              .takeWhile((line) => !stop.hasMatch(line))
              .map(_cisco.firstMatch)
              .whereType<RegExpMatch>()
        : linux;
    for (final m in matches) {
      final address = m.group(1)!;
      final canonical = Ipv6Tools.expand(address);
      if (canonical == null) continue;
      final iface = m.group(cisco ? 3 : 2)!;
      final raw = m.group(cisco ? 2 : 3)!.toUpperCase();
      final state = switch (raw) {
        'REACH' => 'REACHABLE',
        'INCMP' => 'INCOMPLETE',
        _ => raw,
      };
      final key = (canonical, cisco ? iface.toLowerCase() : iface);
      final prior = states[key];
      if (prior == state) continue;
      if (prior != null) {
        add(
          '$address on $iface appears in different states. Paste a fresh capture rather than inferring its current state.',
          'يظهر $address على $iface بحالات مختلفة. أرسل لقطة جديدة بدلاً من استنتاج الحالة الحالية.',
        );
        next.add(command);
        return report();
      }
      states[key] = state;
      rows.add((address, iface, state));
    }

    if (rows.isEmpty) {
      add(
        'The paste contains no readable neighbor rows. A missing row does not prove a reachability failure.',
        'لا تظهر صفوف جيران قابلة للقراءة. غياب صف لا يثبت فشل الوصول.',
      );
      next.add(command);
      return report();
    }

    String? affected;
    for (final (address, iface, state) in rows.take(40)) {
      final (finding, arabic) = switch (state) {
        'REACHABLE' => (
          'reachability was confirmed recently, not proof of end-to-end traffic',
          'تم تأكيد الوصول إلى الجار مؤخراً، لكن هذا لا يثبت مرور الحركة بين الطرفين',
        ),
        'STALE' => (
          'the cached mapping may be rechecked when used; not a fault by itself',
          'قد يُعاد التحقق من الربط المخزّن عند استخدامه، وهذا لا يعني وجود عطل بحد ذاته',
        ),
        'DELAY' || 'PROBE' => (
          'reachability is being rechecked; one snapshot does not prove failure',
          'يُعاد التحقق من الوصول؛ لقطة واحدة لا تثبت وجود عطل',
        ),
        'INCOMPLETE' => (
          'address resolution has not completed in this capture',
          'لم يكتمل اكتشاف عنوان الجار في هذه اللقطة',
        ),
        'FAILED' => (
          'the last neighbor check or resolution attempt failed; this does not identify the cause',
          'فشلت آخر محاولة للتحقق من الجار أو اكتشاف عنوانه؛ هذا لا يحدد السبب',
        ),
        _ => (
          'this is not a recent reachability confirmation',
          'هذه الحالة لا تعني تأكيد الوصول مؤخراً',
        ),
      };
      if (state == 'INCOMPLETE' || state == 'FAILED') affected ??= iface;
      add(
        '$address on $iface: $state. $finding.',
        '$address على $iface: $state. $arabic.',
      );
    }
    if (rows.length > 40) {
      final total = rows.length;
      add(
        'Showing 40 of $total neighbor entries. Paste a narrower interface view for the rest.',
        'تم عرض 40 من $total إدخالاً. أرسل مخرجات واجهة محددة للبقية.',
      );
    }
    if (affected != null) {
      next.add(
        cisco
            ? 'show ipv6 interface $affected'
            : 'ip -6 addr show dev $affected',
      );
      next.add(
        cisco ? 'show interface $affected' : 'ip -6 neigh show dev $affected',
      );
    } else {
      next.add(command);
    }
    return report();
  }
}
