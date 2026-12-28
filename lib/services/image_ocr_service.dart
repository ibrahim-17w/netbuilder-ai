import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

/// One image read: the text that was found and which reader found it.
///
/// [source] is 'engine' (the desktop sidecar's Tesseract), 'device' (the
/// phone's on-device ML Kit model), or 'none' (nobody could read it).
class ImageOcrResult {
  final String text;
  final String source;

  const ImageOcrResult({required this.text, required this.source});

  bool get readable => text.trim().isNotEmpty;
}

/// Free image text reading with no API key.
///
/// On a desktop the local engine (Tesseract) stays first. On a phone there is
/// no engine, so the bundled ML Kit text model reads the image on the device.
/// Nothing leaves the phone. The Latin model reads CLI output, configs, IP
/// addresses and English text; Arabic script is not in the ML Kit model.
class ImageOcrService {
  ImageOcrService._();

  /// True only where the bundled on-device model exists (Android and iOS).
  static bool get onDeviceSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Read [base64] (a PNG/JPG image) with the device model.
  ///
  /// Returns '' when this platform has no on-device reader or the image has
  /// no readable text. Throws only on a platform or plugin failure; callers
  /// that need a soft answer should use [read].
  static Future<String> readOnDevice(String base64) async {
    if (!onDeviceSupported) return '';
    final bytes = base64Decode(base64);
    if (bytes.isEmpty) return '';
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final file = File('${dir.path}/netbuilder_ocr_$stamp.png');
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      await file.writeAsBytes(bytes, flush: true);
      final result = await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      );
      if (result.text.trim().isNotEmpty) return result.text;
      // Preserve successful native reads. Only retry empty compact images,
      // using local pixels and the same recognizer; no provider fallback.
      final retry = await prepareLocalRetry(bytes);
      if (retry == null) return '';
      await file.writeAsBytes(retry, flush: true);
      return (await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      )).text;
    } finally {
      try {
        await recognizer.close();
      } catch (_) {
        // Closing a failed recognizer must not hide the read result.
      }
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // A leftover temp image is harmless; the read already finished.
      }
    }
  }

  /// Twofold bounded local upscale for tiny labels. Inspect the header first;
  /// never allocate a giant decoded image for an optional OCR retry.
  static Future<Uint8List?> prepareLocalRetry(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final w = descriptor.width, h = descriptor.height;
        if (w <= 0 || h <= 0 || w > 1600 || h > 1600 || w * h > 1250000) {
          return null;
        }
        final codec = await descriptor.instantiateCodec(
          targetWidth: w * 2,
          targetHeight: h * 2,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            return data?.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  /// Read [base64] with the first reader that works.
  ///
  /// The desktop engine is tried first when [engineHealthy]. When it fails or
  /// returns no text, the on-device model is tried if this platform supports
  /// it. The result always says which reader answered so the chat can be
  /// honest about where the text came from.
  static Future<ImageOcrResult> read(
    String base64, {
    required bool engineHealthy,
    required Future<String> Function(String base64) engineOcr,
    Future<String> Function(String base64)? onDeviceOcr,
    bool? onDeviceSupportedOverride,
  }) async {
    final deviceSupported = onDeviceSupportedOverride ?? onDeviceSupported;
    if (engineHealthy) {
      try {
        final text = await engineOcr(base64);
        if (text.trim().isNotEmpty) {
          return ImageOcrResult(text: text, source: 'engine');
        }
      } catch (_) {
        // Fall through to the on-device reader.
      }
    }
    if (deviceSupported) {
      try {
        final text = await (onDeviceOcr ?? readOnDevice)(base64);
        if (text.trim().isNotEmpty) {
          return ImageOcrResult(text: text, source: 'device');
        }
      } catch (_) {
        // Fall through to the empty result below.
      }
    }
    return const ImageOcrResult(text: '', source: 'none');
  }
}
