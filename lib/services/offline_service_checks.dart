import '../models/network_intent.dart';
import 'device_cli_simulator.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';

enum OfflineService { dhcp, dns, http }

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
}) {
  OfflineServiceResult result(OfflineEvidence evidence, String detail) =>
      (evidence: evidence, detail: detail);
  final server = plan.nodes.where((n) => n.name == target).firstOrNull;
  if (server == null || !plan.nodes.any((n) => n.name == source)) {
    return result(OfflineEvidence.unknown, 'Choose hosts from this plan.');
  }
  if (service == OfflineService.dhcp) {
    final lease = DeviceCliSession.offlineLeaseEvidence(plan, source);
    if (lease == null) {
      return result(
        OfflineEvidence.unknown,
        'No lease was observed in this simulated plan. A configured pool or successful ping is not a lease.',
      );
    }
    if (lease.server != target) {
      return result(
        OfflineEvidence.absent,
        'The modeled lease came from ${lease.server}, not $target.',
      );
    }
    return result(
      OfflineEvidence.modeled,
      '$source has simulated lease ${lease.ip} from $target, pool ${lease.pool}. No live DHCP exchange.',
    );
  }
  if (!server.services.contains(service.name)) {
    return result(
      OfflineEvidence.absent,
      '$target does not declare ${service.name.toUpperCase()} in this plan.',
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
        'No explicit DNS records were modeled on $target.',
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
        'No explicit IPv4 DNS record for $q on $target.',
      );
    }
    return result(
      OfflineEvidence.modeled,
      'Explicit DNS record: $q → ${addresses.join(', ')}. A DNS response was not tested.',
    );
  }
  final rules = server.serviceRules['http'];
  if (rules is Map && rules['on'] == false) {
    return result(
      OfflineEvidence.absent,
      'HTTP is explicitly disabled on $target in this model.',
    );
  }
  return result(
    OfflineEvidence.unknown,
    'HTTP is declared on $target, but there is no modeled response. A successful ping is not an HTTP response.',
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
