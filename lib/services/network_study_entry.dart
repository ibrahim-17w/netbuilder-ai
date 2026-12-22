/// A curated offline networking explanation, with specific bilingual triggers.
class NetworkStudyEntry {
  const NetworkStudyEntry({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.aliases,
    required this.english,
    required this.arabic,
    this.sourceLabel,
  });

  final String id;
  final String title;
  final String titleAr;
  final List<String> aliases;
  final String english;
  final String arabic;
  final String? sourceLabel;
}
