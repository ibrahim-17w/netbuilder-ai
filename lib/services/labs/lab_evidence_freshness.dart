enum LabEvidenceBinding {
  /// A newer/currently selected hash was actually examined and differs.
  stale,

  /// Evidence and last examined bytes share the same revision.
  matches,

  /// Historic evidence is valid for its own hash but not since rechecked.
  notRechecked,

  /// Missing or unverifiable evidence, not a failure.
  notAssessed;

  static LabEvidenceBinding forFile(
    String? evidenceHash,
    String? examinedHash,
  ) {
    bool valid(String? hash) =>
        hash != null && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash);
    if (!valid(evidenceHash)) return notAssessed;
    if (!valid(examinedHash)) return notRechecked;
    return evidenceHash!.toLowerCase() == examinedHash!.toLowerCase()
        ? matches
        : stale;
  }

  String label({bool arabic = false}) => switch (this) {
    stale =>
      arabic
          ? 'دليل قديم: يخص نسخة مختلفة من الملف'
          : 'Stale: belongs to a different file revision',
    matches =>
      arabic ? 'يطابق آخر نسخة فُحصت' : 'Matches last inspected file revision',
    notRechecked =>
      arabic
          ? 'مسجّل لنسخته الأصلية ولم يُفحص مجدداً'
          : 'Historical: original revision has not been rechecked',
    notAssessed => arabic ? 'لم يُقيّم' : 'Not assessed',
  };
}
