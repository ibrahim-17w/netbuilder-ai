import '../../models/network_intent.dart';
import 'lab_evidence.dart';
import 'lab_grading.dart';

/// A Packet Tracer Activity-style lab authored from a standing plan: a title,
/// a plain-English brief, and a rubric derived only from facts the target
/// plan actually contains.
class AuthoredLab {
  final String title;
  final String instructions;
  final List<LabObjective> objectives;
  final NetworkIntent targetPlan;

  const AuthoredLab({
    required this.title,
    required this.instructions,
    required this.objectives,
    required this.targetPlan,
  });

  int get totalPoints =>
      objectives.fold(0, (sum, objective) => sum + objective.points);
}

/// Turns any standing [NetworkIntent] into a graded lab.
///
/// Every objective is derived from the target plan - a device type that is
/// present, a VLAN id in the plan, an addressed router interface, the routing
/// protocol, a requested security control, a DHCP server role. Nothing is
/// invented: where a fact cannot be derived (for example a DHCP gateway when
/// no router shares the server subnet) the corresponding grader parameter is
/// left out and the grader simply does not check that detail. An empty plan
/// yields no objectives and an instruction saying so; it never throws.
///
/// Param keys follow the existing graded labs: `vlan`/`minimum` for
/// vlanDefined (graded_lab_catalog.dart), `address`/`deviceType` for
/// interfaceAddress, `area` for ospfAllInArea, and `subnet`/`gateway`/
/// `serverAddress` for dhcpPool. interfaceAddress additionally records the
/// source `node` and `iface` so the grader checks the exact port.
class LabAuthoringService {
  const LabAuthoringService._();

  static AuthoredLab author(
    NetworkIntent target, {
    String? title,
    int pointsPerObjective = 10,
  }) {
    final objectives = <LabObjective>[];

    void emit({
      required LabRequirementType type,
      Map<String, dynamic> params = const {},
      required String objectiveTitle,
      required String objectiveTitleAr,
      required String expected,
      required String expectedAr,
      required String lookHere,
      required String lookHereAr,
    }) {
      objectives.add(
        LabObjective(
          id: 'authored-${objectives.length + 1}',
          points: pointsPerObjective,
          type: type,
          params: params,
          title: objectiveTitle,
          titleAr: objectiveTitleAr,
          expected: expected,
          expectedAr: expectedAr,
          lookHere: lookHere,
          lookHereAr: lookHereAr,
        ),
      );
    }

    // Devices, in the order their types first appear in the plan.
    final deviceCounts = <String, int>{};
    for (final node in target.nodes) {
      final type = node.type.trim().toLowerCase();
      if (type.isEmpty) continue;
      deviceCounts[type] = (deviceCounts[type] ?? 0) + 1;
    }
    for (final entry in deviceCounts.entries) {
      final type = entry.key;
      final count = entry.value;
      final noun = count == 1 ? type : '${type}s';
      final nounAr = _arabicDeviceNoun(type);
      emit(
        type: LabRequirementType.devicesOfType,
        params: {'type': type, 'minimum': count},
        objectiveTitle: 'Place at least $count $noun',
        objectiveTitleAr: 'يوجد على الأقل $count من نوع $nounAr',
        expected: 'The saved topology contains at least $count $noun.',
        expectedAr: 'يحتوي الحفظ على $count من نوع $nounAr على الأقل.',
        lookHere:
            'In the Packet Tracer workspace, or `show cdp neighbors` on a '
            'connected device.',
        lookHereAr:
            'في مساحة عمل Packet Tracer أو `show cdp neighbors` على جهاز '
            'متصل.',
      );
    }

    // VLANs. The minimum follows the catalog's two-switch labs: the VLAN
    // must exist on every switch the plan carries (at least one).
    final switchCount = target.nodes
        .where((node) => node.type.trim().toLowerCase().contains('switch'))
        .length;
    final vlanMinimum = switchCount < 1 ? 1 : switchCount;
    final vlanIds = target.vlans.toSet().toList()..sort();
    for (final vlan in vlanIds) {
      emit(
        type: LabRequirementType.vlanDefined,
        params: {'vlan': vlan, 'minimum': vlanMinimum},
        objectiveTitle:
            'VLAN $vlan is configured on ${_scopeWord(vlanMinimum)}',
        objectiveTitleAr: 'VLAN $vlan مُهيأ على ${_scopeWordAr(vlanMinimum)}',
        expected: vlanMinimum <= 1
            ? 'VLAN $vlan exists on at least one switch: an entry in the VLAN '
                  'database or an explicit `vlan $vlan` block. A trunk '
                  'allow-list entry or an access port does not create the '
                  'VLAN.'
            : 'VLAN $vlan exists on at least $vlanMinimum switches, each '
                  'with an entry in the VLAN database or an explicit '
                  '`vlan $vlan` block. A trunk allow-list entry or an access '
                  'port does not create the VLAN.',
        expectedAr:
            'يوجد VLAN $vlan على ${_scopeWordAr(vlanMinimum)}: إمّا مدخل في '
            'قاعدة الـ VLAN أو بلوك `vlan $vlan` صريح. وجوده في قائمة allow '
            'على الـ Trunk أو على منفذ Access لا ينشئه.',
        lookHere:
            'On each switch: `show vlan brief` shows the VLAN database, and '
            '`show running-config` shows a `vlan $vlan` block.',
        lookHereAr:
            'على كل سويتش: يعرض `show vlan brief` قاعدة الـ VLAN، ويعرض '
            '`show running-config` بلوك `vlan $vlan`.',
      );
    }

    // Addressing: each addressed router interface in the plan.
    final routerNames = {
      for (final node in target.nodes)
        if (node.type.trim().toLowerCase().contains('router'))
          node.name.trim().toLowerCase(),
    };
    final seenAddresses = <String>{};
    for (final address in target.addressing) {
      final nodeName = address.node.trim();
      final cidr = address.ipCidr.trim();
      if (cidr.isEmpty || nodeName.isEmpty || address.iface.trim().isEmpty) {
        continue;
      }
      if (!routerNames.contains(nodeName.toLowerCase())) continue;
      final key =
          '${nodeName.toLowerCase()}|${address.iface.trim().toLowerCase()}|'
          '$cidr';
      if (!seenAddresses.add(key)) continue;
      emit(
        type: LabRequirementType.interfaceAddress,
        params: {
          'address': cidr,
          'deviceType': 'router',
          'node': nodeName,
          'iface': address.iface,
          'ipCidr': cidr,
        },
        objectiveTitle: 'Configure $nodeName ${address.iface} with $cidr',
        objectiveTitleAr: 'هيّئ $nodeName ${address.iface} بالعنوان $cidr',
        expected: 'Interface ${address.iface} on $nodeName carries $cidr.',
        expectedAr: 'تحمل واجهة ${address.iface} على $nodeName العنوان $cidr.',
        lookHere:
            'On $nodeName: `show ip interface brief`, then '
            '`show running-config interface ${address.iface}`.',
        lookHereAr:
            'على $nodeName: `show ip interface brief` ثم '
            '`show running-config interface ${address.iface}`.',
      );
    }

    // Routing: single-area OSPF, as in the catalog's OSPF labs.
    if (target.routing.trim().toLowerCase() == 'ospf') {
      emit(
        type: LabRequirementType.ospfAllInArea,
        params: const {'area': 0},
        objectiveTitle: 'Advertise every router interface in OSPF area 0',
        objectiveTitleAr: 'كل واجهة راوتر مُعلَن عنها في المنطقة 0',
        expected:
            'Each addressed, non-loopback router interface is covered by a '
            '`network` statement whose area is 0. A wrong-area statement '
            'fails even when the adjacency is up.',
        expectedAr:
            'كل واجهة راوتر معنونة (غير loopback) مغطاة بجملة `network` '
            'منطقتها 0. الجملة في منطقة خاطئة تفشل حتى لو كانت الجيرة '
            'قائمة.',
        lookHere:
            'On each router: `show ip ospf interface brief` (one row per '
            'advertised interface, with its area), `show ip ospf database` '
            'and `show ip route ospf`.',
        lookHereAr:
            'على كل راوتر: `show ip ospf interface brief` (سطر لكل واجهة '
            'مُعلَن عنها مع منطقتها)، و`show ip ospf database`، و'
            '`show ip route ospf`.',
      );
    }

    // Security controls the plan requested.
    if (target.security.ssh) {
      emit(
        type: LabRequirementType.sshConfigured,
        objectiveTitle: 'Configure SSH management on the routers and switches',
        objectiveTitleAr: 'هيّئ إدارة SSH على الراوترات والسويتشات',
        expected:
            'Every managed router or switch saves an SSH setting '
            '(`ip ssh` or a vty `transport input ssh`).',
        expectedAr:
            'كل راوتر أو سويتش مُدار يحفظ إعداد SSH '
            '(`ip ssh` أو `transport input ssh` على vty).',
        lookHere: 'On each device: `show running-config | include ssh`.',
        lookHereAr: 'على كل جهاز: `show running-config | include ssh`.',
      );
    }
    if (target.security.portSecurity) {
      emit(
        type: LabRequirementType.portSecurity,
        objectiveTitle: 'Enable port security on the switches',
        objectiveTitleAr: 'فعّل أمن المنفذ على السويتشات',
        expected: 'At least one switch port saves `switchport port-security`.',
        expectedAr:
            'منفذ سويتش واحد على الأقل يحفظ `switchport port-security`.',
        lookHere: 'On each switch: `show port-security interface <port>`.',
        lookHereAr: 'على كل سويتش: `show port-security interface <المنفذ>`.',
      );
    }

    // Services: a DHCP pool, when a server node carries the DHCP role. The
    // subnet, gateway and server address are read from the plan's own
    // addressing, never invented.
    final dhcpServers = [
      for (final node in target.nodes)
        if (node.type.trim().toLowerCase().contains('server') &&
            node.services.any(
              (service) => service.trim().toLowerCase() == 'dhcp',
            ))
          node,
    ];
    if (dhcpServers.isNotEmpty) {
      final serverAddress = _firstAddress(target, dhcpServers);
      final routerAddress = _firstAddress(target, [
        for (final node in target.nodes)
          if (node.type.trim().toLowerCase().contains('router')) node,
      ]);
      final anchor = serverAddress ?? routerAddress;
      final subnet = anchor == null
          ? ''
          : '${LabIpv4.text(anchor.network)}/${anchor.prefix}';
      // The pool's default router is a router address in that same subnet,
      // read from the plan; without one the grader does not check it.
      String? gateway;
      if (serverAddress == null) {
        if (routerAddress != null) {
          gateway = LabIpv4.text(routerAddress.address);
        }
      } else if (routerAddress != null &&
          LabIpv4.sameSubnet(serverAddress, routerAddress)) {
        gateway = LabIpv4.text(routerAddress.address);
      }
      final serverIp = serverAddress == null
          ? null
          : LabIpv4.text(serverAddress.address);
      emit(
        type: LabRequirementType.dhcpPool,
        params: {
          'subnet': subnet,
          'gateway': ?gateway,
          'serverAddress': ?serverIp,
        },
        objectiveTitle: subnet.isEmpty
            ? 'Configure a DHCP pool on the DHCP server'
            : 'Configure a DHCP pool for $subnet',
        objectiveTitleAr: subnet.isEmpty
            ? 'هيّئ DHCP pool على خادم DHCP'
            : 'هيّئ DHCP pool للشبكة $subnet',
        expected: subnet.isEmpty
            ? 'An enabled DHCP pool is saved on the DHCP server.'
            : gateway == null
            ? 'An enabled DHCP pool for $subnet exists and hands out '
                  'addresses in that subnet.'
            : 'An enabled DHCP pool for $subnet hands out addresses with '
                  'default router $gateway.',
        expectedAr: subnet.isEmpty
            ? 'يوجد DHCP pool مفعّل محفوظ على خادم DHCP.'
            : gateway == null
            ? 'يوجد DHCP pool مفعّل للشبكة $subnet ويوزّع عناوين في تلك '
                  'الشبكة.'
            : 'يوجد pool مفعّل للشبكة $subnet يوزّع عناوين ببوابة افتراضية '
                  '$gateway.',
        lookHere:
            'On the DHCP provider: `show ip dhcp pool` and '
            '`show ip dhcp binding`, or the server\'s Services > DHCP tab.',
        lookHereAr:
            'على مزوّد DHCP: `show ip dhcp pool` و`show ip dhcp binding`، '
            'أو تبويب Services > DHCP على السيرفر.',
      );
    }

    final givenTitle = title?.trim() ?? '';
    final projectName = target.projectName.trim();
    final resolvedTitle = givenTitle.isNotEmpty
        ? givenTitle
        : (projectName.isNotEmpty ? projectName : 'Authored network lab');

    return AuthoredLab(
      title: resolvedTitle,
      instructions: _instructions(target, objectives, deviceCounts),
      objectives: objectives,
      targetPlan: target,
    );
  }

  /// The numbered brief: what to build, the target inventory, then one step
  /// per objective in grading order.
  static String _instructions(
    NetworkIntent target,
    List<LabObjective> objectives,
    Map<String, int> deviceCounts,
  ) {
    if (objectives.isEmpty) {
      return 'No devices are planned yet, so there is nothing to build or '
          'grade. Add devices to the plan (for example a router, a switch '
          'and a PC), then author the lab again.';
    }
    final inventory = deviceCounts.entries
        .map(
          (entry) =>
              '${entry.value} ${entry.key}${entry.value == 1 ? '' : 's'}',
        )
        .join(', ');
    final total = deviceCounts.values.fold<int>(0, (sum, count) => sum + count);
    final lines = <String>[
      'Build the topology below in Cisco Packet Tracer, save the file, and '
          'submit it.',
      'Target: $inventory ($total devices, ${target.links.length} links).',
      for (var i = 0; i < objectives.length; i++)
        '${i + 1}. ${objectives[i].title}',
    ];
    return lines.join('\n');
  }

  /// The first parseable IPv4 address the plan assigns to any of [nodes], in
  /// addressing order.
  static LabIpv4? _firstAddress(NetworkIntent target, List<NetNode> nodes) {
    final names = {for (final node in nodes) node.name.trim().toLowerCase()};
    for (final address in target.addressing) {
      if (!names.contains(address.node.trim().toLowerCase())) continue;
      final parsed = LabIpv4.tryParse(address.ipCidr);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static String _scopeWord(int count) {
    if (count <= 1) return 'one switch';
    if (count == 2) return 'both switches';
    return '$count switches';
  }

  static String _scopeWordAr(int count) {
    if (count <= 1) return 'سويتش واحد';
    if (count == 2) return 'كلا السويتشين';
    return '$count سويتشات';
  }

  static String _arabicDeviceNoun(String type) => switch (type) {
    'router' => 'راوتر',
    'switch' => 'سويتش',
    'pc' => 'حاسوب',
    'server' => 'خادم',
    'laptop' => 'حاسوب محمول',
    'firewall' => 'جدار حماية',
    'hub' => 'مجمّع',
    'cloud' => 'سحابة',
    'printer' => 'طابعة',
    'phone' => 'هاتف',
    'tablet' => 'جهاز لوحي',
    _ => type,
  };
}
