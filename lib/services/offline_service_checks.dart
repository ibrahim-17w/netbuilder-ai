import '../models/network_intent.dart';
import 'device_cli_simulator.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';

enum OfflineService { dhcp, dns, http, isolation }

enum OfflineEvidence { modeled, absent, unknown }

typedef OfflineServiceResult = ({OfflineEvidence evidence, String detail});

/// Pure plan checks. An ICMP result is deliberately not evidence about
/// application services. No socket, HTTP client or external resolver.
OfflineServiceResult checkOfflineService({
  required NetworkIntent plan,
  required String source,
  required String target,
  required OfflineService service,
  String record = '',
  String? expectedAddress,
}) {
  OfflineServiceResult result(OfflineEvidence evidence, String detail) =>
      (evidence: evidence, detail: detail);
  final normalizedSource = source.trim().toLowerCase();
  final normalizedTarget = target.trim().toLowerCase();
  final sources = plan.nodes
      .where((n) => n.name.toLowerCase() == normalizedSource)
      .toList();
  final targets = plan.nodes
      .where((n) => n.name.toLowerCase() == normalizedTarget)
      .toList();
  if (sources.length != 1 ||
      targets.length != 1 ||
      normalizedSource == normalizedTarget) {
    return result(
      OfflineEvidence.unknown,
      'Choose two distinct, unambiguous hosts from this plan.',
    );
  }
  final sourceName = sources.single.name;
  final server = targets.single;
  final targetName = server.name;
  if (service == OfflineService.isolation) {
    final forward = TopologyReasoner.explain(
      plan: plan,
      from: sourceName,
      to: targetName,
      target: 'Check directed ICMP isolation',
    );
    final verdict = forward.ladder.lastOrNull;
    if (verdict?.check == 'ACL' && verdict?.blocked == true) {
      return result(
        OfflineEvidence.modeled,
        'The modeled ICMP request from $sourceName to $targetName meets an explicit ACL deny. ${verdict!.detail} Reverse-initiated traffic and other protocols are not established.',
      );
    }
    if (forward.reachable == true) {
      return result(
        OfflineEvidence.absent,
        'The model permits this ICMP exchange between $sourceName and $targetName. Intended $sourceName → $targetName ICMP isolation is not present.',
      );
    }
    return result(
      OfflineEvidence.unknown,
      'No explicit policy deny was demonstrated for $sourceName → $targetName. An unavailable route, down link or timeout is not proof of isolation.',
    );
  }
  final expected = expectedAddress == null
      ? null
      : NetworkTools.ipToInt(expectedAddress);
  if (expectedAddress != null && expected == null) {
    return result(
      OfflineEvidence.unknown,
      'Enter a valid expected IPv4 address.',
    );
  }
  if (service == OfflineService.dhcp) {
    final lease = DeviceCliSession.offlineLeaseEvidence(plan, sourceName);
    if (lease == null) {
      return result(
        OfflineEvidence.unknown,
        'No lease was observed in this simulated plan. A configured pool or successful ping is not a lease.',
      );
    }
    if (lease.server.toLowerCase() != normalizedTarget) {
      return result(
        OfflineEvidence.absent,
        'The modeled lease came from ${lease.server}, not $targetName.',
      );
    }
    if (expected != null && NetworkTools.ipToInt(lease.ip) != expected) {
      return result(
        OfflineEvidence.absent,
        'The simulated lease is ${lease.ip}, not $expectedAddress, on $targetName.',
      );
    }
    return result(
      OfflineEvidence.modeled,
      '$sourceName has simulated lease ${lease.ip} from $targetName, pool ${lease.pool}. No live DHCP exchange.',
    );
  }
  if (!server.services.any((s) => s.trim().toLowerCase() == service.name)) {
    return result(
      OfflineEvidence.absent,
      '$targetName does not declare ${service.name.toUpperCase()} in this plan.',
    );
  }
  if (service == OfflineService.dns) {
    final q = record.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (q.isEmpty) {
      return result(OfflineEvidence.unknown, 'Enter a hostname to check.');
    }
    final rules = server.serviceRules['dns'];
    final records = rules is Map ? rules['records'] : null;
    if (records is! List) {
      return result(
        OfflineEvidence.unknown,
        'No explicit DNS records were modeled on $targetName.',
      );
    }
    final addresses = <String>{
      for (final row in records)
        if (row is Map &&
            '${row['name']}'.toLowerCase().replaceFirst(RegExp(r'\.$'), '') ==
                q &&
            NetworkTools.ipToInt('${row['address']}') != null)
          '${row['address']}',
    };
    if (addresses.isEmpty) {
      return result(
        OfflineEvidence.absent,
        'No explicit IPv4 DNS record for $q on $targetName.',
      );
    }
    if (expected != null &&
        !addresses.any((a) => NetworkTools.ipToInt(a) == expected)) {
      return result(
        OfflineEvidence.absent,
        '$targetName records $q as ${addresses.join(', ')}, not $expectedAddress.',
      );
    }
    return result(
      OfflineEvidence.modeled,
      'Explicit DNS record on $targetName: $q → ${addresses.join(', ')}. Client resolver choice, DNS response and HTTP service were not tested.',
    );
  }
  final rules = server.serviceRules['http'];
  if (rules is Map && rules['on'] == false) {
    return result(
      OfflineEvidence.absent,
      'HTTP is explicitly disabled on $targetName in this model.',
    );
  }
  return result(
    OfflineEvidence.unknown,
    'HTTP is declared on $targetName, but there is no modeled response. A successful ping is not an HTTP response.',
  );
}

({ReachabilityVerdict baseline, ReachabilityVerdict replay})
replayOfflineLinkLoss({
  required NetworkIntent plan,
  required String from,
  required String to,
  required int linkIndex,
}) {
  if (linkIndex < 0 || linkIndex >= plan.links.length) {
    throw RangeError.index(linkIndex, plan.links);
  }
  ReachabilityVerdict explain(NetworkIntent snapshot) =>
      TopologyReasoner.explain(
        plan: snapshot,
        from: from,
        to: to,
        target: 'offline',
      );
  return (
    baseline: explain(plan),
    replay: explain(
      plan.copyWith(
        links: [
          for (final (i, link) in plan.links.indexed)
            if (i != linkIndex) link,
        ],
      ),
    ),
  );
}
