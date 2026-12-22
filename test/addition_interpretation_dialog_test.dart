import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/addition_interpretation_dialog.dart';

void main() {
  testWidgets(
    'phone-sized Arabic preview uses RTL and permits an Arabic quantity',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 550));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => const AdditionInterpretationDialog(
                      count: null,
                      kind: 'pc',
                      arabic: true,
                      inventory: {'pc': 2},
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = find.text('راجع إضافة الأجهزة');
      expect(title, findsOneWidget);
      expect(Directionality.of(tester.element(title)), TextDirection.rtl);
      const confirmKey = ValueKey('addition-preview-confirm');
      final confirm = find.byKey(confirmKey);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('addition-preview-quantity')),
        '٣',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result, 'add 3 pc');
    },
  );
}
