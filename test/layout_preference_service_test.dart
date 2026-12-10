import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/layout_preference_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a saved arrangement comes back for the same project', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(10, 20),
      'PC1': const Offset(30, 40),
      'PC2': null,
    });
    final loaded = await LayoutPreferenceService.load('office');
    expect(loaded['R1'], const Offset(10, 20));
    expect(loaded['PC1'], const Offset(30, 40));
    expect(loaded.containsKey('PC2'), isFalse);
  });

  test('an explicit plan position beats the remembered one', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(10, 20),
      'PC1': const Offset(30, 40),
    });
    final merged = await LayoutPreferenceService.mergeFor(
      const NetworkIntent(
        projectName: 'office',
        nodes: [
          NetNode(name: 'R1', type: 'router'),
          NetNode(name: 'PC1', type: 'pc'),
        ],
        layout: {'R1': Offset(500, 500)},
      ),
    );
    expect(merged['R1'], const Offset(500, 500));
    expect(merged['PC1'], const Offset(30, 40));
  });

  test('the remembered drawing never adds a device the plan dropped', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(10, 20),
      'OLD-PC': const Offset(1, 2),
    });
    final merged = await LayoutPreferenceService.mergeFor(
      const NetworkIntent(
        projectName: 'office',
        nodes: [NetNode(name: 'R1', type: 'router')],
      ),
    );
    expect(merged.keys, ['R1']);
  });

  test('projects do not share their arrangements', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(1, 2),
    });
    await LayoutPreferenceService.remember('branch', {
      'R1': const Offset(9, 9),
    });
    expect(await LayoutPreferenceService.load('office'), {
      'R1': const Offset(1, 2),
    });
    expect(await LayoutPreferenceService.load('branch'), {
      'R1': const Offset(9, 9),
    });
    expect(await LayoutPreferenceService.load('other'), isEmpty);
  });

  test('saving an empty drawing clears the project preference', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(1, 2),
    });
    await LayoutPreferenceService.remember('office', const {});
    expect(await LayoutPreferenceService.load('office'), isEmpty);
  });

  test(
    'a corrupt preference store reads as empty instead of crashing',
    () async {
      SharedPreferences.setMockInitialValues({
        'net_builder.layout_preferences.v1': '{not json',
      });
      expect(await LayoutPreferenceService.load('office'), isEmpty);
    },
  );

  test('the synchronous merge sees what was saved', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(4, 5),
    });
    final merged = LayoutPreferenceService.mergeCached(
      const NetworkIntent(
        projectName: 'office',
        nodes: [NetNode(name: 'R1', type: 'router')],
      ),
    );
    expect(merged['R1'], const Offset(4, 5));
  });
}
