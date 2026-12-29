import 'dart:convert';

import '../../models/chat_message.dart';
import '../memory_service.dart';
import 'graded_lab_catalog.dart';
import 'lab_compatibility.dart';
import 'lab_grading.dart';
import 'operations_assessment_bank.dart';
import 'retake_assessment_bank.dart';
import 'routing_assessment_bank.dart';
import 'study_pack.dart';

/// The first original, focused CCNA practice exam.
class PracticeExam {
  static const version = 'ccna-network-foundations-1';
  static const duration = Duration(minutes: 45);
  static const fieldId = 'netbuilder-field-assessment-1';
  static const fieldRetakeId = 'netbuilder-field-assessment-3';
  static const fieldLegacyRetakeId = 'netbuilder-field-assessment-2';
  static const fieldLabId = 'labs-netbuilder-field-recovery';
  static const _questionIds = [
    'subnet-hosts-27',
    'subnet-50-hosts',
    'subnet-130-25',
    'switch-access-vlan',
    'switch-trunk-allow',
    'switch-untagged',
    'ipv4-off-subnet-arp',
    'ipv4-longest-match',
    'ospf-network-statement',
    'ospf-wrong-area',
    'ospf-ad',
    'dhcp-relay-boundary',
  ];

  static const _fieldTopics = <String, String>{
    'addressing': 'Subnetting',
    'switching': 'Switching',
    'routing': 'Routing',
    'services': 'IP Services',
    'operations': 'Operations',
  };

  static StudyQuestion _fieldQuestion(Map<String, Object> row) => StudyQuestion(
    id: row['id']! as String,
    topic: _fieldTopics[row['domain']]!,
    level: StudyPack.ccna,
    objective: 'NetBuilder Field Assessment · Independent practice',
    prompt: row['stemEn']! as String,
    promptAr: row['stemAr']! as String,
    evidence: row['contextEn']! as String,
    evidenceAr: row['contextAr']! as String,
    choices: List.unmodifiable(row['optionsEn']! as List<String>),
    choicesAr: List.unmodifiable(row['optionsAr']! as List<String>),
    answer: row['correct']! as int,
    explanation: row['explanationEn']! as String,
    explanationAr: row['explanationAr']! as String,
    referenceUrl: row['sourceUrl']! as String,
  );

  static Iterable<StudyQuestion> _fieldCases() sync* {
    for (
      var n = 0;
      n < routingAssessmentBank.length || n < operationsAssessmentBank.length;
      n++
    ) {
      if (n < routingAssessmentBank.length) {
        yield _fieldQuestion(routingAssessmentBank[n]);
      }
      if (n < operationsAssessmentBank.length) {
        yield _fieldQuestion(operationsAssessmentBank[n]);
      }
    }
  }

  static List<StudyQuestion> get questions => forms.first.questions;
  static List<GradedLab> get labs => forms.first.labs;

  static final forms = List<PracticeExamForm>.unmodifiable([
    PracticeExamForm(
      version,
      'Network foundations',
      'أساسيات الشبكات',
      'CCNA 200-301 v1.1',
      duration,
      _questionIds,
      ['labs-campus-vlan-build', 'labs-trunk-repair'],
    ),
    PracticeExamForm(
      'ccna-v2-switching-routing-1',
      'Switching and routing',
      'التبديل والتوجيه',
      'CCNA 200-301 v2.0',
      duration,
      [
        'subnet-29-capture',
        'trunk-output-allowed',
        'relay-path',
        'ospf-hello-mismatch',
        'ipv6-split-60',
        'portfast-edge',
        'lacp-passive-pair',
        'pat-translation',
        'ipv6-default-route',
        'dns-aaaa',
        'syslog-state',
        'audit-ai-evidence',
      ],
      ['labs-branch-dhcp', 'labs-ospf-repair'],
    ),
    PracticeExamForm(
      'ccna-v2-operations-1',
      'Operations and troubleshooting',
      'التشغيل واستكشاف الأعطال',
      'CCNA 200-301 v2.0',
      duration,
      [
        'subnet-broadcast-28',
        'native-mismatch-output',
        'duplicate-ip-case',
        'ospf-priority-zero',
        'specific-host-route',
        'dai-binding',
        'lldp-vendor',
        'dhcp-giaddr',
        'acl-first-match',
        'dns-alias-case',
        'snmp-counters',
        'read-only-automation',
      ],
      ['labs-dhcp-relay-build', 'labs-trunk-repair'],
    ),
    PracticeExamForm(
      'encor-infrastructure-pilot-1',
      'Infrastructure pilot',
      'تجربة البنية التحتية',
      'CCNP ENCOR 350-401 v1.2',
      const Duration(minutes: 35),
      [
        'ospf-cost-100m',
        'stp-root-ports',
        'trunk-native-vlan',
        'encor-ospf-abr',
        'encor-ospf-summ',
        'encor-rstp-path',
      ],
      ['labs-ospf-multi-area'],
    ),
    PracticeExamForm(
      'encor-troubleshooting-pilot-1',
      'Infrastructure troubleshooting',
      'Infrastructure troubleshooting',
      'CCNP ENCOR 350-401 v1.2',
      const Duration(minutes: 35),
      [
        'encor-lacp-vlan-mismatch',
        'encor-bpduguard-edge',
        'encor-hsrp-track',
        'encor-ospfv3-link-local',
        'encor-netconf-candidate-review',
        'encor-pat-evidence',
      ],
      ['labs-lacp-repair'],
    ),
    PracticeExamForm.field(
      id: fieldId,
      title: 'NetBuilder Field Assessment',
      titleAr: 'تقييم NetBuilder العملي للشبكات',
      duration: const Duration(minutes: 65),
      questions: _fieldCases(),
      labs: [
        GradedLabCatalog.byId(fieldLabId)!,
        GradedLabCatalog.byId('labs-ospf-repair')!,
      ],
    ),
    _retakeForm(fieldRetakeId, [
      'labs-blind-booth-riverside',
      'labs-lacp-repair',
    ]),
  ]);

  // Keep opening historical saved results with their exact original rubrics.
  static final _legacyRetake = _retakeForm(fieldLegacyRetakeId, [
    fieldLabId,
    'labs-ospf-repair',
  ]);

  static PracticeExamForm _retakeForm(String id, List<String> labIds) =>
      PracticeExamForm.field(
        id: id,
        title: 'NetBuilder Field Assessment: Form B',
        titleAr: 'تقييم NetBuilder الميداني: النموذج ب',
        duration: const Duration(minutes: 65),
        questions: _fieldCases().map((question) {
          final replacement = retakeAssessmentBank[question.id];
          return replacement == null ? question : _fieldQuestion(replacement);
        }),
        labs: [for (final labId in labIds) GradedLabCatalog.byId(labId)!],
      );

  static PracticeExamForm? alternateFieldForm(String id) => switch (id) {
    fieldId => byId(fieldRetakeId),
    fieldRetakeId || fieldLegacyRetakeId => byId(fieldId),
    _ => null,
  };

  static PracticeExamForm? byId(String id) => id == fieldLegacyRetakeId
      ? _legacyRetake
      : forms.where((form) => form.id == id).firstOrNull;
  static const ccnaV2Starts = 'February 3, 2027';

  /// Review an observed wrong decision before an unanswered one. Only finished
  /// field assessments may surface their question explanations here.
  static StudyQuestion? fieldPracticeDecision(PracticeExamAttempt attempt) {
    if (!attempt.finished || !attempt.form.isField) return null;
    final missed = attempt.skillResults.expand((score) => score.missed);
    return missed.where((q) => attempt.answers.containsKey(q.id)).firstOrNull ??
        missed.firstOrNull;
  }

  static String studySkill(StudyQuestion question) {
    final id = question.id;
    if (id.contains('ospf')) return 'ospf';
    if (id.contains('dhcp') || id.contains('relay')) return 'dhcp';
    if (id.contains('trunk') || id.contains('native-mismatch')) return 'trunk';
    return question.topic;
  }

  static List<StudyQuestion> freshPractice(PracticeExamAttempt attempt) {
    if (!attempt.finished || attempt.retryQuestions.isEmpty) return const [];
    final seen = attempt.form.questions.map((q) => q.id).toSet();
    final missed = attempt.retryQuestions;
    final skills = missed.map(studySkill).toSet();
    final topics = missed.map((q) => q.topic).toSet();
    final sameLevel = StudyPack.all.where(
      (q) =>
          !seen.contains(q.id) &&
          q.objective.startsWith(attempt.form.referenceBlueprint),
    );
    return [
      ...sameLevel.where((q) => skills.contains(studySkill(q))),
      ...sameLevel.where(
        (q) => topics.contains(q.topic) && !skills.contains(studySkill(q)),
      ),
    ].take(8).toList();
  }

  static List<GradedLab> recommendedLabs(PracticeExamAttempt attempt) {
    if (!attempt.finished) return const [];
    final ids = <String>{
      for (final lab in attempt.form.labs)
        if (attempt.grades[lab.id]?.allPassed != true) lab.id,
      for (final q in attempt.retryQuestions)
        switch (studySkill(q)) {
          'trunk' => 'labs-trunk-repair',
          'dhcp' => 'labs-dhcp-relay-build',
          'ospf' =>
            attempt.form.blueprint.startsWith('CCNP')
                ? 'labs-ospf-multi-area'
                : 'labs-ospf-repair',
          _ => '',
        },
    };
    return [for (final id in ids) ?GradedLabCatalog.byId(id)];
  }

  /// Human-readable name for a [studySkill] value (or a question topic
  /// used as the skill key), in English or Arabic.
  static String skillLabel(String skill, {bool arabic = false}) =>
      switch (skill) {
        'ospf' => 'OSPF',
        'dhcp' => arabic ? 'DHCP والمرحّلات' : 'DHCP and relays',
        'trunk' =>
          arabic ? 'روابط Trunk وVLAN الأصلية' : 'Trunks and native VLANs',
        'Subnetting' => arabic ? 'تقسيم الشبكات' : 'Subnetting',
        'Switching' => arabic ? 'التبديل' : 'Switching',
        'Routing' => arabic ? 'التوجيه' : 'Routing',
        'IP Services' => arabic ? 'خدمات IP' : 'IP services',
        'Operations' => arabic ? 'التشغيل' : 'Operations',
        _ => skill,
      };

  /// Fresh questions for drilling one [skill]. Questions this attempt
  /// already asked are skipped when other questions for the skill exist, so
  /// a drill teaches a new angle instead of only repeating a missed item;
  /// when the pool is exhausted the asked questions are reused.
  static List<StudyQuestion> drillSkill(
    PracticeExamAttempt attempt,
    String skill, {
    int limit = 6,
  }) {
    if (attempt.form.isField) {
      if (!attempt.finished) return const [];
      final topic = fieldPracticeDecision(attempt)?.topic;
      final examIds = forms
          .where((form) => form.isField)
          .expand((form) => form.questions.map((q) => q.id))
          .toSet();
      final practiceOnly = StudyPack.all.where(
        (q) => q.level == StudyPack.ccna && !examIds.contains(q.id),
      );
      final exact = practiceOnly.where((q) => studySkill(q) == skill);
      final related = practiceOnly.where(
        (q) => q.topic == topic && studySkill(q) != skill,
      );
      return [...exact, ...related].take(limit).toList();
    }
    final pool = StudyPack.all.where((q) => studySkill(q) == skill).toList();
    final seen = attempt.form.questions.map((q) => q.id).toSet();
    final unseen = pool.where((q) => !seen.contains(q.id)).toList();
    final picked = unseen.isNotEmpty ? unseen : pool;
    return picked.take(limit).toList();
  }
}

/// One skill's score across the questions of an attempt.
class SkillResult {
  final String skill;
  final int correct;
  final int total;
  final List<StudyQuestion> missed;

  const SkillResult({
    required this.skill,
    required this.correct,
    required this.total,
    required this.missed,
  });

  double get accuracy => total == 0 ? 0 : correct / total;

  bool get mastered => correct == total;
}

class PracticeExamForm {
  final String id;
  final String title;
  final String titleAr;
  final String blueprint;
  final Duration duration;
  final List<StudyQuestion> questions;
  final List<GradedLab> labs;
  final int? practicePassPercent;

  bool get isField => practicePassPercent != null;
  String get referenceBlueprint => isField ? 'CCNA 200-301 v2.0' : blueprint;
  int? get minimumCorrect => practicePassPercent == null
      ? null
      : (questions.length * practicePassPercent! + 99) ~/ 100;

  PracticeExamForm.field({
    required this.id,
    required this.title,
    required this.titleAr,
    required this.duration,
    required Iterable<StudyQuestion> questions,
    required Iterable<GradedLab> labs,
  }) : blueprint = 'Independent NetBuilder practice',
       practicePassPercent = 80,
       questions = List.unmodifiable(questions),
       labs = List.unmodifiable(labs);

  PracticeExamForm(
    this.id,
    this.title,
    this.titleAr,
    this.blueprint,
    this.duration,
    List<String> questionIds,
    List<String> labIds,
  ) : practicePassPercent = null,
      questions = List.unmodifiable(
        questionIds.map((id) => StudyPack.all.singleWhere((q) => q.id == id)),
      ),
      labs = List.unmodifiable(labIds.map((id) => GradedLabCatalog.byId(id)!));
}

class ExamReviewRequest {
  final String target;
  final bool arabic;
  final List<String>? reviewedHashes;

  const ExamReviewRequest(this.target, this.arabic, {this.reviewedHashes});

  static final _explicit = RegExp(
    r'^(?:/review\s+exam|راجع\s+الاختبار)(?:\s+(.+))?$',
    caseSensitive: false,
  );
  static final _lostPoints = RegExp(
    r'^why did i lose (?:the )?(.+) points\??$',
    caseSensitive: false,
  );
  static final _repair = RegExp(
    r'^(?:(?:(?:what (?:do|should) i do to|how (?:do|can|should) i) )?'
    r'(?:fix|repair) (?:it|this|that|the issue)|'
    r'(?:show me )?(?:the )?(?:fix|repair)(?: steps)?|'
    r'كيف (?:أصلح|اصلح)(?: (?:هذا|ذلك|المشكلة|العطل))?|ما (?:الحل|الإصلاح))\s*[?؟.!]*$',
    caseSensitive: false,
  );
  static final _savedHash = RegExp(
    r'^(?:Saved file SHA-256|بصمة SHA-256 للملف) · `([a-fA-F0-9]{12})`$',
    multiLine: true,
  );
  static final _why = RegExp(
    r'^(?:why|why did that happen|لماذا|ليش)\s*[?؟.!]*$',
    caseSensitive: false,
  );
  static final _comparison = RegExp(
    r'^(?:did (?:it|that|the fix) work|is (?:it|that) fixed|compare the files|هل نجح الإصلاح|هل انحلّت المشكلة)\s*[?؟.!]*$',
    caseSensitive: false,
  );

  static ExamReviewRequest? read(String text, List<ChatMessage> history) {
    final query = text.trim();
    final arabic = RegExp(r'[\u0600-\u06ff]').hasMatch(query);
    final direct = _explicit.firstMatch(query) ?? _lostPoints.firstMatch(query);
    if (direct != null) return ExamReviewRequest(direct.group(1) ?? '', arabic);
    if (!_repair.hasMatch(query) && !_why.hasMatch(query)) return null;

    for (var i = history.length - 1; i >= 0; i--) {
      final message = history[i];
      if (!message.isUser) continue;
      final prior = message.text.trim();
      if (_repair.hasMatch(prior) ||
          _why.hasMatch(prior) ||
          isComparison(prior)) {
        continue;
      }
      final review =
          _explicit.firstMatch(prior) ?? _lostPoints.firstMatch(prior);
      if (review == null || i + 1 >= history.length || history[i + 1].isUser) {
        return null;
      }
      final hashes = _savedHash
          .allMatches(history[i + 1].text)
          .map((match) => match.group(1)!.toLowerCase())
          .toList();
      if (hashes.isEmpty) return null;
      return ExamReviewRequest(
        review.group(1) ?? '',
        arabic,
        reviewedHashes: hashes,
      );
    }
    return null;
  }

  static bool isExplicit(String text) => _explicit.hasMatch(text.trim());
  static bool isComparison(String text) => _comparison.hasMatch(text.trim());
}

class PracticeExamAttempt {
  final PracticeExamForm form;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final Map<String, int> answers;
  final Map<String, LabGrade> grades;

  /// Exam-safe compatibility facts per lab, bound to the grade's file hash.
  final Map<String, LabFileCompatibility> compatibility;

  PracticeExamAttempt._(
    this.form,
    this.startedAt,
    this.finishedAt,
    Map<String, int> answers,
    Map<String, LabGrade> grades, [
    Map<String, LabFileCompatibility> compatibility = const {},
  ]) : answers = Map.unmodifiable(answers),
       grades = Map.unmodifiable(grades),
       compatibility = Map.unmodifiable(compatibility);

  factory PracticeExamAttempt.start(DateTime now, {PracticeExamForm? form}) =>
      PracticeExamAttempt._(
        form ?? PracticeExam.forms.first,
        now.toUtc(),
        null,
        {},
        {},
        const {},
      );

  /// Compatibility for [labId], but only when it still describes the accepted
  /// file's hash. A replaced or tampered record is never shown.
  LabFileCompatibility? compatibilityFor(String labId) {
    final file = compatibility[labId];
    final grade = grades[labId];
    if (file == null || grade == null || file.hash != grade.fileHash) {
      return null;
    }
    return file;
  }

  String get id => startedAt.microsecondsSinceEpoch.toString();
  DateTime get deadline => startedAt.add(form.duration);
  bool get finished => finishedAt != null;
  bool get timedOut => finishedAt == deadline;
  int get correct =>
      form.questions.where((q) => answers[q.id] == q.answer).length;

  /// This is an app practice result, never a vendor certification result.
  int get fullyPassedLabs => form.labs.where((lab) {
    final grade = grades[lab.id];
    if (grade == null ||
        grade.rubricVersion != lab.rubricVersion ||
        !grade.allPassed ||
        grade.totalPoints != lab.points ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(grade.fileHash)) {
      return false;
    }
    return grade.results.length == lab.objectives.length &&
        grade.results
            .map((r) => jsonEncode(r.objective.toJson()))
            .toSet()
            .containsAll(
              lab.objectives.map((objective) => jsonEncode(objective.toJson())),
            );
  }).length;

  bool? get practicePass {
    final minimum = form.minimumCorrect;
    if (!finished || minimum == null) return null;
    return form.questions.isNotEmpty &&
        form.labs.isNotEmpty &&
        correct >= minimum &&
        fullyPassedLabs == form.labs.length;
  }

  /// Shuffle presentation without changing the answer keys in saved attempts.
  Iterable<int> displayedChoices(StudyQuestion question) sync* {
    if (!form.isField) {
      yield* question.displayedChoiceIndices;
      return;
    }
    final count = question.choices.length;
    if (count == 0) return;
    final idSeed = question.id.codeUnits.fold<int>(
      7,
      (sum, byte) => (sum * 31 + byte) & 0x7fffffff,
    );
    final rotate = (startedAt.microsecondsSinceEpoch + idSeed) % count;
    for (var i = 0; i < count; i++) {
      yield (rotate + i) % count;
    }
  }

  List<StudyQuestion> get retryQuestions => [
    for (final q in form.questions)
      if (answers[q.id] != q.answer) q,
  ];

  /// Per-skill scores for this attempt, weakest first: lowest accuracy,
  /// then most missed questions (more evidence), then skill name.
  List<SkillResult> get skillResults {
    final grouped = <String, List<StudyQuestion>>{};
    for (final q in form.questions) {
      (grouped[PracticeExam.studySkill(q)] ??= []).add(q);
    }
    final out = [
      for (final entry in grouped.entries)
        SkillResult(
          skill: entry.key,
          correct: entry.value.where((q) => answers[q.id] == q.answer).length,
          total: entry.value.length,
          missed: [
            for (final q in entry.value)
              if (answers[q.id] != q.answer) q,
          ],
        ),
    ];
    out.sort((a, b) {
      final byAccuracy = a.accuracy.compareTo(b.accuracy);
      if (byAccuracy != 0) return byAccuracy;
      final byMissed = b.missed.length.compareTo(a.missed.length);
      if (byMissed != 0) return byMissed;
      return a.skill.compareTo(b.skill);
    });
    return List<SkillResult>.unmodifiable(out);
  }

  /// The skill with the most room to improve, or null when every skill is
  /// fully correct.
  SkillResult? get weakestSkill {
    for (final result in skillResults) {
      if (!result.mastered) return result;
    }
    return null;
  }

  bool accepts(DateTime now) => !finished && now.isBefore(deadline);

  Duration remaining(DateTime now) {
    final left = deadline.difference(now);
    return finished || left.isNegative ? Duration.zero : left;
  }

  PracticeExamAttempt answer(StudyQuestion question, int choice, DateTime now) {
    if (!accepts(now) ||
        !form.questions.contains(question) ||
        choice < 0 ||
        choice >= question.choices.length) {
      return this;
    }
    return PracticeExamAttempt._(
      form,
      startedAt,
      null,
      {...answers, question.id: choice},
      grades,
      compatibility,
    );
  }

  PracticeExamAttempt clearAnswer(StudyQuestion question, DateTime now) {
    if (!accepts(now) ||
        !form.questions.contains(question) ||
        !answers.containsKey(question.id)) {
      return this;
    }
    return PracticeExamAttempt._(
      form,
      startedAt,
      null,
      {...answers}..remove(question.id),
      grades,
      compatibility,
    );
  }

  /// Use the time at which the learner picked the file. Decoding an accepted
  /// file can finish after the deadline without changing its submission time.
  ///
  /// [compatibility] is accepted only when it carries the same SHA-256 as
  /// [grade]. A rejected replacement returns this attempt unchanged, so the
  /// previous accepted submission and its facts stay intact.
  PracticeExamAttempt submit(
    LabGrade grade,
    DateTime selectedAt, {
    LabFileCompatibility? compatibility,
  }) {
    if (!accepts(selectedAt) ||
        !form.labs.any(
          (lab) =>
              lab.id == grade.labId && lab.rubricVersion == grade.rubricVersion,
        )) {
      return this;
    }
    if (compatibility != null && compatibility.hash != grade.fileHash) {
      return this;
    }
    final previous = this.compatibility[grade.labId];
    final accepted =
        compatibility ??
        (previous != null && previous.hash == grade.fileHash ? previous : null);
    final next = {...this.compatibility}..remove(grade.labId);
    if (accepted != null) next[grade.labId] = accepted;
    return PracticeExamAttempt._(form, startedAt, null, answers, {
      ...grades,
      grade.labId: grade,
    }, next);
  }

  PracticeExamAttempt finish(DateTime now) {
    if (finished) return this;
    return PracticeExamAttempt._(
      form,
      startedAt,
      now.isBefore(deadline) ? now.toUtc() : deadline,
      answers,
      grades,
      compatibility,
    );
  }

  Map<String, dynamic> toJson() => {
    'version': form.id,
    'startedAt': startedAt.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
    'answers': answers,
    'grades': {
      for (final entry in grades.entries) entry.key: entry.value.toJson(),
    },
    'compatibility': {
      for (final entry in compatibility.entries)
        entry.key: entry.value.toJson(),
    },
  };

  factory PracticeExamAttempt.fromJson(Map<String, dynamic> json) {
    final form = PracticeExam.byId('${json['version']}');
    if (form == null) {
      throw const FormatException('Unknown practice exam version');
    }
    final answers = Map<String, dynamic>.from(json['answers'] as Map);
    final rawGrades = Map<String, dynamic>.from(json['grades'] as Map);
    final grades = <String, LabGrade>{
      for (final lab in form.labs)
        if (rawGrades[lab.id] case final Map grade)
          lab.id: LabGrade.fromJson(Map<String, dynamic>.from(grade)),
    };
    final rawCompatibility = json['compatibility'] is Map
        ? Map<String, dynamic>.from(json['compatibility'] as Map)
        : const <String, dynamic>{};
    final compatibility = <String, LabFileCompatibility>{};
    for (final entry in rawCompatibility.entries) {
      final grade = grades[entry.key];
      if (grade == null || entry.value is! Map) continue;
      final file = LabFileCompatibility.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
      // Never reattach facts to a different revision on reload.
      if (file.hash != grade.fileHash) continue;
      compatibility[entry.key] = file;
    }
    return PracticeExamAttempt._(
      form,
      DateTime.parse(json['startedAt'] as String).toUtc(),
      json['finishedAt'] == null
          ? null
          : DateTime.parse(json['finishedAt'] as String).toUtc(),
      {
        for (final q in form.questions)
          if (answers[q.id] case final int choice)
            if (choice >= 0 && choice < q.choices.length) q.id: choice,
      },
      grades,
      compatibility,
    );
  }

  /// A local chat response grounded in the stored grade from this submission.
  String review(
    String target, {
    bool arabic = false,
    List<String>? reviewedHashes,
  }) {
    String t(String en, String ar) => arabic ? ar : en;
    if (reviewedHashes != null &&
        (!finished ||
            reviewedHashes.any(
              (hash) => !grades.values.any(
                (grade) => grade.fileHash.toLowerCase().startsWith(hash),
              ),
            ))) {
      return t(
        'The submission reviewed in this chat is no longer in the saved exam report.',
        'لم يعد الملف الذي تمت مراجعته في هذه المحادثة موجوداً في تقرير الاختبار المحفوظ.',
      );
    }
    if (!finished) {
      return t(
        'Finish the practice exam to review scored objectives.',
        'أنه الاختبار التدريبي لمراجعة الأهداف المُقيّمة.',
      );
    }
    if (grades.isEmpty) {
      return t(
        'This exam had no submitted Packet Tracer files.',
        'لم تُسلَّم ملفات Packet Tracer في هذا الاختبار.',
      );
    }
    final q = target.trim().toLowerCase();
    final selected = grades[q];
    final matches = selected == null && q.isNotEmpty
        ? grades.values
              .where(
                (grade) => grade.results.any(
                  (row) =>
                      row.status != LabObjectiveStatus.passed &&
                      (row.objective.id == q ||
                          row.objective.title.toLowerCase().contains(q)),
                ),
              )
              .toList()
        : <LabGrade>[];
    if (selected == null && q.isNotEmpty && matches.isEmpty) {
      return t(
        'I couldn’t find a missed objective matching “$target”. '
            'Choose a lab from your exam report.',
        'لم أعثر على هدف فائت يطابق «$target». اختر مختبراً من تقرير الاختبار.',
      );
    }
    final reviews = selected != null
        ? [selected]
        : matches.isNotEmpty
        ? matches
        : grades.values;
    if (reviewedHashes != null && reviews.length > 1) {
      return t(
        'Several files match this review. Open one lab from the exam report so the advice uses a single file.',
        'تطابق أكثر من ملف هذه المراجعة. افتح مختبراً واحداً من تقرير الاختبار لتستند النصيحة إلى ملف محدد.',
      );
    }
    return reviews
        .map((grade) {
          final rows = grade.results.where(
            (row) =>
                row.status != LabObjectiveStatus.passed &&
                (selected != null ||
                    q.isEmpty ||
                    row.objective.id == q ||
                    row.objective.title.toLowerCase().contains(q)),
          );
          final report = StringBuffer()
            ..writeln('**${arabic ? grade.labTitleAr : grade.labTitle}**')
            ..writeln('${grade.fileName} · ${grade.summary(arabic: arabic)}');
          if (rows.isEmpty) {
            report.writeln(
              '\n${t('Every assessed objective passed.', 'نجحت جميع الأهداف المُقيّمة.')}',
            );
          }
          for (final row in rows) {
            final label = row.status == LabObjectiveStatus.failed
                ? t('Missed', 'غير محقق')
                : t('Not checked', 'لم يُفحص');
            report
              ..writeln(
                '\n**$label · ${arabic ? row.objective.titleAr : row.objective.title}**',
              )
              ..writeln(
                '\n${t('Saved evidence', 'الدليل المحفوظ')} · ${arabic ? row.observedAr : row.observed}',
              )
              ..writeln(
                '\n${t('Where to look', 'أين تبحث')} · ${arabic ? row.objective.lookHereAr : row.objective.lookHere}',
              );
            if (reviewedHashes != null &&
                row.status == LabObjectiveStatus.failed) {
              final steps = _trunkRepair(row, arabic: arabic);
              if (steps.isNotEmpty) report.writeln('\n$steps');
            }
          }
          if (grade.fileHash.length >= 12) {
            report.writeln(
              '\n${t('Saved file SHA-256', 'بصمة SHA-256 للملف')} · `${grade.fileHash.substring(0, 12)}`',
            );
          }
          return report.toString().trimRight();
        })
        .join('\n\n');
  }

  static String _trunkRepair(LabObjectiveResult row, {required bool arabic}) {
    if (row.objective.type != LabRequirementType.trunkCarries) return '';
    final requiredVlans = row.objective.params['vlans'];
    if (requiredVlans is! List) return '';
    final ports = RegExp(
      r'\b([\w.-]+) ((?:FastEthernet|GigabitEthernet|Ethernet|Fa|Gi)\d+(?:/\d+)+): trunk, allowed (none|\d+(?:,\d+)*)(?=[;. ]|$)',
      caseSensitive: false,
    );
    final changes = <String>{};
    for (final port in ports.allMatches(row.observed)) {
      final (device, iface) = (port.group(1)!, port.group(2)!);
      final allowed = port.group(3)!.split(',').map(int.tryParse).toSet();
      final missing = requiredVlans.whereType<int>().where(
        (vlan) => vlan >= 1 && vlan <= 4094 && !allowed.contains(vlan),
      );
      if (missing.isEmpty) continue;
      changes.add(
        '${arabic ? 'على' : 'On'} **$device**:\n\n'
        '```text\nenable\nconfigure terminal\ninterface $iface\n'
        'switchport trunk allowed vlan add ${missing.join(',')}\nend\n'
        'show interfaces trunk\n```',
      );
    }
    if (changes.isEmpty) return '';
    return [
      arabic
          ? '**خطوات الإصلاح في Packet Tracer**'
          : '**Repair steps in Packet Tracer**',
      ...changes,
      arabic
          ? 'تأكد باستخدام `show interfaces trunk` من أن الشبكتين مسموحتان عند الطرفين. احفظ نسخة جديدة بامتداد `.pkt` لتقييمها.'
          : 'Run `show interfaces trunk` on both switches and confirm both required VLANs are allowed. Save the repaired `.pkt` under a new name to grade that copy.',
    ].join('\n\n');
  }
}

class PracticeExamStore {
  static const _legacyKey = 'practice-exam:ccna-network-foundations-1';
  static const _key = 'practice-exam:attempts-v2';
  final MemoryService memory;

  const PracticeExamStore(this.memory);

  Future<PracticeExamAttempt?> load() async => (await history()).firstOrNull;

  Future<List<PracticeExamAttempt>> history() async {
    if (!memory.ready) throw StateError('Local exam storage is unavailable');
    final raw = await memory.readPref(_key);
    if (raw != null) {
      return (jsonDecode(raw) as List)
          .cast<Map<String, dynamic>>()
          .map(PracticeExamAttempt.fromJson)
          .toList();
    }
    final old = await memory.readPref(_legacyKey);
    return old == null
        ? []
        : [
            PracticeExamAttempt.fromJson(
              jsonDecode(old) as Map<String, dynamic>,
            ),
          ];
  }

  Future<({PracticeExamAttempt? attempt, String target})> forReview(
    ExamReviewRequest request,
  ) async {
    final parts = request.target.split('@');
    final attempts = await history();
    if (parts.length == 2) {
      return (
        attempt: attempts
            .where((attempt) => attempt.id == parts.last)
            .firstOrNull,
        target: parts.first,
      );
    }
    final hashes = request.reviewedHashes;
    if (hashes != null) {
      final matches = attempts.where(
        (attempt) =>
            attempt.finished &&
            hashes.every(
              (hash) => attempt.grades.values.any(
                (grade) => grade.fileHash.startsWith(hash),
              ),
            ),
      );
      return (attempt: matches.firstOrNull, target: request.target);
    }
    return (attempt: attempts.firstOrNull, target: request.target);
  }

  Future<void> save(PracticeExamAttempt attempt) async {
    if (!memory.ready) throw StateError('Local exam storage is unavailable');
    final attempts = await history();
    final updated = [
      attempt,
      for (final previous in attempts)
        if (previous.id != attempt.id) previous,
    ].take(24);
    await memory.setPref(
      _key,
      jsonEncode(updated.map((run) => run.toJson()).toList()),
    );
  }
}
