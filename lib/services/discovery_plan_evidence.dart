import '../models/network_intent.dart';
import 'discovery_neighbor_reader.dart';

/// Compare two pasted, device-attributed CDP/LLDP observations with an actual
/// link in the open plan. Never executes a command or writes to the plan.
abstract final class DiscoveryPlanEvidence {
  static final _header = RegExp(
    r'^(?:compare planned link|قارن الوصلة المخططة)\s*:\s*(.*)$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(
    r'^([\w.-]+)[#>]\s*show\s+(?:cdp|lldp)\s+neighbors(?:\s+detail)?\s*$',
    caseSensitive: false,
  );
  static final _other = RegExp(r'^([\w().-]+)[#>]\s*(.*)$');
  static final _selector = RegExp(
    r'^([\w.-]+)\s+([a-z]+[ \t]*\d+(?:/\d+)*)\s*(?:<->|↔)\s*([\w.-]+)\s+([a-z]+[ \t]*\d+(?:/\d+)*)$',
    caseSensitive: false,
  );
  static final _physical = RegExp(r'^([a-z]+)\s*(\d+(?:/\d+)*)$');

  static String? _port(String name) {
    final m = _physical.firstMatch(name.trim().toLowerCase());
    if (m == null) return null;
    final family = switch (m[1]) {
      'gi' || 'gig' || 'gigabitethernet' => 'gi',
      'fa' || 'fas' || 'fastethernet' => 'fa',
      'te' || 'ten' || 'tengigabitethernet' => 'te',
      'eth' || 'et' || 'ethernet' => 'eth',
      'se' || 'ser' || 'serial' => 'se',
      _ => null,
    };
    return family == null ? null : family + m[2]!;
  }

  static String? reply(
    String raw, {
    required bool arabic,
    required NetworkIntent? plan,
  }) {
    final first = raw.indexOf('\n');
    final head = _header.firstMatch(
      (first < 0 ? raw : raw.substring(0, first)).trim(),
    );
    if (head == null) return null;
    String t(String en, String ar) => arabic ? ar : en;
    if (plan == null) {
      return t(
        'Open the plan to compare its actual link endpoints.',
        'افتح المخطط لمقارنة طرفي الوصلة المسجلين فيه.',
      );
    }
    final help = t(
      'Paste one complete CDP or LLDP neighbor capture from each endpoint, with its device prompt (for example R1#show cdp neighbors detail). Do not mix other commands.',
      'ألصق نتيجة CDP أو LLDP كاملة من كل طرف مع اسم الجهاز عند موجه الأوامر، مثل R1#show cdp neighbors detail. لا تخلط معها أوامر أخرى.',
    );
    if (raw.length > 96000) return help;
    final filter = head[1]!.trim();
    final select = _selector.firstMatch(filter);
    final selectHint = t(
      'Specify the planned ports, e.g. Compare planned link: R1 Gi0/0 <-> S1 Gi0/1.',
      'حدد منفذي الوصلة، مثلا: قارن الوصلة المخططة: R1 Gi0/0 <-> S1 Gi0/1.',
    );
    if (filter.isNotEmpty && select == null) return selectHint;
    final captures = <(String, List<String>)>[];
    var closed = false;
    for (final line in raw.split('\n').skip(1).map((s) => s.trim())) {
      if (line.isEmpty) continue;
      final m = _prompt.firstMatch(line);
      if (m != null) {
        if (captures.length == 2) return help;
        captures.add((m[1]!, [line]));
        closed = false;
        continue;
      }
      if (captures.isEmpty || closed) return help;
      final boundary = _other.firstMatch(line);
      if (boundary != null) {
        if (boundary[2]!.isNotEmpty ||
            boundary[1]!.toLowerCase() != captures.last.$1.toLowerCase()) {
          return help;
        }
        closed = true;
      } else {
        captures.last.$2.add(line);
      }
    }
    if (captures.length != 2) return help;
    final a = captures.first.$1.toLowerCase(),
        b = captures.last.$1.toLowerCase();
    if (a == b) return help;
    bool unique(String name) =>
        plan.nodes.where((n) => n.name.toLowerCase() == name).length == 1;
    if (!unique(a) || !unique(b)) {
      return t(
        'The capture names must each identify exactly one device in the open plan. No link was compared.',
        'يجب أن يحدد اسم كل جهاز في اللقطتين جهازاً واحداً في المخطط. لم تتم مقارنة أي وصلة.',
      );
    }
    final links = <(String, String)>[];
    for (final link in plan.links) {
      if (link.a.toLowerCase() == a && link.b.toLowerCase() == b) {
        links.add((link.aIf, link.bIf));
      }
      if (link.a.toLowerCase() == b && link.b.toLowerCase() == a) {
        links.add((link.bIf, link.aIf));
      }
    }
    if (links.isEmpty) {
      return t(
        'There is no direct link between these devices in the open plan. Discovery alone does not add one.',
        'لا توجد وصلة مباشرة بين الجهازين في المخطط. إعلان الجوار وحده لا يضيف وصلة.',
      );
    }
    if (select != null) {
      final x = select[1]!.toLowerCase(), y = select[3]!.toLowerCase();
      if (!(x == a && y == b || x == b && y == a)) return selectHint;
      final p = _port(select[x == a ? 2 : 4]!),
          q = _port(select[x == a ? 4 : 2]!);
      if (p == null || q == null) return selectHint;
      links.removeWhere((l) => _port(l.$1) != p || _port(l.$2) != q);
      if (links.isEmpty) {
        return t(
          'Those port endpoints do not identify a link in the open plan.',
          'لا تطابق هذه المنافذ أي وصلة في المخطط المفتوح.',
        );
      }
    }
    if (links.length != 1) {
      return t('The planned link is ambiguous. ', 'الوصلة غير محددة. ') +
          selectHint;
    }
    final (ap, bp) = links.single;
    if (_port(ap) == null || _port(bp) == null) {
      return t(
        'The plan does not specify two comparable physical ports. Do not infer them from discovery.',
        'لا يحدد المخطط منفذين فعليين قابلين للمقارنة. لا تستنتجهما من إعلان الجوار.',
      );
    }
    final out = <String>[
      '${t('Planned link: ', 'الوصلة المخططة: ')}${captures.first.$1} $ap ↔ ${captures.last.$1} $bp',
    ];
    int matches = 0;
    for (var i = 0; i < 2; i++) {
      final (name, lines) = captures[i];
      final peer = captures[1 - i].$1,
          local = i == 0 ? ap : bp,
          remote = i == 0 ? bp : ap;
      final report = DiscoveryNeighborReader.analyze(lines.join('\n'));
      final rows =
          report?.advertisements
              .where((r) => _port(r.$1) == _port(local))
              .toList() ??
          [];
      final prefix = '$name $local: ';
      if (rows.isEmpty) {
        out.add(
          prefix +
              t(
                'no readable advertisement on the planned port in this paste.',
                'لا يوجد إعلان مقروء للمنفذ المخطط في هذه اللقطة.',
              ),
        );
        continue;
      }
      if (rows.length > 1) {
        out.add(
          prefix +
              t(
                'multiple advertisements on this port; the peer is ambiguous.',
                'توجد إعلانات متعددة على هذا المنفذ ولا يمكن تحديد الطرف المقابل.',
              ),
        );
        continue;
      }
      final (_, id, port) = rows.single;
      if (id.toLowerCase() == peer.toLowerCase() &&
          _port(port) == _port(remote)) {
        matches++;
        out.add(
          prefix +
              t(
                'advertises $id $port, as planned.',
                'يظهر $id $port كما في المخطط.',
              ),
        );
      } else {
        out.add(
          prefix +
              t(
                'observed $id $port; expected $peer $remote. Check device IDs, port naming and capture freshness before changing wiring.',
                'شوهد $id $port والمتوقع $peer $remote. تحقق من هوية الجهاز وتسمية المنافذ وحداثة اللقطة قبل تغيير التوصيل.',
              ),
        );
      }
    }
    out.add(switch (matches) {
      2 => t(
        'Both sides match the planned endpoints. This does not verify traffic forwarding.',
        'تطابق الطرفان مع المخطط. هذا لا يثبت مرور حركة البيانات.',
      ),
      1 => t(
        'One side matches; the planned link is not confirmed from both ends.',
        'تطابق طرف واحد فقط؛ لم تؤكد الوصلة من الطرفين.',
      ),
      _ => t(
        'The captures do not confirm the planned link.',
        'لم تؤكد اللقطتان الوصلة المخططة.',
      ),
    });
    if (matches < 2) {
      out.add(
        t(
          'Missing or different advertisements do not prove a cable fault. Inspect discovery settings and port status at both ends.',
          'غياب إعلان الجوار أو اختلافه لا يثبت تلف الكابل. تحقق من إعدادات الاكتشاف وحالة المنفذ في الطرفين.',
        ),
      );
    }
    return out.join('\n');
  }
}
