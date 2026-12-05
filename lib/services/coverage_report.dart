/// A small, local view of how much of the assistant's knowledge is verified
/// and how much is still waiting to be taught.
///
/// The numbers come from the store the Memory screen already reads; nothing
/// is uploaded and nothing is inferred. "Waiting" is the learning queue, not a
/// failure count: every teaching action moves one row out of it.
class KnowledgeCoverage {
  final int exactAnswers;
  final int concepts;
  final int verifiedConcepts;
  final int waiting;

  const KnowledgeCoverage({
    this.exactAnswers = 0,
    this.concepts = 0,
    this.verifiedConcepts = 0,
    this.waiting = 0,
  });

  bool get isEmpty =>
      exactAnswers == 0 &&
      concepts == 0 &&
      verifiedConcepts == 0 &&
      waiting == 0;

  /// The share of concept knowledge that is confirmed (a user-taught entry,
  /// a repeated answer, or a fact-checked one). Zero when nothing is stored.
  double get verifiedShare =>
      concepts == 0 ? 0 : (verifiedConcepts / concepts).clamp(0.0, 1.0);

  int get verifiedPercent => (verifiedShare * 100).round();

  /// One human-readable line for the panel. It states what the numbers mean
  /// rather than presenting coverage as a score.
  String get summaryLine {
    if (isEmpty) {
      return 'Nothing learned yet on this device. Answer a queued question or '
          'teach a concept and it appears here.';
    }
    if (concepts == 0) {
      return 'No concept knowledge yet; $exactAnswers exact answer(s) replay '
          'word for word and $waiting question(s) wait in the learning queue.';
    }
    return '$verifiedConcepts of $concepts concept(s) verified '
        '($verifiedPercent%), $exactAnswers exact answer(s) replayed, '
        '$waiting question(s) waiting in the learning queue.';
  }
}
