import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/image_plan_card.dart';

void main() {
  for (final ar in [false, true]) {
    testWidgets('unclear devices must be resolved or excluded, ar=$ar', (
      tester,
    ) async {
      String? brief;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
              child: ImagePlanCardWidget(
                onInventoryConfirmed: (value) => brief = value,
                payload: const {
                  'source': 'vision',
                  'devices': [
                    {'name': 'R1', 'type': 'router'},
                    {'name': 'Blob', 'type': 'unknown'},
                  ],
                  'links': [
                    {'a': 'R1', 'b': 'Blob'},
                  ],
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('image-plan-build')));
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('confirm-image-inventory'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      expect(brief, isNull);
      await tester.tap(find.byKey(const ValueKey('image-inventory-type-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ar ? 'استبعاد' : 'Exclude device').last);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(brief, 'Build a network with 1 router.');
    });
  }
}
