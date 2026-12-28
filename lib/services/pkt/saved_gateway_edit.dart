import '../network_tools.dart';

/// A narrowly scoped, evidence-backed edit to one saved static host.
abstract final class SavedGatewayEdit {
  static final _lead = RegExp(
    r'^(?:please\s+)?(?:(?:can|could|would)\s+you\s+)?'
    r'(?:change|set|update|correct|fix|replace)\s+',
    caseSensitive: false,
  );
  static final _change = RegExp(
    r'\b(?:gateway|gw)\s+from\b',
    caseSensitive: false,
  );
  static const _address = r'(\d{1,3}(?:\.\d{1,3}){3})';
  static final _before = RegExp(
    r"""^(?:the\s+)?([A-Za-z0-9_-]+)(?:['’]s)?\s+"""
    r'(?:default[\s-]+)?(?:gateway|gw)\s+from\s+'
    '$_address'
    r'\s+to\s+'
    '$_address'
    r'[.!?]?$',
    caseSensitive: false,
  );
  static final _after = RegExp(
    r'^(?:the\s+)?(?:default[\s-]+)?(?:gateway|gw)\s+'
    r'(?:on|for)\s+([A-Za-z0-9_-]+)\s+from\s+'
    '$_address'
    r'\s+to\s+'
    '$_address'
    r'[.!?]?$',
    caseSensitive: false,
  );

  static bool refersToTransition(String text) => _change.hasMatch(text);

  static ({String message, Map<String, dynamic>? fix})? review(
    String text,
    Map<String, dynamic> analysis,
  ) {
    final trimmed = text.trim();
    final leading = _lead.firstMatch(trimmed);
    if (leading == null || !refersToTransition(trimmed)) return null;
    final request = trimmed.substring(leading.end);
    final m = _before.firstMatch(request) ?? _after.firstMatch(request);
    if (m == null) {
      return (
        message:
            'No edit staged. Specify one gateway change on one host, '
            'for example: Change PC1 gateway from 192.168.1.2 to 192.168.1.1.',
        fix: null,
      );
    }
    final host = m.group(1)!;
    final oldGateway = m.group(2)!;
    final newGateway = m.group(3)!;
    final oldIp = NetworkTools.ipToInt(oldGateway);
    final newIp = NetworkTools.ipToInt(newGateway);
    if (oldIp == null || newIp == null) {
      return (
        message: 'No edit staged. Enter valid IPv4 gateway addresses.',
        fix: null,
      );
    }
    final row = _staticEndpoint(analysis, host);
    if (row == null) {
      return (
        message:
            'No edit staged. I need one unambiguous saved static IPv4 '
            'interface on $host. DHCP clients get their gateway from a DHCP server.',
        fix: null,
      );
    }
    final name = '${row['device']}';
    final current = '${row['gateway'] ?? ''}';
    if (NetworkTools.ipToInt(current) != oldIp) {
      return (
        message:
            'No edit staged. The saved gateway on $name is '
            '${current.isEmpty ? 'missing' : current}, not $oldGateway.',
        fix: null,
      );
    }
    if (oldIp == newIp) {
      return (
        message: '$name already has gateway $newGateway. No edit needed.',
        fix: null,
      );
    }
    final ip = NetworkTools.ipToInt('${row['ip']}')!;
    final mask = NetworkTools.ipToInt('${row['mask']}')!;
    final network = ip & mask;
    final last = network | (0xffffffff ^ mask);
    if (newIp <= network || newIp >= last || newIp == ip) {
      return (
        message:
            'No edit staged. $newGateway must be a usable address on '
            '${row['ip']} / ${row['mask']} and cannot be $name’s own address.',
        fix: null,
      );
    }
    final iface = '${row['name'] ?? ''}';
    return (
      message:
          '$name${iface.isEmpty ? '' : ' ($iface)'} default gateway: '
          '$current → $newGateway. IP address and subnet mask stay unchanged.',
      fix: {
        'device': name,
        'host_port': {'gateway': newGateway},
        'expect_saved_gateway': {
          'gateway': current,
          'name': iface,
          'ip': row['ip'],
          'mask': row['mask'],
        },
        'text': '$name: default gateway $current → $newGateway',
      },
    );
  }

  /// Recheck the saved source when approving, not just the chat snapshot.
  /// Also used on the written copy to check its gateway, IP and mask.
  static bool matches(
    Map<String, dynamic> analysis,
    Map<String, dynamic> fix, {
    required bool repaired,
  }) {
    final expected = fix['expect_saved_gateway'];
    if (expected is! Map) return false;
    final row = _staticEndpoint(analysis, '${fix['device']}');
    if (row == null) return false;
    final op = fix['host_port'];
    if (op is! Map || op.length != 1) return false;
    final gateway = repaired ? op['gateway'] : expected['gateway'];
    return gateway is String &&
        '${row['gateway'] ?? ''}' == gateway &&
        '${row['name'] ?? ''}' == expected['name'] &&
        row['ip'] == expected['ip'] &&
        row['mask'] == expected['mask'];
  }

  static Map? _staticEndpoint(Map<String, dynamic> analysis, String host) {
    final lower = host.toLowerCase();
    final devices = ((analysis['devices'] as List?) ?? const [])
        .whereType<Map>()
        .where((d) => '${d['name']}'.toLowerCase() == lower)
        .toList();
    if (devices.length != 1 ||
        !RegExp(
          r'pc|laptop|server|printer',
          caseSensitive: false,
        ).hasMatch('${devices.single['type']}')) {
      return null;
    }
    final interfaces = ((analysis['interfaces'] as List?) ?? const [])
        .whereType<Map>()
        .where((row) => '${row['device']}'.toLowerCase() == lower)
        .toList();
    if (interfaces.length != 1) return null;
    final row = interfaces.single;
    if (row['dhcp'] != false) return null;
    final ip = NetworkTools.ipToInt('${row['ip']}');
    final mask = NetworkTools.ipToInt('${row['mask']}');
    if (ip == null || ip == 0 || mask == null || mask == 0) return null;
    final wildcard = 0xffffffff ^ mask;
    if (wildcard < 3 || (wildcard & (wildcard + 1)) != 0) return null;
    return row;
  }
}
