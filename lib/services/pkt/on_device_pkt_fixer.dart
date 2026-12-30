import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart' as xml;

import '../labs/lab_evidence.dart';
import '../network_math.dart';
import '../network_tools.dart';
import 'on_device_pkt_builder.dart';
import 'pkt_capture_analysis.dart';
import 'pkt_codec.dart';
import 'pkt_engine_builder.dart';
import 'seed_library.dart';

class OnDevicePktFixError implements Exception {
  final String message;

  const OnDevicePktFixError(this.message);

  @override
  String toString() => message;
}

/// Pure-Dart offline `.pkt` repair and verification engine.
///
/// Mirrors the desktop sidecar's `pkt_fix.py` contract so Android and
/// sidecar-less desktop sessions can apply approved repairs directly to a new
/// `.pkt` copy without mutating the original capture.
class OnDevicePktFixer {
  const OnDevicePktFixer._();

  static final RegExp _secretRe = RegExp(
    r'\b(?:enable\s+(?:secret|password)|password|passwd|secret|'
    r'pre-?shared\s+key|key\s+string|wpa-?psk|psk)\b',
    caseSensitive: false,
  );

  static final RegExp _ifaceRe = RegExp(
    r'^interface\s+(\S+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _ospfRe = RegExp(
    r'^router\s+ospf\s+(\d+)\s*$',
    caseSensitive: false,
  );

  static final RegExp _vlanRe = RegExp(
    r'^vlan\s+(\d+)\s*$',
    caseSensitive: false,
  );

  static const Set<String> _replaceFamilies = {
    'ip address',
    'switchport mode',
    'switchport access',
    'switchport trunk',
    'description',
    'encapsulation',
    'ip helper-address',
    'ip access-group',
    'clock rate',
    'channel-group',
    'duplex',
  };

  /// Masks secret values in a CLI line for safe UI diffs and summaries.
  static String redact(String line) {
    final text = line.trimRight();
    final match = _secretRe.firstMatch(text);
    if (match == null) return text;
    final head = text.substring(0, match.end);
    final tail = text.substring(match.end).trim();
    if (tail.isEmpty) return text;
    return '$head ••••••••';
  }

  /// Applies approved [fixes] in a background isolate.
  static Future<Map<String, dynamic>> applyFixesInBackground({
    required String sourcePath,
    required List<Map<String, dynamic>> fixes,
    required Directory outDir,
    String outName = '',
    String project = '',
    bool runningConfigOnly = false,
  }) => Isolate.run(
    () => applyFixes(
      sourcePath: sourcePath,
      fixes: fixes,
      outDir: outDir,
      outName: outName,
      project: project,
      runningConfigOnly: runningConfigOnly,
    ),
  );

  /// Applies ONLY the approved [fixes] to a copy of [sourcePath] inside [outDir].
  static Map<String, dynamic> applyFixes({
    required String sourcePath,
    required List<Map<String, dynamic>> fixes,
    required Directory outDir,
    String outName = '',
    String project = '',
    bool runningConfigOnly = false,
  }) {
    final trimmedSource = sourcePath.trim();
    if (trimmedSource.isEmpty) {
      throw const OnDevicePktFixError('Capture path is empty.');
    }
    final sourceFile = File(trimmedSource);
    if (!sourceFile.existsSync()) {
      throw OnDevicePktFixError('Capture not found: $trimmedSource');
    }
    final length = sourceFile.lengthSync();
    if (length == 0) {
      throw OnDevicePktFixError('`$trimmedSource` is empty (0 bytes).');
    }
    if (length > PktCaptureAnalysis.maxBytes) {
      throw OnDevicePktFixError(
        '`$trimmedSource` exceeds the '
        '${PktCaptureAnalysis.maxBytes ~/ (1024 * 1024)} MB offline limit.',
      );
    }
    if (fixes.isEmpty) {
      throw const OnDevicePktFixError('No approved fixes were supplied.');
    }

    final rawBytes = sourceFile.readAsBytesSync();
    final ident = PktCaptureAnalysis.identifyBytes(
      rawBytes,
      name: outName.isEmpty
          ? trimmedSource.split(RegExp(r'[/\\]')).last
          : outName,
    );
    if (ident['isPkt'] != true) {
      throw OnDevicePktFixError(
        '${ident['message'] ?? 'That file is not a valid .pkt save.'}',
      );
    }

    String doc;
    try {
      doc = utf8.decode(decryptPkt(rawBytes), allowMalformed: true);
    } catch (e) {
      throw OnDevicePktFixError('Could not decrypt `.pkt` save: $e');
    }

    final structuralFixes = <Map<String, dynamic>>[];
    final byDevice = <String, List<Map<String, dynamic>>>{};
    for (final fix in fixes) {
      if (fix['structural'] is Map) {
        structuralFixes.add(fix);
        continue;
      }
      final device = '${fix['device'] ?? ''}'.trim();
      if (device.isEmpty) {
        throw const OnDevicePktFixError('An approved fix names no device.');
      }
      byDevice.putIfAbsent(device, () => []).add(fix);
    }

    final diffs = <Map<String, dynamic>>[];
    var updatedXml = doc;

    for (final fix in structuralFixes) {
      final res = _applyStructuralOp(updatedXml, fix);
      updatedXml = res.xmlDoc;
      diffs.addAll(res.diffs);
    }

    for (final entry in byDevice.entries) {
      final device = entry.key;
      final span = _findDeviceSpan(updatedXml, device);
      if (span == null) {
        throw OnDevicePktFixError(
          'Device `$device` is not in this save - reload the capture and try again.',
        );
      }
      var block = updatedXml.substring(span.$1, span.$2);
      final cfgMatch = RegExp(
        r'<RUNNINGCONFIG(?:\s[^>]*)?>(.*?)</RUNNINGCONFIG>',
        dotAll: true,
      ).firstMatch(block);
      final emptyCfgMatch = RegExp(r'<RUNNINGCONFIG\s*/>').firstMatch(block);
      final needsCli = entry.value.any(
        (fix) => ((fix['fix_cli'] as List?) ?? const []).any(
          (item) => item.toString().trim().isNotEmpty,
        ),
      );
      if (needsCli && cfgMatch == null && emptyCfgMatch == null) {
        throw OnDevicePktFixError(
          '$device has no saved CLI configuration to change.',
        );
      }

      final beforeLines = _linesOf(cfgMatch?.group(1) ?? '');
      var workingLines = List<String>.from(beforeLines);
      final changeRows = <Map<String, dynamic>>[];
      final structuredDiffLines = <String>[];
      var xmlChanged = false;
      final portSyncQueue =
          <({String iface, bool? up, String? ip, String? mask})>[];
      final addedVlans = <int>{};

      for (final fix in entry.value) {
        final cli = [
          for (final item in (fix['fix_cli'] as List? ?? const []))
            if (item.toString().trim().isNotEmpty) item.toString().trim(),
        ];
        final hostPortOp = fix['host_port'] is Map
            ? Map<String, dynamic>.from(fix['host_port'] as Map)
            : null;
        final serverSvcOp = fix['server_service'] is Map
            ? Map<String, dynamic>.from(fix['server_service'] as Map)
            : null;
        if (cli.isEmpty && hostPortOp == null && serverSvcOp == null) {
          throw OnDevicePktFixError(
            'Approved fix on $device carries no commands or XML changes to apply.',
          );
        }
        if (cli.isNotEmpty) {
          final applied = _applyCliBatch(
            workingLines,
            cli,
            narrowTrunkAllowList: runningConfigOnly,
          );
          workingLines = applied.lines;
          addedVlans.addAll(applied.addedVlans);
          for (final row in applied.changes) {
            changeRows.add({
              'section': row.section,
              'command': redact(row.command),
              'fixId': '${fix['id'] ?? ''}',
              'severity': '${fix['severity'] ?? ''}',
            });
          }
          String activeIface = '';
          for (final cmd in cli) {
            final im = _ifaceRe.firstMatch(cmd);
            if (im != null) {
              activeIface = im.group(1)!;
              continue;
            }
            if (activeIface.isEmpty) continue;
            final low = cmd.toLowerCase();
            if (low == 'no shutdown') {
              portSyncQueue.add((
                iface: activeIface,
                up: true,
                ip: null,
                mask: null,
              ));
            } else if (low == 'shutdown') {
              portSyncQueue.add((
                iface: activeIface,
                up: false,
                ip: null,
                mask: null,
              ));
            } else {
              final ipm = RegExp(
                r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})$',
                caseSensitive: false,
              ).firstMatch(cmd);
              if (ipm != null) {
                portSyncQueue.add((
                  iface: activeIface,
                  up: null,
                  ip: ipm.group(1)!,
                  mask: ipm.group(2)!,
                ));
              }
            }
          }
        }
        if (hostPortOp != null) {
          final res = _applyHostPortOp(block, device, hostPortOp);
          block = res.block;
          if (res.changed) xmlChanged = true;
          structuredDiffLines.addAll(res.diffLines);
          for (final cmd in res.summaryCommands) {
            changeRows.add({
              'section': 'Desktop > IP Configuration',
              'command': cmd,
              'fixId': '${fix['id'] ?? ''}',
              'severity': '${fix['severity'] ?? ''}',
            });
          }
        }
        if (serverSvcOp != null) {
          final res = _applyServerServiceOp(block, device, serverSvcOp);
          block = res.block;
          if (res.changed) xmlChanged = true;
          structuredDiffLines.addAll(res.diffLines);
          for (final cmd in res.summaryCommands) {
            changeRows.add({
              'section': 'Services',
              'command': cmd,
              'fixId': '${fix['id'] ?? ''}',
              'severity': '${fix['severity'] ?? ''}',
            });
          }
        }
      }

      final configChanged = !_listEquals(beforeLines, workingLines);
      if (configChanged) {
        final startupPattern = RegExp(
          r'<STARTUPCONFIG(?:\s[^>]*)?>(.*?)</STARTUPCONFIG>|<STARTUPCONFIG\s*/>',
          dotAll: true,
        );
        final savedStartup = startupPattern.firstMatch(block)?.group(0);
        block = _replaceConfigTag(block, 'RUNNINGCONFIG', workingLines);
        if (runningConfigOnly) {
          if (savedStartup != startupPattern.firstMatch(block)?.group(0)) {
            throw const OnDevicePktFixError(
              'Running-only trial changed saved startup configuration.',
            );
          }
        } else if (savedStartup != null) {
          block = _replaceConfigTag(block, 'STARTUPCONFIG', workingLines);
        }
      }
      for (final vlanId in addedVlans) {
        block = _ensureVlanInBlock(block, vlanId);
      }
      for (final op in portSyncQueue) {
        block = _syncPortInBlock(
          block,
          workingLines,
          op.iface,
          beforeLines: beforeLines,
          up: op.up,
          ip: op.ip,
          mask: op.mask,
        );
      }
      updatedXml =
          updatedXml.substring(0, span.$1) +
          block +
          updatedXml.substring(span.$2);

      diffs.add({
        'device': device,
        'configChanged': configChanged || xmlChanged,
        'changes': changeRows,
        'diff': [
          ..._simpleDiff(beforeLines, workingLines),
          ...structuredDiffLines,
        ],
      });
    }

    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
    final stem = _safeStem(
      outName.isEmpty ? trimmedSource.split(RegExp(r'[/\\]')).last : outName,
    );
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outFileName = '$stem-fixed-$stamp.pkt';
    final outPath = '${outDir.path}${Platform.pathSeparator}$outFileName';
    final tmpFile = File('$outPath.tmp');
    final outFile = File(outPath);

    final encoded = encryptPkt(updatedXml);
    tmpFile.writeAsBytesSync(encoded, flush: true);
    // Read back the temp file through the codec before renaming so we never
    // leave a corrupt save behind.
    final readBack = tmpFile.readAsBytesSync();
    try {
      decryptPkt(readBack);
    } catch (e) {
      if (tmpFile.existsSync()) tmpFile.deleteSync();
      throw OnDevicePktFixError('Written file failed codec check: $e');
    }
    tmpFile.renameSync(outFile.path);

    final findingIds = fixes
        .map((f) => '${f['id'] ?? ''}')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final beforeAudit = OnDevicePktBuilder.auditReport(
      rawBytes,
      path: trimmedSource,
      project: project,
    );
    final afterAudit = OnDevicePktBuilder.auditReport(
      readBack,
      path: outFile.path,
      project: project,
    );
    final verification = _summarizeVerification(
      before: beforeAudit,
      after: afterAudit,
      findingIds: findingIds,
    );
    final sha = sha256.convert(readBack).toString();
    return {
      'path': outFile.path,
      'name': outFileName,
      'sha256': sha,
      'bytes': readBack.length,
      'diffs': diffs,
      'entryId': 'local-$stamp',
      'onDevice': true,
      'sourcePath': trimmedSource,
      'verification': verification,
      'afterAudit': afterAudit,
    };
  }

  /// Re-audits [beforeBytes] and [afterBytes] to confirm targeted findings cleared.
  static Map<String, dynamic> verifyRepairBytes({
    required Uint8List beforeBytes,
    required Uint8List afterBytes,
    required List<String> findingIds,
    String beforePath = '',
    String afterPath = '',
    String project = '',
  }) {
    final before = OnDevicePktBuilder.auditReport(
      beforeBytes,
      path: beforePath,
      project: project,
    );
    final after = OnDevicePktBuilder.auditReport(
      afterBytes,
      path: afterPath,
      project: project,
    );
    return _summarizeVerification(
      before: before,
      after: after,
      findingIds: findingIds,
    );
  }

  static Map<String, dynamic> _summarizeVerification({
    required Map<String, dynamic> before,
    required Map<String, dynamic> after,
    required List<String> findingIds,
  }) {
    final beforeRows =
        (before['findingRows'] as List?)?.whereType<Map>().toList() ?? const [];
    final afterRows =
        (after['findingRows'] as List?)?.whereType<Map>().toList() ?? const [];
    final afterIds = {
      for (final r in afterRows)
        if ('${r['id'] ?? ''}'.isNotEmpty) '${r['id']}',
    };
    final afterTexts = {
      for (final r in afterRows) '${r['device'] ?? ''}|${r['text'] ?? ''}',
    };
    final targeted = findingIds.toSet();
    final resolved = <String>[];
    final remaining = <String>[];
    for (final id in targeted) {
      if (!afterIds.contains(id)) {
        resolved.add(id);
      } else {
        remaining.add(id);
      }
    }
    final beforeTexts = {
      for (final r in beforeRows) '${r['device'] ?? ''}|${r['text'] ?? ''}',
    };
    final newCount = afterTexts.difference(beforeTexts).length;
    final verified = remaining.isEmpty && newCount == 0;
    final String summary;
    if (targeted.isEmpty) {
      summary = verified
          ? 'Modified copy verified with no new faults introduced.'
          : 'Modified copy introduced $newCount new finding(s).';
    } else {
      summary = verified
          ? '${resolved.length} targeted '
                '${resolved.length == 1 ? 'finding' : 'findings'} cleared '
                'with no new faults introduced.'
          : '${resolved.length} cleared, ${remaining.length} still present'
                '${newCount > 0 ? ', $newCount new finding(s)' : ''}.';
    }
    return {
      'verified': verified,
      'resolved': resolved,
      'remaining': remaining,
      'newFindings': newCount,
      'summary': summary,
    };
  }

  /// Async file-based verification fallback when the desktop sidecar is offline.
  static Future<Map<String, dynamic>> verifyRepairFiles({
    required String beforePath,
    required String afterPath,
    required List<String> findingIds,
    String project = '',
  }) async {
    final beforeBytes = Uint8List.fromList(
      await File(beforePath).readAsBytes(),
    );
    final afterBytes = Uint8List.fromList(await File(afterPath).readAsBytes());
    return Isolate.run(
      () => verifyRepairBytes(
        beforeBytes: beforeBytes,
        afterBytes: afterBytes,
        findingIds: findingIds,
        beforePath: beforePath,
        afterPath: afterPath,
        project: project,
      ),
    );
  }

  static (int, int)? _findDeviceSpan(String xml, String deviceName) {
    final blockRe = RegExp(r'<DEVICE(?:\s[^>]*)?>.*?</DEVICE>', dotAll: true);
    for (final match in blockRe.allMatches(xml)) {
      final block = match.group(0)!;
      final nameMatch = RegExp(
        r'<NAME(?:\s[^>]*)?>([^<]*)</NAME>',
      ).firstMatch(block);
      final rawName = nameMatch?.group(1)?.trim() ?? '';
      if (rawName == deviceName) {
        return (match.start, match.end);
      }
    }
    return null;
  }

  static (int, int, String) _configuration(
    String doc,
    String device,
    String tag,
  ) {
    final span =
        _findDeviceSpan(doc, _escapeXml(device)) ??
        _findDeviceSpan(doc, device);
    if (span == null) {
      throw const OnDevicePktFixError('Device record unavailable.');
    }
    final block = doc.substring(span.$1, span.$2);
    final re = RegExp(
      '<$tag(?:\\s[^>]*)?/>|<$tag(?:\\s[^>]*)?>.*?</$tag>',
      dotAll: true,
    );
    final matches = re.allMatches(block).toList();
    if (matches.length != 1) {
      throw OnDevicePktFixError('Expected one $tag section.');
    }
    final m = matches.single;
    return (span.$1 + m.start, span.$1 + m.end, m[0]!);
  }

  static Future<String> readIosText(
    Uint8List bytes,
    String name,
    bool startup,
  ) => Isolate.run(() => editableIos(bytes, name, startup: startup));
  static Future<Uint8List> writeIosText(
    Uint8List bytes,
    String name,
    String draft,
    bool startup,
  ) => Isolate.run(() => editIos(bytes, name, draft, startup: startup));

  static List<String> _configText(String section) {
    final root = xml.XmlDocument.parse(section).rootElement;
    if (root.attributes.isNotEmpty ||
        root.children.any(
          (child) =>
              child is! xml.XmlElement && child.innerText.trim().isNotEmpty,
        ) ||
        root.childElements.any(
          (e) =>
              e.name.local != 'LINE' ||
              e.childElements.isNotEmpty ||
              e.attributes.isNotEmpty,
        )) {
      throw const OnDevicePktFixError(
        'Unknown nested configuration. Nothing was changed.',
      );
    }
    return [for (final e in root.childElements) e.innerText];
  }

  /// This is a text-only operation. Never interpret commands as automation
  /// or reserialize unrelated XML. Preserve the order of private lines.
  static String editableIos(
    Uint8List bytes,
    String device, {
    bool startup = false,
  }) {
    final doc = utf8.decode(decryptPkt(bytes));
    final lines = _configText(
      _configuration(
        doc,
        device,
        startup ? 'STARTUPCONFIG' : 'RUNNINGCONFIG',
      ).$3,
    );
    return [
      for (final (i, line) in lines.indexed)
        _hidden(line) ? '! [private $i]' : line,
    ].join('\n');
  }

  static bool _hidden(String line) =>
      _secretRe.hasMatch(line) ||
      RegExp(
        r'\b(?:community|key|token|credential|authentication-key|key-string|username|passphrase|private-key)\b',
        caseSensitive: false,
      ).hasMatch(line);

  static Uint8List editIos(
    Uint8List bytes,
    String device,
    String draft, {
    bool startup = false,
  }) {
    final doc = utf8.decode(decryptPkt(bytes));
    final tag = startup ? 'STARTUPCONFIG' : 'RUNNINGCONFIG';
    final (start, end, section) = _configuration(doc, device, tag);
    final original = _configText(section);
    final protected = {
      for (final (i, line) in original.indexed)
        if (_hidden(line)) '! [private $i]': line,
    };
    if (draft.trim().isEmpty ||
        RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(draft)) {
      throw const OnDevicePktFixError('Enter nonempty IOS text.');
    }
    final lines = <String>[];
    for (final line
        in draft.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
      if (protected.containsKey(line) && line != protected.keys.first) {
        throw const OnDevicePktFixError(
          'Keep private markers in their original order.',
        );
      }
      final prior = protected.remove(line);
      if (prior == null && line.startsWith('! [private ')) {
        throw const OnDevicePktFixError('Invalid private line marker.');
      }
      lines.add(prior ?? line);
    }
    if (protected.isNotEmpty) {
      throw const OnDevicePktFixError('Keep all private line markers.');
    }
    final replacement = _replaceConfigTag(section, tag, lines);
    final updated = doc.replaceRange(start, end, replacement);
    final output = encryptPkt(updated);
    final reopened = utf8.decode(decryptPkt(output));
    if (reopened != updated ||
        !_listEquals(
          _configText(_configuration(reopened, device, tag).$3),
          lines,
        )) {
      throw const OnDevicePktFixError('Configuration read-back mismatch.');
    }
    return output;
  }

  static List<String> _linesOf(String body) {
    final lines = <String>[];
    for (final match in RegExp(
      r'<LINE(?:\s[^>]*)?>(.*?)</LINE>',
      dotAll: true,
    ).allMatches(body)) {
      final decoded = match
          .group(1)!
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll('&amp;', '&')
          .trim();
      if (decoded.isNotEmpty) lines.add(decoded);
    }
    return lines;
  }

  static String _escapeXml(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _replaceConfigTag(
    String block,
    String tag,
    List<String> lines,
  ) {
    final content = lines
        .map((l) => '<LINE>${_escapeXml(l)}</LINE>')
        .join('\n');
    final replacement = '<$tag>$content</$tag>';
    final populated = RegExp('<$tag(?:\\s[^>]*)?>.*?</$tag>', dotAll: true);
    if (populated.hasMatch(block)) {
      return block.replaceFirst(populated, replacement);
    }
    return block.replaceFirst(RegExp('<$tag\\s*/>'), replacement);
  }

  static String _ensureVlanInBlock(String block, int vlanId) {
    final already = RegExp(
      '<VLAN(?:\\s[^>]*)?>\\s*<ID>$vlanId</ID>',
      dotAll: true,
    ).hasMatch(block);
    if (already) return block;
    final padded = vlanId.toString().padLeft(4, '0');
    final entry = '<VLAN><ID>$vlanId</ID><NAME>VLAN$padded</NAME></VLAN>';
    final emptyVlans = RegExp(r'<VLANS\s*/>');
    if (emptyVlans.hasMatch(block)) {
      return block.replaceFirst(emptyVlans, '<VLANS>$entry</VLANS>');
    }
    final closeVlans = block.indexOf('</VLANS>');
    if (closeVlans >= 0) {
      return block.substring(0, closeVlans) +
          entry +
          block.substring(closeVlans);
    }
    final closeEngine = block.indexOf('</ENGINE>');
    if (closeEngine >= 0) {
      return '${block.substring(0, closeEngine)}<VLANS>$entry</VLANS>'
          '${block.substring(closeEngine)}';
    }
    return block;
  }

  static String _syncPortInBlock(
    String block,
    List<String> configLines,
    String targetIface, {
    List<String> beforeLines = const [],
    bool? up,
    String? ip,
    String? mask,
  }) {
    final targetFamily = _portFamily(normalizePortName(targetIface));
    if (targetFamily.isEmpty) return block;
    final canonTarget = canonicalInterface(targetIface);
    final physicalNames = <String>[];
    for (final line in configLines) {
      final m = _ifaceRe.firstMatch(line);
      if (m == null) continue;
      final name = m.group(1)!;
      if (name.contains('.')) continue;
      if (_portFamily(normalizePortName(name)) == targetFamily) {
        final canon = canonicalInterface(name);
        if (!physicalNames.contains(canon)) physicalNames.add(canon);
      }
    }

    final spans = <(int, int)>[];
    for (final span in iterPortSpans(block)) {
      final frag = block.substring(span.$1, span.$2);
      final typeMatch = RegExp(
        r'<TYPE(?:\s[^>]*)?>([^<]*)</TYPE>',
      ).firstMatch(frag);
      if (typeMatch == null) continue;
      if (_portFamily(typeMatch.group(1)!) == targetFamily) {
        spans.add(span);
      }
    }
    if (spans.isEmpty) return block;

    (int, int)? targetSpan;
    // 1. Match by prior (ip, mask) from beforeLines so reordered/partial
    //    configs never target the wrong hardware slot.
    final priorAddr = _ifaceAddrInLines(beforeLines, canonTarget);
    if (priorAddr != null) {
      final ipMatches = [
        for (final span in spans)
          if (_readXmlTag(block.substring(span.$1, span.$2), 'IP') ==
                  priorAddr.$1 &&
              _readXmlTag(block.substring(span.$1, span.$2), 'SUBNET') ==
                  priorAddr.$2)
            span,
      ];
      if (ipMatches.length == 1) {
        targetSpan = ipMatches.single;
      }
    }

    // 2. Natural port-order 1:1 mapping when counts agree.
    if (targetSpan == null && spans.length == physicalNames.length) {
      final sorted = List<String>.from(physicalNames)..sort(_comparePortNames);
      final ordinal = sorted.indexOf(canonTarget);
      if (ordinal >= 0 && ordinal < spans.length) {
        targetSpan = spans[ordinal];
      }
    }

    // 3. Zero-based router/host slot index fallback (e.g. Gi0/1 on a 3-port
    //    router where only 2 interfaces appear in config).
    if (targetSpan == null) {
      final nums = RegExp(
        r'\d+',
      ).allMatches(canonTarget).map((m) => int.parse(m.group(0)!)).toList();
      final zeroBased =
          canonTarget.endsWith('/0') ||
          canonTarget.toLowerCase() == 'fastethernet0' ||
          physicalNames.any(
            (n) => n.endsWith('/0') || n.toLowerCase() == 'fastethernet0',
          );
      if (zeroBased && nums.isNotEmpty) {
        final idx = nums.last;
        if (idx >= 0 && idx < spans.length) {
          targetSpan = spans[idx];
        }
      }
    }
    if (targetSpan == null) return block;

    var portXml = block.substring(targetSpan.$1, targetSpan.$2);
    if (up != null) {
      portXml = _setXmlTag(portXml, 'POWER', up ? 'true' : 'false');
    }
    if (ip != null && mask != null) {
      portXml = _setXmlTag(portXml, 'IP', ip);
      portXml = _setXmlTag(portXml, 'SUBNET', mask);
    }
    return block.substring(0, targetSpan.$1) +
        portXml +
        block.substring(targetSpan.$2);
  }

  static (String, String)? _ifaceAddrInLines(
    List<String> lines,
    String canonTarget,
  ) {
    var active = false;
    for (final raw in lines) {
      final line = raw.trim();
      final im = _ifaceRe.firstMatch(line);
      if (im != null) {
        active = canonicalInterface(im.group(1)!) == canonTarget;
        continue;
      }
      if (!active) continue;
      final low = line.toLowerCase();
      if (low == '!' || low == 'exit' || low == 'end') {
        active = false;
        continue;
      }
      final addr = RegExp(
        r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (addr != null) {
        return (addr.group(1)!, addr.group(2)!);
      }
    }
    return null;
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
    return numsA.length.compareTo(numsB.length);
  }

  static String? _readXmlTag(String fragment, String tag) {
    final m = RegExp(
      '<$tag(?:\\s[^>]*)?>([^<]*)</$tag>',
      dotAll: true,
    ).firstMatch(fragment);
    return m?.group(1)?.trim();
  }

  static ({
    String block,
    bool changed,
    List<String> diffLines,
    List<String> summaryCommands,
  })
  _applyHostPortOp(String block, String device, Map<String, dynamic> op) {
    final spans = iterPortSpans(block);
    (int, int)? dataSpan;
    for (final span in spans) {
      final frag = block.substring(span.$1, span.$2);
      final type = (_readXmlTag(frag, 'TYPE') ?? '').toLowerCase();
      if (type.isEmpty) continue;
      const skip = ['bluetooth', 'console', 'aux', 'modem'];
      if (skip.any(type.contains)) continue;
      dataSpan = span;
      break;
    }
    if (dataSpan == null) {
      throw OnDevicePktFixError(
        '$device has no editable Ethernet port in this save.',
      );
    }
    final beforePort = block.substring(dataSpan.$1, dataSpan.$2);
    var port = beforePort;
    var updatedBlock = block;
    final diffLines = <String>[];
    final summary = <String>[];

    final mode = '${op['mode'] ?? ''}'.trim().toLowerCase();
    final ip = '${op['ip'] ?? ''}'.trim();
    final mask = '${op['mask'] ?? ''}'.trim();
    final gateway = '${op['gateway'] ?? ''}'.trim();
    final dns = '${op['dns'] ?? ''}'.trim();

    if (mode == 'dhcp') {
      final clearStatic = op['clearStatic'] != false;
      port = _setXmlTag(port, 'PORT_DHCP_ENABLE', 'true');
      if (clearStatic) {
        final prevIp = _readXmlTag(beforePort, 'IP') ?? '';
        if (prevIp.isNotEmpty) diffLines.add('- IP: $prevIp');
        port = _setXmlTag(port, 'IP', '');
        port = _setXmlTag(port, 'SUBNET', '');
        port = _setXmlTag(port, 'PORT_GATEWAY', '');
        port = _setXmlTag(port, 'PORT_DNS', '');
      }
      diffLines.add('+ IP Configuration: DHCP');
      summary.add('IP Configuration: DHCP');
    } else {
      if (mode == 'static' || ip.isNotEmpty) {
        port = _setXmlTag(port, 'PORT_DHCP_ENABLE', 'false');
      }
      if (ip.isNotEmpty) {
        final effMask = mask.isNotEmpty
            ? mask
            : (_readXmlTag(beforePort, 'SUBNET') ?? '255.255.255.0');
        port = _setXmlTag(port, 'IP', ip);
        port = _setXmlTag(
          port,
          'SUBNET',
          effMask.isEmpty ? '255.255.255.0' : effMask,
        );
        diffLines.add('+ IP: $ip / $effMask');
        summary.add('IP $ip $effMask');
      } else if (mask.isNotEmpty) {
        port = _setXmlTag(port, 'SUBNET', mask);
        diffLines.add('+ Subnet Mask: $mask');
        summary.add('Subnet $mask');
      }
      if (gateway.isNotEmpty) {
        port = _setXmlTag(port, 'PORT_GATEWAY', gateway);
        diffLines.add('+ Gateway: $gateway');
        summary.add('Gateway $gateway');
      }
      if (dns.isNotEmpty) {
        port = _setXmlTag(port, 'PORT_DNS', dns);
        diffLines.add('+ DNS Server: $dns');
        summary.add('DNS $dns');
      }
    }

    updatedBlock =
        updatedBlock.substring(0, dataSpan.$1) +
        port +
        updatedBlock.substring(dataSpan.$2);
    if (mode == 'dhcp' && op['clearStatic'] != false) {
      updatedBlock = _replaceOuterTag(updatedBlock, 'GATEWAY', '');
    } else if (gateway.isNotEmpty &&
        RegExp(
          r'<GATEWAY(?:\s[^>]*)?>|</GATEWAY>|<GATEWAY\s*/>',
        ).hasMatch(updatedBlock)) {
      updatedBlock = _replaceOuterTag(updatedBlock, 'GATEWAY', gateway);
    }
    if (dns.isNotEmpty) {
      final dnsClientRe = RegExp(
        r'<DNS_CLIENT(?:\s[^>]*)?>[\s\S]*?</DNS_CLIENT>',
      );
      final dnsClient = dnsClientRe.firstMatch(updatedBlock);
      if (dnsClient != null) {
        final nextClient = _replaceOuterTag(
          dnsClient.group(0)!,
          'SERVER_IP',
          dns,
        );
        updatedBlock =
            updatedBlock.substring(0, dnsClient.start) +
            nextClient +
            updatedBlock.substring(dnsClient.end);
      }
    }
    return (
      block: updatedBlock,
      changed: updatedBlock != block,
      diffLines: diffLines,
      summaryCommands: summary,
    );
  }

  static String _replaceOuterTag(String xml, String tag, String value) {
    final populated = RegExp('<$tag(?:\\s[^>]*)?>[^<]*</$tag>');
    if (populated.hasMatch(xml)) {
      return xml.replaceFirst(
        populated,
        value.isEmpty ? '<$tag/>' : '<$tag>$value</$tag>',
      );
    }
    final selfClosing = RegExp('<$tag(?:\\s[^>]*)?\\s*/>');
    if (selfClosing.hasMatch(xml) && value.isNotEmpty) {
      return xml.replaceFirst(selfClosing, '<$tag>$value</$tag>');
    }
    return xml;
  }

  static ({
    String block,
    bool changed,
    List<String> diffLines,
    List<String> summaryCommands,
  })
  _applyServerServiceOp(String block, String device, Map<String, dynamic> op) {
    final action = '${op['action'] ?? ''}'.trim().toLowerCase();
    var updated = block;
    final diffLines = <String>[];
    final summary = <String>[];

    if (action == 'toggle') {
      final service = '${op['service'] ?? ''}'.trim().toLowerCase();
      final enable = op['enabled'] == true;
      final flag = enable ? '1' : '0';
      if (service == 'https') {
        final panelRe = RegExp(
          r'<HTTPS_SERVER(?:\s[^>]*)?>[\s\S]*?</HTTPS_SERVER>',
        );
        final m = panelRe.firstMatch(updated);
        if (m != null) {
          final nextPanel = _replaceOuterTag(m.group(0)!, 'HTTPSENABLED', flag);
          updated =
              updated.substring(0, m.start) +
              nextPanel +
              updated.substring(m.end);
        } else {
          updated = _insertBeforeEngineClose(
            updated,
            '<HTTPS_SERVER><HTTPSENABLED>$flag</HTTPSENABLED></HTTPS_SERVER>',
          );
        }
        diffLines.add(
          '${enable ? '+' : '-'} HTTPS service ${enable ? 'on' : 'off'}',
        );
        summary.add('HTTPS ${enable ? 'enabled' : 'disabled'}');
      } else {
        const panelTags = {
          'http': 'HTTP_SERVER',
          'dhcp': 'DHCP_SERVER',
          'dns': 'DNS_SERVER',
          'ftp': 'FTP_SERVER',
          'tftp': 'TFTP_SERVER',
          'syslog': 'SYSLOG_SERVER',
          'ntp': 'NTP_SERVER',
          'aaa': 'ACS_SERVER',
        };
        final tag = panelTags[service];
        if (tag == null) {
          throw OnDevicePktFixError(
            'Unsupported service "$service" on $device.',
          );
        }
        // Scope to service panel containing <ENABLED> so <DNS_SERVER> inside
        // a DHCP <POOL> is never altered.
        final panelRe = RegExp(
          '<$tag(?:\\s[^>]*)?>\\s*<ENABLED>[\\s\\S]*?</$tag>',
        );
        final m = panelRe.firstMatch(updated);
        if (m != null) {
          final nextPanel = _replaceOuterTag(m.group(0)!, 'ENABLED', flag);
          updated =
              updated.substring(0, m.start) +
              nextPanel +
              updated.substring(m.end);
        } else {
          updated = _insertBeforeEngineClose(
            updated,
            '<$tag><ENABLED>$flag</ENABLED></$tag>',
          );
        }
        diffLines.add(
          '${enable ? '+' : '-'} ${service.toUpperCase()} service ${enable ? 'on' : 'off'}',
        );
        summary.add(
          '${service.toUpperCase()} ${enable ? 'enabled' : 'disabled'}',
        );
      }
    } else if (action == 'dhcp_pool') {
      final rawName = '${op['poolName'] ?? 'LAN'}'.trim();
      final poolName = rawName.isEmpty ? 'LAN' : rawName;
      final network = '${op['network'] ?? ''}'.trim();
      final mask = '${op['mask'] ?? '255.255.255.0'}'.trim();
      final prefix = NetworkMath.prefixFromMask(mask) ?? 24;
      final info = network.isEmpty
          ? null
          : NetworkTools.subnet('$network/$prefix');
      final netIp = info?.network ?? network;
      var startIp = '${op['startIp'] ?? ''}'.trim();
      if (startIp.isEmpty && info != null) {
        final oct = netIp.split('.');
        if (oct.length == 4 && prefix <= 24) {
          startIp = '${oct[0]}.${oct[1]}.${oct[2]}.100';
        } else {
          startIp = info.firstHost;
        }
      }
      final endIp = '${op['endIp'] ?? info?.lastHost ?? startIp}'.trim();
      final gateway = '${op['gateway'] ?? info?.firstHost ?? '0.0.0.0'}'.trim();
      final dnsServer = '${op['dnsServer'] ?? '0.0.0.0'}'.trim();
      final maxUsers = '${op['maxUsers'] ?? '50'}'.trim();
      final poolXml =
          '<POOL><NAME>${_escapeXml(poolName)}</NAME>'
          '<NETWORK>${_escapeXml(netIp)}</NETWORK>'
          '<MASK>${_escapeXml(mask)}</MASK>'
          '<DEFAULT_ROUTER>${_escapeXml(gateway)}</DEFAULT_ROUTER>'
          '<TFTP_ADDRESS>0.0.0.0</TFTP_ADDRESS>'
          '<START_IP>${_escapeXml(startIp)}</START_IP>'
          '<END_IP>${_escapeXml(endIp)}</END_IP>'
          '<DNS_SERVER>${_escapeXml(dnsServer)}</DNS_SERVER>'
          '<MAX_USERS>${_escapeXml(maxUsers)}</MAX_USERS>'
          '<DOMAIN_NAME/><DHCP_POOL_LEASES/>'
          '<LEASE_TIME>86400000</LEASE_TIME>'
          '<WLC_ADDRESS>0.0.0.0</WLC_ADDRESS></POOL>';

      final dhcpPanelRe = RegExp(
        r'<DHCP_SERVER(?:\s[^>]*)?>\s*<ENABLED>[\s\S]*?</DHCP_SERVER>',
      );
      final m = dhcpPanelRe.firstMatch(updated);
      if (m != null) {
        var panel = _replaceOuterTag(m.group(0)!, 'ENABLED', '1');
        final existingPool = RegExp(
          '<POOL>[\\s\\S]*?<NAME>${RegExp.escape(poolName)}</NAME>[\\s\\S]*?</POOL>',
          caseSensitive: false,
        );
        if (existingPool.hasMatch(panel)) {
          panel = panel.replaceFirst(existingPool, poolXml);
        } else if (RegExp(r'<POOLS\s*/>').hasMatch(panel)) {
          panel = panel.replaceFirst(
            RegExp(r'<POOLS\s*/>'),
            '<POOLS>$poolXml</POOLS>',
          );
        } else if (panel.contains('</POOLS>')) {
          final closeIdx = panel.indexOf('</POOLS>');
          panel =
              '${panel.substring(0, closeIdx)}$poolXml${panel.substring(closeIdx)}';
        } else {
          final closeIdx = panel.lastIndexOf('</DHCP_SERVER>');
          panel =
              '${panel.substring(0, closeIdx)}<POOLS>$poolXml</POOLS>${panel.substring(closeIdx)}';
        }
        updated =
            updated.substring(0, m.start) + panel + updated.substring(m.end);
      } else {
        updated = _insertBeforeEngineClose(
          updated,
          '<DHCP_SERVERS><ASSOCIATED_PORTS><ASSOCIATED_PORT>'
          '<NAME>FastEthernet0</NAME><DHCP_SERVER><ENABLED>1</ENABLED>'
          '<POOLS>$poolXml</POOLS><DHCP_RESERVATIONS/><AUTOCONFIG/>'
          '</DHCP_SERVER></ASSOCIATED_PORT></ASSOCIATED_PORTS></DHCP_SERVERS>',
        );
      }
      diffLines.add(
        '+ DHCP pool $poolName: $netIp/$prefix start $startIp gw $gateway',
      );
      summary.add('DHCP pool $poolName ($netIp/$prefix)');
    } else if (action == 'dns_record') {
      final name = '${op['name'] ?? ''}'.trim();
      final address = '${op['address'] ?? ''}'.trim();
      if (name.isEmpty || address.isEmpty) {
        throw OnDevicePktFixError(
          'DNS record on $device needs both hostname and IPv4 address.',
        );
      }
      final recordXml =
          '<RESOURCE-RECORD><TYPE>A-REC</TYPE>'
          '<NAME>${_escapeXml(name)}</NAME><TTL>86400</TTL>'
          '<IPADDRESS>${_escapeXml(address)}</IPADDRESS></RESOURCE-RECORD>';
      final dnsPanelRe = RegExp(
        r'<DNS_SERVER(?:\s[^>]*)?>\s*<ENABLED>[\s\S]*?</DNS_SERVER>',
      );
      final m = dnsPanelRe.firstMatch(updated);
      if (m != null) {
        var panel = _replaceOuterTag(m.group(0)!, 'ENABLED', '1');
        final existingRec = RegExp(
          '<RESOURCE-RECORD>[\\s\\S]*?<NAME>${RegExp.escape(name)}</NAME>[\\s\\S]*?</RESOURCE-RECORD>',
          caseSensitive: false,
        );
        if (existingRec.hasMatch(panel)) {
          panel = panel.replaceFirst(existingRec, recordXml);
        } else if (RegExp(r'<NAMESERVER-DATABASE\s*/>').hasMatch(panel)) {
          panel = panel.replaceFirst(
            RegExp(r'<NAMESERVER-DATABASE\s*/>'),
            '<NAMESERVER-DATABASE>$recordXml</NAMESERVER-DATABASE>',
          );
        } else if (panel.contains('</NAMESERVER-DATABASE>')) {
          final closeIdx = panel.indexOf('</NAMESERVER-DATABASE>');
          panel =
              '${panel.substring(0, closeIdx)}$recordXml${panel.substring(closeIdx)}';
        } else {
          final closeIdx = panel.lastIndexOf('</DNS_SERVER>');
          panel =
              '${panel.substring(0, closeIdx)}<NAMESERVER-DATABASE>$recordXml</NAMESERVER-DATABASE>${panel.substring(closeIdx)}';
        }
        updated =
            updated.substring(0, m.start) + panel + updated.substring(m.end);
      } else {
        updated = _insertBeforeEngineClose(
          updated,
          '<DNS_SERVER><ENABLED>1</ENABLED>'
          '<NAMESERVER-DATABASE>$recordXml</NAMESERVER-DATABASE></DNS_SERVER>',
        );
      }
      diffLines.add('+ DNS A record: $name -> $address');
      summary.add('DNS A $name -> $address');
    } else {
      throw OnDevicePktFixError(
        'Unsupported server action "$action" on $device.',
      );
    }

    return (
      block: updated,
      changed: updated != block,
      diffLines: diffLines,
      summaryCommands: summary,
    );
  }

  static String _insertBeforeEngineClose(String block, String fragment) {
    final closeEngine = block.indexOf('</ENGINE>');
    if (closeEngine >= 0) {
      return '${block.substring(0, closeEngine)}$fragment${block.substring(closeEngine)}';
    }
    final closeDevice = block.indexOf('</DEVICE>');
    if (closeDevice >= 0) {
      return '${block.substring(0, closeDevice)}$fragment${block.substring(closeDevice)}';
    }
    return block;
  }

  static String _setXmlTag(String fragment, String tag, String value) {
    final populated = RegExp('<$tag(?:\\s[^>]*)?>.*?</$tag>', dotAll: true);
    if (populated.hasMatch(fragment)) {
      return fragment.replaceFirst(populated, '<$tag>$value</$tag>');
    }
    final selfClosing = RegExp('<$tag(?:\\s[^>]*)?\\s*/>');
    if (selfClosing.hasMatch(fragment)) {
      return fragment.replaceFirst(selfClosing, '<$tag>$value</$tag>');
    }
    final closePort = fragment.lastIndexOf('</PORT>');
    if (closePort < 0) return fragment;
    return '${fragment.substring(0, closePort)}<$tag>$value</$tag>'
        '${fragment.substring(closePort)}';
  }

  static String _portFamily(String raw) {
    final low = raw.toLowerCase();
    for (final family in const [
      'gigabitethernet',
      'fastethernet',
      'ethernet',
      'serial',
      'fiber',
      'wireless',
    ]) {
      if (low.contains(family)) return family;
    }
    return '';
  }

  static ({
    List<String> lines,
    List<({String section, String command})> changes,
    Set<int> addedVlans,
  })
  _applyCliBatch(
    List<String> initialLines,
    List<String> cli, {
    bool narrowTrunkAllowList = false,
  }) {
    var hasTrailingEnd =
        initialLines.isNotEmpty &&
        initialLines.last.trim().toLowerCase() == 'end';
    final lines = hasTrailingEnd
        ? List<String>.from(initialLines.sublist(0, initialLines.length - 1))
        : List<String>.from(initialLines);

    final sections = _splitSections(lines);
    final changes = <({String section, String command})>[];
    final addedVlans = <int>{};

    String? activeType; // 'interface', 'ospf', 'vlan', null
    String? activeKey;

    for (final rawCmd in cli) {
      final cmd = rawCmd.trim();
      final low = cmd.toLowerCase();
      if (low == 'exit' || low == '!') {
        activeType = null;
        activeKey = null;
        continue;
      }
      if (low == 'end') {
        activeType = null;
        activeKey = null;
        hasTrailingEnd = true;
        continue;
      }
      final im = _ifaceRe.firstMatch(cmd);
      if (im != null) {
        activeType = 'interface';
        activeKey = im.group(1)!;
        continue;
      }
      final om = _ospfRe.firstMatch(cmd);
      if (om != null) {
        activeType = 'ospf';
        activeKey = om.group(1)!;
        continue;
      }
      final vm = _vlanRe.firstMatch(cmd);
      if (vm != null) {
        final vid = int.tryParse(vm.group(1)!);
        if (vid != null && vid >= 1 && vid <= 4094) {
          addedVlans.add(vid);
          _ensureSection(
            sections,
            match: (s) =>
                s.header != null &&
                _vlanRe.firstMatch(s.header!)?.group(1) == '$vid',
            header: 'vlan $vid',
          );
          changes.add((section: 'global', command: 'vlan $vid'));
          activeType = 'vlan';
          activeKey = '$vid';
          continue;
        }
      }

      if (activeType == 'interface' && activeKey != null) {
        final wantedCanon = canonicalInterface(activeKey);
        final section = _ensureSection(
          sections,
          match: (s) {
            if (s.header == null) return false;
            final m = _ifaceRe.firstMatch(s.header!);
            return m != null && canonicalInterface(m.group(1)!) == wantedCanon;
          },
          header: 'interface $activeKey',
        );
        final merged = _mergeLine(
          section.body,
          cmd,
          narrowTrunkAllowList: narrowTrunkAllowList,
        );
        section.body
          ..clear()
          ..addAll(merged.lines);
        if (merged.changed) {
          changes.add((section: section.header!, command: cmd));
        }
      } else if (activeType == 'ospf' && activeKey != null) {
        final section = _ensureSection(
          sections,
          match: (s) =>
              s.header != null &&
              _ospfRe.firstMatch(s.header!)?.group(1) == activeKey,
          header: 'router ospf $activeKey',
        );
        final merged = _mergeLine(section.body, cmd);
        section.body
          ..clear()
          ..addAll(merged.lines);
        if (merged.changed) {
          changes.add((section: section.header!, command: cmd));
        }
      } else if (activeType == 'vlan' && activeKey != null) {
        final section = _ensureSection(
          sections,
          match: (s) =>
              s.header != null &&
              _vlanRe.firstMatch(s.header!)?.group(1) == activeKey,
          header: 'vlan $activeKey',
        );
        final merged = _mergeLine(section.body, cmd);
        section.body
          ..clear()
          ..addAll(merged.lines);
        if (merged.changed) {
          changes.add((section: section.header!, command: cmd));
        }
      } else {
        final globalSection = _ensureSection(
          sections,
          match: (s) => s.header == null,
          header: null,
          prepend: true,
        );
        final merged = _mergeLine(globalSection.body, cmd);
        globalSection.body
          ..clear()
          ..addAll(merged.lines);
        if (merged.changed) {
          changes.add((section: '(global)', command: cmd));
        }
      }
    }

    final flattened = _flattenSections(
      sections,
      hasTrailingEnd: hasTrailingEnd,
    );
    return (lines: flattened, changes: changes, addedVlans: addedVlans);
  }

  static List<_ConfigSection> _splitSections(List<String> lines) {
    final sections = <_ConfigSection>[];
    _ConfigSection currentGlobal() {
      if (sections.isNotEmpty && sections.last.header == null) {
        return sections.last;
      }
      final g = _ConfigSection(null, <String>[]);
      sections.add(g);
      return g;
    }

    _ConfigSection? open;
    for (final raw in lines) {
      final line = raw.trim();
      final low = line.toLowerCase();
      if (line.isEmpty) continue;
      if (_ifaceRe.hasMatch(line) ||
          _ospfRe.hasMatch(line) ||
          _vlanRe.hasMatch(line) ||
          RegExp(
            r'^(?:router\s+(?:eigrp|bgp)\s+\d+|ip\s+dhcp\s+pool\s+\S+|line\s+)',
            caseSensitive: false,
          ).hasMatch(line)) {
        open = _ConfigSection(line, <String>[]);
        sections.add(open);
        continue;
      }
      if (open != null) {
        if (low == '!' || low == 'exit') {
          open.terminator = line;
          open = null;
          continue;
        }
        open.body.add(line);
      } else {
        currentGlobal().body.add(line);
      }
    }
    return sections;
  }

  static _ConfigSection _ensureSection(
    List<_ConfigSection> sections, {
    required bool Function(_ConfigSection) match,
    required String? header,
    bool prepend = false,
  }) {
    for (final s in sections) {
      if (match(s)) return s;
    }
    final created = _ConfigSection(header, <String>[], terminator: 'exit');
    if (prepend) {
      sections.insert(0, created);
    } else {
      sections.add(created);
    }
    return created;
  }

  static List<String> _flattenSections(
    List<_ConfigSection> sections, {
    required bool hasTrailingEnd,
  }) {
    final out = <String>[];
    for (final s in sections) {
      if (s.header == null) {
        out.addAll(s.body);
      } else {
        out.add(s.header!);
        out.addAll(s.body);
        out.add(s.terminator.isEmpty ? 'exit' : s.terminator);
      }
    }
    if (hasTrailingEnd) out.add('end');
    return out;
  }

  static ({List<String> lines, bool changed}) _mergeLine(
    List<String> body,
    String rawCommand, {
    bool narrowTrunkAllowList = false,
  }) {
    final cmd = rawCommand.trim();
    final low = cmd.toLowerCase();

    if (low.startsWith('no ')) {
      final stem = low.substring(3).trim();
      final kept = <String>[
        for (final line in body)
          if (!_matchesNoStem(line.trim().toLowerCase(), stem)) line,
      ];
      if (stem == 'shutdown' &&
          !kept.any((l) => l.trim().toLowerCase() == 'no shutdown')) {
        kept.add('no shutdown');
      }
      return (lines: kept, changed: !_listEquals(kept, body));
    }

    if (low == 'shutdown' || low == 'no shutdown') {
      final opposite = low == 'shutdown' ? 'no shutdown' : 'shutdown';
      final kept = <String>[
        for (final line in body)
          if (line.trim().toLowerCase() != opposite) line,
      ];
      if (!kept.any((l) => l.trim().toLowerCase() == low)) {
        kept.add(cmd);
      }
      return (lines: kept, changed: !_listEquals(kept, body));
    }

    final words = low.split(RegExp(r'\s+'));
    const trunkAllow = 'switchport trunk allowed vlan ';
    final exactTrunk = narrowTrunkAllowList && low.startsWith(trunkAllow);
    final family = exactTrunk
        ? trunkAllow
        : words.first == 'hostname'
        ? 'hostname '
        : (words.length >= 2 ? '${words[0]} ${words[1]}' : low);
    final isReplaceable =
        exactTrunk ||
        _replaceFamilies.contains(family) ||
        family == 'hostname ' ||
        family == 'ip default-gateway';

    final out = <String>[];
    var replaced = false;
    for (final line in body) {
      final llow = line.trim().toLowerCase();
      if (llow == low) {
        out.add(cmd);
        replaced = true;
        continue;
      }
      if (isReplaceable && llow.startsWith(family)) {
        if (!replaced) {
          out.add(cmd);
          replaced = true;
        }
        continue;
      }
      out.add(line);
    }
    if (!replaced) {
      out.add(cmd);
    }
    return (lines: out, changed: !_listEquals(out, body));
  }

  static bool _matchesNoStem(String lineLow, String stem) {
    if (lineLow == stem) return true;
    return lineLow.startsWith('$stem ');
  }

  static List<String> _simpleDiff(List<String> before, List<String> after) {
    final diff = <String>[];
    final beforeSet = before.toSet();
    final afterSet = after.toSet();
    for (final line in before) {
      if (!afterSet.contains(line)) {
        diff.add('- ${redact(line)}');
      }
    }
    for (final line in after) {
      if (!beforeSet.contains(line)) {
        diff.add('+ ${redact(line)}');
      }
    }
    return diff;
  }

  static String _safeStem(String name) {
    var base = name.trim().replaceFirst(
      RegExp(r'\.pkt$', caseSensitive: false),
      '',
    );
    base = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return base.isEmpty ? 'capture' : base;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs}) _applyStructuralOp(
    String xmlDoc,
    Map<String, dynamic> fix,
  ) {
    final op = Map<String, dynamic>.from(fix['structural'] as Map);
    final action = '${op['action'] ?? ''}'.trim().toLowerCase();
    switch (action) {
      case 'add_device':
        return _structuralAddDevice(xmlDoc, op);
      case 'add_link':
        return _structuralAddLink(xmlDoc, op);
      case 'remove_device':
        return _structuralRemoveDevice(xmlDoc, op);
      case 'remove_link':
        return _structuralRemoveLink(xmlDoc, op);
      case 'rename_device':
        return _structuralRenameDevice(xmlDoc, op);
      default:
        throw OnDevicePktFixError(
          'Unsupported structural edit action "$action".',
        );
    }
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs})
  _structuralAddDevice(String xmlDoc, Map<String, dynamic> op) {
    final rawRole = '${op['role'] ?? 'pc'}'.trim().toLowerCase();
    final role = switch (rawRole) {
      'host' || 'client' || 'end-device' => 'pc',
      _ => rawRole,
    };
    final count = ((op['count'] as num?)?.toInt() ?? 1).clamp(1, 24);
    final explicitName = '${op['name'] ?? ''}'.trim();
    final connectToRaw = '${op['connectTo'] ?? ''}'.trim();
    final peerPort = '${op['peerPort'] ?? ''}'.trim();
    final dhcp = op['dhcp'] == true;
    final blankConfig = op['blankConfig'] == true;

    final parsedDevices = _parsedDevices(xmlDoc);
    final donorInfo = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.type.toLowerCase() == role,
      orElse: () => null,
    );
    if (donorInfo == null) {
      throw OnDevicePktFixError(
        'Cannot add a `$role`: this save has no existing `$role` device to clone hardware/model templates from.',
      );
    }
    final donorSpan = _findDeviceSpan(xmlDoc, donorInfo.name);
    if (donorSpan == null) {
      throw OnDevicePktFixError(
        'Could not locate XML template for donor device `${donorInfo.name}`.',
      );
    }
    final donorBlock = xmlDoc.substring(donorSpan.$1, donorSpan.$2);

    final connectToName = connectToRaw.isEmpty
        ? ''
        : parsedDevices
              .firstWhere(
                (d) => d.name.toLowerCase() == connectToRaw.toLowerCase(),
                orElse: () => throw OnDevicePktFixError(
                  'Target device `$connectToRaw` does not exist in this save.',
                ),
              )
              .name;

    var maxRef = 0;
    for (final m in RegExp(
      r'<SAVE_REF_ID>save-ref-id:(\d+)</SAVE_REF_ID>',
    ).allMatches(xmlDoc)) {
      final n = int.tryParse(m.group(1)!) ?? 0;
      if (n > maxRef) maxRef = n;
    }
    final usedMacs = <String>{
      for (final m in RegExp(
        r'<(?:MACADDRESS|BIA)>([^<]+)</(?:MACADDRESS|BIA)>',
      ).allMatches(xmlDoc))
        m.group(1)!.trim().toUpperCase(),
    };
    final usedUuids = <String>{
      for (final m in RegExp(
        r'\{[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}',
      ).allMatches(xmlDoc))
        m.group(0)!.toUpperCase(),
    };
    final existingNames = <String>{
      for (final d in parsedDevices) d.name.toLowerCase(),
    };

    var baseX = _logicalCoord(donorBlock, 'X') ?? 200;
    var baseY = _logicalCoord(donorBlock, 'Y') ?? 200;
    if (connectToName.isNotEmpty) {
      final peerSpan = _findDeviceSpan(xmlDoc, connectToName);
      if (peerSpan != null) {
        final peerBlock = xmlDoc.substring(peerSpan.$1, peerSpan.$2);
        baseX = _logicalCoord(peerBlock, 'X') ?? baseX;
        baseY = (_logicalCoord(peerBlock, 'Y') ?? baseY) + 110;
      }
    }

    var updatedXml = xmlDoc;
    final diffs = <Map<String, dynamic>>[];

    for (var i = 0; i < count; i++) {
      final String newName;
      if (explicitName.isNotEmpty && i == 0 && count == 1) {
        if (existingNames.contains(explicitName.toLowerCase())) {
          throw OnDevicePktFixError(
            'A device named `$explicitName` already exists in this save.',
          );
        }
        newName = explicitName;
      } else {
        newName = _nextDeviceName(role, existingNames);
      }
      existingNames.add(newName.toLowerCase());
      maxRef++;
      final newRef = maxRef;

      var clone = donorBlock;
      clone = clone.replaceFirst(
        RegExp(r'<SAVE_REF_ID>save-ref-id:\d+</SAVE_REF_ID>'),
        '<SAVE_REF_ID>save-ref-id:$newRef</SAVE_REF_ID>',
      );
      clone = clone.replaceFirstMapped(
        RegExp(
          '(<NAME(?:\\s[^>]*)?>)\\s*${RegExp.escape(donorInfo.name)}\\s*</NAME>',
        ),
        (m) => '${m.group(1)}${_escapeXml(newName)}</NAME>',
      );

      var macSeq = 0;
      clone = clone.replaceAllMapped(
        RegExp(r'<(MACADDRESS|BIA)>([^<]+)</\1>'),
        (m) {
          final tag = m.group(1)!;
          final fresh = _nextUniqueMac(usedMacs, seed: newRef * 37 + macSeq++);
          return '<$tag>$fresh</$tag>';
        },
      );

      if (blankConfig) {
        clone = _clearClonedHostIps(clone, setDhcp: false);
        clone = clone.replaceAll(
          RegExp(
            r'<PORT_DHCP_ENABLE>true</PORT_DHCP_ENABLE>',
            caseSensitive: false,
          ),
          '<PORT_DHCP_ENABLE>false</PORT_DHCP_ENABLE>',
        );
        if (role == 'switch' || role == 'router') {
          for (final tag in ['RUNNINGCONFIG', 'STARTUPCONFIG']) {
            final config = RegExp(
              '<$tag(?:\\s[^>]*)?>[\\s\\S]*?</$tag>',
            ).firstMatch(clone);
            final interfaces = <String>{
              for (final line in _linesOf(config?[0] ?? ''))
                if (_ifaceRe.firstMatch(line) case final match?)
                  if (!match[1]!.contains('.') &&
                      _portFamily(normalizePortName(match[1]!)).isNotEmpty)
                    line,
            };
            clone = _replaceConfigTag(clone, tag, [
              'hostname $newName',
              for (final iface in interfaces) ...[iface, 'exit'],
              'end',
            ]);
          }
          if (role == 'switch') {
            clone = clone.replaceAllMapped(
              RegExp(r'<VLAN(?:\s[^>]*)?>\s*<ID>(\d+)</ID>[\s\S]*?</VLAN>'),
              (match) =>
                  const {'1', '1002', '1003', '1004', '1005'}.contains(match[1])
                  ? match[0]!
                  : '',
            );
          }
        }
      } else if (role == 'pc' || role == 'laptop' || role == 'server') {
        clone = _clearClonedHostIps(clone, setDhcp: dhcp);
      } else {
        clone = _sanitizeClonedIosConfig(
          clone,
          oldName: donorInfo.name,
          newName: newName,
        );
      }

      clone = _setLogicalCoords(
        clone,
        x: baseX + ((i - (count - 1) / 2.0) * 95).round(),
        y: baseY + (i ~/ 6) * 80,
      );

      final physMatch = RegExp(
        r'<PHYSICAL(?:\s[^>]*)?>([^<]*)</PHYSICAL>',
      ).firstMatch(clone);
      if (physMatch != null && physMatch.group(1)!.trim().isNotEmpty) {
        final parts = physMatch
            .group(1)!
            .split(',')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.isNotEmpty) {
          final oldLeafUuid = parts.last;
          final newLeafUuid = _nextUniqueUuid(usedUuids, seed: newRef * 97 + 1);
          final newIdUuid = _nextUniqueUuid(usedUuids, seed: newRef * 97 + 2);
          parts[parts.length - 1] = newLeafUuid;
          clone = _replaceOuterTag(clone, 'PHYSICAL', parts.join(','));

          var pwsX = '100';
          var pwsY = '100';
          final cpurRe = RegExp(
            r'<PHYSICAL_CPUR(?:\s[^>]*)?>[\s\S]*?</PHYSICAL_CPUR>',
          );
          final cpurMatch = cpurRe.firstMatch(clone);
          if (cpurMatch != null) {
            var cpur = cpurMatch.group(0)!;
            final ox = int.tryParse(_readXmlTag(cpur, 'X') ?? '') ?? 86;
            final oy = int.tryParse(_readXmlTag(cpur, 'Y') ?? '') ?? 215;
            pwsX = '${ox + (i + 1) * 20}';
            pwsY = '$oy';
            cpur = _replaceOuterTag(cpur, 'X', pwsX);
            cpur = _replaceOuterTag(cpur, 'Y', pwsY);
            if (cpur.contains('<ORIGINAL_DEVICE_UUID>')) {
              cpur = _replaceOuterTag(cpur, 'ORIGINAL_DEVICE_UUID', newIdUuid);
            }
            clone =
                clone.substring(0, cpurMatch.start) +
                cpur +
                clone.substring(cpurMatch.end);
          }

          updatedXml = _clonePhysicalWorkspaceLeaf(
            updatedXml,
            donorUuid: oldLeafUuid,
            donorName: donorInfo.name,
            newName: newName,
            newUuid: newLeafUuid,
            x: pwsX,
            y: pwsY,
          );
        }
      }

      final closeDevices = updatedXml.lastIndexOf('</DEVICES>');
      if (closeDevices < 0) {
        throw const OnDevicePktFixError('Save has no </DEVICES> container.');
      }
      updatedXml =
          '${updatedXml.substring(0, closeDevices)}   $clone\n  ${updatedXml.substring(closeDevices)}';
      diffs.add({
        'device': newName,
        'changes': [
          {
            'section': 'Topology',
            'command': 'Add $role $newName (cloned from ${donorInfo.name})',
            'fixId': '',
            'severity': '',
          },
        ],
        'diff': '+ Add $newName ($role)',
      });

      if (connectToName.isNotEmpty) {
        final linkRes = _structuralAddLink(updatedXml, {
          'action': 'add_link',
          'from': newName,
          'to': connectToName,
          if (peerPort.isNotEmpty && count == 1) 'toPort': peerPort,
        });
        updatedXml = linkRes.xmlDoc;
        diffs.addAll(linkRes.diffs);
      }
    }

    return (xmlDoc: updatedXml, diffs: diffs);
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs}) _structuralAddLink(
    String xmlDoc,
    Map<String, dynamic> op,
  ) {
    final rawFrom = '${op['from'] ?? ''}'.trim();
    final rawTo = '${op['to'] ?? ''}'.trim();
    final reqFromPort = '${op['fromPort'] ?? ''}'.trim();
    final reqToPort = '${op['toPort'] ?? ''}'.trim();
    final reqCable = '${op['cable'] ?? ''}'.trim().toLowerCase();

    final parsedDevices = _parsedDevices(xmlDoc);
    final devA = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == rawFrom.toLowerCase(),
      orElse: () => null,
    );
    final devB = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == rawTo.toLowerCase(),
      orElse: () => null,
    );
    if (devA == null || devB == null) {
      throw OnDevicePktFixError(
        'Cannot link `$rawFrom` and `$rawTo`: both devices must exist in this save.',
      );
    }
    final spanA = _findDeviceSpan(xmlDoc, devA.name);
    final spanB = _findDeviceSpan(xmlDoc, devB.name);
    if (spanA == null || spanB == null) {
      throw OnDevicePktFixError('Could not locate `<DEVICE>` blocks to link.');
    }
    final blockA = xmlDoc.substring(spanA.$1, spanA.$2);
    final blockB = xmlDoc.substring(spanB.$1, spanB.$2);
    final refA = _readXmlTag(blockA, 'SAVE_REF_ID') ?? '';
    final refB = _readXmlTag(blockB, 'SAVE_REF_ID') ?? '';
    if (refA.isEmpty || refB.isEmpty) {
      throw const OnDevicePktFixError(
        'Device `<SAVE_REF_ID>` missing for link.',
      );
    }

    final wantSerial =
        reqCable == 'serial' ||
        reqFromPort.toLowerCase().startsWith('se') ||
        reqToPort.toLowerCase().startsWith('se');
    final usedPorts = _cabledPortsByRef(xmlDoc);

    final portA = _pickPortForLink(
      blockA,
      devA,
      refA,
      usedPorts[refA] ?? const {},
      requested: reqFromPort,
      wantSerial: wantSerial,
    );
    final portB = _pickPortForLink(
      blockB,
      devB,
      refB,
      usedPorts[refB] ?? const {},
      requested: reqToPort,
      wantSerial: wantSerial,
    );

    final sameEthernetRole =
        !wantSerial && _cablePeerGroup(devA.type) == _cablePeerGroup(devB.type);
    final cableType = wantSerial
        ? 'eSerial'
        : (sameEthernetRole ? 'eCrossOver' : 'eStraightThrough');

    final linkTemplate = _findLinkTemplate(xmlDoc, wantSerial: wantSerial);
    var linkXml = linkTemplate;
    linkXml = linkXml.replaceFirst(
      RegExp(r'<FROM>[^<]*</FROM>'),
      '<FROM>$refA</FROM>',
    );
    linkXml = linkXml.replaceFirstMapped(
      RegExp(r'(<FROM>[^<]*</FROM>\s*)<PORT>[^<]*</PORT>'),
      (m) => '${m.group(1)}<PORT>${_escapeXml(portA)}</PORT>',
    );
    linkXml = linkXml.replaceFirst(RegExp(r'<TO>[^<]*</TO>'), '<TO>$refB</TO>');
    linkXml = linkXml.replaceFirstMapped(
      RegExp(r'(<TO>[^<]*</TO>\s*)<PORT>[^<]*</PORT>'),
      (m) => '${m.group(1)}<PORT>${_escapeXml(portB)}</PORT>',
    );
    linkXml = linkXml.replaceAllMapped(
      RegExp(r'<([A-Z_]*MEM_ADDR)>[^<]*</\1>'),
      (m) => '<${m.group(1)}>0</${m.group(1)}>',
    );
    linkXml = linkXml.replaceAll(RegExp(r'<DCEDEV>[^<]*</DCEDEV>\s*'), '');
    linkXml = linkXml.replaceAll(RegExp(r'<DCEPORT>[^<]*</DCEPORT>\s*'), '');
    linkXml = linkXml.replaceFirstMapped(
      RegExp(r'(<CABLE>[\s\S]*?<TYPE>)[^<]*(</TYPE>)'),
      (m) => '${m.group(1)}$cableType${m.group(2)}',
    );

    var updatedXml = xmlDoc;
    final emptyLinks = RegExp(r'<LINKS\s*/>');
    if (emptyLinks.hasMatch(updatedXml)) {
      updatedXml = updatedXml.replaceFirst(
        emptyLinks,
        '<LINKS>\n   $linkXml\n  </LINKS>',
      );
    } else {
      final closeLinks = updatedXml.lastIndexOf('</LINKS>');
      if (closeLinks < 0) {
        throw const OnDevicePktFixError('Save has no </LINKS> container.');
      }
      updatedXml =
          '${updatedXml.substring(0, closeLinks)}   $linkXml\n  ${updatedXml.substring(closeLinks)}';
    }

    final summaryText = 'Connect ${devA.name} $portA <-> ${devB.name} $portB';
    return (
      xmlDoc: updatedXml,
      diffs: [
        {
          'device': devA.name,
          'changes': [
            {
              'section': 'Topology',
              'command': summaryText,
              'fixId': '',
              'severity': '',
            },
          ],
          'diff': '+ $summaryText',
        },
      ],
    );
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs})
  _structuralRemoveDevice(String xmlDoc, Map<String, dynamic> op) {
    final targetRaw = '${op['device'] ?? ''}'.trim();
    final parsedDevices = _parsedDevices(xmlDoc);
    final dev = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == targetRaw.toLowerCase(),
      orElse: () => null,
    );
    if (dev == null) {
      throw OnDevicePktFixError('Device `$targetRaw` is not in this save.');
    }
    final span = _findDeviceSpan(xmlDoc, dev.name);
    if (span == null) {
      throw OnDevicePktFixError('Could not locate `${dev.name}` block.');
    }
    final block = xmlDoc.substring(span.$1, span.$2);
    final refId = _readXmlTag(block, 'SAVE_REF_ID') ?? '';
    final physParts = (_readXmlTag(block, 'PHYSICAL') ?? '')
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final leafUuid = physParts.isEmpty ? '' : physParts.last;

    var updatedXml = xmlDoc.substring(0, span.$1) + xmlDoc.substring(span.$2);

    var removedLinks = 0;
    if (refId.isNotEmpty) {
      updatedXml = updatedXml.replaceAllMapped(
        RegExp(r'\s*<LINK(?:\s[^>]*)?>[\s\S]*?</LINK>'),
        (m) {
          final linkFrag = m.group(0)!;
          final fromRef = _readXmlTag(linkFrag, 'FROM') ?? '';
          final toRef = _readXmlTag(linkFrag, 'TO') ?? '';
          if (fromRef == refId || toRef == refId) {
            removedLinks++;
            return '';
          }
          return linkFrag;
        },
      );
    }

    updatedXml = _removePhysicalWorkspaceLeaf(
      updatedXml,
      leafUuid: leafUuid,
      deviceName: dev.name,
    );

    final msg = removedLinks > 0
        ? 'Remove ${dev.name} and $removedLinks connected link(s)'
        : 'Remove ${dev.name}';
    return (
      xmlDoc: updatedXml,
      diffs: [
        {
          'device': dev.name,
          'changes': [
            {
              'section': 'Topology',
              'command': msg,
              'fixId': '',
              'severity': '',
            },
          ],
          'diff': '- $msg',
        },
      ],
    );
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs})
  _structuralRemoveLink(String xmlDoc, Map<String, dynamic> op) {
    final rawFrom = '${op['from'] ?? ''}'.trim();
    final rawTo = '${op['to'] ?? ''}'.trim();
    final fromPort = '${op['fromPort'] ?? ''}'.trim();
    final toPort = '${op['toPort'] ?? ''}'.trim();

    final parsedDevices = _parsedDevices(xmlDoc);
    final devA = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == rawFrom.toLowerCase(),
      orElse: () => null,
    );
    final devB = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == rawTo.toLowerCase(),
      orElse: () => null,
    );
    if (devA == null || devB == null) {
      throw OnDevicePktFixError(
        'Cannot disconnect `$rawFrom` and `$rawTo`: both devices must exist in this save.',
      );
    }
    final spanA = _findDeviceSpan(xmlDoc, devA.name);
    final spanB = _findDeviceSpan(xmlDoc, devB.name);
    if (spanA == null || spanB == null) {
      throw const OnDevicePktFixError('Could not locate `<DEVICE>` blocks.');
    }
    final refA =
        _readXmlTag(xmlDoc.substring(spanA.$1, spanA.$2), 'SAVE_REF_ID') ?? '';
    final refB =
        _readXmlTag(xmlDoc.substring(spanB.$1, spanB.$2), 'SAVE_REF_ID') ?? '';

    var removed = 0;
    final updatedXml = xmlDoc.replaceAllMapped(
      RegExp(r'\s*<LINK(?:\s[^>]*)?>[\s\S]*?</LINK>'),
      (m) {
        final frag = m.group(0)!;
        final f = _readXmlTag(frag, 'FROM') ?? '';
        final t = _readXmlTag(frag, 'TO') ?? '';
        final fPort =
            RegExp(
              r'<FROM>[^<]*</FROM>\s*<PORT>([^<]*)</PORT>',
            ).firstMatch(frag)?.group(1)?.trim() ??
            '';
        final tPort =
            RegExp(
              r'<TO>[^<]*</TO>\s*<PORT>([^<]*)</PORT>',
            ).firstMatch(frag)?.group(1)?.trim() ??
            '';
        final forwardMatch =
            f == refA &&
            t == refB &&
            (fromPort.isEmpty ||
                canonicalInterface(fPort) == canonicalInterface(fromPort)) &&
            (toPort.isEmpty ||
                canonicalInterface(tPort) == canonicalInterface(toPort));
        final reverseMatch =
            f == refB &&
            t == refA &&
            (fromPort.isEmpty ||
                canonicalInterface(tPort) == canonicalInterface(fromPort)) &&
            (toPort.isEmpty ||
                canonicalInterface(fPort) == canonicalInterface(toPort));
        if (forwardMatch || reverseMatch) {
          removed++;
          return '';
        }
        return frag;
      },
    );

    if (removed == 0) {
      throw OnDevicePktFixError(
        'No cable connects `${devA.name}` and `${devB.name}` in this save.',
      );
    }

    final desc = 'Disconnect ${devA.name} <-> ${devB.name} ($removed link(s))';
    return (
      xmlDoc: updatedXml,
      diffs: [
        {
          'device': devA.name,
          'changes': [
            {
              'section': 'Topology',
              'command': desc,
              'fixId': '',
              'severity': '',
            },
          ],
          'diff': '- $desc',
        },
      ],
    );
  }

  static ({String xmlDoc, List<Map<String, dynamic>> diffs})
  _structuralRenameDevice(String xmlDoc, Map<String, dynamic> op) {
    final targetRaw = '${op['device'] ?? ''}'.trim();
    final newName = '${op['newName'] ?? op['name'] ?? ''}'.trim();
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,31}$').hasMatch(newName)) {
      throw OnDevicePktFixError(
        'Invalid device name `$newName`. Start with a letter and use up to 32 letters, digits, `_`, or `-`.',
      );
    }
    final parsedDevices = _parsedDevices(xmlDoc);
    final dev = parsedDevices.cast<SeedDevice?>().firstWhere(
      (d) => d!.name.toLowerCase() == targetRaw.toLowerCase(),
      orElse: () => null,
    );
    if (dev == null) {
      throw OnDevicePktFixError('Device `$targetRaw` is not in this save.');
    }
    if (dev.name == newName) {
      throw OnDevicePktFixError('Device is already named `${dev.name}`.');
    }
    final collision = parsedDevices.any(
      (d) =>
          d.name.toLowerCase() == newName.toLowerCase() && d.name != dev.name,
    );
    if (collision) {
      throw OnDevicePktFixError(
        'A device named `$newName` already exists in this save.',
      );
    }

    final span = _findDeviceSpan(xmlDoc, dev.name);
    if (span == null) {
      throw OnDevicePktFixError('Could not locate `${dev.name}` block.');
    }
    var block = xmlDoc.substring(span.$1, span.$2);
    final physParts = (_readXmlTag(block, 'PHYSICAL') ?? '')
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final leafUuid = physParts.isEmpty ? '' : physParts.last;

    block = block.replaceFirstMapped(
      RegExp('(<NAME(?:\\s[^>]*)?>)\\s*${RegExp.escape(dev.name)}\\s*</NAME>'),
      (m) => '${m.group(1)}${_escapeXml(newName)}</NAME>',
    );
    for (final cfgTag in const ['RUNNINGCONFIG', 'STARTUPCONFIG']) {
      block = block.replaceAllMapped(
        RegExp('<$cfgTag(\\s[^>]*)?>([\\s\\S]*?)</$cfgTag>'),
        (m) {
          final attrs = m.group(1) ?? '';
          final body = m.group(2)!;
          final updatedBody = body.replaceAllMapped(
            RegExp(
              r'(^|<LINE(?:\s[^>]*)?>\s*)hostname\s+\S+',
              caseSensitive: false,
              multiLine: true,
            ),
            (hm) => '${hm.group(1)}hostname $newName',
          );
          return '<$cfgTag$attrs>$updatedBody</$cfgTag>';
        },
      );
    }

    var updatedXml =
        xmlDoc.substring(0, span.$1) + block + xmlDoc.substring(span.$2);

    final pwsRe = RegExp(
      r'<PHYSICALWORKSPACE(?:\s[^>]*)?>[\s\S]*?</PHYSICALWORKSPACE>',
    );
    final pwsMatch = pwsRe.firstMatch(updatedXml);
    if (pwsMatch != null) {
      final parsed = xml.XmlDocument.parse(pwsMatch.group(0)!);
      var pwsChanged = false;
      for (final node in parsed.rootElement.descendantElements) {
        if (node.name.local != 'NODE') continue;
        if (_xmlChildText(node, 'TYPE') != '6') continue;
        final uuid = _xmlChildText(node, 'UUID_STR');
        final nodeName = _xmlChildText(node, 'NAME');
        if ((leafUuid.isNotEmpty && uuid == leafUuid) || nodeName == dev.name) {
          _setXmlChildText(node, 'NAME', newName);
          pwsChanged = true;
        }
      }
      if (pwsChanged) {
        updatedXml =
            updatedXml.substring(0, pwsMatch.start) +
            parsed.rootElement.toXmlString() +
            updatedXml.substring(pwsMatch.end);
      }
    }

    final msg = 'Rename ${dev.name} to $newName';
    return (
      xmlDoc: updatedXml,
      diffs: [
        {
          'device': newName,
          'changes': [
            {
              'section': 'Topology',
              'command': msg,
              'fixId': '',
              'severity': '',
            },
          ],
          'diff': '~ $msg',
        },
      ],
    );
  }

  static int? _logicalCoord(String block, String axis) {
    final m = RegExp(
      r'<LOGICAL(?:\s[^>]*)?>[\s\S]*?</LOGICAL>',
    ).firstMatch(block);
    if (m == null) return null;
    return num.tryParse(_readXmlTag(m.group(0)!, axis) ?? '')?.round();
  }

  static String _setLogicalCoords(
    String block, {
    required int x,
    required int y,
  }) {
    final re = RegExp(r'<LOGICAL(?:\s[^>]*)?>[\s\S]*?</LOGICAL>');
    final m = re.firstMatch(block);
    if (m == null) return block;
    var seg = _replaceOuterTag(m.group(0)!, 'X', '$x');
    seg = _replaceOuterTag(seg, 'Y', '$y');
    return block.substring(0, m.start) + seg + block.substring(m.end);
  }

  static String _nextDeviceName(String role, Set<String> existingLower) {
    final prefix = switch (role) {
      'router' => 'R',
      'switch' => 'SW',
      'server' => 'SRV',
      'laptop' => 'Laptop',
      _ => 'PC',
    };
    var maxNum = 0;
    final pat = RegExp(
      '^${RegExp.escape(prefix.toLowerCase())}(\\d+)\$',
      caseSensitive: false,
    );
    for (final existing in existingLower) {
      final m = pat.firstMatch(existing);
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    var n = maxNum + 1;
    while (existingLower.contains('$prefix$n'.toLowerCase())) {
      n++;
    }
    return '$prefix$n';
  }

  static String _nextUniqueMac(Set<String> usedUpper, {required int seed}) {
    var v = seed;
    while (true) {
      final b2 = ((v >> 16) & 0xFF)
          .toRadixString(16)
          .padLeft(2, '0')
          .toUpperCase();
      final b3 = ((v >> 8) & 0xFF)
          .toRadixString(16)
          .padLeft(2, '0')
          .toUpperCase();
      final b4 = (v & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase();
      final candidate = '000D.$b2$b3.${b4}01'.substring(0, 14);
      final mac = '000D.$b2$b3.${b4}1'.replaceRange(9, 10, '.').length == 14
          ? candidate
          : '000D.$b2$b3.${b4}A';
      final clean =
          RegExp(r'^[0-9A-F]{4}\.[0-9A-F]{4}\.[0-9A-F]{4}$').hasMatch(mac)
          ? mac
          : '000D.${(v & 0xFFFF).toRadixString(16).padLeft(4, '0').toUpperCase()}.${((v * 7 + 13) & 0xFFFF).toRadixString(16).padLeft(4, '0').toUpperCase()}';
      if (usedUpper.add(clean)) return clean;
      v += 97;
    }
  }

  static String _nextUniqueUuid(Set<String> usedUpper, {required int seed}) {
    var n = seed;
    while (true) {
      final hex = sha256.convert(utf8.encode('netbuilder-pws-$n')).toString();
      final u =
          '{${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}}';
      if (usedUpper.add(u.toUpperCase())) return u;
      n++;
    }
  }

  static String _clearClonedHostIps(String block, {required bool setDhcp}) {
    var out = _replaceOuterTag(block, 'GATEWAY', '');
    for (final span in iterPortSpans(out).reversed) {
      var port = out.substring(span.$1, span.$2);
      final type = (_readXmlTag(port, 'TYPE') ?? '').toLowerCase();
      if (type.isEmpty ||
          ['bluetooth', 'console', 'aux', 'modem'].any(type.contains)) {
        continue;
      }
      port = _setXmlTag(port, 'IP', '');
      port = _setXmlTag(port, 'SUBNET', '');
      port = _setXmlTag(port, 'PORT_GATEWAY', '');
      port = _setXmlTag(port, 'PORT_DNS', '');
      if (setDhcp) {
        port = _setXmlTag(port, 'PORT_DHCP_ENABLE', 'true');
      }
      out = out.substring(0, span.$1) + port + out.substring(span.$2);
    }
    return out;
  }

  static String _sanitizeClonedIosConfig(
    String block, {
    required String oldName,
    required String newName,
  }) {
    var out = block;
    for (final tag in ['RUNNINGCONFIG', 'STARTUPCONFIG']) {
      final m = RegExp(
        '<$tag(?:\\s[^>]*)?>(.*?)</$tag>',
        dotAll: true,
      ).firstMatch(out);
      if (m == null) continue;
      final before = _linesOf(m.group(1)!);
      final cleaned = <String>[];
      for (final line in before) {
        final low = line.trim().toLowerCase();
        if (low.startsWith('hostname ')) {
          cleaned.add('hostname $newName');
          continue;
        }
        if (low.startsWith('ip address ') && low != 'ip address dhcp') {
          cleaned.add('no ip address');
          continue;
        }
        cleaned.add(line);
      }
      out = _replaceConfigTag(out, tag, cleaned);
    }
    return out;
  }

  static String _clonePhysicalWorkspaceLeaf(
    String xmlDoc, {
    required String donorUuid,
    required String donorName,
    required String newName,
    required String newUuid,
    required String x,
    required String y,
  }) {
    final pwsRe = RegExp(
      r'<PHYSICALWORKSPACE(?:\s[^>]*)?>[\s\S]*?</PHYSICALWORKSPACE>',
    );
    final pwsMatch = pwsRe.firstMatch(xmlDoc);
    if (pwsMatch == null) return xmlDoc;
    final parsed = xml.XmlDocument.parse(pwsMatch.group(0)!);
    final root = parsed.rootElement;

    xml.XmlElement? donorLeaf;
    xml.XmlElement? parentChildren;
    for (final node in root.descendantElements) {
      if (node.name.local != 'NODE') continue;
      if (_xmlChildText(node, 'TYPE') != '6') continue;
      final uuid = _xmlChildText(node, 'UUID_STR');
      final name = _xmlChildText(node, 'NAME');
      if (uuid == donorUuid || (donorUuid.isEmpty && name == donorName)) {
        donorLeaf = node;
        if (node.parent is xml.XmlElement) {
          parentChildren = node.parent as xml.XmlElement;
        }
        break;
      }
    }
    if (donorLeaf == null || parentChildren == null) return xmlDoc;

    final clone = donorLeaf.copy();
    _setXmlChildText(clone, 'NAME', newName);
    _setXmlChildText(clone, 'UUID_STR', newUuid);
    _setXmlChildText(clone, 'X', x);
    _setXmlChildText(clone, 'Y', y);
    parentChildren.children.add(clone);

    return xmlDoc.substring(0, pwsMatch.start) +
        parsed.rootElement.toXmlString() +
        xmlDoc.substring(pwsMatch.end);
  }

  static String _removePhysicalWorkspaceLeaf(
    String xmlDoc, {
    required String leafUuid,
    required String deviceName,
  }) {
    final pwsRe = RegExp(
      r'<PHYSICALWORKSPACE(?:\s[^>]*)?>[\s\S]*?</PHYSICALWORKSPACE>',
    );
    final pwsMatch = pwsRe.firstMatch(xmlDoc);
    if (pwsMatch == null) return xmlDoc;
    final parsed = xml.XmlDocument.parse(pwsMatch.group(0)!);
    final root = parsed.rootElement;
    final doomed = <xml.XmlElement>[];
    for (final node in root.descendantElements) {
      if (node.name.local != 'NODE') continue;
      if (_xmlChildText(node, 'TYPE') != '6') continue;
      final uuid = _xmlChildText(node, 'UUID_STR');
      final name = _xmlChildText(node, 'NAME');
      if ((leafUuid.isNotEmpty && uuid == leafUuid) || name == deviceName) {
        doomed.add(node);
      }
    }
    for (final d in doomed) {
      d.parent?.children.remove(d);
    }
    return xmlDoc.substring(0, pwsMatch.start) +
        parsed.rootElement.toXmlString() +
        xmlDoc.substring(pwsMatch.end);
  }

  static String _xmlChildText(xml.XmlElement el, String tag) {
    final child = el.getElement(tag);
    return child?.innerText.trim() ?? '';
  }

  static void _setXmlChildText(xml.XmlElement el, String tag, String value) {
    var child = el.getElement(tag);
    if (child == null) {
      child = xml.XmlElement(xml.XmlName.parts(tag));
      el.children.add(child);
    }
    child.children.removeWhere((n) => n is xml.XmlText);
    child.children.add(xml.XmlText(value));
  }

  static Map<String, Set<String>> _cabledPortsByRef(String xmlDoc) {
    final out = <String, Set<String>>{};
    for (final m in RegExp(
      r'<LINK(?:\s[^>]*)?>[\s\S]*?</LINK>',
    ).allMatches(xmlDoc)) {
      final frag = m.group(0)!;
      final fm = RegExp(
        r'<FROM>([^<]*)</FROM>\s*<PORT>([^<]*)</PORT>',
      ).firstMatch(frag);
      if (fm != null) {
        final ref = fm.group(1)!.trim();
        final port = fm.group(2)!.trim();
        if (ref.isNotEmpty && port.isNotEmpty) {
          (out[ref] ??= {}).add(canonicalInterface(port));
        }
      }
      final tm = RegExp(
        r'<TO>([^<]*)</TO>\s*<PORT>([^<]*)</PORT>',
      ).firstMatch(frag);
      if (tm != null) {
        final ref = tm.group(1)!.trim();
        final port = tm.group(2)!.trim();
        if (ref.isNotEmpty && port.isNotEmpty) {
          (out[ref] ??= {}).add(canonicalInterface(port));
        }
      }
    }
    return out;
  }

  static List<SeedDevice> _parsedDevices(String xmlDoc) => [
    for (final block in SeedLibrary.deviceBlocksOf(xmlDoc))
      ?SeedLibrary.deviceFromBlock(block),
  ];

  static String _pickPortForLink(
    String block,
    SeedDevice device,
    String refId,
    Set<String> usedCanonPorts, {
    required String requested,
    required bool wantSerial,
  }) {
    final cfgMatch = RegExp(
      r'<RUNNINGCONFIG(?:\s[^>]*)?>(.*?)</RUNNINGCONFIG>',
      dotAll: true,
    ).firstMatch(block);
    final cfgLines = _linesOf(cfgMatch?.group(1) ?? '');
    final cfgNames = <String>[];
    for (final line in cfgLines) {
      final im = _ifaceRe.firstMatch(line);
      if (im == null) continue;
      final name = normalizePortName(im.group(1)!);
      if (name.contains('.') ||
          name.toLowerCase().startsWith('vlan') ||
          name.toLowerCase().startsWith('loopback')) {
        continue;
      }
      if (!cfgNames.any(
        (c) => canonicalInterface(c) == canonicalInterface(name),
      )) {
        cfgNames.add(name);
      }
    }

    if (requested.isNotEmpty) {
      final normReq = normalizePortName(requested);
      final canonReq = canonicalInterface(normReq);
      if (usedCanonPorts.contains(canonReq)) {
        throw OnDevicePktFixError(
          '${device.name} port `$normReq` already has a cable connected.',
        );
      }
      for (final c in cfgNames) {
        if (canonicalInterface(c) == canonReq) return c;
      }
      return normReq;
    }

    final candidates = <String>[];
    for (final span in iterPortSpans(block)) {
      final frag = block.substring(span.$1, span.$2);
      final type = (_readXmlTag(frag, 'TYPE') ?? '').toLowerCase();
      if (type.isEmpty) continue;
      if (['bluetooth', 'console', 'aux', 'modem'].any(type.contains)) continue;
      final isSerial = type.contains('serial');
      if (wantSerial != isSerial) continue;
      final explicitName = (_readXmlTag(frag, 'NAME') ?? '').trim();
      if (explicitName.isNotEmpty) {
        candidates.add(normalizePortName(explicitName));
      }
    }
    for (final c in cfgNames) {
      final isSerial = c.toLowerCase().startsWith('serial');
      if (wantSerial != isSerial) continue;
      if (!candidates.any(
        (x) => canonicalInterface(x) == canonicalInterface(c),
      )) {
        candidates.add(c);
      }
    }
    if (candidates.isEmpty) {
      if (wantSerial) {
        candidates.addAll([
          'Serial0/0/0',
          'Serial0/0/1',
          'Serial0/1/0',
          'Serial0/1/1',
        ]);
      } else {
        final role = device.type.toLowerCase();
        if (role == 'pc' || role == 'laptop' || role == 'server') {
          candidates.add('FastEthernet0');
        } else if (role == 'switch') {
          for (var n = 1; n <= 24; n++) {
            candidates.add('FastEthernet0/$n');
          }
          candidates.addAll(['GigabitEthernet0/1', 'GigabitEthernet0/2']);
        } else {
          candidates.addAll([
            'GigabitEthernet0/0',
            'GigabitEthernet0/1',
            'GigabitEthernet0/2',
          ]);
        }
      }
    }

    for (final cand in candidates) {
      if (!usedCanonPorts.contains(canonicalInterface(cand))) {
        return cand;
      }
    }
    throw OnDevicePktFixError(
      '${device.name} has no free ${wantSerial ? 'serial' : 'Ethernet'} port remaining.',
    );
  }

  static String _cablePeerGroup(String type) {
    final t = type.toLowerCase();
    if (t == 'switch' || t == 'ap' || t == 'hub') return 'dce-switch';
    return 'dte-endpoint';
  }

  static String _findLinkTemplate(String xmlDoc, {required bool wantSerial}) {
    final links = [
      for (final m in RegExp(
        r'<LINK(?:\s[^>]*)?>[\s\S]*?</LINK>',
      ).allMatches(xmlDoc))
        m.group(0)!,
    ];
    if (links.isNotEmpty) {
      for (final l in links) {
        final hasSerial = l.contains('eSerial');
        if (wantSerial == hasSerial) return l;
      }
      return links.first;
    }
    final type = wantSerial ? 'eSerial' : 'eStraightThrough';
    return '<LINK><TYPE>eCopper</TYPE><CABLE><LENGTH>2</LENGTH><FUNCTIONAL>true</FUNCTIONAL><THROUGH>0</THROUGH><TYPE>$type</TYPE><FROM>save-ref-id:1</FROM><PORT>FastEthernet0</PORT><TO>save-ref-id:2</TO><PORT>FastEthernet0/1</PORT></CABLE></LINK>';
  }
}

class _ConfigSection {
  final String? header;
  final List<String> body;
  String terminator;

  _ConfigSection(this.header, this.body, {this.terminator = 'exit'});
}
