import 'dart:io';
import '../models/network_intent.dart';
import 'address_csv_import.dart';
import 'local_plan_preflight.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';

class IpRenumberReview {
  const IpRenumberReview(this.result, this.evidence);
  final AddressImportPreview result;
  final List<String> evidence;

  factory IpRenumberReview.inspect(
    NetworkIntent plan,
    InterfaceAddr target,
    String cidr, {
    required bool ipv6,
  }) {
    final raw = cidr.trim().split('/');
    if (raw.length != 2 ||
        (ipv6 != raw.first.contains(':')) ||
        raw.any((item) => item.contains(RegExp(r'[,\r\n"]')))) {
      return const IpRenumberReview(
        AddressImportPreview(null, [], [
          'Enter an address and prefix in the selected address family.',
        ]),
        [],
      );
    }
    String quote(String s) => '"${s.replaceAll('"', '""')}"';
    final preview = AddressImportPreview.parse(
      plan,
      'device,port,${ipv6 ? 'ipv6' : 'ipv4'},prefix\n'
      '${quote(target.node)},${quote(target.iface)},${raw.first},${raw.last}',
    );
    if (preview.plan == null) return IpRenumberReview(preview, const []);
    final original = ipv6 ? target.ip6Cidr ?? '' : target.ipCidr;
    final previous = original.split('/').first;
    bool exact(Object? candidate) {
      if (candidate is! String || previous.isEmpty) return false;
      final a = InternetAddress.tryParse(previous);
      final b = InternetAddress.tryParse(candidate.trim());
      if (a == null || b == null || a.type != b.type) return false;
      return a.rawAddress.toString() == b.rawAddress.toString();
    }

    final next = preview.plan!.addressing.firstWhere(
      (a) =>
          a.node == target.node &&
          ptPortName(a.iface) == ptPortName(target.iface),
    );
    if (!ipv6) {
      final subnet = NetworkTools.subnet(next.ipCidr);
      final numeric = NetworkTools.parseCidr(next.ipCidr)?.$1;
      if (subnet != null &&
          subnet.prefix < 31 &&
          (numeric == NetworkTools.ipToInt(subnet.network) ||
              numeric == NetworkTools.ipToInt(subnet.broadcast))) {
        return const IpRenumberReview(
          AddressImportPreview(null, [], [
            'Use a usable host address, not the subnet or broadcast address.',
          ]),
          [],
        );
      }
    }
    final hints = <String>{};
    final proposedAddress = (ipv6 ? next.ip6Cidr! : next.ipCidr)
        .split('/')
        .first;
    final proposed = PlanReservation(
      'ip',
      '$proposedAddress/${ipv6 ? 128 : 32}',
      '',
    );
    for (final reserved in PlanReservation.of(plan)) {
      if (proposed.overlaps(reserved)) {
        hints.add(
          'The new address is inside planned reserve ${reserved.range} (${reserved.label}).',
        );
      }
    }
    bool sameSubnet(String cidr, String other) {
      final fields = cidr.split('/');
      final prefix = fields.length == 2 ? int.tryParse(fields.last) : null;
      if (prefix == null || prefix < 0 || prefix > (ipv6 ? 128 : 32)) {
        return false;
      }
      final a = ipv6 ? NetworkMath.ipv6ToBig(fields.first) : null;
      final b = ipv6 ? NetworkMath.ipv6ToBig(other) : null;
      final av4 = ipv6 ? null : NetworkTools.ipToInt(fields.first);
      final bv4 = ipv6 ? null : NetworkTools.ipToInt(other);
      if (ipv6) {
        return a != null &&
            b != null &&
            (a >> (128 - prefix)) == (b >> (128 - prefix));
      }
      return av4 != null &&
          bv4 != null &&
          (av4 >> (32 - prefix)) == (bv4 >> (32 - prefix));
    }

    for (final peer in plan.addressing) {
      if (peer == target) continue;
      final peerIp = (ipv6 ? peer.ip6Cidr ?? '' : peer.ipCidr).split('/').first;
      if (sameSubnet(original, peerIp) &&
          !sameSubnet(ipv6 ? next.ip6Cidr! : next.ipCidr, peerIp)) {
        hints.add(
          'Previously on this subnet: ${peer.node} ${peer.iface}. Actual reachability is not inferred.',
        );
      }
    }
    for (final route in plan.routingInstances) {
      for (final entry in route.staticRoutes) {
        if (exact(entry.nextHop)) {
          hints.add(
            'Explicit static next hop on ${route.device}, for ${entry.prefix}/${entry.prefixLength}: ${entry.nextHop}.',
          );
        }
        final oldPrefixLength = int.tryParse(original.split('/').last);
        final newCidr = ipv6 ? next.ip6Cidr! : next.ipCidr;
        if (oldPrefixLength == entry.prefixLength &&
            sameSubnet(original, entry.prefix) &&
            (int.tryParse(newCidr.split('/').last) != oldPrefixLength ||
                !sameSubnet(newCidr, entry.prefix))) {
          hints.add(
            'Explicit static destination on ${route.device}: ${entry.prefix}/${entry.prefixLength} covers the old subnet.',
          );
        }
      }
    }
    void inspectService(Object? value, String path) {
      if (value is Map) {
        for (final entry in value.entries) {
          final key = entry.key.toString();
          if (const {
                'gateway',
                'defaultGateway',
                'helperAddress',
                'ipHelperAddress',
              }.contains(key) &&
              exact(entry.value)) {
            hints.add(
              'Explicit ${key == 'gateway' ? 'gateway' : key} in $path: ${entry.value}.',
            );
          } else if (entry.value is Map || entry.value is List) {
            inspectService(entry.value, '$path / $key');
          }
        }
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) {
          inspectService(value[i], '$path #${i + 1}');
        }
      }
    }

    for (final node in plan.nodes) {
      inspectService(node.serviceRules, node.name);
      if (exact(node.mgmtIp)) {
        hints.add(
          'Explicit management address on ${node.name}: ${node.mgmtIp}.',
        );
      }
    }
    return IpRenumberReview(preview, hints.toList());
  }
}
