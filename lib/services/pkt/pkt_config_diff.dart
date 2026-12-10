import '../../models/network_intent.dart';

/// Per-device redacted command/property diff preview derived from a list of
/// surgical `.pkt` fix ops (`fix_cli`, `host_port`, `server_service`).
class PktDeviceDiff {
  final String device;
  final List<String> additions;
  final List<String> removals;
  final List<String> notes;

  const PktDeviceDiff({
    required this.device,
    this.additions = const [],
    this.removals = const [],
    this.notes = const [],
  });
}

class PktConfigDiff {
  const PktConfigDiff._();

  static List<PktDeviceDiff> preview(List<Map<String, dynamic>> fixes) {
    final grouped =
        <String, ({List<String> add, List<String> rem, List<String> notes})>{};

    ({List<String> add, List<String> rem, List<String> notes}) bucketFor(
      String device,
    ) {
      return grouped.putIfAbsent(
        device,
        () => (add: <String>[], rem: <String>[], notes: <String>[]),
      );
    }

    for (final raw in fixes) {
      final device = NetworkIntent.redactSecrets(
        '${raw['device'] ?? 'Device'}',
      ).trim();
      final bucket = bucketFor(device.isEmpty ? 'Device' : device);

      final cli = raw['fix_cli'];
      if (cli is List) {
        for (final line in cli) {
          final cmd = NetworkIntent.redactSecrets('$line').trim();
          if (cmd.isEmpty) continue;
          if (cmd.toLowerCase().startsWith('no ')) {
            bucket.rem.add(cmd);
          } else {
            bucket.add.add(cmd);
          }
        }
      }

      final hostPort = raw['host_port'];
      if (hostPort is Map) {
        final iface = '${hostPort['interface'] ?? 'FastEthernet0'}'.trim();
        final ip = '${hostPort['ip'] ?? ''}'.trim();
        final mask = '${hostPort['mask'] ?? ''}'.trim();
        final gw = '${hostPort['gateway'] ?? ''}'.trim();
        final dns = '${hostPort['dns'] ?? ''}'.trim();
        final dhcp = hostPort['dhcp'] == true;
        if (dhcp) {
          bucket.add.add('interface $iface: ip address dhcp');
        } else if (ip.isNotEmpty) {
          bucket.add.add(
            'interface $iface: ip address $ip${mask.isEmpty ? '' : ' $mask'}',
          );
        }
        if (gw.isNotEmpty) bucket.add.add('default-gateway $gw');
        if (dns.isNotEmpty) bucket.add.add('dns-server $dns');
      }

      final serverSvc = raw['server_service'];
      if (serverSvc is Map) {
        final kind =
            '${serverSvc['service'] ?? serverSvc['kind'] ?? 'service'}';
        final pool = '${serverSvc['poolName'] ?? ''}'.trim();
        final startIp = '${serverSvc['startIp'] ?? ''}'.trim();
        final gw = '${serverSvc['gateway'] ?? ''}'.trim();
        final desc = [
          'service $kind',
          if (pool.isNotEmpty) 'pool=$pool',
          if (startIp.isNotEmpty) 'start=$startIp',
          if (gw.isNotEmpty) 'gw=$gw',
        ].join(' ');
        bucket.add.add(NetworkIntent.redactSecrets(desc));
      }

      final note = NetworkIntent.redactSecrets('${raw['text'] ?? ''}').trim();
      if (note.isNotEmpty && bucket.add.isEmpty && bucket.rem.isEmpty) {
        bucket.notes.add(note);
      }
    }

    return [
      for (final entry in grouped.entries)
        PktDeviceDiff(
          device: entry.key,
          additions: List<String>.unmodifiable(entry.value.add),
          removals: List<String>.unmodifiable(entry.value.rem),
          notes: List<String>.unmodifiable(entry.value.notes),
        ),
    ];
  }
}
