import '../models/network_intent.dart';
import 'address_csv_import.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';

class WorksheetAllocation {
  const WorksheetAllocation(
    this.device,
    this.port,
    this.cidr,
    this.requiredHosts,
  );
  final String device, port, cidr, requiredHosts;
}

class SubnetWorksheetResult {
  const SubnetWorksheetResult(this.plan, this.lines, this.errors);
  final NetworkIntent? plan;
  final List<String> lines, errors;

  factory SubnetWorksheetResult.review(
    NetworkIntent plan,
    List<WorksheetAllocation> selected,
  ) {
    if (selected.isEmpty) {
      return const SubnetWorksheetResult(null, [], [
        'Select at least one allocation.',
      ]);
    }
    if (selected.length > 100) {
      return const SubnetWorksheetResult(null, [], [
        'Review up to 100 allocations at a time.',
      ]);
    }
    final errors = <String>{};
    final lines = <String>[];
    final csv = StringBuffer('device,port,ipv4,prefix\n');
    final moved = {
      for (final row in selected) (row.device, ptPortName(row.port)),
    };
    final proposed = <(String, String, SubnetInfo)>[];
    String field(String s) => '"${s.replaceAll('"', '""')}"';

    for (final row in selected) {
      final cidr = row.cidr.trim();
      final n = NetworkTools.subnet(cidr);
      final parts = cidr.split('/');
      final count = int.tryParse(row.requiredHosts.trim());
      final name = '${row.device} ${row.port}';
      if (n == null ||
          parts.length != 2 ||
          row.device.contains('\n') ||
          row.port.contains('\n')) {
        errors.add('$name: enter a valid IPv4 host address and prefix.');
        continue;
      }
      final ip = NetworkTools.ipToInt(parts.first);
      if (n.prefix < 31 &&
          (ip == NetworkTools.ipToInt(n.network) ||
              ip == NetworkTools.ipToInt(n.broadcast))) {
        errors.add(
          '$name: network and broadcast addresses cannot be assigned to a host.',
        );
      }
      if (count == null || count < 1 || count > n.usableHosts) {
        errors.add(
          '$name: required capacity must be between 1 and ${n.usableHosts} usable hosts.',
        );
      }
      proposed.add((name, cidr, n));
      lines.add(
        '$name: ${n.network}/${n.prefix}, ${n.usableHosts} usable hosts; assign $cidr.',
      );
      csv.writeln(
        '${field(row.device)},${field(row.port)},${parts.first},${parts.last}',
      );
    }

    bool overlaps(SubnetInfo a, SubnetInfo b) {
      if (a.network == b.network && a.prefix == b.prefix) return false;
      return NetworkTools.ipToInt(a.network)! <=
              NetworkTools.ipToInt(b.broadcast)! &&
          NetworkTools.ipToInt(b.network)! <=
              NetworkTools.ipToInt(a.broadcast)!;
    }

    final untouched = <(String, SubnetInfo)>[];
    for (final row in plan.addressing) {
      if (moved.contains((row.node, ptPortName(row.iface)))) continue;
      final net = NetworkTools.subnet(row.ipCidr);
      if (net != null) untouched.add(('${row.node} ${row.iface}', net));
    }
    for (var i = 0; i < proposed.length; i++) {
      final (name, _, net) = proposed[i];
      for (var j = 0; j < i; j++) {
        if (overlaps(net, proposed[j].$3)) {
          errors.add(
            '$name overlaps ${proposed[j].$1} with a different network or prefix.',
          );
        }
      }
      for (final (other, current) in untouched) {
        if (overlaps(net, current)) {
          errors.add('$name overlaps the existing allocation on $other.');
        }
      }
    }
    if (errors.isNotEmpty) {
      return SubnetWorksheetResult(null, lines, errors.toList());
    }
    final draft = AddressImportPreview.parse(plan, csv.toString());
    if (draft.errors.isNotEmpty) {
      return SubnetWorksheetResult(null, lines, draft.errors);
    }
    return SubnetWorksheetResult(
      draft.plan,
      lines,
      draft.plan == null ? const ['No address changes.'] : const [],
    );
  }
}
