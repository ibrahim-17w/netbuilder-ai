import '../l10n/localized_label.dart';
import 'dart:math' as math;
import 'dart:ui' as ui show PictureRecorder, ImageByteFormat, PointMode;
import '../services/file_dialogs.dart';

import 'package:flutter/foundation.dart'
    show ValueListenable, listEquals, mapEquals, setEquals;
import 'package:flutter/material.dart';
import '../services/network_studio.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;

import '../models/network_intent.dart';
import '../services/anchored_topology_note.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/human_language.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/protocol_state.dart';
import '../services/topology_layout_tools.dart';
import '../services/compact_triangle_png_layout.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// A node's resolved position on the canvas.
@immutable
class TopoNode {
  final String name;
  final String type;
  final Offset pos;
  final int vlan;
  final List<String> services;

  const TopoNode({
    required this.name,
    required this.type,
    required this.pos,
    required this.vlan,
    this.services = const [],
  });
}

/// Layered auto-layout for a plan: internet -> edge router -> firewall ->
/// core switch -> access switches -> end devices, servers to the side.
/// Plan-supplied positions (intent.layout[name]) win over computed ones.
Map<String, Offset> layoutPlan(NetworkIntent intent, Size canvasSize) {
  final drawing = PacketTracerAdapter.intentLayoutFromNotes(intent);
  final explicit = drawing.isNotEmpty || intent.layout.isNotEmpty;
  final spots = explicit
      ? (PacketTracerAdapter.resolveLayoutForEngine(
                  intent,
                  drawing,
                )['positions']
                as Map?) ??
            const {}
      : PacketTracerAdapter.automaticCampusPositions(intent);
  if (explicit || spots.isNotEmpty) {
    return {
      for (final entry in spots.entries)
        '${entry.key}': Offset(
          (entry.value[0] as num).toDouble(),
          (entry.value[1] as num).toDouble(),
        ),
    };
  }
  return computeAutoLayout(intent.nodes, intent, canvasSize);
}

/// Layer assignment per device type (higher = lower on screen).
int _layerOf(String type) => switch (type) {
  'cloud' => 0,
  'modem' => 0,
  'router' => 1,
  'wireless-router' => 1,
  'firewall' => 2,
  'switch' => 3,
  'wlc' => 3,
  'wireless' => 4,
  'server' => 4,
  'printer' => 4,
  'phone' => 4,
  _ => 5, // pcs, laptops, tablets, smartphones, tvs
};

/// The painted node box. The layout has to know it, because a node is a
/// *centre* point: clamping the centre to 24px from an edge on a canvas whose
/// boxes are 88px wide pushes half of one off the canvas, and two nodes
/// clamped to the same 24px land exactly on top of each other.
const double kNodeWidth = 88;
const double kNodeHeight = 34;

/// Minimum clear space between two node boxes on the same row.
const double kNodeGap = 24;

/// The narrowest row share a layer is given. A server row is pushed to the
/// right and only gets this fraction of the width, so the minimum canvas has
/// to be sized against it or a server row cannot fit its own boxes.
const double _serverRowShare = 0.55;

/// The smallest canvas that can hold [nodes] with no two boxes touching.
///
/// This is a real floor, not a hint: the caller may hand a phone-sized canvas
/// to a plan with two dozen devices, and laying that out in the space given
/// produces a pile of overlapping rectangles that reads as one smeared blob.
Size topologyMinSize(List<NetNode> nodes) {
  final perLayer = <int, int>{};
  for (final n in nodes) {
    perLayer.update(_layerOf(n.type), (c) => c + 1, ifAbsent: () => 1);
  }
  if (perLayer.isEmpty) return Size.zero;
  final widest = perLayer.values.fold<int>(1, (a, b) => a > b ? a : b);
  final rows = perLayer.length;
  final wide = widest * kNodeWidth + (widest - 1) * kNodeGap;
  return Size(wide / _serverRowShare, rows * (kNodeHeight + kNodeGap));
}

Map<String, Offset> computeAutoLayout(
  List<NetNode> nodes,
  NetworkIntent intent,
  Size size, {
  List<Offset> occupied = const [],
}) {
  if (nodes.isEmpty) return {};
  // group by layer, keep plan order within a layer
  final layers = <int, List<NetNode>>{};
  for (final n in nodes) {
    layers.putIfAbsent(_layerOf(n.type), () => []).add(n);
  }
  final sortedKeys = layers.keys.toList()..sort();

  // Never lay out into less room than the boxes need.
  final min = topologyMinSize(nodes);
  final w = math.max(size.width, min.width);
  final h = math.max(size.height, min.height);
  final halfW = kNodeWidth / 2;
  final halfH = kNodeHeight / 2;

  // horizontal centers per layer, servers keep to the right side
  final out = <String, Offset>{};
  final rowH = h / math.max(sortedKeys.length, 1);
  for (var li = 0; li < sortedKeys.length; li++) {
    final layerNodes = layers[sortedKeys[li]]!;
    final y = rowH * (li + 0.5);
    final isServerRow = sortedKeys[li] >= 4;
    // The width this row's boxes actually need. Widening to it is what stops
    // two boxes in one layer from overlapping when the canvas is narrow.
    final need =
        layerNodes.length * kNodeWidth + (layerNodes.length - 1) * kNodeGap;
    final rowW = math.max(isServerRow ? w * _serverRowShare : w * 0.9, need);
    final left = isServerRow ? math.max(0.0, w - rowW) : (w - rowW) / 2;
    for (var i = 0; i < layerNodes.length; i++) {
      final x = left + rowW * ((i + 0.5) / math.max(layerNodes.length, 1));
      out[layerNodes[i].name] = Offset(
        x.clamp(halfW, math.max(halfW, w - halfW)),
        y.clamp(halfH, math.max(halfH, h - halfH)),
      );
    }
  }
  // nudge away from occupied spots (drag layout may already sit there)
  for (final entry in out.entries.toList()) {
    var pos = entry.value;
    for (final other in occupied) {
      if ((other - pos).distance < 8) {
        pos += const Offset(12, 12);
      }
    }
    out[entry.key] = pos;
  }
  return out;
}

/// Color per VLAN (stable within a session; distinct hues per id).
///
/// The colour is a *secondary* cue: every node also carries its VLAN id as
/// text, so a plan still reads for a user who cannot tell blue from green, or
/// on a screen that renders them alike.
Color vlanColor(int vlan) {
  if (vlan <= 0) return const Color(0xFF78909C);
  final hue = (vlan * 47) % 360;
  return HSLColor.fromAHSL(1, hue.toDouble(), 0.55, 0.45).toColor();
}

/// The workspace palette. Packet Tracer's canvas is a pale green-cream sheet
/// with a dot grid, dark-ink devices and dark cables - and it looks the same
/// whatever theme the app around it uses, because it is a picture of a
/// desktop tool's workspace, not app chrome. Every canvas colour is therefore
/// fixed, never derived from [ColorScheme].
const Color kWorkspaceBackground = Color(0xFFF5F2E9);
const Color kWorkspaceDot = Color(0xFFDCD6C2);
const Color kWorkspaceInk = Color(0xFF37474F);
const Color kWorkspaceGlyphFill = Color(0xFFFDFCF8);
const Color kWorkspaceSerial = Color(0xFFC62828);
const Color kWorkspaceLabel = Color(0xFF263238);

/// The single colour source for every cable kind, keyed by the Packet
/// Tracer catalog id. Values follow the official Packet Tracer
/// connections table icons: console is the pale blue curve, copper
/// straight-through solid dark, crossover dark dashed, fiber (S and M)
/// orange, phone black dotted, coaxial the blue zigzag, serial DCE/DTE
/// red zigzags (DCE also carries the clock tick), octal green, IoE
/// olive, USB purple.
Color ptCableColor(String? cable) =>
    switch (PacketTracerCatalog.instance.cable(cable)?.id) {
      'console' => const Color(0xFF2FA8D8),
      'fiber' || 'fiber-single' => const Color(0xFFE8912A),
      'fiber-multi' => const Color(0xFFC96A16),
      'serial' || 'serial-dce' || 'serial-dte' => const Color(0xFFD32F2F),
      'phone' => kWorkspaceInk,
      'coaxial' => const Color(0xFF1E7FD9),
      'octal' => const Color(0xFF43A047),
      'ioe' => const Color(0xFF7D742A),
      'usb' => const Color(0xFF9463A7),
      _ => kWorkspaceInk,
    };

/// How one cable kind is stroked: width, optional dash pattern
/// (`[on, off]`, null = solid), the serial zigzag stroke Packet Tracer
/// draws for serial cables, and whether a serial clock tick is drawn at
/// the DCE end. The colour never lives here; it always comes from
/// [ptCableColor].
@immutable
class PtCableStyle {
  final String id;
  final Color color;
  final double width;
  final List<double>? dash;
  final bool zigzag;
  final bool serialClock;

  const PtCableStyle({
    required this.id,
    required this.color,
    required this.width,
    this.dash,
    this.zigzag = false,
    this.serialClock = false,
  });
}

/// The dash/width table, keyed by catalog cable id, following the Packet
/// Tracer connections toolbar: copper straight-through solid, crossover
/// black dashes, long fiber dashes (multi-mode adds a dot), phone dots,
/// dash-dot coax, and serial zigzags (DCE also carries the clock tick).
/// The patterns distinguish families without relying on hue.
@visibleForTesting
const Map<
  String,
  ({double width, List<double>? dash, bool zigzag, bool serialClock})
>
ptCableStyles = {
  'copper': (width: 1.8, dash: null, zigzag: false, serialClock: false),
  'copper-cross': (width: 1.4, dash: [4, 3], zigzag: false, serialClock: false),
  'console': (
    width: 1.2,
    dash: [2, 2, 2, 6],
    zigzag: false,
    serialClock: false,
  ),
  'fiber': (width: 1.7, dash: [12, 5], zigzag: false, serialClock: false),
  'fiber-single': (
    width: 1.7,
    dash: [12, 5],
    zigzag: false,
    serialClock: false,
  ),
  'fiber-multi': (
    width: 1.7,
    dash: [12, 4, 2, 4],
    zigzag: false,
    serialClock: false,
  ),
  'serial': (width: 1.6, dash: null, zigzag: true, serialClock: true),
  'serial-dce': (width: 1.6, dash: null, zigzag: true, serialClock: true),
  'serial-dte': (width: 1.6, dash: null, zigzag: true, serialClock: false),
  'phone': (width: 1.4, dash: [1.6, 3], zigzag: false, serialClock: false),
  'coaxial': (
    width: 1.6,
    dash: [8, 3, 2, 3],
    zigzag: false,
    serialClock: false,
  ),
  'octal': (width: 1.3, dash: null, zigzag: false, serialClock: false),
  'ioe': (width: 1.3, dash: null, zigzag: false, serialClock: false),
  'usb': (width: 1.2, dash: null, zigzag: false, serialClock: false),
};

/// Resolves [cable] (a raw cable name, alias or catalog id) to its Packet
/// Tracer stroke: dash/width from [ptCableStyles], colour from
/// [ptCableColor] so the two can never disagree.
PtCableStyle ptCableStyle(String? cable) {
  final id = PacketTracerCatalog.instance.cable(cable)?.id ?? 'copper';
  final spec =
      ptCableStyles[id] ??
      (width: 1.4, dash: null, zigzag: false, serialClock: false);
  return PtCableStyle(
    id: id,
    color: ptCableColor(cable),
    width: spec.width,
    dash: spec.dash,
    zigzag: spec.zigzag,
    serialClock: spec.serialClock,
  );
}

/// The catalog id that governs one link's drawing. A link whose interfaces
/// are Serial ports ([NetLink.isSerial]) draws as serial even when no cable
/// kind was recorded, preserving a specific serial variant when one was.
String _effectiveCableId(NetLink link) {
  final catalogId = PacketTracerCatalog.instance.cable(link.cable)?.id;
  if (link.isSerial) {
    if (catalogId != null && catalogId.startsWith('serial')) return catalogId;
    return 'serial';
  }
  return catalogId ?? 'copper';
}

/// The elbow path Packet Tracer-style links are drawn along, between the
/// edges of the two device boxes. [a] and [b] are device-box centres; the
/// returned points start and end on the facing box edges
/// ([kNodeWidth] x [kNodeHeight]).
///
/// Routing: the dominant axis decides the exit sides. When the centres are
/// further apart horizontally than vertically the link leaves the facing
/// side, runs horizontally to the midpoint channel, vertically, then
/// horizontally in; when vertically dominant it is vertical-first. Joins
/// are rounded by the painter. Consecutive points therefore always share
/// an x or a y coordinate, except for very short links (centres under
/// ~40px apart) which stay a single straight segment between anchors.
///
/// [aEdgeOffset]/[bEdgeOffset] spread this link's plug along the device
/// edge instead of stacking every cable on the edge midpoint;
/// [laneOffset] shifts the shared midpoint channel so parallel runs do
/// not draw exactly on top of each other. All default to the original
/// single-lane geometry.
@visibleForTesting
List<Offset> ptLinkPath(
  Offset a,
  Offset b, {
  double aEdgeOffset = 0,
  double bEdgeOffset = 0,
  double laneOffset = 0,
}) {
  final dx = b.dx - a.dx;
  final dy = b.dy - a.dy;
  final horizontalDominant = dx.abs() >= dy.abs();

  Offset anchorFrom(
    Offset centre,
    double towardX,
    double towardY,
    double edgeOffset,
  ) => horizontalDominant
      ? Offset(
          centre.dx + (towardX >= 0 ? kNodeWidth / 2 : -kNodeWidth / 2),
          centre.dy + edgeOffset,
        )
      : Offset(
          centre.dx + edgeOffset,
          centre.dy + (towardY >= 0 ? kNodeHeight / 2 : -kNodeHeight / 2),
        );

  final start = anchorFrom(a, dx, dy, aEdgeOffset);
  final end = anchorFrom(b, -dx, -dy, bEdgeOffset);

  if (math.sqrt(dx * dx + dy * dy) < 40) return [start, end];

  if (horizontalDominant) {
    if (start.dy == end.dy) return [start, end];
    final midX = (start.dx + end.dx) / 2 + laneOffset;
    return _withoutConsecutiveDuplicates([
      start,
      Offset(midX, start.dy),
      Offset(midX, end.dy),
      end,
    ]);
  }
  if (start.dx == end.dx) return [start, end];
  final midY = (start.dy + end.dy) / 2 + laneOffset;
  return _withoutConsecutiveDuplicates([
    start,
    Offset(start.dx, midY),
    Offset(end.dx, midY),
    end,
  ]);
}

List<Offset> _withoutConsecutiveDuplicates(List<Offset> points) {
  final out = <Offset>[];
  for (final point in points) {
    if (out.isEmpty || out.last != point) out.add(point);
  }
  return out;
}

double _pathLength(List<Offset> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += (points[i] - points[i - 1]).distance;
  }
  return total;
}

/// The point [distance] along [points] and the unit direction of travel
/// there, for placing interface labels on the elbow rather than beside the
/// old diagonal.
({Offset point, Offset unit}) _pointAlongPath(
  List<Offset> points,
  double distance,
) {
  var travelled = 0.0;
  for (var i = 1; i < points.length; i++) {
    final segment = points[i] - points[i - 1];
    final length = segment.distance;
    if (length == 0) continue;
    if (travelled + length >= distance) {
      final unit = segment / length;
      return (point: points[i - 1] + unit * (distance - travelled), unit: unit);
    }
    travelled += length;
  }
  final last = points.last;
  final previous = points.length > 1 ? points[points.length - 2] : last;
  final delta = last - previous;
  final length = delta.distance;
  return (point: last, unit: length == 0 ? Offset.zero : delta / length);
}

/// The Packet Tracer-style glyph a device type renders as. One kind per
/// classic shape: the Cisco router circle, the switch rectangle, the CRT
/// monitor, the server tower, the brick wall, the cloud, the antennas.
enum PtGlyphKind {
  router,
  switchGlyph,
  pc,
  server,
  firewall,
  cloud,
  wirelessAp,
  wirelessRouter,
  laptop,
  printer,
  phone,
  hub,
  box,
}

/// Maps a plan's device type onto its workspace glyph. Unknown types fall
/// back to a plain labelled box, the same shape they always drew.
PtGlyphKind ptGlyphKind(String type) => switch (type.trim().toLowerCase()) {
  'router' => PtGlyphKind.router,
  'switch' || 'multilayer switch' => PtGlyphKind.switchGlyph,
  'hub' || 'bridge' => PtGlyphKind.hub,
  'pc' => PtGlyphKind.pc,
  'laptop' || 'tablet' => PtGlyphKind.laptop,
  'printer' => PtGlyphKind.printer,
  'phone' ||
  'ip phone' ||
  'ip-phone' ||
  'voip phone' ||
  'analog phone' ||
  'desk phone' => PtGlyphKind.phone,
  'server' => PtGlyphKind.server,
  'firewall' => PtGlyphKind.firewall,
  'cloud' => PtGlyphKind.cloud,
  'wireless' ||
  'accesspoint' ||
  'wireless access point' ||
  'wlc' => PtGlyphKind.wirelessAp,
  'wireless-router' => PtGlyphKind.wirelessRouter,
  _ => PtGlyphKind.box,
};

/// One link end's expected state, the way Packet Tracer's link lights read:
/// green dot (up), red triangle (down), orange diamond (STP alternate/
/// blocking), or no claim (unknown - a switch access port with no IP is
/// normal Layer-2, a PC may be on DHCP).
enum PtLinkEndState { up, down, blocked, unknown }

final RegExp _nonAlphaNumRe = RegExp(r'[^a-z0-9]');

/// Canonical short form for interface matching (`GigabitEthernet0/1`,
/// `Gi0/1` and `gigabitethernet0/1` are the same port): lowercase, common
/// IOS prefixes shortened, punctuation dropped.
String ptCanonIface(String raw) {
  var s = raw.trim().toLowerCase().replaceAll(' ', '');
  const prefixes = {
    'tengigabitethernet': 'te',
    'gigabitethernet': 'gi',
    'fastethernet': 'fa',
    'ethernet': 'eth',
    'serial': 'se',
    'loopback': 'lo',
    'port-channel': 'po',
  };
  for (final e in prefixes.entries) {
    if (s.startsWith(e.key)) {
      s = e.value + s.substring(e.key.length);
      break;
    }
  }
  return s.replaceAll(_nonAlphaNumRe, '');
}

/// Pre-indexed link-end state lookup used inside [TopologyDiagramPainter.paint]
/// so resolving hundreds of link ends stays O(1) without allocating regexes.
class _LinkStateLookup {
  final Map<String, String> nodeTypes;
  final Set<(String, String)> addressed;
  final Set<(String, String)> down;
  final Map<(String, String), StpPortRole> stp;
  final Map<(String, String), OspfAdjacency> ospf;
  final Set<String> poweredOffNodes;

  _LinkStateLookup({
    required NetworkIntent intent,
    required Set<(String, String)> downIfaces,
    required this.poweredOffNodes,
    required Map<(String, String), StpPortRole> stpRoles,
    required Map<(String, String), OspfAdjacency> ospfAdjacency,
  }) : nodeTypes = {for (final n in intent.nodes) n.name: n.type.toLowerCase()},
       addressed = {
         for (final a in intent.addressing)
           if (a.ipCidr.trim().isNotEmpty) (a.node, ptCanonIface(a.iface)),
       },
       down = {for (final e in downIfaces) (e.$1, ptCanonIface(e.$2))},
       stp = {
         for (final e in stpRoles.entries)
           (e.key.$1, ptCanonIface(e.key.$2)): e.value,
       },
       ospf = {
         for (final e in ospfAdjacency.entries)
           (e.key.$1, ptCanonIface(e.key.$2)): e.value,
       };

  PtLinkEndState stateFor(NetLink link, bool isA) {
    final nodeName = isA ? link.a : link.b;
    if (poweredOffNodes.contains(nodeName)) return PtLinkEndState.down;
    final canon = ptCanonIface(isA ? link.aIf : link.bIf);
    final key = (nodeName, canon);
    if (down.contains(key)) return PtLinkEndState.down;
    if (stp[key] == StpPortRole.alternate) return PtLinkEndState.blocked;
    if (ospf[key] == OspfAdjacency.down) return PtLinkEndState.down;
    if (addressed.contains(key)) return PtLinkEndState.up;
    return switch (nodeTypes[nodeName] ?? '') {
      'router' || 'firewall' || 'wireless-router' => PtLinkEndState.down,
      _ => PtLinkEndState.unknown,
    };
  }
}

/// Expected state of one end of [link] in [intent].
///
/// [downIfaces] carries observed shutdown interfaces as `(node, iface)`
/// pairs (the .pkt viewer computes them from the decoded file; a plan has
/// no shutdown concept, so preview passes none). Rules, deliberately
/// conservative: a router/firewall end with no planned address cannot
/// forward (down); an addressed end is up; anything else makes no claim.
PtLinkEndState ptLinkEndState({
  required NetworkIntent intent,
  required NetLink link,
  required bool isA,
  Set<(String, String)> downIfaces = const {},
  Set<String> poweredOffNodes = const {},
  Map<(String, String), StpPortRole> stpRoles = const {},
  Map<(String, String), OspfAdjacency> ospfAdjacency = const {},
}) {
  final nodeName = isA ? link.a : link.b;
  final ifaceRaw = isA ? link.aIf : link.bIf;
  final canon = ptCanonIface(ifaceRaw);
  if (poweredOffNodes.contains(nodeName)) return PtLinkEndState.down;
  if (downIfaces.any((e) => e.$1 == nodeName && ptCanonIface(e.$2) == canon)) {
    return PtLinkEndState.down;
  }
  final stp =
      stpRoles[(nodeName, ifaceRaw)] ??
      stpRoles.entries
          .where((e) => e.key.$1 == nodeName && ptCanonIface(e.key.$2) == canon)
          .map((e) => e.value)
          .firstOrNull;
  if (stp == StpPortRole.alternate) return PtLinkEndState.blocked;
  final ospf =
      ospfAdjacency[(nodeName, ifaceRaw)] ??
      ospfAdjacency.entries
          .where((e) => e.key.$1 == nodeName && ptCanonIface(e.key.$2) == canon)
          .map((e) => e.value)
          .firstOrNull;
  if (ospf == OspfAdjacency.down) return PtLinkEndState.down;
  final node = intent.nodes.where((n) => n.name == nodeName).firstOrNull;
  final type = (node?.type ?? '').toLowerCase();
  final addressed = intent.addressing.any(
    (a) =>
        a.node == nodeName &&
        ptCanonIface(a.iface) == canon &&
        a.ipCidr.trim().isNotEmpty,
  );
  if (addressed) return PtLinkEndState.up;
  return switch (type) {
    'router' || 'firewall' || 'wireless-router' => PtLinkEndState.down,
    _ => PtLinkEndState.unknown,
  };
}

/// Wireless associations the painter draws as dashed arcs: each wireless
/// client associates with its nearest access point within 420 layout
/// units. Heuristic by design - the plan model carries no per-client SSID
/// binding, so nearest-AP is the documented approximation (Packet Tracer's
/// own association is by configured SSID, which plans here do not model).
@visibleForTesting
List<(String ap, String client)> ptWirelessAssociations(
  NetworkIntent intent,
  Map<String, Offset> positions,
) {
  final aps = [
    for (final n in intent.nodes)
      if (positions.containsKey(n.name) &&
          (ptGlyphKind(n.type) == PtGlyphKind.wirelessAp ||
              ptGlyphKind(n.type) == PtGlyphKind.wirelessRouter))
        n.name,
  ];
  if (aps.isEmpty) return const [];
  const clientTypes = {
    'pc',
    'laptop',
    'phone',
    'tablet',
    'printer',
    'smartphone',
  };
  final modeled = RadioPlan.estimate(intent, positions);
  final out = <(String, String)>[];
  for (final n in intent.nodes) {
    if (modeled.containsKey(n.name)) {
      final signal = modeled[n.name];
      if (signal != null) out.add((signal.ap, n.name));
      continue;
    }
    if (!clientTypes.contains(n.type.toLowerCase())) continue;
    final p = positions[n.name];
    if (p == null) continue;
    String? best;
    var bestDistance = 420.0;
    for (final ap in aps) {
      final d = (positions[ap]! - p).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = ap;
      }
    }
    if (best != null) out.add((best, n.name));
  }
  return out;
}

/// Paints one Packet Tracer-style device glyph inside a box.
///
/// The glyphs are drawn parametrically from the box they are given, so the
/// same painter serves the full-size canvas, the zoomed view and the
/// scaled-down thumbnail.
/// Shared identity accents for the canvas and the placement tray.
Color ptGlyphSurface(PtGlyphKind kind) => switch (kind) {
  PtGlyphKind.router => const Color(0xFF94C5EC),
  PtGlyphKind.switchGlyph || PtGlyphKind.hub => const Color(0xFF93D6C9),
  PtGlyphKind.wirelessAp ||
  PtGlyphKind.wirelessRouter => const Color(0xFFC9B9F1),
  PtGlyphKind.server => const Color(0xFFA4BFE0),
  PtGlyphKind.firewall => const Color(0xFFEDB695),
  PtGlyphKind.pc || PtGlyphKind.laptop => const Color(0xFFD5E3EF),
  _ => kWorkspaceGlyphFill,
};

class PtGlyphPainter extends CustomPainter {
  final PtGlyphKind kind;
  final Color stroke;
  final Color fill;
  final double strokeWidth;

  const PtGlyphPainter({
    required this.kind,
    this.stroke = kWorkspaceInk,
    this.fill = kWorkspaceGlyphFill,
    this.strokeWidth = 1.4,
  });

  static void paintGlyph(
    Canvas canvas,
    PtGlyphKind kind,
    Rect box, {
    required Color stroke,
    required Color fill,
    double strokeWidth = 1.4,
  }) {
    if (box.width <= 2 || box.height <= 2) return;
    // A soft contact shadow under the body makes every glyph read as an
    // object lying on the workspace sheet rather than a flat sticker.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(box.center.dx, box.bottom - box.height * 0.04),
        width: box.width * 0.92,
        height: math.max(3, box.height * 0.16),
      ),
      Paint()..color = const Color(0x1F1B3A4B),
    );
    final ink = _GlyphInk(stroke, fill, strokeWidth, box: box);
    switch (kind) {
      case PtGlyphKind.router:
        _router(canvas, box, ink);
      case PtGlyphKind.switchGlyph:
        _switch(canvas, box, ink);
      case PtGlyphKind.pc:
        _pc(canvas, box, ink);
      case PtGlyphKind.server:
        _server(canvas, box, ink);
      case PtGlyphKind.firewall:
        _firewall(canvas, box, ink);
      case PtGlyphKind.cloud:
        _cloud(canvas, box, ink);
      case PtGlyphKind.wirelessAp:
        _wirelessAp(canvas, box, ink);
      case PtGlyphKind.wirelessRouter:
        _wirelessRouter(canvas, box, ink);
      case PtGlyphKind.laptop:
        _laptop(canvas, box, ink);
      case PtGlyphKind.printer:
        _printer(canvas, box, ink);
      case PtGlyphKind.phone:
        _phone(canvas, box, ink);
      case PtGlyphKind.hub:
        _hub(canvas, box, ink);
      case PtGlyphKind.box:
        _box(canvas, box, ink);
    }
  }

  @override
  void paint(Canvas canvas, Size size) => paintGlyph(
    canvas,
    kind,
    Offset.zero & size,
    stroke: stroke,
    fill: fill,
    strokeWidth: strokeWidth,
  );

  @override
  bool shouldRepaint(covariant PtGlyphPainter old) =>
      old.kind != kind ||
      old.stroke != stroke ||
      old.fill != fill ||
      old.strokeWidth != strokeWidth;

  // -- the glyphs ----------------------------------------------------------

  /// Router: the iconic Cisco symbol - a circle with four arrowheads
  /// pointing N/E/S/W.
  static void _router(Canvas canvas, Rect box, _GlyphInk ink) {
    final top = Rect.fromLTWH(box.left, box.top, box.width, box.height * 0.70);
    final body = Path()
      ..moveTo(box.left, top.center.dy)
      ..lineTo(box.left, box.bottom - top.height / 2)
      ..arcTo(
        Rect.fromLTWH(box.left, box.bottom - top.height, box.width, top.height),
        math.pi,
        -math.pi,
        false,
      )
      ..lineTo(box.right, top.center.dy)
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF538AA9));
    canvas.drawPath(body, ink.stroke);
    canvas.drawOval(top, ink.fill);
    canvas.drawOval(top, ink.stroke);
    final centre = top.center;
    final white = Paint()..color = const Color(0xFFF8FCFF);
    final line = Paint()
      ..color = white.color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    for (final direction in const [
      Offset(-1, -0.5),
      Offset(1, -0.5),
      Offset(-1, 0.5),
      Offset(1, 0.5),
    ]) {
      _arrow(
        canvas,
        centre + direction * 2,
        centre + direction * 14,
        line,
        white,
        head: 4,
      );
    }
  }

  /// A shallow switch chassis with a front row of Ethernet ports.
  static void _switch(Canvas canvas, Rect box, _GlyphInk ink) {
    final top = Path()
      ..moveTo(box.left + 5, box.top + 4)
      ..lineTo(box.right, box.top + 4)
      ..lineTo(box.right - 5, box.bottom - 10)
      ..lineTo(box.left, box.bottom - 10)
      ..close();
    canvas.drawPath(top, ink.fill);
    canvas.drawPath(top, ink.stroke);
    final front = Rect.fromLTRB(
      box.left,
      box.bottom - 10,
      box.right - 5,
      box.bottom - 2,
    );
    canvas.drawRect(front, Paint()..color = const Color(0xFF538AA9));
    canvas.drawRect(front, ink.stroke);
    for (var i = 0; i < 8; i++) {
      canvas.drawRect(
        Rect.fromLTWH(front.left + 4 + i * 4.3, front.top + 2.5, 2.8, 3),
        ink.mark,
      );
    }
    final white = Paint()..color = Colors.white;
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.4;
    _arrow(
      canvas,
      box.center + const Offset(-12, -5),
      box.center + const Offset(10, -5),
      line,
      white,
      head: 3,
    );
    _arrow(
      canvas,
      box.center + const Offset(10, 1),
      box.center + const Offset(-12, 1),
      line,
      white,
      head: 3,
    );
  }

  /// PC and laptop: a small CRT monitor - screen, stand, base.
  static void _pc(Canvas canvas, Rect box, _GlyphInk ink) {
    final screen = Rect.fromLTWH(
      box.left + box.width * 0.10,
      box.top,
      box.width * 0.80,
      box.height * 0.60,
    );
    final rrect = RRect.fromRectAndRadius(
      screen,
      Radius.circular(screen.height * 0.12),
    );
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    canvas.drawRect(
      screen.deflate(3),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4F84AD), Color(0xFFB9E2EF)],
        ).createShader(screen),
    );
    final cx = box.center.dx;
    final neck = Rect.fromLTWH(
      cx - box.width * 0.07,
      screen.bottom,
      box.width * 0.14,
      box.height * 0.26,
    );
    canvas.drawRect(neck, ink.fill);
    canvas.drawRect(neck, ink.stroke);
    final base = Rect.fromLTWH(
      cx - box.width * 0.24,
      box.bottom - box.height * 0.14,
      box.width * 0.48,
      box.height * 0.14,
    );
    final baseRrect = RRect.fromRectAndRadius(
      base,
      Radius.circular(base.height * 0.4),
    );
    canvas.drawRRect(baseRrect, ink.fill);
    canvas.drawRRect(baseRrect, ink.stroke);
  }

  /// Server: a tower of stacked units with vent slots and an LED.
  static void _server(Canvas canvas, Rect box, _GlyphInk ink) {
    final tower = Rect.fromLTWH(
      box.center.dx - box.width * 0.28,
      box.top,
      box.width * 0.56,
      box.height,
    );
    final rrect = RRect.fromRectAndRadius(tower, const Radius.circular(2));
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    final unit = tower.height / 3;
    for (var i = 1; i < 3; i++) {
      final y = tower.top + unit * i;
      canvas.drawLine(
        Offset(tower.left, y),
        Offset(tower.right, y),
        ink.stroke,
      );
    }
    for (var i = 0; i < 3; i++) {
      final y = tower.top + unit * i + unit * 0.55;
      canvas.drawLine(
        Offset(tower.left + tower.width * 0.18, y),
        Offset(tower.left + tower.width * 0.66, y),
        ink.stroke,
      );
    }
    canvas.drawCircle(
      Offset(tower.right - tower.width * 0.16, tower.top + unit * 0.5),
      math.min(1.4, unit * 0.16),
      ink.mark,
    );
  }

  /// Firewall: a brick wall - courses with offset joints.
  static void _firewall(Canvas canvas, Rect box, _GlyphInk ink) {
    canvas.drawRect(box, ink.fill);
    canvas.drawRect(box, ink.stroke);
    final course = box.height / 3;
    for (var i = 1; i < 3; i++) {
      final y = box.top + course * i;
      canvas.drawLine(Offset(box.left, y), Offset(box.right, y), ink.stroke);
    }
    for (var i = 0; i < 3; i++) {
      final y0 = box.top + course * i;
      for (final f in i.isOdd ? const [0.25, 0.75] : const [0.5]) {
        final x = box.left + box.width * f;
        canvas.drawLine(Offset(x, y0), Offset(x, y0 + course), ink.stroke);
      }
    }
  }

  /// Cloud: a puffy three-lobed outline.
  static void _cloud(Canvas canvas, Rect box, _GlyphInk ink) {
    final l = box.left;
    final t = box.top;
    final w = box.width;
    final h = box.height;
    final path = Path()
      ..moveTo(l + w * 0.08, t + h * 0.88)
      ..cubicTo(
        l - w * 0.02,
        t + h * 0.52,
        l + w * 0.16,
        t + h * 0.26,
        l + w * 0.34,
        t + h * 0.38,
      )
      ..cubicTo(
        l + w * 0.38,
        t + h * 0.06,
        l + w * 0.72,
        t + h * 0.06,
        l + w * 0.76,
        t + h * 0.34,
      )
      ..cubicTo(
        l + w * 0.94,
        t + h * 0.30,
        l + w * 1.00,
        t + h * 0.58,
        l + w * 0.90,
        t + h * 0.88,
      )
      ..close();
    canvas.drawPath(path, ink.fill);
    canvas.drawPath(path, ink.stroke);
  }

  /// Wireless AP: a small unit with two arcs radiating upward.
  static void _wirelessAp(Canvas canvas, Rect box, _GlyphInk ink) {
    final unit = Rect.fromLTWH(
      box.center.dx - box.width * 0.26,
      box.bottom - box.height * 0.34,
      box.width * 0.52,
      box.height * 0.34,
    );
    final rrect = RRect.fromRectAndRadius(
      unit,
      Radius.circular(unit.height * 0.3),
    );
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    final cx = box.center.dx;
    canvas.drawCircle(
      Offset(cx, unit.center.dy),
      math.min(1.6, unit.height * 0.16),
      ink.mark,
    );
    // Arcs open upward: angles run clockwise from +x, and +y points DOWN.
    for (final f in const [0.30, 0.56]) {
      final arcRect = Rect.fromCircle(
        center: Offset(cx, unit.top),
        radius: math.min(box.width, box.height) * f,
      );
      canvas.drawArc(arcRect, math.pi, math.pi, false, ink.stroke);
    }
  }

  /// Wireless router: a wider unit with two antennas and a signal arc.
  static void _wirelessRouter(Canvas canvas, Rect box, _GlyphInk ink) {
    final body = Rect.fromLTWH(
      box.left + box.width * 0.14,
      box.top + box.height * 0.42,
      box.width * 0.72,
      box.height * 0.46,
    );
    final rrect = RRect.fromRectAndRadius(
      body,
      Radius.circular(body.height * 0.28),
    );
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    for (final f in const [0.28, 0.72]) {
      final x = box.left + box.width * f;
      canvas.drawLine(
        Offset(x, body.top),
        Offset(x, box.top + box.height * 0.10),
        ink.stroke,
      );
    }
    final arcRect = Rect.fromCircle(
      center: Offset(box.center.dx, body.top),
      radius: body.width * 0.26,
    );
    canvas.drawArc(arcRect, math.pi * 1.25, math.pi * 0.5, false, ink.stroke);
  }

  /// Laptop: a thin screen on a wide keyboard base - the open-lid slab
  /// Packet Tracer draws, distinct from the CRT PC.
  static void _laptop(Canvas canvas, Rect box, _GlyphInk ink) {
    final screen = Rect.fromLTWH(
      box.left + box.width * 0.16,
      box.top,
      box.width * 0.68,
      box.height * 0.62,
    );
    final rrect = RRect.fromRectAndRadius(screen, const Radius.circular(2));
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    canvas.drawRect(
      screen.deflate(3),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4F84AD), Color(0xFFB9E2EF)],
        ).createShader(screen),
    );
    final base = Path()
      ..moveTo(box.left + box.width * 0.06, box.bottom - box.height * 0.18)
      ..lineTo(box.right - box.width * 0.06, box.bottom - box.height * 0.18)
      ..lineTo(box.right, box.bottom)
      ..lineTo(box.left, box.bottom)
      ..close();
    canvas.drawPath(base, ink.fill);
    canvas.drawPath(base, ink.stroke);
  }

  /// Printer: a body with a sheet of paper sticking out of the top and an
  /// output slot across the front.
  static void _printer(Canvas canvas, Rect box, _GlyphInk ink) {
    final paper = Rect.fromLTWH(
      box.left + box.width * 0.22,
      box.top,
      box.width * 0.56,
      box.height * 0.42,
    );
    canvas.drawRect(paper, ink.fill);
    canvas.drawRect(paper, ink.stroke);
    final body = Rect.fromLTWH(
      box.left + box.width * 0.08,
      box.top + box.height * 0.34,
      box.width * 0.84,
      box.height * 0.66,
    );
    final rrect = RRect.fromRectAndRadius(body, const Radius.circular(3));
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    final slotTop = body.top + body.height * 0.42;
    canvas.drawLine(
      Offset(body.left + body.width * 0.14, slotTop),
      Offset(body.right - body.width * 0.14, slotTop),
      ink.stroke,
    );
    canvas.drawCircle(
      Offset(body.right - body.width * 0.14, body.top + body.height * 0.18),
      math.min(1.5, body.height * 0.08),
      ink.mark,
    );
  }

  /// Desk phone: handset resting across the top of a base with a small
  /// screen and keypad dots.
  static void _phone(Canvas canvas, Rect box, _GlyphInk ink) {
    final base = Rect.fromLTWH(
      box.left + box.width * 0.14,
      box.top + box.height * 0.36,
      box.width * 0.72,
      box.height * 0.64,
    );
    final rrect = RRect.fromRectAndRadius(base, const Radius.circular(4));
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    // Handset: a thick arc (the receiver bar) over two end blocks.
    final handsetTop = box.top + box.height * 0.06;
    final arc = Rect.fromLTWH(
      box.left + box.width * 0.10,
      handsetTop,
      box.width * 0.80,
      box.height * 0.52,
    );
    canvas.drawArc(arc, math.pi * 1.08, math.pi * 0.84, false, ink.stroke);
    for (final f in const [0.10, 0.90]) {
      final end = Rect.fromLTWH(
        box.left + box.width * f - box.width * 0.07,
        box.top + box.height * 0.24,
        box.width * 0.14,
        box.height * 0.20,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(end, const Radius.circular(3)),
        ink.fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(end, const Radius.circular(3)),
        ink.stroke,
      );
    }
    final screen = Rect.fromLTWH(
      base.left + base.width * 0.16,
      base.top + base.height * 0.14,
      base.width * 0.68,
      base.height * 0.22,
    );
    canvas.drawRect(screen, ink.stroke);
    for (var r = 0; r < 2; r++) {
      for (var c = 0; c < 3; c++) {
        canvas.drawCircle(
          Offset(
            base.left + base.width * (0.28 + c * 0.22),
            base.top + base.height * (0.52 + r * 0.22),
          ),
          math.min(1.3, base.width * 0.035),
          ink.mark,
        );
      }
    }
  }

  /// Hub/bridge: a plain flat chassis with a row of ports and LEDs - no
  /// switching arrows, because a hub only repeats.
  static void _hub(Canvas canvas, Rect box, _GlyphInk ink) {
    final body = Rect.fromLTWH(
      box.left + box.width * 0.06,
      box.top + box.height * 0.22,
      box.width * 0.88,
      box.height * 0.56,
    );
    final rrect = RRect.fromRectAndRadius(body, const Radius.circular(3));
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
    final front = Rect.fromLTWH(
      body.left,
      body.bottom - body.height * 0.34,
      body.width,
      body.height * 0.34,
    );
    canvas.drawRect(front, Paint()..color = const Color(0xFF538AA9));
    canvas.drawRect(front, ink.stroke);
    for (var i = 0; i < 6; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          front.left + 4 + i * (front.width - 8) / 6,
          front.top + 2.5,
          3,
          3,
        ),
        ink.mark,
      );
    }
    canvas.drawCircle(
      Offset(body.right - body.width * 0.10, body.top + body.height * 0.22),
      math.min(1.4, body.height * 0.09),
      ink.mark,
    );
  }

  /// Fallback for unknown types: a plain rounded box (the name under it does
  /// the labelling).
  static void _box(Canvas canvas, Rect box, _GlyphInk ink) {
    final rrect = RRect.fromRectAndRadius(
      box,
      Radius.circular(box.height * 0.22),
    );
    canvas.drawRRect(rrect, ink.fill);
    canvas.drawRRect(rrect, ink.stroke);
  }

  /// A shaft with a filled triangular arrowhead, the recurring mark inside
  /// the router and switch glyphs.
  static void _arrow(
    Canvas canvas,
    Offset from,
    Offset to,
    Paint linePaint,
    Paint headPaint, {
    required double head,
  }) {
    final d = to - from;
    final length = d.distance;
    if (length < 0.5 || head < 0.5) return;
    canvas.drawLine(from, to, linePaint);
    final dir = d / length;
    final side = Offset(-dir.dy, dir.dx) * (head * 0.55);
    final base = to - dir * head;
    canvas.drawPath(
      Path()
        ..moveTo(to.dx, to.dy)
        ..lineTo(base.dx + side.dx, base.dy + side.dy)
        ..lineTo(base.dx - side.dx, base.dy - side.dy)
        ..close(),
      headPaint,
    );
  }
}

/// The three paints a glyph needs: shape outlines, shape fills, and small
/// solid marks (arrowheads, LEDs) drawn in the outline colour.
class _GlyphInk {
  final Paint stroke;
  final Paint fill;
  final Paint mark;
  final double width;

  /// [box] is the glyph's own rectangle. When given, the body fill becomes
  /// a top-lit vertical gradient (lighter at the top, a shade darker at the
  /// base), which is what gives the flat Packet Tracer shapes their plastic
  /// look without changing any outline or position.
  _GlyphInk(Color strokeColor, Color fillColor, this.width, {Rect? box})
    : stroke = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
      fill = Paint()..color = fillColor,
      mark = Paint()..color = strokeColor {
    if (box != null && box.width > 0 && box.height > 0) {
      fill.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(fillColor, Colors.white, 0.42)!,
          fillColor,
          Color.lerp(fillColor, kWorkspaceInk, 0.12)!,
        ],
        stops: const [0, 0.55, 1],
      ).createShader(box);
    }
  }
}

final Map<
  (String, double, int, double, int, double),
  ({TextPainter fill, TextPainter halo})
>
_haloTextCache = {};
const int _haloTextCacheLimit = 512;

/// Paints [value] centred at [centre]: a white stroke pass underneath and the
/// coloured fill on top. The halo is what keeps a label readable where a link
/// or the workspace dot grid runs beneath it.
void drawHaloText(
  Canvas canvas,
  String value,
  Offset centre,
  double fontSize,
  Color color, {
  required double maxWidth,
  FontWeight fontWeight = FontWeight.w400,
  double haloWidth = 2.0,
}) {
  final key = (
    value,
    fontSize,
    color.toARGB32(),
    maxWidth,
    fontWeight.value,
    haloWidth,
  );
  var cached = _haloTextCache.remove(key);
  if (cached == null) {
    final base = TextStyle(
      fontFamily: 'Roboto',
      fontSize: fontSize,
      fontWeight: fontWeight,
    );
    final fill = TextPainter(
      text: TextSpan(
        text: value,
        style: base.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth);
    final halo = TextPainter(
      text: TextSpan(
        text: value,
        style: base.copyWith(
          foreground: Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = haloWidth,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth);
    cached = (fill: fill, halo: halo);
    if (_haloTextCache.length >= _haloTextCacheLimit) {
      final evicted = _haloTextCache.remove(_haloTextCache.keys.first);
      evicted?.fill.dispose();
      evicted?.halo.dispose();
    }
  }
  _haloTextCache[key] = cached;
  final at = centre - Offset(cached.fill.width / 2, cached.fill.height / 2);
  cached.halo.paint(canvas, at);
  cached.fill.paint(canvas, at);
}

/// Compute a deterministic VLAN id per node from its subnet (1..n by first
/// appearance in the addressing list; 0 = unassigned).
Map<String, int> vlanAssignments(NetworkIntent intent) {
  final subnets = <String, int>{};
  final firstAddress = <String, InterfaceAddr>{};
  for (final a in intent.addressing) {
    firstAddress.putIfAbsent(a.node, () => a);
    if (!a.ipCidr.contains('/')) continue;
    final p = a.ipCidr.split('.').take(3).join('.');
    subnets.putIfAbsent(p, () => subnets.length + 1);
  }
  final out = <String, int>{};
  for (final n in intent.nodes) {
    final addr = firstAddress[n.name]?.ipCidr ?? '';
    if (addr.isEmpty) {
      out[n.name] = 0;
      continue;
    }
    final p = addr.split('.').take(3).join('.');
    out[n.name] = subnets[p] ?? 0;
  }
  return out;
}

/// One background zone behind the devices: a translucent rounded rect with
/// a header label. Site zones are drawn first (larger, fainter), VLAN zones
/// on top of them.
@immutable
class PtTopologyZone {
  final Rect rect;
  final String label;
  final Color color;
  final bool isSite;

  const PtTopologyZone({
    required this.rect,
    required this.label,
    required this.color,
    required this.isSite,
  });
}

/// A small fixed palette cycled deterministically (by position in the
/// sorted group order) so neighbouring zones never share a colour.
const List<Color> _zonePalette = [
  Color(0xFF4C9AFF),
  Color(0xFF66BB6A),
  Color(0xFFFFA726),
  Color(0xFFAB47BC),
  Color(0xFF26A69A),
  Color(0xFFEF5350),
  Color(0xFF5C6BC0),
  Color(0xFF8D6E63),
];

/// The zones behind the drawing: one per site when the plan spans more than
/// one site, and one per VLAN with at least two placed devices.
///
/// A zone's rect wraps the member device boxes with room for the header
/// above and the device labels below. Groups of fewer than two placed
/// devices get no zone: a lone device has nothing to group.
@visibleForTesting
List<PtTopologyZone> ptTopologyZones(
  NetworkIntent intent,
  Map<String, Offset> positions, {
  Map<String, int>? vlanIds,
}) {
  Rect zoneRect(List<Offset> centres) {
    var minX = centres.first.dx;
    var maxX = centres.first.dx;
    var minY = centres.first.dy;
    var maxY = centres.first.dy;
    for (final centre in centres) {
      minX = math.min(minX, centre.dx);
      maxX = math.max(maxX, centre.dx);
      minY = math.min(minY, centre.dy);
      maxY = math.max(maxY, centre.dy);
    }
    return Rect.fromLTRB(
      minX - kNodeWidth / 2 - 16,
      minY - kNodeHeight / 2 - 28,
      maxX + kNodeWidth / 2 + 16,
      maxY + 50,
    );
  }

  final zones = <PtTopologyZone>[];

  // (b) Site zones first, so VLAN zones sit on top of them.
  final siteIds =
      intent.nodes
          .map((n) => n.siteId?.trim() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  if (siteIds.length > 1) {
    for (var i = 0; i < siteIds.length; i++) {
      final members = [
        for (final node in intent.nodes)
          if ((node.siteId?.trim() ?? '') == siteIds[i] &&
              positions[node.name] != null)
            positions[node.name]!,
      ];
      if (members.length < 2) continue;
      zones.add(
        PtTopologyZone(
          rect: zoneRect(members),
          label: siteIds[i],
          color: _zonePalette[i % _zonePalette.length],
          isSite: true,
        ),
      );
    }
  }

  // (a) VLAN zones, grouped by the resolved vlan id (> 0 only).
  final vlans = vlanIds ?? vlanAssignments(intent);
  final byVlan = <int, List<String>>{};
  for (final node in intent.nodes) {
    final vlan = vlans[node.name] ?? 0;
    if (vlan <= 0 || positions[node.name] == null) continue;
    byVlan.putIfAbsent(vlan, () => []).add(node.name);
  }
  final addressingByNode = <String, List<InterfaceAddr>>{};
  for (final addr in intent.addressing) {
    addressingByNode.putIfAbsent(addr.node, () => []).add(addr);
  }
  final vlanIdsSorted = byVlan.keys.toList()..sort();
  for (var i = 0; i < vlanIdsSorted.length; i++) {
    final vlan = vlanIdsSorted[i];
    final members = byVlan[vlan]!;
    if (members.length < 2) continue;
    final subnet = _vlanSubnetText(vlan, members, addressingByNode);
    zones.add(
      PtTopologyZone(
        rect: zoneRect([for (final name in members) positions[name]!]),
        label: subnet == null ? 'VLAN $vlan' : 'VLAN $vlan · $subnet',
        color: _zonePalette[i % _zonePalette.length],
        isSite: false,
      ),
    );
  }
  return zones;
}

/// `192.168.<vlan>.0/24` when every addressed member sits in exactly that
/// /24 and at least one member is addressed; null otherwise, so a header
/// never claims a subnet the addressing does not unambiguously support.
String? _vlanSubnetText(
  int vlan,
  List<String> memberNames,
  Map<String, List<InterfaceAddr>> addressingByNode,
) {
  String? found;
  for (final name in memberNames) {
    for (final addr in addressingByNode[name] ?? const <InterfaceAddr>[]) {
      final parts = addr.ipCidr.trim().split('/');
      if (parts.length != 2 || parts[1] != '24') return null;
      final octets = parts[0].split('.');
      if (octets.length != 4) return null;
      final parsed = [for (final octet in octets) int.tryParse(octet)];
      if (parsed.any((value) => value == null)) return null;
      if (parsed[0] != 192 || parsed[1] != 168 || parsed[2] != vlan) {
        return null;
      }
      final text = '192.168.$vlan.0/24';
      if (found != null && found != text) return null;
      found = text;
    }
  }
  return found;
}

/// Interactive plan canvas: drag nodes, tap for a detail sheet.
class TopologyCanvas extends StatefulWidget {
  final NetworkIntent intent;
  final Map<String, Offset?>? layout;
  final ValueChanged<Map<String, Offset>>? onLayoutChanged;
  final ValueChanged<String>? onNodeTap;
  final ValueChanged<Map<String, Offset>>? onNodesMoved;
  final void Function(NetLink? link, Offset position)? onWorkspaceTap;
  final Set<String>? draggableNodes;
  final Set<(String, String)> highlightedLinks;
  final double workspaceMargin;
  final Map<String, List<String>>? nodeIssues;
  final bool allowNodeDrag;
  final String? selectedNode;
  final ({String name, int request})? focusRequest;
  final Set<String>? scopeNodes;
  final NetLink? focusedCable;
  final Set<String> selectedNodes;
  final List<String> traceNodes;
  final int? activeTraceIndex;
  final bool traceFailedAtActive;

  /// Observed-down interfaces as `(node, iface)` pairs (decoded .pkt
  /// shutdowns), for the link-state lights. Plans pass none.
  final Set<(String, String)> downIfaces;

  /// Protocol-derived realtime state (see protocol_state.dart): powered-off
  /// devices (all their link ends read down), STP port roles (alternate
  /// ports read blocked), and OSPF adjacency (down reads down).
  final Set<String> poweredOffNodes;
  final Map<(String, String), StpPortRole> stpRoles;
  final Map<(String, String), OspfAdjacency> ospfAdjacency;

  /// The simulated packet's current hop and 0..1 progress along it, drawn
  /// as an envelope travelling the cable. Null hides it.
  final ({String a, String b})? packetLink;
  final double? packetProgress;

  /// Optional reactive source for packet animation so 20fps envelope ticks
  /// repaint only the packet overlay without rebuilding the screen or canvas.
  final ValueListenable<({({String a, String b})? link, double? progress})>?
  packetListenable;

  /// Free-text notes pinned to the workspace, in plan layout coordinates.
  /// Packet Tracer's Draw Note tool; persisted by the preview screen as
  /// `pt-note:` entries in the plan's notes.
  final List<({String text, Offset pos})> canvasNotes;

  /// Labelled rectangles around device groups, in plan layout coordinates
  /// (Packet Tracer's rectangle tool). Persisted as `pt-rect:` notes.
  final List<({Rect rect, String label})> canvasRects;

  /// A palette device (data `device:<type>`) dropped on the workspace:
  /// type key + layout position to place it at.
  final void Function(String deviceType, Offset layoutPosition)?
  onDeviceDropped;

  /// A palette cable (data `cable:<id>`) dropped onto a device node.
  final void Function(String cableId, String nodeName)? onCableDroppedOnNode;

  /// A specific catalog model (data `model:<model>`) dropped on the
  /// workspace - palette v2's model-level drag-and-drop.
  final void Function(String model, Offset layoutPosition)? onModelDropped;

  /// Round dragged devices to the workspace dot grid.
  final bool snapToGrid;
  final double gridSize;

  /// Drag on empty workspace to lasso a group instead of panning the view.
  final bool marqueeSelection;
  final ValueChanged<Set<String>>? onMarqueeSelected;

  /// Show align/distribute/snap buttons for [selectedNodes] while editing.
  final bool showLayoutTools;

  /// Draw device names and the dot grid. Turning both off is a clean
  /// presentation view of the drawing.
  final bool showLabels;
  final bool showGrid;

  /// The cable/VLAN key strip under the sheet. The immersive workspace
  /// hides it to give the sheet the height.
  final bool showLegend;

  /// Secondary (right) click on a device, for a Packet Tracer-style menu.
  final void Function(String name, Offset globalPosition)? onNodeSecondaryTap;
  final ValueChanged<Map<String, Offset>>? onWorkspacePositions;

  final bool allowPngDownload;

  const TopologyCanvas({
    this.allowPngDownload = false,
    super.key,
    required this.intent,
    this.layout,
    this.onLayoutChanged,
    this.onNodeTap,
    this.focusRequest,
    this.scopeNodes,
    this.focusedCable,
    this.onWorkspacePositions,
    this.onNodesMoved,
    this.onWorkspaceTap,
    this.draggableNodes,
    this.highlightedLinks = const {},
    this.workspaceMargin = 0,
    this.nodeIssues,
    this.allowNodeDrag = true,
    this.selectedNode,
    this.selectedNodes = const <String>{},
    this.traceNodes = const <String>[],
    this.activeTraceIndex,
    this.traceFailedAtActive = false,
    this.downIfaces = const {},
    this.poweredOffNodes = const {},
    this.stpRoles = const {},
    this.ospfAdjacency = const {},
    this.packetLink,
    this.packetProgress,
    this.packetListenable,
    this.canvasNotes = const [],
    this.canvasRects = const [],
    this.onDeviceDropped,
    this.onCableDroppedOnNode,
    this.onModelDropped,
    this.snapToGrid = false,
    this.gridSize = 24,
    this.marqueeSelection = false,
    this.onMarqueeSelected,
    this.showLayoutTools = false,
    this.showLabels = true,
    this.showGrid = true,
    this.showLegend = true,
    this.onNodeSecondaryTap,
  });

  @override
  State<TopologyCanvas> createState() => _TopologyCanvasState();
}

class _TopologyCanvasState extends State<TopologyCanvas> {
  final _view = TransformationController();
  final _canvasKey = GlobalKey();
  final ValueNotifier<bool> _showIfaceLabels = ValueNotifier<bool>(true);
  final ValueNotifier<Rect?> _tileVisibleRect = ValueNotifier<Rect?>(null);
  Map<String, Offset> _positions = {};
  TopologyFrame? _frame;
  Size _lastSize = Size.zero;
  String? _dragging;
  Map<String, Offset>? _dragStart;
  Offset _dragPointer = Offset.zero;
  Offset _dragDistance = Offset.zero;
  NetworkIntent? _vlanIntent;
  Map<String, int> _cachedVlans = const {};
  NetworkIntent? _graphIntent;
  Map<String, Set<String>> _sites = {};
  String? _focusedSite;
  Map<String, NetNode> _cachedByName = const {};
  Map<String, Set<String>> _cachedPeers = const {};
  Map<String, Offset>? _displayedPositionsSrc;
  TopologyFrame? _displayedFrameSrc;
  Map<String, Offset> _cachedDisplayed = const {};
  Rect? _marquee;
  Offset? _marqueeStart;

  @override
  void initState() {
    super.initState();
    _view.addListener(_onViewChanged);
  }

  void _onViewChanged() {
    final show = _view.value.getMaxScaleOnAxis() >= 0.55;
    if (_showIfaceLabels.value != show) {
      _showIfaceLabels.value = show;
    }
    if (widget.intent.nodes.length > 150 && !_lastSize.isEmpty) {
      final next = _quantizedVisibleRect(_lastSize);
      if (_tileVisibleRect.value != next) {
        _tileVisibleRect.value = next;
      }
    }
  }

  Rect _quantizedVisibleRect(Size viewport) {
    final raw = Rect.fromPoints(
      _view.toScene(Offset.zero),
      _view.toScene(viewport.bottomRight(Offset.zero)),
    );
    const step = 600.0;
    final left = (raw.left / step).floor() * step - 300;
    final top = (raw.top / step).floor() * step - 300;
    final right = (raw.right / step).ceil() * step + 300;
    final bottom = (raw.bottom / step).ceil() * step + 300;
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Map<String, int> _vlansFor(NetworkIntent intent) {
    if (!identical(intent, _vlanIntent)) {
      _vlanIntent = intent;
      _cachedVlans = vlanAssignments(intent);
    }
    return _cachedVlans;
  }

  void _ensureGraphCaches(NetworkIntent intent) {
    if (identical(intent, _graphIntent)) return;
    _graphIntent = intent;
    _cachedByName = {for (final n in intent.nodes) n.name: n};
    _sites = {};
    for (final node in intent.nodes) {
      final site = node.siteId;
      if (site != null && site.trim().isNotEmpty) {
        (_sites[site] ??= <String>{}).add(node.name);
      }
    }
    if (!_sites.containsKey(_focusedSite)) _focusedSite = null;
    final peers = <String, Set<String>>{};
    for (final link in intent.links) {
      peers.putIfAbsent(link.a, () => <String>{}).add(link.b);
      peers.putIfAbsent(link.b, () => <String>{}).add(link.a);
    }
    _cachedPeers = peers;
  }

  Map<String, Offset> _displayedFor(TopologyFrame frame) {
    if (identical(_displayedPositionsSrc, _positions) &&
        identical(_displayedFrameSrc, frame)) {
      return _cachedDisplayed;
    }
    _displayedPositionsSrc = _positions;
    _displayedFrameSrc = frame;
    _cachedDisplayed = {
      for (final e in _positions.entries) e.key: e.value - frame.origin,
    };
    return _cachedDisplayed;
  }

  @override
  void dispose() {
    _view.removeListener(_onViewChanged);
    _view.dispose();
    _showIfaceLabels.dispose();
    _tileVisibleRect.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TopologyCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest) {
      _focusedSite = null;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusRequestedDevice(),
      );
    }
    if (_focusedSite != null &&
        (!listEquals(widget.traceNodes, oldWidget.traceNodes) ||
            widget.focusedCable != oldWidget.focusedCable ||
            !setEquals(widget.highlightedLinks, oldWidget.highlightedLinks))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focusedSite != null && _frame != null) _fit(_lastSize);
      });
    }
    if (oldWidget.intent != widget.intent ||
        oldWidget.layout != widget.layout ||
        oldWidget.workspaceMargin != widget.workspaceMargin) {
      // A parent echoing a drag must not reset the user's pan or zoom.
      final supplied = widget.layout ?? widget.intent.layout;
      final isDragEcho =
          supplied.length == _positions.length &&
          supplied.entries.every((e) => _positions[e.key] == e.value);
      if (!isDragEcho ||
          oldWidget.intent != widget.intent ||
          oldWidget.workspaceMargin != widget.workspaceMargin) {
        _frame = null;
      }
    }
  }

  void _focusRequestedDevice() {
    if (!mounted) return;
    final request = widget.focusRequest;
    final frame = _frame;
    if (request == null || frame == null || _lastSize.isEmpty) return;
    final position = _positions[request.name];
    if (position == null) return;
    final point = position - frame.origin;
    final scale = _view.value.getMaxScaleOnAxis().clamp(0.8, 2.0);
    _view.value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(
        _lastSize.width / 2 - point.dx * scale,
        _lastSize.height / 2 - point.dy * scale,
        0,
      );
  }

  void _fit(Size viewport) {
    final frame = _frame!;
    final members = _sites[_focusedSite];
    final contextualNames = members == null
        ? null
        : <String>{
            ...members,
            ...widget.traceNodes,
            if (widget.focusedCable case final cable?) ...[cable.a, cable.b],
            for (final edge in widget.highlightedLinks) ...[edge.$1, edge.$2],
            if (widget.packetLink case final hop?) ...[hop.a, hop.b],
          };
    final focus = TopologyFrame.fromPositions(
      contextualNames == null
          ? _positions
          : {for (final name in contextualNames) name: ?_positions[name]},
    );
    final centre = focus.origin - frame.origin + focus.size.center(Offset.zero);
    // Keep a visible margin, and never shrink a large lab to a speck: below
    // 5% the device glyphs stop being readable, so the pan/zoom controls are
    // the better answer at that point.  This is a fit, not a shrink-to-fit at
    // any cost.
    const padding = 24.0;
    final availableWidth = math.max(viewport.width - padding * 2, 1.0);
    final availableHeight = math.max(viewport.height - padding * 2, 1.0);
    final scale = math
        .min(
          availableWidth / focus.size.width,
          availableHeight / focus.size.height,
        )
        .clamp(members == null ? 0.05 : 0.01, 1.5);
    _view.value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(
        viewport.width / 2 - centre.dx * scale,
        viewport.height / 2 - centre.dy * scale,
        0,
      );
  }

  void _overview(Size viewport) {
    if (_focusedSite != null) setState(() => _focusedSite = null);
    _fit(viewport);
  }

  Future<void> _chooseSite() async {
    final counts = {for (final e in _sites.entries) e.key: e.value.length};
    final allCount = widget.intent.nodes.length;
    final selection = await showDialog<({String? site})>(
      context: context,
      builder: (context) => _SiteNavigator(
        counts: counts,
        allCount: allCount,
        selected: _focusedSite,
      ),
    );
    if (!mounted || selection == null || _frame == null) return;
    final site = selection.site;
    if (site != null && !_sites.containsKey(site)) return;
    setState(() => _focusedSite = site);
    _fit(_lastSize);
  }

  bool _canDrag(String name) =>
      widget.allowNodeDrag && (widget.draggableNodes?.contains(name) ?? true);

  /// Turn the lasso rectangle into a selection. The rectangle is in viewport
  /// coordinates, so each device's scene position is transformed before the
  /// containment test. A press without a drag is a tap on a device instead,
  /// which keeps tap-to-select working while the lasso owns the pointer.
  void _finishMarquee(Map<String, Offset> displayed) {
    final rect = _marquee;
    final start = _marqueeStart;
    setState(() {
      _marquee = null;
      _marqueeStart = null;
    });
    if (rect == null) return;
    if (rect.width < 8 && rect.height < 8) {
      final name = _nodeAtViewport(displayed, start ?? rect.center);
      if (name != null) widget.onNodeTap?.call(name);
      return;
    }
    final selected = <String>{
      for (final entry in displayed.entries)
        if (rect.contains(MatrixUtils.transformPoint(_view.value, entry.value)))
          entry.key,
    };
    widget.onMarqueeSelected?.call(selected);
  }

  String? _nodeAtViewport(Map<String, Offset> displayed, Offset point) {
    for (final entry in displayed.entries) {
      final centre = MatrixUtils.transformPoint(_view.value, entry.value);
      if (Rect.fromCenter(
        center: centre,
        width: kNodeWidth,
        height: kNodeHeight,
      ).contains(point)) {
        return entry.key;
      }
    }
    return null;
  }

  void _applyLayoutTool(
    Map<String, Offset> Function(Map<String, Offset>) transform,
  ) {
    final next = transform(Map<String, Offset>.of(_positions));
    if (mapEquals(next, _positions)) return;
    setState(() => _positions = next);
    widget.onLayoutChanged?.call(Map<String, Offset>.of(next));
  }

  void _zoom(double factor, Size viewport) {
    final centre = viewport.center(Offset.zero);
    final scene = _view.toScene(centre);
    final scale = (_view.value.getMaxScaleOnAxis() * factor).clamp(0.01, 8.0);
    _view.value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(
        centre.dx - scene.dx * scale,
        centre.dy - scene.dy * scale,
        0,
      );
  }

  /// A palette item dropped on the workspace: devices land at the drop
  /// point, cables bind to the nearest device (within one glyph width).
  void _onPaletteDrop(DragTargetDetails<String> details) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final scene = _view.toScene(box.globalToLocal(details.offset));
    final origin = _frame?.origin ?? Offset.zero;
    final data = details.data;
    if (data.startsWith('model:')) {
      widget.onModelDropped?.call(
        data.substring('model:'.length),
        scene + origin,
      );
      return;
    }
    if (data.startsWith('device:')) {
      widget.onDeviceDropped?.call(
        data.substring('device:'.length),
        scene + origin,
      );
      return;
    }
    if (data.startsWith('cable:')) {
      String? nearest;
      var best = 1e9;
      for (final e in _positions.entries) {
        final d = (e.value - origin - scene).distance;
        if (d < best) {
          best = d;
          nearest = e.key;
        }
      }
      if (nearest != null && best <= 48) {
        widget.onCableDroppedOnNode?.call(
          data.substring('cable:'.length),
          nearest,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canvas = LayoutBuilder(builder: _canvas);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child:
              widget.onDeviceDropped == null &&
                  widget.onCableDroppedOnNode == null &&
                  widget.onModelDropped == null
              ? canvas
              : DragTarget<String>(
                  onAcceptWithDetails: _onPaletteDrop,
                  builder: (context, candidates, rejects) => canvas,
                ),
        ),
        if (widget.showLegend)
          TopologyLegend(
            vlans: _vlansFor(widget.intent),
            issues: widget.nodeIssues ?? const {},
            links: widget.intent.links,
            showStpEstimate: widget.stpRoles.values.contains(
              StpPortRole.alternate,
            ),
            showWirelessProximity: widget.intent.nodes.any(
              (n) =>
                  ptGlyphKind(n.type) == PtGlyphKind.wirelessAp ||
                  ptGlyphKind(n.type) == PtGlyphKind.wirelessRouter,
            ),
          ),
      ],
    );
  }

  Widget _canvas(BuildContext context, BoxConstraints constraints) {
    final viewport = Size(constraints.maxWidth, constraints.maxHeight);
    if (viewport.isEmpty) return const SizedBox.shrink();
    _ensureGraphCaches(widget.intent);
    if (_frame == null || _lastSize != viewport) {
      _positions = layoutPlan(
        widget.intent.copyWith(layout: widget.layout ?? widget.intent.layout),
        viewport,
      );
      _frame = TopologyFrame.fromPositions(
        _positions,
        extraMargin: widget.workspaceMargin,
        applyMinSheet: true,
      );
      _lastSize = viewport;
      _fit(viewport);
    }
    final frame = _frame!;
    final intent = widget.intent;
    final byName = _cachedByName;
    final vlans = _vlansFor(intent);
    final issues = widget.nodeIssues ?? const <String, List<String>>{};
    final peers = _cachedPeers;
    final displayed = _displayedFor(frame);
    widget.onWorkspacePositions?.call(_positions);
    var anchoredCount = <String, int>{};
    final shiftedNotes = [
      for (final raw in intent.notes)
        if (AnchoredTopologyNote.decode(raw) case final note?)
          if (note.attached(intent) && displayed[note.device] != null)
            (
              text: note.caption,
              pos:
                  displayed[note.device]! +
                  Offset(
                    40,
                    26 +
                        24.0 *
                            (anchoredCount.update(
                              note.device,
                              (n) => n + 1,
                              ifAbsent: () => 0,
                            )),
                  ),
            )
          else
            (
              text: note.orphaned().caption,
              pos: note.last + const Offset(40, 26) - frame.origin,
            ),
      for (final n in widget.canvasNotes)
        (text: n.text, pos: n.pos - frame.origin),
    ];
    final shiftedRects = [
      for (final r in widget.canvasRects)
        (rect: r.rect.shift(-frame.origin), label: r.label),
    ];
    final largeTopology = intent.nodes.length > 150;
    if (largeTopology && _tileVisibleRect.value == null) {
      _tileVisibleRect.value = _quantizedVisibleRect(viewport);
    }

    Widget buildDiagramPainter({
      Rect? visibleRect,
      required bool showIfaceLod,
    }) => RepaintBoundary(
      child: CustomPaint(
        painter: TopologyDiagramPainter(
          intent: intent,
          positions: displayed,
          issues: issues,
          dragging: _dragging,
          selected: widget.selectedNode,
          selectedNodes: widget.selectedNodes,
          scopeNodes: widget.scopeNodes,
          showWirelessProximity: widget.showLegend,
          focusedCable: widget.focusedCable,
          vlanIds: vlans,
          visibleRect: visibleRect,
          highlightedLinks: widget.highlightedLinks,
          traceNodes: widget.traceNodes,
          activeTraceIndex: widget.activeTraceIndex,
          traceFailedAtActive: widget.traceFailedAtActive,
          downIfaces: widget.downIfaces,
          poweredOffNodes: widget.poweredOffNodes,
          stpRoles: widget.showLegend ? widget.stpRoles : const {},
          ospfAdjacency: widget.ospfAdjacency,
          packetLink: widget.packetListenable == null
              ? widget.packetLink
              : null,
          packetProgress: widget.packetListenable == null
              ? widget.packetProgress
              : null,
          canvasNotes: shiftedNotes,
          canvasRects: shiftedRects,
          showLabels: widget.showLabels,
          showGrid: widget.showGrid,
          viewScale: showIfaceLod ? 1.0 : 0.4,
        ),
      ),
    );

    Widget buildNodeTargets({Rect? visibleRect}) => Stack(
      children: [
        for (final entry in displayed.entries)
          if (visibleRect == null ||
              Rect.fromCenter(
                center: entry.value,
                width: kNodeWidth + 24,
                height: kNodeHeight + 44,
              ).overlaps(visibleRect))
            Positioned(
              left: entry.value.dx - kNodeWidth / 2,
              top: entry.value.dy - kNodeHeight / 2,
              width: kNodeWidth,
              height: kNodeHeight + 28,
              child: _NodeTarget(
                label: _nodeLabel(
                  entry.key,
                  byName[entry.key],
                  vlans[entry.key] ?? 0,
                  peers[entry.key] ?? const <String>{},
                  issues[entry.key] ?? const [],
                ),
                onOpen: () {
                  final callback = widget.onNodeTap;
                  if (callback != null) {
                    callback(entry.key);
                  } else {
                    _showInspector(context, entry.key, byName[entry.key]);
                  }
                },
                onSecondaryTapDown: widget.onNodeSecondaryTap == null
                    ? null
                    : (details) => widget.onNodeSecondaryTap!(
                        entry.key,
                        details.globalPosition,
                      ),
                onLongPress: widget.onNodeSecondaryTap == null
                    ? null
                    : () {
                        final box = context.findRenderObject() as RenderBox?;
                        widget.onNodeSecondaryTap!(
                          entry.key,
                          box?.localToGlobal(entry.value) ?? entry.value,
                        );
                      },
                onPanStart: !_canDrag(entry.key)
                    ? null
                    : (d) {
                        _dragPointer = d.globalPosition;
                        _dragDistance = Offset.zero;
                        _dragStart = Map.of(_positions);
                        setState(() => _dragging = entry.key);
                      },
                onPanUpdate: !_canDrag(entry.key)
                    ? null
                    : (d) {
                        final delta =
                            (d.globalPosition - _dragPointer) /
                            _view.value.getMaxScaleOnAxis();
                        _dragPointer = d.globalPosition;
                        if (delta == Offset.zero) return;
                        _dragDistance += delta;
                        final moving = widget.selectedNodes.contains(entry.key)
                            ? widget.selectedNodes
                            : <String>{entry.key};
                        var moved = false;
                        for (final name in moving) {
                          if (!_canDrag(name)) {
                            continue;
                          }
                          final current = _dragStart?[name];
                          if (current == null) {
                            continue;
                          }
                          var point = current + _dragDistance;
                          if (widget.snapToGrid && widget.gridSize > 0) {
                            point = Offset(
                              (point.dx / widget.gridSize).round() *
                                  widget.gridSize,
                              (point.dy / widget.gridSize).round() *
                                  widget.gridSize,
                            );
                          }
                          final next = Offset(
                            point.dx.clamp(
                              frame.origin.dx + 44,
                              frame.origin.dx + frame.size.width - 44,
                            ),
                            point.dy.clamp(
                              frame.origin.dy + 24,
                              frame.origin.dy + frame.size.height - 48,
                            ),
                          );
                          if (_positions[name] != next) {
                            _positions[name] = next;
                            moved = true;
                          }
                        }
                        if (moved) {
                          setState(() => _displayedPositionsSrc = null);
                        }
                      },
                onPanEnd: !_canDrag(entry.key)
                    ? null
                    : (_) {
                        setState(() => _dragging = null);
                        final start = _dragStart;
                        _dragStart = null;
                        widget.onLayoutChanged?.call(Map.of(_positions));
                        if (start != null) {
                          widget.onNodesMoved?.call({
                            for (final entry in _positions.entries)
                              if (start[entry.key] != entry.value)
                                entry.key: entry.value,
                          });
                        }
                      },
                onPanCancel: !_canDrag(entry.key)
                    ? null
                    : () => setState(() {
                        _positions = _dragStart ?? _positions;
                        _displayedPositionsSrc = null;
                        _dragStart = null;
                        _dragging = null;
                      }),
              ),
            ),
      ],
    );

    return Semantics(
      key: _canvasKey,
      label: _summaryLabel(_positions, vlans, issues),
      container: true,
      child: ClipRect(
        child: ColoredBox(
          color: kWorkspaceBackground,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _view,
                  constrained: false,
                  panEnabled: !widget.marqueeSelection,
                  minScale: 0.01,
                  maxScale: 8,
                  boundaryMargin: const EdgeInsets.all(600),
                  child: SizedBox(
                    width: frame.size.width,
                    height: frame.size.height,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _showIfaceLabels,
                            builder: (context, showIfaceLod, _) {
                              if (!largeTopology) {
                                return buildDiagramPainter(
                                  visibleRect: null,
                                  showIfaceLod: showIfaceLod,
                                );
                              }
                              return ValueListenableBuilder<Rect?>(
                                valueListenable: _tileVisibleRect,
                                builder: (context, visible, _) =>
                                    buildDiagramPainter(
                                      visibleRect: visible,
                                      showIfaceLod: showIfaceLod,
                                    ),
                              );
                            },
                          ),
                        ),
                        if (widget.packetListenable != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: _PacketEnvelopePainter(
                                    intent: intent,
                                    positions: displayed,
                                    listenable: widget.packetListenable!,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (!widget.marqueeSelection &&
                            widget.onWorkspaceTap != null)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTapUp: (event) {
                                final tap = event.localPosition;
                                final scale = _view.value.getMaxScaleOnAxis();
                                NetLink? closest;
                                var distance = 13 / scale;
                                for (final link in intent.wiredLinks) {
                                  final a = displayed[link.a];
                                  final b = displayed[link.b];
                                  if (a == null || b == null || a == b) {
                                    continue;
                                  }
                                  // Hit-test the elbow the painter draws,
                                  // not the centre-to-centre diagonal.
                                  final path = ptLinkPath(a, b);
                                  for (var i = 0; i + 1 < path.length; i++) {
                                    final segmentStart = path[i];
                                    final segment = path[i + 1] - segmentStart;
                                    if (segment.distanceSquared == 0) {
                                      continue;
                                    }
                                    final delta = tap - segmentStart;
                                    final fraction =
                                        ((delta.dx * segment.dx +
                                                    delta.dy * segment.dy) /
                                                segment.distanceSquared)
                                            .clamp(0.0, 1.0);
                                    final candidate =
                                        (tap -
                                                segmentStart -
                                                segment * fraction)
                                            .distance;
                                    if (candidate < distance) {
                                      distance = candidate;
                                      closest = link;
                                    }
                                  }
                                }
                                widget.onWorkspaceTap!(
                                  closest,
                                  tap + frame.origin,
                                );
                              },
                            ),
                          ),
                        Positioned.fill(
                          child: largeTopology
                              ? ValueListenableBuilder<Rect?>(
                                  valueListenable: _tileVisibleRect,
                                  builder: (context, visible, _) =>
                                      buildNodeTargets(visibleRect: visible),
                                )
                              : buildNodeTargets(visibleRect: null),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.allowPngDownload && displayed.isNotEmpty)
                Positioned(
                  right: 8,
                  bottom: 54,
                  child: _DiagramDownloadButton(
                    intent: intent,
                    positions: displayed,
                    notes: shiftedNotes,
                    rects: shiftedRects,
                  ),
                ),
              if (widget.marqueeSelection)
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) {
                      _marqueeStart = event.localPosition;
                      setState(
                        () => _marquee = Rect.fromPoints(
                          event.localPosition,
                          event.localPosition,
                        ),
                      );
                    },
                    onPointerMove: (event) {
                      final start = _marqueeStart;
                      if (start == null) return;
                      setState(
                        () => _marquee = Rect.fromPoints(
                          start,
                          event.localPosition,
                        ),
                      );
                    },
                    onPointerUp: (_) => _finishMarquee(displayed),
                    onPointerCancel: (_) => setState(() {
                      _marquee = null;
                      _marqueeStart = null;
                    }),
                  ),
                ),
              if (_marquee != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: const ValueKey('topology-marquee'),
                      painter: _MarqueePainter(_marquee!, 1),
                    ),
                  ),
                ),
              if (widget.showLayoutTools &&
                  widget.selectedNodes.length >= 2 &&
                  widget.onLayoutChanged != null)
                Positioned(
                  left: 8,
                  right: 72,
                  bottom: 8,
                  child: _LayoutToolsBar(
                    count: widget.selectedNodes.length,
                    onAlign: (align) => _applyLayoutTool(
                      (positions) => TopologyLayoutTools.align(
                        positions,
                        widget.selectedNodes,
                        align,
                      ),
                    ),
                    onDistribute: (horizontal) => _applyLayoutTool(
                      (positions) => TopologyLayoutTools.distribute(
                        positions,
                        widget.selectedNodes,
                        horizontal: horizontal,
                      ),
                    ),
                    onSnap: () => _applyLayoutTool(
                      (positions) => TopologyLayoutTools.snap(
                        positions,
                        widget.selectedNodes,
                        grid: widget.gridSize,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Material(
                  color: kWorkspaceBackground.withValues(alpha: 0.92),
                  shape: RoundedRectangleBorder(
                    side: const BorderSide(color: kWorkspaceDot),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: IconButton(
                    tooltip: localizedCopy(
                      context,
                      'Fit network to screen',
                      'ملاءمة الشبكة للشاشة',
                    ),
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    color: kWorkspaceLabel,
                    onPressed: () => _overview(viewport),
                    icon: const Icon(Icons.fit_screen_outlined),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: _sites.isNotEmpty
                    ? Material(
                        color: kWorkspaceBackground,
                        borderRadius: BorderRadius.circular(6),
                        child: TextButton.icon(
                          key: const ValueKey('open-site-navigator'),
                          onPressed: _chooseSite,
                          icon: const Icon(
                            Icons.location_city_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _focusedSite == null ? 'Sites' : 'Site view',
                          ),
                        ),
                      )
                    : IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: kWorkspaceBackground.withValues(alpha: 0.92),
                            border: Border.all(color: kWorkspaceDot),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            child: LocalizedLabel(
                              'Logical',
                              'منطقي',
                              style: TextStyle(
                                color: kWorkspaceLabel,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: kWorkspaceBackground,
                  elevation: 1,
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: localizedCopy(context, 'Zoom out', 'تصغير'),
                        visualDensity: VisualDensity.compact,
                        color: kWorkspaceInk,
                        icon: const Icon(Icons.remove, size: 20),
                        onPressed: () => _zoom(1 / 1.3, viewport),
                      ),
                      ValueListenableBuilder<Matrix4>(
                        valueListenable: _view,
                        builder: (context, matrix, _) => SizedBox(
                          width: 46,
                          child: Text(
                            '${(matrix.getMaxScaleOnAxis() * 100).round()}%',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: kWorkspaceLabel,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: localizedCopy(
                          context,
                          'Fit network',
                          'ملاءمة الشبكة',
                        ),
                        visualDensity: VisualDensity.compact,
                        color: kWorkspaceInk,
                        icon: const Icon(Icons.fit_screen, size: 20),
                        onPressed: () => _overview(viewport),
                      ),
                      IconButton(
                        tooltip: localizedCopy(context, 'Zoom in', 'تكبير'),
                        visualDensity: VisualDensity.compact,
                        color: kWorkspaceInk,
                        icon: const Icon(Icons.add, size: 20),
                        onPressed: () => _zoom(1.3, viewport),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The one node that describes the plan, in words.
  String _summaryLabel(
    Map<String, Offset> positions,
    Map<String, int> vlans,
    Map<String, List<String>> issues,
  ) {
    final intent = widget.intent;
    final bad = positions.keys.where((n) => (issues[n] ?? const []).isNotEmpty);
    final serial = intent.links.where((l) => l.isSerial).length;
    return 'Topology of ${intent.projectName}: '
        '${HumanLanguage.count(positions.length, 'device')}, '
        '${HumanLanguage.count(intent.links.length, 'cable')}'
        '${serial == 0 ? '' : ', $serial serial'}${serial == 1 ? '' : 's'}, '
        '${HumanLanguage.count(vlans.values.toSet().where((v) => v > 0).length, 'VLAN')}, '
        '${HumanLanguage.count(bad.length, 'device')} with issues. '
        'Each device is a separate stop; activate one for its details.';
  }

  /// One device, said the way a person would say it: what it is, where it
  /// sits on the VLAN, what it runs, what it is cabled to, what is wrong.
  String _nodeLabel(
    String name,
    NetNode? node,
    int vlan,
    Iterable<String> peers,
    List<String> issues,
  ) {
    final nodePeers = peers.where((p) => p.isNotEmpty).toSet().toList()..sort();
    final peerText = nodePeers.isEmpty
        ? 'no cables'
        : 'cabled to ${nodePeers.join(", ")}';
    final serviceText = node == null || node.services.isEmpty
        ? null
        : 'runs ${node.services.join(", ")}';
    final issueText = issues.isEmpty
        ? 'no issues'
        : '${HumanLanguage.count(issues.length, 'issue')}: ${issues.join("; ")}';
    return [
      '${node?.type ?? 'device'} $name',
      vlan > 0 ? 'VLAN $vlan' : 'no VLAN assigned',
      if (node != null && node.model != null && node.model!.isNotEmpty)
        'model ${node.model}',
      ?serviceText,
      peerText,
      issueText,
    ].join('. ');
  }

  void _showInspector(BuildContext context, String name, NetNode? node) {
    if (node == null) return;
    final intent = widget.intent;
    final addrs = intent.addressing.where((a) => a.node == name).toList();
    final issues = widget.nodeIssues?[name] ?? const [];
    final vlan = _vlansFor(intent)[name] ?? 0;
    final generatedConfig =
        PacketTracerAdapter.deviceConfigs(intent)[name] ?? '';
    final device = PacketTracerCatalog.instance.device(node.model ?? node.type);
    final variants = device?.variants.where(
      (variant) =>
          node.modules.isEmpty || node.modules.every(variant.modules.contains),
    );
    final ports = <String, PtPort>{};
    for (final variant in variants ?? const <PtHardwareVariant>[]) {
      for (final port in variant.ports) {
        ports.putIfAbsent(ptPortName(port.name), () => port);
      }
    }
    final usedPorts = <String, NetLink>{};
    for (final link in intent.links) {
      if (link.a == name) usedPorts[ptPortName(link.aIf)] = link;
      if (link.b == name) usedPorts[ptPortName(link.bIf)] = link;
    }
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          // Bounded, because a busy device - eight services, four interfaces
          // and six findings - is taller than half a phone screen.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.s16,
              0,
              AppTheme.s16,
              AppTheme.s24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_iconFor(node.type), size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        node.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${node.type}${node.model == null ? '' : ' - ${node.model}'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(vlan == 0 ? 'No VLAN assigned' : 'VLAN $vlan'),
                if (node.modules.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Installed modules: ${node.modules.join(', ')}'),
                ],
                if (node.services.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Services: ${node.services.join(', ')}'),
                ],
                if (addrs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final a in addrs) Text('${a.iface}:  ${a.ipCidr}'),
                ],
                if (device?.variants.isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${ports.length} known ports · '
                    '${usedPorts.length} connected · '
                    '${(ports.keys.toSet()..removeAll(usedPorts.keys)).length} free',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final port in ports.entries.take(16))
                    Builder(
                      builder: (context) {
                        final link = usedPorts[port.key];
                        final peer = link == null
                            ? null
                            : link.a == name
                            ? '${link.b} ${link.bIf}'
                            : '${link.a} ${link.aIf}';
                        final cable = link == null
                            ? null
                            : PacketTracerCatalog.instance
                                      .cable(link.cable)
                                      ?.label ??
                                  link.cable ??
                                  'cable';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.cable_outlined,
                            size: 18,
                            color: link == null
                                ? scheme.onSurfaceVariant
                                : scheme.primary,
                          ),
                          title: Text(port.value.name),
                          subtitle: Text(
                            peer == null
                                ? '${port.value.type} · free'
                                : '$peer · $cable',
                          ),
                        );
                      },
                    ),
                  if (ports.length > 16)
                    LocalizedLabel.message(
                      'Showing 16 of {0} ports',
                      'عرض 16 من أصل {0} منفذًا',
                      ['${ports.length}'],
                    ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LocalizedLabel(
                      'This model is recognized; its port template is not available yet.',
                      'الطراز معروف لكن قالب المنافذ غير متاح بعد.',
                    ),
                  ),
                const SizedBox(height: 6),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const LocalizedLabel(
                    'Generated configuration',
                    'الإعدادات المولّدة',
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectionArea(
                        child: SelectableText(
                          generatedConfig.isEmpty
                              ? 'No generated commands for this device yet.'
                              : generatedConfig,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (issues.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final i in issues)
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: AppPalette.warning(scheme),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(i, style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
    'router' => Icons.router,
    'switch' => Icons.settings_ethernet,
    'firewall' => Icons.security,
    'server' => Icons.dns_outlined,
    'cloud' => Icons.cloud_outlined,
    'pc' => Icons.computer,
    'laptop' => Icons.laptop_mac,
    'printer' => Icons.print_outlined,
    'phone' => Icons.phone_iphone,
    'wireless' => Icons.wifi,
    _ => Icons.circle_outlined,
  };
}

/// Site ownership comes from the plan, never from device naming conventions.
class _SiteNavigator extends StatefulWidget {
  final Map<String, int> counts;
  final int allCount;
  final String? selected;
  const _SiteNavigator({
    required this.counts,
    required this.allCount,
    required this.selected,
  });
  @override
  State<_SiteNavigator> createState() => _SiteNavigatorState();
}

class _SiteNavigatorState extends State<_SiteNavigator> {
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final sites =
        widget.counts.keys
            .where((id) => id.toLowerCase().contains(_search.toLowerCase()))
            .toList()
          ..sort();
    return AlertDialog(
      title: const LocalizedLabel('Go to site', 'الانتقال إلى الموقع'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.counts.length > 6)
              TextField(
                decoration: const InputDecoration(
                  label: LocalizedLabel('Find site', 'البحث عن موقع'),
                ),
                onChanged: (value) => setState(() => _search = value),
              ),
            Flexible(
              child: SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: 2 + (sites.isEmpty ? 1 : sites.length),
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return const LocalizedLabel(
                        'Moves the camera only. All cables stay connected, and active trace hops stay in view.',
                        'يحرّك الكاميرا فقط. تظل الكابلات متصلة وتبقى قفزات المسار النشط مرئية.',
                      );
                    }
                    if (i == 1) {
                      return ListTile(
                        leading: const Icon(Icons.fit_screen),
                        title: const LocalizedLabel(
                          'Whole network',
                          'الشبكة بأكملها',
                        ),
                        subtitle: Text(
                          HumanLanguage.count(widget.allCount, 'device'),
                        ),
                        selected: widget.selected == null,
                        onTap: () =>
                            Navigator.pop(context, (site: null as String?)),
                      );
                    }
                    if (sites.isEmpty) {
                      return const ListTile(
                        title: LocalizedLabel(
                          'No matching sites',
                          'لا توجد مواقع مطابقة',
                        ),
                      );
                    }
                    final site = sites[i - 2];
                    return ListTile(
                      title: Text(site),
                      subtitle: Text(
                        HumanLanguage.count(widget.counts[site]!, 'device'),
                      ),
                      selected: widget.selected == site,
                      onTap: () =>
                          Navigator.pop(context, (site: site as String?)),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const LocalizedLabel('Close', 'إغلاق'),
        ),
      ],
    );
  }
}

/// One device's hit target and semantics, sitting invisibly over its painted
/// box.
///
/// [Semantics] with a tap action is what a screen reader activates; the
/// [FocusableActionDetector] under it is what a keyboard traverses, so the
/// diagram is never mouse-only. Both open the same inspector.
class _NodeTarget extends StatelessWidget {
  final String label;
  final VoidCallback onOpen;
  final GestureTapDownCallback? onSecondaryTapDown;
  final VoidCallback? onLongPress;
  final GestureDragStartCallback? onPanStart;
  final GestureDragUpdateCallback? onPanUpdate;
  final GestureDragEndCallback? onPanEnd;
  final GestureDragCancelCallback? onPanCancel;

  const _NodeTarget({
    required this.label,
    required this.onOpen,
    this.onSecondaryTapDown,
    this.onLongPress,
    this.onPanStart,
    this.onPanUpdate,
    this.onPanEnd,
    this.onPanCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: label,
      button: true,
      onTap: onOpen,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onOpen();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: onOpen,
          onSecondaryTapDown: onSecondaryTapDown,
          onLongPress: onLongPress,
          onPanStart: onPanStart,
          onPanUpdate: onPanUpdate,
          onPanEnd: onPanEnd,
          onPanCancel: onPanCancel,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// The key to the canvas, in the open.
///
/// Without it the diagram says "which VLAN" and "serial or not" in colour and
/// stroke alone, and a plan unreadable to a colourblind user or on a
/// washed-out screen is a plan unreadable.
class TopologyLegend extends StatelessWidget {
  final Map<String, int> vlans;
  final Map<String, List<String>> issues;
  final List<NetLink> links;
  final bool showWirelessProximity;
  final bool showStpEstimate;

  const TopologyLegend({
    super.key,
    required this.vlans,
    this.issues = const {},
    this.links = const [],
    this.showWirelessProximity = false,
    this.showStpEstimate = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final used = vlans.values.toSet().where((v) => v > 0).toList()..sort();
    final withIssues = issues.keys.where(
      (name) => (issues[name] ?? const []).isNotEmpty,
    );
    final hasSerial = links.any((l) => l.isSerial);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.s12,
        AppTheme.s8,
        AppTheme.s12,
        AppTheme.s8,
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Wrap(
        spacing: AppTheme.s12,
        runSpacing: AppTheme.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          LocalizedLabel('Key', 'المفتاح', style: style),
          if (showStpEstimate)
            Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'الماسات البرتقالية تقدير للشجرة الممتدة، لا تثبت حالة VLAN.'
                  : 'Orange diamonds: schematic spanning-tree estimate, not confirmed per-VLAN state.',
              key: const ValueKey('canvas-stp-estimate'),
              style: style,
            ),
          if (showWirelessProximity)
            Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'الأقواس الخضراء تقريب بصري للمسافة، وليست اتصال Wi‑Fi مؤكداً.'
                  : 'Green arcs show Wi‑Fi proximity only, not client association.',
              key: const ValueKey('canvas-wifi-proximity'),
              style: style,
            ),
          for (final id in {
            for (final link in links)
              PacketTracerCatalog.instance.cable(link.cable)?.id ?? 'unknown',
          }.where((id) => id != 'copper' && !id.startsWith('serial')))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 8,
                  child: CustomPaint(
                    painter: _KeyPainter(
                      dash: ptCableStyle(id).dash,
                      color: ptCableColor(id),
                      zigzag: ptCableStyle(id).zigzag,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  PacketTracerCatalog.instance.cable(id)?.label ??
                      'Unknown cable',
                  style: style,
                ),
              ],
            ),
          for (final v in used)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: vlanColor(v).withValues(alpha: 0.13),
                    border: Border.all(color: vlanColor(v), width: 1.1),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: AppTheme.s4),
                Text('V$v', style: style),
              ],
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 8,
                child: CustomPaint(
                  painter: _KeyPainter(dash: null, color: vlanColor(0)),
                ),
              ),
              const SizedBox(width: AppTheme.s4),
              LocalizedLabel('cable', 'كابل', style: style),
            ],
          ),
          if (hasSerial)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 8,
                  child: CustomPaint(
                    painter: _KeyPainter(
                      dash: ptCableStyle('serial').dash,
                      color: ptCableColor('serial'),
                      zigzag: ptCableStyle('serial').zigzag,
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.s4),
                LocalizedLabel('serial', 'تسلسلي', style: style),
              ],
            ),
          if (withIssues.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: AppPalette.warning(theme.colorScheme),
                ),
                const SizedBox(width: AppTheme.s4),
                LocalizedLabel.message(
                  '! {0} with issues',
                  'توجد مشكلات في {0}',
                  ['${withIssues.length}'],
                  style: style,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The legend's line samples, stroked with the same dash pattern as the
/// cable they stand for, so kinds read differently without relying on
/// colour alone.
class _KeyPainter extends CustomPainter {
  final List<double>? dash;
  final Color color;
  final bool zigzag;

  const _KeyPainter({
    required this.dash,
    required this.color,
    this.zigzag = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2
      ..color = color
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    if (zigzag) {
      final path = Path()..moveTo(0, y);
      var side = 1.0;
      for (var x = 3.0; x < size.width; x += 3, side = -side) {
        path.lineTo(x, y + 2 * side);
      }
      path.lineTo(size.width, y);
      canvas.drawPath(path, paint);
      return;
    }
    if (dash == null) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    final pattern = dash!;
    var x = 0.0;
    var index = 0;
    while (x < size.width) {
      final step = pattern[index % pattern.length];
      if (index.isEven) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + step, size.width), y),
          paint,
        );
      }
      x += step;
      index++;
    }
  }

  @override
  bool shouldRepaint(covariant _KeyPainter old) =>
      !identical(old.dash, dash) && old.dash != dash ||
      old.color != color ||
      old.zigzag != zigzag;
}

/// Bounds in network coordinates. Only uniform scaling and translation are
/// used to fit a design; its relative positions never depend on screen size.
class TopologyFrame {
  final Offset origin;
  final Size size;
  const TopologyFrame(this.origin, this.size);

  /// The smallest sheet the interactive canvas ever offers, in scene
  /// units. The frame used to be exactly the devices' bounding box plus
  /// padding (320x240 when empty), and node drags clamp inside the
  /// frame - so there was almost nowhere to put a new device except on
  /// top of the existing ones. Packet Tracer's workspace is a large
  /// sheet you pan around; every lab now gets at least this much room,
  /// centred on the devices it already has.
  static const Size minSheetSize = Size(2400, 1800);

  /// Only the interactive canvas asks for the minimum sheet; thumbnails
  /// and fit-to-view framing frame the devices themselves.
  factory TopologyFrame.fromPositions(
    Map<String, Offset> positions, {
    double extraMargin = 0,
    bool applyMinSheet = false,
  }) {
    final minSize = applyMinSheet ? minSheetSize : Size.zero;
    if (positions.isEmpty) {
      return TopologyFrame(
        -minSize.center(Offset.zero),
        minSize == Size.zero ? const Size(320, 240) : minSize,
      );
    }
    final points = positions.values;
    final minX = points.map((p) => p.dx).reduce(math.min);
    final maxX = points.map((p) => p.dx).reduce(math.max);
    final minY = points.map((p) => p.dy).reduce(math.min);
    final maxY = points.map((p) => p.dy).reduce(math.max);
    final padX = 64 + extraMargin;
    final padY = 72 + extraMargin;
    final width = math.max(minSize.width, maxX - minX + padX * 2);
    final height = math.max(minSize.height, maxY - minY + padY * 2);
    // Centre the minimum sheet on the devices, but never let the
    // bounding-box padding shrink on the side the sheet grew from.
    final originX = math.min((minX + maxX) / 2 - width / 2, minX - padX);
    final originY = math.min((minY + maxY) / 2 - height / 2, minY - padY);
    return TopologyFrame(Offset(originX, originY), Size(width, height));
  }
}

/// The same workspace renderer is used by gallery cards and interactive views.
class TopologyDiagramPainter extends CustomPainter {
  final Set<String>? scopeNodes;
  final bool showWirelessProximity;
  final NetLink? focusedCable;
  final NetworkIntent intent;
  final Map<String, Offset> positions;
  final Map<String, List<String>> issues;
  final String? dragging;
  final String? selected;
  final Set<String> selectedNodes;
  final Set<(String, String)> highlightedLinks;
  final List<String> traceNodes;
  final int? activeTraceIndex;
  final bool traceFailedAtActive;
  final Set<(String, String)> downIfaces;
  final Set<String> poweredOffNodes;
  final Map<(String, String), StpPortRole> stpRoles;
  final Map<(String, String), OspfAdjacency> ospfAdjacency;
  final ({String a, String b})? packetLink;
  final double? packetProgress;
  final List<({String text, Offset pos})> canvasNotes;
  final List<({Rect rect, String label})> canvasRects;
  final Map<String, int>? vlanIds;
  final Rect? visibleRect;
  final bool showLabels;
  final bool showGrid;
  final Map<(String, String), Offset> portLabelPositions;

  /// On-screen scale of the scene (1 = scene units are screen pixels).
  /// Below ~0.55 the 8px interface labels render as an unreadable smear
  /// over the cables, so the painter drops them; device names stay.
  /// Thumbnails/gallery painters leave the default and keep labels.
  final double viewScale;

  /// Dense overviews keep device hit targets, link strokes and fault marks,
  /// but skip ordinary labels and redundant up/unknown endpoint dots.
  bool get isDenseOverview => intent.nodes.length > 150 && viewScale < 0.55;

  bool showsDeviceLabel(String name) =>
      showLabels &&
      (!isDenseOverview ||
          name == selected ||
          name == dragging ||
          traceNodes.contains(name) ||
          focusedCable?.a == name ||
          focusedCable?.b == name ||
          selectedNodes.contains(name) ||
          (issues[name]?.isNotEmpty ?? false));

  // Keep the shape, type and fault indicators of every wire. The tiny
  // plug caps are useful only on an inspected wire or at reading scale.
  bool showsCablePlugs(NetLink link) =>
      !isDenseOverview ||
      identical(focusedCable, link) ||
      highlightedLinks.contains((link.a, link.b)) ||
      highlightedLinks.contains((link.b, link.a));

  // Stay on the original 24-unit lattice; even a very large fit-to-screen
  // view should not allocate a point for every fine-grid intersection.
  double gridStepFor(Rect bounds) {
    if (!isDenseOverview) return 24;
    var step = 96.0;
    while (bounds.isFinite &&
        (bounds.width > 62 * step || bounds.height > 62 * step)) {
      step *= 2;
    }
    return step;
  }

  const TopologyDiagramPainter({
    required this.intent,
    required this.positions,
    this.issues = const {},
    this.dragging,
    this.selected,
    this.selectedNodes = const <String>{},
    this.highlightedLinks = const {},
    this.traceNodes = const <String>[],
    this.activeTraceIndex,
    this.traceFailedAtActive = false,
    this.downIfaces = const {},
    this.poweredOffNodes = const {},
    this.stpRoles = const {},
    this.ospfAdjacency = const {},
    this.packetLink,
    this.packetProgress,
    this.canvasNotes = const [],
    this.canvasRects = const [],
    this.scopeNodes,
    this.showWirelessProximity = false,
    this.focusedCable,
    this.vlanIds,
    this.visibleRect,
    this.showLabels = true,
    this.showGrid = true,
    this.portLabelPositions = const {},
    this.viewScale = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = kWorkspaceBackground);
    if (showGrid) {
      final dot = Paint()
        ..color = kWorkspaceDot
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round;
      final bounds = (visibleRect ?? (Offset.zero & size)).intersect(
        Offset.zero & size,
      );
      final step = gridStepFor(bounds);
      final startX = math.max(0.0, (bounds.left / step).floor() * step);
      final startY = math.max(0.0, (bounds.top / step).floor() * step);
      final endX = math.min(size.width, bounds.right + step);
      final endY = math.min(size.height, bounds.bottom + step);
      final pts = <Offset>[];
      for (var x = startX; x < endX; x += step) {
        for (var y = startY; y < endY; y += step) {
          pts.add(Offset(x, y));
        }
      }
      if (pts.isNotEmpty) {
        canvas.drawPoints(ui.PointMode.points, pts, dot);
      }
    }
    final vlans = vlanIds ?? vlanAssignments(intent);
    // Zone backgrounds go down before any link or device: fill only, with
    // the header as the only text, so nothing added here can swallow a
    // label. Headers follow the presentation switch like device labels.
    for (final zone in ptTopologyZones(intent, positions, vlanIds: vlans)) {
      if (visibleRect != null && !zone.rect.overlaps(visibleRect!)) {
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(zone.rect, const Radius.circular(10)),
        Paint()
          ..color = zone.color.withValues(alpha: zone.isSite ? 0.07 : 0.11),
      );
      if (showLabels) {
        drawHaloText(
          canvas,
          zone.label,
          Offset(zone.rect.center.dx, zone.rect.top + 11),
          10,
          kWorkspaceLabel,
          maxWidth: math.max(40, zone.rect.width - 16),
          fontWeight: FontWeight.w700,
        );
      }
    }
    // Manual rectangles (Packet Tracer's rectangle tool): outline + label
    // behind everything else, like the auto zones but user-drawn.
    for (final r in canvasRects) {
      if (visibleRect != null && !r.rect.overlaps(visibleRect!)) continue;
      final rr = RRect.fromRectAndRadius(r.rect, const Radius.circular(8));
      canvas.drawRRect(rr, Paint()..color = const Color(0x143378B0));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = kWorkspaceInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
      if (showLabels && r.label.isNotEmpty) {
        drawHaloText(
          canvas,
          r.label,
          Offset(r.rect.center.dx, r.rect.top + 11),
          10,
          kWorkspaceLabel,
          maxWidth: math.max(40, r.rect.width - 16),
          fontWeight: FontWeight.w700,
        );
      }
    }
    // Draw proximity hints only when the screen shows their explanatory
    // legend. An unlabeled arc is not evidence of a configured association.
    for (final (ap, client)
        in showWirelessProximity
            ? ptWirelessAssociations(intent, positions)
            : const <(String, String)>[]) {
      final a = positions[ap];
      final b = positions[client];
      if (a == null || b == null) continue;
      if (visibleRect != null &&
          !Rect.fromPoints(a, b).inflate(48).overlaps(visibleRect!)) {
        continue;
      }
      final delta = b - a;
      final len = delta.distance;
      if (len < 2) continue;
      final perp = Offset(-delta.dy, delta.dx) / len * 28;
      final ctrl = (a + b) / 2 + perp;
      Offset quad(double t) => Offset(
        (1 - t) * (1 - t) * a.dx + 2 * (1 - t) * t * ctrl.dx + t * t * b.dx,
        (1 - t) * (1 - t) * a.dy + 2 * (1 - t) * t * ctrl.dy + t * t * b.dy,
      );
      final paint = Paint()
        ..color = const Color(0xFF2A9D8F)
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < 16; i += 2) {
        canvas.drawLine(quad(i / 16), quad((i + 1) / 16), paint);
      }
    }
    // Per-device plug slots and per-link lanes, assigned in link order:
    // every cable used to leave from the exact edge midpoint and bend
    // through the exact shared midpoint channel, so bundles of cables
    // drew as one thick overlapping strand with stacked plugs.
    final wired = intent.wiredLinks;
    final plugCounts = <String, int>{};
    for (final l in wired) {
      plugCounts.update(l.a, (c) => c + 1, ifAbsent: () => 1);
      plugCounts.update(l.b, (c) => c + 1, ifAbsent: () => 1);
    }
    final plugSeen = <String, int>{};
    // Geometry per wired-link index, reused by the packet envelope below
    // so it travels the cable as drawn, slots and lane included.
    final linkGeometry = <int, ({double aSlot, double bSlot, double lane})>{};
    double edgeSlot(String name) {
      final total = plugCounts[name] ?? 1;
      final index = plugSeen[name] ?? 0;
      plugSeen[name] = index + 1;
      if (total <= 1) return 0;
      return ((index - (total - 1) / 2) * 7).clamp(-14.0, 14.0);
    }

    final linkStates = _LinkStateLookup(
      intent: intent,
      downIfaces: downIfaces,
      poweredOffNodes: poweredOffNodes,
      stpRoles: stpRoles,
      ospfAdjacency: ospfAdjacency,
    );
    for (var linkIndex = 0; linkIndex < wired.length; linkIndex++) {
      final link = wired[linkIndex];
      final a = positions[link.a];
      final b = positions[link.b];
      // Slots are consumed in link order even for off-screen links, so a
      // cable's plug never jumps position as the view pans.
      final aSlot = edgeSlot(link.a);
      final bSlot = edgeSlot(link.b);
      linkGeometry[linkIndex] = (
        aSlot: aSlot,
        bSlot: bSlot,
        lane: ((linkIndex % 5) - 2) * 5.0,
      );
      if (a == null || b == null) continue;
      if (visibleRect != null &&
          !Rect.fromPoints(a, b).inflate(48).overlaps(visibleRect!)) {
        continue;
      }
      final length = (b - a).distance;
      if (length < 1) continue;
      // One geometry for the cable and every overlay on it: the elbow
      // between the two device-box anchors.
      final points = ptLinkPath(
        a,
        b,
        aEdgeOffset: aSlot,
        bEdgeOffset: bSlot,
        laneOffset: ((linkIndex % 5) - 2) * 5.0,
      );
      final dimmedLink = focusedCable != null
          ? !identical(focusedCable, link)
          : scopeNodes != null &&
                !scopeNodes!.contains(link.a) &&
                !scopeNodes!.contains(link.b);
      if (dimmedLink) {
        canvas.saveLayer(
          Rect.fromPoints(a, b).inflate(96),
          Paint()..color = const Color(0x55FFFFFF),
        );
      }
      final style = ptCableStyle(_effectiveCableId(link));
      if (identical(focusedCable, link) ||
          highlightedLinks.contains((link.a, link.b)) ||
          highlightedLinks.contains((link.b, link.a))) {
        _strokeElbow(
          canvas,
          points,
          Paint()
            ..color = const Color(0xFF38BDF8)
            ..strokeWidth = 5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      Color? traceColor;
      if (traceNodes.length >= 2) {
        final maxEdgeIdx = (activeTraceIndex ?? (traceNodes.length - 1)).clamp(
          0,
          traceNodes.length - 1,
        );
        for (var ti = 0; ti < maxEdgeIdx; ti++) {
          final tFrom = traceNodes[ti];
          final tTo = traceNodes[ti + 1];
          final matchesEdge =
              (link.a == tFrom && link.b == tTo) ||
              (link.a == tTo && link.b == tFrom);
          if (!matchesEdge) continue;
          final isFailingSegment = traceFailedAtActive && ti + 1 == maxEdgeIdx;
          traceColor = isFailingSegment
              ? const Color(0xFFEF4444)
              : const Color(0xFF14B8A6);
          break;
        }
      }
      if (traceColor != null) {
        _strokeElbow(
          canvas,
          points,
          Paint()
            ..color = traceColor
            ..strokeWidth = 6
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
      _paintCable(canvas, points, style);
      if (showsCablePlugs(link)) _paintCablePlugs(canvas, points, style);
      if (style.serialClock && points.length > 1) {
        final fromDce = link.dceEnd == 'a';
        _drawSerialClock(
          canvas,
          fromDce ? points.first : points.last,
          fromDce ? points[1] : points[points.length - 2],
          style.color,
        );
      }
      // A solid circle means up; triangle means down; diamond means STP
      // blocked; a hollow circle means the plan did not establish state.
      void drawEndMark(Offset anchor, Offset neighbour, PtLinkEndState state) {
        if (isDenseOverview &&
            (state == PtLinkEndState.up || state == PtLinkEndState.unknown)) {
          return;
        }
        final into = neighbour - anchor;
        final len = into.distance;
        if (len < 2) return;
        final unit = into / len;
        if (state == PtLinkEndState.unknown) {
          final centre = anchor + unit * 8;
          canvas.drawCircle(
            centre,
            3.8,
            Paint()..color = const Color(0xFFF7FBFF),
          );
          canvas.drawCircle(
            centre,
            3.8,
            Paint()
              ..color = const Color(0xFF324A5B)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3,
          );
          return;
        }
        if (state == PtLinkEndState.blocked) {
          final centre = anchor + unit * 7;
          final diamond = Path()
            ..moveTo(centre.dx, centre.dy - 4)
            ..lineTo(centre.dx + 4, centre.dy)
            ..lineTo(centre.dx, centre.dy + 4)
            ..lineTo(centre.dx - 4, centre.dy)
            ..close();
          canvas.drawPath(diamond, Paint()..color = const Color(0xFFEF6C00));
          return;
        }
        if (state == PtLinkEndState.up) {
          final centre = anchor + unit * 7;
          canvas.drawCircle(
            centre,
            3.4,
            Paint()..color = const Color(0xFF2EAB66),
          );
          canvas.drawCircle(
            centre,
            3.4,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.1,
          );
          return;
        }
        final perp = Offset(-unit.dy, unit.dx);
        final tip = anchor - unit * 2.5;
        final base = anchor + unit * 6.5;
        canvas.drawPath(
          Path()
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(base.dx + perp.dx * 3.6, base.dy + perp.dy * 3.6)
            ..lineTo(base.dx - perp.dx * 3.6, base.dy - perp.dy * 3.6)
            ..close(),
          Paint()..color = const Color(0xFFD32F2F),
        );
      }

      if (points.length > 1) {
        drawEndMark(points.first, points[1], linkStates.stateFor(link, true));
        drawEndMark(
          points.last,
          points[points.length - 2],
          linkStates.stateFor(link, false),
        );
      }
      final overrideA = portLabelPositions[(link.a, link.aIf)];
      final overrideB = portLabelPositions[(link.b, link.bIf)];
      final exactPorts = identical(focusedCable, link);
      final nearSelected =
          selected == link.a ||
          selected == link.b ||
          selectedNodes.contains(link.a) ||
          selectedNodes.contains(link.b);
      final showStandardPorts =
          showLabels &&
          (exactPorts ||
              (length > 125 &&
                  viewScale >= 0.55 &&
                  (nearSelected ||
                      (focusedCable == null && intent.nodes.length <= 80))));
      if (showLabels &&
          (showStandardPorts || overrideA != null || overrideB != null)) {
        final total = _pathLength(points);
        if (total > 40) {
          final inset = math.min(30.0, total * 0.3);
          final atA = _pointAlongPath(points, inset);
          final atB = _pointAlongPath(points, total - inset);
          void endpointLabel(
            String name,
            Offset anchor,
            Offset fallback,
            Offset? override,
          ) {
            if (override != null) {
              canvas.drawLine(
                anchor,
                override,
                Paint()
                  ..color = kWorkspaceLabel.withAlpha(165)
                  ..strokeWidth = 0.9,
              );
            }
            if (override != null || showStandardPorts) {
              drawHaloText(
                canvas,
                name,
                override ?? fallback,
                8,
                kWorkspaceLabel,
                maxWidth: override == null ? 64 : 112,
              );
            }
          }

          endpointLabel(
            link.aIf,
            atA.point,
            atA.point + Offset(-atA.unit.dy, atA.unit.dx) * 9,
            overrideA,
          );
          endpointLabel(
            link.bIf,
            atB.point,
            atB.point + Offset(-atB.unit.dy, atB.unit.dx) * 9,
            overrideB,
          );
        }
      }
      if (dimmedLink) canvas.restore();
    }
    for (final node in intent.nodes) {
      final pos = positions[node.name];
      if (pos == null) continue;
      if (visibleRect != null &&
          !Rect.fromCenter(
            center: pos,
            width: kNodeWidth + 24,
            height: kNodeHeight + 44,
          ).overlaps(visibleRect!)) {
        continue;
      }
      final dimmedNode = scopeNodes != null && !scopeNodes!.contains(node.name);
      if (dimmedNode) {
        canvas.saveLayer(
          Rect.fromCenter(center: pos, width: 150, height: 140),
          Paint()..color = const Color(0x55FFFFFF),
        );
      }
      final kind = ptGlyphKind(node.type);
      final hasIssues = issues[node.name]?.isNotEmpty ?? false;
      final glyph = Rect.fromCenter(center: pos, width: 48, height: 34);
      // A soft card under each device lifts it off the dot grid and gives
      // the status lights and selection ring something to sit on.
      final plate = RRect.fromRectAndRadius(
        glyph.inflate(4.5),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        plate.shift(const Offset(0, 1.5)),
        Paint()..color = const Color(0x140E2A3A),
      );
      canvas.drawRRect(plate, Paint()..color = const Color(0xFAF6FBFF));
      canvas.drawRRect(
        plate,
        Paint()
          ..color = const Color(0x56364C60)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      if (dragging == node.name ||
          selected == node.name ||
          selectedNodes.contains(node.name)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(glyph.inflate(7), const Radius.circular(6)),
          Paint()..color = const Color(0x332178B0),
        );
      }
      PtGlyphPainter.paintGlyph(
        canvas,
        kind,
        glyph,
        stroke: kWorkspaceInk,
        fill: ptGlyphSurface(kind),
        strokeWidth: 1.55,
      );
      if (showsDeviceLabel(node.name)) {
        drawHaloText(
          canvas,
          hasIssues ? '${node.name} !' : node.name,
          pos + const Offset(0, 27),
          11,
          hasIssues ? kWorkspaceSerial : kWorkspaceLabel,
          maxWidth: kNodeWidth,
          fontWeight: FontWeight.w600,
        );
        if (viewScale >= 0.65) {
          drawHaloText(
            canvas,
            node.model ?? node.type,
            pos + const Offset(0, 40),
            9,
            kWorkspaceInk,
            maxWidth: kNodeWidth,
          );
        }
        final vlan = vlans[node.name] ?? 0;
        if (vlan > 0) {
          drawHaloText(
            canvas,
            'V$vlan',
            pos + const Offset(34, -14),
            8,
            vlanColor(vlan),
            maxWidth: 32,
            fontWeight: FontWeight.w600,
          );
        }
      }
      if (hasIssues) {
        canvas.drawCircle(glyph.topRight, 4, Paint()..color = kWorkspaceSerial);
      }
      final traceIdx = traceNodes.indexOf(node.name);
      if (traceIdx >= 0) {
        final isActiveHop = activeTraceIndex == traceIdx;
        final ringColor = isActiveHop && traceFailedAtActive
            ? const Color(0xFFEF4444)
            : const Color(0xFF14B8A6);
        if (isActiveHop) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(glyph.inflate(9), const Radius.circular(9)),
            Paint()
              ..color = ringColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.6,
          );
        }
        final badgeCenter = glyph.topRight + const Offset(4, -4);
        canvas.drawCircle(badgeCenter, 8, Paint()..color = ringColor);
        drawHaloText(
          canvas,
          '${traceIdx + 1}',
          badgeCenter - const Offset(0, 5),
          9,
          Colors.white,
          maxWidth: 16,
          fontWeight: FontWeight.w700,
        );
      }
      if (dimmedNode) canvas.restore();
    }
    // The simulated packet: a white envelope travelling the active hop's
    // elbow, Packet Tracer's PDU in simulation mode. Drawn last so it
    // rides over cables and device edges alike.
    final packet = packetLink;
    final progress = packetProgress;
    if (packet != null && progress != null) {
      final a = positions[packet.a];
      final b = positions[packet.b];
      if (a != null && b != null) {
        var aSlot = 0.0;
        var bSlot = 0.0;
        var lane = 0.0;
        for (var i = 0; i < wired.length; i++) {
          final l = wired[i];
          final geo = linkGeometry[i];
          if (geo == null) continue;
          if (l.a == packet.a && l.b == packet.b) {
            aSlot = geo.aSlot;
            bSlot = geo.bSlot;
            lane = geo.lane;
            break;
          }
          if (l.a == packet.b && l.b == packet.a) {
            aSlot = geo.bSlot;
            bSlot = geo.aSlot;
            lane = geo.lane;
            break;
          }
        }
        final points = ptLinkPath(
          a,
          b,
          aEdgeOffset: aSlot,
          bEdgeOffset: bSlot,
          laneOffset: lane,
        );
        final total = _pathLength(points);
        if (total > 1) {
          final at = _pointAlongPath(points, progress.clamp(0.0, 1.0) * total);
          canvas.drawCircle(at.point, 6, Paint()..color = Colors.white);
          canvas.drawCircle(
            at.point,
            6,
            Paint()
              ..color = const Color(0xFF2178B0)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6,
          );
          canvas.drawCircle(
            at.point,
            2.2,
            Paint()..color = const Color(0xFF2178B0),
          );
        }
      }
    }
    // Draw-notes: a little paper slip at the pinned point, text beside it.
    for (final n in canvasNotes) {
      if (visibleRect != null &&
          !Rect.fromCenter(
            center: n.pos,
            width: 180,
            height: 36,
          ).overlaps(visibleRect!)) {
        continue;
      }
      final paper = Rect.fromCenter(center: n.pos, width: 18, height: 14);
      final rr = RRect.fromRectAndRadius(paper, const Radius.circular(2));
      canvas.drawRRect(rr, Paint()..color = Colors.white);
      canvas.drawRRect(
        rr,
        Paint()
          ..color = kWorkspaceInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      for (final dy in const [5.0, 9.0]) {
        canvas.drawLine(
          Offset(paper.left + 3, paper.top + dy),
          Offset(paper.right - 3, paper.top + dy),
          Paint()
            ..color = kWorkspaceInk
            ..strokeWidth = 1.1,
        );
      }
      if (showLabels && n.text.isNotEmpty) {
        drawHaloText(
          canvas,
          n.text,
          n.pos + const Offset(74, 0),
          9.5,
          kWorkspaceLabel,
          maxWidth: 130,
        );
      }
    }
  }

  /// Strokes the whole elbow [points] with rounded joins, so highlighted
  /// and trace overlays bend exactly where the cable bends.
  static void _strokeElbow(Canvas canvas, List<Offset> points, Paint paint) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(path, paint);
  }

  /// The one cable stroke: solid kinds draw the elbow as a single rounded
  /// path; dashed kinds walk the same path carrying the dash phase across
  /// corners, so a dash never stretches or snaps at a bend.
  /// The connector at each end of a cable: a small plug with a light rim,
  /// drawn where the cable meets the device edge, the way a real patch lead
  /// reads in a photograph. Geometry stays the elbow's exact anchors.
  static void _paintCablePlugs(
    Canvas canvas,
    List<Offset> points,
    PtCableStyle style,
  ) {
    if (points.length < 2) return;
    final dark = Color.lerp(style.color, kWorkspaceInk, 0.45)!;
    void plug(Offset anchor, Offset neighbour) {
      final delta = neighbour - anchor;
      final length = delta.distance;
      if (length < 2) return;
      final unit = delta / length;
      final normal = Offset(-unit.dy, unit.dx);
      final centre = anchor + unit * 1.4;
      const halfLength = 3.0;
      final halfWidth = math.max(2.0, style.width * 0.9 + 1.0);
      final body = Path()
        ..addPolygon([
          centre + unit * halfLength + normal * halfWidth,
          centre + unit * halfLength - normal * halfWidth,
          centre - unit * halfLength - normal * halfWidth,
          centre - unit * halfLength + normal * halfWidth,
        ], true);
      canvas.drawPath(body, Paint()..color = dark);
      canvas.drawPath(
        body,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }

    plug(points.first, points[1]);
    plug(points.last, points[points.length - 2]);
  }

  static void _paintCable(
    Canvas canvas,
    List<Offset> points,
    PtCableStyle style,
  ) {
    // A faint shadow line under the cable gives the run some weight on the
    // sheet; the cable's own stroke is drawn on top of it.
    _strokeElbow(
      canvas,
      points,
      Paint()
        ..color = const Color(0x141B3A4B)
        ..strokeWidth = style.width + 1.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final paint = Paint()
      ..color = style.color
      ..strokeWidth = style.width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (style.zigzag) {
      // Packet Tracer's serial stroke: a lightning zigzag along the run.
      // Sample every 7px with the offset alternating sides of each
      // segment; vertices themselves stay exact so elbows stay sharp.
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      var side = 1.0;
      for (var i = 1; i < points.length; i++) {
        final start = points[i - 1];
        final segment = points[i] - start;
        final segmentLength = segment.distance;
        if (segmentLength == 0) continue;
        final unit = segment / segmentLength;
        final perp = Offset(-unit.dy, unit.dx);
        for (var d = 7.0; d < segmentLength; d += 7, side = -side) {
          final point = start + unit * d + perp * (3 * side);
          path.lineTo(point.dx, point.dy);
        }
        path.lineTo(points[i].dx, points[i].dy);
      }
      canvas.drawPath(path, paint);
      return;
    }
    final dash = style.dash;
    if (dash == null || dash.isEmpty) {
      _strokeElbow(canvas, points, paint);
      return;
    }
    var index = 0;
    var remaining = dash[0];
    for (var i = 1; i < points.length; i++) {
      final start = points[i - 1];
      final segment = points[i] - start;
      final segmentLength = segment.distance;
      if (segmentLength == 0) continue;
      final unit = segment / segmentLength;
      var travelled = 0.0;
      while (travelled < segmentLength) {
        final step = math.min(remaining, segmentLength - travelled);
        if (index.isEven && step > 0) {
          canvas.drawLine(
            start + unit * travelled,
            start + unit * (travelled + step),
            paint,
          );
        }
        travelled += step;
        remaining -= step;
        if (remaining <= 0) {
          index = (index + 1) % dash.length;
          remaining = dash[index];
        }
      }
    }
  }

  /// Packet Tracer's serial clock symbol: a small filled triangle on the
  /// cable just inside the DCE connector, tip pointing away from the
  /// device.
  static void _drawSerialClock(
    Canvas canvas,
    Offset anchor,
    Offset neighbour,
    Color color,
  ) {
    final delta = neighbour - anchor;
    final length = delta.distance;
    if (length < 2) return;
    final unit = delta / length;
    final perp = Offset(-unit.dy, unit.dx);
    final centre = anchor + unit * 8;
    final tip = centre + unit * 4.5;
    final baseA = centre - unit * 3 + perp * 4.2;
    final baseB = centre - unit * 3 - perp * 4.2;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(baseA.dx, baseA.dy)
        ..lineTo(baseB.dx, baseB.dy)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant TopologyDiagramPainter old) =>
      (!identical(old.positions, positions) &&
          !mapEquals(old.positions, positions)) ||
      (!identical(old.highlightedLinks, highlightedLinks) &&
          !setEquals(old.highlightedLinks, highlightedLinks)) ||
      !listEquals(old.traceNodes, traceNodes) ||
      old.activeTraceIndex != activeTraceIndex ||
      old.traceFailedAtActive != traceFailedAtActive ||
      old.packetLink != packetLink ||
      old.packetProgress != packetProgress ||
      !listEquals(old.canvasNotes, canvasNotes) ||
      !listEquals(old.canvasRects, canvasRects) ||
      (!identical(old.downIfaces, downIfaces) &&
          !setEquals(old.downIfaces, downIfaces)) ||
      (!identical(old.poweredOffNodes, poweredOffNodes) &&
          !setEquals(old.poweredOffNodes, poweredOffNodes)) ||
      (!identical(old.stpRoles, stpRoles) &&
          !mapEquals(old.stpRoles, stpRoles)) ||
      (!identical(old.ospfAdjacency, ospfAdjacency) &&
          !mapEquals(old.ospfAdjacency, ospfAdjacency)) ||
      !mapEquals(old.portLabelPositions, portLabelPositions) ||
      old.intent != intent ||
      old.dragging != dragging ||
      old.selected != selected ||
      !setEquals(old.scopeNodes, scopeNodes) ||
      old.showWirelessProximity != showWirelessProximity ||
      !identical(old.focusedCable, focusedCable) ||
      (!identical(old.selectedNodes, selectedNodes) &&
          !setEquals(old.selectedNodes, selectedNodes)) ||
      (!identical(old.vlanIds, vlanIds) && !mapEquals(old.vlanIds, vlanIds)) ||
      old.visibleRect != visibleRect ||
      old.issues != issues ||
      old.showLabels != showLabels ||
      old.showGrid != showGrid ||
      (old.viewScale >= 0.55) != (viewScale >= 0.55);
}

class _PacketEnvelopePainter extends CustomPainter {
  final NetworkIntent intent;
  final Map<String, Offset> positions;
  final ValueListenable<({({String a, String b})? link, double? progress})>
  listenable;

  const _PacketEnvelopePainter({
    required this.intent,
    required this.positions,
    required this.listenable,
  }) : super(repaint: listenable);

  @override
  void paint(Canvas canvas, Size size) {
    final current = listenable.value;
    final packet = current.link;
    final progress = current.progress;
    if (packet == null || progress == null) return;
    final a = positions[packet.a];
    final b = positions[packet.b];
    if (a == null || b == null) return;

    final wired = intent.wiredLinks;
    final plugCounts = <String, int>{};
    for (final l in wired) {
      plugCounts.update(l.a, (c) => c + 1, ifAbsent: () => 1);
      plugCounts.update(l.b, (c) => c + 1, ifAbsent: () => 1);
    }
    final plugSeen = <String, int>{};
    double edgeSlot(String name) {
      final total = plugCounts[name] ?? 1;
      final index = plugSeen[name] ?? 0;
      plugSeen[name] = index + 1;
      if (total <= 1) return 0;
      return ((index - (total - 1) / 2) * 7).clamp(-14.0, 14.0);
    }

    var aSlot = 0.0;
    var bSlot = 0.0;
    var lane = 0.0;
    for (var i = 0; i < wired.length; i++) {
      final l = wired[i];
      final sA = edgeSlot(l.a);
      final sB = edgeSlot(l.b);
      if (l.a == packet.a && l.b == packet.b) {
        aSlot = sA;
        bSlot = sB;
        lane = ((i % 5) - 2) * 5.0;
        break;
      }
      if (l.a == packet.b && l.b == packet.a) {
        aSlot = sB;
        bSlot = sA;
        lane = ((i % 5) - 2) * 5.0;
        break;
      }
    }
    final points = ptLinkPath(
      a,
      b,
      aEdgeOffset: aSlot,
      bEdgeOffset: bSlot,
      laneOffset: lane,
    );
    final total = _pathLength(points);
    if (total > 1) {
      final at = _pointAlongPath(points, progress.clamp(0.0, 1.0) * total);
      canvas.drawCircle(at.point, 6, Paint()..color = Colors.white);
      canvas.drawCircle(
        at.point,
        6,
        Paint()
          ..color = const Color(0xFF2178B0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(
        at.point,
        2.2,
        Paint()..color = const Color(0xFF2178B0),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PacketEnvelopePainter old) =>
      old.intent != intent ||
      !identical(old.positions, positions) ||
      old.listenable != listenable;
}

/// The lasso rectangle, drawn in scene coordinates. [scaleCompensation] keeps
/// its border one screen pixel wide at any zoom level.
class _MarqueePainter extends CustomPainter {
  final Rect rect;
  final double scaleCompensation;

  const _MarqueePainter(this.rect, this.scaleCompensation);

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromPoints(rect.topLeft, rect.bottomRight);
    canvas.drawRect(area, Paint()..color = const Color(0x1A2178B0));
    canvas.drawRect(
      area,
      Paint()
        ..color = const Color(0xFF2178B0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * scaleCompensation,
    );
  }

  @override
  bool shouldRepaint(covariant _MarqueePainter old) =>
      old.rect != rect || old.scaleCompensation != scaleCompensation;
}

/// Align, distribute and snap for the selected devices - the tidying half of
/// direct manipulation that a drag alone cannot express.
class _LayoutToolsBar extends StatelessWidget {
  final int count;
  final ValueChanged<LayoutAlign> onAlign;
  final ValueChanged<bool> onDistribute;
  final VoidCallback onSnap;

  const _LayoutToolsBar({
    required this.count,
    required this.onAlign,
    required this.onDistribute,
    required this.onSnap,
  });

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String arabic) => ar ? arabic : en;
    final actions = <(String, IconData, VoidCallback?)>[
      (
        t('Align left', 'محاذاة لليسار'),
        Icons.align_horizontal_left,
        () => onAlign(LayoutAlign.left),
      ),
      (
        t('Align horizontal centres', 'توسيط أفقي'),
        Icons.align_horizontal_center,
        () => onAlign(LayoutAlign.centerX),
      ),
      (
        t('Align right', 'محاذاة لليمين'),
        Icons.align_horizontal_right,
        () => onAlign(LayoutAlign.right),
      ),
      (
        t('Align top', 'محاذاة للأعلى'),
        Icons.align_vertical_top,
        () => onAlign(LayoutAlign.top),
      ),
      (
        t('Align vertical centres', 'توسيط عمودي'),
        Icons.align_vertical_center,
        () => onAlign(LayoutAlign.centerY),
      ),
      (
        t('Align bottom', 'محاذاة للأسفل'),
        Icons.align_vertical_bottom,
        () => onAlign(LayoutAlign.bottom),
      ),
      (
        t('Distribute horizontally', 'توزيع أفقي'),
        Icons.horizontal_distribute,
        count < 3 ? null : () => onDistribute(true),
      ),
      (
        t('Distribute vertically', 'توزيع عمودي'),
        Icons.vertical_distribute,
        count < 3 ? null : () => onDistribute(false),
      ),
      (
        t('Snap selection to grid', 'محاذاة التحديد إلى الشبكة'),
        Icons.grid_on,
        onSnap,
      ),
    ];
    final selection = Text(
      t('$count selected', 'العناصر المحددة: $count'),
      style: const TextStyle(
        color: kWorkspaceLabel,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
    return Align(
      alignment: Alignment.bottomLeft,
      child: Material(
        color: kWorkspaceBackground.withValues(alpha: 0.94),
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: kWorkspaceDot),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth < 460
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: selection),
                      PopupMenuButton<int>(
                        tooltip: t('Arrange selection', 'رتّب التحديد'),
                        color: Theme.of(context).colorScheme.surfaceContainer,
                        iconColor: kWorkspaceInk,
                        icon: const Icon(Icons.align_horizontal_center),
                        itemBuilder: (_) => [
                          for (var i = 0; i < actions.length; i++)
                            PopupMenuItem(
                              value: i,
                              enabled: actions[i].$3 != null,
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(actions[i].$2),
                                title: Text(actions[i].$1),
                              ),
                            ),
                        ],
                        onSelected: (index) => actions[index].$3?.call(),
                      ),
                    ],
                  )
                : Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: selection,
                      ),
                      for (final (title, icon, run) in actions)
                        IconButton(
                          tooltip: title,
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          color: kWorkspaceInk,
                          onPressed: run,
                          icon: Icon(icon),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _DiagramDownloadButton extends StatefulWidget {
  const _DiagramDownloadButton({
    required this.intent,
    required this.positions,
    required this.notes,
    required this.rects,
  });
  final NetworkIntent intent;
  final Map<String, Offset> positions;
  final List<({String text, Offset pos})> notes;
  final List<({Rect rect, String label})> rects;
  @override
  State<_DiagramDownloadButton> createState() => _DownloadState();
}

class _DownloadState extends State<_DiagramDownloadButton> {
  bool busy = false;
  Map<String, Offset>? _compactPositions() {
    if (widget.notes.isNotEmpty ||
        widget.rects.isNotEmpty ||
        PacketTracerAdapter.intentLayoutFromNotes(widget.intent).isNotEmpty) {
      return null;
    }
    return compactTriangleSitePositions(widget.intent);
  }

  Future<void> save([String? site, bool compact = false]) async {
    if (busy) return;
    final compactPositions = compact ? _compactPositions() : null;
    if (compact && compactPositions == null) return;
    setState(() => busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final positions = site == null
          ? (compactPositions ?? widget.positions)
          : {
              for (final node in widget.intent.nodes)
                if (node.siteId?.trim() == site &&
                    widget.positions[node.name] != null)
                  node.name: widget.positions[node.name]!,
            };
      final notes = site == null
          ? widget.notes
          : const <({String text, Offset pos})>[];
      final rects = site == null
          ? widget.rects
          : const <({Rect rect, String label})>[];
      final bounds = TopologyFrame.fromPositions(positions, extraMargin: 48);
      var rect = bounds.origin & bounds.size;
      for (final note in notes) {
        rect = rect.expandToInclude(
          Rect.fromCenter(center: note.pos, width: 500, height: 120),
        );
      }
      for (final box in rects) {
        rect = rect.expandToInclude(box.rect.inflate(32));
      }
      // Repaint vector glyphs and text at up to 3x; never resample the viewport.
      // Bound raster memory for older Android devices.
      final scale = math.min(
        3.0,
        math.min(
          8192 / rect.longestSide,
          math.sqrt(12000000 / (rect.width * rect.height)),
        ),
      );
      if (!scale.isFinite || scale <= 0) {
        throw StateError('Invalid diagram size');
      }
      final w = math.max(1, (rect.width * scale).floor());
      final h = math.max(1, (rect.height * scale).floor());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(scale);
      TopologyDiagramPainter(
        intent: widget.intent,
        positions: {
          for (final e in positions.entries) e.key: e.value - rect.topLeft,
        },
        canvasNotes: [
          for (final n in notes) (text: n.text, pos: n.pos - rect.topLeft),
        ],
        canvasRects: [
          for (final b in rects)
            (label: b.label, rect: b.rect.shift(-rect.topLeft)),
        ],
        portLabelPositions: compactPositions == null
            ? const {}
            : {
                for (final e in compactTriangleUplinkLabelPositions(
                  widget.intent,
                  compactPositions,
                ).entries)
                  e.key: e.value - rect.topLeft,
              },
        showGrid: false,
      ).paint(canvas, rect.size);
      final picture = recorder.endRecording();
      final name =
          (site == null
                  ? (compact
                        ? '${widget.intent.projectName} - compact sites'
                        : widget.intent.projectName)
                  : '${widget.intent.projectName} - $site')
              .replaceAll(RegExp(r'[^\w؀-ۿ .-]'), '_')
              .trim();
      try {
        final image = await picture.toImage(w, h);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) throw StateError('PNG encoding failed');
          if (!mounted) return;
          final saved = await FileDialogs.instance.saveFile(
            fileName: '${name.isEmpty ? "network" : name}.png',
            bytes: data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            ),
            dialogTitle: 'Download network image',
            mimeType: 'image/png',
          );
          if (saved != null && mounted) {
            messenger?.showSnackBar(
              const SnackBar(
                content: LocalizedLabel(
                  'Network image saved.',
                  'حُفظت صورة الشبكة.',
                ),
              ),
            );
          }
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } catch (error) {
      debugPrint("Network PNG export failed: $error");
      if (mounted) {
        messenger?.showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Could not save the network image. Try again.',
              'تعذر حفظ صورة الشبكة. حاول مجددًا.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sites = {
      for (final node in widget.intent.nodes)
        if (node.siteId?.trim().isNotEmpty ?? false) node.siteId!.trim(),
    }.toList()..sort();
    if (sites.length >= 2) {
      return Material(
        color: kWorkspaceBackground,
        borderRadius: BorderRadius.circular(4),
        child: PopupMenuButton<int>(
          tooltip: localizedCopy(
            context,
            'Download network image (PNG)',
            'تنزيل صورة الشبكة بصيغة PNG',
          ),
          enabled: !busy,
          icon: const Icon(Icons.download_outlined),
          onSelected: (index) async =>
              save(index <= 0 ? null : sites[index - 1], index == -1),
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 0,
              child: LocalizedLabel(
                'Full network PNG',
                'صورة PNG للشبكة كاملة',
              ),
            ),
            if (_compactPositions() != null)
              const PopupMenuItem(
                value: -1,
                child: LocalizedLabel(
                  'Compact sites PNG',
                  'صورة PNG مختصرة للمواقع',
                ),
              ),
            for (var i = 0; i < sites.length; i++)
              PopupMenuItem(
                value: i + 1,
                child: LocalizedLabel.message(
                  '{0} only · internal links',
                  '{0} فقط · وصلات داخلية',
                  ['${sites[i]}'],
                ),
              ),
          ],
        ),
      );
    }
    return Material(
      color: kWorkspaceBackground,
      borderRadius: BorderRadius.circular(4),
      child: IconButton(
        tooltip: localizedCopy(
          context,
          'Download network image (PNG)',
          'تنزيل صورة الشبكة بصيغة PNG',
        ),
        icon: const Icon(Icons.download_outlined),
        color: kWorkspaceLabel,
        visualDensity: VisualDensity.compact,
        onPressed: busy ? null : save,
      ),
    );
  }
}
