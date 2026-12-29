import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/labs_screen.dart';
import 'package:net_builder/services/labs/first_routed_lab.dart';
import 'package:net_builder/services/labs/first_lab_artifact_proof.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _Preferences extends MemoryService {
  final String? language;
  final prefs = <String, String>{};
  _Preferences([this.language]);
  @override
  Future<String?> readPref(String key) async =>
      key == 'labs-language' ? language : prefs[key];
  @override
  Future<void> setPref(String key, String value) async {
    prefs[key] = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'first lab verifies an actual temporary file without changing the exercise',
    () async {
      final lab = FirstRoutedLab();
      expect(await verifyFirstLabPracticeCopy(lab), isNull);
      lab.cables.fillRange(0, 4, true);
      lab.addresses.setAll(0, [
        '192.168.10.10/24',
        '192.168.20.20/24',
        '192.168.10.1/24',
        '192.168.20.1/24',
        '192.168.10.1',
        '192.168.20.1',
      ]);
      final before = lab.saveDraft(3, 0);
      expect(await verifyFirstLabPracticeCopy(lab), (devices: 5, cables: 4));
      expect(lab.saveDraft(3, 0), before);
    },
  );

  test(
    'restoration rejects invalid completion and corrupt draft, keeps partial inputs',
    () {
      final lab = FirstRoutedLab()..addresses[1] = '192.168.20.';
      final partial = FirstRoutedLab.loadDraft(lab.saveDraft(1, 2));
      expect(partial?.stage, 1);
      expect(partial?.hints, 2);
      expect(partial?.lab.addresses[1], '192.168.20.');
      expect(FirstRoutedLab.loadDraft(lab.saveDraft(3, 0)), isNull);
      expect(FirstRoutedLab.loadDraft('{'), isNull);
    },
  );

  test(
    'none of the stages accept missing addresses, duplicate IPs or missing cables',
    () {
      final lab = FirstRoutedLab();
      expect(lab.plan(0).nodes.length, 3);
      lab.cables[0] = lab.cables[1] = true;
      lab.addresses[0] = lab.addresses[1] = '192.168.10.91/24';
      expect(lab.check(0), false);
      lab.addresses[1] = '192.168.10.92/24';
      expect(lab.check(0), true);
      lab.startRoutedStage();
      lab.addresses[1] = '192.168.20.92/24';
      lab.addresses[2] = '192.168.10.220/24';
      lab.addresses[3] = '192.168.20.220/24';
      expect(lab.check(1), false);
      lab.cables[1] = lab.cables[2] = lab.cables[3] = true;
      expect(lab.check(1), true);
      expect(lab.check(2), false);
      lab.addresses[4] = '192.168.20.220';
      lab.addresses[5] = '192.168.10.220';
      expect(lab.check(2), false);
      lab.addresses[4] = '192.168.10.220';
      lab.addresses[5] = '192.168.20.220';
      expect(lab.check(2), true);
      lab.cables[3] = false;
      expect(lab.check(2), false);
    },
  );

  Future<void> open(WidgetTester t, {String? language}) async {
    t.view.physicalSize = const Size(950, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final memory = _Preferences(language);
    addTearDown(memory.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          home: Scaffold(
            body: LabsScreen(
              onUseBrief: (_, _) {
                fail('The offline lab must not send a chat brief.');
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> click(WidgetTester t, String label) async {
    final f = find.text(label);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('Practice entry to completed first routed network', (t) async {
    await open(t);
    await click(t, 'Your first routed network');
    expect(find.text('Connect one LAN'), findsOneWidget);
    await click(t, 'Test network');
    expect(find.text('Continue'), findsNothing);
    await click(t, 'Show hint (0/2)');
    expect(find.textContaining('1. A switch'), findsOneWidget);
    expect(find.textContaining('2. Try'), findsNothing);
    await click(t, 'Show hint (1/2)');
    expect(find.textContaining('2. Try'), findsOneWidget);

    Future<void> set(int stage, int index, String text) async {
      final f = find.byKey(ValueKey('routed-address-$stage-$index'));
      await t.ensureVisible(f);
      await t.enterText(f, text);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
    }

    await click(t, 'PC1 → S1');
    await click(t, 'PC2 → S1');
    await set(0, 0, '192.168.10.10/24');
    await set(0, 1, '192.168.10.20/24');
    await click(t, 'Test network');
    await click(t, 'Continue');
    expect(find.text('Build two LANs around a router'), findsOneWidget);
    expect(find.text('192.168.10.10/24'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Resume stage 2 of 3'), findsOneWidget);
    await click(t, 'Your first routed network');
    expect(find.text('192.168.10.10/24'), findsOneWidget);
    expect(find.text('Build two LANs around a router'), findsOneWidget);
    await click(t, 'PC2 → S2');
    await click(t, 'S1 → R1 Gi0/0');
    await click(t, 'S2 → R1 Gi0/1');
    await set(1, 0, 'bad entry');
    await click(t, 'Reset this step');
    expect(find.text('192.168.10.10/24'), findsOneWidget);
    expect(find.text('bad entry'), findsNothing);
    await click(t, 'PC2 → S2');
    await click(t, 'S1 → R1 Gi0/0');
    await click(t, 'S2 → R1 Gi0/1');
    await set(1, 1, '192.168.20.20/24');
    await set(1, 2, '192.168.10.1/24');
    await set(1, 3, '192.168.20.1/24');
    await click(t, 'Test network');
    await click(t, 'Continue');
    await set(2, 4, '192.168.20.1');
    await set(2, 5, '192.168.10.1');
    await click(t, 'Test network');
    expect(find.text('Finish lab'), findsNothing);
    await click(t, 'Reset this step');
    expect(find.text('192.168.20.1'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Resume stage 3 of 3'), findsOneWidget);
    await click(t, 'Your first routed network');
    await set(2, 4, '192.168.10.1');
    await set(2, 5, '192.168.20.1');
    await click(t, 'Test network');
    await click(t, 'Finish lab');
    expect(find.byKey(const ValueKey('routed-complete')), findsOneWidget);
    await click(t, 'Start again');
    await click(t, 'Cancel');
    expect(find.byKey(const ValueKey('routed-complete')), findsOneWidget);
    await click(t, 'Start again');
    await click(t, 'Reset lab');
    expect(find.text('192.168.10.10/24'), findsNothing);
  });

  testWidgets('Arabic Practice enters the localized lab', (t) async {
    await open(t, language: 'ar');
    await click(t, 'شبكتك الموجّهة الأولى');
    expect(find.text('وصّل شبكة محلية'), findsOneWidget);
    await click(t, 'أظهر تلميحاً (0/2)');
    expect(find.textContaining('يربط المبدّل الأجهزة'), findsOneWidget);
  });
}
