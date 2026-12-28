/// Authored bilingual network design decisions. Each id is one decision, not
/// one alias, numeric example, language, or simulator capability.
library;

part 'net_design_addressing.dart';
part 'net_design_services.dart';
part 'net_design_field.dart';
part 'net_design_forwarding.dart';
part 'net_design_pkt.dart';
part 'net_design_qualification.dart';

class NetDesignLesson {
  final String id, title, titleAr, advice, adviceAr, aliases, source;
  const NetDesignLesson(
    this.id,
    this.title,
    this.titleAr,
    this.advice,
    this.adviceAr,
    this.aliases,
    this.source,
  );
}

class NetDesignKnowledge {
  const NetDesignKnowledge._();
  static final List<NetDesignLesson> lessons = List.unmodifiable([
    ..._decode(_addressingDesign),
    ..._decode(_serviceDesign),
    ..._decode(_forwardingDesign),
    ..._decode(_fieldDesign),
    ..._decode(_pktDesign),
    ..._decode(_qualificationDesign),
  ]);
  static Iterable<NetDesignLesson> _decode(String rows) sync* {
    for (final row in rows.trim().split('\n')) {
      final f = row.trim().split('|');
      if (f.length != 7 || f.any((s) => s.trim().isEmpty)) {
        throw FormatException('Invalid design lesson: ${f.first}');
      }
      yield NetDesignLesson(
        f[0],
        f[1],
        f[2],
        f[3],
        f[4],
        f[5],
        f[6].startsWith('http')
            ? f[6]
            : 'https://www.rfc-editor.org/rfc/rfc${f[6]}',
      );
    }
  }

  static final _byId = {for (final l in lessons) l.id: l};
  static NetDesignLesson? byId(String id) => _byId[id];
  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[ً-ْـ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064a]+'), ' ')
      .trim();
  static final _index = [
    for (final l in lessons)
      (
        lesson: l,
        phrases: [
          for (final p in [l.title, l.titleAr, ...l.aliases.split(';')])
            _norm(p),
        ],
      ),
  ];

  /// Conservative exact multiword anchors avoid hijacking generic chat.
  static NetDesignLesson? match(String question) {
    final s = ' ${_norm(question)} ';
    NetDesignLesson? best;
    var score = 0;
    for (final e in _index) {
      for (final p in e.phrases) {
        if (p.contains(' ') && p.length > score && s.contains(' $p ')) {
          best = e.lesson;
          score = p.length;
        }
      }
    }
    return best;
  }

  static String? answer(String question) {
    final l = match(question);
    if (l == null) return null;
    final ar = RegExp(r'[\u0621-\u064a]').hasMatch(question);
    return ar
        ? '${l.titleAr}: ${l.adviceAr}\n${l.source}'
        : '${l.title}: ${l.advice}\n${l.source}';
  }
}
