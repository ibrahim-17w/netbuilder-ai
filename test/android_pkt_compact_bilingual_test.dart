import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/main.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:net_builder/services/incoming_pkt_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';

class _LocaleSettings extends SettingsService {
  _LocaleSettings(this.localeCode);
  @override
  final String localeCode;
}

Future<void> _incoming(MethodChannel channel, String name) async {
  final bytes = const StandardMethodCodec().encodeMethodCall(
    MethodCall('onIncomingFile', {
      'path': 'assets/labs/starter-ospf-area.pkt',
      'name': name,
    }),
  );
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(channel.name, bytes, (_) {});
}

bool finderReady(WidgetTester tester) =>
    find.byType(CircularProgressIndicator).evaluate().isEmpty;

Future<void> _loaded(WidgetTester tester, String name) async {
  for (var i = 0; i < 160; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (find.text(name).evaluate().isNotEmpty &&
        find.byType(TopologyCanvas).evaluate().isNotEmpty &&
        finderReady(tester)) {
      break;
    }
  }
  for (var i = 0; i < 15; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  for (final locale in ['en', 'ar']) {
    testWidgets('360px 1.8x Android inbound .pkt: $locale', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      tester.binding.platformDispatcher
        ..localeTestValue = Locale(locale)
        ..textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.reset);
      addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
      addTearDown(
        tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
      );
      final semantics = tester.ensureSemantics();

      final name = locale == 'ar' ? 'مختبر الشبكة.pkt' : 'Campus Lab.pkt';
      final replacement = locale == 'ar'
          ? 'مختبر التوجيه.pkt'
          : 'OSPF Exam.pkt';
      final channel = MethodChannel('netbuilder.test.pkt.compact.$locale');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'getInitialFile'
            ? {'path': 'assets/labs/starter-trunk-repair.pkt', 'name': name}
            : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final service = IncomingPktService(channel: channel, enabled: true);
      addTearDown(service.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsService>(
          create: (_) => _LocaleSettings(locale),
          child: NetBuilderApp(incomingPktService: service),
        ),
      );
      await _loaded(tester, name);
      expect(tester.takeException(), isNull);
      final viewer = find.byType(PktViewerScreen);
      expect(viewer, findsOneWidget);
      final context = tester.element(viewer);
      expect(Localizations.localeOf(context).languageCode, locale);
      expect(
        Directionality.of(context),
        locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(MediaQuery.textScalerOf(context).scale(10), closeTo(18, 0.01));
      expect(find.text(name), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^[^ ]+ SW1\.')).hitTestable(),
        findsOneWidget,
      );
      await _incoming(channel, replacement);
      await tester.pump();
      expect(find.text(name), findsOneWidget);
      expect(find.text(replacement), findsNothing);
      await tester.binding.handlePopRoute();
      await _loaded(tester, replacement);
      expect(tester.takeException(), isNull);
      expect(viewer, findsOneWidget);
      expect(find.text(name), findsNothing);
      expect(find.text(replacement), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^[^ ]+ R1\.')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^[^ ]+ R1\.')).hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(find.text('Interfaces'), findsOneWidget);
      final inspector = find.ancestor(
        of: find.text('Interfaces'),
        matching: find.byType(BottomSheet),
      );
      final rows = find.descendant(of: inspector, matching: find.byType(Text));
      final ports = tester
          .widgetList<Text>(rows)
          .where(
            (w) => RegExp(
              r'^(?:GigabitEthernet|FastEthernet|Serial)\d',
            ).hasMatch(w.data ?? ''),
          );
      final cidrs = tester
          .widgetList<Text>(rows)
          .where(
            (w) => RegExp(
              r'\b\d{1,3}(?:\.\d{1,3}){3}/\d+\b',
            ).hasMatch(w.data ?? ''),
          );
      expect(ports, isNotEmpty);
      expect(cidrs, isNotEmpty);
      expect(
        [...ports, ...cidrs].map((w) => w.textDirection),
        everyElement(TextDirection.ltr),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
}
