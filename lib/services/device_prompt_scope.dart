import '../models/network_intent.dart';
import 'dhcp_pool_plan.dart';

/// A closed, single-device context projection, never edit authorization. Any
/// unrecognized wording, compound request, or ambiguous identity stays broad.
class DevicePromptScope {
  final String device;
  final Map<String, dynamic> facts;
  const DevicePromptScope._(this.device, this.facts);

  static const _id = r'([a-z][a-z0-9_-]{0,63})';
  static const _field =
      r'(?:default\s+gateway|gateway|gw|ip(?:v4)?(?:\s+address)?)';
  static const _ip = r'(?:\d{1,3}\.){3}\d{1,3}';
  static final _patterns = [
    RegExp(
      '^(?:what is|show|check|get)\\s+(?:the\\s+)?$_field\\s+(?:of|on|for)\\s+$_id[?.!]?\$',
      caseSensitive: false,
    ),
    RegExp(
      '^(?:what is|show|check|get)\\s+$_id(?:[’\']s)?\\s+$_field[?.!]?\$',
      caseSensitive: false,
    ),
    RegExp(
      '^(?:set|change|update|correct)\\s+(?:the\\s+)?$_field\\s+(?:of|on|for)\\s+$_id\\s+(?:from\\s+$_ip\\s+)?to\\s+$_ip[.!]?\$',
      caseSensitive: false,
    ),
    RegExp(
      '^(?:set|change|update|correct)\\s+$_id(?:[’\']s)?\\s+$_field\\s+(?:from\\s+$_ip\\s+)?to\\s+$_ip[.!]?\$',
      caseSensitive: false,
    ),
    RegExp(
      '^(?:اعرض|ما هي|ما هو)\\s+(?:البوابة(?: الافتراضية)?|عنوان (?:IP|الجهاز))\\s+(?:للجهاز\\s+)?$_id[؟?!.]?\$',
      caseSensitive: false,
    ),
    RegExp(
      '^(?:غير|غيّر|اضبط)\\s+البوابة(?: الافتراضية)?\\s+(?:للجهاز\\s+)?$_id\\s+(?:من\\s+$_ip\\s+)?(?:إلى|الى)\\s+$_ip[.!]?\$',
      caseSensitive: false,
    ),
  ];
  static final _rename = RegExp(
    '^rename\\s+$_id\\s+to\\s+$_id[.!]?\$',
    caseSensitive: false,
  );

  static DevicePromptScope? select(
    String userText, {
    NetworkIntent? plan,
    Map<String, dynamic>? capture,
  }) {
    final q = userText.trim().replaceFirst(
      RegExp(r'^please\s+', caseSensitive: false),
      '',
    );
    if (q.isEmpty || q.length > 220) return null;
    final renamed = _rename.firstMatch(q);
    final match =
        renamed ??
        _patterns
            .map((p) => p.firstMatch(q))
            .whereType<RegExpMatch>()
            .firstOrNull;
    if (match == null) return null;
    final id = match.group(1)!.toLowerCase();
    bool same(Object? value) => value is String && value.toLowerCase() == id;
    final newName = renamed?.group(2)?.toLowerCase();
    // An IP reassignment can conflict with another device. Leave that
    // broad unless we have project-wide duplicate-address evidence.
    final editsAddress =
        newName == null &&
        RegExp(
          r'^(?:set|change|update|correct)\s+',
          caseSensitive: false,
        ).hasMatch(q) &&
        !RegExp(r'\bgateway\b|\bgw\b', caseSensitive: false).hasMatch(q);
    if (editsAddress) return null;
    if (capture != null) {
      final all = capture['devices'];
      if (all is! List) return null;
      final rows = all
          .whereType<Map>()
          .where((d) => same(d['name']))
          .take(2)
          .toList();
      if (rows.length != 1) return null;
      final row = rows.single;
      // A saved snapshot has a bounded inventory. A missing destination name
      // is not proof of availability; use normal handling for renames.
      if (newName != null) return null;
      if (capture['interfaces'] is! List) return null;
      final addresses = (capture['interfaces'] as List)
          .whereType<Map>()
          .where((a) => same(a['device']))
          .take(9)
          .toList();
      if (addresses.isEmpty || addresses.length > 8) return null;
      return DevicePromptScope._(row['name'] as String, {
        'scope': 'named device only',
        'source': 'saved file snapshot, not live state',
        'name': row['name'],
        if (row['type'] is String) 'type': row['type'],
        'interfaces': [
          for (final a in addresses)
            {
              for (final k in ['name', 'ip', 'mask', 'gateway', 'dhcp'])
                if (a[k] is String || a[k] is bool) k: a[k],
            },
        ],
      });
    }
    if (plan == null) return null;
    final matches = plan.nodes.where((n) => same(n.name)).take(2).toList();
    if (matches.length != 1) return null;
    final node = matches.single;
    final rows = plan.addressing
        .where((a) => a.node == node.name)
        .take(9)
        .toList();
    if (newName == null && (rows.isEmpty || rows.length > 8)) return null;
    final gwQuery = RegExp(
      r'\bgateway\b|\bgw\b|البوابة',
      caseSensitive: false,
    ).hasMatch(q);
    if (gwQuery &&
        (rows.length != 1 ||
            !const [
              'pc',
              'server',
              'laptop',
            ].contains(node.type.toLowerCase()))) {
      return null;
    }
    final endpoint = gwQuery
        ? DhcpPoolPlan.endpointIpConfig(plan, node.name)
        : null;
    return DevicePromptScope._(node.name, {
      'scope': 'named device only',
      'source': 'current plan, not live state',
      'name': node.name,
      'type': node.type,
      if (newName != null)
        'requestedNameInUse': plan.nodes.any(
          (n) => n.name.toLowerCase() == newName,
        ),
      if (newName == null)
        'interfaces': [
          for (final a in rows) {'name': a.iface, 'ipCidr': a.ipCidr},
        ],
      if (endpoint != null) 'plannedGateway': endpoint['gw'],
      if (endpoint?['dhcp'] == 'true') 'dhcp': true,
    });
  }
}
