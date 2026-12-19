import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../models/network_intent.dart';
import '../services/engineering_doc_export_service.dart';
import '../services/topology_reasoner.dart';
import '../services/human_language.dart';
import '../services/network_block_service.dart';
import '../services/layout_preference_service.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/autopilot_service.dart';
import '../services/config_explainer.dart';
import '../services/design_quality_service.dart';
import '../services/device_cli_simulator.dart';
import '../services/packet_simulation_service.dart';
import '../services/labs/dynamic_break_fix_generator.dart';
import '../services/protocol_state.dart';
import '../services/topology_edit_service.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/hardware_check.dart';
import '../widgets/engineering_docs_dialog.dart';
import '../widgets/packet_tracer_catalog.dart';
import '../widgets/packet_tracer_connection_editor.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/topology_canvas.dart';
import '../widgets/network_coach.dart';
import 'break_fix_lab_screen.dart';
import 'chat_screen.dart';

T? _firstOrNull<T>(Iterable<T> values, bool Function(T value) matches) {
  for (final value in values) {
    if (matches(value)) return value;
  }
  return null;
}

/// Plan diagram with direct device, cable, address, and layout editing.
class TopologyPreviewScreen extends StatefulWidget {
  final NetworkIntent intent;
  final ValueChanged<Map<String, Offset?>>? onLayoutChanged;
  final Future<void> Function(NetworkIntent intent)? onIntentSaved;
  final ReachabilityVerdict? initialTrace;

  /// Open straight into edit mode with the palette armed - the blank-canvas
  /// start, where the user's first act is placing a device.
  final bool startInEditMode;
  final bool diagnose;

  /// Conversation key the "Ask NetBuilder" actions should continue. Null
  /// falls back to the plan's project name (a new conversation).
  final String? chatProjectKey;

  const TopologyPreviewScreen({
    super.key,
    required this.intent,
    this.onLayoutChanged,
    this.onIntentSaved,
    this.initialTrace,
    this.startInEditMode = false,
    this.diagnose = false,
    this.chatProjectKey,
  });

  @override
  State<TopologyPreviewScreen> createState() => _TopologyPreviewScreenState();
}

/// What the topology editor is doing right now.
///
/// One value instead of independent booleans: "connecting AND removing" was
/// representable before, and only convention kept it from happening.
enum _PreviewMode { view, edit, connect, remove, group, place, note, rect }

class _TopologyEditSnapshot {
  final NetworkIntent intent;
  final Map<String, Offset?>? layout;
  const _TopologyEditSnapshot(this.intent, this.layout);
}

class _TopologyPreviewScreenState extends State<TopologyPreviewScreen> {
  late NetworkIntent _intent;
  Map<String, Offset?>? _layout;
  _PreviewMode _mode = _PreviewMode.view;
  bool get _editing => _mode != _PreviewMode.view;
  bool get _connecting => _mode == _PreviewMode.connect;
  bool get _removing => _mode == _PreviewMode.remove;
  bool get _selectingGroup => _mode == _PreviewMode.group;
  bool get _placing => _mode == _PreviewMode.place;
  PtDeviceChoice? _placingChoice;
  bool get _noting => _mode == _PreviewMode.note;
  bool get _recting => _mode == _PreviewMode.rect;
  Offset? _rectCorner;

  /// Workspace annotations (PT's Draw Note + rectangle tools), persisted
  /// into the plan's notes as `pt-note:`/`pt-rect:` entries by
  /// [_syncAnnotations] on every change.
  final List<({String text, Offset pos})> _canvasNotes = [];
  final List<({Rect rect, String label})> _canvasRects = [];
  Set<String> _poweredOff = {};

  /// Interfaces the plan marks `shutdown` (from the CLI or a typed edit):
  /// their link lights turn red like a powered-off device's.
  Set<(String, String)> get _plannedDownIfaces => {
    for (final c in _intent.interfaces)
      if (c.shutdown == true) (c.device, c.iface),
  };

  void _parseAnnotations() {
    for (final raw in _intent.notes) {
      if (raw.startsWith('pt-note:')) {
        final rest = raw.substring('pt-note:'.length);
        final sep = rest.indexOf(':');
        if (sep < 0) continue;
        final xy = rest.substring(0, sep).split(',');
        final x = xy.length == 2 ? double.tryParse(xy[0]) : null;
        final y = xy.length == 2 ? double.tryParse(xy[1]) : null;
        if (x == null || y == null) continue;
        _canvasNotes.add((
          text: Uri.decodeComponent(rest.substring(sep + 1)),
          pos: Offset(x, y),
        ));
      } else if (raw.startsWith('pt-rect:')) {
        final rest = raw.substring('pt-rect:'.length);
        final sep = rest.indexOf(':');
        if (sep < 0) continue;
        final parts = rest.substring(0, sep).split(',');
        if (parts.length != 4) continue;
        final nums = [for (final p in parts) double.tryParse(p)];
        if (nums.any((n) => n == null)) continue;
        _canvasRects.add((
          rect: Rect.fromLTWH(nums[0]!, nums[1]!, nums[2]!, nums[3]!),
          label: Uri.decodeComponent(rest.substring(sep + 1)),
        ));
      }
    }
  }

  NetworkIntent _syncAnnotations(NetworkIntent intent) {
    final kept = [
      for (final n in intent.notes)
        if (!n.startsWith('pt-note:') &&
            !n.startsWith('pt-rect:') &&
            !n.startsWith('pt-power-off:'))
          n,
    ];
    return intent.copyWith(
      notes: [
        ...kept,
        for (final note in _canvasNotes)
          'pt-note:${note.pos.dx},${note.pos.dy}:${Uri.encodeComponent(note.text)}',
        for (final r in _canvasRects)
          'pt-rect:${r.rect.left},${r.rect.top},${r.rect.width},${r.rect.height}:${Uri.encodeComponent(r.label)}',
        ...powerOffNotes(_poweredOff),
      ],
    );
  }

  void _togglePower(String name) {
    final off = !_poweredOff.contains(name);
    setState(() {
      if (off) {
        _poweredOff.add(name);
      } else {
        _poweredOff.remove(name);
      }
    });
    _change(_intent);
  }

  /// Cable picked in the bottom connections toolbar: null = ask in the
  /// editor, 'auto' = first fitting kind, otherwise a catalog cable id.
  /// Picking a cable connects directly when a free compatible pair exists.
  String? _pendingCableId;
  bool _simEventsOpen = false;
  double _packetProgress = 0;
  String _paletteCategory = 'router';

  // Null = follow the screen: expanded on wide screens, collapsed to a
  // slim bar on phones so the canvas gets the height. An explicit tap
  // wins either way.
  bool? _paletteCollapsed;
  bool _immersive = false;
  bool _dirty = false;
  bool _saving = false;
  String? _connectFrom;
  final List<_TopologyEditSnapshot> _undo = [];
  final List<_TopologyEditSnapshot> _redo = [];
  final Set<String> _selectedGroup = {};
  int _traceIndex = 0;
  Timer? _traceTimer;
  final ValueNotifier<({({String a, String b})? link, double? progress})>
  _packetNotifier = ValueNotifier((link: null, progress: null));
  NetworkIntent? _derivedIntent;
  List<PtHardwareIssue> _cachedHardwareIssues = const [];
  Map<(String, String), StpPortRole> _cachedStpRoles = const {};
  Map<(String, String), OspfAdjacency> _cachedOspfAdjacency = const {};
  Set<(String, String)> _cachedDownIfaces = const {};
  Set<String> _selectedNodesSnapshot = const {};
  String _cachedPaletteCategory = '';
  List<PtDevice> _cachedPaletteModels = const [];
  ReachabilityVerdict? _activeTrace;
  PduTrace? _activePdu;
  bool _simOpen = false;
  String? _traceFrom;
  String? _traceTo;
  bool _snapToGrid = false;
  bool _showLabels = true;
  bool _showGrid = true;

  @override
  void initState() {
    super.initState();
    _intent = widget.intent;
    _parseAnnotations();
    _poweredOff = poweredOffByNote(_intent);
    if (widget.startInEditMode) _mode = _PreviewMode.edit;
    _activeTrace = widget.initialTrace;
    _refreshPdu();
    _simOpen = widget.initialTrace != null;
    _traceIndex = 0;
    _syncPacketNotifier();
    _restoreRememberedLayout();
    if (widget.diagnose) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _diagnose();
      });
    }
  }

  Future<void> _diagnose() async {
    if (_intent.nodes.isEmpty) return;
    final name = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => DiagnosePage(_intent)),
    );
    if (mounted && name != null) {
      setState(() {
        _selectedGroup
          ..clear()
          ..add(name);
      });
    }
  }

  void _ensureDerivedPlanCaches() {
    if (identical(_derivedIntent, _intent)) return;
    _derivedIntent = _intent;
    _cachedHardwareIssues = PtHardwareCheck.inspect(_intent);
    _cachedStpRoles = computeStpRoles(_intent);
    _cachedOspfAdjacency = computeOspfAdjacency(_intent);
    _cachedDownIfaces = _plannedDownIfaces;
  }

  Set<String> _selectedSnapshot() {
    if (!setEquals(_selectedNodesSnapshot, _selectedGroup)) {
      _selectedNodesSnapshot = Set<String>.unmodifiable(_selectedGroup);
    }
    return _selectedNodesSnapshot;
  }

  ({({String a, String b})? link, double? progress}) _currentPacketState() {
    final trace = _activeTrace;
    if (trace == null) return (link: null, progress: null);
    final link = _traceIndex + 1 < trace.hopNodes.length
        ? (a: trace.hopNodes[_traceIndex], b: trace.hopNodes[_traceIndex + 1])
        : null;
    return (link: link, progress: _packetProgress);
  }

  void _syncPacketNotifier() {
    final next = _currentPacketState();
    if (_packetNotifier.value != next) {
      _packetNotifier.value = next;
    }
  }

  /// A plan with no drawing of its own inherits the arrangement saved for this
  /// project the last time the user tidied it. Explicit plan positions win.
  Future<void> _restoreRememberedLayout() async {
    if (_intent.layout.isNotEmpty) return;
    try {
      final merged = await LayoutPreferenceService.mergeFor(_intent);
      if (!mounted || merged.isEmpty) return;
      setState(() => _layout = merged);
    } catch (_) {
      // A preferences failure must never stop the editor from opening.
    }
  }

  @override
  void dispose() {
    _traceTimer?.cancel();
    _packetNotifier.dispose();
    super.dispose();
  }

  void _toggleTracePlayback(int count) {
    if (_traceTimer != null) {
      _traceTimer?.cancel();
      // Pause freezes the packet mid-hop; play resumes from there.
      setState(() => _traceTimer = null);
      return;
    }
    if (count < 2) return;
    if (_traceIndex >= count - 1 && _packetProgress >= 1) {
      setState(() {
        _traceIndex = 0;
        _packetProgress = 0;
      });
      _syncPacketNotifier();
    }
    // The envelope flies one hop in ~700ms (50ms ticks), then the step
    // advances - Packet Tracer's simulation mode, not a slide show.
    _traceTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = _packetProgress + 50 / 700;
      if (next >= 1) {
        if (_traceIndex + 1 < count) {
          setState(() {
            _traceIndex++;
            _packetProgress = 0;
          });
          _syncPacketNotifier();
        } else {
          t.cancel();
          setState(() {
            _traceTimer = null;
            _packetProgress = 1;
          });
          _syncPacketNotifier();
        }
      } else {
        _packetProgress = next;
        _syncPacketNotifier();
      }
    });
    setState(() {});
  }

  void _change(NetworkIntent next) {
    next = _syncAnnotations(next);
    _recordUndo();
    final from = _traceFrom;
    final to = _traceTo;
    final stillThere =
        from != null &&
        to != null &&
        next.nodes.any((n) => n.name == from) &&
        next.nodes.any((n) => n.name == to);
    if (!stillThere) {
      // An edit removed an endpoint of the simulated path: drop the trace
      // instead of drawing hops for devices that no longer exist.
      _traceTimer?.cancel();
      _activeTrace = null;
      _activePdu = null;
      _traceFrom = null;
      _traceTo = null;
      _traceIndex = 0;
      _packetProgress = 0;
    }
    setState(() {
      _intent = next;
      _dirty = true;
      if (stillThere) {
        _traceTimer?.cancel();
        _traceTimer = null;
        _activeTrace = TopologyReasoner.explain(
          plan: next,
          from: from,
          to: to,
          target: 'can $from ping $to',
        );
        _refreshPdu();
        _traceIndex = 0;
        _packetProgress = 0;
      }
    });
    _syncPacketNotifier();
  }

  void _recordUndo() {
    _undo.add(
      _TopologyEditSnapshot(
        _intent,
        _layout == null ? null : Map<String, Offset?>.of(_layout!),
      ),
    );
    if (_undo.length > 80) _undo.removeAt(0);
    _redo.clear();
  }

  void _undoEdit() {
    if (!_editing || _undo.isEmpty) return;
    _redo.add(
      _TopologyEditSnapshot(
        _intent,
        _layout == null ? null : Map<String, Offset?>.of(_layout!),
      ),
    );
    _restoreEdit(_undo.removeLast());
  }

  void _redoEdit() {
    if (!_editing || _redo.isEmpty) return;
    _undo.add(
      _TopologyEditSnapshot(
        _intent,
        _layout == null ? null : Map<String, Offset?>.of(_layout!),
      ),
    );
    _restoreEdit(_redo.removeLast());
  }

  void _restoreEdit(_TopologyEditSnapshot snapshot) => setState(() {
    _intent = snapshot.intent;
    _layout = snapshot.layout == null
        ? null
        : Map<String, Offset?>.of(snapshot.layout!);
    _dirty = true;
    _mode = _PreviewMode.edit;
    _selectedGroup.clear();
    _connectFrom = null;
  });

  /// Several VLANs are defined, but nothing in the plan routes between them:
  /// no router-on-a-stick subinterface and no inter-VLAN routing flag. Each
  /// switch's clients then share one broadcast domain, which is the gap the
  /// 2026-12-07 export exposed only after the build.
  bool get _vlanPlanUnrouted =>
      _intent.vlans.length > 1 &&
      !_intent.security.interVlanRouting &&
      !_intent.addressing.any(
        (address) =>
            address.iface.contains('.') ||
            address.iface.toLowerCase().startsWith('vlan'),
      );

  NetworkIntent get _intentWithCurrentLayout => _intent.copyWith(
    layout: _layout == null
        ? _intent.layout
        : Map<String, Offset?>.of(_layout!),
  );

  void _toggleGroupNode(String name) {
    setState(() {
      if (!_selectedGroup.add(name)) _selectedGroup.remove(name);
    });
  }

  void _finishGroupSelection() => setState(() {
    _mode = _PreviewMode.edit;
    _selectedGroup.clear();
  });

  Future<void> _saveSelectedBlock() async {
    if (_selectedGroup.isEmpty) return;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save reusable network block'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Block name',
            hintText: 'Small office, classroom, server room…',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save block'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final block = NetworkBlock.fromSelection(
      name: name,
      intent: _intentWithCurrentLayout,
      selected: Set<String>.of(_selectedGroup),
    );
    await NetworkBlockService.save(block);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved “$name” for reuse on this device.')),
    );
  }

  void _duplicateSelectedGroup() {
    if (_selectedGroup.isEmpty) return;
    final selected = Set<String>.of(_selectedGroup);
    final block = NetworkBlock.fromSelection(
      name: 'Copy',
      intent: _intentWithCurrentLayout,
      selected: selected,
    );
    final result = NetworkBlockService.addTo(
      _intent,
      block,
      currentLayout: _layout ?? _intent.layout,
    );
    _change(result.intent);
    _layout = result.intent.layout;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.clearedAddressCount == 0
              ? 'Duplicated ${HumanLanguage.count(selected.length, 'device')} '
                    'and their internal cables.'
              : 'Duplicated the group; cleared '
                    '${HumanLanguage.count(result.clearedAddressCount, 'conflicting address')}.',
        ),
      ),
    );
    _finishGroupSelection();
  }

  void _autoWireSelectedGroup() {
    if (_selectedGroup.length < 2) return;
    final result = TopologyEditService.autoWire(_intent, _selectedGroup);
    if (result.added.isNotEmpty) _change(result.intent);
    final text = result.added.isEmpty
        ? 'No compatible free ports were found for this group.'
        : 'Added ${HumanLanguage.count(result.added.length, 'compatible cable')}'
              '${result.notConnected.isEmpty ? '.' : '; could not connect ${result.notConnected.join(', ')}.'}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    _finishGroupSelection();
  }

  Future<void> _openReusableBlocks() async {
    var blocks = await NetworkBlockService.load();
    if (!mounted) return;
    if (blocks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Save a selected group to create a reusable block.'),
        ),
      );
      return;
    }
    final selected = await showModalBottomSheet<NetworkBlock>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.55,
            child: ListView(
              children: [
                const ListTile(
                  title: Text('Reusable network blocks'),
                  subtitle: Text(
                    'Tap a block to add a fresh copy to this plan.',
                  ),
                ),
                for (final block in blocks)
                  ListTile(
                    leading: const Icon(Icons.account_tree_outlined),
                    title: Text(block.name),
                    subtitle: Text(
                      '${block.nodes.length} devices · ${block.links.length} cables',
                    ),
                    onTap: () => Navigator.pop(sheetContext, block),
                    trailing: IconButton(
                      tooltip: 'Delete saved block',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await NetworkBlockService.delete(block.name);
                        blocks = await NetworkBlockService.load();
                        if (context.mounted) refresh(() {});
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final result = NetworkBlockService.addTo(
      _intent,
      selected,
      currentLayout: _layout ?? _intent.layout,
    );
    _change(result.intent);
    _layout = result.intent.layout;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${selected.name}; '
          '${HumanLanguage.count(result.clearedAddressCount, 'conflicting address')} '
          '${result.clearedAddressCount == 1 ? 'needs' : 'need'} review.',
        ),
      ),
    );
  }

  Future<void> _openPathExplorer() async {
    if (_intent.nodes.length < 2) return;
    var start = _intent.nodes.first.name;
    var end = _intent.nodes.last.name;
    String? result;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Network path'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: start,
                  decoration: const InputDecoration(labelText: 'From device'),
                  items: [
                    for (final node in _intent.nodes)
                      DropdownMenuItem(
                        value: node.name,
                        child: Text(node.name),
                      ),
                  ],
                  onChanged: (value) => refresh(() => start = value ?? start),
                ),
                DropdownButtonFormField<String>(
                  initialValue: end,
                  decoration: const InputDecoration(labelText: 'To device'),
                  items: [
                    for (final node in _intent.nodes)
                      DropdownMenuItem(
                        value: node.name,
                        child: Text(node.name),
                      ),
                  ],
                  onChanged: (value) => refresh(() => end = value ?? end),
                ),
                if (result != null) ...[
                  const SizedBox(height: AppTheme.s12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      result!,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: start == end
                  ? null
                  : () => refresh(() => result = _describePath(start, end)),
              icon: const Icon(Icons.route_outlined),
              label: const Text('Find path'),
            ),
          ],
        ),
      ),
    );
  }

  String _describePath(String start, String end) {
    final queue = <String>[start];
    final previous = <String, (String, NetLink)>{};
    final seen = <String>{start};
    var cursor = 0;
    while (cursor < queue.length) {
      final current = queue[cursor++];
      if (current == end) break;
      for (final link in _intent.wiredLinks) {
        final next = link.a == current
            ? link.b
            : link.b == current
            ? link.a
            : null;
        if (next == null || !seen.add(next)) continue;
        previous[next] = (current, link);
        queue.add(next);
      }
    }
    if (!seen.contains(end)) {
      return 'No physical cable path connects $start to $end. Add a cable '
          'between the separate parts of the topology. IP reachability also '
          'depends on addresses, VLANs, gateways, and routes.';
    }
    final hops = <String>[];
    var at = end;
    while (at != start) {
      final step = previous[at]!;
      final link = step.$2;
      final forward = link.a == step.$1;
      hops.add(
        '${step.$1} ${forward ? link.aIf : link.bIf} → '
        '$at ${forward ? link.bIf : link.aIf} '
        '(${PacketTracerCatalog.instance.cable(link.cable)?.label ?? link.cable ?? 'cable'})',
      );
      at = step.$1;
    }
    return 'Planned physical path (${hops.length} hop${hops.length == 1 ? '' : 's'}):\n'
        '${hops.reversed.join('\n')}\n\n'
        'This checks the drawn cables. It does not simulate IP reachability; '
        'addresses, VLANs, gateways, and routing still matter.';
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    setState(() => _saving = true);
    final next = _intent.copyWith(
      layout: _layout == null
          ? _intent.layout
          : <String, Offset?>{for (final e in _layout!.entries) e.key: e.value},
    );
    try {
      await widget.onIntentSaved?.call(next);
      widget.onLayoutChanged?.call(next.layout);
      await LayoutPreferenceService.remember(next.projectName, next.layout);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save this plan version: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addDevice() async {
    final choice = await PacketTracerCatalogSheet.show(
      context,
      selectDevice: true,
    );
    if (choice == null || !mounted) return;
    final prefix = devicePrefix(choice.device.type);
    var i = 1;
    while (_intent.nodes.any(
      (n) => n.name.toLowerCase() == '$prefix$i'.toLowerCase(),
    )) {
      i++;
    }
    final controller = TextEditingController(text: '$prefix$i');
    String? error;
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text('Add ${choice.device.model}'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Device name',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty ||
                    _intent.nodes.any(
                      (n) => n.name.toLowerCase() == value.toLowerCase(),
                    )) {
                  refresh(() => error = 'Enter a unique device name.');
                  return;
                }
                Navigator.pop(dialog, value);
              },
              child: const Text('Add device'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    _change(
      _intent.copyWith(
        nodes: [
          ..._intent.nodes,
          NetNode(
            name: name,
            type: choice.device.type,
            model: choice.device.model,
            exactModel: true,
            modules: choice.variant.modules,
            variantKey: choice.variant.key,
          ),
        ],
      ),
    );
  }

  /// Packet Tracer's toolbar connect: the cable kind is already chosen, so
  /// the first free compatible port pair is wired without opening the
  /// editor. Returns null when no pair fits - the editor then opens and
  /// explains the mismatch, exactly as before.
  NetLink? _tryDirectConnect(String a, String b, String preferred) {
    // Auto follows the Packet Tracer rule for the pair (crossover between
    // two routers/switches/hosts, straight-through otherwise), not a fixed
    // straight-through-first list: a router-to-router "auto" connect that
    // silently lays copper straight-through is a dead link in PT.
    final needsCross = NetLink.pairNeedsCrossover(
      _nodeNamed(a)?.type ?? '',
      _nodeNamed(b)?.type ?? '',
    );
    final autoOrder = [
      needsCross ? 'copper-cross' : 'copper',
      needsCross ? 'copper' : 'copper-cross',
      'fiber-single',
      'fiber-multi',
      'fiber',
      'serial',
      'serial-dce',
      'serial-dte',
      'phone',
      'coaxial',
      'octal',
      'ioe',
      'usb',
      'console',
    ];
    final proto = NetLink(a: a, aIf: '', b: b, bIf: '');
    final choices = _cableChoicesFor(proto);
    for (final id in preferred == 'auto' ? autoOrder : [preferred]) {
      final cable = choices.where((c) => c.id == id).firstOrNull;
      if (cable == null || !cable.templateAvailable) continue;
      final ports = _portsForChosenCable(proto, cable);
      if (ports.aIf.isEmpty || ports.bIf.isEmpty) continue;
      return NetLink(
        a: a,
        aIf: ports.aIf,
        b: b,
        bIf: ports.bIf,
        cable: cable.id,
        exactPorts: true,
        dce: cable.id == 'serial-dte'
            ? 'b'
            : cable.id.startsWith('serial')
            ? 'a'
            : null,
      );
    }
    return null;
  }

  Future<void> _connectDevices(
    String a,
    String b, {
    NetLink? existing,
    String? preferredCableId,
  }) async {
    if (existing == null && preferredCableId != null) {
      final direct = _tryDirectConnect(a, b, preferredCableId);
      if (direct != null) {
        _change(_intent.copyWith(links: [..._intent.links, direct]));
        return;
      }
    }
    final link = await PacketTracerConnectionEditor.show(
      context,
      intent: _intent,
      a: a,
      b: b,
      existing: existing,
      // The palette's cable choice travels into the popup: when direct
      // connect could not use it, the editor opens on it instead of
      // substituting its own guess.
      preferredCableId: existing == null ? preferredCableId : null,
    );
    if (link == null || !mounted) return;
    _change(
      _intent.copyWith(
        links: existing == null
            ? [..._intent.links, link]
            : [
                for (final old in _intent.links)
                  if (identical(old, existing)) link else old,
              ],
      ),
    );
  }

  /// A tapped canvas cable can be a [NetworkIntent.wiredLinks] copy rather
  /// than the stored object, so a cable edit matches by endpoints/ports as
  /// well as by identity. Replacing only the first match keeps a duplicated
  /// link from being rewritten twice.
  bool _sameLink(NetLink a, NetLink b) =>
      identical(a, b) ||
      (a.a == b.a && a.aIf == b.aIf && a.b == b.b && a.bIf == b.bIf);

  NetNode? _nodeNamed(String name) =>
      _firstOrNull(_intent.nodes, (n) => n.name == name);

  /// Catalog ports for one endpoint, using the same variant/module rules as
  /// the connection editor ([PtHardwareCheck.variantsForNode]).
  List<PtPort> _catalogPortsFor(NetNode? node) {
    if (node == null) return const [];
    final byName = <String, PtPort>{};
    for (final variant in PtHardwareCheck.variantsForNode(node)) {
      for (final port in variant.ports) {
        byName.putIfAbsent(ptPortName(port.name), () => port);
      }
    }
    return byName.values.toList();
  }

  bool _cableFits(
    PtCable cable,
    List<PtPort> aPorts,
    List<PtPort> bPorts,
    Iterable<String> modulesA,
    Iterable<String> modulesB,
  ) => aPorts.any(
    (a) => bPorts.any(
      (b) =>
          cable.mismatch(a, b, modulesA: modulesA, modulesB: modulesB) == null,
    ),
  );

  /// The cable this link effectively carries today: its explicit kind when
  /// the catalog knows it, otherwise the kind [NetworkIntent.wiredLinks]
  /// would build (serial interfaces, then the crossover rule, then copper).
  /// Null means the stored kind is unknown, so no chip starts selected and
  /// the user must pick a known one, mirroring the connection editor.
  String? _effectiveCableId(NetLink link) {
    final catalog = PacketTracerCatalog.instance;
    final raw = link.cable?.trim() ?? '';
    if (raw.isNotEmpty) return catalog.cable(raw)?.id;
    if (link.isSerial) {
      return _firstOrNull(catalog.cables, (c) => c.id == 'serial')?.id;
    }
    final typeA = _nodeNamed(link.a)?.type ?? '';
    final typeB = _nodeNamed(link.b)?.type ?? '';
    return NetLink.pairNeedsCrossover(typeA, typeB) ? 'copper-cross' : 'copper';
  }

  /// Cable kinds the two endpoints can actually take, in catalog order.
  ///
  /// Reuses [PtCable.accepts]/[PtCable.mismatch] exactly as the connection
  /// editor does: serial kinds need serial ports at both ends, fiber kinds
  /// need fiber ports (and matching single-/multi-mode modules), console
  /// needs one RS232 and one Console end, and so on. The link's current kind
  /// is always offered so the default selection is visible even when the
  /// stored link is itself incompatible - the hardware check in the toolbar
  /// then surfaces that error instead of the picker hiding the cable. When
  /// either device has no catalog ports at all (unknown model), every catalog
  /// kind is offered and the existing validators surface any mismatch.
  List<PtCable> _cableChoicesFor(NetLink link) {
    final catalog = PacketTracerCatalog.instance;
    final aPorts = _catalogPortsFor(_nodeNamed(link.a));
    final bPorts = _catalogPortsFor(_nodeNamed(link.b));
    if (aPorts.isEmpty || bPorts.isEmpty) return catalog.cables;
    final currentId = _effectiveCableId(link);
    final nodeA = _nodeNamed(link.a);
    final nodeB = _nodeNamed(link.b);
    final modulesA = nodeA == null
        ? const <String>[]
        : PtHardwareCheck.installedModules(nodeA);
    final modulesB = nodeB == null
        ? const <String>[]
        : PtHardwareCheck.installedModules(nodeB);
    return [
      for (final cable in catalog.cables)
        if (cable.id == currentId ||
            _cableFits(cable, aPorts, bPorts, modulesA, modulesB))
          cable,
    ];
  }

  /// Ports to store with [cable]: the link's own ports when they still fit,
  /// otherwise the first free compatible pair (the connection editor's
  /// `_defaults` behaviour), otherwise the originals so the validator can
  /// report the mismatch instead of the picker silently inventing a port.
  ({String aIf, String bIf}) _portsForChosenCable(NetLink link, PtCable cable) {
    final nodeA = _nodeNamed(link.a);
    final nodeB = _nodeNamed(link.b);
    final aPorts = _catalogPortsFor(nodeA);
    final bPorts = _catalogPortsFor(nodeB);
    final modulesA = nodeA == null
        ? const <String>[]
        : PtHardwareCheck.installedModules(nodeA);
    final modulesB = nodeB == null
        ? const <String>[]
        : PtHardwareCheck.installedModules(nodeB);
    final currentA = _firstOrNull(
      aPorts,
      (p) => ptPortName(p.name) == ptPortName(link.aIf),
    );
    final currentB = _firstOrNull(
      bPorts,
      (p) => ptPortName(p.name) == ptPortName(link.bIf),
    );
    if (currentA != null &&
        currentB != null &&
        cable.mismatch(
              currentA,
              currentB,
              modulesA: modulesA,
              modulesB: modulesB,
            ) ==
            null) {
      return (aIf: link.aIf, bIf: link.bIf);
    }
    bool occupied(String name, String port) => _intent.links
        .where((l) => !_sameLink(l, link))
        .any(
          (l) =>
              (l.a == name && ptPortName(l.aIf) == ptPortName(port)) ||
              (l.b == name && ptPortName(l.bIf) == ptPortName(port)),
        );
    for (final a in aPorts) {
      if (!cable.accepts(a) || occupied(link.a, a.name)) continue;
      for (final b in bPorts) {
        if (!cable.accepts(b) || occupied(link.b, b.name)) continue;
        if (cable.mismatch(a, b, modulesA: modulesA, modulesB: modulesB) ==
            null) {
          return (aIf: a.name, bIf: b.name);
        }
      }
    }
    return (aIf: link.aIf, bIf: link.bIf);
  }

  /// First-class cable-type choice for one existing link: catalog kinds that
  /// fit both endpoints as chips (default = the link's current cable), plus
  /// an explicit DCE-end choice for serial kinds. Applying rewrites the
  /// stored link through [_change], with `exactPorts` set like the
  /// connection editor does, so [NetworkIntent.wiredLinks] - and therefore
  /// the build payload's `cable`/`dce` fields - carry the chosen kind
  /// verbatim instead of re-deriving a copper kind.
  Future<void> _changeCableType(NetLink link) async {
    final catalog = PacketTracerCatalog.instance;
    final choices = _cableChoicesFor(link);
    var selectedId = _effectiveCableId(link);
    if (selectedId != null && !choices.any((c) => c.id == selectedId)) {
      selectedId = _firstOrNull(choices, (_) => true)?.id;
    }
    var dce = link.dceEnd;
    var dceTouched = false;
    final result = await showModalBottomSheet<({String cableId, String dce})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refresh) {
          final selected = selectedId == null
              ? null
              : catalog.cable(selectedId);
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                20 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${link.a} ${link.aIf} → ${link.b} ${link.bIf}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choose the cable type for this connection. Ports that '
                    'no longer fit move to the first free compatible port; '
                    'use “Edit ports or cable type” afterwards to adjust them.',
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Cable type',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cable in choices)
                        ChoiceChip(
                          label: Text(cable.label),
                          selected: selectedId == cable.id,
                          onSelected: (_) => refresh(() {
                            selectedId = cable.id;
                            // Until the user picks an end themselves, a
                            // serial kind implies its clocking end the way
                            // the connection editor derives it: DTE puts
                            // the DCE at the far (B) end, the rest at A.
                            if (!dceTouched) {
                              dce = cable.id == 'serial-dte' ? 'b' : 'a';
                            }
                          }),
                        ),
                    ],
                  ),
                  if (selected != null && !selected.templateAvailable) ...[
                    const SizedBox(height: 12),
                    Text(
                      '${selected.label} is understood, but building it '
                      'requires desktop Packet Tracer support.',
                    ),
                  ],
                  if (selectedId != null &&
                      selectedId!.startsWith('serial')) ...[
                    const SizedBox(height: 16),
                    Text(
                      'DCE end (clocking)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'a',
                          label: Text('A side — ${link.a}'),
                        ),
                        ButtonSegment(
                          value: 'b',
                          label: Text('B side — ${link.b}'),
                        ),
                      ],
                      selected: {dce},
                      onSelectionChanged: (values) => refresh(() {
                        dce = values.first;
                        dceTouched = true;
                      }),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${dce == 'a' ? link.a : link.b} supplies the serial clock.',
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: selectedId == null
                        ? null
                        : () => Navigator.pop(sheetContext, (
                            cableId: selectedId!,
                            dce: dce,
                          )),
                    icon: const Icon(Icons.check),
                    label: const Text('Apply cable type'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final cable = catalog.cable(result.cableId);
    if (cable == null) return;
    final ports = _portsForChosenCable(link, cable);
    final updated = NetLink(
      a: link.a,
      aIf: ports.aIf,
      b: link.b,
      bIf: ports.bIf,
      cable: cable.id,
      exactPorts: true,
      dce: cable.id.startsWith('serial') ? result.dce : null,
    );
    final links = <NetLink>[];
    var replaced = false;
    for (final old in _intent.links) {
      if (!replaced && _sameLink(old, link)) {
        links.add(updated);
        replaced = true;
      } else {
        links.add(old);
      }
    }
    if (replaced) _change(_intent.copyWith(links: links));
  }

  Future<void> _manageCables() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              ListTile(
                title: const Text('Connections'),
                subtitle: const Text(
                  'Edit ports or cable types; remove an unwanted connection.',
                ),
                trailing: IconButton(
                  tooltip: 'Close connections',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              Expanded(
                child: _intent.links.isEmpty
                    ? const Center(
                        child: Text(
                          'No connections yet. Choose Connect to link two devices.',
                        ),
                      )
                    : ListView.builder(
                        itemCount: _intent.links.length,
                        itemBuilder: (context, index) {
                          final link = _intent.links[index];
                          return ListTile(
                            leading: const Icon(Icons.cable),
                            title: Text(
                              '${link.a} ${link.aIf} → ${link.b} ${link.bIf}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              PacketTracerCatalog.instance
                                      .cable(link.cable)
                                      ?.label ??
                                  'Unknown cable: ${link.cable}',
                            ),
                            onTap: () async {
                              await _connectDevices(
                                link.a,
                                link.b,
                                existing: link,
                              );
                              if (context.mounted) refresh(() {});
                            },
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Change cable type',
                                  icon: const Icon(Icons.swap_horiz),
                                  onPressed: () async {
                                    await _changeCableType(link);
                                    if (context.mounted) refresh(() {});
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Remove connection',
                                  icon: const Icon(Icons.link_off),
                                  onPressed: () {
                                    _change(
                                      _intent.copyWith(
                                        links: _intent.links
                                            .where((l) => !identical(l, link))
                                            .toList(),
                                      ),
                                    );
                                    refresh(() {});
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editDevice(String name) async {
    final node = _firstOrNull(_intent.nodes, (n) => n.name == name);
    if (node == null) return;
    final nameCtl = TextEditingController(text: node.name);
    final currentAddressIndex = _intent.addressing.indexWhere(
      (a) => a.node == name,
    );
    final currentAddress = currentAddressIndex < 0
        ? null
        : _intent.addressing[currentAddressIndex];
    final addressCtl = TextEditingController(
      text: currentAddress?.ipCidr ?? '',
    );
    String? error;
    PtDeviceChoice? hardware;
    final result = await showDialog<(String, String, PtDeviceChoice?)?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: Text('Edit ${node.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    hardware?.device.model ?? node.model ?? node.type,
                  ),
                  subtitle: const Text('Change device or installed modules'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final choice = await PacketTracerCatalogSheet.show(
                      dialogContext,
                      selectDevice: true,
                    );
                    if (choice != null && dialogContext.mounted) {
                      refresh(() => hardware = choice);
                    }
                  },
                ),
                TextField(
                  controller: nameCtl,
                  decoration: InputDecoration(
                    labelText: 'Device name',
                    errorText: error,
                  ),
                ),
                TextField(
                  controller: addressCtl,
                  decoration: const InputDecoration(
                    labelText: 'Primary IPv4 address / CIDR',
                    hintText: '192.168.1.10/24',
                    helperText: 'Leave blank to clear this device address.',
                  ),
                  keyboardType: TextInputType.text,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final newName = nameCtl.text.trim();
                final address = addressCtl.text.trim();
                final duplicate = _intent.nodes.any(
                  (n) =>
                      n.name.toLowerCase() == newName.toLowerCase() &&
                      n.name != name,
                );
                final validAddress =
                    address.isEmpty ||
                    RegExp(
                          r'^\d{1,3}(?:\.\d{1,3}){3}(?:/(?:[0-9]|[12][0-9]|3[0-2]))?$',
                        ).hasMatch(address) &&
                        _validIpv4(address.split('/').first);
                if (newName.isEmpty || duplicate || !validAddress) {
                  refresh(
                    () => error = newName.isEmpty
                        ? 'Enter a name'
                        : duplicate
                        ? 'That name is already used'
                        : 'Enter an IPv4 address, optionally with /CIDR',
                  );
                  return;
                }
                Navigator.pop(dialogContext, (newName, address, hardware));
              },
              child: const Text('Save device'),
            ),
          ],
        ),
      ),
    );
    nameCtl.dispose();
    addressCtl.dispose();
    if (result == null || !mounted) return;
    final (newName, rawAddress, hardwareChoice) = result;
    final address = rawAddress.isEmpty || rawAddress.contains('/')
        ? rawAddress
        : '$rawAddress/24';
    var next = TopologyEditService.editDevice(
      intent: _intentWithCurrentLayout,
      oldName: name,
      newName: newName,
      primaryIpv4: address,
      fallbackInterface: _defaultPort(node.type, 0),
    );
    if (hardwareChoice != null) {
      next = next.copyWith(
        nodes: [
          for (final n in next.nodes)
            if (n.name == newName)
              NetNode.fromJson({
                ...n.toJson(),
                'type': hardwareChoice.device.type,
                'model': hardwareChoice.device.model,
                'exactModel': true,
                'modules': hardwareChoice.variant.modules,
                'variantKey': hardwareChoice.variant.key,
              })
            else
              n,
        ],
      );
    }
    _change(next);
    _layout = next.layout;
  }

  /// Quick questions for the chat, by device role - the same offers the
  /// file viewer makes, so a device reads the same from plan or file.
  List<(String, String)> _deviceQuickActions(NetNode node) {
    final name = node.name;
    final role = node.type.toLowerCase();
    final out = <(String, String)>[
      ('Inspect $name', 'What is on $name and does it have any issues?'),
    ];
    if (role.contains('router')) {
      out.addAll([
        ('Enable OSPF', 'Enable OSPF across all routers'),
        ('No shut interfaces', 'Enable all shut interfaces'),
      ]);
    } else if (role.contains('switch')) {
      out.addAll([
        ('Create VLAN 20', 'Create VLAN 20 on $name'),
        ('Allow trunk VLANs', 'Configure trunk on $name GigabitEthernet0/1'),
      ]);
    } else if (role.contains('server')) {
      out.addAll([
        ('Enable DHCP', 'Enable DHCP on $name'),
        ('Enable HTTPS', 'Enable HTTPS on $name'),
      ]);
    } else if (role.contains('pc') || role.contains('laptop')) {
      out.addAll([
        ('Switch to DHCP', 'Set $name IP to DHCP'),
        ('Check gateway', 'What is $name IP and default gateway?'),
      ]);
    }
    return out;
  }

  void _askInChat(String draft) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(_intent.projectName)),
          body: ChatScreen(
            initialProject: widget.chatProjectKey ?? _intent.projectName,
            initialDraft: draft,
          ),
        ),
      ),
    );
  }

  /// The Packet Tracer device panel: click a device (in any mode) and this
  /// opens - interfaces with their link lights, the generated (or, in the
  /// viewer, saved) configuration with a plain-English explanation, and the
  /// assistant one tap away. Editing lives behind its button, exactly as
  /// the viewer's sheet makes editing a secondary act.
  /// Plan-wide design quality: single points of failure, what breaks if
  /// a device is removed, port/IP capacity, and the bill of materials.
  /// Graph analysis over the plan as drawn — the report's own findings
  /// say what it cannot prove.
  void _showDesignQuality(BuildContext context) {
    final report = DesignQualityService.analyze(_intent);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Design quality report'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final finding in report.findings)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s6),
                  child: Text(finding),
                ),
              if (report.singlePointsOfFailure.isNotEmpty) ...[
                const SizedBox(height: AppTheme.s6),
                Text(
                  report.singlePointsOfFailure.length == 1
                      ? 'Single point of failure'
                      : 'Single points of failure',
                  style: Theme.of(dialogContext).textTheme.titleSmall,
                ),
                for (final name in report.singlePointsOfFailure)
                  Text('• $name'),
              ],
              if (report.capacity.isNotEmpty) ...[
                const SizedBox(height: AppTheme.s10),
                Text(
                  'Capacity',
                  style: Theme.of(dialogContext).textTheme.titleSmall,
                ),
                for (final line in report.capacity.take(12))
                  Text(
                    '${line.subject}: ${(line.utilization * 100).toStringAsFixed(0)}% — ${line.detail}',
                  ),
              ],
              if (report.billOfMaterials.isNotEmpty) ...[
                const SizedBox(height: AppTheme.s10),
                Text(
                  'Bill of materials',
                  style: Theme.of(dialogContext).textTheme.titleSmall,
                ),
                for (final line in report.billOfMaterials)
                  Text(
                    '${line.count} × ${line.type}'
                    '${line.model == null ? '' : ' (${line.model})'}',
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDevicePanel(String name) async {
    final node = _nodeNamed(name);
    if (node == null) return;
    final cli = PacketTracerAdapter.deviceConfigs(_intent)[name] ?? '';
    final endpoint = cli.isEmpty
        ? PacketTracerAdapter.endpointIpConfig(_intent, name)
        : const <String, String>{};
    final addressing = [
      for (final a in _intent.addressing)
        if (a.node == name) a,
    ];
    final myLinks = [
      for (final l in _intent.wiredLinks)
        if (l.a == name || l.b == name) l,
    ];
    final stpRoles = computeStpRoles(_intent);
    final ospfAdjacency = computeOspfAdjacency(_intent);
    final downIfaces = {..._plannedDownIfaces};
    PtLinkEndState stateFor(NetLink link, bool isA) => ptLinkEndState(
      intent: _intent,
      link: link,
      isA: isA,
      downIfaces: downIfaces,
      poweredOffNodes: _poweredOff,
      stpRoles: stpRoles,
      ospfAdjacency: ospfAdjacency,
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final insets = MediaQuery.viewInsetsOf(sheetContext);
        final available =
            MediaQuery.sizeOf(sheetContext).height - insets.bottom;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          // Lift the sheet above the phone keyboard so the CLI console and
          // prompt stay visible while the student types: the content height
          // is measured from the space the keyboard leaves, not the full
          // screen.
          padding: EdgeInsets.only(bottom: insets.bottom),
          child: SizedBox(
            height: available * 0.85,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SizedBox(
                    width: 52,
                    height: 38,
                    child: CustomPaint(
                      painter: PtGlyphPainter(kind: ptGlyphKind(node.type)),
                    ),
                  ),
                  title: Text(name),
                  subtitle: Text(
                    '${node.type} · ${node.model ?? node.type}'
                    '${_poweredOff.contains(name) ? ' · powered off' : ''}',
                  ),
                  trailing: IconButton(
                    tooltip: _poweredOff.contains(name)
                        ? 'Power on'
                        : 'Power off',
                    icon: Icon(
                      Icons.power_settings_new,
                      color: _poweredOff.contains(name)
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                    onPressed: () async {
                      Navigator.pop(sheetContext);
                      _togglePower(name);
                      await _showDevicePanel(name);
                    },
                  ),
                ),
                Wrap(
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        if (!_editing) {
                          setState(() => _mode = _PreviewMode.edit);
                        }
                        await _editDevice(name);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit device'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        setState(() {
                          _simOpen = true;
                          _traceFrom = name;
                        });
                      },
                      icon: const Icon(Icons.route_outlined, size: 18),
                      label: const Text('Trace path from here'),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.s16),
                Text(
                  'Interfaces',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppTheme.s4),
                if (addressing.isEmpty && myLinks.isEmpty)
                  const Text('No planned interfaces.')
                else ...[
                  for (final a in addressing)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.lan_outlined, size: 18),
                      title: Text(a.iface),
                      subtitle: Text(a.ipCidr),
                      trailing: AppTag(label: 'up', tone: AppTone.success),
                    ),
                  for (final l in myLinks)
                    if (!addressing.any(
                      (a) =>
                          ptCanonIface(a.iface) ==
                          ptCanonIface(l.a == name ? l.aIf : l.bIf),
                    ))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.cable_outlined, size: 18),
                        title: Text(l.a == name ? l.aIf : l.bIf),
                        subtitle: Text(
                          'to ${l.a == name ? l.b : l.a} · no IP planned',
                        ),
                        trailing: AppTag(
                          label: stateFor(l, l.a == name) == PtLinkEndState.down
                              ? 'link down'
                              : 'no IP',
                          tone: stateFor(l, l.a == name) == PtLinkEndState.down
                              ? AppTone.danger
                              : AppTone.neutral,
                        ),
                      ),
                ],
                const SizedBox(height: AppTheme.s12),
                Text(
                  'Configuration',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppTheme.s4),
                if (cli.isNotEmpty) ...[
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Generated configuration'),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          cli,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Explain this configuration'),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          ConfigExplainer.explain(
                            cli,
                            device: name,
                          ).toMarkdown(readOnly: true),
                          style: const TextStyle(fontSize: 12.5, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ] else if (endpoint.isNotEmpty) ...[
                  for (final e in endpoint.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.key),
                      subtitle: Text(e.value),
                    ),
                  const Text(
                    'Hosts are configured from Desktop > IP Configuration, not CLI.',
                  ),
                ] else
                  const Text('No generated configuration for this device yet.'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('Design quality report'),
                    onPressed: () => _showDesignQuality(sheetContext),
                  ),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('CLI'),
                  subtitle: const Text(
                    'Packet Tracer-style terminal over this plan: try '
                    '"show ip interface brief" or "ping <device>"',
                  ),
                  children: [
                    _DeviceCliPanel(
                      intent: _intent,
                      deviceName: name,
                      onIntentChanged: (next) => _change(next),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.s12),
                Text(
                  'Ask NetBuilder',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppTheme.s6),
                Wrap(
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  children: [
                    for (final qa in _deviceQuickActions(node))
                      ActionChip(
                        avatar: const Icon(Icons.bolt_rounded, size: 16),
                        label: Text(qa.$1),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _askInChat(qa.$2);
                        },
                      ),
                    if (cli.isNotEmpty)
                      ActionChip(
                        avatar: const Icon(Icons.school_outlined, size: 16),
                        label: const Text('Explain this configuration'),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _askInChat(
                            'Explain the configuration on $name in plain English, line by line.',
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _tapDevice(String name) {
    if (_selectingGroup) {
      _toggleGroupNode(name);
      return;
    }
    if (_removing) {
      _removeDevice(name);
      return;
    }
    if (_connecting) {
      if (_connectFrom == null) {
        setState(() => _connectFrom = name);
        return;
      }
      final from = _connectFrom!;
      setState(() {
        _connectFrom = null;
        _mode = _PreviewMode.edit;
      });
      if (from != name) {
        _connectDevices(from, name, preferredCableId: _pendingCableId);
      }
      return;
    }
    _showDevicePanel(name);
  }

  bool _validIpv4(String value) {
    final parts = value.split('.');
    return parts.length == 4 &&
        parts.every((part) {
          final octet = int.tryParse(part);
          return octet != null && octet >= 0 && octet <= 255;
        });
  }

  String _defaultPort(String type, int index) => switch (type.toLowerCase()) {
    'switch' || 'hub' || 'bridge' => 'F0/${index + 1}',
    'router' || 'wireless-router' => 'G0/$index',
    'firewall' => 'G1/${index + 1}',
    _ => deviceKindOf(type)?.port ?? 'Fa0',
  };

  Future<void> _removeDevice(String name) async {
    await _removeDevices({name});
    if (mounted) setState(() => _mode = _PreviewMode.edit);
  }

  Future<void> _removeDevices(Set<String> names) async {
    if (names.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          names.length == 1
              ? 'Remove ${names.single}?'
              : 'Remove ${names.length} devices?',
        ),
        content: const Text(
          'Their cables, addresses, and saved positions will also be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final layout = Map<String, Offset?>.from(_intentWithCurrentLayout.layout)
      ..removeWhere((key, _) => names.contains(key));
    final securityJson = _intent.security.toJson();
    for (final field in ['aaaServer', 'aaaRouter', 'vpnPeerA', 'vpnPeerB']) {
      if (names.contains(securityJson[field])) securityJson.remove(field);
    }
    final next = _intentWithCurrentLayout.copyWith(
      nodes: _intent.nodes.where((n) => !names.contains(n.name)).toList(),
      links: _intent.links
          .where((l) => !names.contains(l.a) && !names.contains(l.b))
          .toList(),
      addressing: _intent.addressing
          .where((a) => !names.contains(a.node))
          .toList(),
      layout: layout,
      security: SecurityIntent.fromJson(securityJson),
    );
    _change(next);
    _layout = layout;
    setState(() => _selectedGroup.removeAll(names));
  }

  void _selectAllDevices() {
    if (!_editing) return;
    setState(() {
      _mode = _PreviewMode.group;
      _selectedGroup
        ..clear()
        ..addAll(_intent.nodes.map((n) => n.name));
      _connectFrom = null;
    });
  }

  void _escapeMode() {
    if (_immersive) {
      setState(() => _immersive = false);
      return;
    }
    if (!_editing) return;
    setState(() {
      _mode = _PreviewMode.edit;
      _placingChoice = null;
      _rectCorner = null;
      _selectedGroup.clear();
      _connectFrom = null;
    });
  }

  Future<void> _deleteSelection() async {
    if (!_editing || _selectedGroup.isEmpty) return;
    await _removeDevices(Set<String>.of(_selectedGroup));
  }

  /// Tap on empty workspace: a cable near the tap opens its own sheet, so a
  /// wrong cable can be inspected and removed without hunting through a list.
  /// Place [choice] at [position] with a fresh unique name - shared by
  /// palette tap-to-place and palette drag-and-drop.
  void _placePickedDevice(PtDeviceChoice choice, Offset position) {
    final prefix = devicePrefix(choice.device.type);
    var i = 1;
    while (_intent.nodes.any(
      (n) => n.name.toLowerCase() == '$prefix$i'.toLowerCase(),
    )) {
      i++;
    }
    final name = '$prefix$i';
    final snapped = _snapToGrid
        ? Offset(
            (position.dx / 24).round() * 24.0,
            (position.dy / 24).round() * 24.0,
          )
        : position;
    final layout = <String, Offset?>{
      ...(_layout ?? _intent.layout),
      name: snapped,
    };
    _layout = layout;
    _change(
      _intent.copyWith(
        nodes: [
          ..._intent.nodes,
          NetNode(
            name: name,
            type: choice.device.type,
            model: choice.device.model,
            exactModel: true,
            modules: choice.variant.modules,
            variantKey: choice.variant.key,
          ),
        ],
        layout: layout,
      ),
    );
  }

  void _placeDeviceAtType(String type, Offset position) {
    final device = PacketTracerCatalog.instance
        .search('', type: type, availableOnly: true)
        .firstOrNull;
    if (device == null || device.variants.isEmpty) return;
    _placePickedDevice(PtDeviceChoice(device, device.variants.first), position);
  }

  Future<String?> _promptText(
    String title,
    String hint,
    String confirmLabel,
  ) async {
    final controller = TextEditingController();
    final out = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, controller.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    return out;
  }

  Future<void> _tapWorkspace(NetLink? link, Offset position) async {
    // Palette place mode: tap the workspace and the chosen device lands
    // there (Packet Tracer's click-to-place). Stays armed for the next
    // tap until Esc/Done, like the real palette.
    if (_placing && _placingChoice != null && mounted) {
      _placePickedDevice(_placingChoice!, position);
      return;
    }
    // Draw-note mode: tap near an existing note to remove it, anywhere
    // else to pin a new one.
    if (_noting && mounted) {
      final hit = _canvasNotes.indexWhere(
        (n) => (n.pos - position).distance < 28,
      );
      if (hit >= 0) {
        final remove = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Note'),
            content: Text(_canvasNotes[hit].text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Remove note'),
              ),
            ],
          ),
        );
        if (remove == true && mounted) {
          setState(() => _canvasNotes.removeAt(hit));
          _change(_intent);
        }
        return;
      }
      final text = await _promptText('Add a note', 'e.g. WAN edge', 'Add note');
      if (text == null || text.isEmpty || !mounted) return;
      setState(() => _canvasNotes.add((text: text, pos: position)));
      _change(_intent);
      return;
    }
    // Rectangle mode: two taps (corners), then a label. Tapping inside an
    // existing rectangle with no corner pending offers to remove it.
    if (_recting && mounted) {
      if (_rectCorner == null) {
        final inside = _canvasRects.indexWhere(
          (r) => r.rect.contains(position),
        );
        if (inside >= 0) {
          final remove = await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: Text(_canvasRects[inside].label),
              content: const Text('Remove this rectangle?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Remove rectangle'),
                ),
              ],
            ),
          );
          if (remove == true && mounted) {
            setState(() => _canvasRects.removeAt(inside));
            _change(_intent);
          }
          return;
        }
        setState(() => _rectCorner = position);
        return;
      }
      final rect = Rect.fromPoints(_rectCorner!, position);
      setState(() => _rectCorner = null);
      if (rect.width < 8 || rect.height < 8) return;
      final label = await _promptText(
        'Rectangle label',
        'e.g. HQ LAN',
        'Add rectangle',
      );
      if (label == null || !mounted) return;
      setState(() => _canvasRects.add((rect: rect, label: label)));
      _change(_intent);
      return;
    }
    if (link == null || !mounted) return;
    final cable = PacketTracerCatalog.instance.cable(link.cable);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.cable),
              title: Text('${link.a} ${link.aIf} → ${link.b} ${link.bIf}'),
              subtitle: Text(
                cable?.label ?? 'Cable: ${link.cable ?? 'unknown'}',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit ports or cable type'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Change cable type'),
              onTap: () => Navigator.pop(sheetContext, 'cable'),
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Remove this connection'),
              onTap: () => Navigator.pop(sheetContext, 'remove'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'edit') {
      await _connectDevices(link.a, link.b, existing: link);
    } else if (action == 'cable') {
      await _changeCableType(link);
    } else if (action == 'remove') {
      _change(
        _intent.copyWith(
          links: _intent.links.where((l) => !identical(l, link)).toList(),
        ),
      );
    }
  }

  Future<void> _showNodeMenu(String name, Offset globalPosition) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: 'power',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.power_settings_new,
              color: _poweredOff.contains(name)
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
            title: Text(
              _poweredOff.contains(name) ? 'Power on $name' : 'Power off $name',
            ),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'panel',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.touch_app_outlined),
            title: Text('Open device panel'),
          ),
        ),
        PopupMenuItem(
          value: 'edit',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined),
            title: Text('Edit device'),
          ),
        ),
        PopupMenuItem(
          value: 'connect',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.cable_outlined),
            title: Text('Connect from here'),
          ),
        ),
        PopupMenuItem(
          value: 'trace',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.route_outlined),
            title: Text('Start a path here'),
          ),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: 'remove',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline),
            title: Text('Remove device'),
          ),
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'power':
        _togglePower(name);
      case 'panel':
        await _showDevicePanel(name);
      case 'edit':
        await _editDevice(name);
      case 'connect':
        setState(() {
          _mode = _PreviewMode.connect;
          _selectedGroup.clear();
          _connectFrom = name;
        });
      case 'trace':
        setState(() {
          _simOpen = true;
          _traceFrom = name;
        });
      case 'remove':
        await _removeDevice(name);
    }
  }

  Future<void> _openDeviceList() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _DeviceListSheet(intent: _intent),
    );
    if (chosen != null && mounted) await _editDevice(chosen);
  }

  @override
  Widget build(BuildContext context) {
    _ensureDerivedPlanCaches();
    final blockingHardware = _cachedHardwareIssues
        .where((i) => i.blocking)
        .toList(growable: false);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _undoEdit,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _redoEdit,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): _redoEdit,
        const SingleActivator(LogicalKeyboardKey.delete): () =>
            unawaited(_deleteSelection()),
        const SingleActivator(LogicalKeyboardKey.backspace): () =>
            unawaited(_deleteSelection()),
        const SingleActivator(LogicalKeyboardKey.keyA, control: true):
            _selectAllDevices,
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            _duplicateSelectedGroup,
        const SingleActivator(LogicalKeyboardKey.escape): _escapeMode,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              '${_intent.projectName} - topology',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (_editing) ...[
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _undo.isEmpty ? null : _undoEdit,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  tooltip: 'Redo',
                  onPressed: _redo.isEmpty ? null : _redoEdit,
                  icon: const Icon(Icons.redo),
                ),
              ],
              if (_editing)
                TextButton(
                  onPressed: () => setState(() {
                    _mode = _PreviewMode.view;
                    _placingChoice = null;
                    _rectCorner = null;
                    _selectedGroup.clear();
                    _connectFrom = null;
                  }),
                  child: const Text('Done'),
                )
              else
                TextButton.icon(
                  onPressed: () => setState(() => _mode = _PreviewMode.edit),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              if (_dirty)
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Saving' : 'Save'),
                ),
              PopupMenuButton<String>(
                tooltip: 'More actions',
                onSelected: (value) {
                  if (value == 'diagnose') {
                    _diagnose();
                  } else if (value == 'simulate') {
                    setState(() => _simOpen = !_simOpen);
                  } else if (value == 'export') {
                    showEngineeringDocsDialog(
                      context,
                      EngineeringDocExportService.fromPlan(_intent),
                    );
                  } else if (value == 'fault') {
                    _practiceFault();
                  } else if (value == 'mirror') {
                    _showLiveMirror();
                  } else if (value == 'immersive') {
                    setState(() => _immersive = !_immersive);
                  }
                },
                itemBuilder: (context) => [
                  if (_intent.nodes.isNotEmpty)
                    PopupMenuItem(
                      value: 'diagnose',
                      child: Text(
                        Localizations.localeOf(context).languageCode == 'ar'
                            ? 'تشخيص وإصلاح'
                            : 'Diagnose & Fix',
                      ),
                    ),
                  PopupMenuItem(
                    value: 'simulate',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.route_outlined),
                      title: Text(
                        _simOpen
                            ? 'Hide packet simulation'
                            : 'Simulate packet path',
                      ),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'export',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.description_outlined),
                      title: Text('Export engineering docs'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'fault',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.healing_outlined),
                      title: Text('Practice a fault on this network'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'mirror',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.screen_share_outlined),
                      title: Text('Live Packet Tracer mirror'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'immersive',
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        _immersive ? Icons.fullscreen_exit : Icons.fullscreen,
                      ),
                      title: Text(
                        _immersive
                            ? 'Exit immersive workspace'
                            : 'Immersive workspace',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              if (!_immersive)
                AppToolbar(
                  // One line, always: a wrapping status strip ate a
                  // second row of canvas height on phones.
                  leading: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${_intent.nodes.length} devices · '
                          '${_intent.links.length} cables'
                          '${_intent.routing.trim().isEmpty ? '' : ' · ${_intent.routing.toUpperCase()}'}'
                          '${_intent.vlans.isEmpty ? '' : ' · ${_intent.vlans.length} VLANs'}',
                          style: Theme.of(context).textTheme.labelLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AppTheme.s6),
                      Expanded(
                        child: Text(
                          _editing
                              ? (_placing
                                    ? 'Tap the workspace to place ${_placingChoice?.device.model ?? 'device'} · Done to stop'
                                    : _noting
                                    ? 'Tap the workspace to add a note'
                                    : _recting
                                    ? (_rectCorner == null
                                          ? 'Tap one corner of the rectangle'
                                          : 'Tap the opposite corner')
                                    : _selectingGroup
                                    ? 'Tap or lasso devices; align tools tidy the group'
                                    : _removing
                                    ? 'Select a device to remove'
                                    : _connecting
                                    ? (_connectFrom == null
                                          ? 'Select the first device'
                                          : 'Select the second device')
                                    : 'Select a device to edit')
                              : 'Pinch to zoom, drag canvas, tap for details',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!_immersive && _vlanPlanUnrouted)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.s12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'VLANs ${_intent.vlans.join(', ')} are defined, but '
                          'this plan has no inter-VLAN routing: each switch '
                          'keeps its clients in one broadcast domain. Add '
                          'router-on-a-stick if the VLANs must talk to each '
                          'other.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!_immersive && _editing)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.s12,
                    vertical: AppTheme.s6,
                  ),
                  // One horizontally scrolling row, never a wrapped
                  // second row: on a phone the wrap cost the canvas a
                  // full button row of height.
                  child: SizedBox(
                    height: 44,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Wrap(
                        spacing: AppTheme.s8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: _selectingGroup
                            ? [
                                OutlinedButton.icon(
                                  onPressed: _finishGroupSelection,
                                  icon: const Icon(Icons.done),
                                  label: Text(
                                    'Done (${_selectedGroup.length})',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _selectedGroup.isEmpty
                                      ? null
                                      : _duplicateSelectedGroup,
                                  icon: const Icon(Icons.copy_outlined),
                                  label: const Text('Duplicate'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _selectedGroup.length < 2
                                      ? null
                                      : _autoWireSelectedGroup,
                                  icon: const Icon(Icons.cable_outlined),
                                  label: const Text('Auto-wire'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _selectedGroup.isEmpty
                                      ? null
                                      : _saveSelectedBlock,
                                  icon: const Icon(Icons.bookmark_add_outlined),
                                  label: const Text('Save as block'),
                                ),
                              ]
                            : [
                                OutlinedButton.icon(
                                  onPressed: _addDevice,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add device'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _mode = _connecting
                                        ? _PreviewMode.edit
                                        : _PreviewMode.connect;
                                    _connectFrom = null;
                                  }),
                                  icon: const Icon(Icons.cable_outlined),
                                  label: Text(
                                    _connecting ? 'Cancel' : 'Connect cable',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _mode = _noting
                                        ? _PreviewMode.edit
                                        : _PreviewMode.note;
                                    _placingChoice = null;
                                    _rectCorner = null;
                                    _connectFrom = null;
                                  }),
                                  icon: const Icon(
                                    Icons.sticky_note_2_outlined,
                                  ),
                                  label: const Text('Note'),
                                  style: _noting
                                      ? OutlinedButton.styleFrom(
                                          backgroundColor: Theme.of(
                                            context,
                                          ).colorScheme.primaryContainer,
                                        )
                                      : null,
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _mode = _recting
                                        ? _PreviewMode.edit
                                        : _PreviewMode.rect;
                                    _placingChoice = null;
                                    _rectCorner = null;
                                    _connectFrom = null;
                                  }),
                                  icon: const Icon(Icons.crop_free_outlined),
                                  label: const Text('Rectangle'),
                                  style: _recting
                                      ? OutlinedButton.styleFrom(
                                          backgroundColor: Theme.of(
                                            context,
                                          ).colorScheme.primaryContainer,
                                        )
                                      : null,
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'More network tools',
                                  onSelected: (value) {
                                    switch (value) {
                                      case 'connections':
                                        _manageCables();
                                        break;
                                      case 'catalog':
                                        PacketTracerCatalogSheet.show(context);
                                        break;
                                      case 'devices':
                                        _openDeviceList();
                                        break;
                                      case 'select':
                                        setState(() {
                                          _mode = _PreviewMode.group;
                                          _selectedGroup.clear();
                                        });
                                        break;
                                      case 'remove':
                                        setState(() {
                                          _mode = _removing
                                              ? _PreviewMode.edit
                                              : _PreviewMode.remove;
                                          _connectFrom = null;
                                        });
                                        break;
                                      case 'path':
                                        _openPathExplorer();
                                        break;
                                      case 'blocks':
                                        _openReusableBlocks();
                                        break;
                                      case 'snap':
                                        setState(
                                          () => _snapToGrid = !_snapToGrid,
                                        );
                                        break;
                                      case 'labels':
                                        setState(
                                          () => _showLabels = !_showLabels,
                                        );
                                        break;
                                      case 'grid':
                                        setState(() => _showGrid = !_showGrid);
                                        break;
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: 'connections',
                                      child: Text('Manage connections'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'catalog',
                                      child: Text('Device and cable catalog'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'devices',
                                      child: Text('Device list'),
                                    ),
                                    const PopupMenuDivider(),
                                    const PopupMenuItem(
                                      value: 'select',
                                      child: Text('Select a device group'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove a device'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'path',
                                      child: Text('Explore a network path'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'blocks',
                                      child: Text('Reusable network blocks'),
                                    ),
                                    const PopupMenuDivider(),
                                    CheckedPopupMenuItem(
                                      value: 'snap',
                                      checked: _snapToGrid,
                                      child: const Text('Snap to grid'),
                                    ),
                                    CheckedPopupMenuItem(
                                      value: 'labels',
                                      checked: _showLabels,
                                      child: const Text('Device labels'),
                                    ),
                                    CheckedPopupMenuItem(
                                      value: 'grid',
                                      checked: _showGrid,
                                      child: const Text('Dot grid'),
                                    ),
                                  ],
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.tune, size: 18),
                                        SizedBox(width: 6),
                                        Text('More'),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                      ),
                    ),
                  ),
                ),
              if (!_immersive && blockingHardware.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          blockingHardware.first.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!_immersive && _simOpen) _buildSimulatorBar(context),
              if (_immersive)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _askInChat(
                        'Explain this topology in plain English: devices, links, routing and anything that looks wrong.',
                      ),
                      icon: const Icon(Icons.chat_bubble_outline, size: 18),
                      label: const Text('Ask NetBuilder'),
                    ),
                    IconButton(
                      tooltip: 'Exit immersive workspace',
                      onPressed: () => setState(() => _immersive = false),
                      icon: const Icon(Icons.fullscreen_exit),
                    ),
                  ],
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: TopologyCanvas(
                    intent: _intent,
                    downIfaces: _cachedDownIfaces,
                    selectedNode: _connectFrom,
                    workspaceMargin: _placing ? 280 : 0,
                    allowNodeDrag:
                        _editing && !_connecting && !_removing && !_placing,
                    layout: _layout?.cast<String, Offset?>(),
                    onNodeTap: _tapDevice,
                    onNodeSecondaryTap: _showNodeMenu,
                    onWorkspaceTap: _tapWorkspace,
                    snapToGrid: _snapToGrid,
                    marqueeSelection: _selectingGroup,
                    onMarqueeSelected: (names) =>
                        setState(() => _selectedGroup.addAll(names)),
                    showLayoutTools: _selectingGroup,
                    showLabels: _showLabels,
                    showGrid: _showGrid,
                    showLegend: !_immersive,
                    selectedNodes: _selectedSnapshot(),
                    traceNodes: _activeTrace?.hopNodes ?? const [],
                    activeTraceIndex: (_activeTrace?.hopNodes.length ?? 0) >= 2
                        ? _traceIndex
                        : null,
                    traceFailedAtActive:
                        _activeTrace != null &&
                        _activeTrace!.reachable == false &&
                        _activeTrace!.hopNodes.isNotEmpty &&
                        _traceIndex == _activeTrace!.hopNodes.length - 1,
                    packetListenable: _packetNotifier,
                    poweredOffNodes: _poweredOff,
                    stpRoles: _cachedStpRoles,
                    ospfAdjacency: _cachedOspfAdjacency,
                    canvasNotes: _canvasNotes,
                    canvasRects: _canvasRects,
                    onDeviceDropped: _placeDeviceAtType,
                    onModelDropped: _placeModelAt,
                    onCableDroppedOnNode: (cableId, node) {
                      if (_connectFrom == null || _connectFrom == node) {
                        setState(() {
                          _pendingCableId = cableId;
                          _placingChoice = null;
                          _mode = _PreviewMode.connect;
                          _connectFrom = node;
                        });
                      } else {
                        final from = _connectFrom!;
                        setState(() {
                          _connectFrom = null;
                          _mode = _PreviewMode.edit;
                        });
                        _connectDevices(from, node, preferredCableId: cableId);
                      }
                    },
                    onLayoutChanged: (positions) {
                      _recordUndo();
                      setState(() {
                        _layout = {
                          for (final e in positions.entries) e.key: e.value,
                        };
                        _dirty = true;
                      });
                    },
                  ),
                ),
              ),
              if (!_immersive && _editing && !_selectingGroup) _paletteBar(),
              if (!_immersive &&
                  _activeTrace != null &&
                  _activeTrace!.hopNodes.length >= 2)
                _buildTraceBar(context, _activeTrace!),
            ],
          ),
        ),
      ),
    );
  }

  /// The compact packet-path simulator: pick two devices, run the same
  /// reasoner the chat uses, and walk the resulting ladder on the canvas.
  Widget _buildSimulatorBar(BuildContext context) {
    final names = [for (final node in _intent.nodes) node.name];
    final from = names.contains(_traceFrom) ? _traceFrom : null;
    final to = names.contains(_traceTo) ? _traceTo : null;
    final canTrace = from != null && to != null && from != to;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s12,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Wrap(
        spacing: AppTheme.s8,
        runSpacing: AppTheme.s6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Simulate ping:'),
          DropdownButton<String>(
            value: from,
            hint: const Text('Source'),
            items: [
              for (final name in names)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => _traceFrom = value),
          ),
          const Icon(Icons.arrow_forward, size: 16),
          DropdownButton<String>(
            value: to,
            hint: const Text('Target'),
            items: [
              for (final name in names)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => _traceTo = value),
          ),
          FilledButton.tonal(
            onPressed: !canTrace
                ? null
                : () {
                    final verdict = TopologyReasoner.explain(
                      plan: _intent,
                      from: from,
                      to: to,
                      target: 'can $from ping $to',
                    );
                    _traceTimer?.cancel();
                    setState(() {
                      _traceTimer = null;
                      _traceFrom = from;
                      _traceTo = to;
                      _activeTrace = verdict;
                      _refreshPdu();
                      _traceIndex = 0;
                      _packetProgress = 0;
                    });
                    _syncPacketNotifier();
                  },
            child: const Text('Trace'),
          ),
        ],
      ),
    );
  }

  /// The packet-level PDU walk for the active trace, recomputed whenever
  /// the verdict is (the events list reads it; simulation itself is pure
  /// plan analysis in PacketSimulationService).
  void _refreshPdu() {
    final trace = _activeTrace;
    _activePdu = trace == null
        ? null
        : PacketSimulationService.simulatePing(_intent, trace.from, trace.to);
  }

  void _clearTrace() {
    _traceTimer?.cancel();
    setState(() {
      _traceTimer = null;
      _activeTrace = null;
      _activePdu = null;
      _traceIndex = 0;
      _packetProgress = 0;
    });
    _syncPacketNotifier();
  }

  /// Arm tap-to-place for [choice] (Packet Tracer's palette behaviour:
  /// pick a device, tap the workspace, it lands there).
  void _startPlacingChoice(PtDeviceChoice choice) {
    setState(() {
      _placingChoice = choice;
      _mode = _PreviewMode.place;
      _connectFrom = null;
      _pendingCableId = null;
    });
  }

  /// A specific catalog model dropped on the workspace (palette v2 drag).
  void _placeModelAt(String model, Offset position) {
    final device = PacketTracerCatalog.instance.device(model);
    if (device == null || device.variants.isEmpty) return;
    _placePickedDevice(PtDeviceChoice(device, device.variants.first), position);
  }

  /// Open the live mirror: Packet Tracer's actual window (latest run
  /// screenshot) beside this plan, refreshed every few seconds while open.
  void _showLiveMirror() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _LiveMirrorSheet(),
    );
  }

  /// Packet Tracer's bottom palette: connections toolbar on top (Auto plus
  /// every buildable cable kind, drawn in its workspace colour), device
  /// categories below. Picking a cable enters connect mode with that kind
  /// pending - the next two device taps wire directly when a free
  /// compatible pair exists; picking a device arms tap-to-place.
  Widget _paletteBar() {
    final scheme = Theme.of(context).colorScheme;
    String shortLabel(String id) => switch (id) {
      'auto' => 'Auto',
      'copper' => 'Copper',
      'copper-cross' => 'Cross-over',
      'fiber-single' => 'Fiber SM',
      'fiber-multi' => 'Fiber MM',
      'fiber' => 'Fiber',
      'serial-dce' => 'Serial DCE',
      'serial-dte' => 'Serial DTE',
      'serial' => 'Serial',
      'phone' => 'Phone',
      'coaxial' => 'Coax',
      'octal' => 'Octal',
      'ioe' => 'IoE',
      'usb' => 'USB',
      'console' => 'Console',
      _ => id,
    };
    Widget cableTile(String id, String label, Widget swatch) {
      final selected = _pendingCableId == id && _connecting;
      final tile = Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.rSm),
          onTap: () => setState(() {
            _pendingCableId = id;
            _placingChoice = null;
            _mode = _PreviewMode.connect;
            _connectFrom = null;
          }),
          child: Container(
            width: 56,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTheme.rSm),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                swatch,
                const SizedBox(height: 2),
                Text(
                  shortLabel(id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9),
                ),
              ],
            ),
          ),
        ),
      );
      // Long-press drag, not a plain Draggable: inside this horizontal
      // strip a plain Draggable wins every swipe, so the cable slider
      // could never be slid along. Swipe scrolls; long-press picks up.
      return LongPressDraggable<String>(
        data: 'cable:$id',
        feedback: Material(
          color: Colors.transparent,
          child: id == 'auto'
              ? const Icon(Icons.bolt_outlined, size: 28)
              : SizedBox(
                  width: 44,
                  height: 18,
                  child: CustomPaint(painter: _CableSwatchPainter(id)),
                ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: tile),
        child: tile,
      );
    }

    Widget modelTile(PtDevice device) {
      final selected = _placing && _placingChoice?.device.model == device.model;
      final tile = Tooltip(
        message: device.model,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.rSm),
          onTap: () => _startPlacingChoice(
            PtDeviceChoice(device, device.variants.first),
          ),
          child: Container(
            width: 58,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTheme.rSm),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 40,
                  height: 28,
                  child: CustomPaint(
                    painter: PtGlyphPainter(kind: ptGlyphKind(device.type)),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  device.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9),
                ),
              ],
            ),
          ),
        ),
      );
      // Long-press drag for the same reason as the cable tiles: a plain
      // Draggable swallows the swipe that should slide this strip.
      return LongPressDraggable<String>(
        data: 'model:${device.model}',
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: 48,
            height: 34,
            child: CustomPaint(
              painter: PtGlyphPainter(kind: ptGlyphKind(device.type)),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: tile),
        child: tile,
      );
    }

    final catalog = PacketTracerCatalog.instance;
    const categories = [
      ('router', 'Routers'),
      ('switch', 'Switches'),
      ('pc', 'PCs'),
      ('laptop', 'Laptops'),
      ('server', 'Servers'),
      ('firewall', 'Firewalls'),
      ('wireless', 'Access Pts'),
      ('wireless-router', 'WL Routers'),
      ('printer', 'Printers'),
      ('phone', 'Phones'),
      ('cloud', 'Cloud'),
    ];
    if (_cachedPaletteCategory != _paletteCategory) {
      _cachedPaletteCategory = _paletteCategory;
      _cachedPaletteModels = catalog.search(
        '',
        type: _paletteCategory,
        availableOnly: true,
      );
    }
    final paletteModels = _cachedPaletteModels;
    // Collapsed by default on phones: three palette rows cost the
    // canvas ~150px of height there. Wide screens start expanded.
    final collapsed =
        _paletteCollapsed ?? MediaQuery.sizeOf(context).width < 600;
    final decoration = BoxDecoration(
      color: AppPalette.panel(scheme),
      border: Border(top: BorderSide(color: AppPalette.hairline(scheme))),
    );
    if (collapsed) {
      return Container(
        decoration: decoration,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.s8),
        child: InkWell(
          onTap: () => setState(() => _paletteCollapsed = false),
          child: SizedBox(
            height: 40,
            child: Row(
              children: [
                Icon(Icons.devices_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: AppTheme.s8),
                const Text('Devices & cables'),
                const Spacer(),
                Icon(Icons.expand_more, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: decoration,
      padding: const EdgeInsets.symmetric(vertical: AppTheme.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppTheme.s12, right: 2),
            child: Row(
              children: [
                Text(
                  'Devices & cables',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Collapse palette',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _paletteCollapsed = true),
                  icon: const Icon(Icons.expand_less, size: 20),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.s8),
              children: [
                cableTile(
                  'auto',
                  'Auto-Connect',
                  Icon(Icons.bolt_outlined, size: 20, color: scheme.primary),
                ),
                for (final cable in catalog.cables.where(
                  (c) => c.templateAvailable,
                ))
                  cableTile(
                    cable.id,
                    cable.label,
                    SizedBox(
                      width: 34,
                      height: 14,
                      child: CustomPaint(
                        painter: _CableSwatchPainter(cable.id),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Packet Tracer's palette structure: a category row, then that
          // category's models - place a specific 2911, not just "a router".
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.s8),
              children: [
                for (final (type, label) in categories)
                  Padding(
                    padding: const EdgeInsets.only(right: AppTheme.s6),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _paletteCategory == type,
                      onSelected: (_) =>
                          setState(() => _paletteCategory = type),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 60,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.s8),
              children: [
                if (paletteModels.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(AppTheme.s12),
                    child: Text('No placeable models in this category yet.'),
                  )
                else
                  for (final device in paletteModels) modelTile(device),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Open a generated break-fix fault on this very network (the Press
  /// Practice path, from the canvas): the lab screen simulates the broken
  /// CLI and the repair against this plan's real names, ports and IPs.
  void _practiceFault() {
    final scenario = DynamicBreakFixGenerator.fromPlan(
      _intentWithCurrentLayout,
    );
    if (scenario == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This network needs at least two devices to practise a fault.',
          ),
        ),
      );
      return;
    }
    final arabic = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BreakFixLabScreen(scenario: scenario, arabic: arabic),
      ),
    );
  }

  /// The OSI layer a reasoner check belongs to, Packet Tracer's simulation
  /// pane style: Link/Cables are physical, the rest of the ladder is L3.
  String _osiLayer(String check) => switch (check) {
    'Link' || 'Cables' => 'L1 · Physical',
    'Addressing' ||
    'Subnet' ||
    'Gateway' ||
    'Duplicates' ||
    'Routing' => 'L3 · Network',
    _ => '—',
  };

  Widget _buildTraceBar(BuildContext context, ReachabilityVerdict trace) {
    final nodes = trace.hopNodes;
    final currentHop = nodes[_traceIndex.clamp(0, nodes.length - 1)];
    final isBlockedEnd =
        trace.reachable == false && _traceIndex == nodes.length - 1;
    final blockedStep = trace.ladder.where((s) => s.blocked).firstOrNull;
    final activeStep = trace.ladder.isEmpty
        ? null
        : trace.ladder[_traceIndex.clamp(0, trace.ladder.length - 1)];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous hop',
                onPressed: _traceIndex <= 0
                    ? null
                    : () {
                        _traceTimer?.cancel();
                        setState(() {
                          _traceTimer = null;
                          _traceIndex--;
                          _packetProgress = 0;
                        });
                        _syncPacketNotifier();
                      },
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: _traceTimer != null ? 'Pause trace' : 'Play trace',
                onPressed: () => _toggleTracePlayback(nodes.length),
                icon: Icon(
                  _traceTimer != null ? Icons.pause_circle : Icons.play_circle,
                ),
              ),
              Expanded(
                child: Text(
                  'Step ${_traceIndex + 1} of ${nodes.length} · $currentHop',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isBlockedEnd
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next hop',
                onPressed: _traceIndex + 1 >= nodes.length
                    ? null
                    : () {
                        _traceTimer?.cancel();
                        setState(() {
                          _traceTimer = null;
                          _traceIndex++;
                          _packetProgress = 0;
                        });
                        _syncPacketNotifier();
                      },
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: 'Simulation events',
                onPressed: () =>
                    setState(() => _simEventsOpen = !_simEventsOpen),
                icon: Icon(
                  _simEventsOpen
                      ? Icons.list_alt_outlined
                      : Icons.list_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Clear trace',
                onPressed: _clearTrace,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppTag(
                label: trace.reachable == true ? 'reachable' : 'blocked',
                tone: trace.reachable == true
                    ? AppTone.success
                    : AppTone.danger,
              ),
              const SizedBox(width: AppTheme.s8),
              Expanded(
                child: Text(
                  activeStep == null
                      ? 'No check applies to this plan.'
                      : '${activeStep.check}: ${activeStep.detail}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isBlockedEnd
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
            ],
          ),
          if (isBlockedEnd && blockedStep != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 2),
              child: Text(
                'Blocked at: ${blockedStep.check}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          // Packet Tracer's simulation event list: every reasoner check in
          // order, the current step highlighted, scrollable when long.
          if (_simEventsOpen && trace.ladder.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < trace.ladder.length; i++)
                      ListTile(
                        dense: true,
                        minTileHeight: 30,
                        contentPadding: const EdgeInsets.only(left: 12),
                        leading: Icon(
                          trace.ladder[i].blocked
                              ? Icons.error_outline
                              : trace.ladder[i].cannotTell
                              ? Icons.help_outline
                              : Icons.check_circle_outline,
                          size: 16,
                          color: trace.ladder[i].blocked
                              ? Theme.of(context).colorScheme.error
                              : null,
                        ),
                        title: Text(
                          '${_osiLayer(trace.ladder[i].check)} · ${trace.ladder[i].check}: ${trace.ladder[i].detail}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                i ==
                                    _traceIndex.clamp(
                                      0,
                                      trace.ladder.length - 1,
                                    )
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    if (_activePdu != null) ...[
                      const ListTile(
                        dense: true,
                        minTileHeight: 30,
                        contentPadding: EdgeInsets.only(left: 12),
                        title: Text(
                          'Packet walk',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Tap any step to learn why it happens. Derived from cables '
                          'and addressing',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      for (final (index, event) in _activePdu!.events.indexed)
                        ListTile(
                          trailing: const Icon(Icons.help_outline, size: 16),
                          onTap: () =>
                              explainPacket(context, _activePdu!.events, index),
                          dense: true,
                          minTileHeight: 30,
                          contentPadding: const EdgeInsets.only(left: 12),
                          leading: Icon(
                            switch (event.kind) {
                              PduKind.blocked => Icons.error_outline,
                              PduKind.delivered => Icons.check_circle_outline,
                              PduKind.routedHop => Icons.router_outlined,
                              PduKind.dnsQuery ||
                              PduKind.dnsReply => Icons.dns_outlined,
                              PduKind.arpRequest ||
                              PduKind.arpReply => Icons.cable_outlined,
                              PduKind.dhcpDiscover ||
                              PduKind.dhcpOffer ||
                              PduKind.dhcpRequest ||
                              PduKind.dhcpAck =>
                                Icons.settings_ethernet_outlined,
                              PduKind.aclCheck => Icons.security_outlined,
                              PduKind.natTranslation => Icons.swap_horiz,
                              _ => Icons.send_outlined,
                            },
                            size: 16,
                            color: event.kind == PduKind.blocked
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                          title: Text(
                            '${event.kind.name} @ ${event.atDevice}: '
                            '${event.detail}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A miniature of one cable kind as Packet Tracer's connections toolbar
/// draws it: solid/dashed stroke, or the zigzag for serial/coaxial kinds.
class _CableSwatchPainter extends CustomPainter {
  final String cableId;
  const _CableSwatchPainter(this.cableId);

  @override
  void paint(Canvas canvas, Size size) {
    final style = ptCableStyle(cableId);
    final paint = Paint()
      ..color = style.color
      ..strokeWidth = math.max(1.6, style.width * 1.5)
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    const x0 = 1.0;
    final x1 = size.width - 1;
    if (style.zigzag) {
      final path = Path()..moveTo(x0, y);
      var up = true;
      for (var x = x0 + 6; x < x1; x += 6) {
        path.lineTo(x, up ? y - 3.2 : y + 3.2);
        up = !up;
      }
      path.lineTo(x1, y);
      canvas.drawPath(path, paint);
      return;
    }
    final dash = style.dash;
    if (dash == null) {
      canvas.drawLine(Offset(x0, y), Offset(x1, y), paint);
      return;
    }
    var x = x0;
    var on = true;
    var i = 0;
    while (x < x1) {
      final next = math.min(x1, x + dash[i % dash.length]);
      if (on) canvas.drawLine(Offset(x, y), Offset(next, y), paint);
      x = next;
      on = !on;
      i++;
    }
  }

  @override
  bool shouldRepaint(covariant _CableSwatchPainter old) =>
      old.cableId != cableId;
}

/// The device roster: every device with its cables and addresses, searchable,
/// and one tap away from its editor. It owns its search controller so the
/// controller lives exactly as long as the sheet does - disposing it when the
/// route future completes would race the sheet's closing animation.
class _DeviceListSheet extends StatefulWidget {
  final NetworkIntent intent;

  const _DeviceListSheet({required this.intent});

  @override
  State<_DeviceListSheet> createState() => _DeviceListSheetState();
}

class _DeviceListSheetState extends State<_DeviceListSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final nodes = widget.intent.nodes
        .where(
          (n) =>
              query.isEmpty ||
              n.name.toLowerCase().contains(query) ||
              n.type.toLowerCase().contains(query) ||
              (n.model ?? '').toLowerCase().contains(query),
        )
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.s16),
              child: TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Find a device',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: nodes.isEmpty
                  ? const Center(child: Text('No device matches.'))
                  : ListView.builder(
                      itemCount: nodes.length,
                      itemBuilder: (context, index) {
                        final node = nodes[index];
                        final cables = widget.intent.links
                            .where((l) => l.a == node.name || l.b == node.name)
                            .length;
                        final addresses = widget.intent.addressing
                            .where((a) => a.node == node.name)
                            .map((a) => a.ipCidr)
                            .join(', ');
                        return ListTile(
                          leading: Icon(
                            _deviceIcon(node.type),
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(node.name),
                          subtitle: Text(
                            '${node.type}'
                            '${node.model == null ? '' : ' · ${node.model}'}'
                            ' · $cables cable${cables == 1 ? '' : 's'}'
                            '${addresses.isEmpty ? '' : ' · $addresses'}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.pop(context, node.name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Packet Tracer's device terminal: a dark console over the plan. Commands
/// are answered by [DeviceCliSession] (`show …`, `ping`, hosts' `ipconfig`);
/// a config-mode `ip address` flows back through [onIntentChanged] so the
/// canvas, link lights and saved plan all move together.
class _DeviceCliPanel extends StatefulWidget {
  final NetworkIntent intent;
  final String deviceName;
  final ValueChanged<NetworkIntent>? onIntentChanged;

  const _DeviceCliPanel({
    required this.intent,
    required this.deviceName,
    this.onIntentChanged,
  });

  @override
  State<_DeviceCliPanel> createState() => _DeviceCliPanelState();
}

class _DeviceCliPanelState extends State<_DeviceCliPanel>
    with WidgetsBindingObserver {
  late final DeviceCliSession _session;
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final List<String> _lines = [];
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();

  // Typing assist for the line being typed, reassessed on every keystroke
  // from the same session submitted lines run on, so the colour and the
  // next-word hint can never disagree with what Enter would do.
  CliAssist _assist = const CliAssist.empty();

  // The corrected commands offered after an Enter on a wrong line. Frozen
  // at that moment: going back to edit the line, Escape or tapping away
  // puts them away again.
  List<CliSuggestion> _corrections = const [];
  bool _showCorrections = false;

  // The exact line Escape/tap-away dismissed the live correction popup
  // for. Editing the line (any different text) brings the live popup
  // back; staying on the same text keeps it away.
  String? _dismissedText;

  @override
  void initState() {
    super.initState();
    _session = DeviceCliSession(
      intent: widget.intent,
      deviceName: widget.deviceName,
    );
    _controller.addListener(_onInputChanged);
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_onFocusChanged);
    _lines.add(
      _session.isHost
          ? 'Packet Tracer PC Desktop - Command Prompt'
          : 'Cisco IOS Software (simulated from this plan)',
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_onFocusChanged);
    _controller.removeListener(_onInputChanged);
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The keyboard opening shrinks the sheet on phones: keep the prompt
  /// field scrolled into view so the student sees what they type.
  @override
  void didChangeMetrics() {
    if (_focus.hasFocus) _revealField();
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) _revealField();
  }

  void _revealField() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _fieldKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.7,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
    });
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      _assist = _session.assess(_controller.text);
      // Editing the line is going back on it, so the corrected choices
      // from a refused Enter no longer apply, and a popup dismissed for
      // the old text may show for the new one.
      _showCorrections = false;
      _corrections = const [];
      if (_controller.text != _dismissedText) _dismissedText = null;
    });
  }

  void _dismissCorrections() {
    final hadLivePopup =
        _assist.state == CliTyping.invalid && _assist.suggestions.isNotEmpty;
    if (!_showCorrections && !hadLivePopup) return;
    setState(() {
      _showCorrections = false;
      _corrections = const [];
      _dismissedText = _controller.text;
    });
  }

  void _scrollToBottom() {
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

  /// A wrong line that Enter refuses to run: echo it like any submitted
  /// line, say so with the reason where it failed, and keep the closest
  /// commands of this mode as tappable choices under the input. The typed
  /// line stays in the field so it can be edited instead.
  void _refuseLine(String input, String promptBefore, CliAssist assist) {
    setState(() {
      _lines.add('$promptBefore $input');
      _lines.add('Wrong command.');
      final problem = assist.problem;
      if (problem != null && problem.isNotEmpty) _lines.add(problem);
      _corrections = assist.suggestions;
      _showCorrections = true;
      // Pressing Enter on the line again asks for the corrections anew,
      // even if Escape had put them away for this exact text.
      _dismissedText = null;
    });
    _scrollToBottom();
  }

  /// A tapped corrected choice. A complete command runs through the
  /// normal submit path, as if it had been typed; one that still needs
  /// its argument (`ping <ip-or-hostname>`) is filled in with the
  /// placeholder selected instead of running literally.
  void _runSuggestion(CliSuggestion suggestion) {
    final command = suggestion.command;
    final open = command.indexOf('<');
    if (open >= 0) {
      final close = command.indexOf('>', open);
      _controller.value = TextEditingValue(
        text: command,
        selection: close > open
            ? TextSelection(baseOffset: open, extentOffset: close + 1)
            : TextSelection.collapsed(offset: command.length),
      );
      _focus.requestFocus();
      return;
    }
    _submit(command);
  }

  void _submit(String raw) {
    final input = raw.trim();
    _focus.requestFocus();
    if (input.isEmpty) return;
    final lower = input.toLowerCase();
    if (lower == 'cls' || lower == 'clr') {
      _controller.clear();
      setState(() {
        _lines.clear();
        _showCorrections = false;
        _corrections = const [];
      });
      return;
    }
    // Enter on a wrong line is refused, not run (`cls` above is valid in
    // every mode, and a partial line still goes to the session, which
    // answers incomplete). The submitted text is assessed here rather
    // than read back from the field, so a tapped suggestion is judged
    // on its own words.
    final assist = _session.assess(input);
    if (assist.state == CliTyping.invalid) {
      _refuseLine(input, _session.prompt, assist);
      return;
    }
    final promptBefore = _session.prompt;
    final reply = _session.handle(input);
    _controller.clear();
    setState(() {
      _lines.add('$promptBefore $input');
      _lines.addAll(reply.lines);
      _showCorrections = false;
      _corrections = const [];
    });
    if (reply.updatedIntent != null) {
      widget.onIntentChanged?.call(reply.updatedIntent!);
    }
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.45,
      color: const Color(0xFFD6DEE8),
    );
    // Live colour for the line being typed only; the prompt and the
    // printed history keep the console's plain colour.
    // Real-time colour after every letter: green while the line is a
    // finished command OR a correct start of one (partial), red as soon
    // as no command of this mode can start like this.
    final inputStyle = textStyle.copyWith(
      color: switch (_assist.state) {
        CliTyping.valid || CliTyping.partial => const Color(0xFF69DB7C),
        CliTyping.invalid => const Color(0xFFFF6B6B),
        CliTyping.empty => const Color(0xFFD6DEE8),
      },
    );
    // Live correction popup: shown while typing an invalid line (not
    // only after Enter refuses it), with the reason it is wrong. Frozen
    // post-Enter choices remain the fallback when the live list is empty.
    final liveDismissed =
        _dismissedText != null && _controller.text == _dismissedText;
    final shownSuggestions =
        !liveDismissed && _assist.state == CliTyping.invalid
        ? (_assist.suggestions.isNotEmpty
              ? _assist.suggestions
              : (_showCorrections ? _corrections : const <CliSuggestion>[]))
        : (_showCorrections && !liveDismissed
              ? _corrections
              : const <CliSuggestion>[]);
    final showLiveProblem =
        !liveDismissed &&
        _assist.state == CliTyping.invalid &&
        (_assist.problem?.isNotEmpty ?? false);
    // What can still follow the line: the words that finish a partial
    // line, or the optional continuations of a whole one.
    final showHint =
        _assist.nextWords.isNotEmpty &&
        (_assist.state == CliTyping.partial ||
            _assist.state == CliTyping.valid);
    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.s8),
      decoration: BoxDecoration(
        color: const Color(0xFF101418),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      padding: const EdgeInsets.all(AppTheme.s10),
      // Tapping away puts the corrected choices away (Escape and
      // editing the line do the same); taps on the field or on a choice
      // are won by those widgets below.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismissCorrections,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              // With the keyboard open the console gives up height so the
              // prompt and the typed line stay on screen.
              constraints: BoxConstraints(
                maxHeight: MediaQuery.viewInsetsOf(context).bottom > 0
                    ? 140
                    : 240,
              ),
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final line in _lines)
                      SelectableText(
                        line.isEmpty ? ' ' : line,
                        style: textStyle,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppTheme.s6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(_session.prompt, style: textStyle),
                const SizedBox(width: AppTheme.s6),
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape):
                          _dismissCorrections,
                    },
                    child: TextField(
                      key: _fieldKey,
                      controller: _controller,
                      focusNode: _focus,
                      style: inputStyle,
                      cursorColor: const Color(0xFFD6DEE8),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        hintText: _session.isHost
                            ? 'ipconfig · ping <device>'
                            : 'show ip interface brief',
                        hintStyle: textStyle.copyWith(
                          color: const Color(
                            0xFFD6DEE8,
                          ).withValues(alpha: 0.45),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                      onSubmitted: _submit,
                    ),
                  ),
                ),
              ],
            ),
            if (showHint) ...[
              const SizedBox(height: AppTheme.s6),
              Text(
                _assist.nextWords.join(' · '),
                style: textStyle.copyWith(
                  color: const Color(0xFFD6DEE8).withValues(alpha: 0.45),
                ),
              ),
            ],
            if (showLiveProblem) ...[
              const SizedBox(height: AppTheme.s6),
              Text(
                _assist.problem!,
                style: textStyle.copyWith(
                  fontSize: 11,
                  color: const Color(0xFFFF6B6B),
                ),
              ),
            ],
            if (shownSuggestions.isNotEmpty) ...[
              const SizedBox(height: AppTheme.s8),
              for (final suggestion in shownSuggestions)
                InkWell(
                  onTap: () => _runSuggestion(suggestion),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppTheme.s6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          suggestion.command,
                          style: textStyle.copyWith(
                            color: const Color(0xFF69DB7C),
                          ),
                        ),
                        if (suggestion.description.isNotEmpty)
                          Text(
                            suggestion.description,
                            style: textStyle.copyWith(
                              fontSize: 11,
                              color: const Color(
                                0xFFD6DEE8,
                              ).withValues(alpha: 0.55),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Live mirror of the real Packet Tracer window during an autopilot run:
/// latest screenshot plus run state (phase, current action, devices done,
/// inventory match counts), refreshed every three seconds while open.
class _LiveMirrorSheet extends StatefulWidget {
  const _LiveMirrorSheet();

  @override
  State<_LiveMirrorSheet> createState() => _LiveMirrorSheetState();
}

class _LiveMirrorSheetState extends State<_LiveMirrorSheet> {
  AutopilotService? _svc;
  Timer? _timer;
  Map<String, dynamic>? _status;
  Map<String, dynamic>? _summary;
  Uint8List? _image;
  String? _shotName;
  String? _inventoryLine;
  String _error = '';
  bool _loading = true;
  bool _refreshInFlight = false;

  @override
  void initState() {
    super.initState();
    try {
      _svc = AutopilotService.of(context);
    } catch (_) {
      _error = 'Local engine service unavailable.';
    }
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    final svc = _svc;
    if (svc == null) {
      _refreshInFlight = false;
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final status = await svc.statusDetails();
      Map<String, dynamic>? summary;
      try {
        summary = await svc.runSummary();
      } catch (_) {}
      List<Map<String, dynamic>> shots = const [];
      try {
        shots = await svc.shots();
      } catch (_) {}
      var image = _image;
      String? shotName;
      if (shots.isNotEmpty) {
        shotName = shots.first['name']?.toString();
        if (shotName != null && (shotName != _shotName || image == null)) {
          try {
            final shot = await svc.shot(shotName);
            final data = shot['data'];
            if (data is String && data.isNotEmpty) image = base64Decode(data);
          } catch (_) {}
        }
      } else {
        image = null;
      }
      String? invLine;
      try {
        final inv = await svc.inventory();
        final counts = (inv['report'] as Map?)?['counts'] as Map?;
        if (counts != null) {
          invLine =
              'Inventory: ${counts['match'] ?? '?'} matched · '
              '${counts['empty'] ?? '?'} empty · '
              '${counts['unknown'] ?? '?'} unknown';
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _status = status;
        _summary = summary;
        _image = image;
        _shotName = shotName;
        _inventoryLine = invLine;
        _error = '';
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    } finally {
      _refreshInFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final running = _status?['running'] == true;
    final activity = _status?['activity']?.toString();
    final phase = _summary?['phase']?.toString();
    String? nowLine;
    final results = _summary?['action_results'] as Map?;
    if (results != null && results.isNotEmpty) {
      MapEntry<dynamic, dynamic>? best;
      for (final e in results.entries) {
        if (e.value is! Map) continue;
        if (best == null ||
            '${(e.value as Map)['updated']}'.compareTo(
                  '${(best.value as Map)['updated']}',
                ) >
                0) {
          best = e;
        }
      }
      if (best != null) {
        nowLine = 'Now: ${best.key} — ${(best.value as Map)['status'] ?? ''}';
      }
    }
    return FractionallySizedBox(
      heightFactor: 0.85,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.screen_share_outlined),
            title: const Text('Live Packet Tracer mirror'),
            subtitle: Text(
              _error.isNotEmpty
                  ? 'Engine unreachable'
                  : running
                  ? 'Running${activity == null ? '' : ' · $activity'}'
                        '${phase == null ? '' : ' · $phase'}'
                  : 'Idle - start a build run to watch it here',
            ),
            trailing: IconButton(
              tooltip: 'Refresh mirror',
              icon: const Icon(Icons.refresh),
              onPressed: _refresh,
            ),
          ),
          if (_error.isNotEmpty)
            AppBanner(tone: AppTone.danger, dense: true, message: _error),
          if (_loading && _image == null)
            const Padding(
              padding: EdgeInsets.all(AppTheme.s24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_image != null) ...[
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppPalette.hairline(scheme)),
                borderRadius: BorderRadius.circular(AppTheme.rMd),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.memory(_image!, fit: BoxFit.contain),
            ),
            const SizedBox(height: AppTheme.s6),
            Text(
              'Latest screenshot${_shotName == null ? '' : ' · $_shotName'}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ] else if (!_loading)
            const Text(
              'No screenshots yet. They appear after a Packet Tracer '
              'Autopilot run captures the screen.',
            ),
          const SizedBox(height: AppTheme.s12),
          if (nowLine != null)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.build_outlined, size: 18),
              title: Text(nowLine),
            ),
          if (_summary?['devices_done'] != null)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.devices_outlined, size: 18),
              title: Text('Devices done: ${_summary!['devices_done']}'),
            ),
          if (_inventoryLine != null)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.inventory_2_outlined, size: 18),
              title: Text(_inventoryLine!),
            ),
          const SizedBox(height: AppTheme.s8),
          Text(
            'This canvas is the plan; the image above is Packet '
            "Tracer\u2019s actual window.",
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

IconData _deviceIcon(String type) => switch (type.toLowerCase()) {
  'router' => Icons.router,
  'switch' => Icons.settings_ethernet,
  'firewall' => Icons.security,
  'server' => Icons.dns_outlined,
  'cloud' => Icons.cloud_outlined,
  'pc' => Icons.computer,
  'laptop' => Icons.laptop_mac,
  'printer' => Icons.print_outlined,
  'phone' => Icons.phone_iphone,
  'wireless' || 'accesspoint' => Icons.wifi,
  _ => Icons.circle_outlined,
};
