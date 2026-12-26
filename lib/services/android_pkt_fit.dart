import 'dart:convert';

import '../models/network_intent.dart';

typedef AndroidSample = ({
  NetworkIntent? plan,
  List<String> omitted,
  String? blocker,
});

/// An independent companion draft. Only excess plain leaf clients are
/// candidates. Existing site, local network and VLAN placement define strata.
AndroidSample makeAndroidSample(
  NetworkIntent original, {
  required int targetCount,
}) {
  AndroidSample no(String why) => (plan: null, omitted: [], blocker: why);
  if (targetCount <= 0 || targetCount >= original.nodes.length) {
    return no('not-smaller');
  }
  final names = original.nodes.map((n) => n.name).toSet();
  if (names.length != original.nodes.length ||
      names.any((name) => name.isEmpty) ||
      original.accessLists.isNotEmpty ||
      original.natRules.isNotEmpty ||
      original.wirelessProfiles.isNotEmpty) {
    return no('complex-policy');
  }

  final adjacency = <String, List<NetLink>>{};
  for (final edge in original.links) {
    if (!names.contains(edge.a) || !names.contains(edge.b)) {
      return no('ambiguous');
    }
    adjacency.putIfAbsent(edge.a, () => []).add(edge);
    adjacency.putIfAbsent(edge.b, () => []).add(edge);
  }
  final infrastructure = {
    for (final node in original.nodes)
      if (node.type == 'switch' || node.type == 'router') node.name,
  };
  final references = jsonEncode([
    original.security.toJson(includeSecrets: false),
    original.prompts.map((p) => p.toJson()).toList(),
    original.routingInstances
        .map((p) => p.toJson(includeSecrets: false))
        .toList(),
    for (final n in original.nodes)
      if (n.serviceRules.isNotEmpty)
        n.toJson(includeSecrets: false)['serviceRules'],
  ]).toLowerCase();
  bool referenced(String token) =>
      token.isNotEmpty &&
      RegExp(
        r'(^|[^a-z0-9._-])' +
            RegExp.escape(token.toLowerCase()) +
            r'([^a-z0-9._-]|$)',
      ).hasMatch(references);

  final strata = <(String?, String, int?, String, String), List<String>>{};
  final addresses = <String, List<InterfaceAddr>>{};
  for (final row in original.addressing) {
    addresses.putIfAbsent(row.node, () => []).add(row);
  }
  final typedClients = original.interfaces.map((i) => i.device).toSet();
  for (final n in original.nodes) {
    final edges = adjacency[n.name] ?? const [];
    if ((n.type != 'pc' && n.type != 'laptop') ||
        n.services.isNotEmpty ||
        n.serviceRules.isNotEmpty ||
        n.mgmtIp != null ||
        edges.length != 1 ||
        typedClients.contains(n.name) ||
        referenced(n.name)) {
      continue;
    }
    final wire = edges.single;
    final peer = wire.a == n.name ? wire.b : wire.a;
    final port = wire.a == n.name ? wire.bIf : wire.aIf;
    if (!infrastructure.contains(peer)) continue;
    final ip = addresses[n.name] ?? const [];
    if (ip.length > 1 ||
        ip.any(
          (a) =>
              a.ip6Cidr?.isNotEmpty == true ||
              referenced(a.ipCidr.split('/').first),
        )) {
      continue;
    }
    final access = original.interfaces
        .where(
          (r) =>
              r.device == peer &&
              NetworkIntent.ifaceKey(r.iface) == NetworkIntent.ifaceKey(port),
        )
        .toList();
    if (access.length > 1 ||
        access.any((r) => r.trunkAllowedVlans.isNotEmpty)) {
      continue;
    }
    // Keep a representative per explicit site / access device / VLAN / IPv4
    // network. Exclude ambiguous manual addresses rather than grouping them.
    final cidr = ip.isEmpty ? '' : ip.single.ipCidr;
    final split = cidr.split('/');
    final length = split.length == 2 ? int.tryParse(split[1]) : null;
    String subnet = '';
    if (cidr.isNotEmpty) {
      final octets = split.first.split('.').map(int.tryParse).toList();
      if (length == null ||
          length < 0 ||
          length > 32 ||
          octets.length != 4 ||
          octets.any((o) => o == null || o < 0 || o > 255)) {
        continue;
      }
      var bits = 0;
      for (final o in octets) {
        bits = (bits << 8) | o!;
      }
      subnet = '${bits >> (32 - length)}/$length';
    }
    (strata[(
              n.siteId,
              peer,
              access.firstOrNull?.accessVlan,
              subnet,
              n.type,
            )] ??=
            [])
        .add(n.name);
  }
  final omit = <String>{};
  final needed = original.nodes.length - targetCount;
  for (final group in strata.values) {
    for (final name in group.skip(1)) {
      if (omit.length == needed) break;
      omit.add(name);
    }
    if (omit.length == needed) break;
  }
  if (omit.length != needed) return no('protected-endpoints');

  final sample = original.copyWith(
    projectName: '${original.projectName} (Android sample)',
    nodes: [
      for (final n in original.nodes)
        if (!omit.contains(n.name)) n,
    ],
    links: [
      for (final w in original.links)
        if (!omit.contains(w.a) && !omit.contains(w.b)) w,
    ],
    addressing: [
      for (final a in original.addressing)
        if (!omit.contains(a.node)) a,
    ],
    layout: {
      for (final e in original.layout.entries)
        if (!omit.contains(e.key)) e.key: e.value,
    },
    notes: [
      ...original.notes,
      'Android sample only: ${omit.length} clients intentionally omitted. Verify the artifact independently.',
    ],
  );
  return (plan: sample, omitted: omit.toList(growable: false), blocker: null);
}
