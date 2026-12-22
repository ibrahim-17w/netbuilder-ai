import 'dart:convert';

import '../memory_service.dart';
import 'practice_skill_map.dart';
import 'study_pack.dart';

class ReviewCard {
  final PracticeSkill skill;
  final StudyQuestion question;
  final DateTime missedAt;
  final DateTime dueAt;
  final int interval;
  const ReviewCard(
    this.skill,
    this.question,
    this.missedAt,
    this.dueAt,
    this.interval,
  );
}

typedef _Schedule = ({int interval, DateTime reviewed, DateTime due});

/// Read-only projection of failed, assessed skills. Only scheduling metadata
/// is written, never answers, grading records, submitted files or transcripts.
class SpacedReviewStore {
  static const key = 'labs:spaced-review:v1';
  static const intervals = [1, 3, 7, 14, 30];
  final MemoryService memory;
  const SpacedReviewStore(this.memory);

  Future<bool> get enabled async =>
      await memory.readPref('$key:enabled') == 'yes';

  Future<void> setEnabled(bool value) =>
      memory.setPref('$key:enabled', value ? 'yes' : 'no');

  Future<Map<PracticeSkill, _Schedule>> _read() async {
    final raw = await memory.readPref(key);
    final records = <PracticeSkill, _Schedule>{};
    if (raw == null) return records;
    Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return records;
    }
    if (json is! Map) return records;
    for (final skill in PracticeSkill.values) {
      final entry = json[skill.name];
      if (entry is! Map) continue;
      final interval = entry['step'];
      final reviewed = DateTime.tryParse(entry['reviewed']?.toString() ?? '');
      final due = DateTime.tryParse(entry['due']?.toString() ?? '');
      if (interval is int &&
          interval >= 0 &&
          interval <= intervals.length &&
          reviewed != null &&
          due != null &&
          !due.isBefore(reviewed) &&
          due.difference(reviewed) <= const Duration(days: 30)) {
        records[skill] = (interval: interval, reviewed: reviewed, due: due);
      }
    }
    return records;
  }

  Future<List<ReviewCard>> load({PracticeSkillReport? report}) async {
    final evidence = report ?? await PracticeSkillMap.load(memory);
    final records = await _read();
    final cards = <ReviewCard>[];
    for (final score in evidence.scores) {
      DateTime? miss;
      for (final result in score.evidence) {
        if (result.passed == false &&
            (miss == null || result.at.isAfter(miss))) {
          miss = result.at.toUtc();
        }
      }
      if (miss == null) continue;
      final questions = PracticeSkillMap.questionsFor(score.skill);
      if (questions.isEmpty) continue;
      final record = records[score.skill];
      final existing = record != null && !miss.isAfter(record.reviewed)
          ? record
          : null;
      final interval = existing?.interval ?? 0;
      cards.add(
        ReviewCard(
          score.skill,
          questions[interval % questions.length],
          miss,
          existing?.due ?? miss,
          interval,
        ),
      );
    }
    return cards..sort((a, b) {
      final byDue = a.dueAt.compareTo(b.dueAt);
      return byDue == 0 ? a.skill.index.compareTo(b.skill.index) : byDue;
    });
  }

  Future<void> answer(
    ReviewCard card, {
    required bool remembered,
    DateTime? at,
  }) async {
    final now = (at ?? DateTime.now()).toUtc();
    if (card.dueAt.isAfter(now)) return;
    final records = await _read();
    final latest = records[card.skill];
    if (latest != null &&
        !card.missedAt.isAfter(latest.reviewed) &&
        latest.due.isAfter(now)) {
      return;
    }
    final step = remembered
        ? (card.interval + 1).clamp(1, intervals.length).toInt()
        : 0;
    final duration = remembered
        ? Duration(days: intervals[step - 1])
        : const Duration(minutes: 10);
    records[card.skill] = (
      interval: step,
      reviewed: now,
      due: now.add(duration),
    );
    await memory.setPref(
      key,
      jsonEncode({
        for (final row in records.entries)
          row.key.name: {
            'step': row.value.interval,
            'reviewed': row.value.reviewed.toIso8601String(),
            'due': row.value.due.toIso8601String(),
          },
      }),
    );
  }
}
