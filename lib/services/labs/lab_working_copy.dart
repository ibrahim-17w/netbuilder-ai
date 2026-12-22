import 'dart:io';
import 'dart:typed_data';

/// A working copy always receives a new path. No Save As dialog may overwrite
/// the original before this check, and identical/same-size files are protected.
class LabWorkingCopy {
  static Future<File> write(
    Directory folder,
    Uint8List bytes, {
    bool retested = false,
  }) async {
    if (!await folder.exists() || bytes.isEmpty) {
      throw const FileSystemException(
        'Choose an existing folder for a nonempty lab.',
      );
    }
    final prefix = retested
        ? 'netbuilder-lab-retested'
        : 'netbuilder-lab-working-copy';
    for (var i = 1; i <= 100; i++) {
      final number = i == 1 ? '' : '-$i';
      final file = File(
        '${folder.path}${Platform.pathSeparator}$prefix$number.pkt',
      );
      try {
        await file.create(exclusive: true);
      } on FileSystemException {
        if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          continue;
        }
        rethrow;
      }
      try {
        await file.writeAsBytes(bytes, flush: true);
        return file;
      } catch (_) {
        // Only remove our newly created incomplete file when feasible.
        try {
          await file.delete();
        } on FileSystemException {
          /* best effort */
        }
        rethrow;
      }
    }
    throw const FileSystemException(
      'All working copy names are taken; choose a different folder.',
    );
  }
}
