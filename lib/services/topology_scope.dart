import '../models/network_intent.dart';

typedef TopologyScope = ({String? site, int? vlan});

class TopologyScopeIndex {
  TopologyScopeIndex(NetworkIntent plan) {
    for (final node in plan.nodes) {
      final site = node.siteId?.trim();
      if (site != null && site.isNotEmpty) {
        (_sites[site] ??= {}).add(node.name);
      }
    }
    void put(String name, int? vlan) {
      if (vlan != null && vlan >= 1 && vlan <= 4094) {
        (_vlans[vlan] ??= {}).add(name);
      }
    }

    for (final iface in plan.interfaces) {
      if (iface.mode == 'access') put(iface.device, iface.accessVlan);
      if (iface.mode == 'trunk') {
        for (final vlan in iface.trunkAllowedVlans) {
          put(iface.device, vlan);
        }
        put(iface.device, iface.nativeVlan);
      }
    }
    for (final wifi in plan.wirelessProfiles) {
      put(wifi.device, wifi.vlan);
    }
  }

  final _sites = <String, Set<String>>{};
  final _vlans = <int, Set<String>>{};
  List<String> get sites => _sites.keys.toList()..sort();
  List<int> get vlans => _vlans.keys.toList()..sort();
  Set<String>? matching(TopologyScope scope) {
    final siteNodes = scope.site == null
        ? null
        : _sites[scope.site] ?? const <String>{};
    final vlanNodes = scope.vlan == null
        ? null
        : _vlans[scope.vlan] ?? const <String>{};
    return siteNodes == null
        ? vlanNodes
        : vlanNodes == null
        ? siteNodes
        : siteNodes.intersection(vlanNodes);
  }
}
