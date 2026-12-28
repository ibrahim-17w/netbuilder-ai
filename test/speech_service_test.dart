import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/speech_service.dart';
import 'package:net_builder/widgets/chat_composer.dart';

ChatComposer _composer({
  bool voiceAvailable = false,
  bool listening = false,
  VoidCallback? onToggleVoice,
  VoidCallback? onChooseVoiceLanguage,
  TextEditingController? input,
  FocusNode? focus,
}) {
  final controller = input ?? TextEditingController();
  final node = focus ?? FocusNode();
  return ChatComposer(
    busy: false,
    editing: false,
    input: controller,
    focusNode: node,
    quickReplies: const <String>[],
    pending: const [],
    voiceAvailable: voiceAvailable,
    listening: listening,
    onToggleVoice: onToggleVoice,
    onChooseVoiceLanguage: onChooseVoiceLanguage,
    onSend: () {},
    onCancelGeneration: () {},
    onOpenTools: () {},
    onCancelEdit: () {},
    onQuickReply: (_) {},
    onRemovePending: (_) {},
    onPickImage: () {},
    onAttachScreenshot: () {},
    onPickPkt: () {},
    onPaste: () {},
  );
}

void main() {
  test('prefers Syrian Arabic and preserves the installed locale spelling', () {
    expect(
      SpeechService.chooseSpeechLocale(
        arabic: true,
        availableLocales: ['ar_EG', 'ar_SY'],
        systemLocale: 'en_US',
      ),
      'ar_SY',
    );
  });
  test('spoken IPs and VLANs are normalized conservatively', () {
    expect(
      SpeechService.networkDictation(
        'ping 192 dot 168 dot 13 dot 1 on vee lan 30',
      ),
      'ping 192.168.13.1 on VLAN 30',
    );
    expect(
      SpeechService.networkDictation('بينغ ١٩٢ نقطة ١٦٨ نقطة ١٣ نقطة ١'),
      'بينغ 192.168.13.1',
    );
    expect(
      SpeechService.networkDictation('1 dot 2 dot 3 dot 4 dot 5'),
      '1 dot 2 dot 3 dot 4 dot 5',
    );
    expect(
      SpeechService.networkDictation('256 dot 0 dot 0 dot 1'),
      '256 dot 0 dot 0 dot 1',
    );
  });
  group('SpeechService.cleanForSpeech', () {
    test('removes markdown markers but keeps the words and commands', () {
      const raw =
          '## Fix\nRun **show ip route** on `R1`:\n- check [the guide](https://example.com)\n'
          '```ios\ninterface Gi0/1\n no shutdown\n```';
      final clean = SpeechService.cleanForSpeech(raw);
      expect(clean, contains('Fix'));
      expect(clean, contains('show ip route'));
      expect(clean, contains('R1'));
      expect(clean, contains('the guide'));
      expect(clean, contains('interface Gi0/1 no shutdown'));
      expect(clean, isNot(contains('**')));
      expect(clean, isNot(contains('```')));
      expect(clean, isNot(contains('https://')));
      expect(clean, isNot(contains('##')));
    });

    test('collapses whitespace and trims', () {
      expect(
        SpeechService.cleanForSpeech('  one\n\n   two\tthree  '),
        'one two three',
      );
    });

    test('returns empty for empty or marker-only text', () {
      expect(SpeechService.cleanForSpeech(''), '');
      expect(SpeechService.cleanForSpeech('```\n```'), '');
    });

    test('caps long answers at the limit', () {
      final long = List.filled(2000, 'word').join(' ');
      final clean = SpeechService.cleanForSpeech(long, maxChars: 100);
      expect(clean.length, lessThanOrEqualTo(100));
      expect(clean, startsWith('word word'));
    });
  });

  test('localeFor picks Arabic and English tags', () {
    expect(SpeechService.localeFor(arabic: true), 'ar');
    expect(SpeechService.localeFor(arabic: false), 'en-US');
  });

  test('describeSpeechError gives a clear message for known codes', () {
    expect(
      SpeechService.describeSpeechError('error_permission'),
      contains('permission'),
    );
    expect(
      SpeechService.describeSpeechError('error_no_match'),
      contains('Try again'),
    );
    expect(
      SpeechService.describeSpeechError('error_network'),
      contains('network'),
    );
    expect(SpeechService.describeSpeechError(''), contains('not available'));
    expect(
      SpeechService.describeSpeechError('error_unknown'),
      contains('error_unknown'),
    );
  });

  group('ChatComposer voice button', () {
    testWidgets('is hidden when voice input is not available', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: _composer())));
      expect(find.byIcon(Icons.mic_none_outlined), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);
    });

    testWidgets('shows the mic and calls the toggle', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _composer(voiceAvailable: true, onToggleVoice: () => taps++),
          ),
        ),
      );
      expect(find.byIcon(Icons.mic_none_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.mic_none_outlined));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('holding mic chooses language without opening microphone', (
      tester,
    ) async {
      var starts = 0;
      var choices = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _composer(
              voiceAvailable: true,
              onToggleVoice: () => starts++,
              onChooseVoiceLanguage: () => choices++,
            ),
          ),
        ),
      );
      await tester.longPress(find.byIcon(Icons.mic_none_outlined));
      await tester.pump();
      expect(choices, 1);
      expect(starts, 0);
    });
    testWidgets('shows the active mic while listening', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _composer(
              voiceAvailable: true,
              listening: true,
              onToggleVoice: () {},
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.mic), findsOneWidget);
      expect(find.byIcon(Icons.mic_none_outlined), findsNothing);
      expect(find.byTooltip('Stop voice input'), findsOneWidget);
    });
  });
}
