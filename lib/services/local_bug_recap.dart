import 'dart:convert';

enum BugRecapFeature {
  practice,
  fileComparison,
  savedPlan,
  offlineCli,
  navigation,
}

enum BugRecapOutcome {
  failed,
  unexpectedResult,
  missingFeedback,
  layoutIssue,
  notReproduced,
}

/// No entry point for arbitrary strings, app logs, user artifacts or IDs.
class LocalBugRecap {
  final BugRecapFeature feature;
  final BugRecapOutcome outcome;
  final bool includeSyntheticSample;
  const LocalBugRecap(
    this.feature,
    this.outcome, {
    this.includeSyntheticSample = false,
  });

  Map<String, Object> get _synthetic => switch (feature) {
    BugRecapFeature.practice => {
      'fixture': 'tutorial-two-pcs',
      'action': 'check-lesson',
    },
    BugRecapFeature.fileComparison => {
      'fixture': 'example-two-switches',
      'action': 'compare-saved-copy',
    },
    BugRecapFeature.savedPlan => {
      'fixture': 'example-office-plan',
      'action': 'open-saved-plan',
    },
    BugRecapFeature.offlineCli => {
      'fixture': 'example-device',
      'action': 'show-interface-status',
    },
    BugRecapFeature.navigation => {
      'fixture': 'example-practice-menu',
      'action': 'open-and-return',
    },
  };

  String toShareableJson() => const JsonEncoder.withIndent('  ').convert({
    'schema': 1,
    'feature': feature.name,
    'outcome': outcome.name,
    if (includeSyntheticSample) 'syntheticExample': _synthetic,
  });
}
