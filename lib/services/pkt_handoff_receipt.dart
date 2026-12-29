import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:share_plus/share_plus.dart';

import 'labs/lab_submission_service.dart';
import 'pkt/pkt_capture_analysis.dart';

enum PktHandoffOutcome {
  locallyReopened,
  platformAccepted,
  platformDismissed,
  platformUnconfirmed,
  platformFailed,
}

typedef PktHandoffReceipt = ({
  String hash,
  String platform,
  PktHandoffOutcome outcome,
});

/// Check both the selected bytes and, when this review came from a local
/// document, its current contents. A matching name/timestamp is not enough.
Future<bool> pktHandoffMatches(
  LabFileInspection inspected,
  String? path,
) async {
  if (sha256.convert(inspected.bytes).toString() != inspected.hash) {
    return false;
  }
  if (path == null) return true;
  return pktPathMatches(
    path,
    inspected.hash,
    byteCount: inspected.bytes.length,
  );
}

Future<bool> pktPathMatches(String path, String hash, {int? byteCount}) async {
  try {
    final file = File(path);
    final length = await file.length();
    if (length <= 0 ||
        length > PktCaptureAnalysis.maxBytes ||
        (byteCount != null && length != byteCount)) {
      return false;
    }
    return (await sha256.bind(file.openRead()).single).toString() == hash;
  } on FileSystemException {
    return false;
  }
}

/// Capture the reviewed bytes once for a file picker or handoff. A late path
/// change cannot silently alter what the label says was reviewed.
Future<Uint8List?> pktReadReviewedSnapshot(File file, String hash) async {
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) return null;
  try {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (bytes.length + chunk.length > PktCaptureAnalysis.maxBytes) {
        return null;
      }
      bytes.add(chunk);
    }
    final snapshot = bytes.takeBytes();
    if (snapshot.isEmpty || sha256.convert(snapshot).toString() != hash) {
      return null;
    }
    return snapshot;
  } on FileSystemException {
    return null;
  }
}

PktHandoffOutcome pktShareOutcome(ShareResultStatus status) => switch (status) {
  ShareResultStatus.success => PktHandoffOutcome.platformAccepted,
  ShareResultStatus.dismissed => PktHandoffOutcome.platformDismissed,
  ShareResultStatus.unavailable => PktHandoffOutcome.platformUnconfirmed,
};
