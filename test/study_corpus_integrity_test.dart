// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_study.dart';

void main() {
  test('all Study entries have distinct IDs, real labels and bilingual text', () {
    final entries = NetworkStudy.entries;
    final ar = RegExp(r'[\u0621-\u064a]');
    final en = RegExp(r'[A-Za-z]');
    final placeholder = RegExp(
      r'^\s*(?:todo|tbd|placeholder|coming soon|sample answer|n/a|unknown)\s*[.!?]?\s*$',
      caseSensitive: false,
    );
    final corruption = RegExp(r'[\uFFFD]|\?{4,}');
    final issues = <String>[];
    final titlesEn = <String, List<String>>{};
    final titlesAr = <String, List<String>>{};
    final answersEn = <String, List<String>>{};
    final answersAr = <String, List<String>>{};
    final ids = <String>{};
    String normalize(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[\s\u00a0]+'), ' ').trim();
    void record(Map<String, List<String>> index, String value, String id) {
      index.putIfAbsent(normalize(value), () => []).add(id);
    }

    for (final e in entries) {
      final source = e.sourceLabel ?? '';
      if (!ids.add(e.id)) issues.add('duplicate ID: ${e.id}');
      if (!RegExp(r'^(?:[a-z0-9]+[-:])*[a-z0-9]+$').hasMatch(e.id)) {
        issues.add('invalid ID: ${e.id}');
      }
      for (final f in [
        e.title,
        e.titleAr,
        e.english,
        e.arabic,
        source,
        ...e.aliases,
      ]) {
        if (f.trim().isEmpty ||
            placeholder.hasMatch(f) ||
            corruption.hasMatch(f)) {
          issues.add('empty/placeholder/corrupt text: ${e.id} = $f');
        }
      }
      if (!en.hasMatch(e.title) ||
          !en.hasMatch(e.english) ||
          !ar.hasMatch(e.titleAr) ||
          !ar.hasMatch(e.arabic)) {
        issues.add('missing native text: ${e.id}');
      }
      if (normalize(e.english) == normalize(e.arabic) ||
          normalize(e.title) == normalize(e.titleAr)) {
        issues.add('copied English/Arabic: ${e.id}');
      }
      if (source.contains('://')) {
        final u = Uri.tryParse(source);
        if (u == null ||
            u.scheme != 'https' ||
            !u.host.contains('.') ||
            u.host.endsWith('.invalid') ||
            u.host == 'example.com' ||
            u.host == 'example.org') {
          issues.add('malformed or placeholder URL: ${e.id} $source');
        }
      } else if (source.trim().length < 6 || !en.hasMatch(source)) {
        issues.add('incomplete source label: ${e.id} $source');
      }
      record(titlesEn, e.title, e.id);
      record(titlesAr, e.titleAr, e.id);
      record(answersEn, e.english, e.id);
      record(answersAr, e.arabic, e.id);
    }
    for (final group in [titlesEn, titlesAr, answersEn, answersAr]) {
      for (final entry in group.entries.where((e) => e.value.length > 1)) {
        issues.add(
          'normalized duplicate: ${entry.value.join(', ')} — ${entry.key}',
        );
      }
    }
    print(
      'Structural Study inventory: ${entries.length} bilingual entries audited',
    );
    expect(issues, isEmpty);
  });
}
