import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/widgets/context_window_notice.dart';

void main() {
  Future<void> pump(WidgetTester tester, ContextWindowNotice notice) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: notice)));

  testWidgets('a small Ollama window explains the exact fix', (tester) async {
    await pump(
      tester,
      const ContextWindowNotice(tokens: 4096, source: 'Ollama /api/ps'),
    );
    expect(find.textContaining('4k tokens'), findsOneWidget);
    expect(find.textContaining('OLLAMA_CONTEXT_LENGTH'), findsOneWidget);
  });

  testWidgets('another runtime points at the setting instead', (tester) async {
    await pump(
      tester,
      const ContextWindowNotice(tokens: 8192, source: 'llama.cpp /props'),
    );
    expect(find.textContaining('8k tokens'), findsOneWidget);
    expect(
      find.textContaining('Settings > Runtime context window'),
      findsOneWidget,
    );
  });

  testWidgets('a large window says nothing', (tester) async {
    await pump(tester, const ContextWindowNotice(tokens: 262144));
    expect(find.textContaining('tokens'), findsNothing);
  });

  testWidgets('Details opens the report only when asked', (tester) async {
    var opened = 0;
    await pump(
      tester,
      ContextWindowNotice(tokens: 4096, onDetails: () => opened++),
    );
    await tester.tap(find.text('Details'));
    expect(opened, 1);
  });

  testWidgets('Settings is one tap away from the notice', (tester) async {
    var opened = 0;
    await pump(
      tester,
      ContextWindowNotice(tokens: 4096, onOpenSettings: () => opened++),
    );
    await tester.tap(find.text('Settings'));
    expect(opened, 1);
  });
}
