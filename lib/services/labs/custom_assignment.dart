import 'dart:convert';

import '../../models/network_intent.dart';
import '../bidi_text.dart';
import '../memory_service.dart';
import 'graded_lab_catalog.dart';
import 'lab_evidence.dart';
import 'lab_grading.dart';

/// A learner- or instructor-authored assignment, drafted from plain English or
/// Arabic, reviewed and edited before it can grade anything.
class CustomLabDraft {
  final String sourceText;
  final bool arabic;
  final String title;
  final String titleAr;
  final List<LabObjective> objectives;
  final List<String> notes;
  final List<String> omissions;

  const CustomLabDraft({
    required this.sourceText,
    required this.arabic,
    required this.title,
    required this.titleAr,
    required this.objectives,
    required this.notes,
    this.omissions = const [],
  });

  bool get supported => objectives.isNotEmpty;

  GradedLab toLab({
    String? title,
    List<LabObjective>? rubrics,
    List<String> practiceCheckpoints = const [],
  }) {
    final checkpoints = GradedLab.validatedPracticeCheckpoints(
      practiceCheckpoints,
    );
    if (checkpoints == null) {
      throw ArgumentError('Invalid practice checkpoints');
    }
    final chosen = rubrics ?? objectives;
    final points = chosen.fold(0, (sum, row) => sum + row.points);
    return GradedLab(
      id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
      title: (title ?? this.title).trim().isEmpty
          ? 'Custom assignment'
          : (title ?? this.title).trim(),
      titleAr: titleAr,
      level: 'Custom',
      levelAr: 'مخصص',
      estimate: 'your scope',
      summary: 'A custom assignment drafted from your own requirements.',
      summaryAr: 'تمرين مخصص صيغ من متطلباتك.',
      briefEn: sourceText,
      briefAr: sourceText,
      outcomesEn: [
        for (final row in chosen) '${row.title} (${row.points} points)',
      ],
      outcomesAr: [
        for (final row in chosen) '${row.titleAr} (${row.points} نقطة)',
      ],
      flexibleEn: const [
        'Device names and port numbers unless specified by an objective; configuration order is flexible.',
      ],
      flexibleAr: const ['أسماء الأجهزة وأرقام المنافذ وترتيب الإعداد.'],
      objectives: chosen,
      rubricVersion:
          chosen.any((row) => row.params.containsKey('alternateAddress'))
          ? 2
          : 1,
      examTopics: 'Custom rubric · $points points',
      custom: true,
      practiceCheckpoints: checkpoints,
    );
  }
}

/// Reads an assignment in English or Arabic and drafts only the objective
/// types the deterministic grader supports.
///
/// The existing offline request-understanding path supplies the VLAN/routing
/// signals it already extracts; the rest is read from explicit addresses and a
/// small set of requirement words. Anything it cannot assess is returned as a
/// note, never silently dropped.
class CustomAssignmentBuilder {
  const CustomAssignmentBuilder._();

  static const _weights = <LabRequirementType, int>{
    LabRequirementType.vlanDefined: 10,
    LabRequirementType.accessVlan: 15,
    LabRequirementType.trunkCarries: 20,
    LabRequirementType.ospfAllInArea: 20,
    LabRequirementType.ospfProcesses: 10,
    LabRequirementType.dhcpPool: 20,
    LabRequirementType.hostPathToRouter: 15,
    LabRequirementType.interfaceAddress: 15,
    LabRequirementType.sshConfigured: 10,
    LabRequirementType.portSecurity: 10,
    LabRequirementType.devicesOfType: 10,
  };

  static CustomLabDraft draft(String text, {bool? arabic}) {
    final raw = text.trim();
    final isArabic = arabic ?? BidiText.isRtl(raw);
    final notes = <String>[];
    final omissions = <String>[];
    final objectives = <LabObjective>[];
    final seen = <String>{};

    void add(LabObjective objective) {
      if (seen.add(objective.id)) objectives.add(objective);
    }

    // The app's own offline parser is the first source: it already knows the
    // VLAN/routing/security words in both languages.
    final plan = NetworkIntent.parseSimple('custom', raw);
    final vlans = <int>{...plan.vlans};
    for (final match in RegExp(
      r'\b(?:vlan|في\s+vlan)\s*(\d+)',
      caseSensitive: false,
    ).allMatches(raw)) {
      final id = int.tryParse(match.group(1)!);
      if (id != null && id >= 1 && id <= 4094) vlans.add(id);
    }
    final allVlans = vlans.where((vlan) => vlan >= 1 && vlan <= 4094).toList()
      ..sort();
    final sortedVlans = allVlans.take(8).toList();
    if (allVlans.length > sortedVlans.length) {
      omissions.add(
        isArabic
            ? 'ذُكرت أكثر من 8 VLANs؛ صيغت المعايير لأول 8 فقط. أضف الباقي '
                  'يدوياً بعد المراجعة.'
            : 'More than 8 VLANs were mentioned; the draft covers the first 8. '
                  'Review which VLANs are omitted before approval.',
      );
    }

    // The brief's own scope is part of the criterion. A stated count is kept;
    // an unstated one is not guessed as "both", because a rubric that demands
    // more than the assignment asked for fails a correct submission.
    final switchCount = _switchCount(raw);
    final scope = switchCount ?? 1;
    if (switchCount == null && sortedVlans.isNotEmpty) {
      notes.add(
        isArabic
            ? 'لم يحدد الموجز عدد السويتشات المطلوب لكل VLAN. صيغت المسودة '
                  'لسويتش واحد؛ ارفع العدد في المراجعة إن كان مطلوباً على كل '
                  'السويتشات.'
            : 'The brief does not say how many switches must carry each VLAN. '
                  'The draft asks for one switch; raise the count in review if '
                  'every switch must have it.',
      );
    }

    for (final vlan in sortedVlans) {
      add(_vlanDefined(vlan, minimum: scope));
    }
    // Access is a separate requirement: naming a VLAN is not a request to
    // assign a port to it.
    final asksForAccess = RegExp(
      r'\baccess\b|access[-\s]?ports?|منافذ|وصول',
      caseSensitive: false,
    ).hasMatch(raw);
    final asksForTrunk = RegExp(
      r'\btrunk|ترنك|ترونك',
      caseSensitive: false,
    ).hasMatch(raw);
    if (asksForAccess) {
      if (sortedVlans.isEmpty) {
        omissions.add(
          isArabic
              ? 'ذُكرت منافذ Access دون VLAN، فلا يمكن ربطها بشيء يُقيَّم.'
              : 'Access ports were mentioned without a VLAN, so there is '
                    'nothing to assign them to. Name the VLAN in the brief.',
        );
      } else {
        for (final vlan in sortedVlans) {
          add(_accessVlan(vlan, minimum: scope));
        }
      }
    }
    if (asksForTrunk) {
      if (sortedVlans.isNotEmpty) {
        add(_trunk(sortedVlans));
      } else {
        omissions.add(
          isArabic
              ? 'ذُكر Trunk لكن لم تُذكر VLANان، فلا يمكن تقييم ما يحمله.'
              : 'A trunk was mentioned but no VLANs, so what it '
                    'must carry cannot be graded.',
        );
      }
    }

    final ospf =
        plan.routing.toLowerCase() == 'ospf' ||
        RegExp(r'\bospf\b', caseSensitive: false).hasMatch(raw);
    if (ospf) {
      final areaMatch = RegExp(
        r'\barea\s+(\d+)|المنطقة\s+(\d+)',
        caseSensitive: false,
      ).firstMatch(raw);
      final area =
          int.tryParse(areaMatch?.group(1) ?? areaMatch?.group(2) ?? '0') ?? 0;
      add(_ospfProcesses(routers: _routerCount(raw) ?? 0));
      add(_ospfArea(area));
    }

    final dhcpWanted = RegExp(
      r'\bdhcp\b|دي\s*إتش\s*سي\s*بي',
      caseSensitive: false,
    ).hasMatch(raw);
    final addresses = <({String cidr, int address, int prefix})>[];
    for (final match in RegExp(
      r'(\d{1,3}(?:\.\d{1,3}){3})\s*/\s*(\d{1,2})',
    ).allMatches(raw)) {
      final parsed = LabIpv4.tryParse('${match.group(1)}/${match.group(2)}');
      if (parsed != null && parsed.prefix > 0) {
        addresses.add((
          cidr: '${match.group(1)}/${match.group(2)}',
          address: parsed.address,
          prefix: parsed.prefix,
        ));
      }
    }
    if (addresses.map((row) => row.cidr).toSet().length > 1) {
      omissions.add(
        isArabic
            ? 'قد لا يغطي المسوّدة جميع عناوين IPv4 المذكورة. راجع معيار العنونة واختر بديلاً فقط إذا كان أيّ من الخيارين مقبولاً.'
            : 'The draft may not cover every IPv4 address in the brief. Review the address criteria. Add an alternative only if either outcome is acceptable.',
      );
    }
    String? subnet;
    String? gateway;
    if (dhcpWanted) {
      final explicitSubnet = RegExp(
        r'\bnetwork\s+(\d{1,3}(?:\.\d{1,3}){3})\s+'
        r'(\d{1,3}(?:\.\d{1,3}){3})',
        caseSensitive: false,
      ).firstMatch(raw);
      if (explicitSubnet != null) {
        subnet = LabIpv4.cidrOf(
          explicitSubnet.group(1)!,
          explicitSubnet.group(2)!,
        );
      }
      final gatewayMatch = RegExp(
        r'(?:default-router|gateway|بوابة)\s*[:\s]\s*'
        r'(\d{1,3}(?:\.\d{1,3}){3})',
        caseSensitive: false,
      ).firstMatch(raw);
      gateway = gatewayMatch?.group(1);
      if (subnet == null && addresses.isNotEmpty) {
        final first = addresses.first;
        subnet =
            '${LabIpv4.text(LabIpv4(first.address, first.prefix).network)}'
            '/${first.prefix}';
      }
      if (subnet != null) {
        // The written address may be the network itself; a default router is
        // always a usable host, so derive the first one unless the brief named
        // a gateway explicitly.
        gateway ??= _firstUsable(subnet);
        add(_dhcpPool(subnet, gateway));
      } else {
        omissions.add(
          isArabic
              ? 'ذُكر DHCP دون شبكة صريحة؛ أضف الشبكة في الموجز ليُقيَّم الـ pool.'
              : 'DHCP was mentioned without a subnet. State the subnet in the '
                    'brief so the pool can be graded.',
        );
      }
    }
    if (!dhcpWanted && addresses.isNotEmpty) {
      final addr = addresses.first.cidr;
      // Recognize only a clear device + interface alongside the exact CIDR.
      // Other word orders can still be scoped explicitly in rubric review.
      final endpoint = RegExp(
        r'\b([a-z][a-z0-9_-]{0,31})\s+(?:interface\s+|المنفذ\s+)?'
        r'((?:[a-z-]+)\d+(?:/\d+){1,3}(?:\.\d+)?)\s*'
        r'(?:[:=]|with\s+|has\s+|بالعنوان\s+)?\s*'
        "${RegExp.escape(addr)}"
        r'(?!\d)',
        caseSensitive: false,
      ).firstMatch(raw);
      add(
        _interfaceAddress(
          addr,
          node: endpoint?[1] ?? '',
          iface: endpoint?[2] ?? '',
        ),
      );
    }

    if (RegExp(r'\bssh\b|إس\s*إس\s*إتش', caseSensitive: false).hasMatch(raw)) {
      add(_ssh());
    }
    if (RegExp(
      r'port[\s-]?security|أمن\s+المنفذ',
      caseSensitive: false,
    ).hasMatch(raw)) {
      add(_portSecurity());
    }

    const deviceWords = {
      'switch': 'switch',
      'switches': 'switch',
      'router': 'router',
      'routers': 'router',
      'pc': 'pc',
      'pcs': 'pc',
      'laptop': 'laptop',
      'server': 'server',
      'servers': 'server',
      'سويتش': 'switch',
      'راوتر': 'router',
      'حاسوب': 'pc',
      'سيرفر': 'server',
    };
    final counts = <String, int>{};
    for (final match in RegExp(
      r'(\d+)\s+([A-Za-z\u0600-\u06FF]+)',
    ).allMatches(raw)) {
      final count = int.tryParse(match.group(1)!);
      final type = deviceWords[match.group(2)!.toLowerCase()];
      if (count == null || type == null || count < 1 || count > 200) continue;
      if ((counts[type] ?? 0) < count) counts[type] = count;
    }
    counts.forEach((type, count) {
      add(_devices(type, count));
    });

    _surfaceUnsupported(raw, isArabic, omissions);
    notes.addAll(omissions);

    if (objectives.isEmpty) {
      notes.insert(
        0,
        isArabic
            ? 'لم يُعثر على متطلب يدعمه المقيّم. اذكر VLAN أو Trunk أو OSPF أو '
                  'DHCP أو عنوان IPv4 أو SSH أو أمن المنفذ.'
            : 'No requirement the grader supports was found. Mention a VLAN, '
                  'trunk, OSPF, DHCP, an IPv4 address, SSH or port security.',
      );
    }

    final title = _titleFor(raw, isArabic);
    return CustomLabDraft(
      sourceText: raw,
      arabic: isArabic,
      title: title,
      titleAr: title,
      objectives: _normalize(objectives),
      notes: notes,
      omissions: omissions,
    );
  }

  static String _titleFor(String text, bool arabic) {
    final firstLine = text.split('\n').first.trim();
    if (firstLine.isEmpty) {
      return arabic ? 'تمرين مخصص' : 'Custom assignment';
    }
    return firstLine.length <= 80
        ? firstLine
        : '${firstLine.substring(0, 77)}…';
  }

  static String _firstUsable(String cidr) {
    final parsed = LabIpv4.tryParse(cidr);
    if (parsed == null) return '';
    final size = parsed.prefix >= 31 ? 0 : 1;
    return LabIpv4.text(parsed.network + size);
  }

  /// Unsupported or ambiguous requirement words become review notes.
  static void _surfaceUnsupported(
    String text,
    bool arabic,
    List<String> notes,
  ) {
    const unsupported = <String, String>{
      'acl': 'ACLs',
      'nat': 'NAT',
      'ipv6': 'IPv6',
      'dns': 'DNS',
      'eigrp': 'EIGRP',
      'bgp': 'BGP',
      'etherchannel': 'EtherChannel',
      'lacp': 'LACP',
      'qos': 'QoS',
      'vpn': 'VPN',
      'spanning-tree': 'spanning tree',
      'hsrp': 'HSRP/VRRP',
      'wireless': 'wireless',
      'قائمة التحكم': 'ACLs',
      'الترجمة': 'NAT',
      'التوجيه الثابت': 'static routing',
      'اللاسلكي': 'wireless',
    };
    final lower = text.toLowerCase();
    final found = <String>{};
    for (final entry in unsupported.entries) {
      final word = entry.key;
      final hit = RegExp(r'^[a-z-]+$').hasMatch(word)
          ? RegExp('\\b${RegExp.escape(word)}\\b').hasMatch(lower)
          : lower.contains(word);
      if (hit) found.add(entry.value);
    }
    if (found.isEmpty) return;
    notes.add(
      arabic
          ? 'غير مدعوم في هذا المقيّم بعد: ${found.join(', ')}. أُبقي خارج '
                'المعايير بدل تخمينه.'
          : 'Not graded by this rubric yet: ${found.join(', ')}. Left out '
                'rather than guessed.',
    );
  }

  /// Scale drafted weights to 100 points without dropping an objective.
  static List<LabObjective> _normalize(List<LabObjective> objectives) {
    if (objectives.isEmpty) return objectives;
    final total = objectives.fold(0, (sum, row) => sum + row.points);
    if (total == 100) return objectives;
    if (total == 0) {
      return [
        for (var index = 0; index < objectives.length; index++)
          objectives[index].copyWith(points: (100 / objectives.length).floor()),
      ];
    }
    final points = [
      for (final row in objectives)
        ((row.points * 100) / total).round().clamp(1, 100),
    ];
    var sum = points.fold(0, (a, b) => a + b);
    var index = 0;
    while (sum != 100 && index < points.length * 4) {
      final at = index % points.length;
      if (sum < 100) {
        points[at]++;
        sum++;
      } else if (points[at] > 1) {
        points[at]--;
        sum--;
      }
      index++;
    }
    return [
      for (var i = 0; i < objectives.length; i++)
        objectives[i].copyWith(points: points[i]),
    ];
  }

  static int _weight(LabRequirementType type) => _weights[type] ?? 10;

  /// "one switch", "both switches", "3 switches" - the scope the grader uses.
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

  static int _intParam(Object? value, {int fallback = 0}) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? fallback;

  static List<int> _vlanParams(Object? value) => [
    if (value is List)
      for (final entry in value)
        if (entry is num) entry.toInt() else ?int.tryParse('$entry'),
  ];

  /// The switch count the brief states, or null when it does not say.
  ///
  /// Only an explicit count is used: "VLAN 20 on one switch" must not become
  /// "VLAN 20 on both switches" in the rubric.
  static int? _switchCount(String text) {
    final digits = RegExp(
      r'(\d+)\s*(?:x\s*)?(?:access\s+)?switch(?:es)?\b|(\d+)\s*سويتش',
      caseSensitive: false,
    ).firstMatch(text);
    if (digits != null) {
      final count = int.tryParse(digits.group(1) ?? digits.group(2) ?? '');
      if (count != null && count >= 1 && count <= 50) return count;
    }
    const words = {
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
    };
    final word = RegExp(
      r'\b(one|two|three|four|five|six|seven|eight|nine|ten)\s+'
      r'(?:access\s+)?switch(?:es)?\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (word != null) return words[word.group(1)!.toLowerCase()];
    if (RegExp(r'سويتش(?:ان|ين)').hasMatch(text)) return 2;
    return null;
  }

  /// The router count the brief states, or null.
  static int? _routerCount(String text) {
    final digits = RegExp(
      r'(\d+)\s*routers?\b|(\d+)\s*راو[\u0652]?تر',
      caseSensitive: false,
    ).firstMatch(text);
    if (digits != null) {
      final count = int.tryParse(digits.group(1) ?? digits.group(2) ?? '');
      if (count != null && count >= 1 && count <= 50) return count;
    }
    const words = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5};
    final word = RegExp(
      r'\b(one|two|three|four|five)\s+routers?\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (word != null) return words[word.group(1)!.toLowerCase()];
    if (RegExp(r'راو[\u0652]?تر(?:ان|ين)').hasMatch(text)) return 2;
    return null;
  }

  /// Rebuilds a drafted objective's title and evidence text from its grading
  /// parameters, so a corrected criterion is displayed exactly as it grades.
  static LabObjective restate(LabObjective objective) {
    final params = objective.params;
    final vlans = _vlanParams(params['vlans']);
    final subnet = '${params['subnet'] ?? ''}'.trim();
    final address = '${params['address'] ?? ''}'.trim();
    final rebuilt = switch (objective.type) {
      LabRequirementType.vlanDefined => _vlanDefined(
        _intParam(params['vlan']),
        minimum: _intParam(params['minimum'], fallback: 1),
      ),
      LabRequirementType.accessVlan => _accessVlan(
        _intParam(params['vlan']),
        minimum: _intParam(params['minimum'], fallback: 1),
      ),
      LabRequirementType.trunkCarries =>
        vlans.isNotEmpty ? _trunk(vlans) : objective,
      LabRequirementType.ospfAllInArea => _ospfArea(
        _intParam(params['area'], fallback: 0),
      ),
      LabRequirementType.ospfProcesses => _ospfProcesses(),
      LabRequirementType.dhcpPool =>
        subnet.isEmpty
            ? objective
            : _dhcpPool(subnet, '${params['gateway'] ?? ''}'),
      LabRequirementType.interfaceAddress =>
        address.isEmpty
            ? objective
            : _interfaceAddress(
                address,
                node: '${params['node'] ?? ''}'.trim(),
                iface: '${params['iface'] ?? ''}'.trim(),
              ),
      LabRequirementType.sshConfigured => _ssh(),
      LabRequirementType.portSecurity => _portSecurity(),
      LabRequirementType.devicesOfType => _devices(
        '${params['type'] ?? 'switch'}',
        _intParam(params['minimum'], fallback: 1),
      ),
      _ => objective,
    };
    final adjusted = objective.type == LabRequirementType.interfaceAddress
        ? _withAddressAlternative(rebuilt, params)
        : rebuilt;
    return adjusted.copyWith(id: objective.id, points: objective.points);
  }

  static LabObjective _withAddressAlternative(
    LabObjective main,
    Map<String, dynamic> params,
  ) {
    String read(String key) => '${params[key] ?? ''}'.trim();
    final alt = read('alternateAddress'),
        node = read('alternateNode'),
        port = read('alternateIface');
    if (alt.isEmpty && node.isEmpty && port.isEmpty) {
      return main.copyWith(
        params: {
          ...main.params,
          if (read('deviceType').isNotEmpty) 'deviceType': read('deviceType'),
        },
      );
    }
    final second = _interfaceAddress(alt, node: node, iface: port);
    return main.copyWith(
      title: 'Either IPv4 outcome (scores once)',
      titleAr: 'أحد خياري IPv4 (يُحتسب مرة واحدة)',
      params: {
        ...main.params,
        if (read('deviceType').isNotEmpty) 'deviceType': read('deviceType'),
        if (alt.isNotEmpty) 'alternateAddress': alt,
        if (node.isNotEmpty) 'alternateNode': node,
        if (port.isNotEmpty) 'alternateIface': port,
      },
      expected:
          'Either A: ${main.expected} Or B: ${second.expected} The points count once.',
      expectedAr:
          'إما أ: ${main.expectedAr} أو ب: ${second.expectedAr} تُحسب النقاط مرة واحدة.',
    );
  }

  static LabObjective _vlanDefined(int vlan, {int minimum = 1}) => LabObjective(
    id: 'custom-vlan-$vlan',
    points: _weight(LabRequirementType.vlanDefined),
    type: LabRequirementType.vlanDefined,
    params: {'vlan': vlan, 'minimum': minimum},
    title: 'VLAN $vlan is configured on ${_scopeWord(minimum)}',
    titleAr: 'VLAN $vlan مُهيأ على ${_scopeWordAr(minimum)}',
    expected: minimum <= 1
        ? 'VLAN $vlan exists on at least one switch: an entry in the VLAN '
              'database or an explicit `vlan $vlan` block. A trunk allow-list '
              'entry or an access port does not create the VLAN.'
        : minimum == 2
        ? 'VLAN $vlan exists on both switches: an entry in the VLAN database '
              'or an explicit `vlan $vlan` block. A trunk allow-list entry or '
              'an access port does not create the VLAN.'
        : 'VLAN $vlan exists on at least $minimum switches, each with a VLAN '
              'database entry or an explicit `vlan $vlan` block.',
    expectedAr:
        'يوجد VLAN $vlan على ${_scopeWordAr(minimum)}: إمّا مدخل في '
        'قاعدة الـ VLAN أو بلوك `vlan $vlan` صريح. وجوده في قائمة allow على '
        'الـ Trunk أو على منفذ Access لا ينشئه.',
    lookHere:
        'On each switch: `show vlan brief` shows the VLAN database, and '
        '`show running-config` shows a `vlan $vlan` block.',
    lookHereAr:
        'على كل سويتش: يعرض `show vlan brief` قاعدة الـ VLAN، ويعرض '
        '`show running-config` بلوك `vlan $vlan`.',
  );

  static LabObjective _accessVlan(int vlan, {int minimum = 1}) => LabObjective(
    id: 'custom-access-$vlan',
    points: _weight(LabRequirementType.accessVlan),
    type: LabRequirementType.accessVlan,
    params: {'vlan': vlan, 'minimum': minimum},
    title: 'An access port in VLAN $vlan exists on ${_scopeWord(minimum)}',
    titleAr: 'يوجد منفذ Access في VLAN $vlan على ${_scopeWordAr(minimum)}',
    expected: minimum <= 1
        ? 'At least one access port is assigned to VLAN $vlan.'
        : minimum == 2
        ? 'Each of the two switches has at least one access port assigned to '
              'VLAN $vlan.'
        : 'At least $minimum switches have an access port assigned to VLAN '
              '$vlan.',
    expectedAr: minimum <= 1
        ? 'منفذ Access واحد على الأقل مُخصَّص لـ VLAN $vlan.'
        : minimum == 2
        ? 'لكل سويتش من السويتشين منفذ Access واحد على الأقل مُخصَّص لـ '
              'VLAN $vlan.'
        : 'يوجد على الأقل $minimum سويتشات لها منفذ Access مُخصَّص لـ '
              'VLAN $vlan.',
    lookHere:
        'On each switch: `show vlan brief`, or '
        '`show running-config interface <port>`.',
    lookHereAr:
        'على كل سويتش: `show vlan brief` أو '
        '`show running-config interface <المنفذ>`.',
  );

  static LabObjective _trunk(List<int> vlans) => LabObjective(
    id: 'custom-trunk',
    points: _weight(LabRequirementType.trunkCarries),
    type: LabRequirementType.trunkCarries,
    params: {'vlans': vlans},
    title: 'The trunk carries ${vlans.map((v) => 'VLAN $v').join(' and ')}',
    titleAr: 'يحمل الـ Trunk ‏${vlans.map((v) => 'VLAN $v').join(' و ')}',
    expected:
        'The inter-switch trunk carries every listed VLAN. An explicit '
        'allow-list and an implicit all-VLAN trunk both count.',
    expectedAr:
        'يحمل الـ Trunk بين السويتشين كل الـ VLANs المذكورة. قائمة allow '
        'صريحة أو Trunk ضمني يحمل الكل، كلاهما مقبول.',
    lookHere:
        'On each switch: `show interfaces trunk` and '
        '`show running-config interface <trunk port>`.',
    lookHereAr:
        'على كل سويتش: `show interfaces trunk` و'
        '`show running-config interface <منفذ الـ Trunk>`.',
  );

  static LabObjective _ospfProcesses({int routers = 0}) {
    final where = routers == 2
        ? 'Both routers'
        : routers > 2
        ? 'All $routers routers'
        : 'Every router';
    final whereAr = routers == 2
        ? 'كلا الراوْترين'
        : routers > 2
        ? 'كل الراوْترات ($routers)'
        : 'كل راوتر';
    return LabObjective(
      id: 'custom-ospf-process',
      points: _weight(LabRequirementType.ospfProcesses),
      type: LabRequirementType.ospfProcesses,
      title: '$where run OSPF',
      titleAr: '$whereAr ${routers == 2 ? 'يشغّلان' : 'تشغّل'} OSPF',
      expected: 'Every router has a `router ospf <process>` block.',
      expectedAr: 'كل راوتر لديه بلوك `router ospf <process>`.',
      lookHere: 'On each router: `show running-config | section ospf`.',
      lookHereAr: 'على كل راوتر: `show running-config | section ospf`.',
    );
  }

  static LabObjective _ospfArea(int area) => LabObjective(
    id: 'custom-ospf-area',
    points: _weight(LabRequirementType.ospfAllInArea),
    type: LabRequirementType.ospfAllInArea,
    params: {'area': area},
    title: 'Every router interface is advertised in area $area',
    titleAr: 'كل واجهة راوتر مُعلَن عنها في المنطقة $area',
    expected:
        'Each addressed router interface is covered by a `network` '
        'statement in area $area.',
    expectedAr: 'كل واجهة راوتر معنونة مغطاة بجملة `network` في المنطقة $area.',
    lookHere:
        'On each router: `show ip ospf interface brief` and '
        '`show ip route ospf`.',
    lookHereAr:
        'على كل راوتر: `show ip ospf interface brief` و'
        '`show ip route ospf`.',
  );

  static LabObjective _dhcpPool(String subnet, String gateway) => LabObjective(
    id: 'custom-dhcp-pool',
    points: _weight(LabRequirementType.dhcpPool),
    type: LabRequirementType.dhcpPool,
    params: {'subnet': subnet, 'gateway': gateway},
    title: 'A DHCP pool serves $subnet',
    titleAr: 'DHCP pool يخدم $subnet',
    expected:
        'An enabled pool for $subnet hands out addresses with default '
        'router $gateway.',
    expectedAr:
        'يوجد pool مفعّل للشبكة $subnet يوزّع عناوين ببوابة افتراضية '
        '$gateway.',
    lookHere:
        'On the provider: `show ip dhcp pool` and '
        '`show ip dhcp binding`.',
    lookHereAr: 'على المزوّد: `show ip dhcp pool` و`show ip dhcp binding`.',
  );

  static LabObjective _interfaceAddress(
    String address, {
    String node = '',
    String iface = '',
  }) {
    final scoped = node.isNotEmpty || iface.isNotEmpty;
    final exact = node.isNotEmpty && iface.isNotEmpty;
    return LabObjective(
      id: 'custom-address',
      points: _weight(LabRequirementType.interfaceAddress),
      type: LabRequirementType.interfaceAddress,
      params: {
        'address': address,
        if (node.isNotEmpty) 'node': node,
        if (iface.isNotEmpty) 'iface': iface,
      },
      title: exact
          ? '$node $iface has $address'
          : scoped
          ? 'IPv4 objective needs both device and port'
          : 'An interface is configured with $address',
      titleAr: exact
          ? 'عنوان $node $iface هو $address'
          : scoped
          ? 'حدّد الجهاز والمنفذ لتقييم عنوان IPv4'
          : 'إحدى الواجهات مُهيأة بالعنوان $address',
      expected: exact
          ? '$node $iface carries exactly $address.'
          : scoped
          ? 'Set both fields for an exact check.'
          : 'Some routed interface carries exactly $address.',
      expectedAr: exact
          ? 'يحمل $node $iface العنوان $address.'
          : scoped
          ? 'حدّد اسم الجهاز والمنفذ للتقييم الدقيق.'
          : 'تحمل إحدى الواجهات الموجّهة العنوان $address.',
      lookHere:
          'On the device: `show ip interface brief` and '
          '`show running-config`.',
      lookHereAr:
          'على الجهاز: `show ip interface brief` و`show running-config`.',
    );
  }

  static LabObjective _ssh() => LabObjective(
    id: 'custom-ssh',
    points: _weight(LabRequirementType.sshConfigured),
    type: LabRequirementType.sshConfigured,
    title: 'SSH management is configured',
    titleAr: 'إدارة SSH مُهيأة',
    expected:
        'Every managed router or switch saves an SSH setting '
        '(`ip ssh` or a vty `transport input ssh`).',
    expectedAr:
        'كل راوتر أو سويتش مُدار يحفظ إعداد SSH '
        '(`ip ssh` أو `transport input ssh` على vty).',
    lookHere: 'On each device: `show running-config | include ssh`.',
    lookHereAr: 'على كل جهاز: `show running-config | include ssh`.',
  );

  static LabObjective _portSecurity() => LabObjective(
    id: 'custom-port-security',
    points: _weight(LabRequirementType.portSecurity),
    type: LabRequirementType.portSecurity,
    title: 'Port security is configured',
    titleAr: 'أمن المنفذ مُهيأ',
    expected: 'At least one switch port saves `switchport port-security`.',
    expectedAr: 'منفذ سويتش واحد على الأقل يحفظ `switchport port-security`.',
    lookHere: 'On each switch: `show port-security interface <port>`.',
    lookHereAr: 'على كل سويتش: `show port-security interface <المنفذ>`.',
  );

  static LabObjective _devices(String type, int count) => LabObjective(
    id: 'custom-devices-$type',
    points: _weight(LabRequirementType.devicesOfType),
    type: LabRequirementType.devicesOfType,
    params: {'type': type, 'minimum': count},
    title: 'At least $count $type${count == 1 ? '' : 's'} are placed',
    titleAr: 'يوجد على الأقل $count من نوع $type',
    expected:
        'The saved topology contains at least $count '
        '$type${count == 1 ? '' : 's'}.',
    expectedAr: 'يحتوي الحفظ على $count من نوع $type على الأقل.',
    lookHere:
        'In the Packet Tracer workspace, or `show cdp neighbors` on a '
        'connected device.',
    lookHereAr:
        'في مساحة عمل Packet Tracer أو `show cdp neighbors` على جهاز '
        'متصل.',
  );
}

/// Custom rubrics live on this device only, beside the attempt history.
class CustomLabStore {
  static const prefKey = 'labs-custom-assignments';

  final MemoryService memory;

  const CustomLabStore(this.memory);

  Future<List<GradedLab>> load() async {
    final raw = await memory.readPref(prefKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final row in decoded)
          if (row is Map) GradedLab.fromJson(Map<String, dynamic>.from(row)),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<GradedLab> save(GradedLab lab) async {
    if (!memory.ready) throw StateError('Local storage is unavailable.');
    final existing = await load();
    final rows = [
      lab,
      for (final row in existing)
        if (row.id != lab.id) row,
    ].take(20).toList();
    await memory.setPref(
      prefKey,
      jsonEncode([for (final row in rows) row.toJson()]),
    );
    return lab;
  }

  Future<void> remove(String id) async {
    if (!memory.ready) return;
    final existing = await load();
    await memory.setPref(
      prefKey,
      jsonEncode([
        for (final row in existing)
          if (row.id != id) row.toJson(),
      ]),
    );
  }
}
