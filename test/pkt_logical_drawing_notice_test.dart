import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/pkt_logical_drawing_notice.dart';

void main() {
  const notice = Key('pkt-logical-drawing-notice');
  testWidgets(
    'Packet Tracer plan labels its preview only for the matching target',
    (tester) async {
      final plan = NetworkIntent.parseSimple('Classroom', '1 switch and 2 PCs');
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            key: const Key('pt'),
            intent: plan,
            artifactTarget: 'packet-tracer',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(notice), findsOneWidget);
      expect(find.textContaining('straight cables'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: TopologyPreviewScreen(
            key: const Key('gns'),
            intent: plan,
            artifactTarget: 'gns3',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(notice), findsNothing);
    },
  );

  testWidgets(
    'decoded lab viewer labels saved coordinates and the drawing limits',
    (tester) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: PktViewerScreen(
              filePath: 'assets/labs/starter-trunk-repair.pkt',
              intent: null,
            ),
          ),
        );
        for (var i = 0; i < 15 && find.byKey(notice).evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      expect(find.byKey(notice), findsOneWidget);
      expect(
        find.textContaining('Device positions are from the saved file'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Arabic notice fits a narrow window with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.7)),
          child: child!,
        ),
        home: const Scaffold(
          body: PktLogicalDrawingNotice(savedCoordinates: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('بخطوط مستقيمة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
