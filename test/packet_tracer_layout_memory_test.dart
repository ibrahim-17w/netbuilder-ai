import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/layout_preference_service.dart';

/// What the user taught the app by arranging a network reaches the file it
/// builds later - not only the editor that recorded it.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  NetworkIntent plan({List<String> notes = const []}) => NetworkIntent(
    projectName: 'office',
    nodes: const [
      NetNode(name: 'R1', type: 'router'),
      NetNode(name: 'PC1', type: 'pc'),
    ],
    links: const [NetLink(a: 'R1', aIf: 'g0/0', b: 'PC1', bIf: 'f0')],
    notes: notes,
  );

  test(
    'old name-only positions require an explicit copy before build',
    () async {
      await LayoutPreferenceService.remember('office', {
        'R1': const Offset(640, 120),
        'PC1': const Offset(870, 120),
      });
      final fresh = plan();
      final direct = PacketTracerAdapter.autopilotPlan(fresh);
      expect(
        (direct['layout'] as Map?)?['positions']?['R1'],
        isNot([640, 120]),
      );

      final imported = await LayoutPreferenceService.legacyCopyCandidate(fresh);
      final payload = PacketTracerAdapter.autopilotPlan(
        fresh.copyWith(layout: imported),
      );
      final positions = (payload['layout'] as Map)['positions'] as Map;
      expect(positions['R1'], [640, 120]);
      expect(positions['PC1'], [870, 120]);
    },
  );

  test('a chosen style wins over the remembered arrangement', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(640, 120),
    });
    final payload = PacketTracerAdapter.autopilotPlan(
      plan(notes: const ['built from the plan; layout: grid']),
    );
    final layout = payload['layout'] as Map;
    expect(layout['style'], 'grid');
    final positions = layout['positions'] as Map;
    expect(positions.keys, containsAll(['R1', 'PC1']));
  });

  test('an explicit plan position wins over the remembered one', () async {
    await LayoutPreferenceService.remember('office', {
      'R1': const Offset(640, 120),
    });
    final explicit = NetworkIntent(
      projectName: 'office',
      nodes: const [NetNode(name: 'R1', type: 'router')],
      layout: const {'R1': Offset(10, 10)},
    );
    final payload = PacketTracerAdapter.autopilotPlan(explicit);
    final positions = (payload['layout'] as Map)['positions'] as Map;
    expect(positions['R1'], [10, 10]);
  });
}
