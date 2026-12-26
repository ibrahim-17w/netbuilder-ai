import '../models/network_intent.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

typedef CablePortSwap = ({
  String device,
  String firstPort,
  String secondPort,
  NetLink second,
  List<NetLink> links,
});

/// Swap two cable plugs only on one shared device. Port configuration stays
/// with the physical port. Never guesses cable identity or creates a link.
List<CablePortSwap> cablePortSwaps(
  NetworkIntent plan,
  NetLink first,
  String? Function(NetLink) cableKind,
) {
  if (!first.exactPorts || !plan.links.contains(first) || first.a == first.b) {
    return const [];
  }
  String port(NetLink l, String name) => l.a == name ? l.aIf : l.bIf;
  NetLink move(NetLink l, String node, String target) => NetLink(
    a: l.a,
    aIf: l.a == node ? target : l.aIf,
    b: l.b,
    bIf: l.b == node ? target : l.bIf,
    cable: l.cable,
    exactPorts: true,
    dce: l.dce,
  );
  bool legal(NetLink l) {
    final hardware = PacketTracerCatalog.instance.cable(cableKind(l));
    if (hardware == null) return false;
    final aa = plan.nodes.where((n) => n.name == l.a).toList();
    final bb = plan.nodes.where((n) => n.name == l.b).toList();
    if (aa.length != 1 || bb.length != 1) return false;
    final a = aa.single, b = bb.single;
    final av = PtHardwareCheck.variantsForNode(a),
        bv = PtHardwareCheck.variantsForNode(b);
    if (av.isEmpty || bv.isEmpty) return false;
    final ap = av.map(
      (v) => v.ports
          .where((p) => ptPortName(p.name) == ptPortName(l.aIf))
          .firstOrNull,
    );
    final bp = bv.map(
      (v) => v.ports
          .where((p) => ptPortName(p.name) == ptPortName(l.bIf))
          .firstOrNull,
    );
    // With ambiguous unpinned variants each must support both exact plugs;
    // do not pick a different card to make the swap look valid.
    return ap.every(
      (pa) =>
          pa != null &&
          bp.every(
            (pb) =>
                pb != null &&
                hardware.mismatch(
                      pa,
                      pb,
                      modulesA: PtHardwareCheck.installedModules(a),
                      modulesB: PtHardwareCheck.installedModules(b),
                    ) ==
                    null,
          ),
    );
  }

  final counts = <(String, String), int>{};
  for (final link in plan.wiredLinks) {
    for (final end in [
      (link.a, ptPortName(link.aIf)),
      (link.b, ptPortName(link.bIf)),
    ]) {
      counts.update(end, (x) => x + 1, ifAbsent: () => 1);
    }
  }
  final results = <CablePortSwap>[];
  for (final second in plan.links) {
    if (!second.exactPorts ||
        identical(first, second) ||
        second.a == second.b) {
      continue;
    }
    for (final node in {first.a, first.b}.intersection({second.a, second.b})) {
      final a = port(first, node), b = port(second, node);
      if (a.isEmpty || b.isEmpty || ptPortName(a) == ptPortName(b)) continue;
      if (counts[(node, ptPortName(a))] != 1 ||
          counts[(node, ptPortName(b))] != 1) {
        continue;
      }
      final firstMoved = move(first, node, b),
          secondMoved = move(second, node, a);
      if (!legal(firstMoved) || !legal(secondMoved)) continue;
      results.add((
        device: node,
        firstPort: a,
        secondPort: b,
        second: second,
        links: [
          for (final link in plan.links)
            if (identical(link, first))
              firstMoved
            else if (identical(link, second))
              secondMoved
            else
              link,
        ],
      ));
    }
  }
  return results;
}
