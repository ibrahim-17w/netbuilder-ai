import 'network_math.dart';

/// Checks one stated ordinary IPv4 subnet capacity claim against local math.
abstract final class SubnetClaimCheck {
  static final _claim = RegExp(
    r'^(?:i think\s+)?(?:since\s+)?(\d{1,3}(?:\.\d{1,3}){3}/(\d{1,2}))'
    r'\s+(?:has|gives|supports)\s+(\d+(?:,\d{3})*)\s+usable\s+(?:hosts|host addresses)'
    r'\s*,?\s*(?:right|correct|true|is that right|does that check out)\s*[?\u061f]$',
    caseSensitive: false,
  );

  static String? reply(String raw, {required bool arabic}) {
    final text = raw.trim();
    if (text.length > 180) return null;
    final claim = _claim.firstMatch(text);
    if (claim == null) return null;
    final prefix = int.parse(claim[2]!);
    final claimed = int.tryParse(claim[3]!.replaceAll(',', ''));
    final facts = NetworkMath.facts(claim[1]!);
    if (prefix < 1 || prefix > 30 || claimed == null || facts['ok'] != true) {
      return null;
    }
    final usable = facts['usableHosts'];
    if (usable is! int) return null;
    final total = usable + 2;
    final correct = claimed == usable;
    if (arabic) {
      return correct
          ? 'نعم، ${claim[1]} يتيح $usable عنوان مضيف: $total عنواناً ناقص عنوانَي الشبكة والبث.'
          : 'ليس $claimed. يتيح ${claim[1]} $usable عنوان مضيف: $total عنواناً ناقص عنوانَي الشبكة والبث.';
    }
    return correct
        ? 'Yes. ${claim[1]} gives $usable usable host addresses: $total total minus the network and broadcast addresses.'
        : 'Not $claimed. ${claim[1]} gives $usable usable host addresses: $total total minus the network and broadcast addresses.';
  }
}
