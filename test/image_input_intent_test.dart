import 'dart:ui' as ui;
import 'package:net_builder/services/image_ocr_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/image_topology_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'on-device retry creates a doubled local PNG and skips huge input',
    () async {
      for (final width in [180, 1800]) {
        final recorder = ui.PictureRecorder();
        ui.Canvas(
          recorder,
        ).drawColor(const ui.Color(0xffeeeeee), ui.BlendMode.src);
        final picture = recorder.endRecording();
        final frame = await picture.toImage(width, 24);
        final data = await frame.toByteData(format: ui.ImageByteFormat.png);
        final retry = await ImageOcrService.prepareLocalRetry(
          data!.buffer.asUint8List(),
        );
        frame.dispose();
        picture.dispose();
        if (width == 1800) {
          expect(retry, isNull);
        } else {
          final codec = await ui.instantiateImageCodec(retry!);
          final next = await codec.getNextFrame();
          expect(next.image.width, width * 2);
          expect(next.image.height, 48);
          next.image.dispose();
          codec.dispose();
        }
      }
    },
  );
  test('English and Arabic requests to transcribe are read-only', () {
    for (final p in [
      'extract the text',
      'transcribe this',
      'اقرأ النص',
      'انسخ الكلام',
    ]) {
      expect(ImageTopologyService.wantsTranscript(p), isTrue, reason: p);
    }
    expect(ImageTopologyService.wantsTranscript('build this diagram'), isFalse);
  });
  test('ambiguous model descriptions cannot supply a device type', () {
    for (final p in ['possibly router', 'PC?', 'unknown switch']) {
      expect(ImageTopologyService.normalizeType(p), 'unknown');
    }
  });
}
