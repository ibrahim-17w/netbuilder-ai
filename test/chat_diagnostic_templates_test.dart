import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/chat_diagnostic_templates.dart';

void main() {
  testWidgets('a diagnostic template inserts into a draft only if chosen', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  result = await showDiagnosticTemplates(
                    context,
                    allowInsert: true,
                    arabic: false,
                  );
                },
                child: const Text('Open templates'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open templates'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('diagnostic-template-interfaceCounters')),
    );
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.textContaining('Before epoch: unknown'), findsOneWidget);
    await tester.tap(find.text('Insert into draft'));
    await tester.pumpAndSettle();
    expect(result, DiagnosticTemplate.interfaceCounters.draft);
  });

  testWidgets('an existing draft exposes copy, not replacement', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showDiagnosticTemplates(
                  context,
                  allowInsert: false,
                  arabic: false,
                ),
                child: const Text('Open templates'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open templates'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('diagnostic-template-dhcpIncident')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Insert into draft'), findsNothing);
    expect(find.text('Copy template'), findsOneWidget);
    expect(find.textContaining('existing draft unchanged'), findsOneWidget);
  });
}
