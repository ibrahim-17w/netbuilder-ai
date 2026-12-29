import 'network_tools.dart';

/// Reads paired IOS show standby transcripts. It does not run commands.
abstract final class HsrpRawEvidence {
  static final _command = RegExp(
    r'^([\w.-]{1,48})[>#]\s*show standby(?:\s+\S+)?$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(r'^[\w.-]+[>#]\s*(.*)$');
  static final _group = RegExp(
    r'^([\w./:-]+)\s+-\s+Group\s+(\d{1,4})\b',
    caseSensitive: false,
  );
  static final _state = RegExp(
    r'\bState is (Active|Standby)\b',
    caseSensitive: false,
  );
  static final _vip = RegExp(
    r'\bVirtual IP address is (\d{1,3}(?:\.\d{1,3}){3})(?=\s|$)',
    caseSensitive: false,
  );
  static final _priority = RegExp(
    r'\bPriority (\d{1,3}) \((?:configured|default) (\d{1,3})\)',
    caseSensitive: false,
  );
  static final _barePriority = RegExp(
    r'^Priority (\d{1,3})$',
    caseSensitive: false,
    multiLine: true,
  );
  static final _preempt = RegExp(
    r'\bPreemption (enabled|disabled)\b',
    caseSensitive: false,
  );
  static final _track = RegExp(
    r'\bTrack (?:object|interface) ([\w./:-]+) state (Up|Down) decrement (\d{1,3})\b',
    caseSensitive: false,
  );
  static final _trackStart = RegExp(
    r'\bTrack (?:object|interface)\b',
    caseSensitive: false,
  );
  static final _peer = RegExp(
    r'\b(Active|Standby) router is (local|\d{1,3}(?:\.\d{1,3}){3})(?:,\s*priority\s+(\d{1,3}))?\b',
    caseSensitive: false,
  );
  static final _version = RegExp(
    r'\b(?:HSRP\s+Version\s+|\(v)([12])\b',
    caseSensitive: false,
  );

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 24000 || !raw.toLowerCase().contains('show standby')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !s.startsWith('\u0060\u0060\u0060'));
    final captures = <({String host, List<String> rows})>[];
    var inCapture = false;
    var unrelated = false;
    for (final line in lines) {
      final cmd = _command.firstMatch(line);
      if (cmd != null &&
          !RegExp(r'\bbrief$', caseSensitive: false).hasMatch(line)) {
        captures.add((host: cmd[1]!, rows: []));
        inCapture = true;
      } else if (_prompt.hasMatch(line)) {
        inCapture = false;
        if (_prompt.firstMatch(line)![1]!.isNotEmpty) unrelated = true;
      } else if (inCapture) {
        captures.last.rows.add(line);
      }
    }
    if (captures.isEmpty ||
        !captures.any((cap) => cap.rows.any(_group.hasMatch))) {
      return null;
    }
    final hint = say(
      'Paste full show standby output from two named routers on the same segment and from the same time. '
          'Keep the command prompts, group, virtual IP, state, priority and preemption lines. '
          'If multiple groups match, paste just the affected group on each router. Keep other commands in a separate paste.',
      'أرسل ناتج show standby الكامل من موجّهين معروفين على الشبكة نفسها وفي الوقت نفسه. '
          'احتفظ باسمَي الموجّهين والمجموعة والعنوان الافتراضي والحالة والأولوية والاستباق، '
          'وافصل المخرجات الأخرى وأرسل المجموعة المتأثرة وحدها عند تعدد المجموعات.',
    );
    if (unrelated ||
        captures.length != 2 ||
        captures.first.host.toLowerCase() == captures.last.host.toLowerCase()) {
      return hint;
    }
    final left = _groups(captures.first.host, captures.first.rows);
    final right = _groups(captures.last.host, captures.last.rows);
    final paired = [
      for (final a in left)
        for (final b in right)
          if (a.group == b.group && a.vip == b.vip) (a, b),
    ];
    if (paired.length != 1) return hint;
    final (a, b) = paired.single;
    if (a.active == b.active ||
        (a.version != null && b.version != null && a.version != b.version) ||
        (a.peerPriority != null && a.peerPriority != b.effective) ||
        (b.peerPriority != null && b.peerPriority != a.effective)) {
      return say(
        'The two HSRP reports disagree about roles, version or peer priority. '
            'Capture them again at the same time on the same segment before changing the election.',
        'يتعارض التقريران حول الأدوار أو الإصدار أو أولوية النظير. '
            'أعد الالتقاط في الوقت نفسه ومن الشبكة نفسها قبل تغيير إعدادات الانتخاب.',
      );
    }
    final active = a.active ? a : b;
    final standby = a.active ? b : a;
    final out = [
      say(
        'HSRP group ${active.group}, VIP ${active.vip}: '
            '${active.host} ${active.iface} is Active at ${active.effective}; '
            '${standby.host} ${standby.iface} is Standby at ${standby.effective}.',
        'مجموعة HSRP ${active.group} والعنوان ${active.vip}: '
            '${active.host} ${active.iface} هو النشط بأولوية ${active.effective}؛ '
            '${standby.host} ${standby.iface} احتياطي بأولوية ${standby.effective}.',
      ),
    ];
    var contradicted = false;
    for (final row in [active, standby]) {
      if (row.base == null || row.trackTotal == null || row.trackIds.isEmpty) {
        continue;
      }
      final expected = row.base! - row.trackTotal!;
      if (row.effective != expected) {
        contradicted = true;
        out.add(
          say(
            '${row.host}: the shown track decrements do not reconcile with its effective priority. '
                'Check the complete show standby and show track evidence before attributing the reduction.',
            '${row.host}: لا تطابق خصومات التتبّع الظاهرة الأولوية الفعلية. '
                'راجع ناتجي show standby وshow track كاملين قبل تحديد سبب الانخفاض.',
          ),
        );
      } else {
        out.add(
          '${row.host}: ${row.base} - ${row.trackTotal} = $expected'
          ' (${row.trackIds.join(', ')}).',
        );
      }
    }
    if (!contradicted) {
      if (active.effective > standby.effective) {
        out.add(
          say(
            '${active.host} still has the higher effective priority. The standby does not outrank it.',
            'لا يزال ${active.host} صاحب الأولوية الفعلية الأعلى، فلا يتفوّق عليه الاحتياطي.',
          ),
        );
      } else if (active.effective == standby.effective) {
        out.add(
          say(
            'Their effective priorities tie; that is not evidence the standby should take over.',
            'الأولويتان الفعليتان متعادلتان؛ لا يثبت ذلك وجوب انتقال الدور إلى الاحتياطي.',
          ),
        );
      } else if (standby.preempt == 'disabled') {
        out.add(
          say(
            '${standby.host} has the higher effective priority, but preemption is disabled on it.',
            'لدى ${standby.host} أولوية فعلية أعلى، لكن الاستباق معطّل عليه.',
          ),
        );
      } else {
        out.add(
          say(
            standby.preempt == null
                ? 'The standby has higher priority, but its preemption status was not shown.'
                : 'The standby has higher priority and preemption enabled; check the delay and recent peer state.',
            standby.preempt == null
                ? 'للاحتياطي أولوية أعلى، لكن حالة الاستباق لم تظهر.'
                : 'للاحتياطي أولوية أعلى والاستباق مفعّل؛ افحص مهلة الاستباق وحالة النظير الحديثة.',
          ),
        );
      }
    }
    out.add(
      say(
        'These are reported HSRP control-plane states, not proof of client traffic delivery. '
            'Confirm both captures are simultaneous and test the affected path through the virtual gateway.',
        'هذه حالات HSRP المبلّغ عنها ولا تثبت تمرير حركة العميل. '
            'تأكّد من تزامن المخرجين واختبر مسار العميل عبر البوابة الافتراضية.',
      ),
    );
    return out.join('\n');
  }

  static List<_Group> _groups(String host, List<String> rows) {
    final result = <_Group>[];
    for (int i = 0; i < rows.length; i++) {
      final header = _group.firstMatch(rows[i]);
      if (header == null) continue;
      var end = i + 1;
      while (end < rows.length && !_group.hasMatch(rows[end])) {
        end++;
      }
      final body = rows.sublist(i, end).join('\n');
      i = end - 1;
      String? unique(RegExp pattern, int group) {
        final values = pattern
            .allMatches(body)
            .map((m) => m[group]!.toLowerCase())
            .toSet();
        return values.length == 1 ? values.single : null;
      }

      final vip = unique(_vip, 1);
      final role = unique(_state, 1);
      final detailed = _priority.allMatches(body).toList();
      final effective = int.tryParse(
        (detailed.isEmpty ? unique(_barePriority, 1) : unique(_priority, 1)) ??
            '',
      );
      final base = int.tryParse(unique(_priority, 2) ?? '');
      final group = int.parse(header[2]!);
      if (role == null ||
          vip == null ||
          NetworkTools.ipToInt(vip) == null ||
          group > 4095 ||
          effective == null ||
          effective > 255 ||
          detailed.length > 1 ||
          (base != null && base > 255)) {
        continue;
      }
      final peers = _peer.allMatches(body).toList();
      var invalid = false;
      int? peerPriority;
      final peerRoles = <String>{};
      for (final peer in peers) {
        final peerRole = peer[1]!.toLowerCase();
        final local = peer[2]!.toLowerCase() == 'local';
        if (!peerRoles.add(peerRole) || local != (peerRole == role)) {
          invalid = true;
        }
        if (!local && peer[3] != null) peerPriority = int.parse(peer[3]!);
      }
      if (invalid || peerRoles.length != 2) continue;
      final tracks = _track.allMatches(body).toList();
      final names = tracks.map((m) => m[1]!).toSet();
      final complete =
          tracks.length == names.length &&
          tracks.length == _trackStart.allMatches(body).length &&
          tracks.every((m) => int.parse(m[3]!) <= 255);
      final down = tracks.where((m) => m[2]!.toLowerCase() == 'down').toList();
      result.add((
        host: host,
        iface: header[1]!,
        group: group,
        vip: vip,
        active: role == 'active',
        effective: effective,
        base: base,
        preempt: unique(_preempt, 1),
        trackTotal: complete
            ? down.fold<int>(0, (n, m) => n + int.parse(m[3]!))
            : null,
        trackIds: complete ? down.map((m) => m[1]!).toList() : const [],
        peerPriority: peerPriority,
        version: unique(_version, 1),
      ));
    }
    return result;
  }
}

typedef _Group = ({
  String host,
  String iface,
  int group,
  String vip,
  bool active,
  int effective,
  int? base,
  String? preempt,
  int? trackTotal,
  List<String> trackIds,
  int? peerPriority,
  String? version,
});
