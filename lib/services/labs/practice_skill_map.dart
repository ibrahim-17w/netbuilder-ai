import '../lab_progress_service.dart';
import '../memory_service.dart';
import 'break_fix_scenarios.dart';
import 'custom_assignment.dart';
import 'graded_lab_catalog.dart';
import 'lab_attempt_store.dart';
import 'lab_grading.dart';
import 'practice_exam.dart';
import 'study_pack.dart';
import 'study_outcome_store.dart';

enum PracticeSkill {
  addressing,
  switching,
  vlan,
  trunk,
  routing,
  ospf,
  dhcp,
  acl,
  nat,
  ipv6,
  dns,
  linkAggregation,
  portSecurity,
  ssh,
  bgp,
  ipServices,
  operations,
}

enum SkillSource { examAnswer, gradedFile, interactiveRepair, studyAnswer }

typedef SkillEvidence = ({
  PracticeSkill skill,
  SkillSource source,
  bool? passed,
  DateTime at,
});

class PracticeSkillScore {
  final PracticeSkill skill;
  final List<SkillEvidence> evidence;
  PracticeSkillScore(this.skill, Iterable<SkillEvidence> evidence)
    : evidence = List.unmodifiable(evidence);

  int get passed => evidence.where((e) => e.passed == true).length;
  int get assessed => evidence.where((e) => e.passed != null).length;
  int get notChecked => evidence.where((e) => e.passed == null).length;
  double? get accuracy => assessed == 0 ? null : passed / assessed;
  int from(SkillSource source) =>
      evidence.where((e) => e.source == source && e.passed != null).length;
}

class PracticeSkillReport {
  final List<PracticeSkillScore> scores;
  final Map<PracticeSkill, List<StudyQuestion>> missedQuestions;
  PracticeSkillReport(
    Iterable<PracticeSkillScore> scores, {
    Map<PracticeSkill, List<StudyQuestion>> missedQuestions = const {},
  }) : scores = List.unmodifiable(scores),
       missedQuestions = Map.unmodifiable({
         for (final item in missedQuestions.entries)
           item.key: List<StudyQuestion>.unmodifiable(item.value),
       });

  List<PracticeSkillScore> get missedConcepts =>
      [
        for (final score in scores)
          if (score.assessed > score.passed) score,
      ]..sort((a, b) {
        final misses = (b.assessed - b.passed).compareTo(a.assessed - a.passed);
        return misses == 0 ? a.skill.index.compareTo(b.skill.index) : misses;
      });

  PracticeSkillScore? get recommended {
    final choices = scores
        .where((e) => PracticeSkillMap.canPractise(e.skill))
        .toList();
    final measuredGaps = choices.where((e) => e.assessed > e.passed).toList()
      ..sort((a, b) {
        final ratio = (a.passed * b.assessed).compareTo(b.passed * a.assessed);
        return ratio != 0 ? ratio : a.skill.index.compareTo(b.skill.index);
      });
    return measuredGaps.firstOrNull ??
        choices.where((e) => e.assessed == 0).firstOrNull ??
        choices.firstOrNull;
  }
}

/// Local evidence only. Never reads chat transcripts, files or a simulator.
abstract final class PracticeSkillMap {
  static Future<PracticeSkillReport> load(MemoryService memory) async {
    if (!memory.ready) {
      throw StateError('Local learning history is unavailable.');
    }
    final exams = await PracticeExamStore(memory).history();
    final catalog = await CustomLabStore(memory).load();
    final ids = {
      for (final lab in [...GradedLabCatalog.all, ...catalog]) lab.id,
      for (final exam in exams) ...exam.grades.keys,
    };
    final store = LabAttemptStore(memory);
    final rows = await Future.wait(ids.map(store.load));
    final labAttempts = rows.expand((a) => a);
    final repairs = await Future.wait(
      _repairSkills.keys.map((id) async {
        final row = await LabProgressService(memory).load('breakfix:$id');
        return (id, row);
      }),
    );
    return aggregate(
      exams: exams,
      labs: labAttempts,
      study: await StudyOutcomeStore.load(),
      repairs: {for (final (id, row) in repairs) id: ?row},
    );
  }

  static PracticeSkillReport aggregate({
    Iterable<PracticeExamAttempt> exams = const [],
    Iterable<LabAttempt> labs = const [],
    Iterable<StudyOutcome> study = const [],
    Map<String, Map<String, dynamic>> repairs = const {},
  }) {
    final recorded = <String, SkillEvidence>{};
    void add(
      String key,
      PracticeSkill skill,
      SkillSource source,
      bool? passed,
      DateTime at,
    ) {
      final old = recorded[key];
      // Retain the most recent assessed result per distinct question or
      // lab objective. A newer unchecked result cannot erase measured work.
      if (old != null &&
          ((old.passed != null && passed == null) ||
              ((old.passed == null) == (passed == null) &&
                  !at.isAfter(old.at)))) {
        return;
      }
      recorded[key] = (skill: skill, source: source, passed: passed, at: at);
    }

    void addGrade(LabGrade grade, DateTime? fallback) {
      final at = DateTime.tryParse(grade.gradedAt) ?? fallback;
      if (at == null || grade.labId.trim().isEmpty) return;
      for (final row in grade.results) {
        final skill = forObjective(row.objective.type);
        if (skill == null ||
            row.objective.id.trim().isEmpty ||
            row.points <= 0) {
          continue;
        }
        add(
          'file:${grade.labId}:${row.objective.id}',
          skill,
          SkillSource.gradedFile,
          switch (row.status) {
            LabObjectiveStatus.passed => true,
            LabObjectiveStatus.failed => false,
            LabObjectiveStatus.notChecked => null,
          },
          at,
        );
      }
    }

    for (final exam in exams) {
      final finishedAt = exam.finishedAt;
      if (finishedAt == null) continue;
      for (final question in exam.form.questions) {
        final skill = forQuestion(question);
        if (skill == null) continue;
        final index = exam.answers[question.id];
        final valid =
            index != null && index >= 0 && index < question.choices.length;
        add(
          'question:${question.id}',
          skill,
          SkillSource.examAnswer,
          valid ? index == question.answer : null,
          finishedAt,
        );
      }
      for (final grade in exam.grades.values) {
        addGrade(grade, finishedAt);
      }
    }
    final questionsById = {
      for (final question in StudyPack.all) question.id: question,
    };
    for (final outcome in study) {
      final question = questionsById[outcome.questionId];
      final skill = question == null ? null : forQuestion(question);
      if (skill != null) {
        add(
          'question:${outcome.questionId}',
          skill,
          SkillSource.studyAnswer,
          outcome.passed,
          outcome.at,
        );
      }
    }
    for (final attempt in labs) {
      if (attempt.labId == attempt.grade.labId) {
        addGrade(attempt.grade, DateTime.tryParse(attempt.at));
      }
    }
    for (final entry in repairs.entries) {
      final skill = _repairSkills[entry.key];
      if (skill == null) continue;
      final attempts = entry.value['attempts'];
      if (attempts is! List) continue; // never invent older missing attempts
      for (final item in attempts) {
        if (item is! Map ||
            item['total'] != 1 ||
            (item['passed'] != 0 && item['passed'] != 1)) {
          continue;
        }
        final at = DateTime.tryParse(item['at']?.toString() ?? '');
        if (at != null) {
          add(
            'repair:${entry.key}',
            skill,
            SkillSource.interactiveRepair,
            item['passed'] == 1,
            at,
          );
        }
      }
    }
    final missed = <PracticeSkill, List<StudyQuestion>>{};
    for (final item in recorded.entries) {
      if (!item.key.startsWith('question:') || item.value.passed != false) {
        continue;
      }
      final question = questionsById[item.key.substring('question:'.length)];
      if (question != null) {
        missed.putIfAbsent(item.value.skill, () => []).add(question);
      }
    }
    return PracticeSkillReport([
      for (final skill in PracticeSkill.values)
        PracticeSkillScore(
          skill,
          recorded.values.where((e) => e.skill == skill),
        ),
    ], missedQuestions: missed);
  }

  static PracticeSkill? forQuestion(StudyQuestion question) {
    final id = question.id.toLowerCase();
    final specific = switch (id) {
      _ when id.contains('ospf') => PracticeSkill.ospf,
      _ when id.contains('dhcp') || id.contains('relay') => PracticeSkill.dhcp,
      _ when id.contains('trunk') || id.contains('native-mismatch') =>
        PracticeSkill.trunk,
      _ when id.contains('lacp') || id.contains('etherchannel') =>
        PracticeSkill.linkAggregation,
      _ when id.contains('ipv6') => PracticeSkill.ipv6,
      _ when id.contains('acl') => PracticeSkill.acl,
      _ when id.contains('nat-') || id.contains('pat-') => PracticeSkill.nat,
      _ when id.contains('dns') => PracticeSkill.dns,
      _ when id.contains('portsec') || id.contains('port-security') =>
        PracticeSkill.portSecurity,
      _ when id.contains('ssh') => PracticeSkill.ssh,
      _ when id.contains('bgp') => PracticeSkill.bgp,
      'switch-access-vlan' => PracticeSkill.vlan,
      _ => null,
    };
    return specific ??
        switch (question.topic) {
          'Subnetting' => PracticeSkill.addressing,
          'Switching' => PracticeSkill.switching,
          'Routing' => PracticeSkill.routing,
          'IP Services' => PracticeSkill.ipServices,
          'Operations' => PracticeSkill.operations,
          _ => null,
        };
  }

  static PracticeSkill? forObjective(LabRequirementType kind) => switch (kind) {
    LabRequirementType.vlanDefined ||
    LabRequirementType.accessVlan => PracticeSkill.vlan,
    LabRequirementType.trunkCarries => PracticeSkill.trunk,
    LabRequirementType.ospfAllInArea ||
    LabRequirementType.ospfProcesses ||
    LabRequirementType.ospfNetworkArea => PracticeSkill.ospf,
    LabRequirementType.transitAddressed ||
    LabRequirementType.lanAddressed ||
    LabRequirementType.interfaceAddress => PracticeSkill.addressing,
    LabRequirementType.dhcpPool ||
    LabRequirementType.dhcpRelay ||
    LabRequirementType.hostsDhcp => PracticeSkill.dhcp,
    LabRequirementType.hostPathToRouter => PracticeSkill.routing,
    LabRequirementType.sshConfigured => PracticeSkill.ssh,
    LabRequirementType.portSecurity => PracticeSkill.portSecurity,
    LabRequirementType.savedCommands ||
    LabRequirementType.devicesOfType => null,
  };

  static const _repairSkills = {
    'bf-dhcp-relay': PracticeSkill.dhcp,
    'bf-trunk-vlan': PracticeSkill.trunk,
    'bf-ospf-passive': PracticeSkill.ospf,
    'bf-acl-inverted': PracticeSkill.acl,
    'bf-nat-overload': PracticeSkill.nat,
    'bf-gateway-mask': PracticeSkill.addressing,
    'bf-bgp-active': PracticeSkill.bgp,
    'bf-lacp-mismatch': PracticeSkill.linkAggregation,
    'bf-portsec-errdisable': PracticeSkill.portSecurity,
    'bf-roas-dot1q': PracticeSkill.routing,
    'bf-ipv6-ra': PracticeSkill.ipv6,
    'bf-dns-split': PracticeSkill.dns,
  };

  static BreakFixScenario? repairFor(PracticeSkill skill) => BreakFixScenarios
      .all
      .where((e) => _repairSkills[e.id] == skill)
      .firstOrNull;

  static List<StudyQuestion> questionsFor(PracticeSkill skill) =>
      StudyPack.all.where((q) => forQuestion(q) == skill).take(6).toList();

  static GradedLab? challengeFor(PracticeSkill skill) => GradedLabCatalog.all
      .where((lab) => lab.objectives.any((o) => forObjective(o.type) == skill))
      .firstOrNull;

  static bool canPractise(PracticeSkill skill) =>
      repairFor(skill) != null ||
      questionsFor(skill).isNotEmpty ||
      challengeFor(skill) != null;

  static String label(PracticeSkill skill, bool ar) => switch (skill) {
    PracticeSkill.addressing =>
      ar ? 'عناوين IPv4 والأقنعة' : 'IPv4 addressing and masks',
    PracticeSkill.switching => ar ? 'أساسيات التحويل' : 'Switching basics',
    PracticeSkill.vlan =>
      ar ? 'شبكات VLAN ومنافذ الوصول' : 'VLANs and access ports',
    PracticeSkill.trunk => ar ? 'منافذ Trunk' : 'VLAN trunks',
    PracticeSkill.routing => ar ? 'أساسيات التوجيه' : 'Routing basics',
    PracticeSkill.ospf => 'OSPF',
    PracticeSkill.dhcp => ar ? 'DHCP وترحيل الطلبات' : 'DHCP and relays',
    PracticeSkill.acl => ar ? 'قوائم التحكم بالوصول' : 'Access lists',
    PracticeSkill.nat => 'NAT',
    PracticeSkill.ipv6 => 'IPv6',
    PracticeSkill.dns => 'DNS',
    PracticeSkill.linkAggregation => ar ? 'تجميع الوصلات' : 'Link aggregation',
    PracticeSkill.portSecurity => ar ? 'حماية المنافذ' : 'Port security',
    PracticeSkill.ssh => 'SSH',
    PracticeSkill.bgp => 'BGP',
    PracticeSkill.ipServices => ar ? 'خدمات IP الأخرى' : 'Other IP services',
    PracticeSkill.operations => ar ? 'التشغيل' : 'Operations',
  };
}
