// The private constructor takes public parameter names for its private
// fields, which prefer_initializing_formals would rewrite to underscore
// names the factories cannot use.
// ignore_for_file: prefer_initializing_formals
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// A file the user picked, in app-owned terms.
///
/// file_picker 13 removed the old `FilePicker.platform` seam (the class is
/// final now, results are bare lists, and `PlatformFile` is abstract), so
/// app code talks to [FileDialogs] instead and tests can substitute a fake
/// without extending plugin classes.
class PickedFile {
  PickedFile._({
    required this.name,
    this.path,
    int? length,
    Uint8List? bytes,
    PlatformFile? platformFile,
  }) : _length = length,
       _bytes = bytes,
       _platformFile = platformFile;

  /// A file held in memory (tests, and callers that already have the bytes).
  factory PickedFile.memory({
    required String name,
    String? path,
    Uint8List? bytes,
    int? length,
  }) => PickedFile._(
    name: name,
    path: path,
    length: length ?? bytes?.length,
    bytes: bytes,
  );

  factory PickedFile.fromPlatform(PlatformFile file) =>
      PickedFile._(name: file.name, path: file.path, platformFile: file);

  final String name;

  /// Local path, or null when the picker returned something that is not a
  /// plain file on this device (for example a content URI on Android).
  final String? path;

  final int? _length;
  final Uint8List? _bytes;
  final PlatformFile? _platformFile;

  /// Byte length when known without reading the file.
  Future<int?> length() async => _length ?? await _platformFile?.length();

  /// The file's bytes, read through the picker so SAF/content URIs work.
  Future<Uint8List> readBytes() async {
    final bytes = _bytes;
    if (bytes != null) return bytes;
    final platformFile = _platformFile;
    if (platformFile != null) return platformFile.readAsBytes();
    throw StateError('Picked file "$name" has no readable content.');
  }

  /// Bound actual bytes as well as picker metadata (which can be missing or
  /// stale for Android content URIs), before reporting data to a restorer.
  Future<Uint8List> readBounded(
    int maxBytes, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final total = await length();
    if (total != null && total > maxBytes) {
      throw const FormatException('This backup is larger than 50 MB.');
    }
    final bytes = _bytes;
    if (bytes != null) {
      if (bytes.length > maxBytes) {
        throw const FormatException('This backup is larger than 50 MB.');
      }
      onProgress?.call(bytes.length, total);
      return bytes;
    }
    final platformFile = _platformFile;
    if (platformFile == null) {
      throw StateError('Picked file "$name" has no readable content.');
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in platformFile.readAsByteStream()) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const FormatException('This backup is larger than 50 MB.');
      }
      buffer.add(chunk);
      onProgress?.call(buffer.length, total);
    }
    return buffer.takeBytes();
  }
}

/// The displayable path for a URI a save dialog returned: a real filesystem
/// path on desktop, the URI string where the platform has no plain paths.
String? fileDialogPath(Uri? uri) {
  if (uri == null) return null;
  return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
}

/// Native file dialogs, behind an interface so tests can fake them.
abstract interface class FileDialogs {
  /// The dialogs app code uses. Tests replace this with a fake gateway and
  /// restore the plugin implementation afterwards.
  static FileDialogs instance = const PluginFileDialogs();

  /// Pick several files; an empty list means the user cancelled.
  Future<List<PickedFile>> pickFiles({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  });

  /// Pick one file; null means the user cancelled.
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  });

  /// Ask where to save [bytes] under [fileName] and write them there.
  /// Returns the destination URI, or null when the user cancelled.
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  });

  /// Pick a directory and return its path (or URI string where the platform
  /// has no plain paths); null when the user cancelled.
  Future<String?> pickDirectoryPath({String? dialogTitle});
}

class PluginFileDialogs implements FileDialogs {
  const PluginFileDialogs();

  @override
  Future<List<PickedFile>> pickFiles({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    final files = await FilePicker.pickFiles(
      dialogTitle: dialogTitle,
      type: type,
      allowedExtensions: allowedExtensions,
    );
    return [for (final file in files) PickedFile.fromPlatform(file)];
  }

  @override
  Future<PickedFile?> pickFile({
    String? dialogTitle,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
  }) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: type,
      allowedExtensions: allowedExtensions,
    );
    return file == null ? null : PickedFile.fromPlatform(file);
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) => FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    dialogTitle: dialogTitle,
    mimeType: mimeType ?? 'application/octet-stream',
  );

  @override
  Future<String?> pickDirectoryPath({String? dialogTitle}) async {
    final uri = await FilePicker.pickDirectory(dialogTitle: dialogTitle);
    return fileDialogPath(uri);
  }
}
