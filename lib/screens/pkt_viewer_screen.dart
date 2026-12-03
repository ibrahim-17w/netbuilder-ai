import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/labs/lab_compatibility.dart';
import '../services/labs/lab_evidence.dart';
import '../services/labs/lab_file_tools.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/pkt_plan_import_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/pkt_compatibility_panel.dart';
import '../widgets/topology_canvas.dart';
import 'chat_screen.dart';

/// A read-only view of the saved file, with an explicitly labeled plan fallback.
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
  late Future<
    ({LabFileInspection file, ImportedPktPlan? drawing, String? drawingError})
  >
  _read;
  String? _selectedNode;

  @override
  void initState() {
    super.initState();
    _read = _readFile();
  }

  @override
  void didUpdateWidget(covariant PktViewerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath ||
        oldWidget.displayName != widget.displayName) {
      _selectedNode = null;
      _read = _readFile();
    }
  }

  Future<
    ({LabFileInspection file, ImportedPktPlan? drawing, String? drawingError})
  >
  _readFile() async {
    final file = await LabSubmissionService.inspectFile(
      path: widget.filePath,
      name: _fileName,
    );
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

  void _showReport(PktCompatibilityReport report) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s16,
            0,
            AppTheme.s16,
            AppTheme.s16,
          ),
          child: PktCompatibilityPanel(report: report),
        ),
      ),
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

  Future<void> _showDecodedDevice(
    String name,
    LabFileInspection file,
    List<String> deviceIssues,
  ) async {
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
    final configIfaces = device.parsed.interfaces.values.toList();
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

    await showModalBottomSheet<void>(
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
                  Text(
                    'Cables (${links.length})',
                    style: Theme.of(sheet).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  for (final link in links)
                    _DecodedLinkTile(deviceName: name, link: link),
                ],
                if (configIfaces.isNotEmpty || extraPorts.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.s12),
                  Text(
                    'Interfaces',
                    style: Theme.of(sheet).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  for (final iface in configIfaces)
                    _DecodedInterfaceRow(iface: iface),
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
                Text(
                  'Quick actions in chat',
                  style: Theme.of(sheet).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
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
                  const SizedBox(height: AppTheme.s8),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Saved configuration'),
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
  }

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
    if (initialDraft != null && widget.onQuickActionInChat != null) {
      widget.onQuickActionInChat!(file, widget.filePath, draft);
      return;
    }
    final override = widget.onOpenInChat;
    if (initialDraft == null && override != null) {
      override(file, widget.filePath);
      return;
    }
    var resolvedPath = widget.filePath;
    try {
      final archived = await LabFileArchive.keep(file);
      resolvedPath = archived.path;
    } catch (_) {
      // Keep the current readable file path if archiving into support dir fails.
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

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _read,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return Scaffold(
          appBar: AppBar(
            title: Text(_fileName.isEmpty ? 'Network viewer' : _fileName),
          ),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      final result = snapshot.data;
      final failure = snapshot.error;
      final report = result != null
          ? PktCompatibilityReport.fromInspection(
              result.file,
              extraLimitations: [
                if (result.drawingError != null)
                  'The saved file decoded, but the built-in viewer could not '
                      'draw its topology: ${result.drawingError}. The version '
                      'and inventory above still describe the decoded bytes.',
              ],
            )
          : failure is LabSubmitError
          ? PktCompatibilityReport.rejected(
              fileName: _fileName,
              kind: failure.kind,
              message: failure.message,
            )
          : null;
      final intent = result?.drawing?.intent ?? widget.intent;
      final evidence = result?.file.evidence;
      final nodeIssues = result == null
          ? const <String, List<String>>{}
          : _nodeIssuesFor(result.file);
      final devices = evidence?.devices.length ?? intent?.nodes.length;
      final links = evidence?.links.length ?? intent?.links.length;
      final warnings = {
        ...widget.buildWarnings,
        if (evidence != null && !evidence.inventoryComplete)
          'Some saved records could not be decoded. Counts include the records the reader could identify.',
        if (evidence != null &&
            (intent?.nodes.length != devices || intent?.links.length != links))
          'Some decoded devices or links are omitted from the diagram.',
        if (result?.drawingError case final error?)
          'The file decoded, but its topology could not be drawn: $error. The compatibility report still describes the decoded bytes.',
        if (result != null)
          for (final entry
              in (result.file.audit['findings'] as List? ?? const []).take(10))
            entry.toString(),
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(_fileName.isEmpty ? 'Network viewer' : _fileName),
          actions: [
            if (result != null)
              IconButton(
                tooltip: 'Inspect & fix in chat',
                onPressed: () => _openInChat(result.file),
                icon: const Icon(Icons.chat_outlined),
              ),
            if (report != null)
              IconButton(
                tooltip: 'File compatibility',
                onPressed: () => _showReport(report),
                icon: const Icon(Icons.fact_check_outlined),
              ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.s12),
              child: Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  AppTag(
                    label: evidence != null ? 'Decoded file' : 'Plan preview',
                    tone: evidence != null ? AppTone.accent : AppTone.warning,
                  ),
                  if (report != null)
                    AppTag(
                      label: 'Packet Tracer ${report.displayVersion}',
                      tone: report.hasVersion ? AppTone.info : AppTone.warning,
                      icon: Icons.tag,
                      mono: true,
                    ),
                  if (report?.isPartial == true)
                    const AppTag(
                      label: 'Partly readable',
                      tone: AppTone.warning,
                      icon: Icons.report_outlined,
                    ),
                  if (devices != null) AppTag(label: '$devices devices'),
                  if (links != null) AppTag(label: '$links cables'),
                ],
              ),
            ),
            if (evidence == null)
              AppBanner(
                tone: AppTone.warning,
                message:
                    report?.problem ??
                    'The saved file could not be read. Counts and the diagram come from the available plan.',
              ),
            if (warnings.isNotEmpty)
              ExpansionTile(
                title: Text('File and build findings (${warnings.length})'),
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final warning in warnings)
                          ListTile(title: Text(warning)),
                      ],
                    ),
                  ),
                ],
              ),
            Expanded(
              child: intent == null || intent.nodes.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTheme.s16),
                        child: Text(
                          result?.drawingError != null
                              ? 'The file decoded, but its topology could not be drawn. Open File compatibility for the version, inventory and limitations that were read.'
                              : 'Open a readable .pkt to view its topology.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(AppTheme.s8),
                      child: TopologyCanvas(
                        intent: intent,
                        layout: evidence == null
                            ? widget.positions
                            : intent.layout,
                        allowNodeDrag: false,
                        nodeIssues: evidence == null ? null : nodeIssues,
                        selectedNode: evidence == null ? null : _selectedNode,
                        onNodeTap: result == null
                            ? null
                            : (name) => _showDecodedDevice(
                                name,
                                result.file,
                                nodeIssues[name] ?? const [],
                              ),
                      ),
                    ),
            ),
          ],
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

  const _DecodedLinkTile({required this.deviceName, required this.link});

  @override
  Widget build(BuildContext context) {
    final isA = link.a == deviceName;
    final localPort = isA ? link.aIf : link.bIf;
    final peer = isA ? link.b : link.a;
    final peerPort = isA ? link.bIf : link.aIf;
    final left = localPort.isEmpty ? 'port' : localPort;
    final right = peerPort.isEmpty ? peer : '$peer ($peerPort)';
    final suffix = link.cable.isEmpty ? '' : ' · ${link.cable}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text('$left <-> $right$suffix'),
    );
  }
}

class _DecodedInterfaceRow extends StatelessWidget {
  final LabInterface iface;

  const _DecodedInterfaceRow({required this.iface});

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (iface.ipCidr != null) iface.ipCidr!,
      if (iface.isTrunk) 'trunk',
      if (!iface.isTrunk && iface.accessVlan != null)
        'VLAN ${iface.accessVlan}',
      if (iface.isShutdown) 'shutdown',
    ];
    final detail = parts.isEmpty ? 'configured' : parts.join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text('${iface.name}: $detail'),
    );
  }
}

class _DecodedPortRow extends StatelessWidget {
  final Map<String, dynamic> port;

  const _DecodedPortRow({required this.port});

  @override
  Widget build(BuildContext context) {
    final name = '${port['name'] ?? ''}'.trim();
    final ip = '${port['ip'] ?? ''}'.trim();
    final mask = '${port['mask'] ?? ''}'.trim();
    final status = '${port['status'] ?? ''}'.trim();
    final addr = ip.isNotEmpty && ip != '0.0.0.0'
        ? (mask.isEmpty ? ip : '$ip / $mask')
        : (port['dhcp'] == true ? 'DHCP' : '');
    final detail = [
      if (addr.isNotEmpty) addr,
      if (status.isNotEmpty) status,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text('${name.isEmpty ? 'port' : name}: $detail'),
    );
  }
}
