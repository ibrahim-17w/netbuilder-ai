import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Free voice features: the device speaks answers and listens to the mic.
///
/// No API key and no cloud account are needed. Text-to-speech uses the
/// installed device voices. Speech recognition uses the platform recognizer;
/// some phones need a downloaded language pack or a network connection for it.
class SpeechService {
  SpeechService._();

  static final SpeechService instance = SpeechService._();

  /// True while an answer is being spoken aloud.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  /// True while the microphone is listening.
  final ValueNotifier<bool> listening = ValueNotifier<bool>(false);

  FlutterTts? _tts;
  final SpeechToText _speech = SpeechToText();
  bool _speechInitialized = false;
  String _lastError = '';

  /// The last user-facing voice error, or ''.
  String get lastError => _lastError;

  /// Where device voices and speech recognition are wired up.
  static bool get supported =>
      !kIsWeb &&
      (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isWindows ||
          Platform.isMacOS);

  static bool get ttsSupported => supported;
  static bool get speechSupported => supported;

  /// The language tag for the device engine.
  static String localeFor({required bool arabic}) =>
      arabic ? 'ar' : 'en-US';

  /// Turn a markdown answer into plain text that reads well aloud.
  ///
  /// Fences, emphasis markers, tables and link syntax are noise in a voice.
  /// The words and commands stay. The result is capped so a long answer does
  /// not hit the engine's input limit.
  static String cleanForSpeech(String text, {int maxChars = 4000}) {
    var s = text;
    // Drop code-fence lines (```dart, ```) but keep the code they wrap.
    s = s.replaceAll(RegExp(r'```[A-Za-z0-9_+-]*'), ' ');
    // Keep the label of [label](url), not the URL.
    s = s.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (m) => m.group(1) ?? '',
    );
    // Markdown punctuation: bold, italics, inline code, headings, quotes,
    // table bars.
    s = s.replaceAll(RegExp(r'[*_`#>|]+'), ' ');
    // Bullets at the start of a line.
    s = s.replaceAll(RegExp(r'^\s*[-•]+\s*', multiLine: true), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > maxChars) {
      var cut = s.substring(0, maxChars);
      final space = cut.lastIndexOf(' ');
      if (space > maxChars * 0.6) cut = cut.substring(0, space);
      s = cut.trim();
    }
    return s;
  }

  /// Turn a recognizer error code into a short sentence a person can act on.
  static String describeSpeechError(String code) {
    switch (code) {
      case 'error_permission':
        return 'Microphone permission is needed for voice input.';
      case 'error_no_match':
        return 'I did not catch that. Try again.';
      case 'error_speech_timeout':
        return 'Voice input timed out. Try again.';
      case 'error_network':
        return 'Speech recognition needs a network connection on this device.';
      case 'error_busy':
        return 'Speech recognition is busy. Try again in a moment.';
      case 'error_audio':
        return 'The microphone is busy or not available.';
      default:
        return code.isEmpty
            ? 'Speech recognition is not available on this device.'
            : 'Voice input error: $code';
    }
  }

  FlutterTts _ensureTts() {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    tts.setStartHandler(() => speaking.value = true);
    tts.setCompletionHandler(() => speaking.value = false);
    tts.setCancelHandler(() => speaking.value = false);
    tts.setErrorHandler((message) {
      speaking.value = false;
      _lastError = message;
    });
    _tts = tts;
    return tts;
  }

  /// Read [text] aloud. Stops any speech already playing.
  Future<void> speak(String text, {required bool arabic}) async {
    if (!ttsSupported) {
      _lastError = 'Voice output is not available on this platform.';
      return;
    }
    final clean = cleanForSpeech(text);
    if (clean.isEmpty) return;
    try {
      final tts = _ensureTts();
      await stopSpeaking();
      await tts.awaitSpeakCompletion(true);
      await tts.setSpeechRate(0.5);
      await tts.setPitch(1.0);
      await tts.setVolume(1.0);
      try {
        final chosen = await tts.setLanguage(localeFor(arabic: arabic));
        if (chosen == 0 || chosen == false) {
          await tts.setLanguage('en-US');
        }
      } catch (_) {
        try {
          await tts.setLanguage('en-US');
        } catch (_) {
          // Keep the device default voice.
        }
      }
      speaking.value = true;
      _lastError = '';
      await tts.speak(clean);
    } catch (e) {
      speaking.value = false;
      _lastError = e.toString();
    }
  }

  /// Stop any answer that is being read aloud.
  Future<void> stopSpeaking() async {
    speaking.value = false;
    final tts = _tts;
    if (tts == null) return;
    try {
      await tts.stop();
    } catch (_) {
      // Nothing to stop.
    }
  }

  /// Start listening. [onResult] gets the words and whether they are final.
  ///
  /// Returns false when the device cannot listen or permission was refused;
  /// [lastError] then says why.
  Future<bool> startListening({
    required bool arabic,
    required void Function(String text, bool isFinal) onResult,
    void Function(String message)? onError,
  }) async {
    if (!speechSupported) {
      _lastError = 'Speech recognition is not available on this platform.';
      return false;
    }
    try {
      await stopSpeaking();
      if (!_speechInitialized) {
        final ok = await _speech.initialize(
          onError: (SpeechRecognitionError error) {
            listening.value = false;
            _lastError = describeSpeechError(error.errorMsg);
            onError?.call(_lastError);
          },
          onStatus: (String status) {
            if (status == 'done' || status == 'notListening') {
              listening.value = false;
            }
          },
        );
        if (!ok) {
          final code = _speech.lastError?.errorMsg ?? '';
          _lastError = describeSpeechError(code);
          return false;
        }
        _speechInitialized = true;
      }
      final localeId = await _pickLocale(arabic: arabic);
      _lastError = '';
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) onResult(words, result.finalResult);
          if (result.finalResult) listening.value = false;
        },
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 3),
        ),
      );
      listening.value = true;
      return true;
    } catch (e) {
      listening.value = false;
      _lastError = describeSpeechError(e.toString());
      return false;
    }
  }

  /// Stop listening. A final result may still arrive for the words so far.
  Future<void> stopListening() async {
    listening.value = false;
    if (!_speechInitialized) return;
    try {
      await _speech.stop();
    } catch (_) {
      // Already stopped.
    }
  }

  Future<String?> _pickLocale({required bool arabic}) async {
    try {
      final locales = await _speech.locales();
      final prefix = arabic ? 'ar' : 'en';
      for (final locale in locales) {
        if (locale.localeId.toLowerCase().startsWith(prefix)) {
          return locale.localeId;
        }
      }
      final system = await _speech.systemLocale();
      return system?.localeId;
    } catch (_) {
      return null;
    }
  }
}
