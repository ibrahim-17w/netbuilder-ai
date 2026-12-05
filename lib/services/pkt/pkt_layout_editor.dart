import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:xml/xml.dart';

import 'pkt_codec.dart';
import 'seed_library.dart';

/// Changes logical workspace coordinates in the original save document.
class PktLayoutEditor {
  const PktLayoutEditor._();

  static Future<Uint8List> moveDevices(
    Uint8List bytes,
    Map<String, Offset> positions,
  ) => Isolate.run(() => _moveDevices(bytes, positions));

  static Uint8List _moveDevices(
    Uint8List bytes,
    Map<String, Offset> positions,
  ) {
    if (positions.isEmpty) return bytes;
    final seed = SeedLibrary.fromXml(utf8.decode(decryptPkt(bytes)));
    final devices = <String, List<SeedDevice>>{};
    for (final device in seed.devices) {
      final name = device.name.contains('&')
          ? XmlDocument.parse(
              '<NAME>${device.name}</NAME>',
            ).rootElement.innerText
          : device.name;
      (devices[name] ??= []).add(device);
    }

    final replacements = <({int start, int end, String value})>[];
    for (final MapEntry(:key, :value) in positions.entries) {
      final matches = devices[key];
      if (matches == null || matches.length != 1) {
        throw FormatException('Could not uniquely identify $key in the save.');
      }
      if (!value.isFinite) {
        throw FormatException('The selected position of $key is invalid.');
      }

      final block = matches.single.xml;
      final workspace = RegExp(
        r'<WORKSPACE(?:\s[^>]*)?>[\s\S]*?</WORKSPACE>',
      ).firstMatch(block);
      final logical = workspace == null
          ? null
          : RegExp(r'<LOGICAL>([\s\S]*?)</LOGICAL>').firstMatch(workspace[0]!);
      if (workspace == null || logical == null) {
        throw FormatException('$key has no editable logical workspace.');
      }
      var updated = logical[0]!;
      for (final (axis, coordinate) in [('X', value.dx), ('Y', value.dy)]) {
        final points = RegExp(
          '<$axis>\\s*-?\\d+(?:\\.\\d+)?\\s*</$axis>',
        ).allMatches(updated).toList();
        if (points.length != 1) {
          throw FormatException('$key has an unsupported saved position.');
        }
        final point = points.single;
        updated = updated.replaceRange(
          point.start,
          point.end,
          '<$axis>${coordinate.toStringAsFixed(2)}</$axis>',
        );
      }
      final blockStart = seed.document.indexOf(block);
      final logicalStart = blockStart + workspace.start + logical.start;
      replacements.add((
        start: logicalStart,
        end: logicalStart + logical[0]!.length,
        value: updated,
      ));
    }
    replacements.sort((a, b) => b.start.compareTo(a.start));
    var document = seed.document;
    for (final edit in replacements) {
      document = document.replaceRange(edit.start, edit.end, edit.value);
    }
    return encryptPkt(document);
  }
}
