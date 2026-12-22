import 'dart:convert';
import 'lab_evidence.dart';
import 'lab_grading.dart';

enum RubricIssue {
  title,
  points,
  endpointPair,
  address,
  alternative,
  invalidScope,
  repeatedAlternative,
  vlan,
  count,
  area,
  subnet,
  gateway,
  duplicate;

  String label(bool ar) => switch (this) {
    title => ar ? 'أدخل عنواناً للمعيار.' : 'Enter an objective title.',
    points =>
      ar
          ? 'أدخل وزناً صحيحاً من 1 إلى 100.'
          : 'Enter a whole number of points from 1 to 100.',
    endpointPair =>
      ar
          ? 'أدخل الجهاز والمنفذ معاً، أو اترك الحقلين فارغين لنطاق مرن.'
          : 'Enter both device and port, or leave both blank for a flexible scope.',
    address =>
      ar
          ? 'أدخل عنوان IPv4 صالحاً مع البادئة للمعيار الأساسي.'
          : 'Enter a valid IPv4 address and explicit prefix for the primary outcome.',
    alternative =>
      ar
          ? 'أدخل عنوان IPv4 صالحاً مع البادئة للخيار البديل، أو أزل الخيار.'
          : 'Enter a valid IPv4 address and explicit prefix for the alternative, or remove it.',
    invalidScope =>
      ar
          ? 'اسم الجهاز أو المنفذ غير صالح.'
          : 'The device or port format is invalid.',
    repeatedAlternative =>
      ar
          ? 'الخيار البديل يكرر الخيار الأساسي.'
          : 'The alternative repeats the primary outcome.',
    vlan =>
      ar
          ? 'أدخل معرّفات VLAN صالحة من 1 إلى 4094 دون تكرار.'
          : 'Use valid VLAN IDs from 1 to 4094, without duplicates.',
    count =>
      ar
          ? 'أدخل عدداً صحيحاً بين 1 و100 ونوع جهاز صالحاً عند الحاجة.'
          : 'Use a whole count from 1 to 100 and a valid device type where required.',
    area =>
      ar
          ? 'أدخل معرّف منطقة OSPF صحيحاً.'
          : 'Enter a valid numerical OSPF area.',
    subnet =>
      ar
          ? 'أدخل عنوان شبكة IPv4 مع بادئة صالحة.'
          : 'Enter a network address and a valid IPv4 prefix.',
    gateway =>
      ar
          ? 'أدخل عنوان بوابة IPv4 صالحاً ضمن الشبكة، أو اتركه فارغاً إن لم يكن مطلوباً.'
          : 'Enter a valid IPv4 gateway on the subnet, or leave it blank if flexible.',
    duplicate =>
      ar
          ? 'معيار آخر يختبر النتيجة نفسها بالفعل.'
          : 'Another objective already grades the same outcome.',
  };
}

class CustomRubricPreflight {
  static String _value(Map<String, dynamic> p, String field) =>
      '${p[field] ?? ''}'.trim();
  static int? _number(Map<String, dynamic> p, String key) =>
      int.tryParse(_value(p, key));
  static bool _in(int? n, int lo, int hi) => n != null && n >= lo && n <= hi;
  static bool _validName(String s) =>
      RegExp(r'^[\p{L}\p{N}_. -]{1,64}$', unicode: true).hasMatch(s);
  static bool _validPort(String s) => RegExp(
    r'^[a-z-]+\s*\d+(?:/\d+){0,4}(?:\.\d+)?$',
    caseSensitive: false,
  ).hasMatch(s);
  static LabIpv4? _cidr(String s) =>
      s.contains('/') ? LabIpv4.tryParse(s) : null;

  static (String, String, String) _endpoint(
    Map<String, dynamic> p, {
    bool alternate = false,
  }) => (
    _value(p, alternate ? 'alternateAddress' : 'address'),
    _value(p, alternate ? 'alternateNode' : 'node'),
    _value(p, alternate ? 'alternateIface' : 'iface'),
  );

  static String _addressKey((String, String, String) row) {
    final ip = _cidr(row.$1);
    return jsonEncode([
      ip?.address,
      ip?.prefix,
      row.$2.toLowerCase(),
      canonicalInterface(row.$3),
    ]);
  }

  static RubricIssue? _row(LabObjective row) {
    if (row.title.trim().isEmpty) return RubricIssue.title;
    if (!_in(row.points, 1, 100)) return RubricIssue.points;
    final p = row.params;
    switch (row.type) {
      case LabRequirementType.interfaceAddress:
        final primary = _endpoint(p);
        final alternate = _endpoint(p, alternate: true);
        if (_cidr(primary.$1) == null) return RubricIssue.address;
        final hasAlt =
            p['alternateRequested'] == true ||
            alternate.$1.isNotEmpty ||
            alternate.$2.isNotEmpty ||
            alternate.$3.isNotEmpty;
        for (final (address, node, iface) in [primary, if (hasAlt) alternate]) {
          if (node.isEmpty != iface.isEmpty) return RubricIssue.endpointPair;
          if (node.isNotEmpty && (!_validName(node) || !_validPort(iface))) {
            return RubricIssue.invalidScope;
          }
          if (_cidr(address) == null) return RubricIssue.alternative;
        }
        if (hasAlt && _addressKey(primary) == _addressKey(alternate)) {
          return RubricIssue.repeatedAlternative;
        }
      case LabRequirementType.vlanDefined:
      case LabRequirementType.accessVlan:
        if (!_in(_number(p, 'vlan'), 1, 4094)) return RubricIssue.vlan;
        if (p.containsKey('minimum') && !_in(_number(p, 'minimum'), 1, 100)) {
          return RubricIssue.count;
        }
      case LabRequirementType.trunkCarries:
        final vlans = p['vlans'];
        if (vlans is! List ||
            vlans.isEmpty ||
            vlans.any((v) => v is! int || !_in(v, 1, 4094)) ||
            vlans.toSet().length != vlans.length) {
          return RubricIssue.vlan;
        }
      case LabRequirementType.ospfAllInArea:
      case LabRequirementType.ospfNetworkArea:
        if (!_in(_number(p, 'area'), 0, 0xffffffff)) return RubricIssue.area;
      case LabRequirementType.devicesOfType:
        if (!_validName(_value(p, 'type')) ||
            !_in(_number(p, 'minimum'), 1, 100)) {
          return RubricIssue.count;
        }
      case LabRequirementType.dhcpPool:
        final subnet = _cidr(_value(p, 'subnet'));
        if (subnet == null || subnet.address != subnet.network) {
          return RubricIssue.subnet;
        }
        final gateway = _value(p, 'gateway');
        if (gateway.isNotEmpty) {
          final ip = LabIpv4.tryParse(gateway);
          if (ip == null ||
              ip.prefix != 32 ||
              gateway.contains('/') ||
              (ip.address & subnet.mask) != subnet.network) {
            return RubricIssue.gateway;
          }
        }
      default:
        break; // Parameterless and legacy criterion types are not made stricter.
    }
    return null;
  }

  static List<RubricIssue?> inspect(List<LabObjective> rows) {
    final seen = <String>{};
    final ids = <String>{};
    final issues = <RubricIssue?>[];
    for (final row in rows) {
      final issue = _row(row);
      if (issue != null) {
        issues.add(issue);
        continue;
      }
      final params = row.params;
      final Object scope;
      if (row.type == LabRequirementType.interfaceAddress) {
        final a = _endpoint(params, alternate: true);
        scope = [
          _value(params, 'deviceType').toLowerCase(),
          ([_addressKey(_endpoint(params)), if (a.$1.isNotEmpty) _addressKey(a)]
            ..sort()),
        ];
      } else {
        scope = [
          for (final key in params.keys.toList()..sort())
            if (key == 'vlans' && params[key] is List)
              [key, ((params[key] as List).cast<int>().toList()..sort())]
            else
              [key, _value(params, key).toLowerCase()],
        ];
      }
      final signature = jsonEncode([row.type.name, scope]);
      final first = seen.add(signature);
      final uniqueId = ids.add(row.id);
      issues.add(first && uniqueId ? null : RubricIssue.duplicate);
    }
    return issues;
  }
}
