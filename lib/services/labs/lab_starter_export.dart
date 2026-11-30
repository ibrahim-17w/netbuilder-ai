import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import '../pkt/pkt_export_service.dart';
import 'graded_lab_catalog.dart';

Future<PktExport> saveLabStarter(GradedLab lab) async {
  final data = await rootBundle.load(lab.starterAsset!);
  final dir = await Directory.systemTemp.createTemp('nb-lab-starter-');
  final file = File(
    '${dir.path}${Platform.pathSeparator}${lab.starterName ?? 'starter.pkt'}',
  );
  try {
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return await PktExportService.saveToChosenFolder(
      file,
      suggestedName: lab.starterName,
    );
  } finally {
    try {
      if (await file.exists()) await file.delete();
      await dir.delete();
    } on FileSystemException {
      // A platform picker may still hold the temporary copy open.
    }
  }
}
