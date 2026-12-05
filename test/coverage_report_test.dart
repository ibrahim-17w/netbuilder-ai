import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/coverage_report.dart';

/// Coverage is a view of real counts, not a score: verified share is only
/// meaningful when there is concept knowledge to verify.
void main() {
  test('counts become a verified share and a plain-language line', () {
    const coverage = KnowledgeCoverage(
      exactAnswers: 4,
      concepts: 10,
      verifiedConcepts: 6,
      waiting: 3,
    );
    expect(coverage.verifiedShare, 0.6);
    expect(coverage.verifiedPercent, 60);
    expect(coverage.summaryLine, contains('6 of 10'));
    expect(coverage.summaryLine, contains('4 exact answer'));
    expect(coverage.summaryLine, contains('3 question'));
  });

  test('no concepts means no inflated percentage', () {
    const coverage = KnowledgeCoverage(exactAnswers: 2);
    expect(coverage.verifiedShare, 0);
    expect(coverage.verifiedPercent, 0);
    expect(coverage.summaryLine, contains('No concept knowledge yet'));
  });

  test('an empty store says so without a score', () {
    const coverage = KnowledgeCoverage();
    expect(coverage.isEmpty, isTrue);
    expect(coverage.summaryLine, contains('Nothing learned yet'));
    expect(coverage.summaryLine, isNot(contains('%')));
  });

  test('verified concepts cannot exceed the concept count', () {
    const coverage = KnowledgeCoverage(concepts: 2, verifiedConcepts: 3);
    expect(coverage.verifiedShare, 1.0);
    expect(coverage.verifiedPercent, 100);
  });
}
