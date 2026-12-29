import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../memory_service.dart';
import 'graded_lab_catalog.dart';
import 'lab_evidence.dart';
import 'lab_grading.dart';
import 'lab_submission_service.dart';

/// Which side of a saved case a revision belongs to.
enum LabCaseSide { original, repaired }

/// The learner cancelled the explicit save before a record was written.
class LabCaseSaveCancelled implements Exception {
  const LabCaseSaveCancelled();

  @override
  String toString() => 'Case save cancelled.';
}

/// One archived file revision, identified by the SHA-256 of its exact bytes.
///
/// The display name is kept beside the hash rather than used as identity:
/// two files can be called `trunk-repair.pkt` and still be different
/// revisions.
class LabCaseRevision {
  final String hash;
  final String name;
  final int bytes;
  final LabGrade? grade;

  const LabCaseRevision({
    required this.hash,
    required this.name,
    required this.bytes,
    this.grade,
  });

  String get shortHash => hash.length <= 12 ? hash : hash.substring(0, 12);

  Map<String, dynamic> toJson() => {
    'hash': hash,
    'name': name,
    'bytes': bytes,
    if (grade != null) 'grade': grade!.toJson(),
  };

  factory LabCaseRevision.fromJson(Map<String, dynamic> json) {
    final grade = json['grade'];
    return LabCaseRevision(
      hash: '${json['hash'] ?? ''}',
      name: '${json['name'] ?? ''}',
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
      grade: grade is Map
          ? LabGrade.fromJson(Map<String, dynamic>.from(grade))
          : null,
    );
  }
}

/// One saved-configuration difference between the two revisions.
///
/// [device] and [port] are structured so the workspace and chat can name the
/// exact place, while [description] is what a person reads.
class LabCaseChange {
  final String device;
  final String port;
  final String before;
  final String after;
  final String description;

  const LabCaseChange({
    this.device = '',
    this.port = '',
    this.before = '',
    this.after = '',
    required this.description,
  });

  Map<String, dynamic> toJson() => {
    'device': device,
    'port': port,
    'before': before,
    'after': after,
    'description': description,
  };

  factory LabCaseChange.fromJson(Map<String, dynamic> json) => LabCaseChange(
    device: '${json['device'] ?? ''}',
    port: '${json['port'] ?? ''}',
    before: '${json['before'] ?? ''}',
    after: '${json['after'] ?? ''}',
    description: '${json['description'] ?? ''}',
  );
}

/// One rubric objective whose status changed between the two revisions.
class LabCaseObjectiveChange {
  final String objectiveId;
  final String title;
  final String titleAr;
  final String before;
  final String after;

  const LabCaseObjectiveChange({
    required this.objectiveId,
    required this.title,
    required this.titleAr,
    required this.before,
    required this.after,
  });

  String summary({bool arabic = false}) {
    final label = arabic && titleAr.trim().isNotEmpty ? titleAr : title;
    return '$label · ${_status(before, arabic: arabic)} → '
        '${_status(after, arabic: arabic)}';
  }

  Map<String, dynamic> toJson() => {
    'objectiveId': objectiveId,
    'title': title,
    'titleAr': titleAr,
    'before': before,
    'after': after,
  };

  factory LabCaseObjectiveChange.fromJson(Map<String, dynamic> json) =>
      LabCaseObjectiveChange(
        objectiveId: '${json['objectiveId'] ?? ''}',
        title: '${json['title'] ?? ''}',
        titleAr: '${json['titleAr'] ?? ''}',
        before: '${json['before'] ?? ''}',
        after: '${json['after'] ?? ''}',
      );
}

/// The deterministic comparison of two exact revisions.
class LabCaseComparison {
  final List<LabCaseChange> changes;
  final List<LabCaseObjectiveChange> objectives;

  const LabCaseComparison({
    this.changes = const [],
    this.objectives = const [],
  });

  static LabCaseComparison between(
    LabFileInspection before,
    LabFileInspection after, {
    GradedLab? lab,
  }) {
    final changes = <LabCaseChange>[];
    final left = {
      for (final device in before.evidence.devices) device.name: device,
    };
    final right = {
      for (final device in after.evidence.devices) device.name: device,
    };
    for (final name in left.keys.where((key) => !right.containsKey(key))) {
      changes.add(
        LabCaseChange(device: name, description: 'Removed device · $name'),
      );
    }
    for (final name in right.keys.where((key) => !left.containsKey(key))) {
      changes.add(
        LabCaseChange(device: name, description: 'Added device · $name'),
      );
    }
    for (final name in right.keys.where(left.containsKey)) {
      final a = left[name]!;
      final b = right[name]!;
      if (a.model != b.model || a.type != b.type) {
        changes.add(
          LabCaseChange(
            device: name,
            description: '$name: device type/model changed',
          ),
        );
      }
      // Host addressing can change without router CLI config changing.
      Map<String, List<String>> hostPorts(LabDevice d) {
        final table = <String, List<String>>{};
        for (final row in d.ports) {
          final k = (row['name'] ?? row['port'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          final observed = {
            for (final field in ['ip', 'mask', 'gateway', 'dhcp'])
              if (row[field] != null) field: row[field],
          };
          if (observed.isNotEmpty) {
            table.putIfAbsent(k, () => []).add(jsonEncode(observed));
          }
        }
        for (final rows in table.values) {
          rows.sort();
        }
        return table;
      }

      final hostBefore = hostPorts(a), hostAfter = hostPorts(b);
      for (final port in {...hostBefore.keys, ...hostAfter.keys}) {
        if (jsonEncode(hostBefore[port]) != jsonEncode(hostAfter[port])) {
          changes.add(
            LabCaseChange(
              device: name,
              port: port,
              description: '$name $port: saved port addressing changed',
            ),
          );
        }
      }
      if (a.config == b.config) continue;
      final ports = {...a.parsed.interfaces.keys, ...b.parsed.interfaces.keys};
      final beforeCount = changes.length;
      for (final port in ports) {
        final old = a.parsed.interfaces[port];
        final next = b.parsed.interfaces[port];
        if (old?.lines.join('\n') == next?.lines.join('\n')) continue;
        String summary(LabInterface? item) {
          if (item == null) return 'absent';
          final allowed = item.trunkAllowed;
          return [
            if (item.isShutdown) 'shutdown',
            ?item.ipCidr,
            if (item.isTrunk)
              'trunk, allowed VLANs '
                  '${!item.trunkAllowListKnown
                      ? 'unverified'
                      : allowed == null
                      ? 'all'
                      : allowed.length > 24
                      ? '${allowed.length} configured'
                      : (allowed.toList()..sort()).join(',')}',
            if (item.accessVlan case final vlan?) 'access VLAN $vlan',
          ].join(' · ');
        }

        final prior = summary(old);
        final current = summary(next);
        final portName = next?.name ?? old?.name ?? port;
        changes.add(
          LabCaseChange(
            device: name,
            port: portName,
            before: prior,
            after: current,
            description: prior != current
                ? '$name $portName · '
                      '${prior.isEmpty ? 'no tracked settings' : prior} → '
                      '${current.isEmpty ? 'no tracked settings' : current}'
                : '$name $portName · interface configuration changed',
          ),
        );
      }
      if (changes.length == beforeCount) {
        changes.add(
          LabCaseChange(
            device: name,
            description: '$name · device configuration changed',
          ),
        );
      }
    }
    Set<String> cables(LabFileInspection file) => {
      for (final row in file.evidence.links)
        '${(['${row.a} ${row.aIf}', '${row.b} ${row.bIf}']..sort()).join(' ↔ ')} '
            '· ${row.cable}',
    };
    final originalCables = cables(before);
    final revisedCables = cables(after);
    for (final cable in originalCables.difference(revisedCables)) {
      changes.add(LabCaseChange(description: 'Removed link · $cable'));
    }
    for (final cable in revisedCables.difference(originalCables)) {
      changes.add(LabCaseChange(description: 'Added link · $cable'));
    }

    final objectives = <LabCaseObjectiveChange>[];
    if (lab != null) {
      final prior = {
        for (final row in before.grade(lab).results)
          row.objective.id: row.status,
      };
      for (final row in after.grade(lab).results) {
        final old = prior[row.objective.id];
        if (old == null || old == row.status) continue;
        objectives.add(
          LabCaseObjectiveChange(
            objectiveId: row.objective.id,
            title: row.objective.title,
            titleAr: row.objective.titleAr,
            before: old.name,
            after: row.status.name,
          ),
        );
      }
    }
    return LabCaseComparison(changes: changes, objectives: objectives);
  }
}

/// Saved configuration and live verification are deliberately separate.
///
/// [savedConfig] can pass from the exact saved bytes. [live] stays pending
/// until the learner supplies relevant evidence, and pasted output is
/// recorded as user-provided rather than as proof this app obtained.
class LabCaseVerification {
  final String savedConfig;
  final String live;
  final String evidence;
  final Map<String, String> evidenceByHash;
  final String nextStep;

  const LabCaseVerification({
    this.savedConfig = 'notChecked',
    this.live = 'pending',
    this.evidence = '',
    this.evidenceByHash = const {},
    this.nextStep = '',
  });

  bool get savedConfigPassed => savedConfig == 'passed';
  bool get livePending => live == 'pending';

  Map<String, dynamic> toJson() => {
    'savedConfig': savedConfig,
    'live': live,
    if (evidence.isNotEmpty) 'evidence': evidence,
    if (evidenceByHash.isNotEmpty) 'evidenceByHash': evidenceByHash,
    if (nextStep.isNotEmpty) 'nextStep': nextStep,
  };

  factory LabCaseVerification.fromJson(Map<String, dynamic> json) =>
      LabCaseVerification(
        savedConfig: _known('${json['savedConfig'] ?? ''}', const {
          'passed',
          'failed',
          'notChecked',
        }, 'notChecked'),
        live: _known('${json['live'] ?? ''}', const {
          'pending',
          'evidenceProvided',
          'passed',
          'failed',
        }, 'pending'),
        evidence: '${json['evidence'] ?? ''}',
        evidenceByHash: {
          if (json['evidenceByHash'] case final Map rows)
            for (final entry in rows.entries)
              if (entry.key is String && entry.value is String)
                entry.key as String: entry.value as String,
        },
        nextStep: '${json['nextStep'] ?? ''}',
      );
}

/// A versioned, locally stored troubleshooting case.
///
/// The record owns hashes, display names, rubric identity, objective and
/// configuration comparisons, and verification state. The `.pkt` bytes stay
/// in [LabFileArchive] under their SHA-256; this record never embeds them.
class SavedLabCase {
  static const schemaVersion = 1;

  final int schema;
  final String id;
  final String name;
  final String createdAt;
  final String updatedAt;
  final String labId;
  final int rubricVersion;
  final LabCaseRevision original;
  final LabCaseRevision repaired;
  final List<LabCaseChange> changes;
  final List<LabCaseObjectiveChange> objectives;
  final LabCaseVerification verification;

  const SavedLabCase({
    this.schema = schemaVersion,
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    required this.labId,
    required this.rubricVersion,
    required this.original,
    required this.repaired,
    this.changes = const [],
    this.objectives = const [],
    this.verification = const LabCaseVerification(),
  });

  String get originalHash => original.hash;
  String get repairedHash => repaired.hash;

  String get submittedConfigSummary {
    final before = original.grade;
    final after = repaired.grade;
    if (before == null || after == null) return 'Not graded';
    return '${before.summary()} → ${after.summary()}';
  }

  static SavedLabCase build({
    required String id,
    required String name,
    required String createdAt,
    required String updatedAt,
    required GradedLab? lab,
    required LabFileInspection original,
    required LabFileInspection repaired,
    LabCaseVerification verification = const LabCaseVerification(),
  }) {
    final before = lab == null ? null : original.grade(lab);
    final after = lab == null ? null : repaired.grade(lab);
    final comparison = LabCaseComparison.between(original, repaired, lab: lab);
    final savedConfig = after == null || after.results.isEmpty
        ? 'notChecked'
        : after.allPassed
        ? 'passed'
        : 'failed';
    return SavedLabCase(
      id: id,
      name: name.trim().isEmpty ? 'Saved troubleshooting case' : name.trim(),
      createdAt: createdAt,
      updatedAt: updatedAt,
      labId: lab?.id ?? '',
      rubricVersion: lab?.rubricVersion ?? 0,
      original: LabCaseRevision(
        hash: original.hash,
        name: original.name,
        bytes: original.bytes.length,
        grade: before,
      ),
      repaired: LabCaseRevision(
        hash: repaired.hash,
        name: repaired.name,
        bytes: repaired.bytes.length,
        grade: after,
      ),
      changes: comparison.changes,
      objectives: comparison.objectives,
      verification: LabCaseVerification(
        savedConfig: savedConfig,
        live: verification.live,
        evidence: verification.evidence,
        evidenceByHash: {
          for (final hash in [original.hash, repaired.hash])
            hash: ?verification.evidenceByHash[hash],
        },
        nextStep: verification.nextStep.trim().isEmpty
            ? _nextStep(lab, after)
            : verification.nextStep.trim(),
      ),
    );
  }

  static String _nextStep(GradedLab? lab, LabGrade? after) {
    if (after != null) {
      final unfinished = after.results
          .where((row) => row.status != LabObjectiveStatus.passed)
          .toList();
      if (unfinished.isNotEmpty) return unfinished.first.objective.lookHere;
    }
    if (lab?.id == 'labs-trunk-repair') {
      return 'In Packet Tracer, run `show interfaces trunk` on both switches, '
          'then send traffic from a staff PC and a guest PC across the trunk.';
    }
    return 'In Packet Tracer, verify forwarding and service behavior for the '
        'repaired copy; the saved file alone cannot prove live traffic.';
  }

  /// The comparison the workspace and chat both cite, without re-running the
  /// grader or trusting a newer scan.
  String comparisonSummary({bool arabic = false}) {
    final lines = <String>[
      '${arabic ? 'الأصلية' : 'Original'} · ${original.name} · '
          '${original.shortHash}',
      '${arabic ? 'المُصلحة' : 'Repaired'} · ${repaired.name} · '
          '${repaired.shortHash}',
      if (original.grade != null && repaired.grade != null)
        '${original.grade!.summary(arabic: arabic)} → '
            '${repaired.grade!.summary(arabic: arabic)}',
      for (final row in objectives) '• ${row.summary(arabic: arabic)}',
      for (final row in changes) '• ${row.description}',
      '${arabic ? 'الإعداد المحفوظ' : 'Saved configuration'} · '
          '${savedConfigLabel(verification.savedConfig, arabic: arabic)}',
      '${arabic ? 'التحقق الحي' : 'Live verification'} · '
          '${liveLabel(verification.live, arabic: arabic)}',
    ];
    if (verification.nextStep.isNotEmpty) {
      lines.add(
        '${arabic ? 'الخطوة التالية' : 'Next step'} · '
        '${verification.nextStep}',
      );
    }
    return lines.join('\n');
  }

  /// The answer to “Did that work?” for this case.
  ///
  /// It names both revisions by display name and hash, explains what the
  /// saved-file comparison proved, and refuses to upgrade a passed saved
  /// configuration into proof of live forwarding.
  String chatAnswer({bool arabic = false, bool recordedOnly = false}) {
    String t(String en, String ar) => arabic ? ar : en;
    final b = StringBuffer()
      ..writeln('**$name**')
      ..writeln()
      ..writeln(
        '${t('Original revision', 'النسخة الأصلية')} · `${original.name}` · '
        '`${original.shortHash}`',
      )
      ..writeln(
        '${t('Repaired revision', 'نسخة الإصلاح')} · `${repaired.name}` · '
        '`${repaired.shortHash}`',
      )
      ..writeln();
    final before = original.grade;
    final after = repaired.grade;
    if (before != null && after != null) {
      b
        ..writeln(
          '${t('Saved configuration', 'الإعداد المحفوظ')} · '
          '${before.summary(arabic: arabic)} → '
          '${after.summary(arabic: arabic)}',
        )
        ..writeln();
    }
    b.writeln(
      recordedOnly
          ? t('Recorded comparison:', 'المقارنة المسجلة:')
          : t('What the comparison proved:', 'ما أثبته المقارنة:'),
    );
    for (final row in objectives) {
      b.writeln('- ${row.summary(arabic: arabic)}');
    }
    for (final row in changes.take(12)) {
      b.writeln('- ${row.description}');
    }
    if (objectives.isEmpty && changes.isEmpty) {
      b.writeln(
        t(
          '- No saved-configuration difference was found.',
          '- لم يُعثر على فرق في الإعداد المحفوظ.',
        ),
      );
    }
    b
      ..writeln()
      ..writeln(
        '${t('Live verification', 'التحقق الحي')} · '
        '${liveLabel(verification.live, arabic: arabic)}',
      );
    if (verification.livePending) {
      b.writeln(
        recordedOnly
            ? t(
                'Live checks still need Packet Tracer evidence.',
                'لا تزال الفحوص الحية تتطلب دليلاً من Packet Tracer.',
              )
            : t(
                'The saved-file comparison proves configuration, not live '
                    'forwarding. Live checks stay pending until you supply relevant '
                    'Packet Tracer evidence.',
                'تُثبت المقارنة الإعداد المحفوظ لا التمرير الحي. تبقى الفحوص الحية '
                    'معلّقة حتى تقدّم دليلاً من Packet Tracer.',
              ),
      );
    }
    if (verification.evidenceByHash.isNotEmpty) {
      for (final (label, revision) in [
        (t('Original revision', 'النسخة الأصلية'), original),
        (t('Repaired revision', 'نسخة الإصلاح'), repaired),
      ]) {
        final output = verification.evidenceByHash[revision.hash];
        if (output == null || output.trim().isEmpty) continue;
        b.writeln();
        b.writeln(
          '${t('User-provided evidence', 'دليل قدّمه المستخدم')} · '
          '$label · `${revision.shortHash}`',
        );
        b.writeln(output.trim());
      }
    }
    if (verification.evidence.trim().isNotEmpty) {
      b.writeln(
        t(
          'User-provided evidence from an earlier save (revision unspecified):',
          'دليل قدّمه المستخدم في حفظ سابق (النسخة غير محددة):',
        ),
      );
      b.writeln(verification.evidence.trim());
    }
    if (verification.nextStep.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          '${t('Next verification step', 'خطوة التحقق التالية')} · '
          '${verification.nextStep}',
        );
    }
    return b.toString().trimRight();
  }

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'id': id,
    'name': name,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'labId': labId,
    'rubricVersion': rubricVersion,
    'original': original.toJson(),
    'repaired': repaired.toJson(),
    'changes': [for (final row in changes) row.toJson()],
    'objectives': [for (final row in objectives) row.toJson()],
    'verification': verification.toJson(),
  };

  factory SavedLabCase.fromJson(Map<String, dynamic> json) {
    final original = json['original'];
    final repaired = json['repaired'];
    final verification = json['verification'];
    return SavedLabCase(
      schema: (json['schema'] as num?)?.toInt() ?? schemaVersion,
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      createdAt: '${json['createdAt'] ?? ''}',
      updatedAt: '${json['updatedAt'] ?? ''}',
      labId: '${json['labId'] ?? ''}',
      rubricVersion: (json['rubricVersion'] as num?)?.toInt() ?? 0,
      original: LabCaseRevision.fromJson(
        original is Map
            ? Map<String, dynamic>.from(original)
            : const <String, dynamic>{},
      ),
      repaired: LabCaseRevision.fromJson(
        repaired is Map
            ? Map<String, dynamic>.from(repaired)
            : const <String, dynamic>{},
      ),
      changes: [
        for (final row in (json['changes'] as List? ?? const []))
          if (row is Map)
            LabCaseChange.fromJson(Map<String, dynamic>.from(row)),
      ],
      objectives: [
        for (final row in (json['objectives'] as List? ?? const []))
          if (row is Map)
            LabCaseObjectiveChange.fromJson(Map<String, dynamic>.from(row)),
      ],
      verification: verification is Map
          ? LabCaseVerification.fromJson(
              Map<String, dynamic>.from(verification),
            )
          : const LabCaseVerification(),
    );
  }
}

/// The result of reopening a case from local storage.
class LabCaseRestore {
  final SavedLabCase record;
  final LabFileInspection? original;
  final LabFileInspection? repaired;
  final List<LabCaseSide> missing;
  final List<String> notes;

  const LabCaseRestore({
    required this.record,
    this.original,
    this.repaired,
    this.missing = const [],
    this.notes = const [],
  });

  bool get complete => original != null && repaired != null;

  LabFileInspection? fileFor(LabCaseSide side) =>
      side == LabCaseSide.original ? original : repaired;
}

/// Local storage for saved cases, one versioned JSON pref.
///
/// [LabFileArchive] keeps the bytes; this store keeps the identity and the
/// comparison. A save writes both archives before the record, so a failed or
/// cancelled save leaves the previous case exactly as it was.
class SavedLabCaseStore {
  static const storeKey = 'saved-lab-cases:v1';
  static final _writes = Expando<Future<void>>();

  final MemoryService memory;
  final Directory? root;

  const SavedLabCaseStore(this.memory, {this.root});

  Future<List<SavedLabCase>> load() async {
    if (!memory.ready) return const [];
    final raw = await memory.readPref(storeKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final cases = <SavedLabCase>[];
      for (final row in decoded.whereType<Map<String, dynamic>>()) {
        try {
          final record = SavedLabCase.fromJson(row);
          if (record.id.isNotEmpty) cases.add(record);
        } on Object {
          // Preserve the other cases if a single local row is damaged.
        }
      }
      return cases..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      // A damaged local record must not take the rest of the app with it.
      return const [];
    }
  }

  Future<SavedLabCase?> byId(String id) async {
    if (id.trim().isEmpty) return null;
    for (final record in await load()) {
      if (record.id == id) return record;
    }
    return null;
  }

  Future<SavedLabCase> save({
    required String name,
    required GradedLab? lab,
    required LabFileInspection original,
    required LabFileInspection repaired,
    String? caseId,
    String? createdAt,
    LabCaseVerification verification = const LabCaseVerification(),
    bool Function()? isCancelled,
  }) async {
    if (!memory.ready) {
      throw StateError('Local case storage is unavailable.');
    }
    void checkCancelled() {
      if (isCancelled?.call() == true) throw const LabCaseSaveCancelled();
    }

    checkCancelled();
    await LabFileArchive.keep(original, root: root);
    checkCancelled();
    await LabFileArchive.keep(repaired, root: root);
    checkCancelled();

    final now = DateTime.now().toUtc().toIso8601String();
    final record = SavedLabCase.build(
      id: caseId?.trim().isNotEmpty == true
          ? caseId!.trim()
          : const Uuid().v4(),
      name: name,
      createdAt: createdAt?.trim().isNotEmpty == true ? createdAt! : now,
      updatedAt: now,
      lab: lab,
      original: original,
      repaired: repaired,
      verification: verification,
    );
    // Serialize the read/modify/write across workspaces sharing this store.
    final write = (_writes[memory] ?? Future<void>.value()).then((_) async {
      final prior = await load();
      final updated = [record, ...prior.where((row) => row.id != record.id)];
      checkCancelled();
      await memory.setPref(
        storeKey,
        jsonEncode([for (final row in updated) row.toJson()]),
      );
    });
    _writes[memory] = write.then<void>((_) {}, onError: (Object _) {});
    await write;
    return record;
  }

  /// Revalidate both hashes before handing the case back.
  ///
  /// A missing or changed archived copy is reported as missing while the
  /// stored case details remain available for the UI to show.
  Future<LabCaseRestore> restore(SavedLabCase record) async {
    final problems = <LabCaseSide, String>{};
    final loaded = <LabCaseSide, LabFileInspection>{};
    for (final side in LabCaseSide.values) {
      final revision = side == LabCaseSide.original
          ? record.original
          : record.repaired;
      final label = side == LabCaseSide.original ? 'original' : 'repaired';
      try {
        final archived = await LabFileArchive.find(revision.hash, root: root);
        if (archived == null) {
          problems[side] =
              'The archived $label copy is missing. Select the $label revision '
              'again.';
          continue;
        }
        final inspection = await LabSubmissionService.inspectFile(
          path: archived.path,
          name: revision.name,
          project: record.labId,
        );
        if (inspection.hash != revision.hash) {
          problems[side] =
              'The archived $label copy changed. Select the matching '
              '$label revision again.';
          continue;
        }
        loaded[side] = inspection;
      } on LabSubmitError catch (error) {
        problems[side] =
            'The archived $label copy could not be read: ${error.message}';
      } on Object {
        problems[side] =
            'The archived $label copy could not be read. Select it again.';
      }
    }
    return LabCaseRestore(
      record: record,
      original: loaded[LabCaseSide.original],
      repaired: loaded[LabCaseSide.repaired],
      missing: [
        for (final side in LabCaseSide.values)
          if (!loaded.containsKey(side)) side,
      ],
      notes: [for (final side in LabCaseSide.values) ?problems[side]],
    );
  }

  /// Reattach a revision the user picked again.
  ///
  /// Identity is the hash, never the file name: a different file that happens
  /// to share the saved name is refused.
  Future<LabFileInspection> locate({
    required SavedLabCase record,
    required LabCaseSide side,
    required String path,
    String name = '',
  }) async {
    final revision = side == LabCaseSide.original
        ? record.original
        : record.repaired;
    final label = side == LabCaseSide.original ? 'original' : 'repaired';
    final inspection = await LabSubmissionService.inspectFile(
      path: path,
      name: name.trim().isEmpty ? revision.name : name,
      project: record.labId,
    );
    if (inspection.hash != revision.hash) {
      throw LabSubmitError(
        '`${inspection.name}` is not the $label revision saved with this '
        'case. The case expects SHA-256 ${revision.shortHash}; this file is '
        '${inspection.hash.substring(0, 12)}. Files with the same name can '
        'have different contents. Select the matching copy.',
      );
    }
    await LabFileArchive.keep(inspection, root: root, replaceCorrupt: true);
    return inspection;
  }
}

String savedConfigLabel(String value, {bool arabic = false}) => switch (value) {
  'passed' => arabic ? 'محقق' : 'Passed',
  'failed' => arabic ? 'غير محقق' : 'Failed',
  _ => arabic ? 'لم يُفحص' : 'Not checked',
};

String liveLabel(String value, {bool arabic = false}) => switch (value) {
  'evidenceProvided' =>
    arabic
        ? 'دليل قدّمه المستخدم · بانتظار Packet Tracer'
        : 'User-provided evidence · waiting for Packet Tracer',
  'passed' => arabic ? 'محقق' : 'Passed',
  'failed' => arabic ? 'غير محقق' : 'Failed',
  _ => arabic ? 'معلّق' : 'Pending',
};

String _status(String value, {required bool arabic}) => switch (value) {
  'passed' => arabic ? 'محقق' : 'Passed',
  'failed' => arabic ? 'غير محقق' : 'Missed',
  _ => arabic ? 'لم يُفحص' : 'Not checked',
};

String _known(String value, Set<String> allowed, String fallback) =>
    allowed.contains(value) ? value : fallback;
