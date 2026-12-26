import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

typedef PredictionCheckpoint = ({
  int lesson,
  bool variant,
  bool? prediction,
  bool revealed,
});

/// Versioned local practice position only. The evidence is reconstructed
/// from the exact built-in lesson, variant and reveal flag, not a lab grade.
class PredictionCheckpointStore {
  static const key = 'practice.predict-network.v1';
  static Future<void>? _pending;

  static Future<PredictionCheckpoint?> read() async {
    await _pending;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return null;
      final value = jsonDecode(raw);
      if (value is! Map) return null;
      final lesson = value['lesson'];
      final variant = value['variant'];
      final prediction = value['prediction'];
      final revealed = value['revealed'];
      if (lesson is! int ||
          lesson < 0 ||
          lesson > 2 ||
          variant is! bool ||
          (prediction != null && prediction is! bool) ||
          revealed is! bool ||
          (revealed && prediction == null)) {
        return null;
      }
      return (
        lesson: lesson,
        variant: variant,
        prediction: prediction as bool?,
        revealed: revealed,
      );
    } on Object {
      return null;
    }
  }

  static Future<void> write(PredictionCheckpoint? value) {
    final old = _pending;
    final operation = Future<void>(() async {
      await old;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(
            key,
            jsonEncode({
              'lesson': value.lesson,
              'variant': value.variant,
              'prediction': value.prediction,
              'revealed': value.revealed,
            }),
          );
        }
      } on Object {
        // Practice is still usable when local storage is unavailable.
      }
    });
    _pending = operation;
    return operation.whenComplete(() {
      if (identical(_pending, operation)) _pending = null;
    });
  }
}
