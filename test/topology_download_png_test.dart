import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/topology_canvas.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/file_dialogs.dart';

class _Save extends PluginFileDialogs {
  Uint8List? result;
  String? name, mime;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    name = fileName;
    mime = mimeType;
    result = bytes;
    return Uri.file(fileName);
  }
}

void main() {
  testWidgets(
    'download button encodes the full wide workspace, not the 800px viewport',
    (tester) async {
      final original = FileDialogs.instance;
      final save = _Save();
      FileDialogs.instance = save;
      addTearDown(() => FileDialogs.instance = original);
      final net = NetworkIntent(
        projectName: 'wide',
        nodes: [
          NetNode(name: 'Left', type: 'pc'),
          NetNode(name: 'Right', type: 'switch'),
        ],
        links: [NetLink(a: 'Left', aIf: 'f0', b: 'Right', bIf: 'f0/1')],
        addressing: [],
        layout: {
          'Left': const Offset(100, 100),
          'Right': const Offset(3100, 100),
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyCanvas(intent: net, allowPngDownload: true),
          ),
        ),
      );
      final button = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Download network image (PNG)',
        ),
      );
      await tester.runAsync(() async {
        await (button.onPressed! as Future<void> Function())();
        final bytes = save.result!;
        expect(save.name, 'wide.png');
        expect(save.mime, 'image/png');
        expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, greaterThan(5000));
        expect(image.width, lessThanOrEqualTo(8192));
        expect(image.width / image.height, greaterThan(8));
        final pixels = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final bg = pixels.getUint32(0);
        for (final fraction in [0.08, 0.5, 0.92]) {
          final x = (image.width * fraction).floor();
          var drawn = false;
          for (var y = 0; y < image.height; y++) {
            if (pixels.getUint32((y * image.width + x) * 4) != bg) {
              drawn = true;
              break;
            }
          }
          expect(drawn, isTrue, reason: 'visible graph at $fraction');
        }
        image.dispose();
        codec.dispose();
      });
      await tester.pumpAndSettle();
    },
  );
  testWidgets('317-device PNG has real high-resolution diagram detail', (
    tester,
  ) async {
    final original = FileDialogs.instance;
    final save = _Save();
    FileDialogs.instance = save;
    addTearDown(() => FileDialogs.instance = original);
    final font = Platform.environment['NETBUILDER_PNG_FONT'];
    if (font != null) {
      await tester.runAsync(() async {
        final data = await File(font).readAsBytes();
        await (FontLoader(
          'Roboto',
        )..addFont(Future.value(ByteData.sublistView(data)))).load();
      });
    }
    final net = NetworkIntent(
      projectName: '317-device topology sample',
      nodes: [
        for (var i = 0; i < 317; i++)
          NetNode(
            name: i % 17 == 0 ? 'SW${i ~/ 17 + 1}' : 'PC${i + 1}',
            type: i % 17 == 0 ? 'switch' : 'pc',
          ),
      ],
      links: [
        for (var i = 1; i < 317; i++)
          if (i % 17 != 0)
            NetLink(
              a: 'SW${i ~/ 17 + 1}',
              aIf: 'f0/${i % 17}',
              b: 'PC${i + 1}',
              bIf: 'f0',
            ),
      ],
      addressing: [],
      layout: {
        for (var i = 0; i < 317; i++)
          (i % 17 == 0 ? 'SW${i ~/ 17 + 1}' : 'PC${i + 1}'): Offset(
            100.0 + 145 * (i % 17),
            100.0 + 102 * (i ~/ 17),
          ),
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TopologyCanvas(intent: net, allowPngDownload: true),
        ),
      ),
    );
    final button = tester.widget<IconButton>(
      find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Download network image (PNG)',
      ),
    );
    await tester.runAsync(() async {
      await (button.onPressed! as Future<void> Function())();
      final bytes = save.result!;
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      expect(image.width, greaterThan(3500));
      expect(image.height, greaterThan(2800));
      expect(image.width * image.height, lessThanOrEqualTo(12000000));
      final path = Platform.environment['NETBUILDER_PNG_SAMPLE'];
      if (path != null) await File(path).writeAsBytes(bytes);
      image.dispose();
      codec.dispose();
    });
    await tester.pumpAndSettle();
  });
  testWidgets(
    'site export menu writes a smaller sheet and preserves the full export option',
    (tester) async {
      final original = FileDialogs.instance;
      final save = _Save();
      FileDialogs.instance = save;
      addTearDown(() => FileDialogs.instance = original);
      final net = NetworkIntent(
        projectName: 'campus',
        nodes: [
          NetNode(name: 'A', type: 'pc', siteId: 'North'),
          NetNode(name: 'B', type: 'switch', siteId: 'North'),
          NetNode(name: 'C', type: 'switch', siteId: 'South'),
        ],
        links: [
          NetLink(a: 'A', aIf: 'f0', b: 'B', bIf: 'f0/1'),
          NetLink(a: 'B', aIf: 'f0/2', b: 'C', bIf: 'f0/1'),
        ],
        addressing: [],
        layout: {
          'A': const Offset(100, 100),
          'B': const Offset(300, 100),
          'C': const Offset(5100, 100),
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TopologyCanvas(intent: net, allowPngDownload: true),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Download network image (PNG)'));
      await tester.pumpAndSettle();
      expect(find.text('Full network PNG'), findsOneWidget);
      expect(find.text('South only · internal links'), findsOneWidget);
      final popup = tester.widget<PopupMenuButton<int>>(
        find.byType(PopupMenuButton<int>),
      );
      final entries = popup.itemBuilder(
        tester.element(find.byType(PopupMenuButton<int>)),
      );
      final north = entries.firstWhere((entry) => entry.represents(1));
      expect(north, isNotNull);
      await tester.runAsync(() async {
        await (popup.onSelected! as Future<void> Function(int))(1);
        expect(save.name, 'campus - North.png');
        final codec = await ui.instantiateImageCodec(save.result!);
        final image = (await codec.getNextFrame()).image;
        expect(image.width, lessThan(1800));
        image.dispose();
        codec.dispose();
      });
    },
  );
}
