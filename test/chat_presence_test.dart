import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/widgets/chat_presence.dart';

void main() {
  testWidgets('the thinking bubble shows the current step', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            child: TypingBubble(label: 'Reading the interfaces'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reading the interfaces'), findsOneWidget);
    expect(
      find.bySemanticsLabel('The assistant is working: Reading the interfaces'),
      findsOneWidget,
    );
  });

  testWidgets('a long step label does not overflow a narrow bubble', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 220,
            child: TypingBubble(
              label:
                  'Checking every interface on the distribution switch for a '
                  'native VLAN mismatch that could explain the trunk outage',
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with no step it is only the working indicator', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TypingBubble())),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TypingBubble), findsOneWidget);
    expect(find.textContaining('Reading'), findsNothing);
  });
}
