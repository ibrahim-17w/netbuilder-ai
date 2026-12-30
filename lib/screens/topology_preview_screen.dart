import '../l10n/localized_label.dart';
import '../widgets/offline_lab_dialog.dart';
import '../widgets/bidirectional_path_dialog.dart';
import '../widgets/topology_lookup_dialog.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter/material.dart';
import 'expand_department.dart';
import 'network_studio_screen.dart';
import '../services/cable_port_swap.dart';
import '../widgets/cable_port_swap_sheet.dart';
import '../services/validator_service.dart';
import '../widgets/pkt_logical_drawing_notice.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../models/network_intent.dart';
import '../services/engineering_doc_export_service.dart';
import '../services/topology_reasoner.dart';
import '../services/lab_handout.dart';
import '../widgets/lab_handout_dialog.dart';
import '../services/human_language.dart';
import '../services/network_block_service.dart';
import '../services/layout_preference_service.dart';
import '../services/topology_draft_store.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/autopilot_service.dart';
import '../services/config_explainer.dart';
import '../services/design_quality_service.dart';
import '../services/device_cli_simulator.dart';
import '../services/settings_service.dart';
import '../services/packet_simulation_service.dart';
import '../services/labs/dynamic_break_fix_generator.dart';
import '../services/protocol_state.dart';
import '../services/topology_edit_service.dart';
import '../services/topology_dependency_edits.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/hardware_check.dart';
import '../widgets/address_import_dialog.dart';
import '../widgets/ip_renumber_dialog.dart';
import '../widgets/topology_editor_batch_dialogs.dart';
import '../services/topology_editor_batch.dart';
import '../widgets/local_plan_preflight_dialogs.dart';
import '../widgets/android_pkt_fit_dialog.dart';
import 'modeled_link_focus_screen.dart';
import 'department_canvas_screen.dart';
import '../services/packet_tracer_export_layout.dart';
import '../widgets/pkt_plan_save_preflight.dart';
import '../services/anchored_topology_note.dart';
import '../services/design_invariant_review.dart';
import 'scratch_rehearsal_screen.dart';
import '../services/topology_scope.dart';
import '../widgets/topology_scope_dialog.dart';
import '../widgets/bulk_port_descriptions_dialog.dart';
import '../widgets/device_port_rack.dart';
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
import 'plan_health_review.dart';
import 'subnet_worksheet_screen.dart';
import 'topology_outline_screen.dart';
import 'unplugged_link_screen.dart';
import 'modeled_what_if_screen.dart';
import 'scoped_port_screen.dart';
import 'local_plan_tools_screen.dart';
import 'local_change_impact_views.dart';
import '../services/local_change_impact.dart';
import '../services/project_checks.dart';
import '../services/memory_service.dart';
import 'package:provider/provider.dart';
import 'plan_offline_reviews_screen.dart';
import 'classroom_capacity_screen.dart';

T? _firstOrNull<T>(Iterable<T> values, bool Function(T value) matches) {
  for (final value in values) {
    if (matches(value)) return value;
  }
  return null;
}

/// Plan diagram with direct device, cable, address, and layout editing.
/// The shell switched projects or revisions while this editor was open.
class TopologySaveConflict implements Exception {
  const TopologySaveConflict();
}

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
  final String? projectStorageId;
  final String? projectDraftBase;
  final String? artifactTarget;

  const TopologyPreviewScreen({
    super.key,
    required this.intent,
    this.onLayoutChanged,
    this.onIntentSaved,
    this.initialTrace,
    this.startInEditMode = false,
    this.diagnose = false,
    this.chatProjectKey,
    this.projectStorageId,
    this.projectDraftBase,
    this.artifactTarget,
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
  final _draftStore = TopologyDraftStore();
  late final String _draftBase =
      widget.projectDraftBase ?? widget.intent.buildRevision;
  String? get _draftScope {
    final chat = widget.chatProjectKey;
    return widget.projectStorageId ??
        (chat == null || chat.isEmpty
            ? null
            : LocalProjectScope.conversation(chat));
  }

  Timer? _draftTimer;
  late final AppLifecycleListener _draftLifecycle;
  Future<void> _draftWrites = Future<void>.value();
  NetworkIntent? _recoveryCandidate;
  Map<String, Offset?> _legacyLayout = {};
  DraftWrite? _draftStatus;
  int _draftChange = 0;
  int _draftWrittenChange = -1;

  bool get _currentDraftRecoverable =>
      _draftStatus == DraftWrite.saved && _draftChange == _draftWrittenChange;
  bool _exitPrompt = false;
  bool _allowExit = false;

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
    _draftLifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed &&
            _draftTimer?.isActive == true) {
          _flushDraft();
        }
      },
    );
    _intent = widget.intent;
    _parseAnnotations();
    _poweredOff = poweredOffByNote(_intent);
    if (widget.startInEditMode) _mode = _PreviewMode.edit;
    _activeTrace = widget.initialTrace;
    _traceFrom = _activeTrace?.from;
    _traceTo = _activeTrace?.to;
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
    final nodes = _traversableHops(trace);
    final link = _traceIndex + 1 < nodes.length
        ? (a: nodes[_traceIndex], b: nodes[_traceIndex + 1])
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
    final scope = _draftScope;
    try {
      if (scope != null) {
        final saved = await _draftStore.read(
          scope,
          _draftBase,
          committed: true,
        );
        final recovered = await _draftStore.read(scope, _draftBase);
        final legacy = await LayoutPreferenceService.legacyCopyCandidate(
          widget.intent,
        );
        if (!mounted || _dirty) return;
        if (saved != null) {
          setState(() => _restoreLocalPlan(saved, dirty: false));
        }
        setState(() {
          _recoveryCandidate = recovered;
          _legacyLayout = legacy;
        });
      }
      if (_intent.layout.isNotEmpty) return;
      final merged = scope == null
          ? const <String, Offset?>{}
          : await LayoutPreferenceService.mergeScoped(_intent, scope);
      if (!mounted || _dirty || merged.isEmpty) return;
      setState(() => _layout = merged);
    } catch (_) {
      // Preferences are optional. Opening the saved plan must still work.
    }
  }

  void _restoreLocalPlan(NetworkIntent intent, {required bool dirty}) {
    _intent = intent;
    _layout = Map<String, Offset?>.of(intent.layout);
    _dirty = dirty;
    _canvasNotes.clear();
    _canvasRects.clear();
    _parseAnnotations();
    _poweredOff = poweredOffByNote(intent);
    _selectedGroup.clear();
    _connectFrom = null;
  }

  String _draftText(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  void _queueDraft() {
    if (_draftScope == null || !_dirty) return;
    _draftChange++;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 180), _flushDraft);
  }

  void _flushDraft() {
    _draftTimer?.cancel();
    _draftTimer = null;
    final scope = _draftScope;
    if (scope == null || !_dirty) return;
    final draft = _intentWithCurrentLayout;
    final change = _draftChange;
    _draftWrites = _draftWrites.then((_) async {
      try {
        final result = await _draftStore.write(scope, _draftBase, draft);
        if (!mounted || change != _draftChange) return;
        setState(() {
          _draftStatus = result;
          _draftWrittenChange = change;
        });
      } catch (_) {
        if (mounted && change == _draftChange) {
          setState(() {
            _draftStatus = DraftWrite.sensitiveOrLarge;
            _draftWrittenChange = change;
          });
        }
      }
    });
  }

  Future<void> _recoverDraft() async {
    final candidate = _recoveryCandidate;
    if (candidate == null || _dirty) return;
    final restore = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          _draftText('Recover your topology draft?', 'استعادة مسودة المخطط؟'),
        ),
        content: Text(
          _draftText(
            'The draft is local, and it has not replaced your saved plan.',
            'المسودة محلية ولم تستبدل المخطط المحفوظ.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(_draftText('Not now', 'ليس الآن')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_draftText('Recover draft', 'استعادة المسودة')),
          ),
        ],
      ),
    );
    if (restore != true || !mounted || _dirty) return;
    setState(() {
      _recordUndo();
      _restoreLocalPlan(candidate, dirty: true);
      _mode = _PreviewMode.edit;
      _recoveryCandidate = null;
    });
  }

  Future<void> _copyLegacyLayout() async {
    if (_legacyLayout.isEmpty || _dirty) return;
    final copy = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_draftText('Copy older drawing?', 'نسخ الرسم القديم؟')),
        content: Text(
          _draftText(
            'This older drawing used only the project name. Copy it only if you recognize it. The old data stays untouched.',
            'كان الرسم القديم يعتمد على اسم المشروع فقط. انسخه فقط إذا كنت تعرفه. تبقى البيانات الأصلية دون تغيير.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(_draftText('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_draftText('Copy drawing', 'نسخ الرسم')),
          ),
        ],
      ),
    );
    if (copy != true || !mounted || _dirty) return;
    setState(() {
      _recordUndo();
      _layout = Map.of(_legacyLayout);
      _dirty = true;
      _legacyLayout = {};
      _mode = _PreviewMode.edit;
    });
    _queueDraft();
  }

  Future<void> _organizePacketTracerCoordinates() async {
    final before = _intentWithCurrentLayout;
    final spots = packetTracerCampusCoordinates(before);
    if (spots.isEmpty || mapEquals(spots, before.layout)) return;
    final apply = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(
          _draftText('Organize for Packet Tracer', 'رتّب مخطط باكيت تريسر'),
        ),
        content: Text(
          _draftText(
            'Arrange routers, switches and their clients in lanes. This replaces the current device positions; Undo restores them. Cables and settings stay unchanged. Save the plan before the next .pkt build. Packet Tracer draws its own cables; NetBuilder’s bends and colors are preview-only.',
            'رتّب الموجّهات والمحوّلات والعملاء في صفوف. سيستبدل ذلك مواقع الأجهزة الحالية، ويمكن التراجع. تبقى التوصيلات والإعدادات كما هي. احفظ المخطط قبل إنشاء الملف التالي. يرسم باكيت تريسر كابلاته، والانحناءات والألوان هنا للمعاينة فقط.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(_draftText('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_draftText('Apply device lanes', 'طبّق صفوف الأجهزة')),
          ),
        ],
      ),
    );
    if (!mounted ||
        apply != true ||
        _saving ||
        before.buildRevision != _intentWithCurrentLayout.buildRevision) {
      return;
    }
    _recordUndo();
    setState(() {
      _layout = Map<String, Offset?>.of(spots);
      _dirty = true;
      _mode = _PreviewMode.edit;
    });
    _queueDraft();
  }

  Future<void> _requestEditorExit() async {
    if (_exitPrompt || _saving || !_dirty) return;
    setState(() => _exitPrompt = true);
    final String? choice;
    try {
      choice = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(
            _draftText('Unsaved topology changes', 'تغييرات غير محفوظة'),
          ),
          content: Text(
            _draftText(
              'Save this plan before leaving, or discard your edits.',
              'احفظ المخطط قبل الخروج، أو تجاهل تعديلاتك.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'keep'),
              child: Text(_draftText('Keep editing', 'متابعة التحرير')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'discard'),
              child: Text(_draftText('Discard', 'تجاهل')),
            ),
            if (widget.onIntentSaved != null ||
                widget.onLayoutChanged != null ||
                _draftScope != null)
              FilledButton(
                onPressed: () => Navigator.pop(dialog, 'save'),
                child: Text(_draftText('Save', 'حفظ')),
              ),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _exitPrompt = false);
    }
    if (!mounted) return;
    if (choice == 'save') {
      await _save();
    } else if (choice == 'discard') {
      try {
        _draftTimer?.cancel();
        _draftTimer = null;
        setState(() => _saving = true);
        await _draftWrites;
        final scope = _draftScope;
        if (scope != null) await _draftStore.discard(scope, _draftBase);
        if (!mounted) return;
        _closeEditor();
      } catch (_) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _draftText(
                'Could not discard the local draft. Your edits are still here.',
                'تعذر تجاهل المسودة. تعديلاتك لا تزال موجودة.',
              ),
            ),
          ),
        );
      }
    }
  }

  void _closeEditor() {
    setState(() {
      _dirty = false;
      _saving = false;
      _allowExit = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    if (_draftTimer?.isActive == true) _flushDraft();
    _draftLifecycle.dispose();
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

  List<PopupMenuEntry<String>> _toolGroups(List<PopupMenuItem<String>> items) {
    final groups = [
      (
        _draftText('Build', 'إنشاء'),
        {
          'studio',
          'expand-department',
          'compact-undo',
          'compact-redo',
          'add-wire',
          'keyboard-connect',
          'organize-packet-tracer',
          'android-pkt-fit',
          'department-canvas',
          'copyLegacyLayout',
          'anchored-notes',
          'immersive',
        },
      ),
      (
        _draftText('Configure', 'إعداد'),
        {
          'reserve-ranges',
          'bulk-access-vlan',
          'bulk-port-descriptions',
          'bulk-port-label',
          'address-import',
          'ip-renumber',
          'subnet-worksheet',
        },
      ),
      (
        _draftText('Simulate', 'محاكاة'),
        {
          'simulate',
          'scratch-rehearsal',
          'modeled-what-if',
          'classroom-growth',
          'outage-impact',
          'unplugged-link-exercise',
          'fault',
          'mirror',
        },
      ),
      (
        _draftText('Diagnose', 'تشخيص'),
        {
          'find-device',
          'topology-outline',
          'topology-scope',
          'preflight',
          'diagnose',
          'offline-hardware',
          'address-clashes',
          'design-invariants',
          'typed-stp-evidence',
          'plan-tools',
          'modeled-link-focus',
        },
      ),
      (
        _draftText('Export', 'تصدير'),
        {'department-handout', 'export', 'lab-handout'},
      ),
    ];
    return [
      for (final group in groups) ...[
        PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text(
            group.$1,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        ...items.where((i) => group.$2.contains(i.value)),
      ],
      ...items.where((i) => !groups.any((g) => g.$2.contains(i.value))),
    ];
  }

  void _change(NetworkIntent next) {
    if (_saving) return;
    next = AnchoredTopologyNote.reconcile(
      _syncAnnotations(next),
      previous: _intent,
      positions: {..._displayedBoardPositions, ...?_layout},
    );
    _recordUndo();
    final from = _activeTrace?.from;
    final to = _activeTrace?.to;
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
    _queueDraft();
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

  void _restoreEdit(_TopologyEditSnapshot snapshot) {
    setState(() {
      _intent = snapshot.intent;
      _layout = snapshot.layout == null
          ? null
          : Map<String, Offset?>.of(snapshot.layout!);
      _dirty = true;
      _mode = _PreviewMode.edit;
      _selectedGroup.clear();
      _connectFrom = null;
    });
    _queueDraft();
  }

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
        title: const LocalizedLabel(
          'Save reusable network block',
          'حفظ مكوّن شبكة قابل لإعادة الاستخدام',
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            label: LocalizedLabel('Block name', 'اسم المكوّن'),
            hint: LocalizedLabel(
              'Small office, classroom, server room…',
              'مكتب صغير، فصل دراسي، غرفة خوادم…',
            ),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const LocalizedLabel('Save block', 'حفظ المكوّن'),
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
      SnackBar(
        content: LocalizedLabel.message(
          'Saved “{0}” for reuse on this device.',
          'حُفظ «{0}» لإعادة استخدامه على هذا الجهاز.',
          ['$name'],
        ),
      ),
    );
  }

  Future<void> _duplicateSelectedGroup() async {
    if (_saving || _selectedGroup.isEmpty) return;
    final base = _intent;
    final source = _intentWithCurrentLayout;
    final selected = Set<String>.of(_selectedGroup);
    final proposal = NetworkBlockService.previewSelection(source, selected);
    final result = proposal.result;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const LocalizedLabel(
          'Preview selected fragment',
          'معاينة الجزء المحدد',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "${HumanLanguage.count(proposal.block.nodes.length, 'device')} and "
                  "${HumanLanguage.count(proposal.block.links.length, 'internal cable')}",
                ),
                Text(
                  "${HumanLanguage.count(proposal.outsideCables, 'cable')} "
                  'to unselected devices will not be copied.',
                ),
                const LocalizedLabel(
                  'Copied devices receive new names. Service settings, credentials and typed configurations are not copied.',
                  'تحصل الأجهزة المنسوخة على أسماء جديدة. لا تُنسخ إعدادات الخدمات أو بيانات الاعتماد أو الإعدادات المدخلة.',
                ),
                if (result.addressConflicts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const LocalizedLabel(
                    'Duplicate addresses will stay blank in the copy:',
                    'ستُترك العناوين المكررة فارغة في النسخة.',
                  ),
                  for (final item in result.addressConflicts) Text(item),
                ] else
                  const LocalizedLabel(
                    'No duplicate addresses found.',
                    'لم تُكتشف عناوين مكررة.',
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const LocalizedLabel('Insert copy', 'إدراج نسخة'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    if (_saving ||
        !identical(base, _intent) ||
        !setEquals(selected, _selectedGroup) ||
        !mapEquals(source.layout, _intentWithCurrentLayout.layout)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'The topology changed. Review the copy again.',
            'تغيّر تخطيط الشبكة. راجع النسخة مجددًا.',
          ),
        ),
      );
      return;
    }
    _change(result.intent);
    setState(() => _layout = result.intent.layout);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: LocalizedLabel.message(
          'Copied {0} devices and {1} internal cables.',
          'نُسخ {0} من الأجهزة و{1} من الكابلات الداخلية.',
          ['${proposal.block.nodes.length}', '${proposal.block.links.length}'],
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
          content: LocalizedLabel(
            'Save a selected group to create a reusable block.',
            'احفظ المجموعة المحددة لإنشاء مكوّن قابل لإعادة الاستخدام.',
          ),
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
                  title: LocalizedLabel(
                    'Reusable network blocks',
                    'مكوّنات شبكة قابلة لإعادة الاستخدام',
                  ),
                  subtitle: LocalizedLabel(
                    'Tap a block to add a fresh copy to this plan.',
                    'اضغط على مكوّن لإضافة نسخة جديدة إلى المخطط.',
                  ),
                ),
                for (final block in blocks)
                  ListTile(
                    leading: const Icon(Icons.account_tree_outlined),
                    title: Text(block.name),
                    subtitle: LocalizedLabel.message(
                      '{0} devices · {1} cables',
                      '{0} أجهزة · {1} كابلات',
                      ['${block.nodes.length}', '${block.links.length}'],
                    ),
                    onTap: () => Navigator.pop(sheetContext, block),
                    trailing: IconButton(
                      tooltip: localizedCopy(
                        context,
                        'Delete saved block',
                        'حذف المكوّن المحفوظ',
                      ),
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
          title: const LocalizedLabel('Network path', 'مسار الشبكة'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: start,
                  decoration: const InputDecoration(
                    label: LocalizedLabel('From device', 'من الجهاز'),
                  ),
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
                  decoration: const InputDecoration(
                    label: LocalizedLabel('To device', 'إلى الجهاز'),
                  ),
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
              child: const LocalizedLabel('Close', 'إغلاق'),
            ),
            FilledButton.icon(
              onPressed: start == end
                  ? null
                  : () => refresh(() => result = _describePath(start, end)),
              icon: const Icon(Icons.route_outlined),
              label: const LocalizedLabel('Find path', 'إيجاد مسار'),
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

  Set<DesignInvariant>? _designInvariants;

  String _invariantLabel(DesignInvariant kind) => switch (kind) {
    DesignInvariant.devices => _draftText(
      'Keep existing devices',
      'الحفاظ على الأجهزة الحالية',
    ),
    DesignInvariant.addresses => _draftText(
      'Keep assigned addresses',
      'الحفاظ على العناوين المسندة',
    ),
    DesignInvariant.cables => _draftText(
      'Keep existing cables',
      'الحفاظ على الوصلات الحالية',
    ),
  };

  Future<Set<DesignInvariant>> _readDesignInvariants() async {
    final scope = _draftScope;
    final cached = _designInvariants;
    if (cached != null) return cached;
    if (scope == null) return {};
    try {
      return await DesignInvariantReview.read(scope);
    } catch (_) {
      return {};
    }
  }

  Future<void> _configureDesignInvariants() async {
    final flags = {...await _readDesignInvariants()};
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, rebuild) => AlertDialog(
          title: Text(_draftText('Design invariants', 'ثوابت التصميم')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _draftText(
                    'Optional warnings before saving this local plan. Nothing is blocked permanently.',
                    'تنبيهات اختيارية قبل حفظ هذه الخطة محلياً. لا تمنع التعديلات بشكل دائم.',
                  ),
                ),
                for (final kind in DesignInvariant.values)
                  CheckboxListTile(
                    title: Text(_invariantLabel(kind)),
                    value: flags.contains(kind),
                    onChanged: (enabled) => rebuild(() {
                      if (enabled == true) {
                        flags.add(kind);
                      } else {
                        flags.remove(kind);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(_draftText('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(_draftText('Use warnings', 'استخدام التنبيهات')),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    _designInvariants = Set.unmodifiable(flags);
    final scope = _draftScope;
    if (scope == null) return;
    try {
      if (await DesignInvariantReview.write(scope, flags)) return;
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _draftText(
              'Warnings apply in this view only. Preferences could not be stored.',
              'تسري التنبيهات في هذه الشاشة فقط. تعذّر حفظ التفضيلات.',
            ),
          ),
        ),
      );
    }
  }

  Future<bool> _confirmDesignInvariantChanges(NetworkIntent candidate) async {
    final enabled = await _readDesignInvariants();
    if (enabled.isEmpty) return mounted;
    final losses = DesignInvariantReview.losses(
      widget.intent,
      candidate,
      enabled,
    );
    if (!mounted) return false;
    if (losses.isEmpty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(
              _draftText('Review design changes', 'مراجعة تعديلات التصميم'),
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _draftText(
                        'Saving will remove or replace these entries from the original plan:',
                        'سيزيل الحفظ العناصر التالية من الخطة الأصلية أو يستبدلها:',
                      ),
                    ),
                    for (final loss in losses)
                      ListTile(
                        title: Text(
                          loss.detail,
                          textDirection: TextDirection.ltr,
                        ),
                        subtitle: Text(_invariantLabel(loss.kind)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(_draftText('Keep editing', 'متابعة التحرير')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(_draftText('Save anyway', 'الحفظ على أي حال')),
              ),
            ],
          ),
        ) ==
        true;
  }

  bool _confirmingInvariantSave = false;

  Future<bool> _confirmOpenQuestions(NetworkIntent next) async {
    final pending = next.questions
        .map((q) => q.trim())
        .where((q) => q.isNotEmpty)
        .toSet();
    if (pending.isEmpty || next.revision == widget.intent.revision) return true;
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(
              _draftText('Unresolved requirements', 'متطلبات بحاجة إلى توضيح'),
            ),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _draftText(
                    'Review these questions before saving. Saving a draft does not mark them resolved.',
                    'راجع هذه الأسئلة قبل الحفظ. حفظ المسودة لا يعني أن المتطلبات مكتملة.',
                  ),
                ),
                for (final question in pending) ListTile(title: Text(question)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(_draftText('Keep editing', 'متابعة التعديل')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(
                  _draftText(
                    'Save with open questions',
                    'الحفظ مع الأسئلة المعلّقة',
                  ),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _confirmPktSave(NetworkIntent next) async {
    final reasons = pktPlanSaveMismatches(next, widget.artifactTarget);
    if (reasons.isEmpty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(_draftText('.pkt compatibility', 'توافق ملف .pkt')),
            content: SingleChildScrollView(
              child: PktPlanSaveMismatchNotice(reasons: reasons),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(_draftText('Keep editing', 'متابعة التعديل')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(_draftText('Save plan only', 'حفظ المخطط فقط')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _confirmEditImpact(NetworkIntent next) async {
    if (next.revision == widget.intent.revision) return true;
    List<ProjectCheck>? checks;
    final id = _draftScope;
    if (id != null) {
      try {
        checks = await ProjectChecks(context.read<MemoryService>(), id).load();
      } catch (_) {
        // A detached or unavailable check store is not evidence of no checks.
      }
    }
    if (!mounted) return false;
    final report = LocalEditImpact.compare(widget.intent, next, checks: checks);
    if (!report.needsReview) return true;
    return showLocalChangeImpact(context, report);
  }

  Future<void> _save({NetworkIntent? retryDraft}) async {
    if (_saving || _confirmingInvariantSave || !_dirty) return;
    final next = retryDraft ?? _intentWithCurrentLayout;
    _confirmingInvariantSave = true;
    final bool approved;
    try {
      approved =
          await _confirmOpenQuestions(next) &&
          mounted &&
          await _confirmDesignInvariantChanges(next) &&
          mounted &&
          (next.revision == widget.intent.revision ||
              await _confirmPktSave(next)) &&
          mounted &&
          await _confirmEditImpact(next);
    } finally {
      _confirmingInvariantSave = false;
    }
    if (!approved || !mounted) return;
    setState(() => _saving = true);
    final scope = _draftScope;
    try {
      _draftTimer?.cancel();
      _draftTimer = null;
      await _draftWrites;
      if (widget.onIntentSaved != null) {
        await widget.onIntentSaved!.call(next);
      } else if (scope != null) {
        final result = await _draftStore.write(
          scope,
          _draftBase,
          next,
          committed: true,
        );
        if (result != DraftWrite.saved) {
          throw StateError('Local plan could not be stored.');
        }
      } else {
        throw StateError('Local project storage is unavailable.');
      }
    } catch (error) {
      if (!mounted) return;
      _flushDraft();
      await _draftWrites;
      if (!mounted) return;
      setState(() => _saving = false);
      await _showSaveRecovery(
        next,
        projectChanged: error is TopologySaveConflict,
      );
      return;
    }
    // A drawing callback is secondary; if the plan is already durable, never
    // offer Retry on its account (which would append another version).
    try {
      widget.onLayoutChanged?.call(next.layout);
    } catch (_) {}
    // Saving the plan and clearing an optional recovery copy are separate.
    if (scope != null) {
      try {
        await LayoutPreferenceService.rememberScoped(scope, next.layout);
        await _draftStore.discard(scope, _draftBase);
      } catch (_) {
        // The primary plan is already saved. A leftover recovery copy will
        // not automatically replace it.
      }
    }
    if (mounted) _closeEditor();
  }

  Future<void> _showSaveRecovery(
    NetworkIntent failedDraft, {
    bool projectChanged = false,
  }) async {
    final canRecover = _currentDraftRecoverable;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_draftText('Plan not saved', 'لم يُحفظ المخطط')),
        content: Text(
          projectChanged
              ? _draftText(
                  'The active project or revision changed, so no project was overwritten. Keep editing this draft or save it separately.',
                  'تغيّر المشروع أو الإصدار النشط، فلم يُستبدل أي مشروع. تابع تعديل المسودة أو احفظها بشكل منفصل.',
                )
              : canRecover
              ? _draftText(
                  'The original plan was not replaced. Your exact edits are still open and available in Lab Recovery.',
                  'لم يُستبدل المخطط الأصلي. تعديلاتك ما زالت مفتوحة ومتاحة في قسم الاسترداد.',
                )
              : _draftText(
                  'Your exact edits are still open. Recovery storage could not safely persist this draft; keep the editor open.',
                  'تعديلاتك ما زالت مفتوحة. تعذّر تخزين هذه المسودة بأمان، لذا أبقِ المحرر مفتوحًا.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(_draftText('Keep editing', 'متابعة التعديل')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(c, 'copy'),
            child: Text(_draftText('Save a copy', 'حفظ نسخة')),
          ),
          if (!projectChanged)
            FilledButton(
              onPressed: () => Navigator.pop(c, 'retry'),
              child: Text(_draftText('Retry', 'إعادة المحاولة')),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'retry') {
      await _save(retryDraft: failedDraft);
    } else if (choice == 'copy') {
      await _saveRecoveryCopy(failedDraft);
    }
  }

  Future<void> _saveRecoveryCopy(NetworkIntent failedDraft) async {
    final title = failedDraft.projectName.trim();
    final name =
        '${title.substring(0, title.length > 56 ? 56 : title.length)} recovery copy';
    try {
      final entry = await _draftStore.saveRecoveryCopy(failedDraft, name);
      if (!mounted) return;
      if (entry == null) {
        throw StateError('Recovery copy unavailable.');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _draftText(
              'Independent copy saved in Lab Recovery. Your original and current edits are unchanged.',
              'حُفظت نسخة مستقلة في قسم الاسترداد. المخطط الأصلي وتعديلاتك الحالية لم يتغيّرا.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _draftText(
              'Could not safely save a copy. Your edits are still open.',
              'تعذّر حفظ نسخة بأمان. تعديلاتك ما زالت مفتوحة.',
            ),
          ),
        ),
      );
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
          title: LocalizedLabel.message('Add {0}', 'إضافة {0}', [
            '${choice.device.model}',
          ]),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              label: LocalizedLabel('Device name', 'اسم الجهاز'),
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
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
              child: const LocalizedLabel('Add device', 'إضافة جهاز'),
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
      onViewExisting: _inspectOccupiedCable,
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
                  const LocalizedLabel(
                    'Choose the cable type for this connection. Ports that no longer fit move to the first free compatible port; use “Edit ports or cable type” afterwards to adjust them.',
                    'اختر نوع الكابل. تنتقل المنافذ غير الملائمة إلى أول منفذ متوافق متاح. استخدم «تعديل المنافذ أو نوع الكابل» لضبطها لاحقًا.',
                  ),
                  const SizedBox(height: 16),
                  LocalizedLabel(
                    'Cable type',
                    'نوع الكابل',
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
                    LocalizedLabel(
                      'DCE end (clocking)',
                      'طرف DCE لتحديد التوقيت',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'a',
                          label: LocalizedLabel.message(
                            'A side — {0}',
                            'الطرف أ — {0}',
                            ['${link.a}'],
                          ),
                        ),
                        ButtonSegment(
                          value: 'b',
                          label: LocalizedLabel.message(
                            'B side — {0}',
                            'الطرف ب — {0}',
                            ['${link.b}'],
                          ),
                        ),
                      ],
                      selected: {dce},
                      onSelectionChanged: (values) => refresh(() {
                        dce = values.first;
                        dceTouched = true;
                      }),
                    ),
                    const SizedBox(height: 6),
                    LocalizedLabel.message(
                      '{0} supplies the serial clock.',
                      'يوفر {0} توقيت الاتصال التسلسلي.',
                      ['${dce == 'a' ? link.a : link.b}'],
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
                    label: const LocalizedLabel(
                      'Apply cable type',
                      'تطبيق نوع الكابل',
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const LocalizedLabel('Cancel', 'إلغاء'),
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
                title: const LocalizedLabel('Connections', 'الاتصالات'),
                subtitle: const LocalizedLabel(
                  'Edit ports or cable types; remove an unwanted connection.',
                  'عدّل المنافذ أو أنواع الكابلات أو احذف اتصالًا غير مطلوب.',
                ),
                trailing: IconButton(
                  tooltip: localizedCopy(
                    context,
                    'Close connections',
                    'إغلاق الاتصالات',
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              Expanded(
                child: _intent.links.isEmpty
                    ? const Center(
                        child: LocalizedLabel(
                          'No connections yet. Choose Connect to link two devices.',
                          'لا توجد اتصالات بعد. اختر «توصيل» لربط جهازين.',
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
                                if (link.exactPorts)
                                  IconButton(
                                    tooltip:
                                        Localizations.localeOf(
                                              context,
                                            ).languageCode ==
                                            'ar'
                                        ? 'تبديل منفذي كابل محددين'
                                        : 'Swap two exact cable ports',
                                    icon: const Icon(Icons.swap_calls),
                                    onPressed: () async {
                                      await _reviewPortSwap(
                                        link,
                                        Localizations.localeOf(
                                              context,
                                            ).languageCode ==
                                            'ar',
                                      );
                                      if (context.mounted) refresh(() {});
                                    },
                                  ),
                                IconButton(
                                  tooltip: localizedCopy(
                                    context,
                                    'Change cable type',
                                    'تغيير نوع الكابل',
                                  ),
                                  icon: const Icon(Icons.swap_horiz),
                                  onPressed: () async {
                                    await _changeCableType(link);
                                    if (context.mounted) refresh(() {});
                                  },
                                ),
                                IconButton(
                                  tooltip: localizedCopy(
                                    context,
                                    'Remove connection',
                                    'إزالة الاتصال',
                                  ),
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
    final portNames = <String, String>{};
    void addPort(String port) {
      if (port.isNotEmpty) portNames.putIfAbsent(ptPortName(port), () => port);
    }

    for (final address in _intent.addressing) {
      if (address.node == name) addPort(address.iface);
    }
    for (final config in _intent.interfaces) {
      if (config.device == name) addPort(config.iface);
    }
    for (final link in _intent.wiredLinks) {
      if (link.a == name) addPort(link.aIf);
      if (link.b == name) addPort(link.bIf);
    }
    for (final port in _catalogPortsFor(node)) {
      if (RegExp(
        r'^(?:fa|gi|g|te|et|eth|f|se|s|lo|vl)',
        caseSensitive: false,
      ).hasMatch(ptPortName(port.name))) {
        addPort(port.name);
      }
    }
    if (portNames.isEmpty) addPort(_defaultPort(node.type, 0));
    String? currentIpv4(String port) => _intent.addressing
        .where((a) => a.node == name && ptPortName(a.iface) == ptPortName(port))
        .firstOrNull
        ?.ipCidr;

    final initialPort = portNames.values.firstOrNull;
    var selectedPort = initialPort;
    final addressCtl = TextEditingController(
      text: initialPort == null ? '' : currentIpv4(initialPort) ?? '',
    );
    String? error;
    String? addressError;
    PtDeviceChoice? hardware;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<(String, String, PtDeviceChoice?, String?)>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: LocalizedLabel.message('Edit {0}', 'تعديل {0}', [
            '${node.name}',
          ]),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    hardware?.device.model ?? node.model ?? node.type,
                  ),
                  subtitle: const LocalizedLabel(
                    'Change device or installed modules',
                    'تغيير الجهاز أو الوحدات المثبتة',
                  ),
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
                    label: LocalizedLabel('Device name', 'اسم الجهاز'),
                    errorText: error,
                  ),
                ),
                if (selectedPort != null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedPort,
                    decoration: const InputDecoration(
                      label: LocalizedLabel('Interface', 'الواجهة'),
                    ),
                    isExpanded: true,
                    items: [
                      for (final port in portNames.values)
                        DropdownMenuItem(value: port, child: Text(port)),
                    ],
                    onChanged: (port) {
                      if (port == null) return;
                      refresh(() {
                        selectedPort = port;
                        addressError = null;
                        addressCtl.text = currentIpv4(port) ?? '';
                      });
                    },
                  ),
                  TextField(
                    controller: addressCtl,
                    decoration: InputDecoration(
                      label: LocalizedLabel(
                        'IPv4 address / CIDR',
                        'عنوان IPv4 بصيغة CIDR',
                      ),
                      hintText: '192.168.1.10/24',
                      helper: LocalizedLabel(
                        'A bare IPv4 keeps the existing prefix.',
                        'إدخال عنوان IPv4 وحده يحافظ على البادئة الحالية.',
                      ),
                      errorText: addressError,
                    ),
                    keyboardType: TextInputType.text,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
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
                final port = selectedPort;
                final resolved = TopologyEditService.resolveIpv4Edit(
                  address,
                  port == null ? null : currentIpv4(port),
                );
                if (newName.isEmpty ||
                    duplicate ||
                    !validAddress ||
                    resolved == null) {
                  refresh(() {
                    error = newName.isEmpty
                        ? 'Enter a name'
                        : duplicate
                        ? 'That name is already used'
                        : null;
                    addressError = !validAddress
                        ? 'Enter a valid IPv4 address and prefix'
                        : resolved == null
                        ? 'Choose a CIDR prefix for this interface'
                        : null;
                  });
                  return;
                }
                Navigator.pop(dialogContext, (
                  newName,
                  resolved,
                  hardware,
                  port,
                ));
              },
              child: const LocalizedLabel('Save device', 'حفظ الجهاز'),
            ),
          ],
        ),
      ),
    );
    final result = await navigator.push(route);
    // A popped dialog can still render while its exit animation finishes.
    await route.completed;
    nameCtl.dispose();
    addressCtl.dispose();
    if (result == null || !mounted) return;
    final (newName, address, hardwareChoice, port) = result;
    var next = TopologyEditService.editDevice(
      intent: _intentWithCurrentLayout,
      oldName: name,
      newName: newName,
      primaryIpv4: address,
      fallbackInterface: _defaultPort(node.type, 0),
      interfaceName: port,
    );
    if (hardwareChoice != null) {
      final conflicts = TopologyDependencyEdits.incompatiblePorts(
        next,
        newName,
        hardwareChoice.variant,
      );
      if (conflicts.isNotEmpty) {
        final manage = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            scrollable: true,
            title: const LocalizedLabel(
              'Hardware swap needs port changes',
              'يتطلب استبدال العتاد تغيير المنافذ',
            ),
            content: Text(
              'These ports are not confirmed on the replacement: '
              '${conflicts.join(', ')}. The plan is unchanged. Review Connections '
              'and device interface settings before retrying.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const LocalizedLabel(
                  'Keep current hardware',
                  'الإبقاء على العتاد الحالي',
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const LocalizedLabel(
                  'Review connections',
                  'مراجعة الاتصالات',
                ),
              ),
            ],
          ),
        );
        if (manage == true && mounted) await _manageCables();
        return;
      }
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
    if (newName != name) {
      next = next.copyWith(
        notes: [
          for (final raw in next.notes)
            if (AnchoredTopologyNote.decode(raw) case final note?
                when note.device == name &&
                    !note.orphan &&
                    note.attached(_intent))
              AnchoredTopologyNote(
                newName,
                note.port,
                note.text,
                note.last,
              ).encode()
            else
              raw,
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
        (
          'Review OSPF on $name',
          'Explain the OSPF settings on $name only. Do not change the plan.',
        ),
        for (final config in _intent.interfaces)
          if (config.device == name && config.shutdown == true)
            (
              'Review ${config.iface} on $name',
              'Explain how to enable ${config.iface} on $name only. Do not change the plan.',
            ),
      ]);
    } else if (role.contains('switch')) {
      out.addAll([
        (
          'Review VLANs on $name',
          'Explain the VLAN settings on $name only. Do not change the plan.',
        ),
        for (final config in _intent.interfaces)
          if (config.device == name && config.mode == 'trunk')
            (
              'Review trunk ${config.iface}',
              'Explain the allowed VLANs on $name ${config.iface} only. Do not change the plan.',
            ),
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
        title: const LocalizedLabel(
          'Design quality report',
          'تقرير جودة التصميم',
        ),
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
                LocalizedLabel(
                  'Capacity',
                  'السعة',
                  style: Theme.of(dialogContext).textTheme.titleSmall,
                ),
                for (final line in report.capacity.take(12))
                  Text(
                    '${line.subject}: ${(line.utilization * 100).toStringAsFixed(0)}% — ${line.detail}',
                  ),
              ],
              if (report.billOfMaterials.isNotEmpty) ...[
                const SizedBox(height: AppTheme.s10),
                LocalizedLabel(
                  'Bill of materials',
                  'قائمة المواد',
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
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
        ],
      ),
    );
  }

  ({String name, int request})? _deviceFocus;

  String? _foundOnCanvas;

  TopologyScope _topologyScope = (site: null, vlan: null);
  NetworkIntent? _scopeIndexedPlan;
  TopologyScopeIndex? _scopeIndex;
  String _shownRevision = '';

  TopologyScopeIndex _ensureScopeIndex() {
    if (!identical(_scopeIndexedPlan, _intent)) {
      _scopeIndexedPlan = _intent;
      _scopeIndex = TopologyScopeIndex(_intent);
      _shownRevision = _intent.revision;
    }
    return _scopeIndex!;
  }

  Widget _workspaceContext(Set<String>? matching) {
    final site = _topologyScope.site;
    final vlan = _topologyScope.vlan;
    final revision = _draftText('Revision', 'الإصدار');
    final labels = [
      '$revision $_shownRevision',
      if (site != null) '${_draftText('Site', 'الموقع')} $site',
      if (vlan != null) 'VLAN $vlan',
      if (matching != null)
        _draftText(
          '${matching.length}/${_intent.nodes.length} highlighted',
          'تم تمييز ${matching.length} من ${_intent.nodes.length}',
        ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                labels.join(' · '),
                key: const ValueKey('canvas-project-scope'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ),
          IconButton(
            tooltip: _draftText('List devices', 'قائمة الأجهزة'),
            icon: const Icon(Icons.list_alt_outlined),
            onPressed: _saving ? null : _openDeviceList,
          ),
          IconButton(
            tooltip: _draftText(
              'Filter by site or VLAN',
              'تصفية حسب الموقع أو VLAN',
            ),
            icon: const Icon(Icons.filter_alt_outlined),
            onPressed: _saving ? null : _chooseCanvasScope,
          ),
          if (matching != null)
            IconButton(
              key: const ValueKey('canvas-clear-scope'),
              tooltip: _draftText('Clear canvas filter', 'مسح تصفية اللوحة'),
              icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: _saving
                  ? null
                  : () => setState(
                      () => _topologyScope = (site: null, vlan: null),
                    ),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseCanvasScope() async {
    final chosen = await chooseTopologyScope(context, _intent, _topologyScope);
    if (mounted && chosen != null) setState(() => _topologyScope = chosen);
  }

  Future<void> _bulkPortDescriptions() async {
    final base = _intent;
    final changed = await showDialog<NetworkIntent>(
      context: context,
      builder: (_) => BulkPortDescriptionsDialog(
        plan: _intentWithCurrentLayout,
        devices: Set.unmodifiable(_selectedGroup),
      ),
    );
    if (changed == null || !mounted || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(changed);
  }

  Future<void> _openPlanHealthReview() async {
    final target = await Navigator.of(context).push<ReviewTarget>(
      MaterialPageRoute(builder: (_) => PlanHealthReview(plan: _intent)),
    );
    if (target != null && mounted) {
      await _showDevicePanel(target.device, focusPort: target.port);
    }
  }

  Future<void> _openSubnetWorksheet() async {
    final base = _intent;
    final changed = await Navigator.of(context).push<NetworkIntent>(
      MaterialPageRoute(
        builder: (_) => SubnetWorksheetScreen(plan: _intentWithCurrentLayout),
      ),
    );
    if (!mounted || changed == null || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(changed);
  }

  Future<void> _openTopologyOutline() async {
    final selected = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            TopologyOutlineScreen(plan: _intent, projectScope: _draftScope),
      ),
    );
    if (selected != null && mounted) await _showDevicePanel(selected);
  }

  Future<void> _reviewOfflineHardware() async {
    final base = _intent;
    final target = await showLocalHardwarePreflight(context, base);
    if (target == null || !mounted || !identical(base, _intent)) return;
    setState(
      () => _deviceFocus = (
        name: target.device,
        request: (_deviceFocus?.request ?? 0) + 1,
      ),
    );
    await _showDevicePanel(target.device, focusPort: target.port);
  }

  Future<void> _planReservedRanges() async {
    final base = _intent;
    final updated = await showDialog<NetworkIntent>(
      context: context,
      builder: (_) => ReservationPlanner(plan: _intentWithCurrentLayout),
    );
    if (updated == null || !mounted || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(updated);
  }

  Future<void> _addAndWire([String? source]) async {
    final base = _intent;
    var from =
        source ?? (_selectedGroup.length == 1 ? _selectedGroup.single : null);
    from ??= await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const LocalizedLabel(
          'Choose source device',
          'اختيار جهاز المصدر',
        ),
        children: [
          if (base.nodes.isEmpty)
            const SimpleDialogOption(
              child: LocalizedLabel(
                'Add a first device before wiring.',
                'أضف جهازًا قبل التوصيل.',
              ),
            ),
          for (final node in base.nodes)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, node.name),
              child: Text(node.name),
            ),
        ],
      ),
    );
    if (from == null || !mounted || !identical(base, _intent)) return;
    final picked = await PacketTracerCatalogSheet.show(
      context,
      selectDevice: true,
    );
    if (picked == null || !mounted || !identical(base, _intent)) return;
    final draft = AddWireDraft(base, from, picked.device, picked.variant);
    final wire = await chooseAddWire(context, draft);
    if (wire == null || !mounted || !identical(base, _intent)) return;
    final origin =
        _layout?[from] ??
        base.layout[from] ??
        _displayedBoardPositions[from] ??
        const Offset(180, 180);
    final layout = <String, Offset?>{
      ...base.layout,
      ...?_layout,
      draft.node.name: origin + const Offset(155, 75),
    };
    setState(() => _mode = _PreviewMode.edit);
    _change(
      base.copyWith(
        nodes: [...base.nodes, draft.node],
        links: [...base.links, wire.link],
        layout: layout,
      ),
    );
    setState(() => _layout = layout);
  }

  Future<void> _openAddressClashes() async {
    final base = _intent;
    final choice = await chooseAddressClash(context, base);
    if (choice == null || !mounted || !identical(base, _intent)) return;
    final target = choice.target.row;
    if (choice.edit) {
      await _renumberInterface(initial: target, ipv6: choice.target.ipv6);
    } else {
      setState(
        () => _deviceFocus = (
          name: target.node,
          request: (_deviceFocus?.request ?? 0) + 1,
        ),
      );
      await _showDevicePanel(target.node, focusPort: target.iface);
    }
  }

  Future<void> _bulkAccessVlan() async {
    final base = _intent;
    final next = await showDialog<NetworkIntent>(
      context: context,
      builder: (_) => BulkAccessVlanDialog(
        plan: _intentWithCurrentLayout,
        selectedDevices: Set.unmodifiable(_selectedGroup),
      ),
    );
    if (next == null || !mounted || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(next);
  }

  Future<void> _renumberInterface({
    InterfaceAddr? initial,
    bool ipv6 = false,
  }) async {
    final base = _intent;
    final next = await showDialog<NetworkIntent>(
      context: context,
      builder: (_) => IpRenumberDialog(
        plan: _intentWithCurrentLayout,
        initial: initial,
        ipv6: ipv6,
      ),
    );
    if (next == null || !mounted || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(next);
  }

  Future<void> _attachTopologyNote(String device, String? initialPort) async {
    final base = _intent;
    final ports = AnchoredTopologyNote.knownPorts(base, device);
    var port =
        ports
            .where(
              (p) =>
                  initialPort != null &&
                  ptPortName(p) == ptPortName(initialPort),
            )
            .firstOrNull ??
        '';
    var text = '';
    final note = await showDialog<AnchoredTopologyNote>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          scrollable: true,
          title: LocalizedLabel.message(
            'Attach note to {0}',
            'إرفاق ملاحظة بـ{0}',
            ['$device'],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: port,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Anchor', 'نقطة الربط'),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: LocalizedLabel('Device', 'الجهاز'),
                  ),
                  for (final p in ports)
                    DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (p) => refresh(() => port = p ?? ''),
              ),
              TextField(
                maxLength: 220,
                onChanged: (value) => refresh(() => text = value.trim()),
                decoration: const InputDecoration(
                  label: LocalizedLabel('Note text', 'نص الملاحظة'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: text.isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      AnchoredTopologyNote(
                        device,
                        port.isEmpty ? null : port,
                        text,
                        _layout?[device] ??
                            _intent.layout[device] ??
                            _displayedBoardPositions[device] ??
                            Offset.zero,
                      ),
                    ),
              child: const LocalizedLabel('Attach note', 'إرفاق ملاحظة'),
            ),
          ],
        ),
      ),
    );
    if (note == null ||
        !mounted ||
        !identical(base, _intent) ||
        !note.attached(base)) {
      return;
    }
    setState(() => _mode = _PreviewMode.edit);
    _change(base.copyWith(notes: [...base.notes, note.encode()]));
  }

  Map<String, Offset> _displayedBoardPositions = const {};

  Future<void> _listTopologyNotes() async {
    final base = _intent;
    final entries = [
      for (final raw in base.notes)
        if (AnchoredTopologyNote.decode(raw) case final note?) (raw, note),
    ];
    final removed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const LocalizedLabel('Anchored notes', 'ملاحظات مرتبطة'),
        content: entries.isEmpty
            ? const LocalizedLabel(
                'No anchored notes. Add one in a device inspector.',
                'لا توجد ملاحظات مرتبطة. أضف ملاحظة من لوحة الجهاز.',
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (raw, note) in entries)
                    ListTile(
                      title: Text(
                        (note.attached(base) ? note : note.orphaned()).caption,
                      ),
                      subtitle: Text(
                        note.attached(base)
                            ? 'Attached to ${note.device}'
                            : 'Former target: ${note.device}. This note will not reattach automatically.',
                      ),
                      trailing: IconButton(
                        tooltip: localizedCopy(
                          context,
                          'Remove anchored note',
                          'إزالة الملاحظة المرتبطة',
                        ),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => Navigator.pop(context, raw),
                      ),
                    ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
        ],
      ),
    );
    if (!mounted || removed == null || !identical(base, _intent)) return;
    final notes = base.notes.toList()..remove(removed);
    setState(() => _mode = _PreviewMode.edit);
    _change(base.copyWith(notes: notes));
  }

  Future<void> _importAddressCsv() async {
    final base = _intent;
    final proposal = await showDialog<NetworkIntent>(
      context: context,
      builder: (_) => AddressImportDialog(plan: _intentWithCurrentLayout),
    );
    if (proposal == null || !mounted || !identical(base, _intent)) return;
    setState(() => _mode = _PreviewMode.edit);
    _change(proposal);
  }

  Future<void> _keyboardConnect() async {
    final names = _intent.nodes.map((node) => node.name).toSet().toList();
    if (names.length < 2) return;
    final base = _intent;
    String? from;
    String? to;
    final pair = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          scrollable: true,
          title: const LocalizedLabel(
            'Connect devices by keyboard',
            'توصيل الأجهزة بلوحة المفاتيح',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              children: [
                const LocalizedLabel(
                  'Tab between controls. Use arrows and Enter to choose a device. Escape cancels without adding a cable.',
                  'تنقّل بين الأدوات بمفتاح Tab. اختر الجهاز بالأسهم وEnter. يلغي Escape العملية دون إضافة كابل.',
                ),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    label: LocalizedLabel('From device', 'من الجهاز'),
                  ),
                  autofocus: true,
                  isExpanded: true,
                  items: [
                    for (final name in names)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) => refresh(() => from = value),
                ),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    label: LocalizedLabel('To device', 'إلى الجهاز'),
                  ),
                  isExpanded: true,
                  items: [
                    for (final name in names)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) => refresh(() => to = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: from == null || to == null || from == to
                  ? null
                  : () => Navigator.pop(dialogContext, (from!, to!)),
              child: const LocalizedLabel(
                'Choose cable and ports',
                'اختيار الكابل والمنافذ',
              ),
            ),
          ],
        ),
      ),
    );
    if (pair == null || !mounted || !identical(base, _intent)) return;
    final link = await PacketTracerConnectionEditor.show(
      context,
      intent: base,
      a: pair.$1,
      b: pair.$2,
      onViewExisting: _inspectOccupiedCable,
    );
    if (link == null || !mounted || !identical(base, _intent)) return;
    setState(() {
      _mode = _PreviewMode.edit;
      _connectFrom = null;
    });
    _change(_intent.copyWith(links: [..._intent.links, link]));
  }

  Future<void> _findPlannedDevice() async {
    final base = _intent;
    final hit = await showDialog<TopologyLookupHit>(
      context: context,
      builder: (_) => TopologyLookupDialog(
        plan: base,
        arabic: Localizations.localeOf(context).languageCode == 'ar',
      ),
    );
    if (!mounted || hit == null || !identical(base, _intent)) return;
    if (hit.vlan case final vlan?) {
      final scope = (site: null, vlan: vlan);
      final members = TopologyScopeIndex(base).matching(scope) ?? {};
      final first = base.nodes
          .where((n) => members.contains(n.name))
          .firstOrNull;
      setState(() {
        _foundOnCanvas = null;
        _topologyScope = scope;
        if (first != null) {
          _deviceFocus = (
            name: first.name,
            request: (_deviceFocus?.request ?? 0) + 1,
          );
        }
      });
      if (members.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _draftText(
                'No devices assigned to VLAN $vlan.',
                'لا توجد أجهزة معيّنة للشبكة VLAN $vlan.',
              ),
            ),
          ),
        );
      }
      return;
    }
    final name = hit.node;
    if (name == null ||
        base.nodes.where((node) => node.name == name).length != 1) {
      return;
    }
    setState(() {
      if (TopologyScopeIndex(base).matching(_topologyScope)?.contains(name) ==
          false) {
        _topologyScope = (site: null, vlan: null);
      }
      _deviceFocus = (name: name, request: (_deviceFocus?.request ?? 0) + 1);
      _foundOnCanvas = name;
    });
    if (hit.jumpOnly) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text([name, if (hit.port != null) hit.port!].join(' · ')),
            action: SnackBarAction(
              label: _draftText('Inspect', 'فحص'),
              onPressed: () {
                if (mounted && identical(base, _intent)) {
                  _showDevicePanel(name, focusPort: hit.port);
                }
              },
            ),
          ),
        );
      return;
    }
    await _showDevicePanel(name, focusPort: hit.port);
  }

  Future<void> _showDevicePanel(String name, {String? focusPort}) async {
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
                      label: const LocalizedLabel(
                        'Edit device',
                        'تعديل الجهاز',
                      ),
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
                      label: const LocalizedLabel(
                        'Trace path from here',
                        'تتبّع المسار من هنا',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _addAndWire(name);
                      },
                      icon: const Icon(Icons.cable_outlined, size: 18),
                      label: const LocalizedLabel(
                        'Add & Wire from here',
                        'إضافة وتوصيل من هنا',
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _attachTopologyNote(name, focusPort);
                  },
                  icon: const Icon(Icons.sticky_note_2_outlined),
                  label: const LocalizedLabel(
                    'Attach device or port note',
                    'إرفاق ملاحظة بالجهاز أو المنفذ',
                  ),
                ),
                DevicePortRack(
                  plan: _intent,
                  device: node,
                  focusPort: focusPort,
                ),
                const SizedBox(height: AppTheme.s16),
                LocalizedLabel(
                  'Interfaces',
                  'الواجهات',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppTheme.s4),
                if (addressing.isEmpty && myLinks.isEmpty)
                  const LocalizedLabel(
                    'No planned interfaces.',
                    'لا توجد واجهات مخططة.',
                  )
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
                        subtitle: LocalizedLabel.message(
                          'to {0} · no IP planned',
                          'إلى {0} · لم يُخطط عنوان IP',
                          ['${l.a == name ? l.b : l.a}'],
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
                LocalizedLabel(
                  'Configuration',
                  'الإعدادات',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppTheme.s4),
                if (cli.isNotEmpty) ...[
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const LocalizedLabel(
                      'Generated configuration',
                      'الإعدادات المولّدة',
                    ),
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
                    title: const LocalizedLabel(
                      'Explain this configuration',
                      'شرح هذا الإعداد',
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SelectableText(
                          ConfigExplainer.explain(cli, device: name).toMarkdown(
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
                ] else if (endpoint.isNotEmpty) ...[
                  for (final e in endpoint.entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.key),
                      subtitle: Text(e.value),
                    ),
                  const LocalizedLabel(
                    'Hosts are configured from Desktop > IP Configuration, not CLI.',
                    'اضبط المضيفين من Desktop ثم IP Configuration بدل سطر الأوامر.',
                  ),
                ] else
                  const LocalizedLabel(
                    'No generated configuration for this device yet.',
                    'لم تُولّد إعدادات لهذا الجهاز بعد.',
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const LocalizedLabel(
                      'Design quality report',
                      'تقرير جودة التصميم',
                    ),
                    onPressed: () => _showDesignQuality(sheetContext),
                  ),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('CLI'),
                  subtitle: const LocalizedLabel(
                    'Packet Tracer-style terminal over this plan: try "show ip interface brief" or "ping <device>"',
                    'طرفية تحاكي Packet Tracer لهذا المخطط. جرّب show ip interface brief أو ping متبوعًا باسم الجهاز.',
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
                LocalizedLabel(
                  'Ask NetBuilder',
                  'اسأل NetBuilder',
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
                        label: const LocalizedLabel(
                          'Explain this configuration',
                          'شرح هذا الإعداد',
                        ),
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
    final before = _intentWithCurrentLayout;
    final after = TopologyDependencyEdits.remove(before, names);
    final summary = TopologyDependencyEdits.removalSummary(before, after);
    final revision = _intent;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(
          names.length == 1
              ? 'Remove ${names.single}?'
              : 'Remove ${names.length} devices?',
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LocalizedLabel(
              'This changes only the local plan. Undo restores the devices and their settings.',
              'يتغير المخطط المحلي فقط. يعيد التراجع الأجهزة وإعداداتها.',
            ),
            for (final entry in summary.entries)
              Text('${entry.key}: ${entry.value}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const LocalizedLabel('Remove', 'إزالة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !identical(_intent, revision)) return;
    _change(after);
    _layout = after.layout;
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
            child: const LocalizedLabel('Cancel', 'إلغاء'),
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
            title: const LocalizedLabel('Note', 'ملاحظة'),
            content: Text(_canvasNotes[hit].text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const LocalizedLabel('Cancel', 'إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const LocalizedLabel('Remove note', 'إزالة الملاحظة'),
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
              content: const LocalizedLabel(
                'Remove this rectangle?',
                'إزالة هذا المستطيل؟',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const LocalizedLabel('Cancel', 'إلغاء'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const LocalizedLabel(
                    'Remove rectangle',
                    'إزالة المستطيل',
                  ),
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
    await _inspectOccupiedCable(link);
  }

  Future<void> _reviewPortSwap(NetLink link, bool arabic) async {
    final before = _intent;
    final result = await showCablePortSwap(
      context: context,
      first: link,
      arabic: arabic,
      choices: cablePortSwaps(before, link, _effectiveCableId),
    );
    if (mounted && identical(before, _intent) && result != null) {
      _change(before.copyWith(links: result.links));
    }
  }

  Future<void> _inspectOccupiedCable(NetLink link) async {
    if (!mounted || !_intent.links.any((known) => identical(known, link))) {
      return;
    }
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final cable = PacketTracerCatalog.instance.cable(link.cable);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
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
                title: const LocalizedLabel(
                  'Edit ports or cable type',
                  'تعديل المنافذ أو نوع الكابل',
                ),
                onTap: () => Navigator.pop(sheetContext, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: const LocalizedLabel(
                  'Change cable type',
                  'تغيير نوع الكابل',
                ),
                onTap: () => Navigator.pop(sheetContext, 'cable'),
              ),
              if (link.exactPorts)
                ListTile(
                  leading: const Icon(Icons.swap_calls),
                  title: Text(
                    arabic
                        ? 'تبديل منفذي كابل محددين'
                        : 'Swap two exact cable ports',
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'swap-ports'),
                ),
              ListTile(
                leading: const Icon(Icons.link_off),
                title: const LocalizedLabel(
                  'Remove this connection',
                  'إزالة هذا الاتصال',
                ),
                onTap: () => Navigator.pop(sheetContext, 'remove'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'swap-ports') {
      await _reviewPortSwap(link, arabic);
    } else if (action == 'edit') {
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
            title: LocalizedLabel('Open device panel', 'فتح لوحة الجهاز'),
          ),
        ),
        PopupMenuItem(
          value: 'edit',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined),
            title: LocalizedLabel('Edit device', 'تعديل الجهاز'),
          ),
        ),
        PopupMenuItem(
          value: 'connect',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.cable_outlined),
            title: LocalizedLabel('Connect from here', 'التوصيل من هنا'),
          ),
        ),
        PopupMenuItem(
          value: 'trace',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.route_outlined),
            title: LocalizedLabel('Start a path here', 'بدء مسار من هنا'),
          ),
        ),
        PopupMenuDivider(),
        PopupMenuItem(
          value: 'remove',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline),
            title: LocalizedLabel('Remove device', 'إزالة الجهاز'),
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

  Widget _canvasFindButton() => IconButton(
    tooltip: _draftText('Find on canvas', 'بحث في المخطط'),
    onPressed: _saving ? null : _findPlannedDevice,
    icon: const Icon(Icons.search),
  );

  void _toggleCanvasConnect() => setState(() {
    _mode = _connecting ? _PreviewMode.edit : _PreviewMode.connect;
    _connectFrom = null;
  });

  void _toggleCanvasNote() => setState(() {
    _mode = _noting ? _PreviewMode.edit : _PreviewMode.note;
    _placingChoice = null;
    _rectCorner = null;
    _connectFrom = null;
  });

  void _toggleCanvasRectangle() => setState(() {
    _mode = _recting ? _PreviewMode.edit : _PreviewMode.rect;
    _placingChoice = null;
    _rectCorner = null;
    _connectFrom = null;
  });

  void _beginCanvasGroup() => setState(() {
    _mode = _PreviewMode.group;
    _selectedGroup.clear();
    _connectFrom = null;
  });

  String _canvasCounts({bool details = false}) {
    final totals = _draftText(
      '${_intent.nodes.length} devices · ${_intent.links.length} cables',
      '${_intent.nodes.length} أجهزة · ${_intent.links.length} كبلات',
    );
    if (!details) return totals;
    final routing = _intent.routing.trim().isEmpty
        ? ''
        : ' · ${_intent.routing.toUpperCase()}';
    final vlans = _intent.vlans.isEmpty
        ? ''
        : ' · ${_intent.vlans.length} VLANs';
    return '$totals$routing$vlans';
  }

  String _canvasModeHint() {
    final name = _connectFrom;
    final model = _placingChoice?.device.model;
    return switch (_mode) {
      _PreviewMode.place => _draftText(
        model == null ? 'Tap to place a device' : 'Tap to place $model',
        model == null ? 'المس لوضع جهاز' : 'المس لوضع $model',
      ),
      _PreviewMode.note => _draftText(
        'Tap the workspace to add a note',
        'المس مساحة العمل لإضافة ملاحظة',
      ),
      _PreviewMode.rect =>
        _rectCorner == null
            ? _draftText('Tap the first corner', 'المس الزاوية الأولى')
            : _draftText('Tap the opposite corner', 'المس الزاوية المقابلة'),
      _PreviewMode.group =>
        _selectedGroup.isEmpty
            ? _draftText(
                'Tap or lasso devices',
                'المس الأجهزة أو حدّدها بالسحب',
              )
            : _draftText(
                '${_selectedGroup.length} selected · tap again to deselect',
                '${_selectedGroup.length} محددة · المس مجدداً لإلغاء تحديد جهاز',
              ),
      _PreviewMode.remove => _draftText(
        'Select a device to remove',
        'اختر الجهاز الذي تريد إزالته',
      ),
      _PreviewMode.connect =>
        name == null
            ? _draftText('Select the first device', 'اختر الجهاز الأول')
            : _draftText(
                '$name → Select the second device',
                'من $name: اختر الجهاز الثاني',
              ),
      _PreviewMode.edit => _draftText(
        'Tap to edit a device; drag to move it',
        'المس الجهاز لتعديله واسحبه لنقله',
      ),
      _PreviewMode.view => _draftText(
        'Pinch to zoom, drag canvas, tap for details',
        'كبّر بإصبعين واسحب المخطط والمس لعرض التفاصيل',
      ),
    };
  }

  /// A fixed phone toolbar: essential actions don't scroll off-screen.
  Widget _compactCanvasTools() {
    Widget label(IconData icon, String title) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18),
        const SizedBox(height: 2),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
    Widget action(
      String id,
      IconData icon,
      String title,
      String details,
      VoidCallback? callback,
    ) => Expanded(
      child: Tooltip(
        message: details,
        // The visible text is short; announce the full action only once.
        excludeFromSemantics: true,
        child: Semantics(
          label: details,
          child: TextButton(
            key: ValueKey('topology-quick-$id'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              minimumSize: const Size(0, 48),
              textStyle: Theme.of(context).textTheme.labelSmall,
            ),
            onPressed: _saving ? null : callback,
            child: ExcludeSemantics(child: label(icon, title)),
          ),
        ),
      ),
    );
    return Row(
      children: _selectingGroup
          ? [
              action(
                'finish',
                Icons.done,
                _draftText('Finish', 'إنهاء'),
                _draftText('Finish group selection', 'إنهاء تحديد المجموعة'),
                _finishGroupSelection,
              ),
              action(
                'duplicate',
                Icons.copy_outlined,
                _draftText('Copy', 'نسخ'),
                _draftText(
                  'Duplicate selected devices',
                  'تكرار الأجهزة المحددة',
                ),
                _selectedGroup.isEmpty ? null : _duplicateSelectedGroup,
              ),
              action(
                'wire',
                Icons.cable_outlined,
                _draftText('Auto-wire', 'توصيل'),
                _draftText(
                  'Auto-wire selected devices',
                  'توصيل الأجهزة المحددة تلقائياً',
                ),
                _selectedGroup.length < 2 ? null : _autoWireSelectedGroup,
              ),
              action(
                'block',
                Icons.bookmark_add_outlined,
                _draftText('Block', 'قالب'),
                _draftText('Save selection as a block', 'حفظ المجموعة كقالب'),
                _selectedGroup.isEmpty ? null : _saveSelectedBlock,
              ),
            ]
          : [
              action(
                'add',
                Icons.add,
                _draftText('Add', 'إضافة'),
                _draftText('Add device', 'إضافة جهاز'),
                _addDevice,
              ),
              action(
                'connect',
                _connecting ? Icons.close : Icons.cable_outlined,
                _connecting
                    ? _draftText('Cancel', 'إلغاء')
                    : _draftText('Connect', 'توصيل'),
                _connecting
                    ? _draftText('Cancel cable connection', 'إلغاء توصيل الكبل')
                    : _draftText('Connect cable', 'توصيل كبل'),
                _toggleCanvasConnect,
              ),
              action(
                'group',
                Icons.select_all,
                _draftText('Select', 'تحديد'),
                _draftText('Select a device group', 'تحديد مجموعة أجهزة'),
                _beginCanvasGroup,
              ),
              Expanded(child: _canvasToolsMenu(compact: true)),
            ],
    );
  }

  Widget _canvasToolsMenu({bool compact = false}) => PopupMenuButton<String>(
    tooltip: localizedCopy(
      context,
      'More network tools',
      'المزيد من أدوات الشبكة',
    ),
    enabled: !_saving,
    padding: EdgeInsets.zero,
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
          _beginCanvasGroup();
          break;
        case 'note':
          _toggleCanvasNote();
          break;
        case 'rect':
          _toggleCanvasRectangle();
          break;
        case 'remove':
          setState(() {
            _mode = _removing ? _PreviewMode.edit : _PreviewMode.remove;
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
          setState(() => _snapToGrid = !_snapToGrid);
          break;
        case 'labels':
          setState(() => _showLabels = !_showLabels);
          break;
        case 'grid':
          setState(() => _showGrid = !_showGrid);
          break;
      }
    },
    itemBuilder: (context) => [
      if (compact) ...[
        PopupMenuItem(
          value: 'note',
          child: Text(_draftText('Add note', 'إضافة ملاحظة')),
        ),
        PopupMenuItem(
          value: 'rect',
          child: Text(_draftText('Draw rectangle', 'رسم مستطيل')),
        ),
        const PopupMenuDivider(),
      ],
      const PopupMenuItem(
        value: 'connections',
        child: LocalizedLabel('Manage connections', 'إدارة الاتصالات'),
      ),
      const PopupMenuItem(
        value: 'catalog',
        child: LocalizedLabel(
          'Device and cable catalog',
          'دليل الأجهزة والكابلات',
        ),
      ),
      const PopupMenuItem(
        value: 'devices',
        child: LocalizedLabel('Device list', 'قائمة الأجهزة'),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(
        value: 'select',
        child: LocalizedLabel('Select a device group', 'تحديد مجموعة أجهزة'),
      ),
      const PopupMenuItem(
        value: 'remove',
        child: LocalizedLabel('Remove a device', 'إزالة جهاز'),
      ),
      const PopupMenuItem(
        value: 'path',
        child: LocalizedLabel(
          'Explore a network path',
          'استكشاف مسار في الشبكة',
        ),
      ),
      const PopupMenuItem(
        value: 'blocks',
        child: LocalizedLabel(
          'Reusable network blocks',
          'مكوّنات شبكة قابلة لإعادة الاستخدام',
        ),
      ),
      const PopupMenuDivider(),
      CheckedPopupMenuItem(
        value: 'snap',
        checked: _snapToGrid,
        child: const LocalizedLabel('Snap to grid', 'محاذاة للشبكة'),
      ),
      CheckedPopupMenuItem(
        value: 'labels',
        checked: _showLabels,
        child: const LocalizedLabel('Device labels', 'تسميات الأجهزة'),
      ),
      CheckedPopupMenuItem(
        value: 'grid',
        checked: _showGrid,
        child: const LocalizedLabel('Dot grid', 'شبكة نقطية'),
      ),
    ],
    child: compact
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tune, size: 18),
                const SizedBox(height: 2),
                Text(
                  _draftText('More', 'المزيد'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          )
        : const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune, size: 18),
                SizedBox(width: 6),
                LocalizedLabel('More', 'المزيد'),
              ],
            ),
          ),
  );

  @override
  Widget build(BuildContext context) {
    _ensureDerivedPlanCaches();
    final traceHops = _traversableHops(_activeTrace);
    final scoped = _ensureScopeIndex().matching(_topologyScope);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final compactToolbar = viewportWidth < 460;
    final iconOnlySave =
        compactToolbar &&
        (viewportWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(14) > 20);
    final blockingHardware = _cachedHardwareIssues
        .where((i) => i.blocking)
        .toList(growable: false);
    return PopScope<void>(
      canPop: _allowExit || (!_dirty && !_saving),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestEditorExit());
      },
      child: CallbackShortcuts(
        bindings: _saving
            ? const {}
            : <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.keyC, alt: true):
                    _keyboardConnect,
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
                const SingleActivator(
                  LogicalKeyboardKey.keyF,
                  control: true,
                ): () =>
                    unawaited(_findPlannedDevice()),
                const SingleActivator(
                  LogicalKeyboardKey.keyF,
                  meta: true,
                ): () =>
                    unawaited(_findPlannedDevice()),
                const SingleActivator(LogicalKeyboardKey.escape): _escapeMode,
              },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              leading: Navigator.of(context).canPop()
                  ? BackButton(
                      onPressed: () {
                        if (_saving) return;
                        if (_dirty) {
                          unawaited(_requestEditorExit());
                        } else {
                          unawaited(Navigator.of(context).maybePop());
                        }
                      },
                    )
                  : null,
              title: Text(
                _draftText(
                  '${_intent.projectName} - topology',
                  'مخطط ${_intent.projectName}',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                if (!compactToolbar || _immersive) _canvasFindButton(),
                if (_recoveryCandidate != null && !_dirty)
                  if (compactToolbar)
                    IconButton(
                      tooltip: _draftText(
                        'Recover local draft',
                        'استعادة المسودة المحلية',
                      ),
                      onPressed: _recoverDraft,
                      icon: const Icon(Icons.restore_outlined),
                    )
                  else
                    TextButton(
                      onPressed: _recoverDraft,
                      child: Text(
                        _draftText(
                          'Recover local draft',
                          'استعادة المسودة المحلية',
                        ),
                      ),
                    ),
                if (_dirty &&
                    _draftStatus != null &&
                    _draftStatus != DraftWrite.saved)
                  Tooltip(
                    message: _draftText(
                      'No automatic recovery copy for these changes. Save before leaving.',
                      'لا توجد نسخة استعادة تلقائية لهذه التعديلات. احفظ قبل الخروج.',
                    ),
                    child: const Icon(Icons.warning_amber_outlined),
                  ),
                if (_editing && !compactToolbar) ...[
                  IconButton(
                    tooltip: localizedCopy(context, 'Undo', 'تراجع'),
                    onPressed: _undo.isEmpty ? null : _undoEdit,
                    icon: const Icon(Icons.undo),
                  ),
                  IconButton(
                    tooltip: localizedCopy(context, 'Redo', 'إعادة'),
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
                    child: Text(_draftText('Done', 'تم')),
                  )
                else
                  TextButton.icon(
                    onPressed: () => setState(() => _mode = _PreviewMode.edit),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(_draftText('Edit', 'تعديل')),
                  ),
                if (_dirty && iconOnlySave)
                  IconButton(
                    key: const ValueKey('topology-compact-save'),
                    tooltip: _draftText('Save changes', 'حفظ التغييرات'),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                  )
                else if (_dirty)
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _saving
                          ? _draftText('Saving', 'جارٍ الحفظ')
                          : _draftText('Save', 'حفظ'),
                    ),
                  ),
                PopupMenuButton<String>(
                  tooltip: localizedCopy(
                    context,
                    'More actions',
                    'إجراءات إضافية',
                  ),
                  onSelected: (value) async {
                    if (value == 'studio') {
                      final base = _intentWithCurrentLayout;
                      final next = await Navigator.push<NetworkIntent>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => NetworkStudioScreen(
                            original: base,
                            positions: Map.of(_displayedBoardPositions),
                            history: [
                              for (final item in _undo) item.intent.revision,
                              base.revision,
                            ],
                          ),
                        ),
                      );
                      if (mounted &&
                          next != null &&
                          !_saving &&
                          base.buildRevision ==
                              _intentWithCurrentLayout.buildRevision) {
                        _change(next);
                        _layout = Map.of(next.layout);
                        _queueDraft();
                      }
                    } else if (value == 'expand-department') {
                      final base = _intentWithCurrentLayout;
                      final draft = await expandDepartment(context, base);
                      if (mounted &&
                          draft != null &&
                          !_saving &&
                          base.buildRevision ==
                              _intentWithCurrentLayout.buildRevision) {
                        _change(draft);
                        _layout = Map.of(draft.layout);
                        _queueDraft();
                      }
                    } else if (value == 'compact-undo') {
                      _undoEdit();
                    } else if (value == 'compact-redo') {
                      _redoEdit();
                    } else if (value == 'scratch-rehearsal') {
                      final rehearsalBase = _intentWithCurrentLayout;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ScratchRehearsalScreen(original: rehearsalBase),
                        ),
                      );
                    } else if (value == 'design-invariants') {
                      _configureDesignInvariants();
                    } else if (value == 'topology-scope') {
                      _chooseCanvasScope();
                    } else if (value == 'typed-stp-evidence') {
                      await showDialog<void>(
                        context: context,
                        builder: (_) => OfflineLabDialog(
                          plan: _intent,
                          from: '',
                          to: '',
                          linkReplay: false,
                          stpOnly: true,
                        ),
                      );
                    } else if (value == 'bulk-port-descriptions') {
                      _bulkPortDescriptions();
                    } else if (value == 'subnet-worksheet') {
                      _openSubnetWorksheet();
                    } else if (value == 'topology-outline') {
                      _openTopologyOutline();
                    } else if (value == 'address-import') {
                      _importAddressCsv();
                    } else if (value == 'modeled-link-focus') {
                      final plan = _intentWithCurrentLayout;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ModeledLinkFocusScreen(plan: plan),
                        ),
                      );
                    } else if (value == 'organize-packet-tracer') {
                      _organizePacketTracerCoordinates();
                    } else if (value == 'android-pkt-fit') {
                      final design = _intentWithCurrentLayout;
                      showAndroidPktFit(
                        context,
                        design,
                        projectScope: _draftScope,
                      ).then((sample) {
                        if (!mounted || sample == null) return;
                        Navigator.of(this.context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => TopologyPreviewScreen(
                              intent: sample,
                              projectStorageId:
                                  'android-sample:${DateTime.now().microsecondsSinceEpoch}',
                            ),
                          ),
                        );
                      });
                    } else if (value == 'offline-hardware') {
                      _reviewOfflineHardware();
                    } else if (value == 'reserve-ranges') {
                      _planReservedRanges();
                    } else if (value == 'add-wire') {
                      _addAndWire();
                    } else if (value == 'address-clashes') {
                      _openAddressClashes();
                    } else if (value == 'bulk-access-vlan') {
                      _bulkAccessVlan();
                    } else if (value == 'ip-renumber') {
                      _renumberInterface();
                    } else if (value == 'anchored-notes') {
                      _listTopologyNotes();
                    } else if (value == 'keyboard-connect') {
                      _keyboardConnect();
                    } else if (value == 'find-device') {
                      _findPlannedDevice();
                    } else if (value == 'plan-tools') {
                      final original = _intent;
                      final name = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                          builder: (_) => LocalPlanToolsScreen(
                            plan: _intentWithCurrentLayout,
                            target: widget.artifactTarget ?? 'packet-tracer',
                          ),
                        ),
                      );
                      if (!mounted ||
                          !identical(original, _intent) ||
                          name == null ||
                          _intent.nodes.where((n) => n.name == name).length !=
                              1) {
                        return;
                      }
                      setState(() {
                        if (TopologyScopeIndex(
                              _intent,
                            ).matching(_topologyScope)?.contains(name) ==
                            false) {
                          _topologyScope = (site: null, vlan: null);
                        }
                        _deviceFocus = (
                          name: name,
                          request: (_deviceFocus?.request ?? 0) + 1,
                        );
                      });
                      await _showDevicePanel(name);
                    } else if (value == 'copyLegacyLayout') {
                      _copyLegacyLayout();
                    } else if (value == 'preflight') {
                      _openPlanHealthReview();
                    } else if (value == 'diagnose') {
                      _diagnose();
                    } else if (value == 'bulk-port-label') {
                      final original = _intent;
                      Navigator.of(context)
                          .push<NetworkIntent>(
                            MaterialPageRoute(
                              builder: (_) => ScopedPortScreen(plan: original),
                            ),
                          )
                          .then((next) {
                            if (mounted &&
                                !_saving &&
                                identical(original, _intent) &&
                                next != null) {
                              setState(() => _mode = _PreviewMode.edit);
                              _change(next);
                            }
                          });
                    } else if (value == 'modeled-what-if') {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => ModeledWhatIfScreen(plan: _intent),
                        ),
                      );
                    } else if (value == 'classroom-growth') {
                      final arabic =
                          Localizations.localeOf(context).languageCode == 'ar';
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => ClassroomCapacityScreen(
                            plan: _intent,
                            arabic: arabic,
                          ),
                        ),
                      );
                    } else if (value == 'outage-impact' ||
                        value == 'department-handout') {
                      final arabic =
                          Localizations.localeOf(context).languageCode == 'ar';
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => value == 'outage-impact'
                              ? OutageImpactScreen(
                                  plan: _intent,
                                  arabic: arabic,
                                )
                              : DepartmentHandoutScreen(
                                  plan: _intent,
                                  arabic: arabic,
                                ),
                        ),
                      );
                    } else if (value == 'department-canvas') {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => DepartmentCanvasScreen(
                            plan: _intentWithCurrentLayout,
                            arabic:
                                Localizations.localeOf(context).languageCode ==
                                'ar',
                          ),
                        ),
                      );
                    } else if (value == 'unplugged-link-exercise') {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => UnpluggedLinkScreen(
                            plan: _intentWithCurrentLayout,
                            arabic:
                                Localizations.localeOf(context).languageCode ==
                                'ar',
                          ),
                        ),
                      );
                    } else if (value == 'simulate') {
                      setState(() => _simOpen = !_simOpen);
                    } else if (value == 'export') {
                      showEngineeringDocsDialog(
                        context,
                        EngineeringDocExportService.fromPlan(_intent),
                      );
                    } else if (value == 'lab-handout') {
                      showLabHandoutDialog(
                        context,
                        LabHandout.fromPlan(_intent),
                      );
                    } else if (value == 'fault') {
                      _practiceFault();
                    } else if (value == 'mirror') {
                      _showLiveMirror();
                    } else if (value == 'immersive') {
                      setState(() => _immersive = !_immersive);
                    }
                  },
                  itemBuilder: (context) => _toolGroups([
                    if (_editing)
                      PopupMenuItem(
                        value: 'studio',
                        child: Text(
                          _draftText('Network studio', 'أدوات الشبكة'),
                        ),
                      ),
                    if (_editing)
                      PopupMenuItem(
                        value: 'expand-department',
                        child: Text(
                          _draftText('Expand network', 'توسيع الشبكة'),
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
                    if (_editing && compactToolbar) ...[
                      PopupMenuItem(
                        value: 'compact-undo',
                        enabled: _undo.isNotEmpty,
                        child: Text(_draftText('Undo', 'تراجع')),
                      ),
                      PopupMenuItem(
                        value: 'compact-redo',
                        enabled: _redo.isNotEmpty,
                        child: Text(_draftText('Redo', 'إعادة')),
                      ),
                    ],
                    PopupMenuItem(
                      value: 'modeled-link-focus',
                      enabled: _intent.links.isNotEmpty,
                      child: Text(_draftText('Link focus', 'تركيز على وصلة')),
                    ),
                    PopupMenuItem(
                      value: 'organize-packet-tracer',
                      child: Text(
                        _draftText(
                          'Organize for Packet Tracer',
                          'رتّب مخطط باكيت تريسر',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'android-pkt-fit',
                      child: Text(
                        _draftText('Android .pkt capacity', 'سعة ملف أندرويد'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'department-canvas',
                      child: Text(
                        _draftText('Department canvas', 'مخطط الأقسام'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'offline-hardware',
                      child: LocalizedLabel(
                        'Offline hardware preflight',
                        'الفحص المحلي المسبق للعتاد',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'reserve-ranges',
                      child: LocalizedLabel(
                        'Reserve IP / VLAN ranges',
                        'حجز نطاقات IP وVLAN',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'add-wire',
                      child: LocalizedLabel('Add & Wire', 'إضافة وتوصيل'),
                    ),
                    const PopupMenuItem(
                      value: 'address-clashes',
                      child: LocalizedLabel(
                        'Address clashes',
                        'تعارض العناوين',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'bulk-access-vlan',
                      child: LocalizedLabel(
                        'Bulk access VLAN',
                        'تعيين VLAN لمجموعة منافذ وصول',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'scratch-rehearsal',
                      child: Text(
                        _draftText('Scratch rehearsal', 'تمرين على نسخة مؤقتة'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'design-invariants',
                      child: Text(
                        _draftText('Design invariants', 'ثوابت التصميم'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'typed-stp-evidence',
                      child: Text(
                        _draftText(
                          'Review spanning tree by VLAN',
                          'مراجعة الشجرة الممتدة بحسب VLAN',
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'topology-scope',
                      child: LocalizedLabel(
                        'Filter canvas by VLAN or site',
                        'تصفية اللوحة حسب VLAN أو الموقع',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'bulk-port-descriptions',
                      child: LocalizedLabel(
                        'Bulk port descriptions',
                        'وصف المنافذ دفعة واحدة',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'subnet-worksheet',
                      child: LocalizedLabel(
                        'Subnet worksheet',
                        'ورقة الشبكات الفرعية',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'topology-outline',
                      child: LocalizedLabel(
                        'Topology outline',
                        'ملخص بنية الشبكة',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'address-import',
                      child: LocalizedLabel(
                        'Import IP addresses (CSV)',
                        'استيراد عناوين IP بصيغة CSV',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'ip-renumber',
                      child: LocalizedLabel(
                        'IP renumber preview',
                        'معاينة إعادة ترقيم عناوين IP',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'anchored-notes',
                      child: LocalizedLabel('Anchored notes', 'ملاحظات مرتبطة'),
                    ),
                    PopupMenuItem(
                      value: 'keyboard-connect',
                      enabled: _intent.nodes.length >= 2,
                      child: const LocalizedLabel(
                        'Connect by keyboard (Alt+C)',
                        'التوصيل بلوحة المفاتيح ‎(Alt+C)',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'find-device',
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.search),
                        title: Text(
                          _draftText('Search topology', 'البحث في المخطط'),
                        ),
                      ),
                    ),
                    if (_legacyLayout.isNotEmpty && !_dirty)
                      PopupMenuItem(
                        value: 'copyLegacyLayout',
                        child: Text(
                          _draftText('Copy older drawing', 'نسخ الرسم القديم'),
                        ),
                      ),
                    PopupMenuItem(
                      value: 'preflight',
                      child: Text(
                        Localizations.localeOf(context).languageCode == 'ar'
                            ? 'مراجعة الاتصال'
                            : 'Connectivity review',
                      ),
                    ),
                    if (_intent.nodes.isNotEmpty)
                      PopupMenuItem(
                        value: 'diagnose',
                        child: Text(
                          Localizations.localeOf(context).languageCode == 'ar'
                              ? 'تشخيص وإصلاح'
                              : 'Diagnose & Fix',
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'plan-tools',
                      child: LocalizedLabel(
                        'Find fields and build recipe',
                        'البحث في الحقول ووصفة البناء',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'bulk-port-label',
                      child: LocalizedLabel(
                        'Bulk label access ports',
                        'تسمية منافذ الوصول دفعة واحدة',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'modeled-what-if',
                      child: LocalizedLabel(
                        'Modeled path what-if',
                        'محاكاة تغييرات المسار',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'classroom-growth',
                      child: Text(
                        _draftText(
                          'DHCP arrival & growth',
                          'سعة DHCP عند الوصول والتوسّع',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'outage-impact',
                      child: Text(
                        _draftText(
                          'Offline outage impact',
                          'أثر الانقطاع في النموذج',
                        ),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'department-handout',
                      child: Text(
                        _draftText('Department handout', 'ورقة القسم'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'unplugged-link-exercise',
                      child: Text(
                        _draftText(
                          'What if one cable is unplugged?',
                          'ماذا لو فُصل كابل واحد؟',
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'export',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.description_outlined),
                        title: LocalizedLabel(
                          'Export engineering docs',
                          'تصدير المستندات الهندسية',
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'lab-handout',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.school_outlined),
                        title: LocalizedLabel(
                          'Lab handout and answer key',
                          'ورقة المختبر ونموذج الإجابة',
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'fault',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.healing_outlined),
                        title: LocalizedLabel(
                          'Practice a fault on this network',
                          'التدرّب على عطل في هذه الشبكة',
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'mirror',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.screen_share_outlined),
                        title: LocalizedLabel(
                          'Live Packet Tracer mirror',
                          'عرض Packet Tracer المباشر',
                        ),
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
                  ]),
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
                        if (!compactToolbar)
                          Flexible(
                            child: Text(
                              _canvasCounts(details: true),
                              style: Theme.of(context).textTheme.labelLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (!compactToolbar) const SizedBox(width: AppTheme.s8),
                        Expanded(
                          child: Semantics(
                            liveRegion: _editing,
                            child: Text(
                              key: const ValueKey('topology-mode-status'),
                              compactToolbar && !_editing
                                  ? _canvasCounts()
                                  : _canvasModeHint(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: compactToolbar
                                  ? Theme.of(context).textTheme.labelLarge
                                  : Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                        if (_placing || _noting || _recting || _removing)
                          IconButton(
                            tooltip: _draftText(
                              'Cancel current tool',
                              'إلغاء الأداة الحالية',
                            ),
                            onPressed: _saving ? null : _escapeMode,
                            icon: const Icon(Icons.close),
                          ),
                        if (compactToolbar) _canvasFindButton(),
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
                if (!_immersive && _editing && compactToolbar)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.s12,
                      vertical: AppTheme.s6,
                    ),
                    child: _compactCanvasTools(),
                  ),
                if (!_immersive && _editing && !compactToolbar)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.s12,
                      vertical: AppTheme.s6,
                    ),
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
                                    label: LocalizedLabel.message(
                                      'Done ({0})',
                                      'تم ({0})',
                                      ['${_selectedGroup.length}'],
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _selectedGroup.isEmpty
                                        ? null
                                        : _duplicateSelectedGroup,
                                    icon: const Icon(Icons.copy_outlined),
                                    label: const LocalizedLabel(
                                      'Duplicate',
                                      'تكرار',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _selectedGroup.length < 2
                                        ? null
                                        : _autoWireSelectedGroup,
                                    icon: const Icon(Icons.cable_outlined),
                                    label: const LocalizedLabel(
                                      'Auto-wire',
                                      'توصيل تلقائي',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _selectedGroup.isEmpty
                                        ? null
                                        : _saveSelectedBlock,
                                    icon: const Icon(
                                      Icons.bookmark_add_outlined,
                                    ),
                                    label: const LocalizedLabel(
                                      'Save as block',
                                      'حفظ كمكوّن',
                                    ),
                                  ),
                                ]
                              : [
                                  OutlinedButton.icon(
                                    onPressed: _addDevice,
                                    icon: const Icon(Icons.add),
                                    label: const LocalizedLabel(
                                      'Add device',
                                      'إضافة جهاز',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _toggleCanvasConnect,
                                    icon: const Icon(Icons.cable_outlined),
                                    label: Text(
                                      _connecting ? 'Cancel' : 'Connect cable',
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _toggleCanvasNote,
                                    icon: const Icon(
                                      Icons.sticky_note_2_outlined,
                                    ),
                                    label: const LocalizedLabel(
                                      'Note',
                                      'ملاحظة',
                                    ),
                                    style: _noting
                                        ? OutlinedButton.styleFrom(
                                            backgroundColor: Theme.of(
                                              context,
                                            ).colorScheme.primaryContainer,
                                          )
                                        : null,
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _toggleCanvasRectangle,
                                    icon: const Icon(Icons.crop_free_outlined),
                                    label: const LocalizedLabel(
                                      'Rectangle',
                                      'مستطيل',
                                    ),
                                    style: _recting
                                        ? OutlinedButton.styleFrom(
                                            backgroundColor: Theme.of(
                                              context,
                                            ).colorScheme.primaryContainer,
                                          )
                                        : null,
                                  ),
                                  _canvasToolsMenu(),
                                ],
                        ),
                      ),
                    ),
                  ),
                if (!_immersive) _workspaceContext(scoped),
                if (!_immersive &&
                    ValidatorService.isPacketTracerTarget(
                      widget.artifactTarget ?? '',
                    ) &&
                    _intent.links.isNotEmpty)
                  const PktLogicalDrawingNotice(),
                if (!_immersive && _editing)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        !_dirty
                            ? _draftText(
                                'No unsaved edits',
                                'لا توجد تعديلات غير محفوظة',
                              )
                            : _currentDraftRecoverable
                            ? _draftText(
                                'Local recovery draft saved · plan unchanged',
                                'حُفظت مسودة الاسترداد محلياً · الخطة لم تتغير',
                              )
                            : _draftText('Unsaved edits', 'تعديلات غير محفوظة'),
                        style: Theme.of(context).textTheme.labelMedium,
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
                        label: const LocalizedLabel(
                          'Ask NetBuilder',
                          'اسأل NetBuilder',
                        ),
                      ),
                      IconButton(
                        tooltip: localizedCopy(
                          context,
                          'Exit immersive workspace',
                          'الخروج من مساحة العمل بملء الشاشة',
                        ),
                        onPressed: () => setState(() => _immersive = false),
                        icon: const Icon(Icons.fullscreen_exit),
                      ),
                    ],
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: TopologyCanvas(
                      allowPngDownload: true,
                      intent: _intent,
                      downIfaces: _cachedDownIfaces,
                      selectedNode:
                          _connectFrom ?? (_editing ? null : _foundOnCanvas),
                      focusRequest: _deviceFocus,
                      scopeNodes: scoped,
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
                      traceNodes: traceHops,
                      activeTraceIndex: traceHops.length >= 2
                          ? _traceIndex
                          : null,
                      traceFailedAtActive:
                          _activeTrace != null &&
                          _activeTrace!.reachable == false &&
                          traceHops.isNotEmpty &&
                          _traceIndex == traceHops.length - 1,
                      packetListenable: _packetNotifier,
                      poweredOffNodes: _poweredOff,
                      stpRoles: _cachedStpRoles,
                      ospfAdjacency: _cachedOspfAdjacency,
                      canvasNotes: _canvasNotes,
                      onWorkspacePositions: (positions) =>
                          _displayedBoardPositions = positions,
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
                          _connectDevices(
                            from,
                            node,
                            preferredCableId: cableId,
                          );
                        }
                      },
                      onLayoutChanged: (positions) {
                        if (_saving) return;
                        _recordUndo();
                        setState(() {
                          _layout = {
                            for (final e in positions.entries) e.key: e.value,
                          };
                          _dirty = true;
                        });
                        _queueDraft();
                      },
                    ),
                  ),
                ),
                if (!_immersive && _editing && !_selectingGroup) _paletteBar(),
                if (!_immersive)
                  if (_activeTrace case final trace?)
                    if (trace.reachable != true || traceHops.length >= 2)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * 0.32,
                        ),
                        child: SingleChildScrollView(
                          child: _buildTraceBar(context, trace, traceHops),
                        ),
                      ),
              ],
            ),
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
          const LocalizedLabel('Simulate ping:', 'محاكاة اختبار الاتصال'),
          DropdownButton<String>(
            value: from,
            hint: const LocalizedLabel('Source', 'المصدر'),
            items: [
              for (final name in names)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => _traceFrom = value),
          ),
          const Icon(Icons.arrow_forward, size: 16),
          DropdownButton<String>(
            value: to,
            hint: const LocalizedLabel('Target', 'الهدف'),
            items: [
              for (final name in names)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => setState(() => _traceTo = value),
          ),
          FilledButton.tonal(
            onPressed: !canTrace ? null : () => _runSimulatedPing(from, to),
            child: const LocalizedLabel('Trace', 'تتبّع'),
          ),
          if (canTrace)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) =>
                    BidirectionalPathDialog(plan: _intent, from: from, to: to),
              ),
              child: const LocalizedLabel('Forward & reply', 'الذهاب والرد'),
            ),
          if (canTrace)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => OfflineLabDialog(
                  plan: _intent,
                  from: from,
                  to: to,
                  linkReplay: false,
                ),
              ),
              child: const LocalizedLabel('Service checks', 'فحوص الخدمات'),
            ),
          if (canTrace && _intent.links.isNotEmpty)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => OfflineLabDialog(
                  plan: _intent,
                  from: from,
                  to: to,
                  linkReplay: true,
                ),
              ),
              child: const LocalizedLabel(
                'Replay link loss',
                'إعادة محاكاة انقطاع الوصلة',
              ),
            ),
        ],
      ),
    );
  }

  // The full cabled path is not proof a packet traversed all of it.
  List<String> _traversableHops(ReachabilityVerdict? trace) {
    if (trace == null) return const [];
    if (trace.reachable == true) return trace.hopNodes;
    final device = trace.ladder.where((r) => r.blocked).firstOrNull?.atDevice;
    if (device == null) return const [];
    final i = trace.hopNodes.indexOf(device);
    return i < 0 ? const [] : trace.hopNodes.sublist(0, i + 1);
  }

  void _runSimulatedPing(String from, String to) {
    if (!_intent.nodes.any((n) => n.name == from) ||
        !_intent.nodes.any((n) => n.name == to)) {
      return;
    }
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
    BoxDecoration tileFrame(bool selected) => BoxDecoration(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppTheme.rSm),
      border: Border.all(
        width: selected ? 1.6 : 1,
        color: selected ? scheme.primary : scheme.outlineVariant,
      ),
    );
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
            width: 68,
            margin: const EdgeInsetsDirectional.only(end: 5),
            padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 3),
            decoration: tileFrame(selected),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                swatch,
                const SizedBox(height: 2),
                Text(
                  selected ? '✓ ${shortLabel(id)}' : shortLabel(id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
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
                  child: CustomPaint(
                    painter: _CableSwatchPainter(
                      id,
                      lighten: scheme.brightness == Brightness.dark,
                    ),
                  ),
                ),
        ),
        childWhenDragging: Opacity(opacity: 0.4, child: tile),
        child: tile,
      );
    }

    Widget modelTile(PtDevice device) {
      final selected = _placing && _placingChoice?.device.model == device.model;
      final kind = ptGlyphKind(device.type);
      final glyph = PtGlyphPainter(kind: kind, fill: ptGlyphSurface(kind));
      final tile = Tooltip(
        message: device.model,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.rSm),
          onTap: () => _startPlacingChoice(
            PtDeviceChoice(device, device.variants.first),
          ),
          child: Container(
            width: 80,
            margin: const EdgeInsetsDirectional.only(end: 5, top: 2),
            padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            decoration: tileFrame(selected),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 40,
                  height: 28,
                  child: CustomPaint(painter: glyph),
                ),
                const SizedBox(height: 2),
                Text(
                  selected ? '✓ ${device.model}' : device.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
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
            child: CustomPaint(painter: glyph),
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
                const Expanded(
                  child: LocalizedLabel(
                    'Devices & cables',
                    'الأجهزة والكابلات',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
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
                LocalizedLabel(
                  'Devices & cables',
                  'الأجهزة والكابلات',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const Spacer(),
                IconButton(
                  tooltip: localizedCopy(
                    context,
                    'Collapse palette',
                    'طي لوحة الأدوات',
                  ),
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
                        painter: _CableSwatchPainter(
                          cable.id,
                          lighten: scheme.brightness == Brightness.dark,
                        ),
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
                    child: LocalizedLabel(
                      'No placeable models in this category yet.',
                      'لا توجد طرازات متاحة للإضافة في هذه الفئة بعد.',
                    ),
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
          content: LocalizedLabel(
            'This network needs at least two devices to practise a fault.',
            'تحتاج الشبكة إلى جهازين على الأقل للتدرّب على عطل.',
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

  Widget _buildTraceBar(
    BuildContext context,
    ReachabilityVerdict trace,
    List<String> nodes,
  ) {
    final currentHop = nodes.isEmpty
        ? null
        : nodes[_traceIndex.clamp(0, nodes.length - 1)];
    final isBlockedEnd =
        trace.reachable == false && _traceIndex == nodes.length - 1;
    final blockedStep = trace.ladder.where((s) => s.blocked).firstOrNull;
    final activeStep = trace.ladder.isEmpty
        ? null
        : trace.ladder[_traceIndex.clamp(0, trace.ladder.length - 1)];
    final issue =
        blockedStep ?? trace.ladder.where((r) => r.cannotTell).firstOrNull;
    final device = issue?.atDevice;
    final location = [?device, ?issue?.atPort].join(' ');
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
          if (trace.reachable != true) ...[
            Text(
              '${trace.from} → ${trace.to}: ${trace.reachable == false ? _draftText('Blocked', 'محظور') : _draftText('Not enough evidence', 'الأدلة غير كافية')}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (issue != null)
              Text(
                '${issue.check}${location.isEmpty ? "" : " · $location"}: ${issue.detail}',
              ),
            if (issue != null && issue.fixes.isNotEmpty)
              Text('${_draftText('Try', 'جرّب')}: ${issue.fixes.first}'),
            Wrap(
              children: [
                if (device != null && _nodeNamed(device) != null)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _foundOnCanvas = device;
                        _deviceFocus = (
                          name: device,
                          request: (_deviceFocus?.request ?? 0) + 1,
                        );
                        if (TopologyScopeIndex(
                              _intent,
                            ).matching(_topologyScope)?.contains(device) ==
                            false) {
                          _topologyScope = (site: null, vlan: null);
                        }
                      });
                      _showDevicePanel(device, focusPort: issue?.atPort);
                    },
                    child: Text("${_draftText('Inspect', 'فحص')} $device"),
                  ),
                TextButton.icon(
                  onPressed: () => _runSimulatedPing(trace.from, trace.to),
                  icon: const Icon(Icons.replay),
                  label: Text(
                    _draftText('Rerun this ping', 'إعادة اختبار الاتصال'),
                  ),
                ),
                if (nodes.length < 2)
                  IconButton(
                    tooltip: localizedCopy(
                      context,
                      'Clear trace',
                      'مسح التتبّع',
                    ),
                    onPressed: _clearTrace,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ],
          if (nodes.length >= 2)
            Row(
              children: [
                IconButton(
                  tooltip: localizedCopy(
                    context,
                    'Previous hop',
                    'القفزة السابقة',
                  ),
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
                    _traceTimer != null
                        ? Icons.pause_circle
                        : Icons.play_circle,
                  ),
                ),
                Expanded(
                  child: LocalizedLabel.message(
                    'Step {0} of {1} · {2}',
                    'الخطوة {0} من {1} · {2}',
                    ['${_traceIndex + 1}', '${nodes.length}', '$currentHop'],
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isBlockedEnd
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: localizedCopy(context, 'Next hop', 'القفزة التالية'),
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
                  tooltip: localizedCopy(
                    context,
                    'Simulation events',
                    'أحداث المحاكاة',
                  ),
                  onPressed: () =>
                      setState(() => _simEventsOpen = !_simEventsOpen),
                  icon: Icon(
                    _simEventsOpen
                        ? Icons.list_alt_outlined
                        : Icons.list_outlined,
                  ),
                ),
                IconButton(
                  tooltip: localizedCopy(context, 'Clear trace', 'مسح التتبّع'),
                  onPressed: _clearTrace,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          if (trace.reachable == true)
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
                        title: LocalizedLabel(
                          'Packet walk',
                          'رحلة الحزمة',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: LocalizedLabel(
                          'Tap any step to learn why it happens. Derived from cables and addressing',
                          'اضغط على أي خطوة لمعرفة سببها حسب الكابلات والعناوين',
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
  final bool lighten;
  const _CableSwatchPainter(this.cableId, {required this.lighten});

  @override
  void paint(Canvas canvas, Size size) {
    final style = ptCableStyle(cableId);
    final paint = Paint()
      ..color = lighten
          ? Color.lerp(style.color, Colors.white, 0.40)!
          : style.color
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
      old.cableId != cableId || old.lighten != lighten;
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
                  label: LocalizedLabel('Find a device', 'البحث عن جهاز'),
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: nodes.isEmpty
                  ? const Center(
                      child: LocalizedLabel(
                        'No device matches.',
                        'لا يوجد جهاز مطابق.',
                      ),
                    )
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

  final _submittedLines = <String>[];
  int? _historyIndex;
  TextEditingValue? _liveDraft;
  bool _recalling = false;

  void _historyStep(int step) {
    if (_submittedLines.isEmpty || (_historyIndex == null && step > 0)) return;
    _liveDraft ??= _controller.value;
    final index = ((_historyIndex ?? _submittedLines.length) + step).clamp(
      0,
      _submittedLines.length,
    );
    _recalling = true;
    if (index == _submittedLines.length) {
      _historyIndex = null;
      _controller.value = _liveDraft!;
      _liveDraft = null;
    } else {
      _historyIndex = index;
      final line = _submittedLines[index];
      _controller.value = TextEditingValue(
        text: line,
        selection: TextSelection.collapsed(offset: line.length),
      );
    }
    // Recalling an identical value does not notify the controller, but the
    // buttons must still reflect the history position.
    setState(() => _recalling = false);
    _focus.requestFocus();
  }

  void _insertSlash() {
    final v = _controller.value;
    final start = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : start;
    _controller.value = TextEditingValue(
      text: v.text.replaceRange(start, end, '/'),
      selection: TextSelection.collapsed(offset: start + 1),
    );
    _focus.requestFocus();
  }

  Future<void> _draftHelp({required bool alwaysShow}) async {
    final v = _controller.value;
    final start = v.selection.isValid ? v.selection.start : v.text.length;
    var end = v.selection.isValid ? v.selection.end : start;
    final prefix = v.text.substring(0, start);
    final choices = _session.draftCompletions(prefix);
    final tokenStart = RegExp(r'\S*$').firstMatch(prefix)!.start;
    // Replace the complete word even if the caret sits inside it; retain
    // the rest of the command, including arguments and their spelling.
    if (start == end) {
      end += RegExp(r'^\S*').firstMatch(v.text.substring(end))!.end;
    }
    String? chosen;
    if (!alwaysShow && choices.length == 1) {
      chosen = choices.single;
    } else {
      chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(alwaysShow ? 'Command help' : 'Complete command'),
          content: SizedBox(
            width: double.maxFinite,
            height: 240,
            child: choices.isEmpty
                ? Text(
                    _session.assess(prefix).problem ??
                        'No keyword to complete here. Enter the required argument or edit the command.',
                  )
                : ListView.builder(
                    itemCount: choices.length,
                    itemBuilder: (_, i) => ListTile(
                      title: Text(choices[i]),
                      onTap: () => Navigator.pop(ctx, choices[i]),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const LocalizedLabel('Close', 'إغلاق'),
            ),
          ],
        ),
      );
    }
    if (!mounted || chosen == null || v.text != _controller.text) return;
    final insert = end == v.text.length ? '$chosen ' : chosen;
    _controller.value = TextEditingValue(
      text: v.text.replaceRange(tokenStart, end, insert),
      selection: TextSelection.collapsed(offset: tokenStart + insert.length),
    );
    _focus.requestFocus();
  }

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
      if (!_recalling &&
          _historyIndex != null &&
          _controller.text != _submittedLines[_historyIndex!]) {
        _historyIndex = null;
        _liveDraft = null;
      }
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
  Future<void> _showBeginnerHelp() async {
    final choices = _session.beginnerCommands;
    final draft = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: LocalizedLabel.message(
          'CLI guide: {0}',
          'دليل سطر الأوامر — {0}',
          ['${_session.prompt}'],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LocalizedLabel(
                'This is an offline simulation, not a connected device. These options match your current prompt. Devices and commands not modeled here must be checked manually in your simulator.',
                'محاكاة محلية دون اتصال بجهاز فعلي. تتوافق الخيارات مع وضع الطرفية الحالي. تحقّق يدويًا في المحاكي من الأجهزة والأوامر غير الممثلة هنا.',
              ),
              const SizedBox(height: 8),
              if (choices.isEmpty)
                const LocalizedLabel(
                  'No guided command in this mode. Use ? to see available syntax.',
                  'لا توجد أوامر إرشادية في هذا الوضع. استخدم ? لعرض الصيغ المتاحة.',
                ),
              for (final choice in choices)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(choice.command),
                  subtitle: Text(choice.why),
                  trailing: Icon(
                    Icons.edit_outlined,
                    semanticLabel: localizedCopy(
                      context,
                      'Draft only',
                      'مسودة فقط',
                    ),
                  ),
                  onTap: () => Navigator.pop(dialogContext, choice.command),
                ),
              const LocalizedLabel(
                'Choosing a command fills the input. It does not run it.',
                'اختيار الأمر يملأ حقل الإدخال دون تنفيذه.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const LocalizedLabel('Close', 'إغلاق'),
          ),
        ],
      ),
    );
    if (!mounted || draft == null) return;
    _controller.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    _focus.requestFocus();
  }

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
    _historyIndex = null;
    _liveDraft = null;
    if (_submittedLines.isEmpty || _submittedLines.last != input) {
      if (_submittedLines.length >= 64) _submittedLines.removeAt(0);
      _submittedLines.add(input);
    }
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _showBeginnerHelp,
                child: const LocalizedLabel('CLI guide', 'دليل سطر الأوامر'),
              ),
            ),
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
            if (SettingsService.isMobile &&
                MediaQuery.sizeOf(context).width < 600)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    IconButton(
                      color: const Color(0xFFD6DEE8),
                      disabledColor: const Color(0xFF687481),
                      tooltip: localizedCopy(
                        context,
                        'Command help',
                        'مساعدة الأوامر',
                      ),
                      icon: const Text(
                        '?',
                        style: TextStyle(
                          color: Color(0xFFD6DEE8),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => _draftHelp(alwaysShow: true),
                    ),
                    IconButton(
                      color: const Color(0xFFD6DEE8),
                      disabledColor: const Color(0xFF687481),
                      tooltip: localizedCopy(
                        context,
                        'Tab: complete without running',
                        'إكمال الأمر دون تشغيله بمفتاح Tab',
                      ),
                      icon: const Text(
                        'Tab',
                        style: TextStyle(color: Color(0xFFD6DEE8)),
                      ),
                      onPressed: () => _draftHelp(alwaysShow: false),
                    ),
                    IconButton(
                      color: const Color(0xFFD6DEE8),
                      disabledColor: const Color(0xFF687481),
                      tooltip: localizedCopy(
                        context,
                        'Previous command',
                        'الأمر السابق',
                      ),
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: _submittedLines.isEmpty
                          ? null
                          : () => _historyStep(-1),
                    ),
                    IconButton(
                      color: const Color(0xFFD6DEE8),
                      disabledColor: const Color(0xFF687481),
                      tooltip: localizedCopy(
                        context,
                        'Next command or draft',
                        'الأمر التالي أو المسودة',
                      ),
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: _historyIndex == null
                          ? null
                          : () => _historyStep(1),
                    ),
                    IconButton(
                      color: const Color(0xFFD6DEE8),
                      disabledColor: const Color(0xFF687481),
                      tooltip: localizedCopy(
                        context,
                        'Insert slash',
                        'إدراج شرطة مائلة',
                      ),
                      icon: const Text(
                        '/',
                        style: TextStyle(color: Color(0xFFD6DEE8)),
                      ),
                      onPressed: _insertSlash,
                    ),
                  ],
                ),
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
            title: const LocalizedLabel(
              'Live Packet Tracer mirror',
              'عرض Packet Tracer المباشر',
            ),
            subtitle: Text(
              _error.isNotEmpty
                  ? 'Engine unreachable'
                  : running
                  ? 'Running${activity == null ? '' : ' · $activity'}'
                        '${phase == null ? '' : ' · $phase'}'
                  : 'Idle - start a build run to watch it here',
            ),
            trailing: IconButton(
              tooltip: localizedCopy(
                context,
                'Refresh mirror',
                'تحديث العرض المباشر',
              ),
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
            LocalizedLabel.message(
              'Latest screenshot{0}',
              'آخر لقطة شاشة{0}',
              ['${_shotName == null ? '' : ' · $_shotName'}'],
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ] else if (!_loading)
            const LocalizedLabel(
              'No screenshots yet. They appear after a Packet Tracer Autopilot run captures the screen.',
              'لا توجد لقطات بعد. تظهر عندما يلتقط التشغيل التلقائي في Packet Tracer صورًا للشاشة.',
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
              title: LocalizedLabel.message(
                'Devices done: {0}',
                'الأجهزة المكتملة — {0}',
                ['${_summary!['devices_done']}'],
              ),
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
