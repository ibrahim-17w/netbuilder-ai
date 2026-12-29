import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoProvider extends SettingsService {
  @override
  Future<String?> getApiKey() async => '';
  @override
  Future<String?> getOpenAiKey() async => '';
}

void main() {
  sqfliteFfiInit();
  testWidgets('/lookup previews a previous question, with no send on cancel', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(350, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final memory = (await tester.runAsync(() async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await MemoryService.createSchema(db);
      final mem = MemoryService(injected: db);
      await mem.logChat(
        const ChatMessage(role: 'user', text: 'What is OSPF?'),
        conversation: 'default',
      );
      return mem;
    }))!;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsService>(create: (_) => _NoProvider()),
          ChangeNotifierProvider<MemoryService>.value(value: memory),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ChatScreen(initialProject: 'default')),
        ),
      ),
    );
    Future<void> tick() async {
      await tester.pump(const Duration(milliseconds: 180));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 16)),
      );
    }

    for (var i = 0; i < 22; i++) {
      await tick();
    }
    expect(find.text('What is OSPF?'), findsWidgets);
    final report = find.byTooltip('Report this chat to NetBuilder');
    expect(report, findsOneWidget);
    await tester.tap(report);
    for (var i = 0; i < 8; i++) {
      await tick();
    }
    final preview = tester.widget<TextField>(
      find.byKey(const ValueKey('support-report-preview')),
    );
    expect(preview.controller?.text, contains('What is OSPF?'));
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('support-report-send')),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Cancel'));
    for (var i = 0; i < 8; i++) {
      await tick();
    }
    expect(find.byKey(const ValueKey('support-report-preview')), findsNothing);
    final composer = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Message',
    );
    await tester.enterText(composer, '/lookup');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 10; i++) {
      await tick();
    }
    expect(find.text('Look this up?'), findsOneWidget);
    expect(
      find.textContaining('saved with its source for review'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    for (var i = 0; i < 10; i++) {
      await tick();
    }
    expect(find.text('Look this up?'), findsNothing);
    final rows = await tester.runAsync(
      () => memory.recentChat(conversation: 'default'),
    );
    expect(rows!.where((m) => m.text == 'Look this up'), isEmpty);
    expect(find.byTooltip('Look up online'), findsOneWidget);
    await tester.tap(find.byTooltip('Look up online'));
    for (var i = 0; i < 10; i++) {
      await tick();
    }
    expect(find.text('Look this up?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    for (var i = 0; i < 10; i++) {
      await tick();
    }
    expect(find.text('Look this up?'), findsNothing);
  });
}
