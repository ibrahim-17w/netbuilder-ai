import '../models/network_intent.dart';
import 'network_tools.dart';
import 'ipv6_tools.dart';
import 'packet_tracer/catalog.dart';

enum InterfaceFamilies {
  ipv4Only('IPv4 only'),
  ipv6Only('IPv6 only'),
  dualStack('Dual-stack'),
  unaddressed('Unaddressed');

  final String label;
  const InterfaceFamilies(this.label);
}

typedef AddressCoverageRow = ({
  String device,
  String iface,
  InterfaceFamilies family,
  List<String> ipv4,
  List<String> ipv6,
  int invalid,
});

abstract final class InterfaceAddressCoverage {
  static List<AddressCoverageRow> fromPlan(NetworkIntent plan) {
    final names = plan.nodes.map((n) => n.name).toSet();
    final seen =
        <
          (String, String),
          ({String shown, Set<String> v4, Set<String> v6, List<int> invalid})
        >{};
    ({String shown, Set<String> v4, Set<String> v6, List<int> invalid})? port(
      String node,
      String iface,
    ) {
      if (!names.contains(node) || iface.trim().isEmpty) return null;
      return seen.putIfAbsent(
        (node, ptPortName(iface)),
        () => (
          shown: iface.trim(),
          v4: <String>{},
          v6: <String>{},
          invalid: <int>[0],
        ),
      );
    }

    for (final a in plan.addressing) {
      final row = port(a.node, a.iface);
      if (row == null) continue;
      final v4 = a.ipCidr.trim();
      final v6 = (a.ip6Cidr ?? '').trim();
      if (v4.isNotEmpty) {
        if (NetworkTools.parseCidr(v4) != null) {
          row.v4.add(v4);
        } else {
          row.invalid[0]++;
        }
      }
      if (v6.isNotEmpty) {
        final parts = v6.split('/');
        final prefix = parts.length == 2 ? int.tryParse(parts[1]) : null;
        if (prefix != null &&
            prefix >= 0 &&
            prefix <= 128 &&
            parts[0].contains(':') &&
            Ipv6Tools.parse(parts[0]) != null) {
          row.v6.add(v6);
        } else {
          row.invalid[0]++;
        }
      }
    }
    for (final i in plan.interfaces) {
      port(i.device, i.iface);
    }
    for (final link in plan.links) {
      port(link.a, link.aIf);
      port(link.b, link.bIf);
    }
    final result =
        <AddressCoverageRow>[
          for (final e in seen.entries)
            (
              device: e.key.$1,
              iface: e.value.shown,
              family: e.value.v4.isNotEmpty && e.value.v6.isNotEmpty
                  ? InterfaceFamilies.dualStack
                  : e.value.v4.isNotEmpty
                  ? InterfaceFamilies.ipv4Only
                  : e.value.v6.isNotEmpty
                  ? InterfaceFamilies.ipv6Only
                  : InterfaceFamilies.unaddressed,
              ipv4: List.unmodifiable(e.value.v4.toList()..sort()),
              ipv6: List.unmodifiable(e.value.v6.toList()..sort()),
              invalid: e.value.invalid.single,
            ),
        ]..sort((a, b) {
          final node = a.device.toLowerCase().compareTo(b.device.toLowerCase());
          return node != 0
              ? node
              : a.iface.toLowerCase().compareTo(b.iface.toLowerCase());
        });
    return List.unmodifiable(result);
  }
}
