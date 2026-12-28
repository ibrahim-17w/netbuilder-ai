// Patterns here are composed from raw-string pieces with `+`: raw strings
// cannot interpolate, and most of these contain `$`.
// ignore_for_file: prefer_interpolation_to_compose_strings
/// Read-only IPv4 lookup and inclusive DHCP interval arithmetic.
class Ipv4TableMath {
  static const _addr = r'\d{1,3}(?:\.\d{1,3}){3}';
  static const _end = r'(?:\d{1,3}(?:\.\d{1,3}){3}|\.\d{1,3})';
  static String? answer(String raw, {required bool arabic}) {
    final t = raw.replaceAllMapped(RegExp(r'[\u0660-\u0669\u06F0-\u06F9]'), (
      m,
    ) {
      final c = m[0]!.codeUnitAt(0);
      return (c - (c < 0x06f0 ? 0x0660 : 0x06f0)).toString();
    });
    if (RegExp(
      r'\b(?:please|then|also) (?:edit|apply|configure|delete|build|export)\b|(?:ثم|وبعدين) (?:عدّل|طبق|ابني)',
      caseSensitive: false,
    ).hasMatch(t)) {
      return null;
    }
    return _lookup(t, arabic) ?? _pool(t, arabic);
  }

  static int? _ip(String s) {
    final p = s.split('.').map(int.tryParse).toList();
    if (p.length != 4 || p.any((x) => x == null || x < 0 || x > 255)) {
      return null;
    }
    return p.fold<int>(0, (a, b) => a * 256 + b!);
  }

  static String? _lookup(String t, bool ar) {
    if (!RegExp(
      r'\b(?:forwarding|which route|longest prefix)\b|بياخد الترافيك|أطول بادئة',
      caseSensitive: false,
    ).hasMatch(t)) {
      return null;
    }
    final destination = RegExp(
      r'(?:\btargeting|\bdestination(?: is)?|\bto|الوجهة)\s+(' +
          _addr +
          r')(?![\d./])',
      caseSensitive: false,
    ).allMatches(t).toList();
    final all = RegExp(
      '(' + _addr + r')/(\d{1,2})(?!\d)',
    ).allMatches(t).toList();
    final labeled = RegExp(
      '(' + _addr + r')/(\d{1,2})\s+(?:via|عبر)\s+([A-Za-z0-9_-]+)',
      caseSensitive: false,
    ).allMatches(t).toList();
    if (destination.length != 1 ||
        all.length < 2 ||
        all.length != labeled.length) {
      return null;
    }
    final dst = _ip(destination.single[1]!);
    if (dst == null) return null;
    final matching = <(String, String, int)>[];
    for (final m in labeled) {
      final base = _ip(m[1]!);
      final bits = int.parse(m[2]!);
      if (base == null || bits > 32) return null;
      final block = 1 << (32 - bits);
      if (base ~/ block * block != base) return null;
      if (dst ~/ block == base ~/ block) matching.add((m[1]!, m[3]!, bits));
    }
    if (matching.isEmpty) {
      return ar
          ? 'ما في مسار مطابق للوجهة ضمن المسارات المذكورة.'
          : 'None of the listed installed routes matches the destination.';
    }
    matching.sort((x, y) => y.$3.compareTo(x.$3));
    final (net, via, bits) = matching.first;
    if (matching.length > 1 && matching[1].$3 == bits) {
      return ar
          ? 'في أكثر من مسار مطابق بنفس طول البادئة /$bits؛ ما فينا نحدد منفذ التوجيه من طول البادئة لحاله.'
          : 'More than one listed route matches at /$bits. Prefix length alone cannot identify the forwarding path; confirm the installed next hop or multipath behavior.';
    }
    return ar
        ? 'المسار $net/$bits عبر $via هو الفائز لأنه أطول بادئة مطابقة للوجهة. المسافة الإدارية والمقياس ما بيتغلبوا على مسار مثبت أدق.'
        : 'Route $net/$bits via $via wins: it is the longest matching prefix. Administrative distance and metric do not override a more-specific installed route.';
  }

  static String? _pool(String t, bool ar) {
    if (!RegExp(r'\bdhcp\b', caseSensitive: false).hasMatch(t) ||
        !RegExp(
          r'\b(?:count|excat|exact|how many|remain|left)\b|قديش|كم عنوان',
          caseSensitive: false,
        ).hasMatch(t)) {
      return null;
    }
    final scope = RegExp(
      '(' + _addr + r')\s*(?:to|through|[–—-]|لحد|إلى|الى)\s*(' + _addr + r')',
      caseSensitive: false,
    ).firstMatch(t);
    if (scope == null || t.substring(0, scope.start).contains('/')) return null;
    final low = _ip(scope[1]!);
    final high = _ip(scope[2]!);
    if (low == null || high == null || high < low) return null;
    final tail = t.substring(scope.end);
    if (!RegExp(
      r'\b(?:block|exclude|reserve)\b|أستثني|استثني|استثناء|حجز',
      caseSensitive: false,
    ).hasMatch(tail)) {
      return null;
    }
    final found = RegExp(
      '(' + _end + r')\s*(?:to|through|[–—-]|لحد|إلى|الى)\s*(' + _end + r')',
      caseSensitive: false,
    ).allMatches(tail).toList();
    if (found.length < 2 ||
        RegExp(_end).allMatches(tail).length != found.length * 2) {
      return null;
    }
    final ranges = <(int, int)>[];
    for (final p in found) {
      int? endpoint(String s) => s.startsWith('.')
          ? (low ~/ 256 == high ~/ 256
                ? _ip(scope[1]!.substring(0, scope[1]!.lastIndexOf('.')) + s)
                : null)
          : _ip(s);
      final from = endpoint(p[1]!);
      final to = endpoint(p[2]!);
      if (from == null || to == null || to < from) return null;
      if (to >= low && from <= high) {
        ranges.add((from < low ? low : from, to > high ? high : to));
      }
    }
    ranges.sort((x, y) => x.$1.compareTo(y.$1));
    var blocked = 0, last = low - 1;
    for (final (from, to) in ranges) {
      if (to <= last) continue;
      blocked += to - (from > last + 1 ? from : last + 1) + 1;
      last = to;
    }
    final total = high - low + 1, left = total - blocked;
    return ar
        ? 'بيضل $left عنوان للتوزيع: $total ضمن المجال شامل الطرفين ناقص $blocked عنوان مستثنى مختلف. حسبت اتحاد الاستثناءات حتى ما ينخصم التداخل مرتين.'
        : '$left dynamic addresses remain: $total addresses in the inclusive pool minus $blocked distinct excluded addresses. The union of exclusions counts overlap only once.';
  }
}
