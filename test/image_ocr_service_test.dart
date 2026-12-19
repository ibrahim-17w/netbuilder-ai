import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/services/attachment_ocr.dart';
import 'package:net_builder/services/image_ocr_service.dart';

void main() {
  group('ImageOcrService.read', () {
    test('uses the desktop engine first when it is healthy', () async {
      var engineCalls = 0;
      var deviceCalls = 0;
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: true,
        engineOcr: (_) async {
          engineCalls++;
          return 'hostname R1';
        },
        onDeviceOcr: (_) async {
          deviceCalls++;
          return 'device text';
        },
        onDeviceSupportedOverride: true,
      );
      expect(result.text, 'hostname R1');
      expect(result.source, 'engine');
      expect(engineCalls, 1);
      expect(deviceCalls, 0);
    });

    test('uses the device model when the engine is not running', () async {
      var engineCalls = 0;
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: false,
        engineOcr: (_) async {
          engineCalls++;
          return 'engine text';
        },
        onDeviceOcr: (_) async => 'Gi0/1 is up',
        onDeviceSupportedOverride: true,
      );
      expect(result.text, 'Gi0/1 is up');
      expect(result.source, 'device');
      expect(engineCalls, 0);
    });

    test('falls back to the device when the engine throws', () async {
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: true,
        engineOcr: (_) async => throw Exception('tesseract missing'),
        onDeviceOcr: (_) async => 'interface Gi0/1',
        onDeviceSupportedOverride: true,
      );
      expect(result.text, 'interface Gi0/1');
      expect(result.source, 'device');
    });

    test('falls back to the device when the engine finds no text', () async {
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: true,
        engineOcr: (_) async => '   ',
        onDeviceOcr: (_) async => 'still read',
        onDeviceSupportedOverride: true,
      );
      expect(result.text, 'still read');
      expect(result.source, 'device');
    });

    test('reports none when no reader is available', () async {
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: false,
        engineOcr: (_) async => 'engine text',
        onDeviceSupportedOverride: false,
      );
      expect(result.readable, isFalse);
      expect(result.source, 'none');
      expect(result.text, '');
    });

    test('reports none when the device model fails', () async {
      final result = await ImageOcrService.read(
        'AAAA',
        engineHealthy: false,
        engineOcr: (_) async => '',
        onDeviceOcr: (_) async => throw Exception('ml kit failed'),
        onDeviceSupportedOverride: true,
      );
      expect(result.readable, isFalse);
      expect(result.source, 'none');
    });

    test('feeds device text into AttachmentOcr evidence', () async {
      const image = ChatImage(name: 'shot.png', path: '/tmp/shot.png');
      final evidence = await AttachmentOcr.read(
        [image],
        readBase64: (_) async => base64Encode([1, 2, 3]),
        ocr: (encoded) => ImageOcrService.read(
          encoded,
          engineHealthy: false,
          engineOcr: (_) async => '',
          onDeviceOcr: (_) async => 'R1# show ip interface brief\nGi0/1 up up',
          onDeviceSupportedOverride: true,
        ).then((result) => result.text),
      );
      expect(evidence.any, isTrue);
      expect(evidence.block, contains('R1# show ip interface brief'));
      expect(evidence.block, contains('Gi0/1 up up'));
    });
  });

  test('onDeviceSupported is false on the test host', () {
    // Tests run on the desktop host; the phone model must not be claimed here.
    expect(ImageOcrService.onDeviceSupported, isFalse);
  });
}
