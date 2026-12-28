import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../labs/lab_evidence.dart';

/// Evidence is for a single saved lab. A matching subnet alone does not prove
/// a shared broadcast domain, an active gateway or a working return route.
class PktRouteEvidence {
  static List<({String device, String port, int vlan, LabIpv4 cidr})> _owners(
    Map<String, dynamic> snapshot,
  ) {
    final out = <({String device, String port, int vlan, LabIpv4 cidr})>[];
    for (final d
        in (snapshot['devices'] as List? ?? const []).whereType<Map>()) {
      for (final row
          in (d['routerVlanInterfaces'] as List? ?? const [])
              .whereType<Map>()) {
        final cidr = LabIpv4.cidrOf(
          '${row['ip'] ?? ''}',
          '${row['mask'] ?? ''}',
        );
        final vlan = int.tryParse('${row['dot1qVlan'] ?? ''}');
        if (cidr == null || vlan == null || vlan < 1 || vlan > 4094) continue;
        out.add((
          device: '${d['name']}',
          port: '${row['name']}',
          vlan: vlan,
          cidr: LabIpv4.tryParse(cidr)!,
        ));
      }
    }
    return out;
  }

  static List<String> warnings(
    Map<String, dynamic> snapshot, {
    bool arabic = false,
  }) {
    final owners = _owners(snapshot)
      ..sort((a, b) => a.cidr.network.compareTo(b.cidr.network));
    final out = <String>[];
    for (var i = 0; i < owners.length; i++) {
      final a = owners[i];
      final end = a.cidr.network | (0xffffffff ^ a.cidr.mask);
      for (
        var j = i + 1;
        j < owners.length && owners[j].cidr.network <= end;
        j++
      ) {
        final b = owners[j];
        if (a.device == b.device && a.port == b.port) continue;
        final pair =
            '${a.device} ${a.port} (VLAN ${a.vlan}) / ${b.device} ${b.port} (VLAN ${b.vlan})';
        out.add(
          arabic
              ? 'تداخل نطاقات محفوظة: $pair. تحقّق من البوابة ومجال الطبقة الثانية؛ قد يكون التصميم مقصوداً.'
              : 'Saved VLAN prefix overlap: $pair. Verify gateway and Layer 2 domain; redundancy or isolated use can be intentional. No change applied.',
        );
        if (out.length == 8) return out;
      }
    }
    return out;
  }

  static String ownersFor(Map<String, dynamic> snapshot, String? ip) {
    final target = LabIpv4.tryParse(ip ?? '');
    if (target == null) return '';
    return _owners(snapshot)
        .where((e) => (target.address & e.cidr.mask) == e.cidr.network)
        .map((e) => '${e.device} ${e.port} (VLAN ${e.vlan})')
        .take(8)
        .join('; ');
  }

  /// Only infer a direction for which endpoint address/mask/gateway evidence
  /// exists. Do not pass the cable graph off as a routed hop sequence.
  static String direction(
    Map<String, dynamic> snapshot,
    String from,
    String? fromIp,
    String to,
    String? toIp, {
    bool arabic = false,
  }) {
    String tr(String en, String ar) => arabic ? ar : en;
    final ips = (snapshot['interfaces'] as List? ?? const [])
        .whereType<Map>()
        .where(
          (r) => r['device'] == from && fromIp != null && r['ip'] == fromIp,
        )
        .toList();
    final dest = LabIpv4.tryParse(toIp ?? '');
    final prefixes = ips
        .map((r) => LabIpv4.cidrOf('${r['ip']}', '${r['mask']}'))
        .whereType<String>()
        .toSet();
    final prefix = prefixes.length == 1
        ? LabIpv4.tryParse(prefixes.single)
        : null;
    if (prefix == null || dest == null) {
      return '$from → ? → $to (${tr('endpoint prefix unknown', 'نطاق الطرف غير معروف')})';
    }
    if ((dest.address & prefix.mask) == prefix.network) {
      return '$from → $to (${tr('on-link by source mask; VLAN delivery unverified', 'مسار محلي حسب القناع؛ لم يتم التحقق من VLAN')})';
    }
    final gw = gateway(snapshot, from, fromIp);
    if (gw == null) {
      return '$from → ? → $to (${tr('gateway unknown', 'البوابة غير معروفة')})';
    }
    final names = <String>{
      for (final owner in _owners(snapshot))
        if (owner.cidr.address == LabIpv4.tryParse(gw)?.address) owner.device,
      for (final r
          in (snapshot['interfaces'] as List? ?? const []).whereType<Map>())
        if (r['ip'] == gw && r['device'] != null) r['device'].toString(),
    };
    final first =
        '$from → $gw${names.isEmpty ? '' : ' [${names.take(5).join(' / ')}]'}';
    final owner = names.length == 1 ? names.single : null;
    final local =
        owner != null &&
        _owners(snapshot).any(
          (r) =>
              r.device == owner &&
              (dest.address & r.cidr.mask) == r.cidr.network,
        );
    if (local) {
      return '$first → $to (${tr('gateway has a matching interface; delivery unverified', 'للبوابة واجهة ضمن نطاق الوجهة؛ التسليم غير مثبت')})';
    }
    return '$first → ? → $to (${tr('intermediate forwarding not established', 'مسار التوجيه الوسيط غير مثبت')})';
  }

  static String? gateway(
    Map<String, dynamic> snapshot,
    String device,
    String? ip,
  ) {
    final matches = (snapshot['interfaces'] as List? ?? const [])
        .whereType<Map>()
        .where((e) => e['device'] == device && (ip == null || e['ip'] == ip));
    final unique = matches
        .map((e) => '${e['gateway'] ?? ''}')
        .where((s) => s != '0.0.0.0' && LabIpv4.tryParse(s) != null)
        .toSet();
    return unique.length == 1 ? unique.single : null;
  }
}

class PingObservation {
  final bool passed;
  final bool gatewaysVerified;
  final List<String> hops;
  final DateTime at;
  const PingObservation(this.passed, this.gatewaysVerified, this.hops, this.at);

  static List<String>? parseHops(String input) {
    final rows = input
        .trim()
        .split(RegExp(r'[\s,;]+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (rows.length > 30 ||
        rows.any(
          (s) =>
              s != '*' &&
              (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(s) ||
                  LabIpv4.tryParse(s) == null),
        )) {
      return null;
    }
    return rows;
  }

  Map<String, dynamic> toMap() => {
    'passed': passed,
    'gateways': gatewaysVerified,
    'hops': hops,
    'at': at.toUtc().toIso8601String(),
  };
  static PingObservation? fromMap(dynamic x) {
    if (x is! Map ||
        x['passed'] is! bool ||
        x['gateways'] is! bool ||
        x['hops'] is! List) {
      return null;
    }
    final at = DateTime.tryParse('${x['at']}');
    final hops = parseHops((x['hops'] as List).join(' '));
    return at == null || hops == null
        ? null
        : PingObservation(x['passed'] as bool, x['gateways'] as bool, hops, at);
  }
}

/// Keeps only the latest user-entered observation per revision and direction.
/// No network I/O, raw CLI transcripts, usernames or file paths are stored.
class PingObservationStore {
  static const storageKey = 'pkt_runtime_evidence_v1';
  static String? keyFor(
    String hash,
    String from,
    String? fromIp,
    String to,
    String? toIp,
  ) {
    if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash)) return null;
    return jsonEncode([hash.toLowerCase(), from, fromIp, to, toIp]);
  }

  static Future<Map<String, dynamic>> _all(SharedPreferences prefs) async {
    final raw = prefs.getString(storageKey);
    if (raw == null) return {};
    final parsed = jsonDecode(raw);
    if (parsed is! Map<String, dynamic>) {
      throw const FormatException('Invalid stored evidence');
    }
    return parsed;
  }

  static Future<PingObservation?> read(String key) async =>
      PingObservation.fromMap(
        (await _all(await SharedPreferences.getInstance()))[key],
      );
  static Future<void> save(String key, PingObservation? value) async {
    final prefs = await SharedPreferences.getInstance();
    final rows = await _all(prefs);
    rows.remove(key);
    if (value != null) rows[key] = value.toMap();
    while (rows.length > 200) {
      rows.remove(rows.keys.first);
    }
    if (!await prefs.setString(storageKey, jsonEncode(rows))) {
      throw StateError('Evidence was not saved');
    }
  }
}
