import 'lab_evidence.dart';

// Deterministic grading of a submitted Packet Tracer save.
//
// Every objective resolves to exactly one of three outcomes:
// * passed   - the evidence shows the required effective configuration,
// * failed   - the evidence shows a mismatch, or shows that a required
//              setting is absent from a configuration that WAS saved,
// * notChecked - decoding is incomplete, the fact is ambiguous, or it needs
//              simulator evidence this app cannot obtain.
//
// Points are reported as earned / assessed / pending. A pending objective is
// never counted as a failure and never counted as a pass, so an incomplete
// assessment can never read as 100/100.

enum LabObjectiveStatus { passed, failed, notChecked }

enum LabRequirementType {
  vlanDefined,
  accessVlan,
  trunkCarries,
  ospfAllInArea,
  ospfProcesses,
  ospfNetworkArea,
  transitAddressed,
  lanAddressed,
  interfaceAddress,
  dhcpPool,
  dhcpRelay,
  hostsDhcp,
  hostPathToRouter,
  sshConfigured,
  portSecurity,
  devicesOfType,
  savedCommands,
}

/// What one objective asks for, in the brief's own terms.
///
/// The three evidence sentences are part of the rubric, not a log line:
/// "expected" states the outcome, "observed" what the file shows, and "look
/// here" where in Packet Tracer to confirm it.
class LabObjective {
  final String id;
  final int points;
  final LabRequirementType type;
  final Map<String, dynamic> params;
  final String title;
  final String titleAr;
  final String expected;
  final String expectedAr;
  final String lookHere;
  final String lookHereAr;

  const LabObjective({
    required this.id,
    required this.points,
    required this.type,
    this.params = const {},
    required this.title,
    required this.titleAr,
    required this.expected,
    required this.expectedAr,
    required this.lookHere,
    required this.lookHereAr,
  });

  LabObjective copyWith({
    String? id,
    String? title,
    String? titleAr,
    int? points,
    Map<String, dynamic>? params,
    String? expected,
    String? expectedAr,
    String? lookHere,
    String? lookHereAr,
  }) => LabObjective(
    id: id ?? this.id,
    points: points ?? this.points,
    type: type,
    params: params ?? this.params,
    title: title ?? this.title,
    titleAr: titleAr ?? this.titleAr,
    expected: expected ?? this.expected,
    expectedAr: expectedAr ?? this.expectedAr,
    lookHere: lookHere ?? this.lookHere,
    lookHereAr: lookHereAr ?? this.lookHereAr,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'points': points,
    'type': type.name,
    'params': params,
    'title': title,
    'titleAr': titleAr,
    'expected': expected,
    'expectedAr': expectedAr,
    'lookHere': lookHere,
    'lookHereAr': lookHereAr,
  };

  factory LabObjective.fromJson(Map<String, dynamic> json) => LabObjective(
    id: '${json['id'] ?? ''}',
    points: (json['points'] as num?)?.toInt() ?? 0,
    type: LabRequirementType.values.firstWhere(
      (value) => value.name == json['type'],
      orElse: () => LabRequirementType.devicesOfType,
    ),
    params: Map<String, dynamic>.from(
      (json['params'] as Map?) ?? const <String, dynamic>{},
    ),
    title: '${json['title'] ?? ''}',
    titleAr: '${json['titleAr'] ?? ''}',
    expected: '${json['expected'] ?? ''}',
    expectedAr: '${json['expectedAr'] ?? ''}',
    lookHere: '${json['lookHere'] ?? ''}',
    lookHereAr: '${json['lookHereAr'] ?? ''}',
  );

  LabCheck buildCheck() => switch (type) {
    LabRequirementType.vlanDefined => _VlanDefinedCheck(
      _int(params['vlan']),
      minimum: _int(params['minimum'], fallback: 1),
    ),
    LabRequirementType.accessVlan => _AccessVlanCheck(
      _int(params['vlan']),
      minimum: _int(params['minimum'], fallback: 1),
    ),
    LabRequirementType.trunkCarries => _TrunkCarriesCheck(
      _vlanList(params['vlans']),
      fixedCables: params['fixedCables'],
      checkServiceTagging: params['checkServiceTagging'] == true,
    ),
    LabRequirementType.ospfAllInArea => _OspfAllInAreaCheck(
      _int(params['area'], fallback: 0),
    ),
    LabRequirementType.ospfProcesses => const _OspfProcessCheck(),
    LabRequirementType.ospfNetworkArea => _OspfNetworkAreaCheck(
      '${params['device']}',
      '${params['network']}',
      _int(params['area']),
    ),
    LabRequirementType.transitAddressed => const _TransitAddressedCheck(),
    LabRequirementType.lanAddressed => const _LanAddressedCheck(),
    LabRequirementType.interfaceAddress => _buildAddressCriterion(params),
    LabRequirementType.dhcpPool => _DhcpPoolCheck(
      '${params['subnet'] ?? ''}',
      gateway: '${params['gateway'] ?? ''}',
      serverAddress: '${params['serverAddress'] ?? ''}',
    ),
    LabRequirementType.dhcpRelay => _DhcpRelayCheck(
      '${params['gateway']}',
      '${params['server']}',
    ),
    LabRequirementType.hostsDhcp => const _HostsDhcpCheck(),
    LabRequirementType.hostPathToRouter => _HostPathToRouterCheck(
      minimum: _int(params['minimum'], fallback: 2),
    ),
    LabRequirementType.sshConfigured => const _SshConfiguredCheck(),
    LabRequirementType.portSecurity => const _PortSecurityCheck(),
    LabRequirementType.devicesOfType => _DevicesOfTypeCheck(
      '${params['type'] ?? 'switch'}',
      minimum: _int(params['minimum'], fallback: 1),
    ),
    LabRequirementType.savedCommands => _SavedCommandsCheck(
      '${params['device'] ?? ''}',
      interface: params['interface'] as String?,
      commands: (params['commands'] as List? ?? const []).whereType<String>(),
      prefix: params['prefix'] as String?,
      enabledAccessVlan: params.containsKey('enabledAccessVlan')
          ? _int(params['enabledAccessVlan'])
          : null,
    ),
  };
}

LabCheck _buildAddressCriterion(Map<String, dynamic> params) {
  String read(String key) => '${params[key] ?? ''}'.trim();
  final primary = _InterfaceAddressCheck(
    read('address'),
    deviceType: read('deviceType'),
    node: read('node'),
    iface: read('iface'),
  );
  final altAddress = read('alternateAddress'),
      altNode = read('alternateNode'),
      altPort = read('alternateIface');
  if (altAddress.isEmpty && altNode.isEmpty && altPort.isEmpty) return primary;
  return _EitherAddressCheck(
    primary,
    _InterfaceAddressCheck(
      altAddress,
      deviceType: read('deviceType'),
      node: altNode,
      iface: altPort,
    ),
  );
}

class _EitherAddressCheck extends LabCheck {
  final _InterfaceAddressCheck first, second;
  const _EitherAddressCheck(this.first, this.second);

  LabObservation _observe(_InterfaceAddressCheck check, LabEvidence evidence) {
    final result = check.evaluate(evidence);
    if (result.status == LabObjectiveStatus.failed &&
        check.node.isEmpty &&
        check.iface.isEmpty) {
      final relevant = evidence.devices.where(
        (device) =>
            check.deviceType.isEmpty || device.kind.contains(check.deviceType),
      );
      if (!evidence.inventoryComplete ||
          relevant.any((device) => !device.configurationUsable)) {
        return const LabObservation.notChecked(
          'Some possible interfaces were not observed, so this flexible outcome cannot be ruled out.',
          'لم تُرصد بعض الواجهات المحتملة، لذلك لا يمكن استبعاد تحقق هذا الخيار المرن.',
        );
      }
    }
    return result;
  }

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final before = _observe(first, evidence);
    final after = _observe(second, evidence);
    final status =
        before.status == LabObjectiveStatus.passed ||
            after.status == LabObjectiveStatus.passed
        ? LabObjectiveStatus.passed
        : before.status == LabObjectiveStatus.failed &&
              after.status == LabObjectiveStatus.failed
        ? LabObjectiveStatus.failed
        : LabObjectiveStatus.notChecked;
    return LabObservation(
      status,
      'Either outcome may satisfy this one criterion. A: ${before.observed}\nB: ${after.observed}',
      'يكفي تحقق أحد الخيارين لهذا المعيار. أ: ${before.observedAr}\nب: ${after.observedAr}',
    );
  }
}

int _int(Object? value, {int fallback = 0}) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? fallback;

List<int> _vlanList(Object? value) => [
  if (value is List)
    for (final entry in value)
      if (entry is num) entry.toInt() else ?int.tryParse('$entry'),
];

/// The outcome of one objective against one file.
class LabObservation {
  final LabObjectiveStatus status;
  final String observed;
  final String observedAr;

  const LabObservation(this.status, this.observed, this.observedAr);

  const LabObservation.passed(String observed, String observedAr)
    : this(LabObjectiveStatus.passed, observed, observedAr);

  const LabObservation.failed(String observed, String observedAr)
    : this(LabObjectiveStatus.failed, observed, observedAr);

  const LabObservation.notChecked(String observed, String observedAr)
    : this(LabObjectiveStatus.notChecked, observed, observedAr);
}

/// A requirement the grader can decide from saved bytes.
abstract class LabCheck {
  const LabCheck();

  LabObservation evaluate(LabEvidence evidence);
}

class LabObjectiveResult {
  final LabObjective objective;
  final LabObjectiveStatus status;
  final String observed;
  final String observedAr;

  const LabObjectiveResult({
    required this.objective,
    required this.status,
    required this.observed,
    required this.observedAr,
  });

  bool get earned => status == LabObjectiveStatus.passed;

  int get points => objective.points;

  Map<String, dynamic> toJson() => {
    'objective': objective.toJson(),
    'status': status.name,
    'observed': observed,
    'observedAr': observedAr,
  };

  factory LabObjectiveResult.fromJson(Map<String, dynamic> json) =>
      LabObjectiveResult(
        objective: LabObjective.fromJson(
          Map<String, dynamic>.from(
            (json['objective'] as Map?) ?? const <String, dynamic>{},
          ),
        ),
        status: LabObjectiveStatus.values.firstWhere(
          (value) => value.name == json['status'],
          orElse: () => LabObjectiveStatus.notChecked,
        ),
        observed: '${json['observed'] ?? ''}',
        observedAr: '${json['observedAr'] ?? ''}',
      );
}

/// The complete result of grading one submitted file.
class LabGrade {
  /// Version of the result schema written into saved attempts.
  static const schema = 1;

  final String labId;
  final String labTitle;
  final String labTitleAr;
  final int rubricVersion;
  final String fileHash;
  final String fileName;
  final String gradedAt;
  final List<LabObjectiveResult> results;

  const LabGrade({
    required this.labId,
    required this.labTitle,
    required this.labTitleAr,
    required this.rubricVersion,
    required this.fileHash,
    required this.fileName,
    required this.gradedAt,
    required this.results,
  });

  int get totalPoints => results.fold(0, (sum, row) => sum + row.points);

  int get earned => results
      .where((row) => row.status == LabObjectiveStatus.passed)
      .fold(0, (sum, row) => sum + row.points);

  int get assessed => results
      .where((row) => row.status != LabObjectiveStatus.notChecked)
      .fold(0, (sum, row) => sum + row.points);

  int get pending => results
      .where((row) => row.status == LabObjectiveStatus.notChecked)
      .fold(0, (sum, row) => sum + row.points);

  int get failedPoints => assessed - earned;

  bool get complete => pending == 0;

  bool get allPassed =>
      results.isNotEmpty &&
      results.every((row) => row.status == LabObjectiveStatus.passed);

  /// "55 of 70 assessed points earned · 30 points not checked."
  ///
  /// When nothing is pending this reads as a plain score. When nothing could
  /// be assessed it refuses to print "0 of 0" as if that were a result.
  String summary({bool arabic = false}) {
    if (arabic) {
      if (pending == 0) return '$earned من $totalPoints نقطة';
      if (assessed == 0) {
        return 'لم تُقيَّم أي نقطة · $pending نقطة لم تُفحص';
      }
      return '$earned من $assessed نقطة مُقيَّمة · '
          '$pending نقطة لم تُفحص';
    }
    if (pending == 0) return '$earned of $totalPoints points earned';
    if (assessed == 0) {
      return 'No points assessed · $pending points not checked';
    }
    return '$earned of $assessed assessed points earned · '
        '$pending points not checked';
  }

  String headline({bool arabic = false}) {
    if (results.isEmpty) {
      return arabic ? 'لا توجد أهداف' : 'No objectives';
    }
    if (allPassed) return arabic ? 'مكتمل' : 'Complete';
    if (pending > 0 && failedPoints == 0) {
      return arabic
          ? 'مكتمل جزئياً - بانتظار دليل'
          : 'Partial - evidence pending';
    }
    return arabic ? 'بحاجة إلى إصلاح' : 'Needs work';
  }

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'labId': labId,
    'labTitle': labTitle,
    'labTitleAr': labTitleAr,
    'rubricVersion': rubricVersion,
    'fileHash': fileHash,
    'fileName': fileName,
    'gradedAt': gradedAt,
    'results': [for (final row in results) row.toJson()],
  };

  factory LabGrade.fromJson(Map<String, dynamic> json) => LabGrade(
    labId: '${json['labId'] ?? ''}',
    labTitle: '${json['labTitle'] ?? ''}',
    labTitleAr: '${json['labTitleAr'] ?? ''}',
    rubricVersion: (json['rubricVersion'] as num?)?.toInt() ?? 0,
    fileHash: '${json['fileHash'] ?? ''}',
    fileName: '${json['fileName'] ?? ''}',
    gradedAt: '${json['gradedAt'] ?? ''}',
    results: [
      for (final row in (json['results'] as List? ?? const <dynamic>[]))
        if (row is Map)
          LabObjectiveResult.fromJson(Map<String, dynamic>.from(row)),
    ],
  );

  /// Stable comparison used by the "same file and rubric twice" test.
  String get fingerprint => [
    labId,
    rubricVersion,
    fileHash,
    for (final row in results)
      '${row.objective.id}:${row.status.name}:${row.points}',
  ].join('|');
}

class LabGrader {
  const LabGrader._();

  static LabGrade grade({
    required String labId,
    required String labTitle,
    required String labTitleAr,
    required int rubricVersion,
    required List<LabObjective> objectives,
    required LabEvidence evidence,
    required String fileHash,
    required String fileName,
    DateTime? at,
  }) {
    final results = <LabObjectiveResult>[];
    for (final objective in objectives) {
      final observation = evidence.decoded
          ? objective.buildCheck().evaluate(evidence)
          : const LabObservation.notChecked(
              'The save could not be decoded, so none of its configuration '
                  'is evidence.',
              'تعذّر فكّ ملف الحفظ، لذلك لا يصلح أي إعداد فيه كدليل.',
            );
      results.add(
        LabObjectiveResult(
          objective: objective,
          status: observation.status,
          observed: observation.observed,
          observedAr: observation.observedAr,
        ),
      );
    }
    return LabGrade(
      labId: labId,
      labTitle: labTitle,
      labTitleAr: labTitleAr,
      rubricVersion: rubricVersion,
      fileHash: fileHash,
      fileName: fileName,
      gradedAt: (at ?? DateTime.now()).toUtc().toIso8601String(),
      results: results,
    );
  }
}

// ---------------------------------------------------------------------------
// Checks
// ---------------------------------------------------------------------------

/// Checks the commands required by a fixed starter. Runtime operation is
/// assessed separately in the simulator.
class _SavedCommandsCheck extends LabCheck {
  final String device;
  final String? interface;
  final Iterable<String> commands;
  final String? prefix;

  final int? enabledAccessVlan;
  const _SavedCommandsCheck(
    this.device, {
    required this.interface,
    required this.commands,
    required this.prefix,
    required this.enabledAccessVlan,
  });

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final target = evidence.devices.where((row) => row.name == device);
    final scope = [device, ?interface].join(' ');
    if (target.length != 1 || !target.single.configurationUsable) {
      final detail = 'Readable saved configuration for $scope is unavailable.';
      return LabObservation.notChecked(detail, detail);
    }
    final row = target.single;
    final iface = interface;
    if (enabledAccessVlan != null) {
      final port = iface == null ? null : row.parsed.interfaceNamed(iface);
      if (port == null ||
          port.isShutdown ||
          !port.isAccessMode ||
          port.isTrunk ||
          port.accessVlan != enabledAccessVlan ||
          port.lines
                  .where(
                    (l) => l.trim().toLowerCase().startsWith(
                      'switchport access vlan ',
                    ),
                  )
                  .length !=
              1) {
        return LabObservation.failed(
          '$scope does not have an enabled port in the assigned access group.',
          'لا يحتوي $scope على منفذ مفعّل ضمن مجموعة الوصول المخصصة.',
        );
      }
    }
    final saved = iface == null
        ? row.config.split('\n')
        : row.parsed.interfaceNamed(iface)?.lines ?? const <String>[];
    String normalize(String line) =>
        line.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final actual = saved.map(normalize).toList();
    final expected = commands.map(normalize).toList();
    if (expected.isEmpty) {
      const detail = 'The objective has no required commands.';
      return const LabObservation.notChecked(detail, detail);
    }
    final prefix = this.prefix;
    final matching = prefix == null
        ? actual
        : actual.where((line) => line.startsWith(prefix)).toList();
    final valid = prefix == null
        ? expected.every(matching.contains)
        : expected.length == matching.length &&
              Iterable<int>.generate(
                expected.length,
              ).every((index) => expected[index] == matching[index]);
    if (!valid) {
      final detail =
          '$scope does not have the required saved configuration: '
          '${expected.join(' / ')}.';
      return LabObservation.failed(detail, detail);
    }
    final detail = '$scope has the required saved configuration.';
    return LabObservation.passed(detail, detail);
  }
}

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

const _noSwitchesEn =
    'The file contains no switches, so there is nothing to carry the VLANs.';
const _noSwitchesAr =
    'لا يحتوي الملف على أي سويتش، لذلك لا يوجد ما يحمل الـ VLAN.';

_DeviceHits _deviceHits(
  LabEvidence evidence,
  bool Function(LabDevice device) hit,
  bool Function(LabDevice device) usable,
) {
  final hits = <LabDevice>[];
  final usableMisses = <LabDevice>[];
  final unknown = <LabDevice>[];
  for (final device in evidence.switches) {
    if (!usable(device)) {
      unknown.add(device);
      continue;
    }
    if (hit(device)) {
      hits.add(device);
    } else {
      usableMisses.add(device);
    }
  }
  return _DeviceHits(hits, usableMisses, unknown);
}

class _DeviceHits {
  final List<LabDevice> hits;
  final List<LabDevice> misses;
  final List<LabDevice> unknown;

  const _DeviceHits(this.hits, this.misses, this.unknown);
}

class _VlanDefinedCheck extends LabCheck {
  final int vlan;
  final int minimum;
  const _VlanDefinedCheck(this.vlan, {this.minimum = 1});

  @override
  LabObservation evaluate(LabEvidence evidence) {
    if (evidence.switches.isEmpty) {
      return const LabObservation.failed(_noSwitchesEn, _noSwitchesAr);
    }
    bool usable(LabDevice d) => d.configurationUsable || d.vlanIds.isNotEmpty;
    final outcome = _deviceHits(evidence, (d) => d.definesVlan(vlan), usable);
    final detailEn = <String>[
      for (final d in outcome.hits) '${d.name}: VLAN $vlan is configured',
      for (final d in outcome.misses)
        '${d.name}: no VLAN $vlan definition in the VLAN database or as a '
            '`vlan $vlan` block (a trunk allow-list entry or an access port '
            'does not create it)',
      for (final d in outcome.unknown)
        '${d.name}: its saved configuration was not readable, so VLAN $vlan '
            'cannot be confirmed or ruled out',
    ].join('. ');
    final detailAr = <String>[
      for (final d in outcome.hits) '${d.name}: الـ VLAN $vlan مُعرَّف',
      for (final d in outcome.misses)
        '${d.name}: لا يوجد تعريف لـ VLAN $vlan ولا منفذ يستخدمه',
      for (final d in outcome.unknown)
        '${d.name}: تعذّرت قراءة إعداده المحفوظ، فلا يمكن تأكيد VLAN $vlan '
            'أو نفيه',
    ].join('. ');
    final wanted = minimum < 1 ? 1 : minimum;
    if (outcome.hits.length >= wanted) {
      return LabObservation.passed(detailEn, detailAr);
    }
    if (outcome.hits.length + outcome.unknown.length >= wanted) {
      return LabObservation.notChecked(detailEn, detailAr);
    }
    return LabObservation.failed(detailEn, detailAr);
  }
}

class _AccessVlanCheck extends LabCheck {
  final int vlan;
  final int minimum;
  const _AccessVlanCheck(this.vlan, {this.minimum = 1});

  @override
  LabObservation evaluate(LabEvidence evidence) {
    if (evidence.switches.isEmpty) {
      return const LabObservation.failed(_noSwitchesEn, _noSwitchesAr);
    }
    final outcome = _deviceHits(
      evidence,
      (d) => d.hasAccessVlan(vlan),
      (d) => d.configurationUsable,
    );
    String ports(LabDevice d) {
      final rows = <String>[];
      for (final iface in d.parsed.interfaces.values) {
        if (iface.accessVlan == vlan && !iface.isTrunk) {
          rows.add(
            '${iface.name}${iface.isAccessMode ? '' : ' (no mode access)'}',
          );
        }
      }
      return rows.isEmpty ? 'none' : rows.join(', ');
    }

    final detailEn = <String>[
      for (final d in outcome.hits)
        '${d.name}: access VLAN $vlan on ${ports(d)}',
      for (final d in outcome.misses)
        '${d.name}: no access port is assigned to VLAN $vlan',
      for (final d in outcome.unknown)
        '${d.name}: its saved configuration was not readable',
    ].join('. ');
    final detailAr = <String>[
      for (final d in outcome.hits)
        '${d.name}: منفذ Access في VLAN $vlan على ${ports(d)}',
      for (final d in outcome.misses)
        '${d.name}: لا يوجد منفذ Access مُخصَّص لـ VLAN $vlan',
      for (final d in outcome.unknown) '${d.name}: تعذّرت قراءة إعداده المحفوظ',
    ].join('. ');
    final wanted = minimum < 1 ? 1 : minimum;
    if (outcome.hits.length >= wanted) {
      return LabObservation.passed(detailEn, detailAr);
    }
    if (outcome.hits.length + outcome.unknown.length >= wanted) {
      return LabObservation.notChecked(detailEn, detailAr);
    }
    return LabObservation.failed(detailEn, detailAr);
  }
}

class _TrunkCarriesCheck extends LabCheck {
  final List<int> vlans;
  final Object? fixedCables;
  final bool checkServiceTagging;
  const _TrunkCarriesCheck(
    this.vlans, {
    this.fixedCables,
    required this.checkServiceTagging,
  });

  LabObservation? _fixedMap(LabEvidence evidence) {
    if (fixedCables == null) return null; // Most labs allow topology choices.
    final fixed = fixedCables;
    const incomplete = LabObservation.notChecked(
      'Complete named devices and port pairs are needed to check the fixed cable map.',
      'يلزم توفر جميع الأجهزة وأزواج المنافذ للتحقق من خريطة الكابلات الثابتة.',
    );
    if (!evidence.inventoryComplete || fixed is! List || fixed.isEmpty) {
      return incomplete;
    }
    String key(String a, String pa, String b, String pb) {
      final ends = [
        '$a:${canonicalInterface(pa)}',
        '$b:${canonicalInterface(pb)}',
      ]..sort();
      return ends.join('|');
    }

    final wanted = <String>[], actual = <String>[], devices = <String>{};
    for (final row in fixed) {
      if (row is! List ||
          row.length != 4 ||
          row.any((s) => s is! String || s.trim().isEmpty)) {
        return incomplete;
      }
      final r = row.cast<String>();
      devices.addAll([r[0], r[2]]);
      wanted.add(key(r[0], r[1], r[2], r[3]));
    }
    for (final link in evidence.links) {
      if ([link.a, link.aIf, link.b, link.bIf].any((s) => s.trim().isEmpty)) {
        return incomplete;
      }
      actual.add(key(link.a, link.aIf, link.b, link.bIf));
    }
    wanted.sort();
    actual.sort();
    if (evidence.devices.length != devices.length ||
        !evidence.devices.map((d) => d.name).toSet().containsAll(devices) ||
        wanted.length != actual.length ||
        Iterable<int>.generate(
          wanted.length,
        ).any((i) => wanted[i] != actual[i])) {
      return const LabObservation.failed(
        'The submitted devices or cable endpoints differ from the installed layout.',
        'تختلف الأجهزة أو نهايات الكابلات في الملف المُسلّم عن التركيب الأصلي.',
      );
    }
    return null;
  }

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final fixed = _fixedMap(evidence);
    if (fixed != null) return fixed;
    final links = evidence.switchLinks;
    if (links.isEmpty) {
      return LabObservation.failed(
        'No cable joins two switches, so there is no inter-switch trunk to '
            'carry ${vlans.map((v) => 'VLAN $v').join(' and ')}.',
        'لا يوجد كبل يربط سويتشين، لذلك لا يوجد Trunk بين السويتشات يحمل '
            '${vlans.map((v) => 'VLAN $v').join(' و ')}.',
      );
    }
    final detailsEn = <String>[];
    final detailsAr = <String>[];
    var anyFailure = false;
    var anyUnknown = false;
    for (final row in links) {
      final link = row.link;
      final label = '${row.a.name} — ${row.b.name}';
      if (!row.a.configurationUsable || !row.b.configurationUsable) {
        anyUnknown = true;
        detailsEn.add(
          '$label: a saved configuration is missing, so the trunk '
          'cannot be read',
        );
        detailsAr.add('$label: إعداد محفوظ مفقود، فلا يمكن قراءة الـ Trunk');
        continue;
      }
      final a =
          row.a.portFor(link.aIf) ??
          (link.aIf.trim().isNotEmpty
              ? LabInterface(link.aIf.trim(), const [])
              : null);
      final b =
          row.b.portFor(link.bIf) ??
          (link.bIf.trim().isNotEmpty
              ? LabInterface(link.bIf.trim(), const [])
              : null);
      if (a == null || b == null) {
        anyUnknown = true;
        detailsEn.add(
          '$label: the saved cable does not name a port this '
          'device configuration can be matched to',
        );
        detailsAr.add(
          '$label: الكبل المحفوظ لا يسمّي منفذاً يمكن مطابقته '
          'بإعداد الجهاز',
        );
        continue;
      }
      var linkFailed = false;
      var linkUnknown = false;
      final linkEn = <String>[];
      final linkAr = <String>[];
      for (final vlan in vlans) {
        final left = a.carries(vlan);
        final right = b.carries(vlan);
        linkEn.add('${row.a.name} ${a.name}: ${left.detail}');
        linkEn.add('${row.b.name} ${b.name}: ${right.detail}');
        linkAr.add('${row.a.name} ${a.name}: ${left.detail}');
        linkAr.add('${row.b.name} ${b.name}: ${right.detail}');
        if (left.carries == false || right.carries == false) {
          linkFailed = true;
          linkEn.add('VLAN $vlan does not cross this link end to end.');
          linkAr.add(
            'VLAN $vlan \u0644\u0627 \u064a\u0639\u0628\u0631 \u0627\u0644\u0631\u0627\u0628\u0637 \u0628\u064a\u0646 \u0627\u0644\u0637\u0631\u0641\u064a\u0646.',
          );
        } else if (left.carries == null || right.carries == null) {
          linkUnknown = true;
        } else if (fixedCables != null || checkServiceTagging) {
          // In fixed incident labs, prove the service VLAN maps to itself,
          // not just that each port mentions it in the allow-list.
          final nativeA = a.nativeVlan, nativeB = b.nativeVlan;
          if (nativeA == null || nativeB == null) {
            linkUnknown = true;
            linkEn.add('Native VLAN could not be verified on both ports.');
          } else if ((nativeA == vlan) != (nativeB == vlan)) {
            // Global native tagging can alter untagged behavior; the saved
            // trunk check does not simulate that platform-dependent mode.
            final tagNative = RegExp(
              r'^\s*vlan dot1q tag native\s*$',
              caseSensitive: false,
              multiLine: true,
            );
            if (tagNative.hasMatch(row.a.config) ||
                tagNative.hasMatch(row.b.config)) {
              linkUnknown = true;
              linkEn.add(
                'Native tagging policy requires a device or simulator check.',
              );
            } else {
              linkFailed = true;
              linkEn.add(
                'VLAN $vlan is native on only one end ($nativeA vs $nativeB); the two ports do not carry that service VLAN the same way.',
              );
              linkAr.add(
                'VLAN $vlan \u0623\u0635\u0644\u064a\u0629 \u0639\u0644\u0649 \u0637\u0631\u0641 \u0648\u0627\u062d\u062f \u0641\u0642\u0637 ($nativeA / $nativeB).',
              );
            }
          }
        }
      }
      if (!linkFailed && !linkUnknown) {
        return LabObservation.passed(
          '${vlans.map((v) => 'VLAN $v').join(' and ')} cross '
              '${row.a.name} — ${row.b.name}. ${linkEn.join('. ')}.',
          '${vlans.map((v) => 'VLAN $v').join(' و ')} تعبر '
              '${row.a.name} — ${row.b.name}. ${linkAr.join('. ')}.',
        );
      }
      anyFailure = anyFailure || linkFailed;
      anyUnknown = anyUnknown || linkUnknown;
      detailsEn.add('$label: ${linkEn.join('; ')}');
      detailsAr.add('$label: ${linkAr.join('; ')}');
    }
    final observedEn = detailsEn.join('. ');
    final observedAr = detailsAr.join('. ');
    if (!anyFailure && anyUnknown) {
      return LabObservation.notChecked(observedEn, observedAr);
    }
    return LabObservation.failed(observedEn, observedAr);
  }
}

class _OspfProcessCheck extends LabCheck {
  const _OspfProcessCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final routers = evidence.routers;
    if (routers.isEmpty) {
      return const LabObservation.failed(
        'The file contains no routers, so no device can run OSPF.',
        'لا يحتوي الملف على أي راوتر، لذلك لا يمكن لأي جهاز تشغيل OSPF.',
      );
    }
    final missing = <LabDevice>[];
    final unknown = <LabDevice>[];
    for (final router in routers) {
      if (!router.configurationUsable) {
        unknown.add(router);
      } else if (router.parsed.ospfProcesses == 0) {
        missing.add(router);
      }
    }
    final detailEn = [
      for (final d in routers)
        if (d.configurationUsable)
          '${d.name}: ${d.parsed.ospfProcesses == 0 ? 'no `router ospf` process' : 'OSPF process ${d.parsed.ospfProcesses}'}',
      for (final d in unknown) '${d.name}: saved configuration not readable',
    ].join('. ');
    final detailAr = [
      for (final d in routers)
        if (d.configurationUsable)
          '${d.name}: ${d.parsed.ospfProcesses == 0 ? 'لا توجد عملية `router ospf`' : 'عملية OSPF رقم ${d.parsed.ospfProcesses}'}',
      for (final d in unknown) '${d.name}: الإعداد المحفوظ غير مقروء',
    ].join('. ');
    if (missing.isEmpty && unknown.isEmpty) {
      return LabObservation.passed(detailEn, detailAr);
    }
    if (missing.isNotEmpty) {
      return LabObservation.failed(detailEn, detailAr);
    }
    return LabObservation.notChecked(detailEn, detailAr);
  }
}

class _OspfNetworkAreaCheck extends LabCheck {
  final String router;
  final String network;
  final int area;
  const _OspfNetworkAreaCheck(this.router, this.network, this.area);

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final device = evidence.device(router);
    if (device == null || !device.configurationUsable) {
      return LabObservation.notChecked(
        'No readable configuration for $router.',
        'لا يوجد إعداد مقروء للجهاز $router.',
      );
    }
    final entries = device.parsed.ospfNetworks.where(
      (entry) => entry.network == network && entry.wildcard == '0.0.0.3',
    );
    final areas = entries.map((entry) => entry.area).toSet();
    final description = areas.isEmpty
        ? 'no matching /30 statement'
        : 'area ${areas.join(', ')}';
    final descriptionAr = areas.isEmpty
        ? 'لا يوجد تصريح /30 مطابق'
        : 'المنطقة ${areas.join(', ')}';
    final en = '$router · $network/30 · $description';
    final ar = '$router · $network/30 · $descriptionAr';
    return areas.length == 1 && areas.contains(area)
        ? LabObservation.passed(en, ar)
        : LabObservation.failed(en, ar);
  }
}

class _DhcpRelayCheck extends LabCheck {
  final String gateway;
  final String server;
  const _DhcpRelayCheck(this.gateway, this.server);

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final routers = evidence.routers;
    if (routers.isEmpty) {
      return const LabObservation.failed(
        'No router is present.',
        'لا يوجد راوتر.',
      );
    }
    for (final router in routers.where((row) => row.configurationUsable)) {
      for (final port in router.parsed.interfaces.values) {
        if (port.ipCidr != gateway) continue;
        final match = port.lines.any(
          (line) => line.trim().toLowerCase() == 'ip helper-address $server',
        );
        return match
            ? LabObservation.passed(
                '${router.name} ${port.name} relays to $server.',
                '${router.name} ${port.name} يرحّل إلى $server.',
              )
            : LabObservation.failed(
                '${router.name} ${port.name} lacks a helper for $server.',
                '${router.name} ${port.name} لا يحتوي على ترحيل إلى $server.',
              );
      }
    }
    if (routers.any((row) => !row.configurationUsable)) {
      return const LabObservation.notChecked(
        'A router configuration could not be read.',
        'تعذّرت قراءة إعداد راوتر.',
      );
    }
    return LabObservation.failed(
      'No client-facing interface has $gateway.',
      'لا توجد واجهة للعملاء تحمل العنوان $gateway.',
    );
  }
}

class _OspfAllInAreaCheck extends LabCheck {
  final int area;
  const _OspfAllInAreaCheck(this.area);

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final routers = evidence.routers;
    if (routers.isEmpty) {
      return const LabObservation.failed(
        'The file contains no routers, so no interface can be advertised in '
            'OSPF.',
        'لا يحتوي الملف على أي راوتر، لذلك لا يمكن الإعلان عن أي واجهة في OSPF.',
      );
    }
    final lines = <String>[];
    final linesAr = <String>[];
    var mismatch = false;
    var unknown = false;
    var advertised = 0;
    for (final router in routers) {
      if (!router.configurationUsable) {
        unknown = true;
        lines.add('${router.name}: saved configuration not readable');
        linesAr.add('${router.name}: الإعداد المحفوظ غير مقروء');
        continue;
      }
      if (router.parsed.ospfProcesses == 0) {
        mismatch = true;
        lines.add('${router.name}: no OSPF process is configured');
        linesAr.add('${router.name}: لا توجد عملية OSPF مُهيأة');
        continue;
      }
      for (final iface in router.parsed.interfaces.values) {
        if (iface.isShutdown) continue;
        if (iface.name.toLowerCase().startsWith('loopback')) continue;
        final cidr = iface.ipCidr;
        if (cidr == null) continue;
        final address = LabIpv4.tryParse(cidr);
        if (address == null) continue;
        final covering = router.parsed.ospfNetworks
            .where((network) => network.covers(address.address))
            .toList();
        if (covering.isEmpty) {
          mismatch = true;
          lines.add(
            '${router.name} ${iface.name} $cidr is not advertised by any '
            '`network` statement',
          );
          linesAr.add(
            '${router.name} ${iface.name} $cidr غير مُعلَن عنه بأي جملة '
            '`network`',
          );
          continue;
        }
        final wrong = covering
            .where((network) => network.area != area)
            .toList();
        if (wrong.isNotEmpty) {
          mismatch = true;
          final areas = wrong.map((network) => network.area).toSet().join(', ');
          lines.add(
            '${router.name} ${iface.name} $cidr is in area $areas, not area $area '
            '(network ${wrong.first.network} ${wrong.first.wildcard} area '
            '${wrong.first.area})',
          );
          linesAr.add(
            '${router.name} ${iface.name} $cidr في المنطقة $areas وليس '
            'المنطقة $area (network ${wrong.first.network} '
            '${wrong.first.wildcard} area ${wrong.first.area})',
          );
          continue;
        }
        advertised++;
        lines.add(
          '${router.name} ${iface.name} $cidr is advertised in area $area',
        );
        linesAr.add(
          '${router.name} ${iface.name} $cidr مُعلَن عنه في المنطقة $area',
        );
      }
    }
    final observedEn = lines.isEmpty
        ? 'No addressed router interface was found.'
        : lines.join('. ');
    final observedAr = linesAr.isEmpty
        ? 'لم تُعثر على أي واجهة راوتر معنونة.'
        : linesAr.join('. ');
    if (mismatch) return LabObservation.failed(observedEn, observedAr);
    if (unknown) return LabObservation.notChecked(observedEn, observedAr);
    if (advertised == 0) {
      return LabObservation.notChecked(observedEn, observedAr);
    }
    return LabObservation.passed(observedEn, observedAr);
  }
}

class _TransitAddressedCheck extends LabCheck {
  const _TransitAddressedCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final links = <({LabDevice a, LabDevice b, LabLink link})>[];
    for (final link in evidence.links) {
      final a = evidence.device(link.a);
      final b = evidence.device(link.b);
      if (a == null || b == null || !a.isRouter || !b.isRouter) continue;
      links.add((a: a, b: b, link: link));
    }
    if (links.isEmpty) {
      return const LabObservation.failed(
        'No router-to-router cable exists, so there is no transit link.',
        'لا يوجد كبل بين راوترين، لذلك لا يوجد رابط عبور (Transit).',
      );
    }
    final linesEn = <String>[];
    final linesAr = <String>[];
    var unknown = false;
    for (final row in links) {
      final left = row.a.portFor(row.link.aIf);
      final right = row.b.portFor(row.link.bIf);
      final leftCidr = left?.ipCidr;
      final rightCidr = right?.ipCidr;
      final label =
          '${row.a.name} ${left?.name ?? row.link.aIf}'
          ' — ${row.b.name} ${right?.name ?? row.link.bIf}';
      final a = leftCidr == null ? null : LabIpv4.tryParse(leftCidr);
      final b = rightCidr == null ? null : LabIpv4.tryParse(rightCidr);
      if (a == null || b == null) {
        unknown = true;
        linesEn.add('$label: an address is missing or the port is not named');
        linesAr.add('$label: العنوان مفقود أو المنفذ غير مسمّى');
        continue;
      }
      if (LabIpv4.sameSubnet(a, b)) {
        linesEn.add('$label: $leftCidr and $rightCidr share a subnet');
        linesAr.add('$label: $leftCidr و $rightCidr في نفس الشبكة');
        continue;
      }
      return LabObservation.failed(
        '$label: $leftCidr and $rightCidr are not in the same subnet.',
        '$label: $leftCidr و $rightCidr ليسا في نفس الشبكة.',
      );
    }
    final observedEn = linesEn.join('. ');
    final observedAr = linesAr.join('. ');
    return unknown
        ? LabObservation.notChecked(observedEn, observedAr)
        : LabObservation.passed(observedEn, observedAr);
  }
}

class _LanAddressedCheck extends LabCheck {
  const _LanAddressedCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final routers = evidence.routers;
    if (routers.isEmpty) {
      return const LabObservation.failed(
        'The file contains no routers.',
        'لا يحتوي الملف على أي راوتر.',
      );
    }
    // A transit interface (the router-to-router cable) and a loopback are
    // not LAN addresses: the rubric asks for a LAN interface besides the
    // transit link, so a router addressed only on its transit (demo-lab's
    // R2, whose sole address is its serial link to R1) must not earn this
    // objective on the strength of that transit address alone.
    final transitPorts = <String>{};
    for (final link in evidence.links) {
      final a = evidence.device(link.a);
      final b = evidence.device(link.b);
      if (a == null || b == null || !a.isRouter || !b.isRouter) continue;
      transitPorts.add('${a.name}\n${canonicalInterface(link.aIf)}');
      transitPorts.add('${b.name}\n${canonicalInterface(link.bIf)}');
    }
    final linesEn = <String>[];
    final linesAr = <String>[];
    var unknown = false;
    var addressed = 0;
    for (final router in routers) {
      if (!router.configurationUsable) {
        unknown = true;
        linesEn.add('${router.name}: saved configuration not readable');
        linesAr.add('${router.name}: الإعداد المحفوظ غير مقروء');
        continue;
      }
      final addresses = [
        for (final iface in router.parsed.interfaces.values)
          if (iface.ipCidr case final cidr?)
            if (!iface.name.toLowerCase().startsWith('loopback'))
              if (!transitPorts.contains(
                '${router.name}\n${canonicalInterface(iface.name)}',
              ))
                '${iface.name} $cidr',
      ];
      if (addresses.isEmpty) {
        linesEn.add(
          '${router.name}: no LAN interface has an IPv4 address '
          '(a transit or loopback address alone does not count)',
        );
        linesAr.add(
          '${router.name}: لا توجد واجهة LAN تحمل عنوان IPv4 '
          '(عنوان العبور أو الـ loopback وحده لا يُحسب)',
        );
        continue;
      }
      addressed++;
      linesEn.add('${router.name}: ${addresses.join(', ')}');
      linesAr.add('${router.name}: ${addresses.join(', ')}');
    }
    final observedEn = linesEn.join('. ');
    final observedAr = linesAr.join('. ');
    if (addressed == routers.length) {
      return LabObservation.passed(observedEn, observedAr);
    }
    return unknown && addressed > 0
        ? LabObservation.notChecked(observedEn, observedAr)
        : LabObservation.failed(observedEn, observedAr);
  }
}

class _InterfaceAddressCheck extends LabCheck {
  final String address;
  final String deviceType;
  final String node;
  final String iface;
  const _InterfaceAddressCheck(
    this.address, {
    this.deviceType = '',
    this.node = '',
    this.iface = '',
  });

  LabObservation _exact(LabEvidence evidence, LabIpv4 wanted) {
    if (node.isEmpty || iface.isEmpty) {
      return const LabObservation.notChecked(
        'Exact interface grading requires both a device name and a port.',
        'يتطلب التقييم الدقيق اسم الجهاز والمنفذ معاً.',
      );
    }
    final matches = evidence.devices
        .where((d) => d.name.trim().toLowerCase() == node.toLowerCase())
        .toList();
    if (matches.isEmpty && evidence.inventoryComplete) {
      return LabObservation.failed(
        'Device $node is missing from the saved inventory.',
        'الجهاز $node غير موجود في قائمة الأجهزة المحفوظة.',
      );
    }
    if (matches.length != 1) {
      return LabObservation.notChecked(
        'The save does not uniquely identify $node.',
        'لا يحدد الملف الجهاز $node بشكل قاطع.',
      );
    }
    final device = matches.single;
    if (deviceType.isNotEmpty && !device.kind.contains(deviceType)) {
      return LabObservation.failed(
        '$node has a different device type.',
        'نوع الجهاز $node مختلف عن المطلوب.',
      );
    }
    final configured = device.configurationUsable
        ? device.parsed.interfaceNamed(iface)
        : null;
    final portRows = device.ports.where(
      (r) =>
          canonicalInterface('${r['name'] ?? ''}') == canonicalInterface(iface),
    );
    final observed = <String>{
      ?configured?.ipCidr,
      for (final row in portRows)
        ?LabIpv4.cidrOf('${row['ip'] ?? ''}', '${row['mask'] ?? ''}'),
    };
    if (observed.length > 1 || observed.isEmpty && configured == null) {
      return LabObservation.notChecked(
        'The save does not establish a unique IPv4 setting for $node $iface.',
        'لا يبيّن الملف إعداد IPv4 واضحاً للجهاز $node على المنفذ $iface.',
      );
    }
    final actual = observed.isEmpty ? null : LabIpv4.tryParse(observed.single);
    if (actual?.address == wanted.address && actual?.prefix == wanted.prefix) {
      return LabObservation.passed(
        '$node $iface has the required IPv4 address and prefix.',
        'المنفذ $iface على $node يحمل عنوان IPv4 والبادئة المطلوبين.',
      );
    }
    return LabObservation.failed(
      '$node $iface does not have the required IPv4 address and prefix.',
      'المنفذ $iface على $node لا يحمل عنوان IPv4 والبادئة المطلوبين.',
    );
  }

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final wanted = LabIpv4.tryParse(address);
    if (wanted == null) {
      return const LabObservation.notChecked(
        'The rubric address is not a valid IPv4 address/prefix.',
        'عنوان الـ rubric ليس عنوان IPv4/بادئة صالحة.',
      );
    }
    if (node.isNotEmpty || iface.isNotEmpty) return _exact(evidence, wanted);
    final seen = <String>[];
    var usableEvidence = false;
    for (final device in evidence.devices) {
      if (deviceType.isNotEmpty && !device.kind.contains(deviceType)) continue;
      for (final iface in device.parsed.interfaces.values) {
        final cidr = iface.ipCidr;
        if (cidr == null) continue;
        usableEvidence = true;
        seen.add('${device.name} ${iface.name} $cidr');
        final parsed = LabIpv4.tryParse(cidr);
        if (parsed == null) continue;
        if (parsed.address == wanted.address &&
            parsed.prefix == wanted.prefix) {
          return LabObservation.passed(
            '${device.name} ${iface.name} is configured with $cidr.',
            '${device.name} ${iface.name} مُهيأ بالعنوان $cidr.',
          );
        }
      }
      for (final port in device.ports) {
        final cidr = LabIpv4.cidrOf(
          '${port['ip'] ?? ''}',
          '${port['mask'] ?? ''}',
        );
        if (cidr == null) continue;
        usableEvidence = true;
        seen.add('${device.name} ${port['name'] ?? ''} $cidr');
        final parsed = LabIpv4.tryParse(cidr);
        if (parsed == null) continue;
        if (parsed.address == wanted.address &&
            parsed.prefix == wanted.prefix) {
          return LabObservation.passed(
            '${device.name} ${port['name'] ?? ''} is configured with $cidr.',
            '${device.name} ${port['name'] ?? ''} مُهيأ بالعنوان $cidr.',
          );
        }
      }
      if (device.configurationUsable) usableEvidence = true;
    }
    final observed = seen.isEmpty
        ? 'No IPv4 address is configured on any saved interface.'
        : 'Addresses found: ${seen.join('; ')}.';
    final observedAr = seen.isEmpty
        ? 'لا يوجد عنوان IPv4 مُهيأ على أي واجهة محفوظة.'
        : 'العناوين الموجودة: ${seen.join('; ')}.';
    return usableEvidence
        ? LabObservation.failed(observed, observedAr)
        : LabObservation.notChecked(observed, observedAr);
  }
}

class _DhcpPoolCheck extends LabCheck {
  final String subnet;
  final String gateway;
  final String serverAddress;
  const _DhcpPoolCheck(
    this.subnet, {
    this.gateway = '',
    this.serverAddress = '',
  });

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final wanted = LabIpv4.tryParse(subnet);
    if (wanted == null) {
      return const LabObservation.notChecked(
        'The rubric subnet is not a valid IPv4 subnet.',
        'شبكة الـ rubric ليست شبكة IPv4 صالحة.',
      );
    }
    final rows = <String>[];
    var found = false;
    var disabled = false;
    for (final device in evidence.devices) {
      if (serverAddress.isNotEmpty &&
          (device.kind != 'server' ||
              !device.ports.any((port) => '${port['ip']}' == serverAddress))) {
        continue;
      }
      for (final pool in device.dhcpPools) {
        final cidr = pool.cidr;
        final parsedCidr = cidr == null ? null : LabIpv4.tryParse(cidr);
        final sameNetwork =
            parsedCidr != null &&
            parsedCidr.prefix == wanted.prefix &&
            parsedCidr.network == wanted.network;
        final where =
            '${device.name} pool ${pool.name.isEmpty ? '(unnamed)' : pool.name}';
        rows.add(
          '$where: ${cidr ?? 'no subnet'}'
          '${pool.gateway.isEmpty ? '' : ', gateway ${pool.gateway}'}'
          '${pool.enabled == 'false' ? ', service disabled' : ''} '
          '(${pool.source})',
        );
        if (!sameNetwork) continue;
        if (pool.enabled == 'false') {
          disabled = true;
          continue;
        }
        if (gateway.isNotEmpty && pool.gateway != gateway) continue;
        found = true;
      }
    }
    final observedEn = rows.isEmpty
        ? 'No DHCP pool is saved in this file.'
        : rows.join('. ');
    final observedAr = rows.isEmpty
        ? 'لا يوجد أي DHCP pool محفوظ في هذا الملف.'
        : rows.join('. ');
    if (found) return LabObservation.passed(observedEn, observedAr);
    if (rows.isEmpty) {
      return LabObservation.failed(
        'No DHCP pool was found${serverAddress.isEmpty ? ' in the file' : ' on a server at $serverAddress'}. Expected a pool for $subnet'
            '${gateway.isEmpty ? '' : ' with default router $gateway'}.',
        'لم يُعثر على نطاق DHCP${serverAddress.isEmpty ? ' في الملف' : ' على خادم بالعنوان $serverAddress'}. المطلوب نطاق للشبكة $subnet'
            '${gateway.isEmpty ? '' : ' مع بوابة افتراضية $gateway'}.',
      );
    }
    if (disabled) {
      return LabObservation.failed(
        '$observedEn The DHCP service is off, so the pool cannot serve a client.',
        '$observedAr خدمة DHCP متوقفة، فلا يمكن للـ pool خدمة أي عميل.',
      );
    }
    return LabObservation.failed(observedEn, observedAr);
  }
}

class _HostsDhcpCheck extends LabCheck {
  const _HostsDhcpCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final hosts = evidence.hosts
        .where((d) => d.kind == 'pc' || d.kind == 'laptop')
        .toList();
    if (hosts.isEmpty) {
      return const LabObservation.failed(
        'The file contains no PC or laptop to receive a DHCP lease.',
        'لا يحتوي الملف على أي حاسوب أو حاسوب محمول ليحصل على عنوان DHCP.',
      );
    }
    final linesEn = <String>[];
    final linesAr = <String>[];
    var unknown = false;
    var staticHost = false;
    var automatic = 0;
    for (final host in hosts) {
      final dhcp = host.dhcpClient;
      if (dhcp == true) {
        automatic++;
        linesEn.add('${host.name}: DHCP (automatic addressing)');
        linesAr.add('${host.name}: DHCP (عنونة تلقائية)');
      } else if (dhcp == false) {
        staticHost = true;
        linesEn.add('${host.name}: a static address is configured');
        linesAr.add('${host.name}: عنوان ثابت مُهيأ');
      } else {
        unknown = true;
        linesEn.add('${host.name}: no DHCP setting is saved on its port');
        linesAr.add('${host.name}: لا يوجد إعداد DHCP محفوظ على منفذه');
      }
    }
    final observedEn = linesEn.join('. ');
    final observedAr = linesAr.join('. ');
    // The brief asks for two PCs. An extra PC that was left static does not
    // undo the two that are automatic, and is not failed on its behalf.
    if (automatic >= 2) return LabObservation.passed(observedEn, observedAr);
    if (staticHost) return LabObservation.failed(observedEn, observedAr);
    if (unknown) return LabObservation.notChecked(observedEn, observedAr);
    return LabObservation.failed(observedEn, observedAr);
  }
}

class _HostPathToRouterCheck extends LabCheck {
  final int minimum;
  const _HostPathToRouterCheck({this.minimum = 2});

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final hosts = evidence.hosts
        .where((d) => d.kind == 'pc' || d.kind == 'laptop')
        .toList();
    if (hosts.isEmpty) {
      return const LabObservation.failed(
        'The file contains no PC or laptop.',
        'لا يحتوي الملف على أي حاسوب أو حاسوب محمول.',
      );
    }
    if (evidence.routers.isEmpty) {
      return const LabObservation.failed(
        'The file contains no router.',
        'لا يحتوي الملف على أي راوتر.',
      );
    }
    final linesEn = <String>[];
    final linesAr = <String>[];
    var ok = 0;
    var failed = false;
    var unknown = false;
    for (final host in hosts) {
      final reached = evidence.reachesRouter(host);
      if (reached == true) {
        ok++;
        linesEn.add('${host.name}: cabled through switches to a router');
        linesAr.add('${host.name}: موصول عبر السويتشات إلى راوتر');
      } else if (reached == false) {
        failed = true;
        linesEn.add('${host.name}: no cable path to a router');
        linesAr.add('${host.name}: لا يوجد مسار كبلات إلى راوتر');
      } else {
        unknown = true;
        linesEn.add('${host.name}: its cable path could not be resolved');
        linesAr.add('${host.name}: تعذّر تتبّع مسار كبلاته');
      }
    }
    final observedEn = linesEn.join('. ');
    final observedAr = linesAr.join('. ');
    if (failed) return LabObservation.failed(observedEn, observedAr);
    if (unknown) return LabObservation.notChecked(observedEn, observedAr);
    if (ok >= minimum) return LabObservation.passed(observedEn, observedAr);
    return LabObservation.failed(observedEn, observedAr);
  }
}

class _SshConfiguredCheck extends LabCheck {
  const _SshConfiguredCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final devices = [
      ...evidence.routers,
      ...evidence.switches,
    ].where((d) => d.configurationUsable).toList();
    if (devices.isEmpty) {
      return const LabObservation.notChecked(
        'No router or switch saved a configuration, so SSH cannot be checked.',
        'لا يوجد راوتر أو سويتش حفظ إعداداً، فلا يمكن فحص SSH.',
      );
    }
    final hit = <String>[];
    final miss = <String>[];
    for (final device in devices) {
      final text = device.config.toLowerCase();
      final ssh =
          text.contains('ip ssh') ||
          text.contains('transport input ssh') ||
          text.contains('transport preferred ssh');
      (ssh ? hit : miss).add(device.name);
    }
    final observedEn = [
      if (hit.isNotEmpty) 'SSH is configured on ${hit.join(', ')}',
      if (miss.isNotEmpty) 'no SSH setting on ${miss.join(', ')}',
    ].join('. ');
    final observedAr = [
      if (hit.isNotEmpty) 'SSH مُهيأ على ${hit.join(', ')}',
      if (miss.isNotEmpty) 'لا يوجد إعداد SSH على ${miss.join(', ')}',
    ].join('. ');
    if (hit.isEmpty) return LabObservation.failed(observedEn, observedAr);
    return miss.isEmpty
        ? LabObservation.passed(observedEn, observedAr)
        : LabObservation.failed(observedEn, observedAr);
  }
}

class _PortSecurityCheck extends LabCheck {
  const _PortSecurityCheck();

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final switches = evidence.switches
        .where((d) => d.configurationUsable)
        .toList();
    if (switches.isEmpty) {
      return const LabObservation.notChecked(
        'No switch saved a configuration, so port security cannot be checked.',
        'لا يوجد سويتش حفظ إعداداً، فلا يمكن فحص أمن المنفذ.',
      );
    }
    final hit = <String>[];
    final miss = <String>[];
    for (final device in switches) {
      final ports = device.parsed.interfaces.values
          .where(
            (iface) => iface.lines.any(
              (line) =>
                  line.toLowerCase().startsWith('switchport port-security'),
            ),
          )
          .map((iface) => iface.name)
          .toList();
      if (ports.isEmpty) {
        miss.add(device.name);
      } else {
        hit.add('${device.name} (${ports.join(', ')})');
      }
    }
    final observedEn = [
      if (hit.isNotEmpty) 'port security on ${hit.join('; ')}',
      if (miss.isNotEmpty) 'no port security on ${miss.join(', ')}',
    ].join('. ');
    final observedAr = [
      if (hit.isNotEmpty) 'أمن المنفذ مفعّل على ${hit.join('; ')}',
      if (miss.isNotEmpty) 'أمن المنفذ غير مفعّل على ${miss.join(', ')}',
    ].join('. ');
    if (hit.isEmpty) return LabObservation.failed(observedEn, observedAr);
    return miss.isEmpty
        ? LabObservation.passed(observedEn, observedAr)
        : LabObservation.failed(observedEn, observedAr);
  }
}

class _DevicesOfTypeCheck extends LabCheck {
  final String type;
  final int minimum;
  const _DevicesOfTypeCheck(this.type, {this.minimum = 1});

  @override
  LabObservation evaluate(LabEvidence evidence) {
    final wanted = type.toLowerCase();
    final matches = evidence.devices
        .where((d) => d.kind.contains(wanted))
        .toList();
    final observed =
        '${_plural(matches.length, type, '${type}s')} found'
        '${matches.isEmpty ? '' : ': ${matches.map((d) => d.name).join(', ')}'}';
    final observedAr =
        'وُجد ${matches.length} من نوع $type'
        '${matches.isEmpty ? '' : ': ${matches.map((d) => d.name).join(', ')}'}';
    return matches.length >= minimum
        ? LabObservation.passed(observed, observedAr)
        : LabObservation.failed(observed, observedAr);
  }
}
