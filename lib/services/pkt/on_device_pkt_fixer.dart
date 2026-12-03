import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../labs/lab_evidence.dart';
import 'on_device_pkt_builder.dart';
import 'pkt_capture_analysis.dart';
import 'pkt_codec.dart';
import 'pkt_engine_builder.dart';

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
  }) => Isolate.run(
    () => applyFixes(
      sourcePath: sourcePath,
      fixes: fixes,
      outDir: outDir,
      outName: outName,
      project: project,
    ),
  );

  /// Applies ONLY the approved [fixes] to a copy of [sourcePath] inside [outDir].
  static Map<String, dynamic> applyFixes({
    required String sourcePath,
    required List<Map<String, dynamic>> fixes,
    required Directory outDir,
    String outName = '',
    String project = '',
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

    final byDevice = <String, List<Map<String, dynamic>>>{};
    for (final fix in fixes) {
      final device = '${fix['device'] ?? ''}'.trim();
      if (device.isEmpty) {
        throw const OnDevicePktFixError('An approved fix names no device.');
      }
      byDevice.putIfAbsent(device, () => []).add(fix);
    }

    final diffs = <Map<String, dynamic>>[];
    var updatedXml = doc;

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
      if (cfgMatch == null && emptyCfgMatch == null) {
        throw OnDevicePktFixError(
          '$device has no saved CLI configuration to change.',
        );
      }

      final beforeLines = _linesOf(cfgMatch?.group(1) ?? '');
      var workingLines = List<String>.from(beforeLines);
      final changeRows = <Map<String, dynamic>>[];
      final portSyncQueue =
          <({String iface, bool? up, String? ip, String? mask})>[];
      final addedVlans = <int>{};

      for (final fix in entry.value) {
        final cli = [
          for (final item in (fix['fix_cli'] as List? ?? const []))
            if (item.toString().trim().isNotEmpty) item.toString().trim(),
        ];
        if (cli.isEmpty) {
          throw OnDevicePktFixError(
            'Approved fix on $device carries no commands to apply.',
          );
        }
        final applied = _applyCliBatch(workingLines, cli);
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

      final configChanged = !_listEquals(beforeLines, workingLines);
      if (configChanged) {
        block = _replaceConfigTag(block, 'RUNNINGCONFIG', workingLines);
        if (RegExp(
              r'<STARTUPCONFIG(?:\s[^>]*)?>(.*?)</STARTUPCONFIG>',
              dotAll: true,
            ).hasMatch(block) ||
            RegExp(r'<STARTUPCONFIG\s*/>').hasMatch(block)) {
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
        'configChanged': configChanged,
        'changes': changeRows,
        'diff': _simpleDiff(beforeLines, workingLines),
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
    final verification = verifyRepairBytes(
      beforeBytes: rawBytes,
      afterBytes: readBack,
      findingIds: findingIds,
      beforePath: trimmedSource,
      afterPath: outFile.path,
      project: project,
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
    final summary = verified
        ? '${resolved.length} targeted '
              '${resolved.length == 1 ? 'finding' : 'findings'} cleared '
              'with no new faults introduced.'
        : '${resolved.length} cleared, ${remaining.length} still present'
              '${newCount > 0 ? ', $newCount new finding(s)' : ''}.';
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
        r'<NAME\s+translate="true">([^<]*)</NAME>',
      ).firstMatch(block);
      final rawName = nameMatch?.group(1)?.trim() ?? '';
      if (rawName == deviceName) {
        return (match.start, match.end);
      }
    }
    return null;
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
    bool? up,
    String? ip,
    String? mask,
  }) {
    final targetFamily = _portFamily(normalizePortName(targetIface));
    if (targetFamily.isEmpty) return block;
    final physicalNames = <String>[];
    for (final line in configLines) {
      final m = _ifaceRe.firstMatch(line);
      if (m == null) continue;
      final name = m.group(1)!;
      if (name.contains('.')) continue;
      if (_portFamily(normalizePortName(name)) == targetFamily) {
        physicalNames.add(canonicalInterface(name));
      }
    }
    final ordinal = physicalNames.indexOf(canonicalInterface(targetIface));
    if (ordinal < 0) return block;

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
    if (spans.length != physicalNames.length || ordinal >= spans.length) {
      return block;
    }
    final targetSpan = spans[ordinal];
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
  _applyCliBatch(List<String> initialLines, List<String> cli) {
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
        final merged = _mergeLine(section.body, cmd);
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
          RegExp(r'^line\s+', caseSensitive: false).hasMatch(line)) {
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
    String rawCommand,
  ) {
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
    final family = words.length >= 2 ? '${words[0]} ${words[1]}' : low;
    final isReplaceable = _replaceFamilies.contains(family);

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
}

class _ConfigSection {
  final String? header;
  final List<String> body;
  String terminator;

  _ConfigSection(this.header, this.body, {this.terminator = 'exit'});
}
