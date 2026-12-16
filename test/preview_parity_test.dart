// The preview the user picks a design from, and the file that gets built, have
// to be the same drawing - or the choice is a lie. That used to rest on two
// independent implementations of the same ten layout algorithms agreeing by
// hand. The build payload now carries the resolved spot for every device, so
// the app resolves the drawing ONCE and the sidecar places what it is told.
//
// These tests pin that contract: the coordinates in the payload are the ones
// `computeLayoutSnapshot` drew in the gallery, for every style, and they are
// the ones the sidecar's own override path honours.
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/layout_engine.dart';

NetworkIntent _plan(String brief) => NetworkIntent.parseSimple('chat', brief);

/// The spot map out of an engine layout payload.
Map<String, List<int>> _positionsOf(Map<String, dynamic> payload) {
  final layout = payload['layout'];
  if (layout is! Map) return const {};
  final raw = layout['positions'];
  if (raw is! Map) return const {};
  return <String, List<int>>{
    for (final entry in raw.entries)
      entry.key: (entry.value as List).cast<int>(),
  };
}

void main() {
  group('the build is placed where the preview was drawn', () {
    test('every device carries a whole-pixel spot in the payload', () {
      final plan = _plan('2 routers, 3 switches and 8 PCs');
      final payload = PacketTracerAdapter.autopilotPlan(
        plan.copyWith(notes: ['layout: tree']),
      );
      final positions = _positionsOf(payload);
      expect(
        positions.keys.toSet(),
        plan.nodes.map((n) => n.name).toSet(),
        reason:
            'a device with no spot in the payload is a device the sidecar '
            'has to place for itself, which is how the preview stops being '
            'the truth',
      );
      for (final spot in positions.values) {
        expect(spot, hasLength(2));
        expect(spot[0], spot[0].roundToDouble());
        expect(spot[1], spot[1].roundToDouble());
      }
    });

    test('the payload spots are the gallery drawing, for every style', () {
      final plan = _plan('2 routers, 2 switches, 2 servers and 6 PCs');
      for (final style in kLayoutStyles) {
        final snapshot = computeLayoutSnapshot(plan, style: style);
        final payload = PacketTracerAdapter.autopilotPlan(
          plan,
          layout: {'style': style},
        );
        final positions = _positionsOf(payload);
        expect(
          positions,
          hasLength(snapshot.spots.length),
          reason: 'style $style',
        );
        for (final spot in snapshot.spots) {
          expect(
            positions[spot.name],
            <int>[spot.x.toInt(), spot.y.toInt()],
            reason:
                'style $style placed ${spot.name} differently in the '
                'preview and in the build',
          );
        }
      }
    });

    test('two styles really do reach the build as two different drawings', () {
      final plan = _plan('2 routers, 2 switches and 6 PCs');
      final tree = _positionsOf(
        PacketTracerAdapter.autopilotPlan(
          plan,
          layout: const {'style': 'tree'},
        ),
      );
      final circle = _positionsOf(
        PacketTracerAdapter.autopilotPlan(
          plan,
          layout: const {'style': 'circle'},
        ),
      );
      expect(tree, isNotEmpty);
      expect(circle, isNotEmpty);
      expect(
        tree,
        isNot(equals(circle)),
        reason:
            'if the styles converge in the payload the user cannot tell '
            'the drawings apart by what gets built',
      );
    });

    test('a grouped request places its zones exactly as the gallery drew', () {
      final plan = _plan('1 router, 1 switch, 2 servers and 4 PCs');
      final request = <String, dynamic>{
        'style': 'grouped',
        'sideKinds': <String>['server'],
        'sideEdge': 'left',
      };
      final payload = PacketTracerAdapter.autopilotPlan(plan, layout: request);
      final layout = payload['layout'] as Map;
      final side =
          (layout['side'] as List?)?.cast<String>() ?? const <String>[];
      expect(side, isNotEmpty, reason: 'the servers should resolve to a side');

      final expected = computeLayoutSnapshot(
        plan,
        style: 'grouped',
        side: side,
        sideEdge: '${layout['sideEdge'] ?? 'left'}',
      );
      final positions = _positionsOf(payload);
      for (final spot in expected.spots) {
        expect(
          positions[spot.name],
          <int>[spot.x.toInt(), spot.y.toInt()],
          reason: 'grouped placement drifted for ${spot.name}',
        );
      }
    });

    test('an explicit layout argument is what gets placed', () {
      final plan = _plan('1 router and 4 PCs');
      final compact = _positionsOf(
        PacketTracerAdapter.autopilotPlan(
          plan,
          layout: const {'style': 'compact'},
        ),
      );
      final wide = _positionsOf(
        PacketTracerAdapter.autopilotPlan(
          plan,
          layout: const {'style': 'wide'},
        ),
      );
      expect(compact, isNotEmpty);
      expect(compact, isNot(equals(wide)));
    });

    test('no layout asked for means no spots invented', () {
      // With no drawing requested the engine keeps its own default. Sending
      // spots here would quietly pin every build to whatever the app happened
      // to draw first, which is a decision nobody asked for.
      final plan = _plan('1 router and 2 PCs');
      final payload = PacketTracerAdapter.autopilotPlan(plan);
      expect(payload.containsKey('layout'), isFalse);
      expect(_positionsOf(payload), isEmpty);
    });

    test('an unknown style still produces a drawable payload', () {
      final plan = _plan('1 router and 2 PCs');
      final payload = PacketTracerAdapter.autopilotPlan(
        plan,
        layout: const {'style': 'banana'},
      );
      // The style is not one this build knows, but the spots still ride along
      // so the file is placed at the drawing the user saw rather than at a
      // second guess about what "banana" was meant to be.
      expect(_positionsOf(payload), isNotEmpty);
    });

    test('spots survive the JSON round trip the sidecar reads', () {
      final plan = _plan('1 router, 1 switch and 3 PCs');
      final payload = PacketTracerAdapter.autopilotPlan(
        plan,
        layout: const {'style': 'layered'},
      );
      final encoded = PacketTracerAdapter.exportPlanJson(
        plan.copyWith(notes: ['layout: layered']),
      );
      expect(encoded, contains('"positions"'));

      final asMap = payload['layout'] as Map;
      final spots = asMap['positions'] as Map;
      for (final entry in spots.entries) {
        expect(entry.value, isA<List<int>>());
        expect('${entry.key}'.isNotEmpty, isTrue);
      }
    });
  });

  group('layout families', () {
    test('every style is in exactly one family', () {
      final covered = <String>[];
      for (final entry in kLayoutFamilies.entries) {
        expect(entry.value.label, isNotEmpty, reason: entry.key);
        expect(entry.value.blurb, isNotEmpty, reason: entry.key);
        expect(entry.value.styles, isNotEmpty, reason: entry.key);
        for (final style in entry.value.styles) {
          expect(kLayoutStyles, contains(style), reason: entry.key);
          expect(
            layoutFamilyOf(style),
            entry.key,
            reason: '$style should resolve to ${entry.key}',
          );
        }
        covered.addAll(entry.value.styles);
      }
      expect(covered.toSet(), kLayoutStyles.toSet());
      expect(
        covered.length,
        kLayoutStyles.length,
        reason: 'a style listed in two families would show twice',
      );
    });

    test('an unknown style falls back to the default family', () {
      expect(layoutFamilyOf('banana'), 'hierarchical');
    });
  });

  group('tier snap', () {
    test('tree-family styles put a short last host row on the tier row', () {
      // Five hosts under one switch wrap 4 + 1: the centred remainder's X
      // slot is free on the host tier's median row, so the snap lifts it
      // there and every host shares one Y. The sidecar mirrors this.
      final plan = _plan('1 router, 1 switch and 5 PCs');
      for (final style in ['tree', 'wide', 'compact', 'rows']) {
        final snap = computeLayoutSnapshot(plan, style: style);
        final hostYs = {
          for (final s in snap.spots)
            if (s.tier == kTierHosts) s.y,
        };
        expect(
          hostYs.length,
          1,
          reason: '$style hosts not on one row: $hostYs',
        );
      }
    });

    test('wrapped rows sharing X keep their sub-row, with no pile-up', () {
      // Nine hosts wrap 4 + 4 + 1. The full rows share X slots, so they
      // stay on their own rows; the lone remainder joins the median row.
      final plan = _plan('1 router, 1 switch and 9 PCs');
      final snap = computeLayoutSnapshot(plan, style: 'tree');
      final hosts = [
        for (final s in snap.spots)
          if (s.tier == kTierHosts) s,
      ];
      expect(hosts.map((s) => s.y).toSet().length, 2);
      expect(
        {for (final s in snap.spots) '${s.x},${s.y}'}.length,
        snap.spots.length,
        reason: 'tier snap piled two devices on one point',
      );
    });

    test('backbone and campus keep one row per tier', () {
      final plan = _plan('2 routers, 2 switches, 2 servers and 6 PCs');
      for (final style in ['backbone', 'campus']) {
        final snap = computeLayoutSnapshot(plan, style: style);
        final byTier = <int, Set<double>>{};
        for (final s in snap.spots) {
          byTier.putIfAbsent(s.tier, () => <double>{}).add(s.y);
        }
        for (final entry in byTier.entries) {
          expect(
            entry.value.length,
            1,
            reason: '$style tier ${entry.key} not aligned: ${entry.value}',
          );
        }
      }
    });

    test('grouped keeps its parked column stacked', () {
      // Parked devices share one X by design, so the snap must not lift
      // them onto one row: the column is the drawing.
      final plan = _plan('1 router, 1 switch, 2 servers and 4 PCs');
      final side = resolveSideNames(plan, kinds: const ['server']);
      expect(side.length, 2);
      final snap = computeLayoutSnapshot(plan, style: 'grouped', side: side);
      final servers = [
        for (final s in snap.spots)
          if (s.tier == kTierServices) s,
      ];
      expect(servers.map((s) => s.x).toSet().length, 1);
      expect(servers.map((s) => s.y).toSet().length, 2);
    });
  });
}
