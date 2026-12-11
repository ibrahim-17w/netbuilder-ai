import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/build_workspace_screen.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/screens/settings_screen.dart';
import 'package:net_builder/services/conversation_titles.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:net_builder/theme/app_palette.dart';
import 'package:net_builder/theme/app_theme.dart';
import 'package:net_builder/widgets/app_sidebar.dart';
import 'package:provider/provider.dart';

void _desktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  tearDown(() => SettingsService.mobileOverrideForTests = null);

  testWidgets(
    'shell avoids repeating headings, keeps sidebar above the fold, and fixes status pill tone',
    (tester) async {
      _desktop(tester);
      final settings = SettingsService();
      await settings.setPrivateMode(true);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>.value(value: settings),
            ChangeNotifierProvider<MemoryService>(
              create: (_) => MemoryService(),
            ),
          ],
          child: const NetBuilderApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Status pill uses clear Assistant wording and non-error tone for private mode.
      expect(find.text('Assistant'), findsOneWidget);
      expect(find.text('offline (private)'), findsOneWidget);
      expect(find.text('AI private'), findsNothing);
      final pill = tester.widget<AppStatusPill>(
        find.byType(AppStatusPill).first,
      );
      expect(pill.tone, isNot(AppTone.danger));

      // All sidebar destinations fit above the 900px fold without scrolling.
      final savedRect = tester.getRect(
        find.descendant(
          of: find.byType(AppSidebar),
          matching: find.text('Saved networks'),
        ),
      );
      final memoryRect = tester.getRect(
        find.descendant(
          of: find.byType(AppSidebar),
          matching: find.text('Memory and learning'),
        ),
      );
      expect(savedRect.bottom, lessThanOrEqualTo(900));
      expect(memoryRect.bottom, lessThanOrEqualTo(900));

      // Practice labs inside the shell omits the redundant eyebrow and large heading.
      await tester.tap(find.text('Practice labs'));
      await tester.pumpAndSettle();
      expect(find.byType(LabsScreen), findsOneWidget);
      expect(find.text('PRACTICE'), findsNothing);
      expect(find.text('Labs and graded challenges'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BuildWorkspaceScreen deduplicates open questions, design prompts, and uses plain words',
    (tester) async {
      _desktop(tester);
      SettingsService.mobileOverrideForTests = false;
      final base = NetworkIntent.parseSimple(
        'office',
        '1 router, 1 switch and 2 PCs',
      );
      const question = 'Which VLAN should carry voice traffic?';
      final intent = base.copyWith(questions: const [question]);
      final record = BuildRecord(
        projectName: intent.projectName,
        instruction: '1 router, 1 switch and 2 PCs',
        intentJson: jsonEncode(intent.toJson(includeSecrets: false)),
        target: 'packet-tracer',
        status: 'planned',
        success: false,
        createdAt: DateTime.utc(2026, 11, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuildWorkspaceScreen(
              record: record,
              intent: intent,
              configText: '',
              monitorSidecar: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open question is shown once in Open questions, not duplicated in What you may want to fix.
      expect(find.text('Open questions'), findsOneWidget);
      expect(find.text(question), findsOneWidget);
      expect(find.text('What you may want to fix'), findsNothing);

      // Plain-English vocabulary replaces internal labels.
      expect(find.text('Planned offline'), findsOneWidget);
      expect(find.textContaining('for Packet Tracer'), findsOneWidget);
      expect(find.text('Current plan'), findsOneWidget);
      expect(find.text('No issues found — ready to build.'), findsOneWidget);
      expect(find.text('Layout not selected yet'), findsOneWidget);
      expect(find.text('Choose network design'), findsOneWidget);
      expect(find.textContaining('Planner:'), findsNothing);
      expect(find.textContaining('Validator:'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ChatScreen labels header actions and Copy, avoids default title, and opens wide',
    (tester) async {
      _desktop(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>(
              create: (_) => SettingsService(),
            ),
            ChangeNotifierProvider<MemoryService>(
              create: (_) => MemoryService(),
            ),
          ],
          child: const NetBuilderApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(ConversationTitles.display('default'), 'New conversation');
      expect(find.text('default'), findsNothing);

      // Inside 1600x900 shell (1368px content < 1420), sidebar starts collapsed with labelled buttons.
      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('Inspector'), findsOneWidget);
      expect(find.text('Find'), findsOneWidget);
      expect(find.text('Export'), findsOneWidget);
      expect(find.text('New chat'), findsOneWidget);

      final composer = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Message',
      );
      await tester.enterText(composer, '1 router and 1 switch');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }

      // Copy button has a visible label beside Edit, and standing lab line says Current lab.
      expect(find.text('Copy'), findsWidgets);
      expect(find.text('Edit'), findsWidgets);
      expect(find.textContaining('Current lab:'), findsOneWidget);
      expect(find.textContaining('Following:'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'vague offline reply is a single concise sentence with quick replies',
    () {
      final reply = OfflineAssistantService.reply(
        rawText: 'help',
        normalized: 'help',
        target: 'packet-tracer',
      );
      expect(reply.intent, 'vague');
      expect(reply.text.contains('\n'), isFalse);
      expect(reply.text.length, lessThan(160));
      expect(reply.quickReplies, isNotEmpty);
    },
  );

  testWidgets(
    'Settings shows provider save button inside model panel and reflects paused key in private mode',
    (tester) async {
      final settings = SettingsService();
      await settings.setPrivateMode(true);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>.value(value: settings),
            ChangeNotifierProvider<MemoryService>(
              create: (_) => MemoryService(),
            ),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('AI provider and API key'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Gemini API key',
        ),
        'AIzaTestKey1234567890',
      );
      await tester.pump();

      expect(find.text('key saved (paused)'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Save + test provider'),
        findsOneWidget,
      );
    },
  );
}
