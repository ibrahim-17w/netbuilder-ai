/// Interpret only facts present in pasted IOS output. Saving or applying any
/// CLI configuration is a separate operation.
class LabShowOutput {
  const LabShowOutput._();

  static List<String> review(
    String text, {
    Iterable<int> requiredVlans = const [],
  }) {
    final findings = <String>[];
    final rows = text.replaceAll('\r', '').split('\n');
    var allowedSection = false;
    final trunkRows = <(String, Set<int>)>[];
    for (final line in rows) {
      if (RegExp(
        r'^\s*Port\s+Vlans allowed on trunk\s*$',
        caseSensitive: false,
      ).hasMatch(line)) {
        allowedSection = true;
        continue;
      }
      if (RegExp(r'^\s*Port\s+', caseSensitive: false).hasMatch(line)) {
        allowedSection = false;
      }
      if (!allowedSection) continue;
      final match = RegExp(
        r'^\s*(\S+\d)\s+(none|\d+(?:-\d+)?(?:,\d+(?:-\d+)?)*)\s*$',
        caseSensitive: false,
      ).firstMatch(line);
      if (match != null) {
        trunkRows.add((match.group(1)!, _vlans(match.group(2)!)));
      }
    }
    for (final (port, allowed) in trunkRows) {
      final absent = requiredVlans
          .where((vlan) => !allowed.contains(vlan))
          .toList();
      findings.add(
        requiredVlans.isEmpty
            ? '$port permits ${allowed.isEmpty ? 'no VLANs' : 'VLANs ${allowed.take(24).join(', ')}${allowed.length > 24 ? ' and more' : ''}'}. Compare this with the intended VLANs and the peer port.'
            : absent.isEmpty
            ? '$port lists the required VLANs in its allowed section. Check the peer and the forwarding section before testing traffic.'
            : '$port is missing VLAN ${absent.join(', ')} from its allowed list. Confirm the peer port and inspect `show running-config interface $port` before making a change.',
      );
    }
    final neighbors = RegExp(
      r'^\s*(\d{1,3}(?:\.\d{1,3}){3})\s+\d+\s+(FULL|2WAY|2-WAY|INIT|EXSTART|EXCHANGE|LOADING|DOWN)\b',
      multiLine: true,
      caseSensitive: false,
    ).allMatches(text);
    for (final row in neighbors) {
      final state = row.group(2)!.toUpperCase();
      final next = switch (state) {
        'FULL' =>
          'The adjacency is full in this output. Check advertised routes with `show ip route ospf`.',
        '2-WAY' || '2WAY' =>
          'This can be normal between two DROTHERs on a broadcast segment. Check the network type and DR/BDR role.',
        'EXSTART' ||
        'EXCHANGE' => 'Compare interface MTU and network type on both ends.',
        _ =>
          'Check matching area, timers, network type and the link with `show ip ospf interface` on both ends.',
      };
      findings.add('OSPF neighbor ${row.group(1)} reports $state. $next');
    }
    final helpers = RegExp(
      r'^\s*ip helper-address\s+(\d{1,3}(?:\.\d{1,3}){3})\s*$',
      multiLine: true,
      caseSensitive: false,
    ).allMatches(text).map((row) => row.group(1)!).toSet();
    if (helpers.isNotEmpty) {
      findings.add(
        'This output configures DHCP relay to ${helpers.join(', ')}. Confirm the helper is on the client-facing Layer 3 interface, then verify a client lease and the server’s return route.',
      );
    }
    if (RegExp(
      r'IP address\s+Client-ID|IP address\s+Hardware address',
      caseSensitive: false,
    ).hasMatch(text)) {
      findings.add(
        'This is a DHCP binding table. Compare the lease with the client MAC and subnet. Paste the client-facing interface configuration and relay address to trace a missing lease.',
      );
    }
    for (final row in RegExp(
      r'Packets:\s*Sent\s*=\s*(\d+),\s*Received\s*=\s*(\d+),\s*Lost\s*=\s*(\d+)',
      caseSensitive: false,
    ).allMatches(text)) {
      findings.add(
        'The pasted ping summary reports ${row.group(2)}/${row.group(1)} replies. Record the source device and destination with the result.',
      );
    }
    return findings;
  }

  static Set<int> _vlans(String value) {
    final ids = <int>{};
    for (final item in value.split(',')) {
      final ends = item.split('-').map(int.tryParse).toList();
      final first = ends.first;
      final last = ends.last;
      if (first == null ||
          last == null ||
          first < 1 ||
          last > 4094 ||
          last < first) {
        continue;
      }
      for (var vlan = first; vlan <= last; vlan++) {
        ids.add(vlan);
      }
    }
    return ids;
  }
}
