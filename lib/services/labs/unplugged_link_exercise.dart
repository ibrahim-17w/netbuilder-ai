import 'dart:collection';

import '../../models/network_intent.dart';

/// Read-only wiring exercise. Device and cable objects are never changed;
/// each alternative ignores at most one edge of this private projection.
final class UnpluggedLinkExercise {
  static const maxDevices = 500;
  static const maxCables = 1500;
  final List<String> devices;
  final List<NetLink> cables;
  final bool supported;
  final Map<String, List<int>> _edges;

  UnpluggedLinkExercise._(
    this.devices,
    this.cables,
    this._edges,
    this.supported,
  );

  static bool isNetworkWire(NetLink link) {
    final excluded = RegExp(
      r'^(?:wi.?fi|wlan|wireless|bluetooth|console|con(?:sole)?[0-9]*|aux(?:iliary)?[0-9]*|rs.?232|virtual|none)',
      caseSensitive: false,
    );
    return ![
      link.cable ?? '',
      link.aIf,
      link.bIf,
    ].any((value) => excluded.hasMatch(value.trim()));
  }

  factory UnpluggedLinkExercise(NetworkIntent plan) {
    if (plan.nodes.length > maxDevices || plan.links.length > maxCables) {
      return UnpluggedLinkExercise._(const [], const [], const {}, false);
    }
    final names = <String>{for (final node in plan.nodes) node.name}.toList()
      ..sort();
    final known = names.toSet();
    final cables = <NetLink>[
      for (final link in plan.wiredLinks)
        if (link.a != link.b &&
            isNetworkWire(link) &&
            known.contains(link.a) &&
            known.contains(link.b))
          link,
    ];
    final edges = <String, List<int>>{for (final name in names) name: []};
    for (var i = 0; i < cables.length; i++) {
      edges[cables[i].a]!.add(i);
      edges[cables[i].b]!.add(i);
    }
    return UnpluggedLinkExercise._(
      List.unmodifiable(names),
      List.unmodifiable(cables),
      edges,
      true,
    );
  }

  /// Shortest physical route by cable count, not a forwarding/IP trace.
  List<String> path(String from, String to, {int? omittedCable}) {
    if (!supported ||
        from == to ||
        !_edges.containsKey(from) ||
        !_edges.containsKey(to)) {
      return const [];
    }
    if (omittedCable != null) RangeError.checkValidIndex(omittedCable, cables);
    final previous = <String, String?>{from: null};
    final queue = Queue<String>()..add(from);
    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      if (current == to) {
        final reversed = <String>[];
        String? step = current;
        while (step != null) {
          reversed.add(step);
          step = previous[step];
        }
        return List.unmodifiable(reversed.reversed);
      }
      for (final index in _edges[current]!) {
        if (index == omittedCable) continue;
        final edge = cables[index];
        final next = edge.a == current ? edge.b : edge.a;
        if (previous.containsKey(next)) continue;
        previous[next] = current;
        queue.add(next);
      }
    }
    return const [];
  }
}
