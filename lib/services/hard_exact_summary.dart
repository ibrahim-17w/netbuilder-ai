import 'network_tools.dart';

/// Minimal exact union of explicitly stated, aligned IPv4 prefixes.
class HardExactSummary {
  static String? answer(String raw, {required bool arabic}) {
    final t = raw.toLowerCase().replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (m) => ('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!) % 10).toString(),
    );
    if (!(arabic
        ? t.contains('بمسار cidr واحد') &&
              RegExp(r'بدون أي (?:عناوين|عنواين|عنون) إضافية').hasMatch(t) &&
              t.contains('أقل عدد مسارات')
        : t.contains('is one cidr route possible') &&
              RegExp(r'no (?:addresses|addreses) beyond').hasMatch(t) &&
              t.contains('fewest prefixes'))) {
      return null;
    }
    final tokens = RegExp(
      r'(?<![\d./])(\d{1,3}(?:\.\d{1,3}){3})/(\d{1,2})(?![\d/]|\.\d)',
    ).allMatches(t).toList();
    if (tokens.length < 2 ||
        tokens.length > 64 ||
        '/'.allMatches(t).length != tokens.length) {
      return null;
    }
    final powers = <int>[1];
    for (var i = 0; i < 32; i++) {
      powers.add(2 * powers.last);
    }
    final ranges = <(int, int)>[];
    for (final m in tokens) {
      final signed = NetworkTools.ipToInt(m[1]!);
      final prefix = int.parse(m[2]!);
      if (signed == null || prefix > 32) return null;
      final lo = signed < 0 ? signed + powers[32] : signed;
      final size = powers[32 - prefix];
      if (lo % size != 0) return null;
      ranges.add((lo, lo + size - 1));
    }
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    final union = <(int, int)>[];
    for (final (lo, hi) in ranges) {
      if (union.isEmpty || lo > union.last.$2 + 1) {
        union.add((lo, hi));
      } else if (hi > union.last.$2) {
        union[union.length - 1] = (union.last.$1, hi);
      }
    }
    final routes = <String>[];
    for (final (lo, hi) in union) {
      var cursor = lo;
      while (cursor <= hi) {
        var n = 0;
        while (n < 32 &&
            cursor % powers[n + 1] == 0 &&
            powers[n + 1] <= hi - cursor + 1) {
          n++;
        }
        routes.add('${NetworkTools.intToIp(cursor)}/${32 - n}');
        cursor += powers[n];
      }
    }
    final routeList = routes.join(', ');
    final count = routes.length;
    if (arabic) {
      return count == 1
          ? 'مسار واحد مطابق: $routeList. ما بيضيف أي عنوان، وما تغير أي إعداد.'
          : 'مسار CIDR واحد مطابق غير ممكن. أقل عدد هو $count: $routeList. ما بتغطي هالمسارات أي عنوان زائد، وما تغير أي إعداد.';
    }
    return count == 1
        ? 'One exact CIDR route: $routeList. No extra addresses and no settings changed.'
        : 'One exact CIDR route is not possible. The minimum exact set is $count prefixes: $routeList. These include no extra addresses. No settings changed.';
  }
}
