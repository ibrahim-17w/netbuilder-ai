import 'graded_lab_catalog.dart';
import 'lab_file_tools.dart';
import 'lab_grading.dart';
import 'lab_submission_service.dart';

/// What one saved Packet Tracer file lets NetBuilder prove, and what it does
/// not.
///
/// The report is built from the same decode and audit every grade uses, so the
/// version, counts and limitations describe the submitted bytes. Saved-file
/// evidence is deliberately separated from runtime evidence: a readable save
/// never implies that Packet Tracer forwarded a packet.
enum PktCompatibilityState {
  /// The container decoded and the inventory is complete.
  readable,

  /// The container decoded, but some records or settings were unreadable.
  partial,

  /// Nothing could be decoded; the reason is in [problem].
  rejected,
}

enum PktCompatibilityCheck { passed, missed, notChecked }

class PktCompatibilityObjective {
  final String title;
  final String titleAr;
  final PktCompatibilityCheck status;
  final LabRequirementType? requirementType;
  final String observed;
  final String observedAr;

  const PktCompatibilityObjective({
    required this.title,
    required this.titleAr,
    required this.status,
    this.requirementType,
    required this.observed,
    required this.observedAr,
  });
}

/// The rubric result for one file. Kept apart from [LabGrade] so a report can
/// omit scores entirely while a timed exam is still running.
class PktCompatibilityGrade {
  final String summary;
  final String summaryAr;
  final int earned;
  final int totalPoints;
  final int assessed;
  final int pending;
  final List<PktCompatibilityObjective> objectives;

  const PktCompatibilityGrade({
    required this.summary,
    required this.summaryAr,
    required this.earned,
    required this.totalPoints,
    required this.assessed,
    required this.pending,
    required this.objectives,
  });

  bool get complete => pending == 0;

  factory PktCompatibilityGrade.fromGrade(LabGrade grade) =>
      PktCompatibilityGrade(
        summary: grade.summary(),
        summaryAr: grade.summary(arabic: true),
        earned: grade.earned,
        totalPoints: grade.totalPoints,
        assessed: grade.assessed,
        pending: grade.pending,
        objectives: [
          for (final row in grade.results)
            PktCompatibilityObjective(
              title: row.objective.title,
              requirementType: row.objective.type,
              titleAr: row.objective.titleAr,
              status: switch (row.status) {
                LabObjectiveStatus.passed => PktCompatibilityCheck.passed,
                LabObjectiveStatus.failed => PktCompatibilityCheck.missed,
                LabObjectiveStatus.notChecked =>
                  PktCompatibilityCheck.notChecked,
              },
              observed: row.observed,
              observedAr: row.observedAr,
            ),
        ],
      );
}

/// A specific, already-verified edit the existing repair workflow can make.
class PktCompatibilityRepair {
  final bool available;
  final List<String> edits;
  final String copyName;

  const PktCompatibilityRepair({
    this.available = false,
    this.edits = const [],
    this.copyName = '',
  });

  const PktCompatibilityRepair.unavailable()
    : available = false,
      edits = const [],
      copyName = '';
}

/// Derived presentation for one already-open revision. This is not a file
/// reader or freshness proof. Exam mode deliberately never computes a grade.
class LabInspectionView {
  final LabFileInspection file;
  final GradedLab? lab;
  final bool examActive;

  LabInspectionView(this.file, this.lab, this.examActive);

  late final LabGrade? grade = !examActive && lab != null
      ? file.grade(lab!)
      : null;
  late final PktCompatibilityReport report = PktCompatibilityReport._build(
    file,
    lab: lab,
    examActive: examActive,
    reviewedGrade: grade,
  );
}

/// One display slot, tied to the current file object, rubric and exam mode.
/// A newly decoded file, even with the same name/hash, gets a new view.
class LabInspectionViewSlot {
  LabInspectionView? _current;
  LabInspectionView? forFile(
    LabFileInspection? file,
    GradedLab? lab,
    bool examActive,
  ) {
    if (file == null) return _current = null;
    final prior = _current;
    if (prior != null &&
        identical(prior.file, file) &&
        identical(prior.lab, lab) &&
        prior.examActive == examActive) {
      return prior;
    }
    return _current = LabInspectionView(file, lab, examActive);
  }
}

enum PktSavedFeature {
  ipv4,
  vlans,
  trunks,
  dot1q,
  dhcpPools,
  ospf,
  ipv4StaticRoute,
}

typedef PktSavedModelObservation = ({
  String model,
  String type,
  int deviceCount,
  int readableConfigs,
  Set<PktSavedFeature> features,
});

class PktCompatibilityReport {
  final String fileName;
  final int byteSize;
  final String hash;
  final PktCompatibilityState state;
  final String savedVersion;
  final String formatRoot;
  final bool decoded;
  final int deviceCount;
  final int linkCount;
  final bool inventoryComplete;
  final int configRead;
  final int configCapable;
  final String? problem;
  final String? problemKind;
  final List<String> limitations;
  final PktCompatibilityGrade? grade;
  final PktCompatibilityRepair repair;
  final bool examActive;
  final List<PktSavedModelObservation> savedModels;

  const PktCompatibilityReport({
    required this.fileName,
    required this.byteSize,
    required this.hash,
    required this.state,
    required this.savedVersion,
    required this.formatRoot,
    required this.decoded,
    required this.deviceCount,
    required this.linkCount,
    required this.inventoryComplete,
    required this.configRead,
    required this.configCapable,
    required this.limitations,
    required this.repair,
    this.problem,
    this.problemKind,
    this.grade,
    this.examActive = false,
    this.savedModels = const [],
  });

  /// Read the version, inventory and limitations out of the same audit a
  /// grade is bound to.
  ///
  /// [lab] supplies the rubric for objective results and repair advice.
  /// [examActive] suppresses every score, objective result and repair edit
  /// until the timer has finished.
  factory PktCompatibilityReport.fromInspection(
    LabFileInspection file, {
    GradedLab? lab,
    bool examActive = false,
    List<String> extraLimitations = const [],
  }) => PktCompatibilityReport._build(
    file,
    lab: lab,
    examActive: examActive,
    extraLimitations: extraLimitations,
    reviewedGrade: lab != null && !examActive ? file.grade(lab) : null,
  );

  factory PktCompatibilityReport._build(
    LabFileInspection file, {
    required GradedLab? lab,
    required bool examActive,
    required LabGrade? reviewedGrade,
    List<String> extraLimitations = const [],
  }) {
    final audit = file.audit;
    final savedVersion = '${audit['packetTracerVersion'] ?? ''}'.trim();
    final formatRoot = '${audit['formatRoot'] ?? ''}'.trim();
    final inventoryComplete = audit['inventoryComplete'] == true;
    final devices = (audit['devices'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final links = (audit['links'] as List? ?? const []).length;
    final configRead = devices
        .where((device) => device['configObserved'] == true)
        .length;
    final configCapable = devices.where(_carriesConfig).length;
    final limitations = <String>[];
    if (!inventoryComplete) {
      limitations.add(
        'Some device or cable records could not be decoded. The inventory '
        'counts cover only the records that could be read.',
      );
    }
    if (configRead < configCapable) {
      limitations.add(
        '${configCapable - configRead} of $configCapable router/switch records '
        'have no readable saved configuration, so any check that needs '
        'those settings is marked "Not checked".',
      );
    }
    if (savedVersion.isEmpty) {
      limitations.add(
        'The save carries no VERSION metadata, so the Packet Tracer version '
        'is Unknown. Decoding and inventory do not depend on it.',
      );
    } else if (!RegExp(r'^\d+(\.\d+){1,3}$').hasMatch(savedVersion)) {
      limitations.add(
        'The VERSION tag reads "$savedVersion", which is not a Packet Tracer '
        'release number. NetBuilder reports it verbatim rather than '
        'guessing a version.',
      );
    }
    limitations.add(
      'Runtime evidence is not part of a saved file. DHCP leases, OSPF '
      'adjacency and ICMP forwarding stay "Not checked" until they are '
      'observed in Packet Tracer or attached as output.',
    );
    limitations.addAll(extraLimitations);
    if (examActive) {
      limitations.add(
        'Scores, objective results and repair advice stay hidden until the '
        'timed exam finishes.',
      );
    }
    PktCompatibilityGrade? grade;
    var repair = const PktCompatibilityRepair.unavailable();
    if (reviewedGrade != null && lab != null && !examActive) {
      grade = PktCompatibilityGrade.fromGrade(reviewedGrade);
      final edits = LabFileTools.repairAdviceForReview(file, reviewedGrade);
      if (edits.isNotEmpty) {
        repair = PktCompatibilityRepair(
          available: true,
          edits: edits,
          copyName: _repairCopyName(file.name),
        );
      }
    }
    return PktCompatibilityReport(
      fileName: file.name,
      byteSize: file.bytes.length,
      hash: file.hash,
      state: inventoryComplete && configRead >= configCapable
          ? PktCompatibilityState.readable
          : PktCompatibilityState.partial,
      savedVersion: savedVersion,
      formatRoot: formatRoot,
      decoded: true,
      deviceCount: devices.length,
      linkCount: links,
      inventoryComplete: inventoryComplete,
      configRead: configRead,
      configCapable: configCapable,
      limitations: limitations,
      grade: grade,
      repair: repair,
      examActive: examActive,
      savedModels: examActive ? const [] : _observedModels(file),
    );
  }

  /// A file the picker could not turn into a save.
  factory PktCompatibilityReport.rejected({
    required String fileName,
    required String kind,
    required String message,
    int byteSize = 0,
  }) {
    final activity =
        kind == 'activity-archive' ||
        message.toLowerCase().contains('.pka') ||
        message.toLowerCase().contains('zipped');
    final next = activity
        ? 'Grading expects a .pkt save. Open the .pka activity in Packet Tracer, choose File > Save As, and submit the .pkt.'
        : switch (kind) {
            'missing' =>
              'Pick the file again from the folder Packet Tracer saved it in.',
            'empty' =>
              'An empty file cannot be a Packet Tracer save. Save it again from Packet Tracer.',
            'too-large' =>
              'The desktop grader uses the same 80 MB limit, so moving the file '
                  'does not help. Open it in Packet Tracer and save only the '
                  'topology you need, then submit that smaller .pkt.',
            'unreadable' =>
              'Close Packet Tracer if it still holds the file, then choose it again.',
            'format' =>
              'NetBuilder reads encrypted .pkt saves. Export the activity as .pkt and submit that file.',
            'decode' =>
              'The .pkt container could not be decrypted. Re-save it from Packet Tracer, or open the revision that was reviewed.',
            _ =>
              'Choose the .pkt file Packet Tracer saved, not a capture or an exported document.',
          };
    return PktCompatibilityReport(
      fileName: fileName,
      byteSize: byteSize,
      hash: '',
      state: PktCompatibilityState.rejected,
      savedVersion: '',
      formatRoot: '',
      decoded: false,
      deviceCount: 0,
      linkCount: 0,
      inventoryComplete: false,
      configRead: 0,
      configCapable: 0,
      problem: message,
      problemKind: activity ? 'activity-archive' : kind,
      limitations: [message, next],
      repair: const PktCompatibilityRepair.unavailable(),
    );
  }

  /// The exam-safe facts to store beside an accepted submission. Scores and
  /// objective rows are excluded on purpose; they already live in [LabGrade].
  LabFileCompatibility get compatibility => LabFileCompatibility(
    fileName: fileName,
    byteSize: byteSize,
    hash: hash,
    state: state,
    savedVersion: savedVersion,
    formatRoot: formatRoot,
    decoded: decoded,
    deviceCount: deviceCount,
    linkCount: linkCount,
    inventoryComplete: inventoryComplete,
    configRead: configRead,
    configCapable: configCapable,
    problem: problem,
    limitations: [
      for (final limitation in limitations)
        if (!examActive || !limitation.startsWith('Scores, objective'))
          limitation,
    ],
  );

  /// Rebuild the display model from a stored submission without decoding the
  /// file again. A grade is shown only when it belongs to the same hash.
  factory PktCompatibilityReport.fromCompatibility(
    LabFileCompatibility compatibility, {
    LabGrade? grade,
    bool examActive = false,
  }) {
    final bound = grade != null && grade.fileHash == compatibility.hash
        ? grade
        : null;
    return PktCompatibilityReport(
      fileName: compatibility.fileName,
      byteSize: compatibility.byteSize,
      hash: compatibility.hash,
      state: compatibility.state,
      savedVersion: compatibility.savedVersion,
      formatRoot: compatibility.formatRoot,
      decoded: compatibility.decoded,
      deviceCount: compatibility.deviceCount,
      linkCount: compatibility.linkCount,
      inventoryComplete: compatibility.inventoryComplete,
      configRead: compatibility.configRead,
      configCapable: compatibility.configCapable,
      problem: compatibility.problem,
      limitations: [
        ...compatibility.limitations,
        if (grade != null && bound == null)
          'The saved grade belongs to a different file hash, so it is not '
              'shown with this file.',
        if (examActive)
          'Scores, objective results and repair advice stay hidden until the '
              'timed exam finishes.',
      ],
      grade: !examActive && bound != null
          ? PktCompatibilityGrade.fromGrade(bound)
          : null,
      repair: const PktCompatibilityRepair.unavailable(),
      examActive: examActive,
    );
  }

  static List<PktSavedModelObservation> _observedModels(
    LabFileInspection file,
  ) {
    final rows = <(String, String), PktSavedModelObservation>{};
    final staticRoute = RegExp(
      r'^ip route\s+\d+(?:\.\d+){3}\s+\d+(?:\.\d+){3}\s+\S+',
      caseSensitive: false,
      multiLine: true,
    );
    for (final device in file.evidence.devices) {
      final model = device.model.trim();
      final key = (model, device.type);
      final old = rows[key];
      final parsed = device.parsed;
      final readable = device.configurationUsable;
      final features = <PktSavedFeature>{
        ...?old?.features,
        if (device.addresses.isNotEmpty) PktSavedFeature.ipv4,
        if (device.vlanIds.isNotEmpty || parsed.declaredVlans.isNotEmpty)
          PktSavedFeature.vlans,
        if (readable && device.trunkInterfaces.isNotEmpty)
          PktSavedFeature.trunks,
        if (readable && parsed.routerVlanInterfaces.isNotEmpty)
          PktSavedFeature.dot1q,
        if (device.dhcpPools.isNotEmpty) PktSavedFeature.dhcpPools,
        if (readable && parsed.ospfProcesses > 0) PktSavedFeature.ospf,
        if (readable && staticRoute.hasMatch(device.config))
          PktSavedFeature.ipv4StaticRoute,
      };
      rows[key] = (
        model: model,
        type: device.type,
        deviceCount: 1 + (old?.deviceCount ?? 0),
        readableConfigs: (readable ? 1 : 0) + (old?.readableConfigs ?? 0),
        features: Set.unmodifiable(features),
      );
    }
    return List.unmodifiable(
      rows.values.toList()..sort((a, b) {
        final model = a.model.compareTo(b.model);
        return model == 0 ? a.type.compareTo(b.type) : model;
      }),
    );
  }

  bool get hasVersion => savedVersion.isNotEmpty;

  String get displayVersion => hasVersion ? savedVersion : 'Unknown';

  bool get isActivityArchive => problemKind == 'activity-archive';

  bool get isPartial => state == PktCompatibilityState.partial;

  /// Results exist only when a rubric was graded and the timer is not hiding
  /// them.
  bool get showsResults => !examActive && grade != null;

  String get inventoryLine =>
      decoded ? '$deviceCount devices · $linkCount cables' : 'Not read';

  String get configLine => decoded
      ? '$configRead of $configCapable router/switch records with saved configuration'
      : 'Not read';

  /// The short matrix this build has evidence for. Decoding, inventory,
  /// grading and native verification are separate claims on purpose.
  static const matrix = <PktCompatibilityMatrixRow>[
    PktCompatibilityMatrixRow(
      version: '7.3.0',
      decoding: 'Read',
      inventory: 'Read',
      grading: 'Not verified',
      native: 'Not verified',
      note:
          'One of 48 local training labs previously decoded by the desktop reader.',
    ),
    PktCompatibilityMatrixRow(
      version: '7.3.1',
      decoding: 'Read',
      inventory: 'Read',
      grading: 'Not verified',
      native: 'Not verified',
      note: 'Same local training set; no live simulator observation here.',
    ),
    PktCompatibilityMatrixRow(
      version: '8.0.0',
      decoding: 'Read',
      inventory: 'Read',
      grading: 'Not verified',
      native: 'Not verified',
      note: 'Same local training set; no live simulator observation here.',
    ),
    PktCompatibilityMatrixRow(
      version: '8.0.1',
      decoding: 'Read',
      inventory: 'Read',
      grading: 'Not verified',
      native: 'Not verified',
      note: 'Same local training set; no live simulator observation here.',
    ),
    PktCompatibilityMatrixRow(
      version: '8.2.0',
      decoding: 'Read',
      inventory: 'Read',
      grading: 'Not verified',
      native: 'Not verified',
      note: 'Same local training set; no live simulator observation here.',
    ),
    PktCompatibilityMatrixRow(
      version: '9.0.0',
      decoding: 'Verified',
      inventory: 'Verified',
      grading: 'Verified on local lab fixtures',
      native: 'Observed in Packet Tracer 9.0.0 (guest VLAN, DHCP relay, OSPF)',
      note:
          'The four live-check saves are 9.0.0.0810; the same desktop reader decoded 48 local training labs across 7.3.0-9.0.0.',
    ),
    PktCompatibilityMatrixRow(
      version: '7.2.1 and earlier',
      decoding: 'Not verified',
      inventory: 'Not verified',
      grading: 'Not verified',
      native: 'Not verified',
      note: 'The older fallback has no verified sample in this checkout.',
    ),
  ];

  static bool _carriesConfig(Map device) {
    final kind = '${device['type'] ?? device['kind'] ?? ''}'.toLowerCase();
    return kind.contains('router') ||
        kind.contains('switch') ||
        kind.contains('firewall') ||
        kind.contains('multilayer');
  }

  static String _repairCopyName(String name) {
    final stem = name.replaceFirst(RegExp(r'\.pkt$', caseSensitive: false), '');
    return '$stem-repaired.pkt';
  }
}

/// What one submission file proved about itself, scoped to the file hash.
///
/// This is the piece a timed exam may display while the timer runs: filename,
/// saved Packet Tracer version and whether the container decoded. It is
/// persisted beside [LabGrade] so reopening an attempt does not decode the
/// file again and cannot attach facts from a later replacement.
class LabFileCompatibility {
  final String fileName;
  final int byteSize;
  final String hash;
  final PktCompatibilityState state;
  final String savedVersion;
  final String formatRoot;
  final bool decoded;
  final int deviceCount;
  final int linkCount;
  final bool inventoryComplete;
  final int configRead;
  final int configCapable;
  final String? problem;
  final List<String> limitations;

  const LabFileCompatibility({
    required this.fileName,
    required this.byteSize,
    required this.hash,
    required this.state,
    required this.savedVersion,
    required this.formatRoot,
    required this.decoded,
    required this.deviceCount,
    required this.linkCount,
    required this.inventoryComplete,
    required this.configRead,
    required this.configCapable,
    required this.limitations,
    this.problem,
  });

  /// Read the facts from an already-decoded inspection; no second decode.
  factory LabFileCompatibility.fromInspection(LabFileInspection file) =>
      PktCompatibilityReport.fromInspection(file).compatibility;

  factory LabFileCompatibility.fromJson(Map<String, dynamic> json) =>
      LabFileCompatibility(
        fileName: '${json['fileName'] ?? ''}',
        byteSize: (json['byteSize'] as num?)?.toInt() ?? 0,
        hash: '${json['hash'] ?? ''}',
        state: PktCompatibilityState.values.firstWhere(
          (value) => value.name == json['state'],
          orElse: () => PktCompatibilityState.rejected,
        ),
        savedVersion: '${json['savedVersion'] ?? ''}',
        formatRoot: '${json['formatRoot'] ?? ''}',
        decoded: json['decoded'] == true,
        deviceCount: (json['deviceCount'] as num?)?.toInt() ?? 0,
        linkCount: (json['linkCount'] as num?)?.toInt() ?? 0,
        inventoryComplete: json['inventoryComplete'] == true,
        configRead: (json['configRead'] as num?)?.toInt() ?? 0,
        configCapable: (json['configCapable'] as num?)?.toInt() ?? 0,
        problem: json['problem']?.toString(),
        limitations: [
          for (final row in (json['limitations'] as List? ?? const []))
            if (row is String) row,
        ],
      );

  Map<String, dynamic> toJson() => {
    'fileName': fileName,
    'byteSize': byteSize,
    'hash': hash,
    'state': state.name,
    'savedVersion': savedVersion,
    'formatRoot': formatRoot,
    'decoded': decoded,
    'deviceCount': deviceCount,
    'linkCount': linkCount,
    'inventoryComplete': inventoryComplete,
    'configRead': configRead,
    'configCapable': configCapable,
    if (problem != null) 'problem': problem,
    'limitations': limitations,
  };

  bool get hasVersion => savedVersion.isNotEmpty;

  String get displayVersion => hasVersion ? savedVersion : 'Unknown';

  bool get isPartial => state == PktCompatibilityState.partial;

  String get inventoryLine =>
      decoded ? '$deviceCount devices · $linkCount cables' : 'Not read';

  String get configLine => decoded
      ? '$configRead of $configCapable router/switch records with saved '
            'configuration'
      : 'Not read';

  String readability({bool arabic = false}) => switch (state) {
    PktCompatibilityState.readable => arabic ? 'مقروء' : 'Readable',
    PktCompatibilityState.partial =>
      arabic ? 'مقروء جزئياً' : 'Partly readable',
    PktCompatibilityState.rejected => arabic ? 'غير مقروء' : 'Not readable',
  };
}

class PktCompatibilityMatrixRow {
  final String version;
  final String decoding;
  final String inventory;
  final String grading;
  final String native;
  final String note;

  const PktCompatibilityMatrixRow({
    required this.version,
    required this.decoding,
    required this.inventory,
    required this.grading,
    required this.native,
    required this.note,
  });
}
