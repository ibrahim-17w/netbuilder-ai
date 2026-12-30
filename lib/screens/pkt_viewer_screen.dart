import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:io';
import '../services/pkt/on_device_pkt_fixer.dart';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import '../widgets/pkt_logical_drawing_notice.dart';
import '../widgets/pkt_ping_evidence_panel.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/config_auditor_service.dart';
import '../services/config_explainer.dart';
import '../services/engineering_doc_export_service.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_evidence.dart';
import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/network_tools.dart';
import '../services/protocol_state.dart';
import '../services/packet_tracer_locator.dart';
import '../services/pkt_handoff_receipt.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/pkt/pkt_layout_editor.dart';
import '../services/pkt/pkt_workspace_editor.dart';
import 'expand_department.dart' show digits;
import '../services/pkt_analysis_chat.dart';
import '../services/pkt_plan_import_service.dart';
import '../services/pkt_semantic_verifier.dart';
import '../services/request_understanding/saved_artifact_audit.dart';
import '../services/pkt_scan_diff.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/config_audit_dialog.dart';
import '../widgets/engineering_docs_dialog.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/pkt_saved_trunk_repair_panel.dart';
import '../widgets/saved_hop_decision_note.dart';
import '../widgets/topology_canvas.dart';
import 'chat_screen.dart';
import 'pkt_workspace_controls.dart';

enum _ViewerTool { inspect, layout, ping, connect, place }

typedef _OpenedLab = ({
  LabFileInspection file,
  ImportedPktPlan? drawing,
  String? drawingError,
});
typedef _EditRevision = ({_OpenedLab? edited, Map<String, Offset> moves});

typedef _PingEndpoint = ({String device, String? ip});

/// Opens a saved topology for inspection, layout editing and offline checks.
class PktViewerScreen extends StatefulWidget {
  /// The built file this viewer is looking at - named in the header so a
  /// viewer opened for `office-lab.pkt` can be told apart from one opened
  /// for an earlier build.
  final String filePath;

  /// Optional display filename (for example when opening a cached copy of an
  /// Android `content://` URI whose path carries a timestamp prefix).
  final String? displayName;

  /// The plan the conversation holds (restored with the session, so a
  /// reopened chat still has it).
  final NetworkIntent? intent;

  /// The as-built canvas positions the engine echoed back
  /// (`layout.positions`, `[x, y]` per device name). Null or partial is
  /// fine: the canvas lays out whatever is missing.
  final Map<String, Offset>? positions;
  final List<String> buildWarnings;

  /// Optional callback invoked when the user taps "Inspect & fix in chat".
  /// Defaults to pushing a chat screen bound to the decoded file.
  final void Function(LabFileInspection file, String filePath)? onOpenInChat;

  /// Optional callback invoked when the user taps a device-specific Quick Action
  /// chip inside the decoded device inspector sheet.
  final void Function(
    LabFileInspection file,
    String filePath,
    String initialDraft,
  )?
  onQuickActionInChat;

  const PktViewerScreen({
    super.key,
    required this.filePath,
    required this.intent,
    this.displayName,
    this.positions,
    this.buildWarnings = const [],
    this.onOpenInChat,
    this.onQuickActionInChat,
  });

  @override
  State<PktViewerScreen> createState() => _PktViewerScreenState();
}

class _PktViewerScreenState extends State<PktViewerScreen> {
  late Future<_OpenedLab> _read;
  _OpenedLab? _edited;
  _OpenedLab? _original;
  String? _selectedNode;
  _ViewerTool _tool = _ViewerTool.inspect;
  Map<String, Offset> _moves = const {};
  _EditRevision _exported = (edited: null, moves: const {});
  final _undo = <_EditRevision>[];
  final _redo = <_EditRevision>[];
  PktCableEnd? _cableFrom;
  LabLink? _replacement;
  String? _placingRole;
  bool _editing = false;
  int _traceStep = -1;
  Timer? _traceTimer;
  final _layoutSelection = <String>{};
  _PingEndpoint? _source;
  _PingEndpoint? _destination;
  PktAnalysisReply? _ping;
  bool _saving = false;

  // Cached derived state per (decoded file hash, intent revision) so taps and
  // 900ms trace playback ticks do not re-run compatibility/protocol checks.
  _OpenedLab? _cachedResultRef;
  NetworkIntent? _cachedIntentRef;
  PktCompatibilityReport? _cachedReport;
  Map<String, List<String>> _cachedIssues = const {};
  List<String> _cachedDesignChecks = const [];
  List<String> _cachedWarnings = const [];
  Set<(String, String)> _cachedDownIfaces = const {};
  Map<(String, String), StpPortRole> _cachedStpRoles = const {};
  Map<(String, String), OspfAdjacency> _cachedOspfAdjacency = const {};

  void _ensureDerivedCaches(_OpenedLab? result, NetworkIntent? intent) {
    if (_cachedResultRef == result && identical(_cachedIntentRef, intent)) {
      return;
    }
    _cachedResultRef = result;
    _cachedIntentRef = intent;
    _cachedReport = result == null
        ? null
        : PktCompatibilityReport.fromInspection(
            result.file,
            extraLimitations: [
              if (result.drawingError != null)
                'The saved file decoded but its topology could not be drawn: ${result.drawingError}',
            ],
          );
    _cachedIssues = result == null
        ? const <String, List<String>>{}
        : _nodeIssuesFor(result.file);
    _cachedDesignChecks = result == null
        ? const <String>[]
        : PktAnalysisChat.designChecks(
            PktAnalysisChat.snapshot(
              result.file.audit,
              path: '',
              name: _fileName,
            ),
          );
    final evidence = result?.file.evidence;
    final devices = evidence?.devices.length ?? intent?.nodes.length;
    final links = evidence?.links.length ?? intent?.links.length;
    _cachedWarnings = {
      ...widget.buildWarnings,
      if (evidence != null && !evidence.inventoryComplete)
        'Some saved records could not be decoded.',
      if (evidence != null &&
          (intent?.nodes.length != devices || intent?.links.length != links))
        'Some decoded devices or links are omitted from the diagram.',
      ?result?.drawingError,
      if (result != null)
        for (final entry
            in (result.file.audit['findings'] as List? ?? const []))
          entry.toString(),
    }.toList();
    _cachedDownIfaces = {
      if (result != null)
        for (final dev in result.file.evidence.devices)
          for (final iface in dev.parsed.interfaces.values)
            if (iface.isShutdown) (dev.name, canonicalInterface(iface.name)),
    };
    _cachedStpRoles = intent == null ? const {} : computeStpRoles(intent);
    _cachedOspfAdjacency = intent == null
        ? const {}
        : computeOspfAdjacency(intent);
  }

  _EditRevision get _current => (edited: _edited, moves: _moves);
  bool get _hasChanges => _edited != null || _moves.isNotEmpty;
  bool get _unsaved =>
      _hasChanges &&
      (_edited?.file.hash != _exported.edited?.file.hash ||
          !mapEquals(_moves, _exported.moves));
  bool get _busy => _editing || _saving;

  @override
  void initState() {
    super.initState();
    _read = _readFile();
  }

  @override
  void dispose() {
    _traceTimer?.cancel();
    super.dispose();
  }

  void _toggleTracePlayback(int edgeCount) {
    if (_traceTimer != null) {
      _traceTimer?.cancel();
      setState(() => _traceTimer = null);
      return;
    }
    if (edgeCount <= 0) return;
    if (_traceStep < 0 || _traceStep >= edgeCount) {
      setState(() => _traceStep = 0);
    }
    _traceTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_traceStep + 1 < edgeCount) {
        setState(() => _traceStep++);
      } else {
        t.cancel();
        setState(() => _traceTimer = null);
      }
    });
    setState(() {});
  }

  void _startTraceFrom(LabFileInspection file, String deviceName) {
    _traceTimer?.cancel();
    setState(() {
      _traceTimer = null;
      _tool = _ViewerTool.ping;
      _source = (device: deviceName, ip: null);
      _destination = null;
      _ping = null;
      _traceStep = -1;
    });
    _selectPingEndpoint(file);
  }

  @override
  void didUpdateWidget(covariant PktViewerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath ||
        oldWidget.displayName != widget.displayName) {
      _selectedNode = null;
      _tool = _ViewerTool.inspect;
      _moves = const {};
      _original = _edited = null;
      _exported = (edited: null, moves: const {});
      _cableFrom = null;
      _replacement = null;
      _placingRole = null;
      _editing = false;
      _traceTimer?.cancel();
      _traceTimer = null;
      _traceStep = -1;
      _undo.clear();
      _redo.clear();
      _layoutSelection.clear();
      _source = _destination = null;
      _ping = null;
      _saving = false;
      _read = _readFile();
    }
  }

  void _acceptRevision(_EditRevision next) {
    setState(() {
      _undo.add(_current);
      // Retain layout history while bounding the size of inspected backups.
      while (_undo.length > 40 ||
          _undo.length > 1 &&
              _undo
                      .map((item) => item.edited?.file)
                      .nonNulls
                      .toSet()
                      .fold<int>(
                        0,
                        (bytes, file) => bytes + file.bytes.length,
                      ) >
                  48 * 1024 * 1024) {
        _undo.removeAt(0);
      }
      _restoreRevision(next);
      _redo.clear();
    });
  }

  void _restoreRevision(_EditRevision revision) {
    if (_edited != revision.edited) {
      _source = _destination = null;
      _ping = null;
      _traceStep = -1;
      _selectedNode = null;
      _cableFrom = null;
      _replacement = null;
      _layoutSelection.clear();
    }
    _edited = revision.edited;
    _moves = revision.moves;
  }

  void _undoEdit() {
    if (_undo.isEmpty || _busy) return;
    setState(() {
      _redo.add(_current);
      _restoreRevision(_undo.removeLast());
    });
  }

  void _redoEdit() {
    if (_redo.isEmpty || _busy) return;
    setState(() {
      _undo.add(_current);
      _restoreRevision(_redo.removeLast());
    });
  }

  Future<void> _iosEditor(
    LabFileInspection file,
    String name,
    bool startup,
  ) async {
    final revision = _read;
    final bytes = file.bytes;
    try {
      final original = await OnDevicePktFixer.readIosText(bytes, name, startup);
      if (!mounted || _read != revision) return;
      final ar = Localizations.localeOf(context).languageCode == 'ar';
      var draft = original;
      var preview = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            final old = original.split('\n'), lines = draft.split('\n');
            return AlertDialog(
              title: Text(
                '$name · ${startup ? "startup-config" : "running-config"}',
              ),
              content: SizedBox(
                width: 720,
                height: 480,
                child: Column(
                  children: [
                    Text(
                      ar
                          ? 'تعديل نص IOS فقط. لا تتغير إعدادات المنافذ المنفصلة. احتفظ بعلامات الأسطر الخاصة.'
                          : 'IOS text only. Separate hardware fields stay unchanged. Keep private markers.',
                    ),
                    Expanded(
                      child: preview
                          ? ListView(
                              children: [
                                for (
                                  var i = 0;
                                  i < lines.length || i < old.length;
                                  i++
                                )
                                  if (old.elementAtOrNull(i) !=
                                      lines.elementAtOrNull(i))
                                    SelectableText(
                                      '${i + 1}  − ${old.elementAtOrNull(i) ?? ""}\n    + ${lines.elementAtOrNull(i) ?? ""}',
                                      textDirection: TextDirection.ltr,
                                    ),
                              ],
                            )
                          : TextFormField(
                              initialValue: draft,
                              onChanged: (v) => draft = v,
                              expands: true,
                              minLines: null,
                              maxLines: null,
                              textDirection: TextDirection.ltr,
                              autocorrect: false,
                              enableSuggestions: false,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 13,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
                ),
                if (preview)
                  TextButton(
                    onPressed: () => update(() => preview = false),
                    child: Text(ar ? 'تعديل' : 'Edit'),
                  ),
                FilledButton(
                  onPressed: () {
                    if (preview) {
                      Navigator.pop(ctx, true);
                    } else if (draft != original) {
                      update(() => preview = true);
                    }
                  },
                  child: Text(
                    preview
                        ? (ar ? 'تطبيق' : 'Apply')
                        : (ar ? 'معاينة' : 'Preview'),
                  ),
                ),
              ],
            );
          },
        ),
      );
      if (confirmed != true || !mounted || revision != _read) return;
      await _editFile(() async {
        final edited = await OnDevicePktFixer.writeIosText(
          bytes,
          name,
          draft,
          startup,
        );
        final next = await LabSubmissionService.inspectBytes(edited, file.name);
        if (next.evidence.device(name) == null ||
            next.evidence.devices.length != file.evidence.devices.length) {
          throw const FormatException('Device inventory mismatch.');
        }
        return next;
      });
    } catch (e) {
      if (mounted && revision == _read) _notice(e.toString());
    }
  }

  Future<void> _editFile(Future<LabFileInspection> Function() edit) async {
    if (_busy) return;
    final revision = _read;
    setState(() => _editing = true);
    try {
      final file = await edit();
      if (!mounted || _read != revision) return;
      final drawing = await _drawFile(file);
      if (!mounted || _read != revision) return;
      if (drawing.drawing == null) {
        _notice('The edited topology could not be drawn.');
        return;
      }
      _acceptRevision((edited: drawing, moves: _moves));
      if (_tool == _ViewerTool.place) _switchTool(_ViewerTool.inspect);
    } catch (error) {
      if (mounted && _read == revision) _notice(error.toString());
    } finally {
      if (mounted && _read == revision) setState(() => _editing = false);
    }
  }

  void _move(
    Map<String, Offset> positions,
    Map<String, Offset?> originalLayout,
  ) {
    if (_busy || positions.isEmpty) return;
    final next = Map<String, Offset>.of(_moves);
    for (final entry in positions.entries) {
      final original = originalLayout[entry.key];
      if (original == null) continue;
      if ((entry.value - original).distance < 0.01) {
        next.remove(entry.key);
      } else {
        next[entry.key] = entry.value;
      }
    }
    _acceptRevision((edited: _edited, moves: next));
  }

  void _selectForLayout(String name) => setState(() {
    if (!_layoutSelection.remove(name)) _layoutSelection.add(name);
  });

  Future<void> _saveLayout(LabFileInspection file) async {
    if (_busy) return;
    final edited = _current;
    final moves = Map<String, Offset>.of(_moves);
    final sourcePath = widget.filePath;
    final revision = _read;
    setState(() => _saving = true);
    Directory? directory;
    try {
      final bytes = await PktLayoutEditor.moveDevices(file.bytes, moves);
      if (!mounted || _read != revision) return;
      directory = await Directory.systemTemp.createTemp('netbuilder-layout-');
      final copy = await File(
        '${directory.path}/layout.pkt',
      ).writeAsBytes(bytes);
      final name = file.name.replaceFirst(
        RegExp(r'\.pkt$', caseSensitive: false),
        '',
      );
      final result = await PktExportService.saveToChosenFolder(
        copy,
        suggestedName: _edited == null
            ? '$name-layout.pkt'
            : '$name-edited.pkt',
        protectedPath: sourcePath,
      );
      if (!mounted || _read != revision) return;
      if (!result.cancelled && !result.failed) {
        setState(() => _exported = edited);
      }
      if (result.failed || !result.cancelled) {
        _notice(
          result.failed
              ? result.message
              : result.readBackVerified
              ? '${result.message} Saved bytes matched. Packet Tracer not verified.'
              : '${result.message} Reopen the copy to verify the saved bytes.',
        );
      }
    } catch (error) {
      if (mounted && _read == revision) {
        _notice('Could not save the edited copy. $error');
      }
    } finally {
      try {
        await directory?.delete(recursive: true);
      } on FileSystemException {
        // The operating system can reclaim the temporary export.
      }
      if (mounted && _read == revision) setState(() => _saving = false);
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _discardChanges() async {
    if (_saving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const LocalizedLabel(
          'Discard unsaved lab changes?',
          'تجاهل تغييرات المختبر غير المحفوظة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const LocalizedLabel('Keep editing', 'متابعة التعديل'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const LocalizedLabel('Discard', 'تجاهل'),
          ),
        ],
      ),
    );
    if (!mounted || discard != true) return;
    setState(() => _restoreRevision(_exported));
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  void _switchTool(_ViewerTool tool) => setState(() {
    _tool = tool;
    _selectedNode = null;
    _layoutSelection.clear();
    _cableFrom = null;
    _replacement = null;
    _placingRole = null;
  });

  Future<void> _chooseCablePort(LabFileInspection file, String device) async {
    if (_busy || _cableFrom?.device == device) return;
    final revision = _current;
    final available = PktWorkspaceEditor.freePorts(
      file.evidence,
      device,
      replacing: _replacement,
    );
    if (available.isEmpty) {
      _notice('$device has no available saved Ethernet ports.');
      return;
    }
    final selected = await showPktPortPicker(context, device, available);
    if (!mounted || _current != revision || selected == null) return;
    final end = (device: device, port: selected);
    final from = _cableFrom;
    if (from == null) {
      setState(() => _cableFrom = end);
      return;
    }
    await _editFile(
      () => PktWorkspaceEditor.editCable(
        file,
        replacing: _replacement,
        from: from,
        to: end,
      ),
    );
  }

  Future<void> _showCable(LabFileInspection file, LabLink link) async {
    final canEdit =
        !_busy && PktWorkspaceEditor.canEditCable(file.evidence, link);
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const LocalizedLabel('Cable details', 'تفاصيل الكابل'),
        content: Text(
          '${link.a} · ${link.aIf}\n${link.b} · ${link.bIf}\n${link.cable}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
          if (canEdit) ...[
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'disconnect'),
              child: const LocalizedLabel('Disconnect', 'قطع الاتصال'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, 'reconnect'),
              child: const LocalizedLabel('Reconnect', 'إعادة التوصيل'),
            ),
          ],
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'disconnect') {
      await _editFile(
        () => PktWorkspaceEditor.editCable(file, replacing: link),
      );
    } else {
      _switchTool(_ViewerTool.connect);
      setState(() => _replacement = link);
    }
  }

  void _showCables(LabFileInspection file) {
    _showFilePanel(
      'Cables',
      Builder(
        builder: (sheet) => Column(
          children: [
            for (final link in file.evidence.links)
              ListTile(
                leading: const Icon(Icons.cable),
                title: Text('${link.a} ↔ ${link.b}'),
                subtitle: Text('${link.aIf} ↔ ${link.bIf}'),
                onTap: () {
                  Navigator.pop(sheet);
                  _showCable(file, link);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editHost(LabFileInspection file, LabDevice device) async {
    final revision = _current;
    final port = PktWorkspaceEditor.ethernetPorts(device).values.single;
    final settings = await showPktHostSettings(context, device, port);
    if (!mounted || _current != revision || settings == null) return;
    await _editFile(
      () => PktWorkspaceEditor.editHost(
        file,
        device.name,
        dhcp: settings.dhcp,
        ip: settings.ip,
        mask: settings.mask,
        gateway: settings.gateway,
      ),
    );
  }

  Future<void> _editSwitchport(
    LabFileInspection file,
    LabDevice device,
    LabInterface port,
  ) async {
    final revision = _current;
    final settings = await showPktSwitchportSettings(context, device, port);
    if (!mounted || _current != revision || settings == null) return;
    await _editFile(
      () => PktWorkspaceEditor.editSwitchPort(
        file,
        device.name,
        port.name,
        enabled: settings.enabled,
        mode: settings.mode,
        vlans: settings.vlans,
      ),
    );
  }

  void _showDevicePalette(LabFileInspection file) {
    _showFilePanel(
      'Add a device',
      Builder(
        builder: (sheet) => Column(
          children: [
            for (final (role, name) in [
              ('pc', 'PC'),
              ('switch', 'Switch'),
              ('router', 'Router'),
            ])
              ListTile(
                enabled: file.evidence.devices.any(
                  (device) => device.kind == role,
                ),
                leading: Icon(_deviceIcon(role)),
                title: Text(name),
                onTap:
                    file.evidence.devices.any((device) => device.kind == role)
                    ? () {
                        Navigator.pop(sheet);
                        _switchTool(_ViewerTool.place);
                        setState(() => _placingRole = role);
                      }
                    : null,
              ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: LocalizedLabel(
                'Available devices use hardware already present in this file.',
                'تستخدم الأجهزة المتاحة عتادًا موجودًا في هذا الملف.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _tapCanvas(LabFileInspection file, NetLink? link, Offset position) {
    if (_busy) return;
    if (_placingRole case final role?) {
      _editFile(() => PktWorkspaceEditor.placeDevice(file, role, position));
      return;
    }
    if (link == null) return;
    final target = file.evidence.links
        .where(
          (saved) =>
              saved.a == link.a &&
              saved.b == link.b &&
              canonicalInterface(saved.aIf) == canonicalInterface(link.aIf) &&
              canonicalInterface(saved.bIf) == canonicalInterface(link.bIf),
        )
        .firstOrNull;
    if (target != null) _showCable(file, target);
  }

  List<String> _addresses(LabDevice device) => {
    for (final row in device.ports) '${row['ip'] ?? ''}'.trim(),
    for (final iface in device.parsed.interfaces.values)
      if (iface.ipCidr case final cidr?) cidr.split('/').first,
  }.where((ip) => ip != '0.0.0.0' && NetworkTools.ipToInt(ip) != null).toList();

  Future<_PingEndpoint?> _findDevice(
    LabFileInspection file, {
    required String title,
    bool chooseAddress = false,
    String? only,
    String? exclude,
  }) {
    final entries = [
      for (final device in file.evidence.devices)
        if ((only == null || device.name == only) && device.name != exclude)
          for (final ip
              in chooseAddress && _addresses(device).isNotEmpty
                  ? _addresses(device)
                  : <String?>[null])
            (
              device: device.name,
              ip: ip,
              type: device.type,
              model: device.model,
            ),
    ];
    var query = '';
    return showModalBottomSheet<_PingEndpoint>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: FractionallySizedBox(
            heightFactor: 0.85,
            child: StatefulBuilder(
              builder: (context, update) {
                final matches = entries
                    .where(
                      (item) =>
                          '${item.device} ${item.type} ${item.model} ${item.ip ?? ''}'
                              .toLowerCase()
                              .contains(query),
                    )
                    .toList();
                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Center(
                        child: Text(
                          title,
                          style: Theme.of(sheet).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if (only == null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: TextField(
                            autocorrect: false,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              labelText: chooseAddress
                                  ? 'Device name or IPv4 address'
                                  : 'Device name or model',
                            ),
                            onChanged: (value) => update(
                              () => query = value.trim().toLowerCase(),
                            ),
                          ),
                        ),
                      ),
                    if (matches.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: LocalizedLabel(
                            'No matching devices',
                            'لا توجد أجهزة مطابقة',
                          ),
                        ),
                      )
                    else
                      SliverList.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final item = matches[index];
                          return ListTile(
                            leading: Icon(_deviceIcon(item.type)),
                            title: Text(item.device),
                            subtitle: Text(item.ip ?? item.model),
                            onTap: () => Navigator.of(
                              sheet,
                            ).pop((device: item.device, ip: item.ip)),
                          );
                        },
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _selectPingEndpoint(
    LabFileInspection file, {
    bool source = false,
    String? device,
  }) async {
    final revision = _read;
    final single = device == null ? null : file.evidence.device(device);
    final ips = single == null ? const <String>[] : _addresses(single);
    final endpoint = single != null && ips.length <= 1
        ? (device: single.name, ip: ips.firstOrNull)
        : await _findDevice(
            file,
            title: source ? 'Choose the source' : 'Choose the destination',
            only: device,
            exclude: source ? null : _source?.device,
            chooseAddress: true,
          );
    if (!mounted || _read != revision || endpoint == null) return;
    if (source || _source == null) {
      setState(() {
        _tool = _ViewerTool.ping;
        _source = endpoint;
        _destination = null;
        _ping = null;
        _traceStep = -1;
      });
      return;
    }
    final from = _source!;
    if (from.device == endpoint.device) {
      _notice('Choose a different destination device.');
      return;
    }
    final analysis = PktAnalysisChat.snapshot(
      file.audit,
      path: '',
      name: file.name,
      forPing: true,
    );
    final reply = PktAnalysisChat.checkPing(
      analysis,
      source: from.device,
      sourceIp: from.ip,
      destination: endpoint.device,
      destinationIp: endpoint.ip,
    );
    setState(() {
      _destination = endpoint;
      _ping = reply;
      _traceStep = -1;
    });
  }

  String _pingLabel(PktAnalysisReply reply) => switch (reply.pingStatus) {
    PktPingStatus.likelyReachable => 'Likely reachable',
    PktPingStatus.blocked => 'Blocked',
    PktPingStatus.inconclusive => 'Inconclusive',
  };

  void _showPingResult(PktAnalysisReply reply) {
    final file = (_edited ?? _original)?.file;
    final from = _source, to = _destination;
    _showFilePanel(
      'Offline IPv4 ping check',
      Builder(
        builder: (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_pingLabel(reply)),
            if (reply.pingPath.isNotEmpty)
              LocalizedLabel.message(
                'Saved cable path: {0}',
                'مسار الكابلات المحفوظ — {0}',
                ['${reply.pingPath.join(' → ')}'],
              ),
            const SizedBox(height: 12),
            SelectableText(reply.text.replaceAll('**', '').replaceAll('`', '')),
            const SizedBox(height: 12),
            const LocalizedLabel(
              'Estimated from the lab configuration. No ICMP packets were sent.',
              'تقدير من إعدادات المختبر دون إرسال حزم ICMP.',
            ),
            if (reply.pingPath.length > 1)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  setState(() => _traceStep = 0);
                },
                icon: const Icon(Icons.skip_next),
                label: const LocalizedLabel(
                  'Step through trace',
                  'تتبّع المسار خطوة بخطوة',
                ),
              ),
            if (!_hasChanges &&
                file != null &&
                from != null &&
                to != null &&
                reply.pingStatus == PktPingStatus.blocked)
              PktSavedTrunkRepairPanel(
                file: file,
                source: from.device,
                destination: to.device,
                sourceIp: from.ip,
                destinationIp: to.ip,
                reopenOriginal: () => LabSubmissionService.inspectFile(
                  path: widget.filePath,
                  name: _fileName,
                ),
                openCopy: (copy) {
                  Navigator.of(sheet).pop();
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) =>
                          PktViewerScreen(filePath: copy.path, intent: null),
                    ),
                  );
                },
              ),
            if (file != null && from != null && to != null)
              PktPingEvidencePanel(
                hash: _hasChanges ? '' : file.hash,
                file: _hasChanges ? null : file,
                snapshot: PktAnalysisChat.snapshot(
                  file.audit,
                  path: '',
                  name: file.name,
                  forPing: true,
                ),
                source: from.device,
                sourceIp: from.ip,
                destination: to.device,
                destinationIp: to.ip,
                forward: reply,
              ),
          ],
        ),
      ),
    );
  }

  Widget _traceControls(LabFileInspection file) {
    final path = _ping!.pingPath;
    final from = path[_traceStep];
    final to = path[_traceStep + 1];
    final links = file.evidence.links
        .where(
          (link) =>
              (link.a == from && link.b == to) ||
              (link.a == to && link.b == from),
        )
        .toList();
    String label = '$from → $to';
    if (links.length == 1) {
      final link = links.single;
      final forward = link.a == from;
      final first = forward ? link.aIf : link.bIf;
      final second = forward ? link.bIf : link.aIf;
      String details(String device, String port) {
        final record = file.evidence.device(device);
        final settings = record?.portFor(port);
        if (settings == null) return '$device $port';
        if (settings.isShutdown) return '$device $port (shut)';
        if (settings.isTrunk) {
          final allowed = settings.trunkAllowed?.toList()?..sort();
          return '$device $port (trunk · ${allowed?.join(', ') ?? 'all VLANs'})';
        }
        if (settings.accessVlan case final vlan?) {
          return '$device $port (VLAN $vlan)';
        }
        final saved = record?.savedPort(port);
        final gateway = '${saved?['gateway'] ?? ''}';
        return '$device $port${gateway.isEmpty ? '' : ' (gateway $gateway)'}';
      }

      label = '${details(from, first)} → ${details(to, second)}';
    }
    // Cable order does not identify a failed forwarding hop.
    final showDiagnosis =
        _ping?.pingStatus == PktPingStatus.blocked &&
        _traceStep + 2 == path.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: localizedCopy(context, 'Previous hop', 'القفزة السابقة'),
              onPressed: _traceStep == 0
                  ? null
                  : () {
                      _traceTimer?.cancel();
                      setState(() {
                        _traceTimer = null;
                        _traceStep--;
                      });
                    },
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: _traceTimer != null ? 'Pause trace' : 'Play trace',
              onPressed: () => _toggleTracePlayback(path.length - 1),
              icon: Icon(
                _traceTimer != null ? Icons.pause_circle : Icons.play_circle,
              ),
            ),
            Expanded(
              child: LocalizedLabel.message(
                'Hop {0} of {1} · {2}',
                'القفزة {0} من {1} · {2}',
                ['${_traceStep + 1}', '${path.length - 1}', '$label'],
                style: TextStyle(fontWeight: FontWeight.normal),
              ),
            ),
            IconButton(
              tooltip: localizedCopy(context, 'Next hop', 'القفزة التالية'),
              onPressed: _traceStep + 2 == path.length
                  ? null
                  : () {
                      _traceTimer?.cancel();
                      setState(() {
                        _traceTimer = null;
                        _traceStep++;
                      });
                    },
              icon: const Icon(Icons.chevron_right),
            ),
            CloseButton(
              onPressed: () {
                _traceTimer?.cancel();
                setState(() {
                  _traceTimer = null;
                  _traceStep = -1;
                });
              },
            ),
          ],
        ),
        SavedHopDecisionNote(evidence: file.evidence, from: from, to: to),
        if (showDiagnosis)
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 4),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LocalizedLabel(
                  'Offline check: blocked. The cable step is not a confirmed drop point.',
                  'يشير الفحص المحلي إلى حظر. لم يتأكد أن فقدان الحزم حدث عند الكابل.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openInChat(
                    file,
                    initialDraft:
                        'Explain this saved-file result without changing the lab: ${_ping!.text}',
                  ),
                  icon: const Icon(Icons.auto_fix_high, size: 16),
                  label: const LocalizedLabel(
                    'Explain saved evidence',
                    'شرح الأدلة المحفوظة',
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _showComparison(LabFileInspection current) {
    final original = _original?.file;
    if (original == null) return;
    Map<String, dynamic> scan(LabFileInspection file) =>
        PktAnalysisChat.snapshot(
          file.audit,
          path: '',
          name: file.name,
          forPing: true,
        );
    final diff = PktScanDiff.diff(scan(original), scan(current));
    Map<String, (Object?, Object?, Object?, Object?)> addressing(
      LabDevice device,
    ) => {
      for (final port in device.ports)
        if ('${port['name'] ?? ''}'.isNotEmpty)
          canonicalInterface('${port['name']}'): (
            port['ip'],
            port['mask'],
            port['gateway'],
            port['dhcp'],
          ),
    };
    final config = [
      for (final device in current.evidence.devices)
        if (original.evidence.device(device.name) case final before?)
          if (before.config != device.config ||
              !mapEquals(addressing(before), addressing(device)))
            device.name,
    ];
    _showFilePanel(
      'Compare with original',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!diff.isEmpty)
            SelectableText(
              PktScanDiff.toMarkdown(
                diff,
                beforeName: 'Original',
                afterName: 'Current lab',
              ).replaceAll('**', '').replaceAll('`', ''),
            ),
          if (config.isNotEmpty)
            Text('Device settings changed: ${config.join(', ')}'),
          if (_moves.isNotEmpty) Text('Moved: ${_moves.keys.join(', ')}'),
          if (diff.isEmpty && config.isEmpty && _moves.isEmpty)
            const LocalizedLabel(
              'The current lab matches the original.',
              'المختبر الحالي يطابق الأصل.',
            ),
        ],
      ),
    );
  }

  Future<void> _openInPacketTracer(LabFileInspection file) async {
    if (_busy) return;
    final revision = _current;
    setState(() => _saving = true);
    try {
      final opened = await _read;
      if (!mounted || _current != revision) return;
      if (!await pktHandoffMatches(opened.file, widget.filePath)) {
        if (mounted) {
          _notice(
            'The original file no longer matches the reviewed revision. '
            'Reopen the file in NetBuilder before sending it to Packet Tracer.',
          );
        }
        return;
      }
      if (!mounted || _current != revision) return;
      final copy = _moves.isEmpty
          ? file
          : await LabSubmissionService.inspectBytes(
              await PktLayoutEditor.moveDevices(file.bytes, _moves),
              file.name,
            );
      final archived = await LabFileArchive.keep(copy);
      if (!mounted || _current != revision) return;
      if (!await PacketTracerLocator.instance.openWindowsFile(archived.path)) {
        if (mounted) {
          _notice(
            'Could not launch Packet Tracer. The lab copy is at ${archived.path}.',
          );
        }
        return;
      }
      if (mounted) {
        _notice(
          'Windows accepted the open request for ${copy.hash.substring(0, 12)}. '
          'Opening in Packet Tracer is not verified.',
        );
      }
    } catch (error) {
      if (mounted) _notice('Could not open the lab copy. $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<_OpenedLab> _readFile() async {
    final file = await LabSubmissionService.inspectFile(
      path: widget.filePath,
      name: _fileName,
    );
    return _drawFile(file);
  }

  Future<_OpenedLab> _drawFile(LabFileInspection file) async {
    try {
      final drawing = await PktPlanImportService.fromBytesInBackground(
        file.bytes,
        projectName: file.name,
      );
      return (file: file, drawing: drawing, drawingError: null);
    } on Object catch (error) {
      // A readable save can still have a topology the viewer cannot draw.
      // Keep the decoded file (and its compatibility facts) and say what
      // failed instead of replacing both with a read error.
      return (file: file, drawing: null, drawingError: '$error');
    }
  }

  String get _fileName {
    final explicit = widget.displayName?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    return widget.filePath.split(RegExp(r'[\\/]')).last;
  }

  void _showReport(PktCompatibilityReport report) => _showFilePanel(
    'File compatibility',
    PktCompatibilityPanel(report: report),
  );

  void _showFilePanel(
    String title,
    Widget content, {
    bool scrollContent = true,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * 0.60,
          child: Column(
            children: [
              ListTile(
                title: Text(title),
                trailing: CloseButton(onPressed: () => Navigator.pop(sheet)),
              ),
              Expanded(
                child: scrollContent
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: content,
                      )
                    : content,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reviewFile(_OpenedLab result) async {
    final file = result.file;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String arabic) => ar ? arabic : en;
    final issues = _nodeIssuesFor(file);
    final names = issues.keys.toList()..sort();
    final ports = _singleReviewPorts(file);
    final compare = widget.intent;
    final report = _cachedReport;
    final choice = await showModalBottomSheet<(String, String?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: Column(
            children: [
              ListTile(
                title: Text(t('Review & repair file', 'مراجعة الملف وإصلاحه')),
                subtitle: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: CloseButton(onPressed: () => Navigator.pop(sheet)),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: 1 + names.length,
                  itemBuilder: (_, index) {
                    if (index > 0) {
                      final name = names[index - 1];
                      final findings = issues[name]!;
                      return ListTile(
                        key: ValueKey('pkt-review-device-$name'),
                        leading: Icon(
                          _deviceIcon(file.evidence.device(name)?.type ?? ''),
                        ),
                        title: Text(name),
                        subtitle: Text(
                          [?ports[name], findings.first].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(sheet, ('device', name)),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            result == _original
                                ? t(
                                    'Saved-file evidence only. No packets were sent and Packet Tracer has not been verified.',
                                    'هذه أدلة من الملف المحفوظ فقط. لم تُرسل حزم ولم يُتحقق من الملف داخل Packet Tracer.',
                                  )
                                : t(
                                    'Staged copy. Your original is unchanged. No packets were sent.',
                                    'هذه نسخة قيد المراجعة. لم يتغير الملف الأصلي ولم تُرسل حزم.',
                                  ),
                          ),
                        ),
                        if (report != null)
                          ListTile(
                            leading: const Icon(Icons.fact_check_outlined),
                            title: Text(t('File compatibility', 'توافق الملف')),
                            onTap: () =>
                                Navigator.pop(sheet, ('compatibility', null)),
                          ),
                        if (compare != null)
                          ListTile(
                            leading: const Icon(Icons.playlist_add_check),
                            title: Text(
                              t(
                                'Compare with current plan',
                                'مقارنة بالخطة الحالية',
                              ),
                            ),
                            subtitle: Text(
                              t(
                                'Matched, changed, and unavailable fields',
                                'الحقول المتطابقة والمختلفة وغير المتاحة',
                              ),
                            ),
                            onTap: () => Navigator.pop(sheet, ('plan', null)),
                          ),
                        if (_edited != null)
                          ListTile(
                            leading: const Icon(Icons.compare_arrows),
                            title: Text(
                              t(
                                'Compare with original',
                                'مقارنة بالملف الأصلي',
                              ),
                            ),
                            onTap: () =>
                                Navigator.pop(sheet, ('original', null)),
                          ),
                        if (_hasChanges)
                          ListTile(
                            leading: const Icon(Icons.save_outlined),
                            title: Text(t('Save a copy', 'حفظ نسخة')),
                            enabled: !_busy,
                            onTap: _busy
                                ? null
                                : () => Navigator.pop(sheet, ('save', null)),
                          ),
                        if (Platform.isWindows)
                          ListTile(
                            leading: const Icon(Icons.open_in_new),
                            title: Text(
                              t(
                                'Open copy in Packet Tracer',
                                'فتح نسخة في Packet Tracer',
                              ),
                            ),
                            subtitle: Text(
                              t(
                                'Opening is not a verified result',
                                'لا يؤكد الفتح نجاح التحقق',
                              ),
                            ),
                            onTap: () => Navigator.pop(sheet, ('native', null)),
                          ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            names.isEmpty
                                ? t(
                                    'No device-specific findings in the decoded records.',
                                    'لم تظهر ملاحظات خاصة بالأجهزة في السجلات المقروءة.',
                                  )
                                : t(
                                    'Devices to inspect (${names.length})',
                                    'أجهزة تحتاج إلى مراجعة (${names.length})',
                                  ),
                            style: Theme.of(sheet).textTheme.titleSmall,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted ||
        choice == null ||
        file.hash != (_edited ?? _original)?.file.hash) {
      return;
    }
    switch (choice.$1) {
      case 'device':
        final name = choice.$2!;
        await _showDecodedDevice(
          name,
          file,
          issues[name]!,
          focusPort: ports[name],
        );
      case 'compatibility':
        if (report != null) _showReport(report);
      case 'plan':
        if (compare != null) _showSavedPlanComparison(file, compare, ar);
      case 'original':
        _showComparison(file);
      case 'save':
        if (_hasChanges && !_busy) await _saveLayout(file);
      case 'native':
        await _openInPacketTracer(file);
    }
  }

  void _showSavedPlanComparison(
    LabFileInspection file,
    NetworkIntent plan,
    bool arabic,
  ) {
    String t(String en, String ar) => arabic ? ar : en;
    final result = PktSemanticVerifier.compare(
      requested: plan,
      evidence: SavedArtifactAudit(file.audit),
    );
    final rows = [...result.checks]
      ..sort((a, b) {
        int order(PktVerificationStatus s) => switch (s) {
          PktVerificationStatus.mismatch => 0,
          PktVerificationStatus.notVerified => 1,
          PktVerificationStatus.verified => 2,
        };
        return order(a.status).compareTo(order(b.status));
      });
    String label(PktVerificationStatus s) => switch (s) {
      PktVerificationStatus.verified => t(
        'Matched in this file',
        'متطابق في هذا الملف',
      ),
      PktVerificationStatus.mismatch => t(
        'Different in this file',
        'مختلف في هذا الملف',
      ),
      PktVerificationStatus.notVerified => t('Not verified', 'غير متحقق منه'),
    };
    _showFilePanel(
      t('Current plan vs. file', 'الخطة الحالية مقارنة بالملف'),
      ListView.builder(
        itemCount: rows.length + 1,
        itemBuilder: (_, index) {
          if (index == 0) {
            final counts = [
              for (final status in PktVerificationStatus.values)
                '${label(status)}: ${rows.where((row) => row.status == status).length}',
            ];
            return ListTile(
              title: Text(counts.join(' · ')),
              subtitle: Text(
                t(
                  'Compared decoded records with the current plan. This is not proof of simulator launch or forwarding; layout-only drafts are not included.',
                  'قورنت السجلات المقروءة بالخطة الحالية. لا يثبت ذلك التشغيل في المحاكي أو تمرير الحزم، ولا يشمل مسودات التخطيط البصري.',
                ),
              ),
            );
          }
          final row = rows[index - 1];
          return ListTile(
            title: Text(row.label),
            subtitle: Text(
              [
                label(row.status),
                if (row.expected != null)
                  '${t('Planned', 'في الخطة')}: ${row.expected}',
                if (row.actual != null)
                  '${t('Found', 'في الملف')}: ${row.actual}',
                if (row.detail.isNotEmpty) row.detail,
              ].join('\n'),
            ),
          );
        },
      ),
      scrollContent: false,
    );
  }

  Map<String, List<String>> _nodeIssuesFor(LabFileInspection file) {
    final known = {for (final d in file.evidence.devices) d.name};
    final out = <String, List<String>>{};
    void addIssue(String device, String text) {
      if (!known.contains(device)) return;
      final list = out.putIfAbsent(device, () => <String>[]);
      if (!list.contains(text)) list.add(text);
    }

    for (final raw in (file.audit['findingRows'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final severity = '${raw['severity'] ?? ''}'.trim().toLowerCase();
      if (severity == 'info') continue;
      final text = '${raw['text'] ?? ''}'.trim();
      if (text.isEmpty) continue;
      final direct = '${raw['device'] ?? ''}'.trim();
      if (direct.isNotEmpty) addIssue(direct, text);
      final ev = raw['evidence'];
      if (ev is Map) {
        final a = '${ev['a'] ?? ''}'.trim();
        final b = '${ev['b'] ?? ''}'.trim();
        if (a.isNotEmpty) addIssue(a, text);
        if (b.isNotEmpty) addIssue(b, text);
        final list = ev['devices'];
        if (list is List) {
          for (final item in list) {
            final name = '$item'.trim();
            if (name.isNotEmpty) addIssue(name, text);
          }
        }
      }
    }
    return out;
  }

  // Use source-labeled link endpoints only. Never extract a port from prose
  // or pick one of several candidate interfaces for the user.
  Map<String, String> _singleReviewPorts(LabFileInspection file) {
    final candidates = <String, Map<String, String>>{};
    for (final row
        in (file.audit['findingRows'] as List? ?? const []).whereType<Map>()) {
      final evidence = row['evidence'];
      if (row['severity'] == 'info' || evidence is! Map) continue;
      for (final side in const ['a', 'b']) {
        final device = evidence[side];
        final port = evidence['${side}If'];
        if (device is! String || port is! String || port.trim().isEmpty) {
          continue;
        }
        final parsed = file.evidence.device(device)?.portFor(port);
        if (parsed == null) continue;
        candidates.putIfAbsent(device, () => {})[canonicalInterface(port)] =
            port;
      }
    }
    return {
      for (final entry in candidates.entries)
        if (entry.value.length == 1) entry.key: entry.value.values.single,
    };
  }

  Future<void> _showDecodedDevice(
    String name,
    LabFileInspection file,
    List<String> deviceIssues, {
    String? focusPort,
  }) async {
    final device = file.evidence.device(name);
    if (device == null) return;
    setState(() => _selectedNode = name);
    final links = file.evidence.links
        .where((link) => link.a == name || link.b == name)
        .toList();
    final vlans = [...device.vlanIds]..sort();
    final enabledServices = [
      for (final entry in device.serviceStates.entries)
        if (entry.value == true) entry.key,
    ];
    final ethernet = PktWorkspaceEditor.ethernetPorts(device);
    final configIfaces = [
      ...device.parsed.interfaces.values,
      if (device.isSwitch)
        for (final port in ethernet.values)
          if (device.portFor(port) == null) LabInterface(port, const []),
    ];
    final canEdit =
        !_busy && PktWorkspaceEditor.supportsTopologyEdits(file.evidence);
    final focused = focusPort == null
        ? null
        : configIfaces
              .where(
                (iface) =>
                    canonicalInterface(iface.name) ==
                    canonicalInterface(focusPort),
              )
              .firstOrNull;
    final seenPorts = {
      for (final iface in configIfaces) canonicalInterface(iface.name),
    };
    final extraPorts = [
      for (final port in device.ports)
        if (!seenPorts.contains(canonicalInterface('${port['name'] ?? ''}')) &&
            ('${port['ip'] ?? ''}'.trim().isNotEmpty ||
                port['dhcp'] == true ||
                '${port['status'] ?? ''}'.trim().isNotEmpty))
          port,
    ];

    final peer = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.75,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.s16,
              0,
              AppTheme.s16,
              AppTheme.s24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_deviceIcon(device.type), size: 22),
                    const SizedBox(width: AppTheme.s8),
                    Expanded(
                      child: Text(
                        device.name,
                        style: Theme.of(sheet).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (device.type.isNotEmpty) device.type,
                    if (device.model.isNotEmpty) device.model,
                  ].join(' · '),
                  style: Theme.of(sheet).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (focused != null)
                  _DecodedInterfaceRow(
                    key: const ValueKey('pkt-finding-focused-interface'),
                    iface: focused,
                    onEdit:
                        canEdit &&
                            device.isSwitch &&
                            ethernet.containsKey(
                              canonicalInterface(focused.name),
                            )
                        ? () {
                            Navigator.of(sheet).pop();
                            _editSwitchport(file, device, focused);
                          }
                        : null,
                  ),
                ActionChip(
                  avatar: const Icon(Icons.alt_route, size: 16),
                  label: const LocalizedLabel(
                    'Check ping from here',
                    'اختبار الاتصال من هنا',
                  ),
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    _selectPingEndpoint(file, source: true, device: name);
                  },
                ),
                if (canEdit && device.kind == 'pc' && ethernet.length == 1)
                  ActionChip(
                    avatar: const Icon(Icons.edit_outlined, size: 16),
                    label: const LocalizedLabel(
                      'Edit IPv4 settings',
                      'تعديل إعدادات IPv4',
                    ),
                    onPressed: () {
                      Navigator.of(sheet).pop();
                      _editHost(file, device);
                    },
                  ),
                if (deviceIssues.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s12),
                  for (final issue in deviceIssues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: AppBanner(tone: AppTone.warning, message: issue),
                    ),
                ],
                if (links.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s12),
                  LocalizedLabel.message(
                    'Cables ({0})',
                    'الكابلات ({0})',
                    ['${links.length}'],
                    style: Theme.of(sheet).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  for (final link in links)
                    _DecodedLinkTile(
                      deviceName: name,
                      link: link,
                      onPeer: (peer) => Navigator.of(sheet).pop(peer),
                    ),
                ],
                if (configIfaces.isNotEmpty || extraPorts.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s12),
                  LocalizedLabel(
                    'Interfaces',
                    'الواجهات',
                    style: Theme.of(sheet).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  for (final iface in configIfaces)
                    _DecodedInterfaceRow(
                      iface: iface,
                      onEdit:
                          canEdit &&
                              device.isSwitch &&
                              ethernet.containsKey(
                                canonicalInterface(iface.name),
                              )
                          ? () {
                              Navigator.of(sheet).pop();
                              _editSwitchport(file, device, iface);
                            }
                          : null,
                    ),
                  for (final port in extraPorts) _DecodedPortRow(port: port),
                ],
                if (vlans.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s12),
                  Text('VLANs: ${vlans.join(', ')}'),
                ],
                if (device.dhcpPools.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s8),
                  Text(
                    'DHCP pools: '
                    '${device.dhcpPools.map((p) => p.name.isEmpty ? p.network : p.name).join(', ')}',
                  ),
                ],
                if (enabledServices.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s8),
                  Text('Services: ${enabledServices.join(', ')}'),
                ],
                const SizedBox(height: AppTheme.s12),
                LocalizedLabel(
                  'Quick actions in chat',
                  'إجراءات سريعة في المحادثة',
                  style: Theme.of(sheet).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.route_outlined, size: 16),
                      label: const LocalizedLabel(
                        'Trace path from here',
                        'تتبّع المسار من هنا',
                      ),
                      onPressed: () {
                        Navigator.of(sheet).pop();
                        _startTraceFrom(file, name);
                      },
                    ),
                    for (final qa in _quickActionsForDevice(
                      name: name,
                      type: device.type,
                    ))
                      ActionChip(
                        avatar: const Icon(Icons.bolt_rounded, size: 16),
                        label: Text(qa.$1),
                        onPressed: () {
                          Navigator.of(sheet).pop();
                          _openInChat(file, initialDraft: qa.$2);
                        },
                      ),
                  ],
                ),
                if (device.configObserved &&
                    device.config.trim().isNotEmpty) ...[
                  if (canEdit)
                    Wrap(
                      children: [
                        for (final startup in [false, true])
                          TextButton.icon(
                            icon: const Icon(Icons.edit_note),
                            onPressed: () {
                              Navigator.pop(sheet);
                              _iosEditor(file, device.name, startup);
                            },
                            label: Text(
                              '${Localizations.localeOf(context).languageCode == "ar" ? "تعديل" : "Edit"} ${startup ? "startup-config" : "running-config"}',
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: AppTheme.s8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const LocalizedLabel(
                      'Explain this configuration',
                      'شرح هذا الإعداد',
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          ConfigExplainer.explain(
                            device.config,
                            device: device.name,
                          ).toMarkdown(
                            readOnly: true,
                            arabic:
                                Localizations.localeOf(context).languageCode ==
                                'ar',
                          ),
                          style: const TextStyle(fontSize: 12.5, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.s8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const LocalizedLabel(
                      'CLI (saved evidence)',
                      'سطر الأوامر من الأدلة المحفوظة',
                    ),
                    subtitle: const LocalizedLabel(
                      'Answers come from the decoded file, not a live device.',
                      'تعتمد الإجابات على محتوى الملف المقروء دون الاتصال بجهاز فعلي.',
                    ),
                    children: [_EvidenceCliPanel(device: device, file: file)],
                  ),
                  const SizedBox(height: AppTheme.s8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const LocalizedLabel(
                      'Saved configuration',
                      'الإعدادات المحفوظة',
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          device.config.trim(),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && _selectedNode == name) {
      setState(() => _selectedNode = null);
    }
    if (mounted && peer != null) {
      await _showDecodedDevice(
        peer,
        file,
        _nodeIssuesFor(file)[peer] ?? const [],
      );
    }
  }

  Future<void> _addPcs(LabFileInspection file, NetworkIntent plan) async {
    final rev = _read;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String e, String a) => ar ? a : e;
    final choices = {
      for (final d in file.evidence.devices.where((d) => d.isSwitch))
        d.name: PktWorkspaceEditor.expansionPorts(file, d.name),
    }..removeWhere((k, v) => v.isEmpty);
    if (choices.isEmpty || !file.evidence.devices.any((d) => d.kind == 'pc')) {
      _notice(
        t(
          'Requires a PC template and an unconfigured port on a decoded switch.',
          'يلزم حاسوب ومنفذ فارغ على مبدّل معلوم الإعدادات.',
        ),
      );
      return;
    }
    var sw = choices.keys.first, count = 1, vlan = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final ports = choices[sw]!;
          return AlertDialog(
            title: Text(t('Add PCs to a copy', 'إضافة حواسيب إلى نسخة')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: sw,
                    isExpanded: true,
                    items: [
                      for (final k in choices.keys)
                        DropdownMenuItem(value: k, child: Text(k)),
                    ],
                    onChanged: (s) => refresh(() => sw = s!),
                  ),
                  TextFormField(
                    initialValue: '1',
                    decoration: InputDecoration(
                      labelText: t('PC count', 'عدد الحواسيب'),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (s) =>
                        refresh(() => count = int.tryParse(digits(s)) ?? 0),
                  ),
                  TextFormField(
                    initialValue: '1',
                    decoration: const InputDecoration(labelText: 'VLAN'),
                    keyboardType: TextInputType.number,
                    onChanged: (s) =>
                        refresh(() => vlan = int.tryParse(digits(s)) ?? 0),
                  ),
                  Text(
                    '$sw · ${ports.take(count.clamp(0, ports.length)).join(", ")}',
                  ),
                  Text(
                    t(
                      'New PCs request DHCP. The server and upstream VLAN must already be available. Save a copy to export.',
                      'تطلب الأجهزة عناوين عبر DHCP. تأكد من توفر الخادم والشبكة ثم احفظ نسخة.',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t('Cancel', 'إلغاء')),
              ),
              FilledButton(
                onPressed:
                    count > 0 &&
                        count <= ports.length &&
                        vlan > 0 &&
                        vlan <= 4094
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: Text(t('Apply to copy', 'تطبيق على النسخة')),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || ok != true || rev != _read) return;
    final right = [
      ...plan.layout.values.whereType<Offset>(),
      ..._moves.values,
    ].fold<double>(100, (x, p) => p.dx > x ? p.dx : x);
    await _editFile(
      () => PktWorkspaceEditor.addWorkstations(
        file,
        sw,
        choices[sw]!.take(count).toList(),
        vlan,
        Offset(right + 180, 160),
      ),
    );
  }

  Widget _workspaceTools(
    LabFileInspection file,
    NetworkIntent intent,
    Map<String, List<String>> nodeIssues,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Chips in a Wrap, deliberately: a segmented control of four
        // labelled tools overflows a compact phone, where chips wrap to a
        // second row and the diagram keeps the height.
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.computer, size: 17),
              label: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'إضافة حواسيب'
                    : 'Add PCs',
              ),
              onPressed: _busy ? null : () => _addPcs(file, intent),
            ),
            ActionChip(
              avatar: const Icon(Icons.search, size: 17),
              label: const LocalizedLabel('Devices', 'الأجهزة'),
              onPressed: () async {
                final revision = _read;
                final selected = await _findDevice(
                  file,
                  title: 'Find a device',
                );
                if (!mounted || _read != revision || selected == null) return;
                await _showDecodedDevice(
                  selected.device,
                  file,
                  nodeIssues[selected.device] ?? const [],
                );
              },
            ),
            FilterChip(
              label: const LocalizedLabel('Edit layout', 'تعديل التخطيط'),
              tooltip: localizedCopy(
                context,
                'Drag a device or tap several to move them together',
                'اسحب جهازًا أو حدّد عدة أجهزة لتحريكها معًا',
              ),
              avatar: const Icon(Icons.open_with, size: 17),
              selected: _tool == _ViewerTool.layout,
              onSelected: intent.layout.isEmpty
                  ? null
                  : (on) => _switchTool(
                      on ? _ViewerTool.layout : _ViewerTool.inspect,
                    ),
            ),
            FilterChip(
              label: const LocalizedLabel('Check ping', 'اختبار الاتصال'),
              avatar: const Icon(Icons.alt_route, size: 17),
              selected: _tool == _ViewerTool.ping,
              onSelected: (on) =>
                  _switchTool(on ? _ViewerTool.ping : _ViewerTool.inspect),
            ),
            FilterChip(
              label: const LocalizedLabel('Connect', 'توصيل'),
              avatar: const Icon(Icons.cable, size: 17),
              selected: _tool == _ViewerTool.connect,
              onSelected:
                  _busy ||
                      !PktWorkspaceEditor.supportsTopologyEdits(file.evidence)
                  ? null
                  : (on) => _switchTool(
                      on ? _ViewerTool.connect : _ViewerTool.inspect,
                    ),
            ),
          ],
        ),
        if (_tool == _ViewerTool.connect || _tool == _ViewerTool.place)
          Row(
            children: [
              Expanded(
                child: Text(
                  _tool == _ViewerTool.place
                      ? 'Tap the diagram to place the $_placingRole.'
                      : _cableFrom != null
                      ? '${_cableFrom!.device} ${_cableFrom!.port} selected. Tap the other device.'
                      : _replacement != null
                      ? 'Tap a device to choose the first port for the replacement cable.'
                      : 'Tap a device to choose a port, or tap a cable to inspect it.',
                ),
              ),
              CloseButton(onPressed: () => _switchTool(_ViewerTool.inspect)),
            ],
          ),
        if (_tool == _ViewerTool.layout ||
            _undo.isNotEmpty ||
            _redo.isNotEmpty ||
            _hasChanges)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              IconButton(
                tooltip: _tool == _ViewerTool.layout
                    ? 'Undo move'
                    : 'Undo edit',
                onPressed: _undo.isEmpty || _busy ? null : _undoEdit,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                tooltip: _tool == _ViewerTool.layout
                    ? 'Redo move'
                    : 'Redo edit',
                onPressed: _redo.isEmpty || _busy ? null : _redoEdit,
                icon: const Icon(Icons.redo),
              ),
              if (_tool == _ViewerTool.layout)
                IconButton(
                  tooltip: localizedCopy(
                    context,
                    'Reset to saved layout',
                    'استعادة التخطيط المحفوظ',
                  ),
                  onPressed: _moves.isEmpty || _busy
                      ? null
                      : () =>
                            _acceptRevision((edited: _edited, moves: const {})),
                  icon: const Icon(Icons.restart_alt),
                ),
              if (_layoutSelection.isNotEmpty)
                IconButton(
                  tooltip: localizedCopy(
                    context,
                    'Clear device selection',
                    'إلغاء تحديد الأجهزة',
                  ),
                  onPressed: () => setState(_layoutSelection.clear),
                  icon: const Icon(Icons.deselect),
                ),
              TextButton.icon(
                onPressed: !_hasChanges || _busy
                    ? null
                    : () => _saveLayout(file),
                icon: const Icon(Icons.save_alt),
                label: const LocalizedLabel('Save a copy', 'حفظ نسخة'),
              ),
            ],
          ),
        if (_tool == _ViewerTool.ping)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => _selectPingEndpoint(file, source: true),
                child: Text(
                  _source == null ? 'Choose source' : 'From ${_source!.device}',
                ),
              ),
              if (_source != null)
                TextButton(
                  onPressed: () => _selectPingEndpoint(file),
                  child: Text(
                    _destination == null
                        ? 'Choose destination'
                        : 'To ${_destination!.device}',
                  ),
                ),
              if (_ping case final reply?)
                ActionChip(
                  onPressed: () => _showPingResult(reply),
                  avatar: const Icon(Icons.info_outline, size: 16),
                  label: Text(_pingLabel(reply)),
                ),
            ],
          ),
        if (_tool == _ViewerTool.ping && _traceStep >= 0) _traceControls(file),
        if (_busy) const LinearProgressIndicator(),
      ],
    ),
  );

  List<(String, String)> _quickActionsForDevice({
    required String name,
    required String type,
  }) {
    final role = type.toLowerCase();
    final actions = <(String, String)>[
      ('Inspect $name', 'What is on $name and does it have any issues?'),
    ];
    if (role.contains('router')) {
      actions.addAll([
        ('Enable OSPF', 'Enable OSPF across all routers'),
        ('No shut interfaces', 'Enable all shut interfaces'),
      ]);
    } else if (role.contains('switch')) {
      actions.addAll([
        ('Create VLAN 20', 'Create VLAN 20 on $name'),
        ('Allow trunk VLANs', 'Configure trunk on $name GigabitEthernet0/1'),
      ]);
    } else if (role.contains('server')) {
      actions.addAll([
        ('Enable DHCP', 'Enable DHCP on $name'),
        ('Enable HTTPS', 'Enable HTTPS on $name'),
      ]);
    } else if (role.contains('pc') || role.contains('laptop')) {
      actions.addAll([
        ('Switch to DHCP', 'Set $name IP to DHCP'),
        ('Check gateway', 'What is $name IP and default gateway?'),
      ]);
    }
    return actions;
  }

  Future<void> _openInChat(
    LabFileInspection file, {
    String? initialDraft,
  }) async {
    final draft =
        initialDraft ?? 'What is in this file and are there any issues?';
    if (_edited == null &&
        initialDraft != null &&
        widget.onQuickActionInChat != null) {
      widget.onQuickActionInChat!(file, widget.filePath, draft);
      return;
    }
    final override = widget.onOpenInChat;
    if (_edited == null && initialDraft == null && override != null) {
      override(file, widget.filePath);
      return;
    }
    var resolvedPath = widget.filePath;
    try {
      final archived = await LabFileArchive.keep(file);
      resolvedPath = archived.path;
    } catch (_) {
      if (_edited != null) {
        if (mounted) _notice('Could not archive the edited lab for Chat.');
        return;
      }
    }
    if (!mounted) return;
    final analysis = LabFileTools.context(file, path: resolvedPath);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(_fileName.isEmpty ? file.name : _fileName),
          ),
          body: ChatScreen(
            initialProject: 'pkt-${file.hash}',
            initialFileAnalysis: analysis,
            initialDraft: draft,
          ),
        ),
      ),
    );
  }

  void _onDeviceTap(
    LabFileInspection file,
    String name,
    List<String> issues, {
    required bool dock,
  }) {
    switch (_tool) {
      case _ViewerTool.layout:
        _selectForLayout(name);
      case _ViewerTool.ping:
        _selectPingEndpoint(file, source: _source == null, device: name);
      case _ViewerTool.connect:
        _chooseCablePort(file, name);
      case _ViewerTool.place:
        return;
      case _ViewerTool.inspect:
        if (dock) {
          setState(() => _selectedNode = name);
        } else {
          _showDecodedDevice(name, file, issues);
        }
    }
  }

  Widget _desktopInspector(
    LabFileInspection file,
    LabDevice device,
    List<String> issues,
  ) => SizedBox(
    width: 305,
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          ListTile(
            leading: Icon(_deviceIcon(device.type)),
            title: Text(device.name),
            subtitle: Text(device.model),
            trailing: CloseButton(
              onPressed: () => setState(() => _selectedNode = null),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final issue in issues)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppBanner(tone: AppTone.warning, message: issue),
                  ),
                for (final iface in device.parsed.interfaces.values)
                  _DecodedInterfaceRow(iface: iface),
                for (final link in file.evidence.links)
                  if (link.a == device.name || link.b == device.name)
                    _DecodedLinkTile(
                      deviceName: device.name,
                      link: link,
                      onPeer: (peer) => setState(() => _selectedNode = peer),
                    ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _showDecodedDevice(device.name, file, issues),
            child: const LocalizedLabel(
              'Device details and settings',
              'تفاصيل الجهاز وإعداداته',
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _fileActions(
    _OpenedLab? result,
    PktCompatibilityReport? report,
  ) => [
    if (result != null)
      IconButton(
        tooltip: localizedCopy(
          context,
          'Inspect & fix in chat',
          'فحص وإصلاح في المحادثة',
        ),
        onPressed: () => _openInChat(result.file),
        icon: const Icon(Icons.chat_outlined),
      ),
    if (result != null)
      IconButton(
        key: const ValueKey('pkt-review-file'),
        tooltip: Localizations.localeOf(context).languageCode == 'ar'
            ? 'مراجعة الملف وإصلاحه'
            : 'Review & repair file',
        onPressed: () => _reviewFile(result),
        icon: const Icon(Icons.fact_check_outlined),
      )
    else if (report != null)
      IconButton(
        tooltip: localizedCopy(context, 'File compatibility', 'توافق الملف'),
        onPressed: () => _showReport(report),
        icon: const Icon(Icons.fact_check_outlined),
      ),
    if (result?.drawing != null)
      PopupMenuButton<String>(
        tooltip: localizedCopy(context, 'Lab actions', 'إجراءات المختبر'),
        onSelected: (action) {
          final file = result!.file;
          switch (action) {
            case 'cables':
              _showCables(file);
            case 'device':
              _showDevicePalette(file);
            case 'auditSecurity':
              showConfigAuditDialog(
                context,
                ConfigAuditorService.auditPktInspection(file),
                title: file.name,
              );
            case 'compare':
              _showComparison(file);
            case 'exportDocs':
              showEngineeringDocsDialog(
                context,
                EngineeringDocExportService.fromPktInspection(file),
              );
            case 'packetTracer':
              _openInPacketTracer(file);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'cables',
            enabled: result!.file.evidence.links.isNotEmpty,
            child: const LocalizedLabel('Cables', 'الكابلات'),
          ),
          PopupMenuItem(
            value: 'device',
            enabled:
                !_busy &&
                PktWorkspaceEditor.supportsTopologyEdits(result.file.evidence),
            child: const LocalizedLabel('Add a device', 'إضافة جهاز'),
          ),
          const PopupMenuItem(
            value: 'auditSecurity',
            child: LocalizedLabel(
              'Security & mismatch audit',
              'تدقيق الأمان وحالات عدم التطابق',
            ),
          ),
          const PopupMenuItem(
            value: 'compare',
            child: LocalizedLabel('Compare with original', 'مقارنة بالأصل'),
          ),
          const PopupMenuItem(
            value: 'exportDocs',
            child: LocalizedLabel(
              'Export engineering docs',
              'تصدير المستندات الهندسية',
            ),
          ),
          if (Platform.isWindows)
            PopupMenuItem(
              value: 'packetTracer',
              enabled: !_busy,
              child: const LocalizedLabel(
                'Open copy in Packet Tracer',
                'فتح نسخة في Packet Tracer',
              ),
            ),
        ],
      ),
  ];

  Widget _diagram(
    NetworkIntent? intent,
    _OpenedLab? result,
    Map<String, List<String>> issues,
    bool dock,
  ) {
    if (intent == null || intent.nodes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.s16),
          child: Text(
            result?.drawingError != null
                ? 'The topology could not be drawn. Open File compatibility for saved inventory and details.'
                : 'Open a readable .pkt to view its topology.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final editable = result?.drawing != null;
    final path = _tool == _ViewerTool.ping
        ? _ping?.pingPath ?? const <String>[]
        : const <String>[];
    final diagram = Padding(
      padding: const EdgeInsets.all(AppTheme.s8),
      child: TopologyCanvas(
        allowPngDownload: true,
        key: ValueKey(widget.filePath),
        intent: intent,
        layout: result == null
            ? widget.positions
            : _moves.isEmpty
            ? intent.layout
            : {...intent.layout, ..._moves},
        allowNodeDrag: editable && _tool == _ViewerTool.layout && !_busy,
        draggableNodes: intent.layout.keys.toSet(),
        workspaceMargin: editable ? 280 : 0,
        onNodesMoved: (positions) => _move(positions, intent.layout),
        onWorkspaceTap: !editable
            ? null
            : (link, position) => _tapCanvas(result!.file, link, position),
        highlightedLinks: {
          if (_traceStep >= 0 && path.length > _traceStep + 1)
            (path[_traceStep], path[_traceStep + 1])
          else
            for (var i = 1; i < path.length; i++) (path[i - 1], path[i]),
        },
        selectedNodes: {
          if (_tool == _ViewerTool.layout) ..._layoutSelection,
          if (_tool == _ViewerTool.connect && _cableFrom != null)
            _cableFrom!.device,
          ...path,
          if (_tool == _ViewerTool.ping && _source != null) _source!.device,
          if (_tool == _ViewerTool.ping && _destination != null)
            _destination!.device,
        },
        nodeIssues: result == null ? null : issues,
        downIfaces: _cachedDownIfaces,
        stpRoles: _cachedStpRoles,
        ospfAdjacency: _cachedOspfAdjacency,
        selectedNode: _selectedNode,
        traceNodes: path,
        activeTraceIndex: _traceStep >= 0
            ? (_traceStep + 1).clamp(0, path.isEmpty ? 0 : path.length - 1)
            : null,
        traceFailedAtActive:
            _ping != null &&
            _ping!.pingStatus == PktPingStatus.blocked &&
            _traceStep + 2 == path.length,
        onNodeTap: result == null
            ? null
            : (name) => _onDeviceTap(
                result.file,
                name,
                issues[name] ?? const [],
                dock: dock,
              ),
      ),
    );
    final selected = _selectedNode;
    if (!dock ||
        result == null ||
        selected == null ||
        _tool != _ViewerTool.inspect) {
      return diagram;
    }
    final record = result.file.evidence.device(selected);
    if (record == null) return diagram;
    return Row(
      children: [
        Expanded(child: diagram),
        _desktopInspector(result.file, record, issues[selected] ?? const []),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _read,
    builder: (context, snapshot) {
      final title = _fileName.isEmpty ? 'Network viewer' : _fileName;
      if (snapshot.connectionState != ConnectionState.done) {
        return Scaffold(
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                LocalizedLabel(
                  'Reading lab on this device…',
                  'جارٍ قراءة المختبر على هذا الجهاز…',
                ),
              ],
            ),
          ),
        );
      }
      _original = snapshot.data;
      final result = _edited ?? _original;
      final failure = snapshot.error;
      final intent = result?.drawing?.intent ?? widget.intent;
      final evidence = result?.file.evidence;
      final devices = evidence?.devices.length ?? intent?.nodes.length;
      final links = evidence?.links.length ?? intent?.links.length;
      _ensureDerivedCaches(result, intent);
      final report = result != null
          ? _cachedReport
          : failure is LabSubmitError
          ? PktCompatibilityReport.rejected(
              fileName: _fileName,
              kind: failure.kind,
              message: failure.message,
            )
          : null;
      final issues = _cachedIssues;
      final designChecks = _cachedDesignChecks;
      final warnings = _cachedWarnings;
      return PopScope(
        canPop: !_unsaved,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _unsaved && !_busy) _discardChanges();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: _fileActions(result, report),
          ),
          body: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                  _undoEdit,
              const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                  _redoEdit,
              const SingleActivator(
                LogicalKeyboardKey.keyZ,
                control: true,
                shift: true,
              ): _redoEdit,
              const SingleActivator(
                LogicalKeyboardKey.keyS,
                control: true,
              ): () {
                if (result != null && _hasChanges) _saveLayout(result.file);
              },
            },
            child: Focus(
              autofocus: true,
              child: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * 0.49,
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(AppTheme.s12),
                                child: Wrap(
                                  spacing: AppTheme.s8,
                                  runSpacing: AppTheme.s8,
                                  children: [
                                    if (_hasChanges)
                                      const AppTag(
                                        label: 'Edited lab',
                                        tone: AppTone.accent,
                                      ),
                                    AppTag(
                                      label: evidence != null
                                          ? 'Decoded file'
                                          : 'Plan preview',
                                      tone: evidence != null
                                          ? AppTone.accent
                                          : AppTone.warning,
                                    ),
                                    if (report != null)
                                      AppTag(
                                        label:
                                            'Packet Tracer ${report.displayVersion}',
                                        tone: report.hasVersion
                                            ? AppTone.info
                                            : AppTone.warning,
                                        icon: Icons.tag,
                                        mono: true,
                                      ),
                                    if (report?.isPartial == true)
                                      const AppTag(
                                        label: 'Partly readable',
                                        tone: AppTone.warning,
                                      ),
                                    if (devices != null)
                                      AppTag(label: '$devices devices'),
                                    if (links != null)
                                      AppTag(label: '$links cables'),
                                  ],
                                ),
                              ),
                              if (result?.drawing != null &&
                                  intent != null &&
                                  intent.links.isNotEmpty)
                                PktLogicalDrawingNotice(
                                  savedCoordinates:
                                      !_hasChanges && intent.layout.isNotEmpty,
                                ),
                              if (result?.drawing != null &&
                                  intent != null &&
                                  intent.nodes.isNotEmpty)
                                _workspaceTools(result!.file, intent, issues),
                              if (evidence == null)
                                AppBanner(
                                  tone: AppTone.warning,
                                  message:
                                      report?.problem ??
                                      'The saved file could not be read. The available plan is shown.',
                                ),
                              if (warnings.isNotEmpty)
                                ListTile(
                                  dense: true,
                                  leading: const Icon(
                                    Icons.fact_check_outlined,
                                  ),
                                  title: LocalizedLabel.message(
                                    'File and build findings ({0})',
                                    'نتائج الملف والبناء ({0})',
                                    ['${warnings.length}'],
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => _showFilePanel(
                                    'File and build findings',
                                    ListView.builder(
                                      itemCount: warnings.length,
                                      itemBuilder: (_, index) => ListTile(
                                        title: Text(warnings[index]),
                                      ),
                                    ),
                                    scrollContent: false,
                                  ),
                                ),
                              if (designChecks.isNotEmpty)
                                ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.rule_outlined),
                                  title: LocalizedLabel.message(
                                    'Design checks ({0})',
                                    'فحوص التصميم ({0})',
                                    ['${designChecks.length}'],
                                  ),
                                  subtitle: Text(
                                    designChecks.first,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => _showFilePanel(
                                    'Design checks',
                                    ListView.builder(
                                      itemCount: designChecks.length,
                                      itemBuilder: (_, index) => ListTile(
                                        title: Text(designChecks[index]),
                                      ),
                                    ),
                                    scrollContent: false,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: _diagram(
                          intent,
                          result,
                          issues,
                          Platform.isWindows && constraints.maxWidth >= 1060,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

IconData _deviceIcon(String type) => switch (type.trim().toLowerCase()) {
  'router' || 'wireless-router' => Icons.router_outlined,
  'switch' || 'multilayer switch' => Icons.hub_outlined,
  'firewall' => Icons.security_outlined,
  'server' => Icons.dns_outlined,
  'wireless' || 'wlc' => Icons.wifi_tethering_outlined,
  'cloud' || 'modem' => Icons.cloud_outlined,
  _ => Icons.computer_outlined,
};

class _DecodedLinkTile extends StatelessWidget {
  final String deviceName;
  final LabLink link;
  final ValueChanged<String> onPeer;

  const _DecodedLinkTile({
    required this.deviceName,
    required this.link,
    required this.onPeer,
  });

  @override
  Widget build(BuildContext context) {
    final isA = link.a == deviceName;
    final localPort = isA ? link.aIf : link.bIf;
    final peer = isA ? link.b : link.a;
    final peerPort = isA ? link.bIf : link.aIf;
    final left = localPort.isEmpty ? 'port' : localPort;
    final right = peerPort.isEmpty ? peer : '$peer ($peerPort)';
    final suffix = link.cable.isEmpty ? '' : ' · ${link.cable}';
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text('$left ↔ $right$suffix', textDirection: TextDirection.ltr),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => onPeer(peer),
    );
  }
}

/// Read-only terminal over saved evidence: `show` answers come from the
/// decoded configuration, so what the user reads is exactly what the file
/// proved - never a simulated live device.
class _EvidenceCliPanel extends StatefulWidget {
  final LabDevice device;
  final LabFileInspection? file;
  const _EvidenceCliPanel({required this.device, this.file});

  @override
  State<_EvidenceCliPanel> createState() => _EvidenceCliPanelState();
}

class _EvidenceCliPanelState extends State<_EvidenceCliPanel> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final List<String> _lines = [
    'Saved evidence only - answers come from the decoded file.',
  ];

  bool _privileged = false;
  bool _config = false;

  String get _hostname {
    for (final line in widget.device.config.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('hostname ')) {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length > 1) return parts[1];
      }
    }
    return widget.device.name.split(' ').first;
  }

  String get _prompt => _config
      ? '$_hostname(config)#'
      : _privileged
      ? '$_hostname#'
      : '$_hostname>';

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? _networkOf(String? cidr) {
    if (cidr == null || !cidr.contains('/')) return null;
    final parts = cidr.split('/');
    final prefix = int.tryParse(parts[1].trim());
    if (prefix == null || prefix < 0 || prefix > 32) return null;
    final ip = parts[0].split('.').map(int.tryParse).toList();
    if (ip.length != 4 || ip.any((o) => o == null)) return null;
    final maskInt = prefix == 0
        ? 0
        : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    final ipInt = ip.fold<int>(0, (acc, o) => (acc << 8) | o!);
    final net = ipInt & maskInt;
    return [
      (net >> 24) & 255,
      (net >> 16) & 255,
      (net >> 8) & 255,
      net & 255,
    ].join('.');
  }

  List<String> _answer(String raw) {
    final device = widget.device;
    final tokens = raw
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];
    bool m(List<String> pattern) =>
        tokens.length <= pattern.length &&
        [
          for (var i = 0; i < tokens.length; i++)
            pattern[i].startsWith(tokens[i]),
        ].every((x) => x);

    if (m(['enable'])) {
      _privileged = true;
      return const [];
    }
    if (m(['disable'])) {
      _privileged = false;
      _config = false;
      return const [];
    }
    if (m(['configure', 'terminal']) || m(['conf', 't'])) {
      if (!_privileged) {
        return ['% Privileged EXEC required - type enable first'];
      }
      _config = true;
      return const [];
    }
    if (m(['end'])) {
      _config = false;
      return const [];
    }
    if (m(['exit']) || m(['logout'])) {
      if (_config) {
        _config = false;
      } else if (_privileged) {
        _privileged = false;
      }
      return const [];
    }
    if (m(['help']) || tokens.first == '?') {
      return const [
        'Commands: enable, configure terminal, end, exit',
        'show ip interface brief | show running-config | show vlan brief',
        'show interfaces trunk | show interfaces status | show ip route',
        'show cdp neighbors | show mac address-table | show arp',
        'show version | show access-lists | ping <device>',
      ];
    }
    // Config-changing commands: this terminal reads saved evidence; the
    // file is edited through the device settings above, never by typing.
    if (m(['hostname']) ||
        m(['ip', 'address']) ||
        m(['no', 'ip', 'address']) ||
        m(['shutdown']) ||
        m(['no', 'shutdown']) ||
        m(['description']) ||
        m(['nameif']) ||
        m(['security-level'])) {
      return [
        '% Read-only saved evidence: use the Edit IPv4 / switchport '
            'controls above to change the saved file.',
      ];
    }
    if (m(['show', 'running-config']) ||
        m(['show', 'run']) ||
        m(['show', 'startup-config'])) {
      if (!device.configObserved || device.config.trim().isEmpty) {
        return ['% No saved configuration was decoded for this device'];
      }
      final configLines = device.config.trim().split('\n');
      return configLines.length > 300
          ? [...configLines.take(300), '... truncated']
          : configLines;
    }
    if (m(['show', 'ip', 'interface', 'brief']) ||
        m(['show', 'ip', 'int', 'brief'])) {
      final rows = [
        'Interface              IP-Address      Status',
        for (final iface in device.parsed.interfaces.values)
          '${iface.name}  ${iface.ipCidr ?? 'unassigned'}  '
              '${iface.isShutdown ? 'administratively down' : 'up'}',
      ];
      return rows.length == 1
          ? ['% No interfaces in the saved configuration']
          : rows;
    }
    if (m(['show', 'interfaces', 'status'])) {
      if (!device.isSwitch) {
        return ['% show interfaces status is for switches'];
      }
      return [
        'Name       Status    Vlan',
        for (final iface in device.parsed.interfaces.values)
          '${iface.name}  ${iface.isShutdown ? 'disabled' : 'connected'}  '
              '${iface.isTrunk ? 'trunk' : iface.accessVlan ?? 1}',
      ];
    }
    if (m(['show', 'interfaces', 'trunk'])) {
      if (!device.isSwitch) {
        return ['% show interfaces trunk is for switches'];
      }
      return [
        'Port        Mode     Encapsulation  Status',
        for (final iface in device.parsed.interfaces.values)
          if (iface.isTrunk)
            '${iface.name}  trunk  802.1q  ${iface.isShutdown ? 'disabled' : 'trunking'}',
      ];
    }
    if (m(['show', 'vlan', 'brief']) || m(['show', 'vlan'])) {
      if (!device.isSwitch) {
        return ['% show vlan brief is solely for switches'];
      }
      return [
        'VLAN Name        Ports',
        for (final iface in device.parsed.interfaces.values)
          if (iface.isTrunk)
            'trunk  ${iface.name}  allowed: ${iface.trunkAllowed?.join(',') ?? 'all'}'
          else if (iface.accessVlan != null)
            '${iface.accessVlan}  ${iface.name}',
      ];
    }
    if (m(['show', 'ip', 'route'])) {
      final lines = <String>[
        'Codes: L - local, C - connected, S - static, O - OSPF',
      ];
      final ownNets = <String>{};
      for (final iface in device.parsed.interfaces.values) {
        final cidr = iface.ipCidr;
        final net = _networkOf(cidr);
        if (cidr == null || net == null) continue;
        final prefix = cidr.split('/').last;
        final mask = NetworkTools.prefixToMask(int.tryParse(prefix) ?? 24);
        ownNets.add(net);
        lines.add('C    $net/$prefix is directly connected, ${iface.name}');
        lines.add('L    $cidr is locally connected, ${iface.name}');
        lines.add('     mask $mask');
      }
      for (final line in device.config.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.startsWith('ip route ')) lines.add('S    $trimmed');
      }
      final file = widget.file;
      if (file != null) {
        final remoteNets = <String, String>{};
        for (final other in file.evidence.devices) {
          if (other.name == device.name) continue;
          for (final iface in other.parsed.interfaces.values) {
            final net = _networkOf(iface.ipCidr);
            if (net != null && !ownNets.contains(net)) {
              remoteNets.putIfAbsent(net, () => other.name);
            }
          }
        }
        // BFS over saved links to name the next hop toward each remote net.
        final adjacency = <String, List<String>>{};
        for (final link in file.evidence.links) {
          adjacency.putIfAbsent(link.a, () => []).add(link.b);
          adjacency.putIfAbsent(link.b, () => []).add(link.a);
        }
        final via = <String, String>{};
        final seen = {device.name};
        final queue = [device.name];
        final firstHop = <String, String>{};
        while (queue.isNotEmpty) {
          final cur = queue.removeAt(0);
          for (final next in adjacency[cur] ?? const <String>[]) {
            if (!seen.add(next)) continue;
            firstHop[next] = cur == device.name ? next : firstHop[cur]!;
            queue.add(next);
          }
        }
        final ospf = device.config.contains('router ospf');
        for (final e in remoteNets.entries) {
          final hop = firstHop[e.value];
          lines.add('${ospf ? 'O' : 'S'}    ${e.key} via ${hop ?? e.value}');
          via[e.key] = hop ?? e.value;
        }
      }
      return lines;
    }
    if (m(['show', 'cdp', 'neighbors']) || m(['show', 'cdp', 'neigh'])) {
      final file = widget.file;
      if (file == null) return ['% No saved links to list neighbors from'];
      final detail = tokens.contains('detail');
      return [
        for (final link in file.evidence.links)
          if (link.a == device.name || link.b == device.name)
            () {
              final peerName = link.a == device.name ? link.b : link.a;
              final peer = file.evidence.device(peerName);
              final localIf = link.a == device.name ? link.aIf : link.bIf;
              final peerIf = link.a == device.name ? link.bIf : link.aIf;
              return 'Device ID: $peerName  Local Intf: $localIf  '
                  'Port ID: $peerIf'
                  '${detail && peer != null ? '  Platform: ${peer.model}' : ''}';
            }(),
      ];
    }
    if (m(['show', 'mac', 'address-table']) || m(['show', 'mac', 'address'])) {
      if (!device.isSwitch) {
        return ['% show mac address-table is for switches'];
      }
      final file = widget.file;
      return [
        'Port      Peer (saved link)      VLAN',
        if (file != null)
          for (final link in file.evidence.links)
            if (link.a == device.name || link.b == device.name)
              () {
                final localIf = link.a == device.name ? link.aIf : link.bIf;
                final peerName = link.a == device.name ? link.b : link.a;
                final iface = device.parsed.interfaceNamed(localIf);
                final vlan = iface?.isTrunk == true
                    ? 'trunk'
                    : '${iface?.accessVlan ?? 1}';
                return '$localIf  $peerName  $vlan';
              }(),
      ];
    }
    if (m(['show', 'arp'])) {
      final file = widget.file;
      if (file == null) return ['% No other devices in the saved file'];
      final ownNets = {
        for (final iface in device.parsed.interfaces.values)
          if (_networkOf(iface.ipCidr) != null) _networkOf(iface.ipCidr)!,
      };
      return [
        'Protocol  Address          Age     Interface',
        for (final other in file.evidence.devices)
          if (other.name != device.name)
            for (final iface in other.parsed.interfaces.values)
              if (iface.ipCidr != null &&
                  ownNets.contains(_networkOf(iface.ipCidr)))
                'Internet  ${iface.ipCidr!.split('/').first}  -  ${iface.name}',
      ];
    }
    if (m(['show', 'version'])) {
      return [
        _hostname,
        '${device.model} (saved evidence)',
        "Cisco IOS Software 'evidence build' (decoded file)",
      ];
    }
    if (m(['show', 'access-lists']) || m(['show', 'access-list'])) {
      final acls = [
        for (final line in device.config.split('\n'))
          if (line.trim().startsWith('access-list')) line.trim(),
      ];
      return acls.isEmpty
          ? ['% No access-lists in the saved configuration']
          : acls;
    }
    if (tokens.first == 'ping') {
      return [
        'Use Check ping in the toolbar - it traces the saved path '
            'hop by hop.',
      ];
    }
    return ["% Unrecognized command: '${raw.trim().split(' ').first}'"];
  }

  void _submit(String raw) {
    final input = raw.trim();
    _focus.requestFocus();
    if (input.isEmpty) return;
    final lower = input.toLowerCase();
    if (lower == 'cls' || lower == 'clr') {
      setState(() {
        _lines
          ..clear()
          ..add('Saved evidence only - answers come from the decoded file.');
        _controller.clear();
      });
      return;
    }
    final promptBefore = _prompt;
    final replies = _answer(input);
    setState(() {
      _lines.add('$promptBefore $input');
      _lines.addAll(replies);
      _controller.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.45,
      color: const Color(0xFFD6DEE8),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.s8),
      decoration: BoxDecoration(
        color: const Color(0xFF101418),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      padding: const EdgeInsets.all(AppTheme.s10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final line in _lines)
                    SelectableText(line.isEmpty ? ' ' : line, style: textStyle),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppTheme.s6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(_prompt, style: textStyle),
              const SizedBox(width: AppTheme.s6),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  style: textStyle,
                  cursorColor: const Color(0xFFD6DEE8),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    hintText: 'show ip interface brief',
                    hintStyle: textStyle.copyWith(
                      color: const Color(0xFFD6DEE8).withValues(alpha: 0.45),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                  onSubmitted: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DecodedInterfaceRow extends StatelessWidget {
  final LabInterface iface;
  final VoidCallback? onEdit;

  const _DecodedInterfaceRow({super.key, required this.iface, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (iface.ipCidr != null) iface.ipCidr!,
      if (iface.isTrunk)
        'trunk · VLANs ${iface.trunkAllowed?.join(',') ?? 'all'}'
      else if (iface.accessVlan != null)
        'access VLAN ${iface.accessVlan}',
      if (iface.isShutdown) 'shutdown',
    ];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        Icons.lan_outlined,
        size: 18,
        color: iface.isShutdown ? Theme.of(context).colorScheme.error : null,
      ),
      title: Text(iface.name, textDirection: TextDirection.ltr),
      subtitle: Text(
        parts.isEmpty ? 'no address configured' : parts.join(' · '),
        textDirection: TextDirection.ltr,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTag(
            label: iface.isShutdown ? 'shutdown' : 'up',
            tone: iface.isShutdown ? AppTone.danger : AppTone.success,
          ),
          if (onEdit != null)
            IconButton(
              tooltip: 'Edit ${iface.name}',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
    );
  }
}

class _DecodedPortRow extends StatelessWidget {
  final Map<String, dynamic> port;

  const _DecodedPortRow({required this.port});

  @override
  Widget build(BuildContext context) {
    final name = '${port['name'] ?? ''}'.trim();
    final rawIndex = port['rawIndex'];
    final title = name.isNotEmpty
        ? name
        : (rawIndex is num ? 'Port ${rawIndex.toInt() + 1}' : 'Unnamed port');
    final family = '${port['family'] ?? ''}'.trim();
    final ip = '${port['ip'] ?? ''}'.trim();
    final mask = '${port['mask'] ?? ''}'.trim();
    final status = '${port['status'] ?? ''}'.trim();
    final addr = ip.isNotEmpty && ip != '0.0.0.0'
        ? (mask.isEmpty ? ip : '$ip / $mask')
        : (port['dhcp'] == true ? 'DHCP' : '');
    final parts = <String>[
      if (family.isNotEmpty) family,
      if (addr.isNotEmpty) addr,
    ];
    final down = status.contains('down') || status.contains('shut');
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.lan_outlined, size: 18),
      title: Text(title, textDirection: TextDirection.ltr),
      subtitle: Text(
        parts.isEmpty ? 'no address configured' : parts.join(' · '),
        textDirection: TextDirection.ltr,
      ),
      trailing: status.isEmpty
          ? null
          : AppTag(
              label: status,
              tone: down
                  ? AppTone.danger
                  : status == 'up'
                  ? AppTone.success
                  : AppTone.neutral,
            ),
    );
  }
}
