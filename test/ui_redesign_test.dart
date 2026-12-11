import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/app/destinations.dart';

/// The redesign's navigation contract, locked in so the shell cannot drift
/// back to nine rival destinations: five primary places, and every
/// secondary door highlighting the primary place it belongs to.
void main() {
  test('five primary places, in order', () {
    expect(AppDestination.primary, [
      AppDestination.chat,
      AppDestination.execution,
      AppDestination.history,
      AppDestination.labs,
      AppDestination.memory,
    ]);
  });

  test('secondary doors highlight their primary place', () {
    expect(AppDestination.analyze.navDestination, AppDestination.execution);
    expect(AppDestination.files.navDestination, AppDestination.history);
    expect(AppDestination.importPkts.navDestination, AppDestination.history);
    for (final primary in AppDestination.primary) {
      expect(primary.navDestination, primary, reason: primary.name);
    }
  });

  test('settings stays out of the primary navigation', () {
    expect(AppDestination.primary, isNot(contains(AppDestination.settings)));
    expect(AppDestination.settings.navDestination, AppDestination.settings);
  });
}
