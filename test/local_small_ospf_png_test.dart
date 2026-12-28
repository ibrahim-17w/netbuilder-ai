// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'package:net_builder/services/compact_triangle_png_layout.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:net_builder/services/small_ospf_triangle_lab.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

class _Capture extends PluginFileDialogs {
  String? name, mime;
  Uint8List? data;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    name = fileName;
    data = bytes;
    mime = mimeType;
    return Uri.file(fileName);
  }
}

void main() {
  testWidgets('reopened bilingual OSPF topology uses ordinary PNG download', (
    tester,
  ) async {
    const q =
        'جهّز مسودة مثلث OSPF محلي: الموقع A فيه ٧ كمبيوتر سلكي، والموقع B فيه ١٠ كمبيوتر سلكي، والموقع C فيه ١٤ كمبيوتر سلكي، بكل موقع سويتش 2960-24TT وراوتر 2911، استخدم ١٩٢.١٦٨.٩١.٠/٢٤، ثلاث وصلات Ethernet موجهة /٣٠، عناوين IPv4 ثابتة للأجهزة، OSPF area 0، بلا تصدير.';
    final font = Platform.environment['NETBUILDER_PNG_FONT'];
    if (font != null) {
      await tester.runAsync(() async {
        final data = await File(font).readAsBytes();
        await (FontLoader(
          'Roboto',
        )..addFont(Future.value(ByteData.sublistView(data)))).load();
      });
    }
    final plan = SmallOspfTriangleLab.draft('OspfTriangle', q)!;
    final snapshot = jsonEncode(plan.toJson(includeSecrets: false));
    final restored = NetworkIntent.fromJson(jsonDecode(snapshot));
    expect(restored.nodes, hasLength(37));
    expect(restored.links, hasLength(37));
    final original = FileDialogs.instance;
    final capture = _Capture();
    FileDialogs.instance = capture;
    addTearDown(() => FileDialogs.instance = original);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TopologyCanvas(intent: restored, allowPngDownload: true),
        ),
      ),
    );
    final menu = tester.widget<PopupMenuButton<int>>(
      find.byWidgetPredicate(
        (w) =>
            w is PopupMenuButton<int> &&
            w.tooltip == 'Download network image (PNG)',
      ),
    );
    await tester.runAsync(() async {
      await (menu.onSelected! as Future<void> Function(int))(0);
      expect(capture.name, 'OspfTriangle.png');
      expect(capture.mime, 'image/png');
      final bytes = capture.data!;
      if (Platform.environment['NB_DIAGRAM_REVIEW'] == '1') {
        File('.dart_tool/ospf_original_visual.png').writeAsBytesSync(bytes);
      }
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final codec = await ui.instantiateImageCodec(bytes);
      final picture = (await codec.getNextFrame()).image;
      expect(picture.width, greaterThan(800));
      expect(picture.height, greaterThan(480));
      final pixels = (await picture.toByteData())!;
      final colors = <int>{};
      for (var i = 0; i < pixels.lengthInBytes - 4; i += 256) {
        colors.add(pixels.getUint32(i));
      }
      expect(colors.length, greaterThan(12));
      print(
        'ordinary OSPF PNG ${picture.width}x${picture.height}, ${bytes.length} bytes',
      );
      picture.dispose();
      codec.dispose();
    });

    await tester.runAsync(() async {
      await (menu.onSelected! as Future<void> Function(int))(-1);
      expect(capture.name, 'OspfTriangle - compact sites.png');
      final bytes = capture.data!;
      if (Platform.environment['NB_DIAGRAM_REVIEW'] == '1') {
        File(
          '.dart_tool/ospf_compact_labels_visual.png',
        ).writeAsBytesSync(bytes);
      }
      final codec = await ui.instantiateImageCodec(bytes);
      final picture = (await codec.getNextFrame()).image;
      expect(picture.width, greaterThan(800));
      expect(picture.height, greaterThan(800));
      expect(picture.width / picture.height, inInclusiveRange(0.8, 1.8));
      print(
        'compact OSPF PNG ${picture.width}x${picture.height}, ${bytes.length} bytes',
      );
      picture.dispose();
      codec.dispose();
    });

    final positions = compactTriangleSitePositions(restored)!;
    final labels = compactTriangleUplinkLabelPositions(restored, positions);
    expect(labels, hasLength(12));
    expect(labels.keys.where((x) => x.$1.startsWith('R-')), hasLength(9));
    expect(labels.keys.where((x) => x.$1.startsWith('SW-')), hasLength(3));
    final boxes = labels.values
        .map((v) => Rect.fromCenter(center: v, width: 112, height: 20))
        .toList();
    for (var i = 0; i < boxes.length; i++) {
      for (var j = i + 1; j < boxes.length; j++) {
        expect(boxes[i].overlaps(boxes[j]), isFalse);
      }
    }
    final pinned = restored.copyWith(
      layout: {'R-A': const Offset(100, 100), 'R-B': const Offset(3100, 100)},
    );
    expect(compactTriangleSitePositions(pinned), isNull);
    await tester.pumpAndSettle();
    expect(jsonEncode(restored.toJson(includeSecrets: false)), snapshot);
  });
}
