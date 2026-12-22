import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Read one document out of a strict ZIP container. No entry is extracted to
/// a filesystem, no extra files accepted, and decompression is bounded.
class ProjectZip {
  const ProjectZip._();

  static bool hasZipMagic(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4b &&
      ((bytes[2] == 3 && bytes[3] == 4) || (bytes[2] == 5 && bytes[3] == 6));

  static Uint8List read(Uint8List bytes, {required int maxBytes}) {
    Never invalid() => throw const FormatException(
      'Open a standard ZIP containing exactly one safe .nbproject file. '
      'Folders, extra entries, encryption and split ZIPs are not supported.',
    );
    if (bytes.length < 22 || bytes.length > maxBytes) invalid();
    final data = ByteData.sublistView(bytes);
    int u16(int at) => data.getUint16(at, Endian.little);
    int u32(int at) => data.getUint32(at, Endian.little);
    var end = bytes.length - 22;
    final earliest = bytes.length > 65557 ? bytes.length - 65557 : 0;
    while (end >= earliest &&
        (u32(end) != 0x06054b50 || end + 22 + u16(end + 20) != bytes.length)) {
      end--;
    }
    if (end < earliest ||
        u16(end + 4) != 0 ||
        u16(end + 6) != 0 ||
        u16(end + 8) != 1 ||
        u16(end + 10) != 1) {
      invalid();
    }

    final central = u32(end + 16), centralSize = u32(end + 12);
    if (central < 30 ||
        centralSize < 46 ||
        central + centralSize != end ||
        u32(central) != 0x02014b50) {
      invalid();
    }
    final flag = u16(central + 8), method = u16(central + 10);
    if ((flag & ~0x0806) != 0 ||
        ![0, 8].contains(method) ||
        u16(central + 34) != 0 ||
        u32(central + 42) != 0) {
      invalid();
    }
    final kind = (u32(central + 38) >> 16) & 0xf000;
    if ((kind != 0 && kind != 0x8000) || (u32(central + 38) & 0x10) != 0) {
      invalid();
    }
    final checksum = u32(central + 16);
    final packedSize = u32(central + 20), size = u32(central + 24);
    if (size == 0 ||
        size > maxBytes ||
        packedSize == 0 ||
        packedSize > maxBytes) {
      throw const FormatException(
        'The ZIP member exceeds the project size limit or is empty.',
      );
    }
    final n = u16(central + 28),
        extra = u16(central + 30),
        comment = u16(central + 32);
    if (n == 0 ||
        46 + n + extra + comment != centralSize ||
        30 + n > central ||
        u32(0) != 0x04034b50) {
      invalid();
    }
    final fileName = latin1.decode(
      bytes.sublist(central + 46, central + 46 + n),
    );
    if (!RegExp(
          r'^[A-Za-z0-9][A-Za-z0-9_-]{0,79}\.nbproject$',
          caseSensitive: false,
        ).hasMatch(fileName) ||
        u16(26) != n ||
        latin1.decode(bytes.sublist(30, 30 + n)) != fileName ||
        u16(6) != flag ||
        u16(8) != method ||
        u32(14) != checksum ||
        u32(18) != packedSize ||
        u32(22) != size) {
      invalid();
    }
    final start = 30 + n + u16(28);
    if (start + packedSize != central || (method == 0 && packedSize != size)) {
      invalid();
    }

    final compressed = Uint8List.sublistView(bytes, start, central);
    late final Uint8List decoded;
    if (method == 0) {
      decoded = Uint8List.fromList(compressed);
    } else {
      final sink = _BoundedSink(size);
      try {
        final converter = ZLibDecoder(raw: true).startChunkedConversion(sink);
        for (var offset = 0; offset < compressed.length; offset += 16384) {
          final last = offset + 16384 > compressed.length
              ? compressed.length
              : offset + 16384;
          converter.add(Uint8List.sublistView(compressed, offset, last));
        }
        converter.close();
        decoded = sink.bytes.takeBytes();
      } catch (_) {
        throw const FormatException('Invalid or oversized ZIP compression.');
      }
    }
    if (decoded.length != size || _crc(decoded) != checksum) {
      throw const FormatException('ZIP entry checksum or size does not match.');
    }
    return decoded;
  }

  static final _table = List<int>.generate(256, (value) {
    for (var i = 0; i < 8; i++) {
      value = (value >>> 1) ^ ((value & 1) == 1 ? 0xedb88320 : 0);
    }
    return value;
  }, growable: false);

  static int _crc(Uint8List bytes) {
    var state = 0xffffffff;
    for (final byte in bytes) {
      state = (state >>> 8) ^ _table[(state ^ byte) & 0xff];
    }
    return (state ^ 0xffffffff) & 0xffffffff;
  }
}

class _BoundedSink extends ByteConversionSink {
  _BoundedSink(this.limit);
  final int limit;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) {
      throw const FormatException('ZIP output exceeds its bounds.');
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}
