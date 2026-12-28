import 'dart:io';
import 'dart:typed_data';

import '../file_dialogs.dart';
import 'pkt_storage_preflight.dart';

/// Where a built .pkt ended up, and what the app can honestly say about it.
class PktExport {
  /// The path the user can look for. Empty when they cancelled the picker.
  final String path;

  /// True when the file went into the folder chosen in Settings, with no
  /// prompt. False when the system folder picker was shown.
  final bool inConfiguredFolder;

  final bool prompted;
  final bool cancelled;
  final bool failed;

  /// True only when NetBuilder read the destination and matched every byte.
  final bool readBackVerified;

  /// The companion manifest, when one went out with it.
  final String? companionPath;

  /// One sentence, written for the user and shown verbatim.
  final String message;

  const PktExport({
    this.path = '',
    this.inConfiguredFolder = false,
    this.prompted = false,
    this.cancelled = false,
    this.failed = false,
    this.readBackVerified = false,
    this.companionPath,
    required this.message,
  });
}

/// Getting a built .pkt out of the app's own storage.
///
/// A phone build used to land in the app-private documents directory and stop
/// there, with the only way out a share sheet. That is not "saving it": the
/// user picks a folder in Settings and expects files to appear there, and on
/// Android they cannot browse app-private storage at all, so a file saved
/// "somewhere" is a file they will never find.
///
/// Two ways out, in the order a user would expect:
///
/// 1. the folder chosen in Settings, written to directly - no prompt, which is
///    what "saves to the selected folder" has to mean;
/// 2. otherwise the system's own save dialog (`ACTION_CREATE_DOCUMENT` on
///    Android), which writes through the content resolver and is therefore the
///    only write that works under scoped storage. The user chooses the folder
///    and the real file lands there.
///
/// What this service will NOT do is report a location it did not write to. A
/// path is returned only when the file is really there.
class PktExportService {
  const PktExportService._();

  /// The configured output folder, when it is one the app can actually write
  /// to. Null for an unset, missing or read-only folder - and the reason is
  /// why, so callers can say something true instead of silently falling back.
  static Future<({Directory? dir, String why})> resolveFolder(
    String outputDir,
  ) async {
    final path = outputDir.trim();
    if (path.isEmpty) {
      return (dir: null, why: 'no folder has been chosen yet');
    }
    final dir = Directory(path);
    try {
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
    } catch (e) {
      return (dir: null, why: 'the folder "$path" cannot be created ($e)');
    }
    // Writability is checked, not assumed: on Android a picked SAF tree
    // often resolves to a path that exists and cannot be written, which is
    // exactly how a "save to the selected folder" setting silently stops
    // working. Probe with a real write rather than trusting the path.
    final probe = File(
      '${dir.path}${Platform.pathSeparator}'
      '.netbuilder-write-test',
    );
    try {
      probe.writeAsStringSync('ok', flush: true);
      await probe.delete();
    } catch (e) {
      return (dir: null, why: 'the folder "$path" is not writable ($e)');
    }
    return (dir: dir, why: '');
  }

  /// Copy [file] into [target] under its own name, refusing to overwrite a
  /// different lab. Returns the file written.
  static Future<File> copyInto(File file, Directory target) async {
    if (!target.existsSync()) await target.create(recursive: true);
    final sourceName = file.uri.pathSegments.last;
    final bytes = await file.readAsBytes();
    for (var number = 1; number <= 999; number++) {
      final name = number == 1
          ? sourceName
          : '${_stem(sourceName)}-$number${_ext(sourceName)}';
      final out = File('${target.path}${Platform.pathSeparator}$name');
      if (await out.exists()) {
        if (number == 1 &&
            await FileSystemEntity.identical(file.path, out.path)) {
          return out;
        }
        continue;
      }
      try {
        await out.create(exclusive: true);
      } on FileSystemException {
        if (await out.exists()) continue;
        rethrow;
      }
      try {
        return await out.writeAsBytes(bytes, flush: true);
      } catch (_) {
        try {
          await out.delete();
        } on FileSystemException {
          // The failure is still reported; never touch another candidate.
        }
        rethrow;
      }
    }
    throw FileSystemException('No unused name for a safe copy', target.path);
  }

  /// Put [file] somewhere the user can browse themselves.
  ///
  /// [saveBytes] is the seam the tests replace; on a device it is
  /// [_platformSave], which lets the save dialog write the bytes (through
  /// the OS document provider on mobile) and verifies what landed.
  static Future<PktExport> saveToChosenFolder(
    File file, {
    File? companion,
    String? suggestedName,
    String? protectedPath,
    Uint8List? exactSnapshot,
    Future<String?> Function({
      required String fileName,
      required Uint8List bytes,
      String? type,
      String? dialogTitle,
    })?
    saveBytes,
    PktStorageRead? androidWorkspaceCheck,
  }) async {
    var verifiedLocalSave = false;
    Future<String?> saver({
      required String fileName,
      required Uint8List bytes,
      String? type,
      String? dialogTitle,
    }) {
      return saveBytes?.call(
            fileName: fileName,
            bytes: bytes,
            type: type,
            dialogTitle: dialogTitle,
          ) ??
          _platformSave(
            fileName: fileName,
            bytes: bytes,
            type: type,
            dialogTitle: dialogTitle,
            protectedPath: protectedPath,
            onVerified: () => verifiedLocalSave = true,
          );
    }

    final name = suggestedName ?? file.uri.pathSegments.last;
    try {
      // Use the real payload length and an additional staging cushion. Do
      // nothing different on desktop; tests can inject the Android check.
      PktStorageReview? storage;
      if ((Platform.isAndroid && saveBytes == null) ||
          androidWorkspaceCheck != null) {
        storage = await PktStoragePreflight.review(
          payloadBytes: exactSnapshot?.length ?? await file.length(),
          companionBytes: companion != null && await companion.exists()
              ? await companion.length()
              : 0,
          read: androidWorkspaceCheck ?? PktStoragePreflight.readAndroid,
        );
        if (storage.state != PktStorageState.ready) {
          return PktExport(
            failed: true,
            message: PktStoragePreflight.message(storage),
          );
        }
      }
      final saved = await saver(
        fileName: name,
        bytes: exactSnapshot ?? await file.readAsBytes(),
        type: _ext(name).isEmpty ? null : _ext(name),
        dialogTitle: 'Save $name',
      );
      if (saved == null || saved.trim().isEmpty) {
        return const PktExport(
          cancelled: true,
          prompted: true,
          message: 'Cancelled - the file is unchanged, still on this device.',
        );
      }
      final artifactVerified = verifiedLocalSave;
      String? manifestPath;
      if (companion != null && companion.existsSync()) {
        // The manifest is what tells a generated file apart from a real save,
        // so it goes out too - but a cancelled second dialog must never undo
        // a .pkt the user already saved.
        try {
          final companionSaved = await saver(
            fileName: companion.uri.pathSegments.last,
            bytes: await companion.readAsBytes(),
            type: '.json',
            dialogTitle: 'Save the companion manifest too?',
          );
          manifestPath = companionSaved?.trim().isEmpty ?? true
              ? null
              : companionSaved;
        } catch (error) {
          return PktExport(
            path: saved,
            prompted: true,
            readBackVerified: artifactVerified,
            message:
                'Saved to $saved. The companion manifest could not be saved: $error.',
          );
        }
      }
      return PktExport(
        path: saved,
        prompted: true,
        readBackVerified: artifactVerified,
        companionPath: manifestPath,
        message:
            'Saved to $saved'
            '${manifestPath == null ? '' : '. Manifest saved to $manifestPath'}.'
            '${storage == null ? '' : ' ${PktStoragePreflight.message(storage)}'}',
      );
    } catch (e) {
      return PktExport(
        cancelled: true,
        failed: true,
        prompted: true,
        message: 'Could not save the file: $e.',
      );
    }
  }

  static Future<String?> _platformSave({
    required String fileName,
    required Uint8List bytes,
    String? type,
    String? dialogTitle,
    String? protectedPath,
    required void Function() onVerified,
  }) async {
    // file_picker 13's save dialog writes the bytes itself on every
    // platform, so there is no path-only mode to check [protectedPath]
    // against before the write. Remember the protected file's bytes and
    // put them back if the user points the dialog at it anyway.
    Uint8List? protectedBytes;
    if (protectedPath != null && await File(protectedPath).exists()) {
      protectedBytes = await File(protectedPath).readAsBytes();
    }
    // The extension is carried by the name; [type] is kept only for the
    // injected-seam signature tests use.
    final uri = await FileDialogs.instance.saveFile(
      fileName: fileName,
      bytes: bytes,
      dialogTitle: dialogTitle,
    );
    final path = fileDialogPath(uri);
    if (path == null || path.trim().isEmpty) return path;
    if (protectedPath != null &&
        await File(protectedPath).exists() &&
        await File(path).exists() &&
        await FileSystemEntity.identical(protectedPath, path)) {
      if (protectedBytes != null) {
        await File(protectedPath).writeAsBytes(protectedBytes, flush: true);
      }
      throw const FileSystemException('Choose a different name for the copy');
    }
    if (uri!.scheme == 'file') {
      final file = File(path);
      if (!await file.exists() || await file.length() != bytes.length) {
        throw FileSystemException('The saved file is incomplete', path);
      }
      final saved = await file.open();
      try {
        var offset = 0;
        while (offset < bytes.length) {
          final chunk = await saved.read(64 * 1024);
          if (chunk.isEmpty || chunk.length > bytes.length - offset) {
            throw FileSystemException(
              'The saved file changed during readback',
              path,
            );
          }
          for (var index = 0; index < chunk.length; index++) {
            if (chunk[index] != bytes[offset + index]) {
              throw FileSystemException(
                'The saved file does not match the exported copy',
                path,
              );
            }
          }
          offset += chunk.length;
        }
        if ((await saved.read(1)).isNotEmpty) {
          throw FileSystemException(
            'The saved file changed during readback',
            path,
          );
        }
      } finally {
        await saved.close();
      }
      onVerified();
    }
    return path;
  }

  static String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  static String _ext(String name) {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot);
  }
}
