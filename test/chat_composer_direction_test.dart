import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/chat_composer.dart';

void main() {
  testWidgets('the composer follows the language being typed', (tester) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatComposer(
            busy: false,
            editing: false,
            input: controller,
            focusNode: focus,
            quickReplies: const <String>[],
            pending: const [],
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
          ),
        ),
      ),
    );

    final field = find.byType(TextField);
    expect(Directionality.of(tester.element(field)), TextDirection.ltr);

    await tester.enterText(field, 'مرحبا، أريد شبكة');
    await tester.pump();
    expect(Directionality.of(tester.element(field)), TextDirection.rtl);

    await tester.enterText(field, '2 routers and 1 switch');
    await tester.pump();
    expect(Directionality.of(tester.element(field)), TextDirection.ltr);
  });
}
