import 'dart:convert';
import 'package:crypto/crypto.dart';

import '../memory_service.dart';
import 'lab_attempt_store.dart';
import 'lab_grading.dart';
import 'spaced_review.dart';

/// Learner-only review entry, with no rubric, title, submitted evidence or answer.
class PinnedCriterion {
  const PinnedCriterion(this.id, this.number, this.kind, this.due, this.step);
  final String id;
  final int number;
  final LabRequirementType kind;
  final DateTime due;
  final int step;

  String feedback(bool arabic) {
    final (en, ar) = switch (kind) {
      LabRequirementType.vlanDefined || LabRequirementType.accessVlan => (
        'Recheck VLAN membership on the relevant device and interface.',
        'راجع عضوية الشبكة الافتراضية على الجهاز والمنفذ المعنيّين.',
      ),
      LabRequirementType.trunkCarries => (
        'Recheck both ends of the trunk and which VLANs are carried.',
        'راجع طرفَي الوصلة الجذعية والشبكات الافتراضية التي تمر عبرها.',
      ),
      LabRequirementType.ospfAllInArea ||
      LabRequirementType.ospfProcesses ||
      LabRequirementType.ospfNetworkArea => (
        'Compare the OSPF configuration on both ends and check the intended area.',
        'قارن إعدادات OSPF عند الطرفين وراجع المنطقة المطلوبة.',
      ),
      LabRequirementType.transitAddressed ||
      LabRequirementType.lanAddressed ||
      LabRequirementType.interfaceAddress => (
        'Check the intended interface, address, prefix and neighboring subnet.',
        'راجع المنفذ المقصود والعنوان والبادئة والشبكة المجاورة.',
      ),
      LabRequirementType.dhcpPool ||
      LabRequirementType.dhcpRelay ||
      LabRequirementType.hostsDhcp => (
        'Trace the client request and recheck DHCP settings on the relevant devices.',
        'تتبّع طلب العميل وراجع إعدادات DHCP على الأجهزة المعنيّة.',
      ),
      LabRequirementType.hostPathToRouter => (
        'Walk the saved path from the host to its gateway. Check each link in order.',
        'تتبّع المسار المحفوظ من المضيف إلى البوابة وافحص الروابط بالترتيب.',
      ),
      LabRequirementType.sshConfigured || LabRequirementType.portSecurity => (
        'Review which saved interface or device settings control access in this exercise.',
        'راجع إعدادات الجهاز أو المنفذ المحفوظة التي تتحكّم في الوصول في هذا التمرين.',
      ),
      LabRequirementType.devicesOfType => (
        'Check that the saved file includes the intended device types.',
        'تأكّد من وجود أنواع الأجهزة المطلوبة في الملف المحفوظ.',
      ),
      LabRequirementType.savedCommands => (
        'Revisit the specific skill and try the relevant check in an ungraded practice copy.',
        'راجع المهارة ذات الصلة وجرّب الفحص المناسب في نسخة تدريبية بلا تقييم.',
      ),
    };
    return arabic ? ar : en;
  }
}

class PinnedCriterionStore {
  const PinnedCriterionStore(this.memory);
  final MemoryService memory;
  static const key = 'labs:spaced-review:pinned-criterion:v1';
  static const maxCards = 80;

  static String _id(LabAttempt attempt, int index) {
    final row = attempt.grade.results[index];
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              attempt.labId,
              attempt.grade.rubricVersion,
              row.objective.id,
              row.objective.type.name,
              if (row.objective.id.isEmpty) index,
            ]),
          ),
        )
        .toString();
  }

  Future<List<PinnedCriterion>> load() async {
    final raw = await memory.readPref(key);
    if (raw == null || raw.length > 100000) return [];
    final cards = <PinnedCriterion>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final hex = RegExp(r'^[0-9a-f]{64}$');
      for (final row in decoded.take(maxCards)) {
        if (row is! List ||
            row.length != 5 ||
            row[0] is! String ||
            !hex.hasMatch(row[0]) ||
            row[1] is! int ||
            row[1] < 1 ||
            row[1] > 1000 ||
            row[4] is! int ||
            row[4] < 0 ||
            row[4] > SpacedReviewStore.intervals.length) {
          continue;
        }
        final kind = LabRequirementType.values
            .where((item) => item.name == row[2])
            .firstOrNull;
        final due = DateTime.tryParse(row[3]?.toString() ?? '');
        if (kind != null && due != null) {
          cards.add(PinnedCriterion(row[0], row[1], kind, due.toUtc(), row[4]));
        }
      }
    } on FormatException {
      return [];
    }
    return cards..sort((a, b) => a.due.compareTo(b.due));
  }

  Future<void> _save(List<PinnedCriterion> rows) => memory.setPref(
    key,
    jsonEncode([
      for (final c in rows)
        [c.id, c.number, c.kind.name, c.due.toIso8601String(), c.step],
    ]),
  );

  Future<bool> pin(LabAttempt attempt, int index, {DateTime? at}) async {
    if (!memory.ready ||
        attempt.isExam ||
        index < 0 ||
        index >= attempt.grade.results.length ||
        attempt.grade.results[index].status != LabObjectiveStatus.failed) {
      return false;
    }
    final rows = await load();
    final id = _id(attempt, index);
    if (rows.any((c) => c.id == id)) return true;
    if (rows.length >= maxCards) return false;
    rows.add(
      PinnedCriterion(
        id,
        index + 1,
        attempt.grade.results[index].objective.type,
        (at ?? DateTime.now()).toUtc(),
        0,
      ),
    );
    await _save(rows);
    return true;
  }

  Future<void> answer(
    PinnedCriterion card, {
    required bool remembered,
    DateTime? at,
  }) async {
    final now = (at ?? DateTime.now()).toUtc();
    final rows = await load();
    final i = rows.indexWhere((c) => c.id == card.id);
    if (i < 0 || rows[i].due.isAfter(now)) return;
    final step = remembered
        ? (rows[i].step + 1)
              .clamp(1, SpacedReviewStore.intervals.length)
              .toInt()
        : 0;
    final wait = remembered
        ? Duration(days: SpacedReviewStore.intervals[step - 1])
        : const Duration(minutes: 10);
    rows[i] = PinnedCriterion(
      card.id,
      card.number,
      card.kind,
      now.add(wait),
      step,
    );
    await _save(rows);
  }

  Future<void> remove(PinnedCriterion card) async {
    final rows = await load();
    rows.removeWhere((c) => c.id == card.id);
    await _save(rows);
  }
}
