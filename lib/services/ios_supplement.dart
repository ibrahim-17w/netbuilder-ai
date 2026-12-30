/// Additional IOS statements. Treat imported project fields as untrusted.
abstract final class IosSupplement {
  static bool isBlock(String scope) => RegExp(
    r'^(?:line (?:vty|con|console|aux) \d{1,3}(?: \d{1,3})?|router (?:rip|(?:ospf|eigrp|bgp) \d{1,10}))$',
  ).hasMatch(scope);
  static bool valid(String scope, String line) {
    if (scope.isNotEmpty &&
        !isBlock(scope) &&
        !RegExp(r'^[a-zA-Z][a-zA-Z0-9./:-]{0,63}$').hasMatch(scope)) {
      return false;
    }
    if (line.length > 512 ||
        RegExp(
          r'[^ -~]|[;|!]|(?:password|secret|community|token|credential|passphrase|key|username|authentication|private|radius|tacacs|snmp|crypto)',
          caseSensitive: false,
        ).hasMatch(line)) {
      return false;
    }
    final words = line
        .toLowerCase()
        .replaceFirst(RegExp('^no '), '')
        .split(' ');
    if (scope.startsWith('line ')) {
      return {
        'login',
        'exec-timeout',
        'transport',
        'access-class',
        'logging',
        'history',
        'privilege',
        'session-limit',
        'speed',
        'databits',
        'stopbits',
        'parity',
        'flowcontrol',
        'motd-banner',
      }.contains(words.first);
    }
    if (scope.startsWith('router ')) {
      return {
        'area',
        'auto-cost',
        'auto-summary',
        'default-information',
        'distance',
        'log-adjacency-changes',
        'metric',
        'router-id',
        'timers',
        'version',
        'redistribute',
        'maximum-paths',
        'neighbor',
      }.contains(words.first);
    }
    return (scope.isEmpty
            ? 'ip ipv6 vtp cdp clock lldp logging mac-address-table ntp spanning-tree port-channel priority-list queue-list'
            : 'ip ipv6 arp bandwidth cdp clock delay duplex encapsulation fair-queue frame-relay hold-queue keepalive mac-address mdix mls mtu power priority-group service-policy spanning-tree speed storm-control tx-ring-limit zone-member switchport standby channel-group channel-protocol')
        .split(' ')
        .contains(words.first);
  }

  static Map<String, List<String>> read(Object? data) {
    final result = <String, List<String>>{};
    if (data is Map) {
      for (final e in data.entries) {
        final key = e.key.toString();
        if (e.value is! List) continue;
        final lines = (e.value as List)
            .whereType<String>()
            .where((l) => valid(key, l))
            .toSet()
            .toList();
        if (lines.isNotEmpty) result[key] = lines;
      }
    }
    return result;
  }

  static void put(List<String> lines, String line) {
    final body = line.toLowerCase().replaceFirst(RegExp('^no '), '');
    final prefix = RegExp(
      r'^(vtp (?:mode|version|domain)|ip ssh version|duplex|speed|bandwidth|mtu|delay|clock rate|channel-protocol|ip nat|ip default-gateway|login|transport (?:input|output|preferred)|exec-timeout|privilege level|history size|router-id|maximum-paths|version)(?: |$)',
    ).firstMatch(body)?[1];
    final side = body == 'ip nat inside' || body == 'ip nat outside';
    lines.removeWhere((l) {
      final prior = l.toLowerCase().replaceFirst(RegExp('^no '), '');
      if (side) return prior == 'ip nat inside' || prior == 'ip nat outside';
      return prior == body ||
          prefix != null &&
              prefix != 'ip nat' &&
              (prior == prefix || prior.startsWith('$prefix '));
    });
    lines.add(line);
  }
}
