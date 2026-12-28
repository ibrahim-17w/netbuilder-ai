/// Building .pkt files on the device - the path a phone has to take.
///
/// The desktop build talks to the Python sidecar over HTTP. A phone has no
/// sidecar, no Python and usually no reachable PC, so on Android this is the
/// only route to a .pkt: read a seed save the user already has, clone the
/// device templates out of it, and write the file locally.
///
/// Everything here is local file IO and pure Dart. No network, no server.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../models/network_intent.dart';
import '../network_math.dart';
import '../labs/lab_evidence.dart';
import '../packet_tracer/catalog.dart';
import 'pkt_builder.dart';
import 'pkt_codec.dart';
import 'pkt_engine_builder.dart';
import 'pkt_offline_diagnostics.dart';
import 'seed_library.dart';
import 'template_library.dart';

Set<String>? _neededTemplateFiles(
  PktTemplateLibrary library,
  Map<String, dynamic> plan,
) {
  final files = <String>{
    for (final link in library.links)
      if (link.file.isNotEmpty) link.file,
  };
  final matchedDevices = <PktTemplateDevice>[];
  var sawNodes = false;
  for (final step in (plan['steps'] as List?) ?? const <dynamic>[]) {
    if (step is! Map || step['action'] != 'create_nodes') continue;
    for (final rawNode in (step['nodes'] as List?) ?? const <dynamic>[]) {
      if (rawNode is! Map) continue;
      sawNodes = true;
      final variantKey = rawNode['variantKey'];
      if (variantKey is String && variantKey.isNotEmpty) {
        final pinned = library.deviceByKey(variantKey);
        if (pinned != null) matchedDevices.add(pinned);
      }
      final nodeType = '${rawNode['type'] ?? ''}'.trim().toLowerCase();
      final hint = '${rawNode['model'] ?? ''}'.trim();
      final requestedModel = hint.isEmpty
          ? null
          : PacketTracerCatalog.instance.device(hint)?.model;
      final hintId = ptIdentity(hint);
      final reqId = requestedModel == null ? '' : ptIdentity(requestedModel);
      for (final d in library.devices) {
        final dModelId = ptIdentity(d.model);
        final modelMatch =
            (hintId.isNotEmpty && dModelId == hintId) ||
            (reqId.isNotEmpty && dModelId == reqId);
        final kindMatch =
            nodeType.isNotEmpty && pktKindMatches(d.kind, nodeType);
        if (modelMatch || kindMatch) {
          matchedDevices.add(d);
        }
      }
    }
  }
  if (!sawNodes || matchedDevices.isEmpty) return null;
  for (final d in matchedDevices) {
    if (d.file.isNotEmpty) files.add(d.file);
    if (!d.hasPhysical) {
      final dModel = ptIdentity(d.model);
      final dKind = d.kind.trim().toLowerCase();
      for (final donor in library.devices) {
        if (!donor.hasPhysical || donor.file.isEmpty) continue;
        if (ptIdentity(donor.model) == dModel ||
            (dKind.isNotEmpty && donor.kind.trim().toLowerCase() == dKind)) {
          files.add(donor.file);
          break;
        }
      }
    }
  }
  return files;
}

Future<(PktEngineBuild, Uint8List)> _compilePrepared(
  Map<String, dynamic> request,
) async {
  final library = PktTemplateLibrary.fromSnapshot(
    Map<String, dynamic>.from(request['library']),
  );
  final built = await buildPkt(
    plan: Map<String, dynamic>.from(request['plan']),
    library: library,
    project: '${request['project']}',
  );
  return (built, encryptPkt(built.xml));
}

/// Isolate entry point kept top-level so it is available in release builds.
@pragma('vm:entry-point')
void _compileWorker(List<dynamic> message) {
  final request = Map<String, dynamic>.from(message[0] as Map);
  final reply = message[1] as SendPort;
  _compilePrepared(request)
      .then((result) {
        final (built, bytes) = result;
        reply.send({
          'xml': built.xml,
          'version': built.version,
          'project': built.project,
          'refIds': built.refIds,
          'devices': built.devices,
          'links': built.links,
          'warnings': built.warnings,
          'deviceCount': built.deviceCount,
          'linkCount': built.linkCount,
          'plannedDevices': built.plannedDevices,
          'plannedLinks': built.plannedLinks,
          'status': built.status,
          'complete': built.complete,
          'missingDevices': built.missingDevices,
          'missingLinks': built.missingLinks,
          'modelSubstitutions': built.modelSubstitutions,
          'interfaceRemappings': built.interfaceRemappings,
          'layout': built.layout,
          'bytes': TransferableTypedData.fromList([bytes]),
        });
      })
      .catchError((Object error, StackTrace stack) {
        reply.send({'error': error.toString()});
      });
}

/// The user cancelled a phone build before its file was committed.
class OnDeviceBuildCancelled implements Exception {
  const OnDeviceBuildCancelled();
  @override
  String toString() => 'Build cancelled.';
}

/// A build that finished, and where the file landed.
class OnDeviceBuild {
  final File file;

  /// The save document, kept so the app can audit or re-save it.
  final String xml;

  final Map<String, String> refIds;
  final List<String> warnings;

  /// The audit companion written next to the file, matching what the sidecar
  /// writes on the desktop so the two routes produce the same artefacts.
  final File manifest;

  /// The generator's own record of what it wrote - device entries with the
  /// ports each planned interface landed on, the layout actually used, the
  /// planned vs built counts. Null for the legacy seed route, which does not
  /// resolve ports. Shape matches `/pkt/generate`'s `report` so the chat's
  /// verification step treats both routes alike.
  final Map<String, dynamic>? report;

  const OnDeviceBuild({
    required this.file,
    required this.xml,
    required this.refIds,
    required this.warnings,
    required this.manifest,
    this.report,
  });
}

/// Why an on-device build could not run.
enum OnDeviceFailure {
  /// No seed save has been imported yet.
  noSeed,

  /// The seed is not a Packet Tracer save this codec can read.
  unreadableSeed,

  /// The seed has no devices to clone.
  emptySeed,
}

class OnDeviceBuildError implements Exception {
  final OnDeviceFailure reason;
  final String message;
  const OnDeviceBuildError(this.reason, this.message);
  @override
  String toString() => message;
}

/// Builds .pkt files on the device from a seed save.
class OnDevicePktBuilder {
  const OnDevicePktBuilder._();

  static Isolate? _compileIsolate;
  static Completer<Map<String, dynamic>>? _compileResult;

  /// Stop the active CPU compilation. The build checks the cancellation flag
  /// again before it writes a file, so a cancelled build never leaves a
  /// partial result behind.
  static void cancelActiveBuild() {
    final result = _compileResult;
    if (result == null || result.isCompleted) return;
    _compileIsolate?.kill(priority: Isolate.immediate);
    _compileIsolate = null;
    result.completeError(const OnDeviceBuildCancelled());
  }

  static void _throwIfCancelled(bool Function()? isCancelled) {
    if (isCancelled?.call() ?? false) {
      throw const OnDeviceBuildCancelled();
    }
  }

  // One bounded, process-local checkpoint of a fully completed compiler stage.
  // It never represents a saved file and is never serialized to disk.
  static ({
    PktTemplateLibrary library,
    String input,
    Map<String, dynamic> response,
  })?
  _compileCheckpoint;

  static Future<Map<String, dynamic>> _compileInIsolate(
    Map<String, dynamic> request,
  ) async {
    if (_compileResult != null) {
      throw StateError('A Packet Tracer build is already compiling.');
    }
    final receive = ReceivePort();
    final result = Completer<Map<String, dynamic>>();
    _compileResult = result;
    receive.listen((message) {
      if (result.isCompleted) return;
      if (message is List && message.isNotEmpty) {
        result.completeError(StateError('${message.first}'));
        return;
      }
      if (message is! Map) return;
      final response = Map<String, dynamic>.from(message);
      final error = response.remove('error');
      if (error != null) {
        result.completeError(StateError('$error'));
      } else {
        result.complete(response);
      }
    });
    try {
      final isolate = await Isolate.spawn<List<dynamic>>(
        _compileWorker,
        <dynamic>[request, receive.sendPort],
        onError: receive.sendPort,
        errorsAreFatal: true,
      );
      if (result.isCompleted) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _compileIsolate = isolate;
      }
      return await result.future;
    } finally {
      receive.close();
      _compileIsolate = null;
      if (identical(_compileResult, result)) _compileResult = null;
    }
  }

  /// Where the imported seed lives inside [appDir].
  ///
  /// One fixed name, so re-importing replaces the previous seed rather than
  /// accumulating them - and so a rebuild after an app restart finds it
  /// without asking again.
  static File seedFileIn(Directory appDir) =>
      File('${appDir.path}${Platform.pathSeparator}netbuilder-seed.pkt');

  /// Where built labs are written inside [appDir] when the caller names no
  /// folder of its own.
  ///
  /// The app's own documents directory, which on Android is app-private and
  /// needs no runtime permission - but which is also somewhere the user cannot
  /// browse. It is a working fallback, not a destination: callers that know of
  /// a folder the user chose should pass [buildFromPlan]'s `outDir` instead.
  static Directory outDirIn(Directory appDir) =>
      Directory('${appDir.path}${Platform.pathSeparator}pkt');

  /// The seed already imported into [appDir], or null if there is none.
  ///
  /// A seed that has gone unreadable is treated as no seed: carrying on with
  /// a half-understood save would build labs from templates the app cannot
  /// actually describe.
  static SeedLibrary? loadSeed(Directory appDir) {
    final file = seedFileIn(appDir);
    if (!file.existsSync()) return null;
    try {
      final library = importSeed(file);
      if (library.isEmpty) return null;
      return library;
    } on OnDeviceBuildError {
      return null;
    }
  }

  /// Copy a user-picked save into [appDir] as the seed, and report what it
  /// can supply.
  static SeedLibrary installSeed(File picked, Directory appDir) {
    final library = importSeed(picked);
    final target = seedFileIn(appDir);
    if (!appDir.existsSync()) appDir.createSync(recursive: true);
    picked.copySync(target.path);
    return library;
  }

  /// Read a seed save and report what it can supply.
  ///
  /// The user does this once. It is the step that replaces the whole template
  /// library on a machine that cannot run the extractor.
  static SeedLibrary importSeed(File seedFile) {
    if (!seedFile.existsSync()) {
      throw OnDeviceBuildError(
        OnDeviceFailure.unreadableSeed,
        'No seed file at ${seedFile.path}.',
      );
    }
    final bytes = seedFile.readAsBytesSync();
    late SeedLibrary library;
    try {
      library = SeedLibrary.fromPkt(bytes);
    } on PktFormatError catch (e) {
      throw OnDeviceBuildError(
        OnDeviceFailure.unreadableSeed,
        'That file is not a Packet Tracer save this app can read: $e',
      );
    }
    if (library.isEmpty) {
      throw const OnDeviceBuildError(
        OnDeviceFailure.emptySeed,
        'That save contains no devices, so there is nothing to build from. '
        'Import a save that has at least one router or switch in it.',
      );
    }
    return library;
  }

  /// Turn an intent into device and link specs laid out on a grid.
  ///
  /// The grid is not decoration: Packet Tracer stacks devices at the same
  /// coordinates and the result looks like a pile, which is unreadable.
  static ({List<PktDeviceSpec> devices, List<PktLinkSpec> links}) specsFor(
    NetworkIntent intent, {
    double originX = 240,
    double originY = 200,
    double gapX = 200,
    double gapY = 140,
  }) {
    final devices = <PktDeviceSpec>[];
    if (intent.nodes.any((node) => node.variantKey != null)) {
      throw const PktBuildFailure(
        'The legacy seed builder cannot honor a pinned variant. Use the bundled template builder; no fallback was made.',
      );
    }
    for (var i = 0; i < intent.nodes.length; i++) {
      final node = intent.nodes[i];
      final column = i % 4;
      final row = i ~/ 4;
      devices.add(
        PktDeviceSpec(
          name: node.name,
          type: node.type,
          model: _modelFor(node.model),
          x: originX + column * gapX,
          y: originY + row * gapY,
        ),
      );
    }
    final byName = {for (final d in devices) d.name: d};
    final links = <PktLinkSpec>[];
    for (final link in intent.links) {
      final a = byName[link.a];
      final b = byName[link.b];
      if (a == null || b == null) continue;
      links.add(
        PktLinkSpec(
          fromDevice: a.name,
          // Packet Tracer's port names are per-model; FastEthernet0 is the
          // one every model in the seed library actually has.
          fromPort: link.aIf.isEmpty ? 'FastEthernet0' : link.aIf,
          toDevice: b.name,
          toPort: link.bIf.isEmpty ? 'FastEthernet0' : link.bIf,
          type: link.cable?.toLowerCase().contains('serial') ?? false
              ? 'eSerial'
              : 'eCopperCross',
          dceAtFrom: (link.dce ?? '').trim().isNotEmpty,
        ),
      );
    }
    return (devices: devices, links: links);
  }

  /// Build a .pkt from [intent] using [seed] and write it into [outDir].
  ///
  /// Returns null when the intent has no devices at all - there is nothing to
  /// build, and inventing a lab here is exactly the failure this whole path
  /// exists to avoid.
  static OnDeviceBuild? build({
    required NetworkIntent intent,
    required SeedLibrary seed,
    required Directory outDir,
    String filename = 'lab.pkt',
  }) {
    if (intent.nodes.isEmpty) return null;
    final planned = specsFor(intent);
    final result = PktBuilder.build(
      seed: seed,
      devices: planned.devices,
      links: planned.links,
    );
    if (!outDir.existsSync()) outDir.createSync(recursive: true);
    final file = File('${outDir.path}${Platform.pathSeparator}$filename');
    file.writeAsBytesSync(result.bytes, flush: true);

    // The manifest is what tells a generated file apart from a real
    // Packet Tracer save, so it must be written wherever the file is.
    final manifest = File('${file.path}.netbuilder.json');
    manifest.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'generator': 'on-device',
        'source': 'dart',
        'file': file.uri.pathSegments.last,
        'devices': result.refIds.length,
        'links': planned.links.length,
        'refIds': result.refIds,
        'warnings': result.warnings,
      }),
      flush: true,
    );

    return OnDeviceBuild(
      file: file,
      xml: result.xml,
      refIds: result.refIds,
      warnings: result.warnings,
      manifest: manifest,
    );
  }

  /// Compile [plan] - exactly what `PacketTracerAdapter.autopilotPlan`
  /// produces - into a .pkt using the bundled template library, and write it
  /// into this device's output directory.
  ///
  /// This is the phone's full-parity route: the same variant selection, port
  /// resolution, running configs, end-device IP settings, server Services
  /// panels and physical-workspace rebuild the PC engine does, ported to
  /// Dart in [pkt_engine_builder.dart]. Returns null when the plan carries
  /// no devices at all.
  static Future<OnDeviceBuild?> buildFromPlan({
    required Map<String, dynamic> plan,
    required Future<Directory> Function() appDir,
    String filename = 'lab.pkt',
    String project = '',

    /// Where to write the finished lab, when the caller knows of a folder the
    /// user can browse. Falls back to [appDir]'s private `pkt` directory -
    /// which on Android is somewhere no file manager can see.
    Future<Directory> Function()? outDir,
    void Function(String stage, double? progress)? onProgress,
    bool Function()? isCancelled,
    bool allowIncomplete = true,
  }) async {
    var planned = 0;
    for (final step in (plan['steps'] as List?) ?? const <dynamic>[]) {
      if (step is Map && step['action'] == 'create_nodes') {
        planned = ((step['nodes'] as List?) ?? const []).length;
      }
    }
    if (planned == 0) return null;
    // Everything above runs without touching the platform: a plan with no
    // devices is answered before any plugin call, and the library build is
    // pure Dart over bundled assets. The directory is resolved only when
    // there is a file to write into it.
    _throwIfCancelled(isCancelled);
    onProgress?.call('Loading Packet Tracer device library', 0.08);
    final library = await PktTemplateLibrary.loadBundled();
    _throwIfCancelled(isCancelled);
    final input = jsonEncode([project, plan]);
    final checkpoint = _compileCheckpoint;
    late final Map<String, dynamic> response;
    if (checkpoint != null &&
        identical(checkpoint.library, library) &&
        checkpoint.input == input) {
      onProgress?.call(
        'Reusing completed compilation; rechecking export',
        0.90,
      );
      response = checkpoint.response;
    } else {
      _compileCheckpoint = null;
      onProgress?.call('Compiling devices, cables, and configurations', null);
      final neededFiles = _neededTemplateFiles(library, plan);
      final librarySnapshot = await library.prepareSnapshot(
        onlyFiles: neededFiles,
      );
      _throwIfCancelled(isCancelled);
      response = await _compileInIsolate({
        'plan': plan,
        'project': project,
        'library': librarySnapshot,
      });
      // A transferable can only be materialized once. Keep reusable bytes
      // only after the worker returns a complete response.
      final raw = response['bytes'];
      if (raw is TransferableTypedData) {
        response['bytes'] = raw.materialize().asUint8List();
      }
      final bytes = response['bytes'];
      final xml = response['xml'];
      if (response['complete'] != false &&
          response['status'] != 'EXPORT_INCOMPLETE' &&
          bytes is Uint8List &&
          xml is String &&
          bytes.length + (xml.length + input.length) * 2 <= 8 * 1024 * 1024) {
        _compileCheckpoint = (
          library: library,
          input: input,
          response: response,
        );
      }
    }
    _throwIfCancelled(isCancelled);
    onProgress?.call('Writing the .pkt and build report', 0.92);
    List<Map<String, dynamic>> mapList(Object? raw) => [
      for (final item in (raw as List?) ?? const <dynamic>[])
        Map<String, dynamic>.from(item as Map),
    ];

    final built = PktEngineBuild(
      xml: '${response['xml']}',
      version: '${response['version']}',
      project: '${response['project']}',
      refIds: Map<String, int>.from(response['refIds'] as Map),
      devices: mapList(response['devices']),
      links: mapList(response['links']),
      warnings: List<String>.from(response['warnings'] as List),
      deviceCount: response['deviceCount'] as int,
      linkCount: response['linkCount'] as int,
      plannedDevices: response['plannedDevices'] as int,
      plannedLinks: response['plannedLinks'] as int,
      status: '${response['status'] ?? 'VALID'}',
      complete: response['complete'] != false,
      missingDevices: mapList(response['missingDevices']),
      missingLinks: mapList(response['missingLinks']),
      modelSubstitutions: mapList(response['modelSubstitutions']),
      interfaceRemappings: mapList(response['interfaceRemappings']),
      layout: Map<String, dynamic>.from(response['layout'] as Map),
    );
    if (!allowIncomplete && built.status == 'EXPORT_INCOMPLETE') {
      final missingDeviceNames = built.missingDevices
          .map((e) => '${e['name'] ?? ''}'.trim())
          .where((n) => n.isNotEmpty)
          .join(', ');
      final missingLinkPairs = built.missingLinks
          .map((e) => '${e['a'] ?? ''}-${e['b'] ?? ''}'.trim())
          .where((n) => n.isNotEmpty && n != '-')
          .join('; ');
      throw PktBuildFailure(
        'export incomplete: '
        '${built.deviceCount}/${built.plannedDevices} devices and '
        '${built.linkCount}/${built.plannedLinks} links could be built; '
        'missing devices: ${missingDeviceNames.isEmpty ? 'none' : missingDeviceNames}; '
        'missing links: ${missingLinkPairs.isEmpty ? 'none' : missingLinkPairs}. '
        'No file was written.',
      );
    }
    final rawBytes = response['bytes'];
    final bytes = rawBytes is TransferableTypedData
        ? rawBytes.materialize().asUint8List()
        : Uint8List.fromList(rawBytes as List<int>);
    _throwIfCancelled(isCancelled);
    final out = outDir == null ? outDirIn(await appDir()) : await outDir();
    if (!await out.exists()) await out.create(recursive: true);
    final file = File('${out.path}${Platform.pathSeparator}$filename');
    // Atomic write, the way the sidecar does it: a torn file must never be
    // mistaken for a save. Verify the written bytes on disk before renaming.
    final tmp = File('${file.path}.tmp');
    late final Map<String, dynamic> verification;
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      _throwIfCancelled(isCancelled);
      verification = _verifyWrittenPkt(await tmp.readAsBytes(), built);
      if (verification['ok'] != true) {
        throw PktBuildFailure(
          'export verification failed: the written file does not match the '
          'build report ($verification). No file was kept.',
        );
      }
      _throwIfCancelled(isCancelled);
      await tmp.rename(file.path);
    } catch (_) {
      if (await tmp.exists()) await tmp.delete();
      rethrow;
    }

    final refIds = {for (final e in built.refIds.entries) e.key: '${e.value}'};
    // The manifest is what tells a generated file apart from a real
    // Packet Tracer save, so it must be written wherever the file is.
    final manifest = File('${file.path}.netbuilder.json');
    try {
      _throwIfCancelled(isCancelled);
      manifest.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'generator': 'on-device',
          'source': 'dart-template-library',
          'file': file.uri.pathSegments.last,
          'devices': built.deviceCount,
          'links': built.linkCount,
          'plannedDevices': built.plannedDevices,
          'plannedLinks': built.plannedLinks,
          'status': built.status,
          'complete': built.complete,
          'missingDevices': built.missingDevices,
          'missingLinks': built.missingLinks,
          'modelSubstitutions': built.modelSubstitutions,
          'interfaceRemappings': built.interfaceRemappings,
          'verification': verification,
          'refIds': refIds,
          'warnings': built.warnings,
        }),
        flush: true,
      );
      _throwIfCancelled(isCancelled);
    } catch (_) {
      if (await manifest.exists()) await manifest.delete();
      if (await file.exists()) await file.delete();
      rethrow;
    }

    if (identical(_compileCheckpoint?.response, response)) {
      _compileCheckpoint = null;
    }
    return OnDeviceBuild(
      file: file,
      xml: built.xml,
      refIds: refIds,
      warnings: built.warnings,
      manifest: manifest,
      report: {
        'path': file.path,
        'name': file.uri.pathSegments.last,
        'version': built.version,
        'deviceCount': built.deviceCount,
        'linkCount': built.linkCount,
        'plannedDevices': built.plannedDevices,
        'plannedLinks': built.plannedLinks,
        'status': built.status,
        'complete': built.complete,
        'missingDevices': built.missingDevices,
        'missingLinks': built.missingLinks,
        'modelSubstitutions': built.modelSubstitutions,
        'interfaceRemappings': built.interfaceRemappings,
        'verification': verification,
        'devices': built.devices,
        'links': built.links,
        'warnings': built.warnings,
        'layout': built.layout,
        'generator': 'on-device',
      },
    );
  }

  static Map<String, dynamic> _verifyWrittenPkt(
    Uint8List savedBytes,
    PktEngineBuild built,
  ) {
    final readback = utf8.decode(decryptPkt(savedBytes), allowMalformed: true);
    final diskDevices = RegExp(r'<DEVICE>').allMatches(readback).length;
    final diskLinks = RegExp(r'<LINK>').allMatches(readback).length;
    final diskNames = <String>{};
    for (final block in SeedLibrary.deviceBlocksOf(readback)) {
      final match = RegExp(
        r'<NAME translate="true">([^<]*)</NAME>',
      ).firstMatch(block);
      if (match != null) {
        diskNames.add(match.group(1)!.trim());
      }
    }
    final expectedNames = <String>{
      for (final entry in built.devices)
        if ('${entry['name'] ?? ''}'.isNotEmpty) '${entry['name']}',
    };
    final missingNames = expectedNames.difference(diskNames).toList()..sort();
    final deviceCountMatches = diskDevices == built.deviceCount;
    final linkCountMatches = diskLinks == built.linkCount;
    return {
      'deviceCountOnDisk': diskDevices,
      'linkCountOnDisk': diskLinks,
      'deviceCountMatches': deviceCountMatches,
      'linkCountMatches': linkCountMatches,
      'missingNamesOnDisk': missingNames,
      'ok': deviceCountMatches && linkCountMatches && missingNames.isEmpty,
    };
  }

  /// [audit] on a background isolate. Decrypting and parsing a save is linear
  /// in device count, so running it on the UI isolate janks the screen for a
  /// full-size lab. Same result, off the UI thread.
  static Future<PktAudit> auditInBackground(Uint8List bytes) =>
      Isolate.run(() => audit(bytes));

  /// True when two devices sit in the same layer-2 segment: a cable joins
  /// them, or a chain of switches, hubs or access points does.
  ///
  /// Routers, firewalls and hosts end a segment, so the walk stops at them.
  /// That is what keeps two unrelated LANs reusing the same private address
  /// from being reported as a duplicate.
  static bool _sameSegment(
    List<Map<String, dynamic>> links,
    Map<String, String> kinds,
    String a,
    String b,
  ) {
    if (a == b) return true;
    final seen = <String>{a};
    final queue = <String>[a];
    while (queue.isNotEmpty) {
      final at = queue.removeLast();
      for (final link in links) {
        final left = '${link['a'] ?? ''}'.trim();
        final right = '${link['b'] ?? ''}'.trim();
        final other = left == at
            ? right
            : right == at
            ? left
            : '';
        if (other.isEmpty) continue;
        if (other == b) return true;
        final kind = kinds[other] ?? '';
        final layerTwo =
            kind.contains('switch') ||
            kind.contains('hub') ||
            kind.contains('bridge') ||
            kind.contains('repeater') ||
            kind.contains('accesspoint');
        if (layerTwo && seen.add(other)) queue.add(other);
      }
    }
    return false;
  }

  /// [auditReport] on a background isolate; see [auditInBackground].
  static Future<Map<String, dynamic>> auditReportInBackground(
    Uint8List bytes, {
    String path = '',
    String project = '',
    bool includeConfigs = false,
  }) => Isolate.run(
    () => auditReport(
      bytes,
      path: path,
      project: project,
      includeConfigs: includeConfigs,
    ),
  );

  /// Read a built file back and describe it, using the same audit the
  /// verification step needs on either platform.
  static PktAudit audit(Uint8List bytes) {
    final xml = String.fromCharCodes(decryptPkt(bytes));
    final lib = SeedLibrary.fromXml(xml);
    final names = <String>[
      for (final m in RegExp(
        r'<NAME translate="true">([^<]*)</NAME>',
      ).allMatches(xml))
        m.group(1)!,
    ];
    return PktAudit(
      devices: lib.devices.length,
      kinds: lib.kinds,
      links: RegExp(r'<LINK>').allMatches(xml).length,
      names: names,
    );
  }

  /// Read a .pkt back and describe it the way the engine's `/pkt/audit`
  /// does, so the chat's plan-vs-file verification runs without a special
  /// case for on-device builds. Only `devices` (name/type/model per entry)
  /// is load-bearing for that check; the rest is the honest report the chat
  /// message shows.
  static Map<String, dynamic> auditReport(
    Uint8List bytes, {
    String path = '',
    String project = '',

    /// Carry each device's saved running config as text. Off by default so a
    /// chat audit payload does not grow; the file grader asks for it because
    /// an interface's trunk/access lines are the evidence it grades.
    bool includeConfigs = false,
  }) {
    final savedBytes = Uint8List.fromList(bytes);
    final doc = utf8.decode(decryptPkt(savedBytes));
    final blocks = SeedLibrary.deviceBlocksOf(doc).toList();
    var inventoryComplete =
        RegExp(r'<PACKETTRACER5(?:\s[^>]*)?>').hasMatch(doc) &&
        doc.contains('</PACKETTRACER5>') &&
        RegExp(r'<DEVICE(?:\s[^>]*)?>').allMatches(doc).length ==
            blocks.length &&
        RegExp(r'</DEVICE\s*>').allMatches(doc).length == blocks.length;
    final devices = <Map<String, dynamic>>[];
    final refNames = <String, String>{};
    final servicesEnabled = <String>[];
    final configsByDevice = <String, String>{};
    final blocksByDevice = <String, String>{};
    for (final block in blocks) {
      final device = SeedLibrary.deviceFromBlock(block);
      if (device == null) {
        inventoryComplete = false;
        continue;
      }
      final ref = RegExp(
        r'<SAVE_REF_ID>save-ref-id:([^<]+)</SAVE_REF_ID>',
      ).firstMatch(block)?.group(1);
      if (ref != null) refNames[ref] = device.name;
      final configMatch = RegExp(
        r'<RUNNINGCONFIG(?:\s[^>]*)?>.*?</RUNNINGCONFIG>',
        dotAll: true,
      ).firstMatch(block);
      final configText = _configLinesOf(configMatch?.group(0) ?? '');
      configsByDevice[device.name] = configText;
      blocksByDevice[device.name] = block;
      // A template's `<RUNNINGCONFIG/>` is an observed EMPTY config, not a
      // missing one; the difference decides whether a rubric may say a
      // setting is absent or must say it could not be checked.
      final configObserved =
          configMatch != null || RegExp(r'<RUNNINGCONFIG\s*/>').hasMatch(block);
      final configLines = configText.isEmpty
          ? 0
          : configText.split('\n').length;
      final states = _observedServiceStates(block);
      final enabled = states.entries
          .where((entry) => entry.value == true)
          .map((entry) => entry.key)
          .toList();
      servicesEnabled.addAll(enabled.map((s) => '${device.name}:$s'));
      final interfaces = _savedInterfaces(block, configMatch?.group(0) ?? '');
      final position = _savedPosition(block);
      devices.add({
        'name': device.name,
        'type': device.type,
        'model': device.model,
        'interfaces': interfaces,
        'interfacesComplete':
            interfaces.isNotEmpty &&
            interfaces.every((row) => '${row['name'] ?? ''}'.isNotEmpty),
        'config_lines': configLines,
        'configObserved': configObserved,
        if (configObserved && device.type.toLowerCase().contains('router'))
          'routerVlanInterfaces': LabConfig.parse(
            configText,
            mergeInterfaceStanzas: true,
          ).routerVlanInterfaces,
        if (includeConfigs) 'config': configText,
        'vlans': _vlanIdsOf(block),
        'dhcpPools': _dhcpPoolsOf(block, configText),
        'routes': _routesOf(configText),
        'switchports': _switchportsOf(configText),
        'findings': <String>[],
        'services': enabled,
        'serviceStates': states,
        'position': ?position,
        'probes': <String>[],
        'ipcfg': _ipConfigOf(configMatch?.group(0) ?? ''),
      });
    }
    final links = <Map<String, dynamic>>[];
    final linkBlockRe = RegExp(r'<LINK>.*?</LINK>', dotAll: true);
    for (final match in linkBlockRe.allMatches(doc)) {
      final block = match.group(0)!;
      final fromRef = RegExp(
        r'<FROM>save-ref-id:([^<]+)</FROM>',
      ).firstMatch(block)?.group(1);
      final toRef = RegExp(
        r'<TO>save-ref-id:([^<]+)</TO>',
      ).firstMatch(block)?.group(1);
      final typeTags = RegExp(
        r'<TYPE>([^<]*)</TYPE>',
      ).allMatches(block).map((m) => m.group(1)!).toList();
      links.add({
        'a': refNames[fromRef ?? ''] ?? (fromRef ?? ''),
        'aIf': firstPortAfter(block, '<FROM>'),
        'b': refNames[toRef ?? ''] ?? (toRef ?? ''),
        'bIf': firstPortAfter(block, '<TO>'),
        'medium': typeTags.isNotEmpty ? typeTags.first : '',
        'cable': typeTags.length > 1 ? typeTags.last : '',
      });
    }
    _backfillLinkedPortNames(devices, links);
    final findingRows = <Map<String, dynamic>>[
      ..._semanticFindingRows(devices, links),
    ];
    final seenIds = <String>{
      for (final row in findingRows) '${row['id'] ?? ''}',
    };
    for (final row in PktOfflineDiagnostics.analyze(
      devices: devices,
      links: links,
      configsByDevice: configsByDevice,
      blocksByDevice: blocksByDevice,
    )) {
      final id = '${row['id'] ?? ''}';
      if (id.isNotEmpty && !seenIds.add(id)) continue;
      findingRows.add(row);
    }
    final findings = <String>[
      for (final row in findingRows) '${row['kind']}: ${row['text']}',
    ];
    inventoryComplete =
        inventoryComplete &&
        RegExp(r'<LINK(?:\s[^>]*)?>').allMatches(doc).length == links.length &&
        RegExp(r'</LINK\s*>').allMatches(doc).length == links.length;
    final versionMatch = RegExp(
      r'<VERSION\s*>([^<]*)</VERSION\s*>',
    ).firstMatch(doc);
    final rootMatch = RegExp(
      r'<([A-Za-z][A-Za-z0-9_]*)(?:\s[^>]*)?>',
    ).firstMatch(doc);
    final versionTag = versionMatch?.group(1)?.trim() ?? '';
    final devicesWithConfig = devices
        .where((device) => device['configObserved'] == true)
        .length;
    return {
      'mode': 'on-device',
      'inventoryComplete': inventoryComplete,
      // The save's own <VERSION>, kept separate from the app/engine version.
      // Empty means the file carried no version metadata, not "9.0".
      'packetTracerVersion': versionTag,
      'formatRoot': rootMatch?.group(1) ?? '',
      'devicesWithConfig': devicesWithConfig,
      // Hash the exact input buffer decrypted above, not a later path read.
      'artifactHash': sha256.convert(savedBytes).toString(),
      'hashBinding': 'saved-bytes-v1',
      'generated': DateTime.now().toUtc().toIso8601String(),
      'path': path,
      'project': project,
      'devices': devices,
      'linkCount': links.length,
      'links': links,
      'findings': findings,
      // Structured beside the strings: the chat needs the device, kind and
      // severity, and a /32 duplicate is information rather than a fault.
      'findingRows': findingRows,
      'summary': {
        'devices': devices.length,
        'device_count': devices.length,
        'links': links.length,
        'servicesEnabled': servicesEnabled.length,
        'findings': findings.length,
        'high': findingRows.where((row) => row['severity'] == 'high').length,
      },
      'note': 'audited on this device by the same codec that wrote it',
    };
  }

  /// The addresses this device's own config block declares, as CIDRs.
  ///
  /// The audit used to report `'ipcfg': {}` for every device, which meant the
  /// file carried no addressing at all and no duplicate address could ever be
  /// detected - the check reported clean because it had nothing to look at.
  /// Reading the address lines out of the same block the codec just wrote is
  /// what makes the duplicate-address finding possible.
  /// The saved running config as text, one `<LINE>` per row.
  ///
  /// Packet Tracer stores a device's config as a list of lines, not as one
  /// string; every reader of an interface block needs them in command order,
  /// so the join happens once here. Entities are decoded because a description
  /// or banner containing `&lt;` must not confuse a parser.
  static String _configLinesOf(String config) {
    final lines = <String>[];
    for (final match in RegExp(
      r'<LINE(?:\s[^>]*)?>(.*?)</LINE>',
      dotAll: true,
    ).allMatches(config)) {
      lines.add(
        match
            .group(1)!
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&amp;', '&')
            .trim(),
      );
    }
    return lines.join('\n');
  }

  /// VLAN ids the device carries explicitly: the save's VLAN database
  /// (`<VLAN><ID>10</ID></VLAN>`) and any `vlan 10` line in its config.
  ///
  /// A VLAN that only appears as a port's access VLAN is NOT listed here - it
  /// is observed on that port instead, which is the stronger evidence.
  static List<int> _vlanIdsOf(String block) {
    final ids = <int>{};
    for (final match in RegExp(
      r'<VLAN(?:\s[^>]*)?>\s*<ID>(\d+)</ID>',
      dotAll: true,
    ).allMatches(block)) {
      final id = int.tryParse(match.group(1)!);
      if (id != null && id >= 1 && id <= 4094) ids.add(id);
    }
    for (final match in RegExp(
      r'<LINE(?:\s[^>]*)?>\s*vlan\s+(\d+)\s*</LINE>',
      dotAll: true,
      caseSensitive: false,
    ).allMatches(block)) {
      final id = int.tryParse(match.group(1)!);
      if (id != null && id >= 1 && id <= 4094) ids.add(id);
    }
    final sorted = ids.toList()..sort();
    return sorted;
  }

  /// DHCP pools a save really carries, from the server panel and from an IOS
  /// `ip dhcp pool` block. Both are reported because an IPv4 lab may put the
  /// pool on a server or on the router, and the grader must accept either.
  static List<Map<String, dynamic>> _dhcpPoolsOf(String block, String config) {
    final pools = <Map<String, dynamic>>[];
    bool? flag(String? value) => switch (value?.trim().toLowerCase()) {
      '1' || 'true' => true,
      '0' || 'false' => false,
      _ => null,
    };
    for (final server in RegExp(
      r'<DHCP_SERVER(?:\s[^>]*)?>(.*?)</DHCP_SERVER>',
      dotAll: true,
    ).allMatches(block)) {
      final panel = server.group(1)!;
      final enabled = flag(_savedTag(panel, 'ENABLED'));
      for (final row in RegExp(
        r'<POOL(?:\s[^>]*)?>(.*?)</POOL>',
        dotAll: true,
      ).allMatches(panel)) {
        final pool = row.group(1)!;
        pools.add({
          'name': _savedTag(pool, 'NAME') ?? '',
          'network': _savedTag(pool, 'NETWORK') ?? '',
          'mask': _savedTag(pool, 'MASK') ?? '',
          'gateway': _savedTag(pool, 'DEFAULT_ROUTER') ?? '',
          'startIp': _savedTag(pool, 'START_IP') ?? '',
          'endIp': _savedTag(pool, 'END_IP') ?? '',
          'source': 'server-panel',
          'enabled': ?enabled,
        });
      }
    }
    // IOS DHCP pools live only in the config text.
    Map<String, dynamic>? current;
    for (final raw in config.split('\n')) {
      final line = raw.trim();
      final start = RegExp(
        r'^ip dhcp pool\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (start != null) {
        if (current != null) pools.add(current);
        current = {
          'name': start.group(1)!.trim(),
          'network': '',
          'mask': '',
          'gateway': '',
          'startIp': '',
          'endIp': '',
          'source': 'router-config',
          'enabled': true,
        };
        continue;
      }
      if (current == null) continue;
      final network = RegExp(
        r'^network\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})',
        caseSensitive: false,
      ).firstMatch(line);
      if (network != null) {
        current['network'] = network.group(1)!;
        current['mask'] = network.group(2)!;
        continue;
      }
      final gateway = RegExp(
        r'^default-router\s+(\d{1,3}(?:\.\d{1,3}){3})',
        caseSensitive: false,
      ).firstMatch(line);
      if (gateway != null) {
        current['gateway'] = gateway.group(1)!;
        continue;
      }
      if (RegExp(
        r'^(?:interface|router|line|ip dhcp excluded-address)\b',
        caseSensitive: false,
      ).hasMatch(line)) {
        pools.add(current);
        current = null;
      }
    }
    if (current != null) pools.add(current);
    return pools;
  }

  static Map<String, dynamic> _ipConfigOf(String config) {
    final found = <String>[];
    for (final m in RegExp(
      r'ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})',
      caseSensitive: false,
    ).allMatches(config)) {
      // Configs store dotted masks (Packet Tracer replays `ip address A B`),
      // so the prefix is derived from the mask. prefixFromMask counts the
      // contiguous 1-bits, which covers every mask /0 through /32; the old
      // table here only knew /16, /24 and /32, so a lab subnetted the way
      // labs actually are - /25 to /30 - had its addresses vanish from this
      // audit and two interfaces could share one without a finding. A mask
      // with no prefix form (discontiguous, e.g. 255.0.255.0) is left out
      // rather than reported with an invented one.
      final prefix = NetworkMath.prefixFromMask(m.group(2)!);
      if (prefix == null) continue;
      final cidr = '${m.group(1)!}/$prefix';
      if (!found.contains(cidr)) found.add(cidr);
    }
    return <String, dynamic>{'addresses': found};
  }

  /// The defect CLASSES this file carries, in the same words the repair pass
  /// uses, so a finding from the builder and a finding from the repair pass
  /// can be compared rather than translated.
  ///
  /// Structured, not just sentences: the chat ranks and explains a finding by
  /// its device, kind and severity, and a plain string left it nothing to
  /// rank. [auditReport] still exposes the old `kind: text` strings beside
  /// these rows, so every existing reader keeps working.
  static List<Map<String, dynamic>> _semanticFindingRows(
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> links,
  ) {
    final rows = <Map<String, dynamic>>[];
    final kinds = {
      for (final d in devices)
        '${d['name']}'.trim(): '${d['type']}'.toLowerCase(),
    };

    // Duplicate interface address: two devices claiming one address. A /32 on
    // both is reported as information, not a fault: lab saves reuse
    // loopback-style /32s (router IDs, a simulated "internet" on two border
    // routers), and calling that a high-severity defect made a correct lab
    // look broken.
    final claimed = <String, Map<String, String>>{};
    for (final d in devices) {
      final cfg = d['ipcfg'];
      final addrs = cfg is Map ? cfg['addresses'] : null;
      if (addrs is! List) continue;
      final name = '${d['name']}';
      for (final a in addrs) {
        final cidr = '$a'.trim();
        final ip = cidr.split('/').first.trim();
        if (ip.isEmpty) continue;
        final first = claimed[ip];
        if (first == null) {
          claimed[ip] = {'device': name, 'cidr': cidr};
          continue;
        }
        if (first['device'] == name) continue;
        // An address only collides with another if both interfaces sit in
        // the same broadcast domain. Two firewalls that each keep the factory
        // 192.168.1.1 on opposite sides of a router do not collide, and
        // reporting them made a correct introductory lab look broken.
        if (!_sameSegment(links, kinds, first['device']!, name)) continue;
        final hostRoutes =
            cidr.endsWith('/32') && '${first['cidr']}'.endsWith('/32');
        rows.add({
          'id': 'duplicate_interface_address:$ip',
          'kind': 'duplicate_interface_address',
          'device': name,
          'severity': hostRoutes ? 'info' : 'high',
          'text': hostRoutes
              ? '$cidr is configured on both ${first['device']} and $name '
                    'as a /32 host route. Labs often reuse a /32 for a router '
                    'id or a simulated internet address - confirm both are '
                    'meant to be there'
              : '$ip is claimed by both ${first['device']} and $name',
          'fix_cli': const <String>[],
          'evidence': {
            'address': ip,
            'cidr': cidr,
            'devices': ['${first['device']}', name],
          },
        });
      }
    }

    // Uncabled device: present in the file, connected to nothing. A device
    // with no data ports of its own (a power distribution strip, a cloud) or
    // with wireless ports only is not miscabled - it was never meant to take
    // a cable - so it is not reported.
    final cabled = <String>{};
    for (final l in links) {
      for (final end in ['a', 'b']) {
        final name = '${l[end] ?? ''}'.trim();
        if (name.isNotEmpty) cabled.add(name);
      }
    }
    for (final d in devices) {
      final name = '${d['name']}'.trim();
      if (name.isEmpty || cabled.contains(name)) continue;
      final ports =
          (d['interfaces'] as List?)?.whereType<Map>().toList() ??
          const <Map>[];
      if (ports.isEmpty) continue;
      if (ports.every((row) => '${row['family'] ?? ''}' == 'wireless')) {
        continue;
      }
      rows.add({
        'id': 'uncabled_device:$name',
        'kind': 'uncabled_device',
        'device': name,
        'severity': 'high',
        'text': '$name is in the file but no cable ends on it',
        'fix_cli': const <String>[],
        'evidence': {
          'device': name,
          'type': '${d['type'] ?? ''}',
          'model': '${d['model'] ?? ''}',
        },
      });
    }
    return rows;
  }

  /// The `<PORT>` text directly after [marker] in a link block - the port
  /// the FROM or TO end is cabled on. Each end owns the port that follows
  /// its reference.
  static String firstPortAfter(String block, String marker) {
    final at = block.indexOf(marker);
    if (at < 0) return '';
    final match = RegExp(
      r'<PORT>([^<]*)</PORT>',
    ).firstMatch(block.substring(at));
    return match?.group(1) ?? '';
  }

  /// A tag that exists but is empty is observed empty; an absent tag is null.
  static String? _savedTag(String block, String tag) {
    final match = RegExp(
      '<$tag(?:\\s[^>]*)?>([^<]*)</$tag>',
      dotAll: true,
    ).firstMatch(block);
    if (match != null) {
      return match
          .group(1)!
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&amp;', '&')
          .trim();
    }
    return RegExp('<$tag(?:\\s[^>]*)?\\s*/>').hasMatch(block) ? '' : null;
  }

  static String _portFamily(String type) {
    final lower = type.toLowerCase();
    for (final family in [
      'gigabitethernet',
      'fastethernet',
      'ethernet',
      'serial',
      'fiber',
      'wireless',
    ]) {
      if (lower.contains(family)) return family;
    }
    return '';
  }

  /// Raw PORT state, not config IPs. Config names may identify ordered physical
  /// ports only when the entire family has a one-to-one correspondence. Do not
  /// fill unnamed host ports from the plan or conventional model defaults.
  static List<Map<String, dynamic>> _savedInterfaces(
    String block,
    String config,
  ) {
    final ports = <Map<String, dynamic>>[];
    for (final (start, end) in iterPortSpans(block)) {
      final port = block.substring(start, end);
      final type = _savedTag(port, 'TYPE');
      if (type == null) {
        continue; // a service's text PORT reference, not hardware
      }
      final ip = _savedTag(port, 'IP');
      final mask = _savedTag(port, 'SUBNET');
      final power = _savedTag(port, 'POWER');
      // A host set to Obtain-an-IP-address-automatically carries this flag;
      // an absent tag is unknown, never "static".
      final dhcp = _savedTag(port, 'PORT_DHCP_ENABLE')?.toLowerCase();
      ports.add({
        'name': _savedTag(port, 'NAME') ?? '',
        'family': _portFamily(type),
        'rawIndex': ports.length,
        'source': 'saved-port',
        'ip': ?ip,
        'mask': ?mask,
        'gateway': ?_savedTag(port, 'PORT_GATEWAY'),
        if (dhcp == 'true' || dhcp == 'false') 'dhcp': dhcp == 'true',
        'ipObserved': ip != null,
        'maskObserved': mask != null,
        'status': power == 'true'
            ? 'up'
            : power == 'false'
            ? 'administratively down'
            : 'unknown',
      });
    }
    final configIfaces = _parseConfigInterfaces(config);
    final usedNames = <String>{
      for (final port in ports)
        if ('${port['name'] ?? ''}'.isNotEmpty) '${port['name']}',
    };

    // Pass 1: exact (ip, mask) match against saved IOS interface blocks.
    // Packet Tracer can save <RUNNINGCONFIG> interface sections in a
    // different order than hardware <PORT> elements, so zipping by position
    // swaps interfaces on multi-homed routers.
    for (final port in ports) {
      if ('${port['name'] ?? ''}'.isNotEmpty) continue;
      final portIp = '${port['ip'] ?? ''}'.trim();
      final portMask = '${port['mask'] ?? ''}'.trim();
      final portFamily = '${port['family'] ?? ''}';
      if (portIp.isEmpty || portIp == '0.0.0.0' || portMask.isEmpty) continue;
      final candidates = configIfaces
          .where(
            (cfg) =>
                !usedNames.contains(cfg.name) &&
                cfg.family.isNotEmpty &&
                (portFamily.isEmpty || cfg.family == portFamily) &&
                cfg.ip == portIp &&
                cfg.mask == portMask,
          )
          .toList();
      if (candidates.length == 1) {
        final matched = candidates.single;
        port['name'] = matched.name;
        port['nameSource'] = 'saved-config-ip';
        usedNames.add(matched.name);
      }
    }

    // Pass 2: natural slot/port order fallback per family when the remaining
    // unnamed ports match remaining unmapped config interfaces one-to-one.
    final remainingByFamily = <String, List<String>>{};
    for (final cfg in configIfaces) {
      if (usedNames.contains(cfg.name) || cfg.family.isEmpty) continue;
      (remainingByFamily[cfg.family] ??= []).add(cfg.name);
    }
    for (final entry in remainingByFamily.entries) {
      final siblings = ports
          .where(
            (port) =>
                port['family'] == entry.key && '${port['name'] ?? ''}'.isEmpty,
          )
          .toList();
      final sortedNames = entry.value.toSet().toList()..sort(_comparePortNames);
      if (siblings.length != sortedNames.length ||
          entry.value.toSet().length != entry.value.length) {
        continue;
      }
      for (var index = 0; index < siblings.length; index++) {
        siblings[index]['name'] = sortedNames[index];
        siblings[index]['nameSource'] = 'saved-config-family-order';
      }
    }
    return ports;
  }

  static List<({String name, String family, String ip, String mask})>
  _parseConfigInterfaces(String config) {
    final out = <({String name, String family, String ip, String mask})>[];
    String? currentName;
    String currentFamily = '';
    String currentIp = '';
    String currentMask = '';

    void flush() {
      final name = currentName;
      if (name != null && currentFamily.isNotEmpty) {
        out.add((
          name: name,
          family: currentFamily,
          ip: currentIp,
          mask: currentMask,
        ));
      }
      currentName = null;
      currentFamily = '';
      currentIp = '';
      currentMask = '';
    }

    for (final match in RegExp(
      r'<LINE(?:\s[^>]*)?>(.*?)</LINE>',
      dotAll: true,
    ).allMatches(config)) {
      final line = match.group(1)!.trim();
      final nameMatch = RegExp(
        r'^interface\s+(\S+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (nameMatch != null) {
        flush();
        final name = nameMatch.group(1)!;
        if (name.contains('.')) continue; // not another physical port
        final family = _portFamily(normalizePortName(name));
        if (family.isEmpty) continue;
        currentName = name;
        currentFamily = family;
        continue;
      }
      if (currentName == null) continue;
      if (line == '!' || line == 'exit' || line == 'end') {
        flush();
        continue;
      }
      final addrMatch = RegExp(
        r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (addrMatch != null) {
        currentIp = addrMatch.group(1)!;
        currentMask = addrMatch.group(2)!;
      }
    }
    flush();
    return out;
  }

  static int _comparePortNames(String a, String b) {
    final numsA = RegExp(
      r'\d+',
    ).allMatches(a).map((m) => int.parse(m.group(0)!)).toList();
    final numsB = RegExp(
      r'\d+',
    ).allMatches(b).map((m) => int.parse(m.group(0)!)).toList();
    final minLen = numsA.length < numsB.length ? numsA.length : numsB.length;
    for (var i = 0; i < minLen; i++) {
      final cmp = numsA[i].compareTo(numsB[i]);
      if (cmp != 0) return cmp;
    }
    final lenCmp = numsA.length.compareTo(numsB.length);
    if (lenCmp != 0) return lenCmp;
    return a.compareTo(b);
  }

  static void _backfillLinkedPortNames(
    List<Map<String, dynamic>> devices,
    List<Map<String, dynamic>> links,
  ) {
    final linkedPorts = <String, Set<String>>{};
    for (final link in links) {
      final a = '${link['a'] ?? ''}'.trim();
      final aIf = '${link['aIf'] ?? ''}'.trim();
      final b = '${link['b'] ?? ''}'.trim();
      final bIf = '${link['bIf'] ?? ''}'.trim();
      if (a.isNotEmpty && aIf.isNotEmpty) {
        (linkedPorts[a] ??= {}).add(aIf);
      }
      if (b.isNotEmpty && bIf.isNotEmpty) {
        (linkedPorts[b] ??= {}).add(bIf);
      }
    }
    for (final device in devices) {
      final name = '${device['name'] ?? ''}'.trim();
      final interfaces =
          (device['interfaces'] as List?)?.cast<Map<String, dynamic>>() ??
          const <Map<String, dynamic>>[];
      if (interfaces.isEmpty) continue;
      final existing = {
        for (final row in interfaces)
          if ('${row['name'] ?? ''}'.trim().isNotEmpty)
            normalizePortName('${row['name']}').toLowerCase(),
      };
      for (final linkPort in linkedPorts[name] ?? const <String>{}) {
        final normLink = normalizePortName(linkPort).toLowerCase();
        if (existing.contains(normLink)) continue;
        final fam = _portFamily(normalizePortName(linkPort));
        final matches = interfaces
            .where(
              (row) =>
                  '${row['name'] ?? ''}'.isEmpty &&
                  (fam.isEmpty || row['family'] == fam),
            )
            .toList();
        if (matches.length == 1) {
          matches.single['name'] = linkPort;
          matches.single['nameSource'] = 'saved-link';
          existing.add(normLink);
        }
      }
      device['interfacesComplete'] =
          interfaces.isNotEmpty &&
          interfaces.every((row) => '${row['name'] ?? ''}'.isNotEmpty);
    }
  }

  static Map<String, num>? _savedPosition(String block) {
    final logical = RegExp(
      r'<LOGICAL(?:\s[^>]*)?>.*?</LOGICAL>',
      dotAll: true,
    ).firstMatch(block)?.group(0);
    if (logical == null) return null;
    final x = num.tryParse(_savedTag(logical, 'X') ?? '');
    final y = num.tryParse(_savedTag(logical, 'Y') ?? '');
    return x != null && y != null && x.isFinite && y.isFinite
        ? {'x': x, 'y': y}
        : null;
  }

  /// Only flags directly present in saved service panels. Missing panels or
  /// missing flags do not imply a disabled role.
  static Map<String, bool?> _observedServiceStates(String block) {
    const panels = {
      'dhcp': 'DHCP_SERVER',
      'dns': 'DNS_SERVER',
      'http': 'HTTP_SERVER',
      'https': 'HTTPS_SERVER',
      'aaa': 'ACS_SERVER',
      'ftp': 'FTP_SERVER',
      'email': 'EMAIL_SERVER',
      'syslog': 'SYSLOG_SERVER',
      'ntp': 'NTP_SERVER',
      'tftp': 'TFTP_SERVER',
      'dhcpv6': 'DHCPV6_SERVER',
      'snmp': 'SNMP_MANAGER',
      'iot': 'REGISTRATION_SEVER',
      'vm': 'IOX_VM_MANAGER',
    };
    final states = <String, bool?>{};
    bool? enabled(String? value) => switch (value) {
      '1' || 'true' => true,
      '0' || 'false' => false,
      _ => null,
    };
    for (final entry in panels.entries) {
      final matches = RegExp(
        '<${entry.value}(?:\\s[^>]*)?>(.*?)</${entry.value}>',
        dotAll: true,
      ).allMatches(block).toList();
      if (matches.isEmpty) continue;
      final flags = matches
          .map(
            (match) => enabled(
              entry.key == 'https'
                  ? (_savedTag(match.group(1)!, 'HTTPSENABLED') ??
                        _savedTag(match.group(1)!, 'ENABLED'))
                  : _savedTag(
                      match.group(1)!,
                      entry.key == 'email' ? 'SMTP_ENABLED' : 'ENABLED',
                    ),
            ),
          )
          .toList();
      states[entry.key] = flags.contains(true)
          ? true
          : flags.every((value) => value == false)
          ? false
          : null;
    }
    if (states['https'] == null) {
      final http = RegExp(
        r'<HTTP_SERVER(?:\s[^>]*)?>(.*?)</HTTP_SERVER>',
        dotAll: true,
      ).firstMatch(block)?.group(1);
      final flag = http == null ? null : _savedTag(http, 'HTTPSENABLED');
      if (flag != null) states['https'] = enabled(flag);
    }
    return states;
  }

  static String _wildcardToMask(String wildcard) {
    final parts = wildcard.split('.');
    if (parts.length != 4) return '255.255.255.0';
    final out = <int>[];
    for (final part in parts) {
      final n = int.tryParse(part);
      if (n == null || n < 0 || n > 255) return '255.255.255.0';
      out.add(255 - n);
    }
    return out.join('.');
  }

  static List<Map<String, dynamic>> _routesOf(String configText) {
    final routes = <Map<String, dynamic>>[];
    if (configText.trim().isEmpty) return routes;
    final lines = configText.split(RegExp(r'\r?\n'));
    var inOspf = false;
    var ospfPid = '';
    var currentIf = '';
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line == '!' || line == 'end') {
        inOspf = false;
        ospfPid = '';
        currentIf = '';
        continue;
      }
      final ospfHdr = RegExp(
        r'^router\s+ospf\s+(\d+)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (ospfHdr != null) {
        inOspf = true;
        ospfPid = ospfHdr.group(1)!;
        currentIf = '';
        continue;
      }
      final ifHdr = RegExp(
        r'^interface\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (ifHdr != null) {
        inOspf = false;
        ospfPid = '';
        currentIf = normalizePortName(ifHdr.group(1)!.trim());
        continue;
      }
      if (!rawLine.startsWith(' ') &&
          !rawLine.startsWith('\t') &&
          !line.toLowerCase().startsWith('ip route ')) {
        inOspf = false;
        ospfPid = '';
        currentIf = '';
      }
      final staticMatch = RegExp(
        r'^ip\s+route\s+(\d+\.\d+\.\d+\.\d+)\s+(\d+\.\d+\.\d+\.\d+)\s+(\S+)',
        caseSensitive: false,
      ).firstMatch(line);
      if (staticMatch != null) {
        routes.add({
          'kind': 'static',
          'network': staticMatch.group(1)!,
          'mask': staticMatch.group(2)!,
          'nextHop': staticMatch.group(3)!,
        });
        continue;
      }
      if (inOspf) {
        final netMatch = RegExp(
          r'^network\s+(\d+\.\d+\.\d+\.\d+)\s+(\d+\.\d+\.\d+\.\d+)\s+area\s+(\S+)',
          caseSensitive: false,
        ).firstMatch(line);
        if (netMatch != null) {
          final wildcard = netMatch.group(2)!;
          routes.add({
            'kind': 'ospf',
            if (ospfPid.isNotEmpty) 'processId': ospfPid,
            'network': netMatch.group(1)!,
            'wildcard': wildcard,
            'mask': _wildcardToMask(wildcard),
            'area': netMatch.group(3)!,
          });
        }
      } else if (currentIf.isNotEmpty) {
        final ifOspf = RegExp(
          r'^ip\s+ospf\s+(\d+)\s+area\s+(\S+)',
          caseSensitive: false,
        ).firstMatch(line);
        if (ifOspf != null) {
          routes.add({
            'kind': 'ospf',
            'processId': ifOspf.group(1)!,
            'interface': currentIf,
            'area': ifOspf.group(2)!,
          });
        }
      }
    }
    return routes;
  }

  static List<int> _parseVlanList(String spec) {
    final out = <int>{};
    for (final token in spec.split(',')) {
      final t = token.trim();
      if (t.isEmpty) continue;
      final range = RegExp(r'^(\d+)\s*-\s*(\d+)$').firstMatch(t);
      if (range != null) {
        final start = int.tryParse(range.group(1)!);
        final end = int.tryParse(range.group(2)!);
        if (start != null &&
            end != null &&
            start <= end &&
            end - start <= 128) {
          for (var v = start; v <= end; v++) {
            out.add(v);
          }
        }
      } else {
        final id = int.tryParse(t);
        if (id != null && id >= 1 && id <= 4094) {
          out.add(id);
        }
      }
    }
    final sorted = out.toList()..sort();
    return sorted;
  }

  static List<Map<String, dynamic>> _switchportsOf(String configText) {
    final rows = <Map<String, dynamic>>[];
    if (configText.trim().isEmpty) return rows;
    var currentIf = '';
    var mode = '';
    int? accessVlan;
    int? nativeVlan;
    var allowedVlans = <int>[];
    var trunkAll = false;

    void flush() {
      if (currentIf.isEmpty) return;
      if (mode.isNotEmpty ||
          accessVlan != null ||
          nativeVlan != null ||
          allowedVlans.isNotEmpty ||
          trunkAll) {
        rows.add({
          'interface': currentIf,
          if (mode.isNotEmpty) 'mode': mode,
          'accessVlan': ?accessVlan,
          'nativeVlan': ?nativeVlan,
          if (allowedVlans.isNotEmpty) 'allowedVlans': allowedVlans,
          if (trunkAll) 'trunkAll': true,
        });
      }
      currentIf = '';
      mode = '';
      accessVlan = null;
      nativeVlan = null;
      allowedVlans = <int>[];
      trunkAll = false;
    }

    for (final rawLine in configText.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line == '!' || line == 'end') {
        flush();
        continue;
      }
      final ifHdr = RegExp(
        r'^interface\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (ifHdr != null) {
        flush();
        currentIf = normalizePortName(ifHdr.group(1)!.trim());
        continue;
      }
      if (currentIf.isEmpty) continue;
      final lower = line.toLowerCase();
      if (lower == 'no switchport') {
        mode = 'routed';
      } else if (lower.startsWith('switchport mode access')) {
        mode = 'access';
      } else if (lower.startsWith('switchport mode trunk')) {
        mode = 'trunk';
      } else {
        final acc = RegExp(
          r'^switchport\s+access\s+vlan\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(line);
        if (acc != null) {
          accessVlan = int.tryParse(acc.group(1)!);
          if (mode.isEmpty) mode = 'access';
          continue;
        }
        final nat = RegExp(
          r'^switchport\s+trunk\s+native\s+vlan\s+(\d+)\b',
          caseSensitive: false,
        ).firstMatch(line);
        if (nat != null) {
          nativeVlan = int.tryParse(nat.group(1)!);
          if (mode.isEmpty) mode = 'trunk';
          continue;
        }
        final all = RegExp(
          r'^switchport\s+trunk\s+allowed\s+vlan\s+(?:add\s+)?(.+)$',
          caseSensitive: false,
        ).firstMatch(line);
        if (all != null) {
          final spec = all.group(1)!.trim();
          if (spec.toLowerCase() == 'all') {
            trunkAll = true;
          } else {
            final parsed = _parseVlanList(spec);
            allowedVlans = {...allowedVlans, ...parsed}.toList()..sort();
          }
          if (mode.isEmpty) mode = 'trunk';
        }
      }
    }
    flush();
    return rows;
  }

  /// Packet Tracer model names as the seed library files them.
  static String _modelFor(String? model) {
    final m = (model ?? '').trim();
    if (m.isEmpty) return '';
    // "2811" and "Cisco 2811" must find the same template.
    final digits = RegExp(r'\d{3,4}[A-Za-z0-9\-]*').firstMatch(m);
    return digits?.group(0) ?? m;
  }
}

/// What is inside a built file, read back through the codec.
class PktAudit {
  final int devices;
  final Set<String> kinds;
  final int links;
  final List<String> names;

  const PktAudit({
    required this.devices,
    required this.kinds,
    required this.links,
    required this.names,
  });
}
