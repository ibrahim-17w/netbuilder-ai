/// Mining the fuzzy spelling log into typo-table candidates.
///
/// Every pipeline turn where the guarded fuzzy pass fired leaves one
/// `fuzzy-token` record in the local diagnostics log, e.g.
/// `[2026-01-01T00:00:00.000Z] fuzzy-token: firewoll->firewall, gatewaay->gateway`.
/// A single sighting is noise; a correction users keep needing is a missing
/// row in the hand-curated typo table. This is the in-app mirror of
/// `tool/fuzzy_hit_report.py`: same lines, same thresholds (a pair needs
/// sightings in at least [FuzzyHitReport.minCount] turns... occurrences -
/// see [parseFuzzyHits]), same >80% consistency bar for "safe to add".
///
/// Promotion stays a human decision: the Memory screen lists candidates
/// and copies a Dart snippet for the safe ones. Nothing here writes to the
/// typo table at runtime - entries are code, reviewed in a commit.
library;

/// One mined `typed -> corrected` pair and how consistently users need it.
class FuzzyCandidate {
  final String from;
  final String to;

  /// Occurrences of this exact pair across the whole log.
  final int count;

  /// Distinct fuzzy-token lines (turns) the pair appeared in.
  final int turns;

  /// Share of all sightings of [from] that corrected to [to], 0..1.
  final double consistency;

  const FuzzyCandidate({
    required this.from,
    required this.to,
    required this.count,
    required this.turns,
    required this.consistency,
  });

  /// Consistent enough to freeze as a table entry: more than 80% of the
  /// times this token was misspelled, it meant the same word.
  bool get safeToAdd => consistency > 0.8;

  /// Same typed token corrected different ways: a human looks first.
  bool get ambiguous => !safeToAdd;

  String get dartEntry => "'$from': '$to',";
}

class FuzzyHitReport {
  /// Lines that carried at least one valid pair.
  final int turns;

  /// Fuzzy-token lines with no parseable pair.
  final int skippedLines;

  /// Malformed individual `from->to` chunks.
  final int skippedPairs;

  /// Pairs at or above the sighting threshold, most-seen first.
  final List<FuzzyCandidate> candidates;

  const FuzzyHitReport({
    required this.turns,
    required this.skippedLines,
    required this.skippedPairs,
    required this.candidates,
  });

  static const empty = FuzzyHitReport(
    turns: 0,
    skippedLines: 0,
    skippedPairs: 0,
    candidates: [],
  );

  List<FuzzyCandidate> get safe => [
    for (final c in candidates)
      if (c.safeToAdd) c,
  ];

  /// Paste-ready snippet for the safe candidates, in the typo table's shape.
  String get dartSnippet =>
      [for (final c in safe) '        ${c.dartEntry}'].join('\n');
}

final RegExp _fuzzyLine = RegExp(r'^(?:\[[^\]]*\]\s*)?fuzzy-token\s*:\s*(.*)$');

/// Mines [logText] (a diagnostics log, oldest rotations first) for repeated
/// fuzzy corrections. [minCount] is the occurrence threshold for listing a
/// pair, matching the Python tool's default of 2; consistency is computed
/// over ALL sightings of the typed token. Malformed lines are counted and
/// skipped, never fatal.
FuzzyHitReport parseFuzzyHits(String logText, {int minCount = 2}) {
  final pairCounts = <String, int>{};
  final pairTurns = <String, int>{};
  final fromTotals = <String, int>{};
  var turns = 0;
  var skippedLines = 0;
  var skippedPairs = 0;

  for (final line in logText.split('\n')) {
    final match = _fuzzyLine.firstMatch(line.trim());
    if (match == null) continue;
    final body = match.group(1)?.trim() ?? '';
    final seenThisTurn = <String>{};
    var valid = 0;
    for (final chunk in body.split(',')) {
      final pair = chunk.trim();
      if (pair.isEmpty) continue;
      final arrow = pair.indexOf('->');
      if (arrow <= 0 || arrow == pair.length - 2) {
        skippedPairs++;
        continue;
      }
      final from = pair.substring(0, arrow).trim();
      final to = pair.substring(arrow + 2).trim();
      if (from.isEmpty ||
          to.isEmpty ||
          from.contains(' ') ||
          to.contains(' ')) {
        skippedPairs++;
        continue;
      }
      valid++;
      final key = '$from->$to';
      pairCounts[key] = (pairCounts[key] ?? 0) + 1;
      fromTotals[from] = (fromTotals[from] ?? 0) + 1;
      if (seenThisTurn.add(key)) {
        pairTurns[key] = (pairTurns[key] ?? 0) + 1;
      }
    }
    if (valid == 0) {
      skippedLines++;
    } else {
      turns++;
    }
  }

  final candidates = <FuzzyCandidate>[];
  pairCounts.forEach((key, count) {
    if (count < minCount) return;
    final arrow = key.indexOf('->');
    final from = key.substring(0, arrow);
    final to = key.substring(arrow + 2);
    candidates.add(
      FuzzyCandidate(
        from: from,
        to: to,
        count: count,
        turns: pairTurns[key] ?? 0,
        consistency: count / (fromTotals[from] ?? count),
      ),
    );
  });
  candidates.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    final byFrom = a.from.compareTo(b.from);
    return byFrom != 0 ? byFrom : a.to.compareTo(b.to);
  });

  return FuzzyHitReport(
    turns: turns,
    skippedLines: skippedLines,
    skippedPairs: skippedPairs,
    candidates: candidates,
  );
}
