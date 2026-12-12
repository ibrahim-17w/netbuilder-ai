// Golden coordinates for the conditional tier snap (`_snapTierRows` in
// lib/services/layout_engine.dart, mirrored by the sidecar's `_snap_tiers`
// under LAYOUT_REVISION 6).
//
// preview_parity_test.dart pins the snap's *property* (a short last host
// row lands on the tier row, full wrapped rows keep their sub-row); this
// file pins the exact pixels for the snap-moving fixture, so a geometry
// change fails here with the moved device named instead of surfacing as
// a silently different silhouette. The fixtures mirror the snap cases in
// preview_parity_test.dart ('1 router, 1 switch and 9 PCs', tree style),
// built as explicit intents so the coordinates do not depend on the
// brief parser.
//
// Derivation (tree style, scale 1.0 - see kLayoutStyleShapes):
//   pitch = kDevicePitch * 1.0 = 120, rowStep = 130, bandStep = 190,
//   kXStart = 140, kCanvasWidth = 1400, gridColumns = 4, kRowTop = 60.
//   Used tiers are 0 (router), 2 (switch), 4 (pc), so the bands are
//   60 / 250 / 440 (kRowTop + i * bandStep over the sorted used tiers).
//   SW1's subtree span is min(pcCount, 4) * 120 = 480 (its leaf grid is
//   capped at gridColumns), so the single root R1 starts at
//   140 + (1400 - 280 - 480) / 2 = 460 and R1/SW1 centre at 460 + 240 = 700.
//   SW1's leaf grid is also 480 wide starting at 460:
//     row 0 (y 440): PC1..PC4 at x 520, 640, 760, 880
//     row 1 (y 570): PC5..PC8 at x 520, 640, 760, 880
//     row 2 (y 700): PC9 alone, centred:
//       x = 460 + (480 - 120) / 2 + 60 = 700
//   Snap, hosts tier (9 PCs): sorted ys = [440 x4, 570 x4, 700]; the
//   median is the lower middle, index (9 - 1) ~/ 2 = 4 -> 570. On the
//   median row the occupied X slots are {520, 640, 760, 880}.
//     - PC1..PC4 are off that row but their X slots are occupied there,
//       so they keep y 440 (no second-row pile-up, no sideways shove).
//     - PC5..PC8 are already on the median row.
//     - PC9's X (700) is free on the median row, so it lifts 700 -> 570,
//       landing at (700, 570) - one rowStep up, X untouched.
//   The same span/cursor/grid arithmetic reproduces the pinned 'tree'
//   reference in layout_engine_test.dart (R1 565, SW1 565, PCs at
//   445/565/685 on y 440), which cross-checks the maths above.
import 'dart:ui' show Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';
import 'package:net_builder/services/layout_engine.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

/// One router, one switch and [pcCount] PCs cabled under the switch -
/// the snap-moving lab shape from preview_parity_test.dart, explicit.
NetworkIntent _lab(int pcCount, {Map<String, Offset?> layout = const {}}) {
  return NetworkIntent(
    projectName: 'snap golden',
    nodes: [
      const NetNode(name: 'R1', type: 'router'),
      const NetNode(name: 'SW1', type: 'switch'),
      for (var i = 1; i <= pcCount; i++) NetNode(name: 'PC$i', type: 'pc'),
    ],
    links: [
      const NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'g0/1'),
      for (var i = 1; i <= pcCount; i++)
        NetLink(a: 'SW1', aIf: 'f0/$i', b: 'PC$i', bIf: 'f0'),
    ],
    layout: layout,
  );
}

Map<String, Offset> _offsetsOf(LayoutSnapshot snap) => {
  for (final s in snap.spots) s.name: Offset(s.x, s.y),
};

void main() {
  group('tier snap golden coordinates', () {
    test(
      'tree, 9 PCs: the lone wrapped host lifts onto the host tier median row',
      () {
        final snap = computeLayoutSnapshot(_lab(9), style: 'tree');
        expect(_offsetsOf(snap), {
          'R1': const Offset(700, 60),
          'SW1': const Offset(700, 250),
          'PC1': const Offset(520, 440),
          'PC2': const Offset(640, 440),
          'PC3': const Offset(760, 440),
          'PC4': const Offset(880, 440),
          'PC5': const Offset(520, 570),
          'PC6': const Offset(640, 570),
          'PC7': const Offset(760, 570),
          'PC8': const Offset(880, 570),
          // Pre-snap (700, 700): centred alone on the third wrapped row.
          // Its X is free on the median row (570), so the snap lifts it
          // there instead of leaving it a row below its tier-mates.
          'PC9': const Offset(700, 570),
        });
      },
    );

    test(
      'tree, 8 PCs (unsnapped control): full wrapped rows keep their sub-rows',
      () {
        // Control case: the snap runs (tree is a tier-snap style and the
        // hosts tier has 8 devices) but moves nothing. With 8 hosts the
        // sorted ys are [440 x4, 570 x4], median index (8 - 1) ~/ 2 = 3
        // -> 440, and every second-row host's X slot (520/640/760/880)
        // is occupied on that median row, so each keeps y 570. The grid
        // is the same 480-wide block at x 460 as the 9-PC case.
        final snap = computeLayoutSnapshot(_lab(8), style: 'tree');
        expect(_offsetsOf(snap), {
          'R1': const Offset(700, 60),
          'SW1': const Offset(700, 250),
          'PC1': const Offset(520, 440),
          'PC2': const Offset(640, 440),
          'PC3': const Offset(760, 440),
          'PC4': const Offset(880, 440),
          'PC5': const Offset(520, 570),
          'PC6': const Offset(640, 570),
          'PC7': const Offset(760, 570),
          'PC8': const Offset(880, 570),
        });
      },
    );

    test('explicit plan positions still win over the snapped layout', () {
      // computeLayoutSnapshot is pure style geometry and does not read
      // intent.layout; the explicit position wins one layer up, in
      // PacketTracerAdapter.resolvedCanvasPositions, which is what both
      // the build payload and the canvas (layoutPlan) place devices
      // from. PC9 - the very device the snap would lift to (700, 570) -
      // carries an explicit drag position, and a null entry means
      // auto-layout, so R1 keeps its snapped-layout spot.
      final plan = _lab(
        9,
        layout: {'PC9': const Offset(1234, 876), 'R1': null},
      );

      final resolved = PacketTracerAdapter.resolvedCanvasPositions(plan, const {
        'style': 'tree',
      });
      expect(
        resolved['PC9'],
        [1234, 876],
        reason: 'explicit plan position must win over the snapped spot',
      );
      expect(
        resolved['R1'],
        [700, 60],
        reason: 'a null plan position means auto-layout (snap result)',
      );
      expect(
        resolved['PC8'],
        [880, 570],
        reason: 'devices with no explicit position keep the snapped layout',
      );

      // The same win, as the Offset the canvas actually draws.
      final drawn = layoutPlan(plan, const Size(1400, 1000));
      expect(drawn['PC9'], const Offset(1234, 876));
      expect(drawn['PC8'], const Offset(880, 570));
    });
  });
}
