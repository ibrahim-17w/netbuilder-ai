import 'dart:io';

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

PktHandoffOutcome pktShareOutcome(ShareResultStatus status) => switch (status) {
  ShareResultStatus.success => PktHandoffOutcome.platformAccepted,
  ShareResultStatus.dismissed => PktHandoffOutcome.platformDismissed,
  ShareResultStatus.unavailable => PktHandoffOutcome.platformUnconfirmed,
};
