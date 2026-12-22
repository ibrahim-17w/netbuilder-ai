import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/widgets/conversation_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const key = 'Search in this conversation';
  Future<void> open(
    WidgetTester tester,
    List<ChatMessage> messages,
    ValueChanged<ChatMessage> onOpen, {
    String conversation = '',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => IconButton(
              tooltip: key,
              icon: const Icon(Icons.search),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (sheet) => ConversationSearch(
                  messages: messages,
                  conversationId: conversation,
                  stamp: (s) => s,
                  onOpen: (m) {
                    Navigator.pop(sheet);
                    onOpen(m);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip(key));
    await tester.pumpAndSettle();
  }

  testWidgets('search exposes every hit and returns the selected original', (
    t,
  ) async {
    final turns = List.generate(
      88,
      (n) => ChatMessage(id: n, role: 'user', text: 'Lab entry #$n'),
    );
    ChatMessage? selected;
    await open(t, turns, (m) => selected = m);
    await t.enterText(find.byType(TextField), 'LAB   ENTRY');
    await t.pumpAndSettle();
    expect(find.text('88 matches'), findsOneWidget);
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await t.scrollUntilVisible(
      find.text('Lab entry #86'),
      400,
      scrollable: list,
    );
    await t.tap(find.text('Lab entry #86'));
    await t.pumpAndSettle();
    expect(selected, same(turns[86]));
    expect(find.byType(BottomSheet), findsNothing);
  });
  testWidgets('Arabic matching preserves visible glyphs and count identity', (
    t,
  ) async {
    const ar = '\u0634\u064e\u0628\u064e\u0640\u0643\u064e\u0629';
    final prefix = List.filled(50, '\u0639\u0650\u0634 ').join();
    final turn = ChatMessage(role: 'user', text: '$prefix$ar\n\u0661\u0662 R1');
    final others = [
      const ChatMessage(role: 'user', text: '\u0634\u0628\u0643\u0629 13 R2'),
    ];
    ChatMessage? selected;
    await open(t, [turn, ...others], (m) => selected = m);
    for (final q in [
      '\u0634\u0628\u0643\u0629 12',
      '\u0634\u0628\u0643\u0629  \u06f1\u06f2',
    ]) {
      await t.enterText(find.byType(TextField), q);
      await t.pumpAndSettle();
      expect(find.text('1 match'), findsOneWidget);
      final tile = t.widget<ListTile>(find.byType(ListTile));
      expect((tile.title as Text).data, contains('$ar \u0661\u0662 R1'));
      expect((tile.title as Text).data, startsWith('...'));
    }
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(selected, same(turn));
  });
  testWidgets('new search returns to top; missing query opens nothing', (
    t,
  ) async {
    final history = List.generate(
      75,
      (i) => ChatMessage(role: 'user', text: 'PC $i'),
    );
    ChatMessage? selected;
    await open(t, history, (m) => selected = m);
    await t.enterText(find.byType(TextField), 'PC');
    await t.pumpAndSettle();
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await t.scrollUntilVisible(find.text('PC 65'), 420, scrollable: list);
    await t.enterText(find.byType(TextField), 'PC 8');
    await t.pumpAndSettle();
    expect(find.text('PC 8').hitTestable(), findsWidgets);
    await t.enterText(find.byType(TextField), 'PC 100');
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(
      find.text('No messages in this conversation match that.'),
      findsOneWidget,
    );
    expect(selected, isNull);
  });

  testWidgets('bookmark survives reopening and stays in its own chat', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const target = ChatMessage(id: 11, role: 'user', text: 'add a router');
    const other = ChatMessage(id: 12, role: 'user', text: 'another turn');
    ChatMessage? opened;
    await open(t, [target, other], (_) {}, conversation: 'A');
    await t.enterText(find.byType(TextField), 'router');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Bookmark turn'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Remove turn bookmark'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await open(t, [target, other], (m) => opened = m, conversation: 'A');
    await t.tap(find.text('Bookmarked turns'));
    await t.pumpAndSettle();
    expect(find.text(other.text), findsNothing);
    await t.tap(find.text(target.text));
    await t.pumpAndSettle();
    expect(opened, same(target));

    await open(t, [target, other], (_) {}, conversation: 'B');
    await t.tap(find.text('Bookmarked turns'));
    await t.pumpAndSettle();
    expect(
      find.text('No bookmarked turns in this conversation.'),
      findsOneWidget,
    );
    expect(find.text(target.text), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await open(t, [target, other], (_) {}, conversation: 'A');
    await t.tap(find.text('Bookmarked turns'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Remove turn bookmark'));
    await t.pumpAndSettle();
    expect(find.text(target.text), findsNothing);
  });
}
