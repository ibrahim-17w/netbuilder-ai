import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/chat_diagnostic_templates.dart';

void main() {
  test(
    'cross-layer review drafts one explicit scope and four optional captures',
    () {
      const template = DiagnosticTemplate.scopedReview;
      expect(template.label(false), 'Review related evidence');
      expect(template.label(true), isNot(template.label(false)));
      expect(template.detail(false), contains('omit blocks'));
      expect(template.draft, startsWith('Evidence review:'));
      expect(template.draft, contains('chaddr=<client-mac>'));
      expect(
        template.draft,
        contains('link=<switch-a>:<port-a>,<switch-b>:<port-b>'),
      );
      for (final kind in ['relay', 'pool', 'trunk', 'return']) {
        expect(template.draft, contains('Evidence $kind-a: $kind device='));
      }
      expect(template.draft, contains('show ip route vrf'));
    },
  );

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
