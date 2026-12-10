import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/layout_intent.dart';
import 'package:net_builder/services/layout_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's usual drawing: chosen once, applied to later networks, and
/// never allowed to override a drawing a plan already states.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await LayoutPreferenceService.rememberStyle('');
  });

  test('a chosen style is remembered and stamped on a new plan', () async {
    await LayoutPreferenceService.rememberStyle('campus');
    expect(LayoutPreferenceService.preferredStyle, 'campus');

    final plan = NetworkIntent.parseSimple('lab', '2 routers and 4 pcs');
    final stamped = LayoutPreferenceService.withPreferredStyle(plan)!;
    expect(
      stamped.notes.map(LayoutRequest.styleFromNote),
      contains('campus'),
      reason: 'a plan with no drawing of its own takes the saved one',
    );
  });

  test('a drawing the plan already has wins', () async {
    await LayoutPreferenceService.rememberStyle('campus');
    final plan = NetworkIntent.parseSimple(
      'lab',
      '2 routers and 4 pcs',
    ).copyWith(notes: <String>[LayoutRequest.noteFor('wide')]);

    final same = LayoutPreferenceService.withPreferredStyle(plan)!;
    final styles = same.notes.map(LayoutRequest.styleFromNote).toList();
    expect(styles, <String>['wide']);
  });

  test('grouped is a per-plan choice, never a saved taste', () async {
    await LayoutPreferenceService.rememberStyle('grouped');
    expect(LayoutPreferenceService.preferredStyle, isEmpty);
  });

  test('an unknown style is not saved', () async {
    await LayoutPreferenceService.rememberStyle('not-a-drawing');
    expect(LayoutPreferenceService.preferredStyle, isEmpty);
  });

  test('stamping is idempotent: a second apply adds no second note', () async {
    await LayoutPreferenceService.rememberStyle('radial');
    final plan = NetworkIntent.parseSimple('lab', '2 routers and 4 pcs');
    final once = LayoutPreferenceService.withPreferredStyle(plan)!;
    final twice = LayoutPreferenceService.withPreferredStyle(once)!;
    expect(
      twice.notes.map(LayoutRequest.styleFromNote).where((s) => s.isNotEmpty),
      <String>['radial'],
    );
  });

  test('a cleared style stamps nothing', () async {
    await LayoutPreferenceService.rememberStyle('radial');
    await LayoutPreferenceService.rememberStyle('');
    final plan = NetworkIntent.parseSimple('lab', '2 routers and 4 pcs');
    expect(
      LayoutPreferenceService.withPreferredStyle(
        plan,
      )!.notes.map(LayoutRequest.styleFromNote).where((s) => s.isNotEmpty),
      isEmpty,
    );
  });

  test('the saved style survives a fresh preload', () async {
    await LayoutPreferenceService.rememberStyle('ring');
    await LayoutPreferenceService.preload();
    expect(LayoutPreferenceService.preferredStyle, 'ring');
  });
}
