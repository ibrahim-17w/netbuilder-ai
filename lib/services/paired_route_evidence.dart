import 'ipv6_tools.dart';

/// Compares two local routing decisions. This reader never runs commands.
abstract final class PairedRouteEvidence {
  static final _command = RegExp(
    r'^(?:[\w.-]+@)?([A-Za-z0-9][\w.-]*)(?::[^\s$#]*)?[$#]\s+'
    r'ip\s+(?:-(4|6)\s+)?route\s+get\s+(\S+)\s+from\s+(\S+)$',
  );
  // A plain-language question may name the command. Only a bare invocation
  // or a line with a shell prompt represents another pasted lookup.
  static final _anyLookup = RegExp(
    r'^(?:(?:[^\s]*[$#]\s*)|(?:(?:sudo\s+)?ip\s+))'
    r'.*\broute\s+get\b',
  );
  static final _row = RegExp(
    r'^(\S+)(?:\s+from\s+(\S+))?(?:\s+via\s+(\S+))?\s+dev\s+([a-zA-Z0-9_.:@-]+)'
    r'((?:\s+(?:(?:src|uid|table|proto|metric|pref|mtu|advmss|expires|hoplimit)'
    r'\s+[\w.:%-]+|linkdown|onlink))*)$',
  );

  /// A rejected multi-lookup paste must not fall back to a single-device
  /// diagnostic that can merge different hosts' lines.
  static bool containsMultipleLookups(String raw) =>
      raw.length <= 65536 &&
      raw
              .split('\n')
              .where((line) => _anyLookup.hasMatch(line.trim()))
              .take(2)
              .length ==
          2;

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 65536 || !raw.contains('\n') || !raw.contains('route')) {
      return null;
    }
    final blocks = <_Capture>[];
    for (final item in raw.split('\n')) {
      final line = item.trim();
      if (line.isEmpty || line.startsWith('\u0060\u0060\u0060')) continue;
      final m = _command.firstMatch(line);
      if (m != null) {
        if (blocks.length == 2) return null;
        final to = _address(m[3]!), from = _address(m[4]!);
        if (to == null ||
            from == null ||
            from == to ||
            from.contains(':') != to.contains(':') ||
            (m[2] != null && (m[2] == '6') != to.contains(':'))) {
          return null;
        }
        blocks.add(_Capture(m[1]!, from, to));
      } else if (_anyLookup.hasMatch(line)) {
        // Extra or differently selected lookup (mark, VRF etc.). Never merge it.
        return null;
      } else if (blocks.isNotEmpty) {
        blocks.last.lines.add(line);
      }
    }
    if (blocks.length != 2) return null;
    final a = blocks.first, b = blocks.last;
    if (a.host.toLowerCase() == b.host.toLowerCase() ||
        a.from != b.to ||
        a.to != b.from) {
      return arabic
          ? 'لا يمكن ربط هذين الاستعلامين كمسار ذهاب وعودة: يلزم جهازان مختلفان، وعلى الجهاز الثاني يجب عكس عنواني المصدر والوجهة تماماً.'
          : 'These are not a verified forward/return pair: use two distinct endpoint names and reverse the exact source and destination addresses in the second lookup.';
    }
    final lines = <String>[];
    final results = <_RouteState>[];
    for (final part in blocks) {
      final result = _read(part);
      results.add(result.$1);
      final text = switch (result.$1) {
        _RouteState.selected =>
          arabic
              ? 'اختار النظام الواجهة ${result.$2}${result.$3 == null ? '' : ' عبر ${result.$3}'} لهذا الاستعلام.'
              : 'selected interface ${result.$2}${result.$3 == null ? '' : ' via ${result.$3}'} for this lookup.',
        _RouteState.unreachable =>
          arabic
              ? 'أعاد النظام «Network is unreachable» لهذا الاستعلام تحديداً.'
              : 'the kernel reported network unreachable for this lookup.',
        _RouteState.linkDown =>
          arabic
              ? '\u0627\u0644\u0645\u0633\u0627\u0631 \u064a\u062d\u0645\u0644 \u0639\u0644\u0627\u0645\u0629 linkdown \u0639\u0644\u0649 \u0627\u0644\u0648\u0627\u062c\u0647\u0629 ${result.$2}.'
              : 'selected interface ${result.$2}, but the route is flagged linkdown. Check link and carrier on this interface before treating the selection as usable.',
        _RouteState.unverified =>
          arabic
              ? 'النتيجة ناقصة أو متعارضة أو غير مدعومة؛ لا يمكن تأكيد قرار التوجيه. أرسل ناتج الأمر كاملاً.'
              : 'missing, conflicting or unsupported output; no route decision confirmed. Paste the full command result.',
      };
      lines.add('${part.host} (${part.from} → ${part.to}): $text');
    }
    if (results[0] == _RouteState.selected &&
        results[1] == _RouteState.unreachable) {
      lines.add(
        arabic
            ? 'المسار المحلي في اتجاه الذهاب محدد، لكن استعلام العودة فشل على الجهاز الثاني. تحقق من قواعد التوجيه وجدول المسارات هناك قبل تغيير الجهاز الأول.'
            : 'The forward lookup selected an interface, but the return lookup failed on the second endpoint. Check its routing rules and table before changing the first host.',
      );
    } else if (results[0] == _RouteState.unreachable &&
        results[1] == _RouteState.selected) {
      lines.add(
        arabic
            ? 'استعلام الذهاب فشل على الجهاز الأول، بينما اختار الجهاز الثاني مسار العودة محلياً. افحص قواعد التوجيه وجدول المسارات على الجهاز الأول.'
            : 'The forward lookup failed on the first endpoint; the second selected a return interface. Check the first endpoint’s routing rules and table.',
      );
    }
    lines.add(
      arabic
          ? 'هذه قرارات توجيه محلية في سياق كل استعلام فقط؛ لا تثبت مرور الحزم أو نجاح الاتصال من طرف إلى آخر.'
          : 'These local decisions apply only to the pasted lookup contexts; they do not prove packet delivery or end-to-end reachability.',
    );
    return lines.join('\n');
  }

  static (_RouteState, String?, String?) _read(_Capture c) {
    // A normal lookup may end with an indented cache metadata line.
    // Do not cherry-pick a favorable row from a mixed capture.
    final lines = c.lines.where((s) => s != 'cache').toList();
    const unknown = (_RouteState.unverified, null, null);
    if (lines.length != 1) return unknown;
    if (lines.single == 'RTNETLINK answers: Network is unreachable') {
      return (_RouteState.unreachable, null, null);
    }
    final row = _row.firstMatch(lines.single);
    if (row == null ||
        _address(row[1]!) != c.to ||
        (row[2] != null && _address(row[2]!) != c.from)) {
      return unknown;
    }
    final via = row[3] == null ? null : _address(row[3]!, endpoint: false);
    if (row[3] != null &&
        (via == null || via.contains(':') != c.to.contains(':'))) {
      return unknown;
    }
    if (row[4] == 'lo') return unknown;
    final metadata = row[5]!.trim();
    var linkDown = false;
    String? preferred;
    if (metadata.isNotEmpty) {
      final tokens = metadata.split(RegExp(r'\s+'));
      for (var i = 0; i < tokens.length;) {
        final key = tokens[i++];
        if (key == 'linkdown') {
          linkDown = true;
        } else if (key != 'onlink') {
          if (i >= tokens.length) return unknown;
          final value = tokens[i++];
          if (key == 'src') {
            if (preferred != null) return unknown;
            preferred = _address(value, endpoint: false);
            if (preferred == null ||
                preferred.contains(':') != c.from.contains(':')) {
              return unknown;
            }
          }
        }
      }
    }
    // A preferred source does not override an explicit, echoed "from".
    if (row[2] == null && preferred != null && preferred != c.from) {
      return unknown;
    }
    if (linkDown) return (_RouteState.linkDown, row[4], via);
    return (_RouteState.selected, row[4], via);
  }

  static String? _address(String s, {bool endpoint = true}) {
    if (s.contains(':')) {
      if (!RegExp(r'^[0-9a-fA-F:.]+$').hasMatch(s)) return null;
      final addr = Ipv6Tools.compress(s);
      if (addr == null ||
          addr == '::' ||
          addr == '::1' ||
          addr.startsWith('ff') ||
          (endpoint && RegExp(r'^fe[89ab]').hasMatch(addr))) {
        return null;
      }
      return addr;
    }
    final parts = s.split('.');
    if (parts.length != 4 ||
        parts.any(
          (p) =>
              !RegExp(r'^(0|[1-9]\d{0,2})$').hasMatch(p) || int.parse(p) > 255,
        )) {
      return null;
    }
    final first = int.parse(parts.first);
    return first == 0 || first == 127 || first >= 224 ? null : s;
  }
}

enum _RouteState { selected, unreachable, linkDown, unverified }

class _Capture {
  _Capture(this.host, this.from, this.to);
  final String host;
  final String from;
  final String to;
  final lines = <String>[];
}
