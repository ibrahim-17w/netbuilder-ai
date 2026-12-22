import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Memory extends MemoryService {
  final prefs = <String, String>{};
  @override
  Future<String?> readPref(String key) async => prefs[key];
  @override
  Future<void> setPref(String key, String value) async {
    prefs[key] = value;
  }
}

void main() {
  testWidgets('Practice challenge fork persists, with no grade writes', (
    t,
  ) async {
    t.view.physicalSize = const Size(960, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lab = GradedLabCatalog.all.first;
    final memory = _Memory();
    addTearDown(memory.dispose);
    final historyKey = 'graded-lab-attempts:${lab.id}';
    const originalHistory = '[{"id":"fixture"}]';
    memory.prefs[historyKey] = originalHistory;
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(
            body: LabsScreen(onUseBrief: (_, _) => fail('No simulator action')),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> click(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await click(find.text('Graded challenges'));
    await click(find.text('Open challenge').first);
    final entry = find.text('Open ungraded practice copy');
    await click(entry);
    expect(find.textContaining('Rubric v${lab.rubricVersion}'), findsOneWidget);
    expect(find.text('Submit a saved .pkt'), findsNothing);
    final brief = find.byKey(const Key('practice-fork-brief'));
    expect(t.widget<TextField>(brief).controller!.text, lab.briefEn);
    await t.enterText(brief, 'Try a different example privately.');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await click(find.byType(CheckboxListTile).first);
    await click(find.text('Save practice copy'));
    expect(find.text('Practice copy saved on this device.'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text(lab.briefEn), findsWidgets);
    await click(entry);
    expect(
      t.widget<TextField>(brief).controller!.text,
      'Try a different example privately.',
    );
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value,
      isTrue,
    );
    expect(memory.prefs[historyKey], originalHistory);
    expect(
      memory.prefs.keys.where((key) => key.startsWith('ungraded-lab-copy:')),
      hasLength(1),
    );
    await t.pageBack();
    await t.pumpAndSettle();
    await click(find.text('Exam'));
    expect(entry, findsNothing);
    expect(t.takeException(), isNull);
  });
}
