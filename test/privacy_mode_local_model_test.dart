import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'PrivacyMode defaults to cloudAllowed and migrates legacy private_mode=true',
    () async {
      SharedPreferences.setMockInitialValues({'private_mode': true});
      final settings = SettingsService(secure: const FlutterSecureStorage());
      await settings.load();
      expect(settings.privacyMode, PrivacyMode.offlineOnly);
      expect(settings.privateMode, isTrue);
      expect(settings.allowsCloud, isFalse);
      expect(settings.allowsLocalModel, isFalse);
      expect(
        settings.canUseProviderUrl(
          'http://127.0.0.1:11434/v1',
          isOpenAiCompat: true,
        ),
        isFalse,
      );
    },
  );

  test(
    'localOnly permits OpenAI-compatible localhost without API key and blocks cloud URLs',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService(secure: const FlutterSecureStorage());
      await settings.load();

      await settings.setProviderName('openai');
      await settings.setOpenAiBaseUrl('http://127.0.0.1:11434/v1');
      await settings.setPrivacyMode(PrivacyMode.localOnly);

      expect(settings.privateMode, isFalse);
      expect(settings.allowsCloud, isFalse);
      expect(settings.allowsLocalModel, isTrue);
      expect(
        settings.canUseProviderUrl(
          'http://127.0.0.1:11434/v1',
          isOpenAiCompat: true,
        ),
        isTrue,
      );
      expect(
        settings.canUseProviderUrl(
          'https://api.groq.com/openai/v1',
          isOpenAiCompat: true,
        ),
        isFalse,
      );
      expect(
        settings.canUseProviderUrl(
          'http://127.0.0.1:11434/v1',
          isOpenAiCompat: false,
        ),
        isFalse,
        reason: 'Gemini provider cannot run on localhost under localOnly',
      );
      expect(
        settings.canUseCurrentModel,
        isTrue,
        reason: 'Ollama/LM Studio localhost needs no API key',
      );

      // OfflineOnly overrides back to privateMode == true
      await settings.setPrivateMode(true);
      expect(settings.privacyMode, PrivacyMode.offlineOnly);
      expect(settings.canUseCurrentModel, isFalse);
    },
  );

  test('LocalModelProber parses Ollama /models payload', () {
    final probe = LocalModelProber.parse(
      jsonEncode({
        'models': [
          {'name': 'qwen2.5:7b'},
          {'name': 'llama3.2:3b'},
        ],
      }),
      baseUrl: 'http://127.0.0.1:11434/v1',
      local: true,
    );
    expect(probe.reachable, isTrue);
    expect(probe.local, isTrue);
    expect(probe.models, contains('qwen2.5:7b'));
  });

  test(
    'autoOnlineLookup and semanticEncoderEnabled default to false and persist',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsService(secure: const FlutterSecureStorage());
      await settings.load();
      expect(settings.autoOnlineLookup, isFalse);
      expect(settings.semanticEncoderEnabled, isFalse);

      await settings.setAutoOnlineLookup(true);
      await settings.setSemanticEncoderEnabled(true);
      expect(settings.autoOnlineLookup, isTrue);
      expect(settings.semanticEncoderEnabled, isTrue);
    },
  );
}
