import '../models/network_intent.dart';
import 'network_tools.dart';

/// Offline IOS pools belong to a particular node in a particular saved lab.
class CliDhcpPool {
  const CliDhcpPool(this.name, this.settings);
  final String name;
  final Map<String, String> settings;
  static const key = 'cliDhcpPools';

  static List<CliDhcpPool> read(NetNode node) {
    final data = node.serviceRules[key];
    if (data is! List) return [];
    return [
      for (final row in data.whereType<Map>())
        if (row['name'] is String && row['settings'] is Map)
          CliDhcpPool(row['name'] as String, {
            for (final e in (row['settings'] as Map).entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
          }),
    ];
  }

  Map<String, dynamic> toJson() => {'name': name, 'settings': settings};
  List<String> get config => [
    'ip dhcp pool $name',
    for (final e in settings.entries) ' ${e.key} ${e.value}',
    'exit',
  ];
  static int? maskPrefix(String mask) {
    final bits = NetworkTools.ipToInt(mask);
    if (bits == null) return null;
    final inverse = (~bits) & 0xffffffff;
    if ((inverse & (inverse + 1)) != 0) return null;
    return 32 - inverse.bitLength;
  }

  SubnetInfo? get network {
    final parts = settings['network']?.split(' ');
    if (parts == null || parts.length != 2) return null;
    final prefix = maskPrefix(parts[1]);
    if (prefix == null || prefix > 30) return null;
    return NetworkTools.subnet('${parts[0]}/$prefix');
  }

  static Duration? parseLease(String? value) {
    if (value == 'infinite') return null;
    final parts = (value ?? '1').split(' ').map(int.tryParse).toList();
    if (parts.isEmpty ||
        parts.length > 3 ||
        parts.any((n) => n == null || n < 0)) {
      return null;
    }
    final days = parts[0]!,
        hours = parts.length > 1 ? parts[1]! : 0,
        minutes = parts.length > 2 ? parts[2]! : 0;
    if (days > 365 || hours > 23 || minutes > 59) return null;
    final duration = Duration(days: days, hours: hours, minutes: minutes);
    return duration == Duration.zero ? null : duration;
  }

  String? validate() {
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,64}$').hasMatch(name))
      return '% Invalid DHCP pool name.';
    for (final entry in settings.entries) {
      if (const {
        'network',
        'default-router',
        'dns-server',
        'domain-name',
        'lease',
      }.contains(entry.key))
        continue;
      final code = int.tryParse(
        RegExp(r'^option ([1-9]\d{0,2})$').firstMatch(entry.key)?.group(1) ??
            '',
      );
      final fields = entry.value.split(' ');
      if (code == null ||
          code > 254 ||
          fields.first != 'ip' ||
          fields.length < 2 ||
          fields.length > 9 ||
          fields.skip(1).any((field) {
            final ip = NetworkTools.ipToInt(field);
            return !RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(field) ||
                ip == null ||
                ip == 0 ||
                ip >= 0xe0000000;
          }))
        return '% Use option <1-254> ip followed by one to eight unicast IPv4 addresses.';
    }
    if (settings.containsKey('network')) {
      final subnet = network;
      if (subnet == null ||
          subnet.network != settings['network']!.split(' ').first) {
        return '% Enter an aligned IPv4 network and contiguous mask with usable client addresses.';
      }
    }
    for (final key in ['default-router', 'dns-server']) {
      final ip = settings[key];
      if (ip == null) continue;
      final addr = NetworkTools.ipToInt(ip);
      if (addr == null || addr == 0 || addr >= 0xe0000000) {
        return '% Enter one valid unicast IPv4 address.';
      }
      final subnet = network;
      if (key == 'default-router' &&
          subnet != null &&
          (addr < NetworkTools.ipToInt(subnet.firstHost)! ||
              addr > NetworkTools.ipToInt(subnet.lastHost)!)) {
        return '% Default router must be a usable address in this pool.';
      }
    }
    final domain = settings['domain-name'];
    if (domain != null &&
        (domain.length > 253 ||
            domain
                .split('.')
                .any(
                  (label) => !RegExp(
                    r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$',
                  ).hasMatch(label),
                ))) {
      return '% Invalid domain name.';
    }
    final lease = settings['lease'];
    if (lease != null && lease != 'infinite' && parseLease(lease) == null) {
      return '% Use lease <days 0-365> [hours 0-23] [minutes 0-59], or infinite.';
    }
    return null;
  }
}
