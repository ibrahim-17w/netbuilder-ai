import 'network_math.dart';

typedef DepartmentDemand = ({String name, String hosts, String growth});

/// Validate every row before returning a complete plan. Growth is reserved
/// host slots, not an estimate of unallocated addresses outside subnets.
({List<VlsmAllocation> allocations, String? error}) planDepartments(
  String base,
  List<DepartmentDemand> demands,
) {
  failure(String message) =>
      (allocations: const <VlsmAllocation>[], error: message);
  if (!RegExp(r'^\d+\.\d+\.\d+\.\d+/\d+$').hasMatch(base) ||
      NetworkMath.facts(base)['ok'] != true) {
    return failure('Enter a valid IPv4 CIDR block.');
  }
  if (demands.isEmpty) return failure('Add at least one department.');
  final requirements = <({String name, int hosts})>[];
  final names = <String>{};
  for (final (index, item) in demands.indexed) {
    final name = item.name.trim();
    final hosts = int.tryParse(item.hosts);
    final growth = item.growth.trim().isEmpty ? 0 : int.tryParse(item.growth);
    if (name.isEmpty || !names.add(name.toLowerCase())) {
      return failure('Row ${index + 1}: enter a unique department name.');
    }
    if (hosts == null ||
        hosts < 1 ||
        hosts > 4294967294 ||
        growth == null ||
        growth < 0 ||
        growth > 4294967294 - hosts) {
      return failure(
        '$name: enter positive current hosts and a nonnegative growth reserve.',
      );
    }
    requirements.add((name: name, hosts: hosts + growth));
  }
  final allocations = NetworkMath.vlsm(base, requirements);
  if (allocations.length != requirements.length ||
      allocations.any(
        (a) => a.network.isEmpty || a.usableHosts < a.hostsRequested,
      )) {
    return failure(
      'These departments and their growth reserves do not fit. No partial plan was generated.',
    );
  }
  return (allocations: allocations, error: null);
}
