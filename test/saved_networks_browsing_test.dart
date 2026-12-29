import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/build_record.dart';
import 'package:net_builder/screens/home_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _open(
  WidgetTester tester, {
  List<BuildRecord> records = const [],
  VoidCallback? inspect,
  VoidCallback? files,
  bool compactArabic = false,
}) async {
  await tester.runAsync(() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await MemoryService.createSchema(db);
    final memory = MemoryService(injected: db);
    for (final record in records) {
      await memory.logBuild(record);
    }
    await tester.pumpWidget(
      ChangeNotifierProvider<MemoryService>.value(
        value: memory,
        child: MaterialApp(
          locale: Locale(compactArabic ? 'ar' : 'en'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(compactArabic ? 1.55 : 1)),
            child: child!,
          ),
          home: Scaffold(
            body: HomeScreen(
              onOpen: (_) {},
              onNewBuild: () {},
              onInspectPkt: inspect,
              onOpenFiles: files,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
}

BuildRecord _record(
  String name,
  String instruction,
  String target,
  String status,
) => BuildRecord(
  projectName: name,
  instruction: instruction,
  intentJson: '{}',
  target: target,
  status: status,
  createdAt: DateTime(2026, 12, 1),
);

void main() {
  sqfliteFfiInit();

  testWidgets('an empty library exposes file entry points and archive', (
    tester,
  ) async {
    var inspected = false, opened = false;
    await _open(
      tester,
      inspect: () => inspected = true,
      files: () => opened = true,
    );
    expect(find.text('No saved plans yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('saved-open-archive')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('saved-inspect-pkt')));
    await tester.tap(find.byKey(const ValueKey('saved-pkt-files')));
    expect(inspected && opened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search matches unordered words across the title and target; filters reset',
    (tester) async {
      await _open(
        tester,
        records: [
          _record('Harbor Lab', 'Voice VLAN', 'packet-tracer', 'verified'),
          _record('Campus Lab', 'Static routes', 'gns3', 'failed'),
        ],
      );
      final search = find.descendant(
        of: find.byKey(const ValueKey('saved-search')),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'harbor tracer voice');
      await tester.pumpAndSettle();
      expect(find.text('Harbor Lab'), findsOneWidget);
      expect(find.text('Campus Lab'), findsNothing);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.tap(find.byTooltip('Filter by platform'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GNS3').last);
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches that'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('saved-reset-filters')));
      await tester.pumpAndSettle();
      expect(find.text('2 of 2 saved versions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow RTL library handles Arabic marks and numerals', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final reportError = FlutterError.onError;
    FlutterErrorDetails? details;
    FlutterError.onError = (error) {
      details ??= error;
      reportError?.call(error);
    };
    try {
      await _open(
        tester,
        compactArabic: true,
        records: [
          _record('إِدارة ٢٠', 'مبنى شمالي', 'packet-tracer', 'planned'),
          _record('مكتب جنوب', 'مفتاح', 'gns3', 'failed'),
        ],
      );
      final search = find.descendant(
        of: find.byKey(const ValueKey('saved-search')),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'ادارة 20 tracer');
      await tester.pumpAndSettle();
      expect(find.text('إِدارة ٢٠'), findsOneWidget);
      expect(find.text('مكتب جنوب'), findsNothing);
      expect(find.byTooltip('مسح البحث'), findsOneWidget);
    } finally {
      FlutterError.onError = reportError;
    }
    expect(tester.takeException(), isNull, reason: details?.toString());
  });
}
