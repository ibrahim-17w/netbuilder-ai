import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/lab_challenge_screen.dart';
import 'package:net_builder/screens/packet_journey_screen.dart';
import 'package:net_builder/screens/topology_outline_screen.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/labs/graded_lab_catalog.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';

class _LocalPicker implements FileDialogs {
  _LocalPicker(this.path);
  final String path;

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async => PickedFile.memory(name: 'training.pkt', path: path);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _arabicApp(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('en'), Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: child,
);

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Arabic topology labels and live packet steps remain navigable', (
    t,
  ) async {
    t.view.physicalSize = const Size(420, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const plan = NetworkIntent(
      projectName: 'Training',
      nodes: [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'PC-B', type: 'pc'),
      ],
      links: [NetLink(a: 'R1', aIf: 'Gi0/0', b: 'PC-B', bIf: 'f0')],
      addressing: [
        InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.0.2.1/24'),
      ],
    );
    await t.pumpWidget(_arabicApp(const TopologyOutlineScreen(plan: plan)));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('عدد الأجهزة في القائمة: 2'), findsOneWidget);
    await _tap(t, find.text('R1'));
    expect(find.text('الجهاز المتصل: PC-B'), findsOneWidget);
    expect(find.text('العنوان على المنفذ Gi0/0'), findsOneWidget);
    expect(
      t.widget<Text>(find.text('192.0.2.1/24')).textDirection,
      TextDirection.ltr,
    );
    await t.pumpWidget(_arabicApp(const PacketJourneyScreen(arabic: true)));
    await t.pumpAndSettle();
    await _tap(t, find.text('محاكاة طلب الصدى'));
    await _tap(t, find.text('الإطار التالي'));
    final step = find.byKey(const ValueKey('packet-journey-live-step'));
    await t.ensureVisible(step);
    await t.pumpAndSettle();
    final data = t.getSemantics(step).getSemanticsData();
    expect(data.label, startsWith('الخطوة 1 من 4:'));
    expect(data.label, contains('PC-A'));
    expect(data.flagsCollection.isLiveRegion, isTrue);
    expect(Directionality.of(t.element(step)), TextDirection.rtl);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Arabic grade announces real local result and numbered objective',
    (t) async {
      final memory = MemoryService();
      addTearDown(memory.dispose);
      t.view.physicalSize = const Size(500, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final before = FileDialogs.instance;
      final lab = GradedLabCatalog.byId('labs-trunk-repair')!;
      FileDialogs.instance = _LocalPicker(
        File(lab.starterAsset!).absolute.path,
      );
      addTearDown(() => FileDialogs.instance = before);
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: memory,
          child: _arabicApp(LabChallengeScreen(lab: lab, arabic: true)),
        ),
      );
      await t.pumpAndSettle();
      final submit = find.text('سلّم ملف .pkt محفوظاً');
      await t.ensureVisible(submit);
      final result = find.byKey(const ValueKey('file-grade-accessible-result'));
      await t.runAsync(() async {
        await t.tap(submit);
        for (var i = 0; i < 50 && result.evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 45));
          await t.pump();
        }
      });
      await t.pumpAndSettle();
      await t.ensureVisible(result);
      await t.pumpAndSettle();
      final data = t.getSemantics(result).getSemanticsData();
      expect(data.label, startsWith('نتيجة التقييم.'));
      expect(data.flagsCollection.isLiveRegion, isTrue);
      await t.ensureVisible(find.text(lab.objectives.first.titleAr).first);
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('المعيار 1:')), findsWidgets);
      expect(t.takeException(), isNull);
    },
  );
}
