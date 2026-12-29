import 'dart:io';

import '../adapters/packet_tracer_adapter.dart';
import '../pkt/on_device_pkt_builder.dart';
import '../pkt/pkt_capture_analysis.dart';
import 'first_routed_lab.dart';

typedef FirstLabArtifactProof = ({int devices, int cables});

/// Exercise the same local writer/reader as the app, in a private temporary
/// folder. No history entry, live integration, saved user file or active
/// project is involved. This checks device IDs and cable endpoints on disk,
/// not whether native Packet Tracer opens it or a real ping succeeds.
Future<FirstLabArtifactProof?> verifyFirstLabPracticeCopy(
  FirstRoutedLab lab,
) async {
  if (!lab.check(FirstRoutedLab.stageCount - 1)) return null;
  final intent = lab.plan(FirstRoutedLab.stageCount - 1);
  final folder = await Directory.systemTemp.createTemp('netbuilder-first-lab-');
  try {
    final built = await OnDevicePktBuilder.buildFromPlan(
      plan: PacketTracerAdapter.autopilotPlan(intent),
      filename: 'practice-only.pkt',
      appDir: () async => folder,
      outDir: () async => folder,
      allowIncomplete: false,
    );
    if (built?.report?['complete'] != true) return null;
    final readBack = await PktCaptureAnalysis.audit(built!.file.path);
    final rawDevices = readBack['devices'];
    final rawLinks = readBack['links'];
    if (rawDevices is! List || rawLinks is! List) return null;
    final devices = rawDevices.whereType<Map>().map((d) => d['name']).toSet();
    String route(String a, String b) => a.compareTo(b) <= 0 ? '$a/$b' : '$b/$a';
    final expected = {for (final node in intent.nodes) node.name};
    final expectedLinks = {for (final l in intent.links) route(l.a, l.b)};
    final savedLinks = {
      for (final l in rawLinks.whereType<Map>())
        if (l['a'] is String && l['b'] is String)
          route(l['a'] as String, l['b'] as String),
    };
    if (rawDevices.length != expected.length ||
        devices.length != expected.length ||
        !devices.containsAll(expected) ||
        rawLinks.length != intent.links.length ||
        savedLinks.length != expectedLinks.length ||
        !savedLinks.containsAll(expectedLinks)) {
      return null;
    }
    return (devices: devices.length, cables: savedLinks.length);
  } finally {
    // Only remove the unique folder created by this call.
    await folder.delete(recursive: true);
  }
}
