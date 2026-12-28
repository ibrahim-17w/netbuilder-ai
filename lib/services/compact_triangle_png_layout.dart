import 'dart:ui';
import '../models/network_intent.dart';

/// Presentation-only option for a small routed three-site triangle. Never
/// returns coordinates for a pinned/imported layout or a different topology.
Map<String, Offset>? compactTriangleSitePositions(NetworkIntent intent) {
  if (intent.layout.isNotEmpty ||
      intent.planningSource != 'local' ||
      intent.nodes.length > 78) {
    return null;
  }
  final groups = <String, List<NetNode>>{};
  final byName = <String, NetNode>{};
  for (final n in intent.nodes) {
    final site = n.siteId?.trim() ?? '';
    if (site.isEmpty || byName.containsKey(n.name)) return null;
    byName[n.name] = n;
    groups.putIfAbsent(site, () => []).add(n);
  }
  if (groups.length != 3) return null;
  final sites = groups.keys.toList()..sort();
  final routers = <String>[], switches = <String>[], hosts = <List<String>>[];
  for (final site in sites) {
    final g = groups[site]!;
    final r = g.where((n) => n.type == 'router').toList();
    final s = g.where((n) => n.type == 'switch').toList();
    final p = g.where((n) => n.type == 'pc').map((n) => n.name).toList()
      ..sort();
    if (r.length != 1 ||
        s.length != 1 ||
        p.isEmpty ||
        p.length > 24 ||
        g.length != p.length + 2) {
      return null;
    }
    routers.add(r.single.name);
    switches.add(s.single.name);
    hosts.add(p);
  }
  final seen = <String>{};
  String pair(String a, String b) =>
      a.compareTo(b) <= 0 ? '$a\u0000$b' : '$b\u0000$a';
  final allowed = <String>{
    for (var i = 0; i < 3; i++) pair(routers[i], routers[(i + 1) % 3]),
    for (var i = 0; i < 3; i++) pair(routers[i], switches[i]),
    for (var i = 0; i < 3; i++)
      for (final pc in hosts[i]) pair(switches[i], pc),
  };
  for (final l in intent.links) {
    final k = pair(l.a, l.b);
    if (!allowed.contains(k) || !seen.add(k)) return null;
  }
  if (seen.length != allowed.length) return null;
  final result = <String, Offset>{};
  const spacingX = 128.0, spacingY = 85.0;
  const centers = [430.0, 170.0, 690.0];
  final topRows = (hosts[0].length + 3) ~/ 4;
  final topRouter = (topRows - 1) * spacingY + 220;
  final lowerRouter = topRouter + 170;
  for (var i = 0; i < 3; i++) {
    final anchor = centers[i], routerY = i == 0 ? topRouter : lowerRouter;
    result[routers[i]] = Offset(anchor, routerY);
    result[switches[i]] = Offset(anchor, routerY + (i == 0 ? -95 : 95));
    for (var k = 0; k < hosts[i].length; k++) {
      final row = k ~/ 4, index = k % 4;
      final width = (hosts[i].length - row * 4).clamp(1, 4);
      final x = anchor + (index - (width - 1) / 2) * spacingX;
      final y = i == 0 ? row * spacingY : routerY + 220 + row * spacingY;
      result[hosts[i][k]] = Offset(x, y);
    }
  }
  return result;
}

/// Presentation-only label rails for the compact copy. Keys are exact device
/// and interface names; endpoint labels are never removed or abbreviated.
Map<(String, String), Offset> compactTriangleUplinkLabelPositions(
  NetworkIntent intent,
  Map<String, Offset> positions,
) {
  final types = {for (final n in intent.nodes) n.name: n.type};
  final result = <(String, String), Offset>{};
  for (final r in intent.nodes.where((n) => n.type == 'router')) {
    final centre = positions[r.name];
    if (centre == null) continue;
    final transit = <({String peer, String port})>[];
    NetLink? lan;
    for (final l in intent.links) {
      if (l.a != r.name && l.b != r.name) continue;
      final left = l.a == r.name;
      final peer = left ? l.b : l.a;
      if (types[peer] == 'router') {
        transit.add((peer: peer, port: left ? l.aIf : l.bIf));
      }
      if (types[peer] == 'switch') lan = l;
    }
    if (lan == null || transit.length != 2) continue;
    final swName = lan.a == r.name ? lan.b : lan.a;
    final sw = positions[swName];
    if (sw == null || sw.dy == centre.dy) continue;
    final dir = sw.dy > centre.dy ? 1.0 : -1.0;
    transit.sort(
      (a, b) => positions[a.peer]!.dx.compareTo(positions[b.peer]!.dx),
    );
    result[(r.name, transit[0].port)] = centre + Offset(-106, -43 * dir);
    result[(r.name, transit[1].port)] = centre + Offset(106, -43 * dir);
    result[(r.name, lan.a == r.name ? lan.aIf : lan.bIf)] =
        centre + Offset(74, 34 * dir);
    result[(swName, lan.a == r.name ? lan.bIf : lan.aIf)] =
        sw + Offset(-74, -34 * dir);
  }
  return result;
}
