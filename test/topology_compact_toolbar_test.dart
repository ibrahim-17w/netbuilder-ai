import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/topology_preview_screen.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _plan = NetworkIntent(
  projectName: 'Topology toolbar',
  nodes: [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
  ],
);

Finder _quick(String name) => find.byKey(ValueKey('topology-quick-$name'));
final _hint = find.byKey(const ValueKey('topology-mode-status'));
final _diagram = find.byType(TopologyCanvas);

Future<void> _openPreview(
  WidgetTester t, {
  bool arabic = false,
  Future<void> Function(NetworkIntent)? onSaved,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view
    ..physicalSize = const Size(320, 760)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      locale: Locale(arabic ? 'ar' : 'en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: arabic
          ? (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!,
            )
          : null,
      home: TopologyPreviewScreen(intent: _plan, onIntentSaved: onSaved),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text(arabic ? 'تعديل' : 'Edit'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'phone canvas pins editing actions and names first cable endpoint',
    (t) async {
      var saves = 0;
      await _openPreview(
        t,
        onSaved: (_) async {
          saves++;
        },
      );
      for (final action in ['add', 'connect', 'group']) {
        expect(_quick(action).hitTestable(), findsOneWidget);
      }
      expect(
        find.byTooltip('More network tools').hitTestable(),
        findsOneWidget,
      );
      expect(find.byTooltip('Find on canvas').hitTestable(), findsOneWidget);

      await t.tap(_quick('connect'));
      await t.pumpAndSettle();
      expect(t.widget<Text>(_hint).data, 'Select the first device');

      // Exercise the callback on the mounted canvas; the cable editor still
      // decides how and when to make an actual link.
      t.widget<TopologyCanvas>(_diagram).onNodeTap!('R1');
      await t.pumpAndSettle();
      expect(t.widget<Text>(_hint).data, 'R1 → Select the second device');
      expect(t.widget<TopologyCanvas>(_diagram).selectedNode, 'R1');
      expect(
        find.byTooltip('Cancel cable connection').hitTestable(),
        findsOneWidget,
      );

      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(t.widget<TopologyCanvas>(_diagram).selectedNode, isNull);
      expect(t.widget<TopologyCanvas>(_diagram).intent.links, isEmpty);
      expect(saves, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    '320px Arabic canvas keeps group and tool controls usable at large text',
    (t) async {
      await _openPreview(t, arabic: true);
      expect(find.text('إضافة').hitTestable(), findsOneWidget);
      expect(find.text('توصيل').hitTestable(), findsOneWidget);
      expect(find.text('تحديد').hitTestable(), findsOneWidget);
      expect(find.text('المزيد').hitTestable(), findsOneWidget);
      await t.tap(_quick('group'));
      await t.pumpAndSettle();
      expect(t.widget<TopologyCanvas>(_diagram).marqueeSelection, isTrue);
      expect(t.widget<TextButton>(_quick('wire')).onPressed, isNull);
      t.widget<TopologyCanvas>(_diagram).onNodeTap!('R1');
      await t.pumpAndSettle();
      expect(t.widget<Text>(_hint).data, startsWith('1 محددة'));
      await t.tap(_quick('finish'));
      await t.pumpAndSettle();
      expect(t.widget<TopologyCanvas>(_diagram).marqueeSelection, isFalse);
      await t.tap(find.byTooltip('More network tools'));
      await t.pumpAndSettle();
      await t.tap(find.text('إضافة ملاحظة'));
      await t.pumpAndSettle();
      final cancel = find.byTooltip('إلغاء الأداة الحالية');
      expect(cancel.hitTestable(), findsOneWidget);
      await t.tap(cancel);
      await t.pumpAndSettle();
      expect(cancel, findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
