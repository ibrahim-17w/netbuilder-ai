import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/network_intent.dart';
import 'topology_draft_store.dart';

enum DesignInvariant { devices, addresses, cables }

typedef InvariantLoss = ({DesignInvariant kind, String detail});

abstract final class DesignInvariantReview {
  static String _storageKey(String scope) =>
      'netbuilder.design_invariants.v1.${LocalProjectScope.storageKey(scope)}';

  static Future<Set<DesignInvariant>> read(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final names = prefs.getStringList(_storageKey(scope)) ?? [];
    return DesignInvariant.values.where((v) => names.contains(v.name)).toSet();
  }

  static Future<bool> write(String scope, Set<DesignInvariant> flags) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setStringList(
      _storageKey(scope),
      flags.map((v) => v.name).toList(),
    );
  }

  static List<InvariantLoss> losses(
    NetworkIntent before,
    NetworkIntent after,
    Set<DesignInvariant> enabled,
  ) {
    final result = <InvariantLoss>[];
    String key(String value) => value.trim().toLowerCase();
    void compare<T>(
      DesignInvariant kind,
      Iterable<T> oldItems,
      Iterable<T> newItems,
      String Function(T) identity,
      String Function(T) label,
    ) {
      if (!enabled.contains(kind)) return;
      final remaining = <String, int>{};
      for (final item in newItems) {
        remaining.update(identity(item), (n) => n + 1, ifAbsent: () => 1);
      }
      for (final item in oldItems) {
        final id = identity(item);
        final n = remaining[id] ?? 0;
        if (n > 0) {
          remaining[id] = n - 1;
        } else {
          result.add((kind: kind, detail: label(item)));
        }
      }
    }

    compare(
      DesignInvariant.devices,
      before.nodes,
      after.nodes,
      (n) => jsonEncode([key(n.name), key(n.type)]),
      (n) => n.name,
    );
    Iterable<({String node, String iface, String address})> assigned(
      NetworkIntent plan,
    ) sync* {
      for (final address in plan.addressing) {
        for (final ip in [address.ipCidr, address.ip6Cidr]) {
          if (ip != null && ip.trim().isNotEmpty) {
            yield (node: address.node, iface: address.iface, address: ip);
          }
        }
      }
    }

    compare(
      DesignInvariant.addresses,
      assigned(before),
      assigned(after),
      (a) => jsonEncode([key(a.node), key(a.iface), key(a.address)]),
      (a) => '${a.node} · ${a.iface} · ${a.address}',
    );
    compare(
      DesignInvariant.cables,
      before.links,
      after.links,
      (l) {
        final ends = [
          jsonEncode([key(l.a), key(l.aIf)]),
          jsonEncode([key(l.b), key(l.bIf)]),
        ]..sort();
        return jsonEncode([ends, key(l.cable ?? 'copper')]);
      },
      (l) => '${l.a}:${l.aIf} ↔ ${l.b}:${l.bIf}',
    );
    return result;
  }
}
