import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Only fingerprints are carried in an editable plan, never raw IOS secrets.
/// A missing match is advisory: an intentional edit can replace the old line.
class PktConfigPreservation {
  static List<String> fingerprint(Iterable<String> lines) {
    final result = <String>[], parents = <(int, String)>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line == '!' || line == 'end') {
        parents.clear();
        continue;
      }
      final indent = raw.length - raw.trimLeft().length;
      while (parents.isNotEmpty && parents.last.$1 >= indent) {
        parents.removeLast();
      }
      final path = [...parents.map((p) => p.$2), line];
      result.add(sha256.convert(utf8.encode(jsonEncode(path))).toString());
      parents.add((indent, line));
    }
    return result;
  }

  static Map<String, List<String>> fromJson(dynamic value) => {
    if (value is Map)
      for (final entry in value.entries)
        if (entry.key is String && entry.value is List)
          entry.key as String: (entry.value as List)
              .whereType<String>()
              .toList(),
  };

  static List<String> compare(
    Map<String, List<String>> original,
    Map<String, List<String>> reopened,
  ) {
    final out = <String>[];
    for (final e in original.entries) {
      if (e.value.isEmpty) continue;
      final actual = reopened[e.key];
      if (actual == null || actual.isEmpty) {
        out.add(
          'Import preservation unverified on ${e.key}: original had ${e.value.length} IOS lines, but no configuration was read back. Keep the original file.',
        );
        continue;
      }
      final counts = <String, int>{};
      for (final h in actual) {
        counts[h] = (counts[h] ?? 0) + 1;
      }
      var matched = 0;
      for (final h in e.value) {
        if ((counts[h] ?? 0) > 0) {
          matched++;
          counts[h] = counts[h]! - 1;
        }
      }
      final missing = e.value.length - matched;
      out.add(
        missing == 0
            ? '${e.key}: all $matched imported IOS line occurrences matched (including commands outside the editable model; not a behavior check).'
            : 'Possible config loss on ${e.key}: $matched imported IOS lines matched; $missing missing, changed, or moved to another context. Keep the original; do not treat this export as an equivalent replacement.',
      );
    }
    int priority(String s) => s.startsWith('Possible')
        ? 0
        : s.startsWith('Import preservation unverified')
        ? 1
        : 2;
    out.sort((a, b) => priority(a).compareTo(priority(b)));
    return out;
  }
}
