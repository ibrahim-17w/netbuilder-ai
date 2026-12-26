import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'study_pack.dart';

typedef StudyOutcome = ({String questionId, bool passed, DateTime at});

/// One latest, known first answer per bundled question. Private local storage
/// only: no prompt, chosen answer, credentials, or transcript is retained.
abstract final class StudyOutcomeStore {
  static const _prefix = 'netbuilder.practice.first-answer.v1:';
  static final _questions = {
    for (final question in StudyPack.all) question.id: question,
  };

  static Future<void> record(
    StudyQuestion question,
    int choice, {
    DateTime? now,
  }) async {
    final known = _questions[question.id];
    if (known == null ||
        question.answer != known.answer ||
        question.choices.length != known.choices.length ||
        question.prompt != known.prompt ||
        choice < 0 ||
        choice >= known.choices.length) {
      return;
    }
    final at = (now ?? DateTime.now()).toUtc();
    final prefs = await SharedPreferences.getInstance();
    final key = _prefix + question.id;
    final old = _decode(question.id, prefs.get(key));
    if (old != null && !at.isAfter(old.at)) return;
    await prefs.setString(
      key,
      jsonEncode([at.toIso8601String(), choice == known.answer]),
    );
  }

  static Future<List<StudyOutcome>> load() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 500),
      );
    } catch (_) {
      // The optional Study store must not hide previously saved exam or lab evidence.
      return [];
    }
    return [
      for (final id in _questions.keys)
        if (_decode(id, prefs.get(_prefix + id)) case final StudyOutcome found)
          found,
    ];
  }

  static StudyOutcome? _decode(String id, Object? raw) {
    if (raw is! String) return null;
    try {
      final parsed = jsonDecode(raw);
      if (parsed is! List ||
          parsed.length != 2 ||
          parsed[0] is! String ||
          parsed[1] is! bool) {
        return null;
      }
      final at = DateTime.tryParse(parsed[0] as String);
      return at == null
          ? null
          : (questionId: id, passed: parsed[1] as bool, at: at);
    } catch (_) {
      return null;
    }
  }
}
