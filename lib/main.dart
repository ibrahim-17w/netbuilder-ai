import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app/destinations.dart';
import 'l10n/app_localizations.dart';
import 'models/build_record.dart';
import 'models/network_intent.dart';
import 'screens/build_workspace_screen.dart';
import 'screens/analyze_screen.dart';
import 'screens/chat_screen.dart';
import 'widgets/action_hub.dart';
import 'screens/import_screen.dart';
import 'screens/pkt_files_screen.dart';
import 'screens/pkt_viewer_screen.dart';
import 'services/app_diagnostics.dart';
import 'services/feedback_service.dart';
import 'services/incoming_pkt_service.dart';
import 'services/capability_registry.dart';
import 'services/human_language.dart';
import 'services/app_version.dart';
import 'widgets/update_notice.dart';
import 'services/context_budget.dart';
import 'services/autopilot_service.dart';
import 'screens/home_screen.dart';
import 'screens/memory_screen.dart';
import 'screens/labs_screen.dart';
import 'screens/network_toolkit_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/topology_preview_screen.dart';
import 'services/build_artifact_service.dart';
import 'services/memory_service.dart';
import 'services/network_check_diagnostics.dart';
import 'services/plan_version_service.dart';
import 'services/engine_status.dart';
import 'services/engine_configuration_sync.dart';
import 'services/layout_engine.dart';
import 'services/layout_intent.dart';
import 'services/layout_preference_service.dart';
import 'services/topology_draft_store.dart';
import 'services/pkt/pkt_export_service.dart';
import 'services/pkt_handoff_receipt.dart';
import 'services/pkt_build_job_service.dart';
import 'services/settings_service.dart';
import 'services/startup_service.dart';
import 'services/last_workspace.dart';
import 'theme/app_palette.dart';
import 'theme/app_theme.dart';
import 'widgets/app_sidebar.dart';
import 'widgets/startup_banner.dart';
import 'widgets/whats_new.dart';
import 'widgets/pkt_build_job_banner.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The remembered drawing per project is read once so the build payload can
  // use it synchronously.
  unawaited(LayoutPreferenceService.preload());
  // The context budget walk runs before every provider turn. Keep it off the
  // UI isolate in the shipped app; widget tests leave this off because their
  // fake clock cannot complete a real isolate future.
  ContextBudget.backgroundIsolates = true;
  // Install before any startup work so a failure in a loader is still logged,
  // and let the shell paint while the redacted file fills in the background.
  AppDiagnostics.instance.install();
  final settings = SettingsService();
  // The opt-in crash-report queue reads the Settings switch on every crash,
  // so turning it off again stops queueing immediately. It defaults to off
  // and to "never queue" until this runs.
  FeedbackService.instance.enabled = () => settings.shareDiagnostics;
  AppDiagnostics.instance.crashReporter = (kind, error, stack) {
    unawaited(FeedbackService.instance.queue(kind, error, stack: stack));
  };
  final memory = MemoryService();
  // The shell paints before any of these finish. Each loader is timeboxed and
  // reports its own readiness; a slow keychain or a locked database becomes a
  // visible degraded state rather than a frozen first frame.
  final startup = StartupCoordinator();
  // ONE engine client for the whole app, reading the address the user set.
  // The address is resolved per request, so changing it in Settings takes
  // effect everywhere at once - and no screen can quietly talk to loopback
  // instead of the machine the user pointed the app at.
  final autopilot = AutopilotService(baseProvider: () => settings.engineBase);
  // The app owns the engine's lifecycle: it starts it, follows the address
  // the user sets, and reports what happened. Nothing about this blocks the
  // first frame - a missing engine is a state the UI shows, not an error
  // thrown at launch.
  final engine = EngineStatus.instance;
  engine.setBase(settings.engineBase);
  settings.addListener(() => engine.setBase(settings.engineBase));
  final engineConfig = EngineConfigurationSync(settings, autopilot, engine);
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: memory),
        ChangeNotifierProvider.value(value: engineConfig),
        Provider<AutopilotService>.value(value: autopilot),
        ChangeNotifierProvider.value(value: startup),
      ],
      child: NetBuilderApp(startup: startup, restoreLastWorkspace: true),
    ),
  );
  unawaited(
    startup.start(
      settings: settings.load,
      memory: memory.init,
      history: PktBuildJobService.instance.loadHistory,
      version: AppVersion.load,
    ),
  );
  // Android builds Packet Tracer files locally. It has no supported remote
  // engine path, so it does not probe one at launch either.
  if (!SettingsService.isMobile) unawaited(engine.ensure());
}

class NetBuilderApp extends StatefulWidget {
  final bool monitorDetailSidecar;

  /// The memory store could not be opened, so nothing is being written. The
  /// app still runs - planning, the offline assistant and .pkt compilation
  /// are all in-memory - but the user is told rather than left wondering why
  /// their conversations vanish.
  ///
  /// Directly-mounted widget tests can still pass this. A real launch passes
  /// [startup] instead, so the failure arrives after the shell has painted.
  final String? storeError;

  /// Live readiness for the parallel startup loaders. Null in widget tests
  /// that mount the shell without the app's startup pipeline.
  final StartupCoordinator? startup;

  /// Optional platform bridge override for tests exercising Android "Open with"
  /// `.pkt` delivery on non-Android hosts.
  final IncomingPktService? incomingPktService;
  final bool restoreLastWorkspace;

  const NetBuilderApp({
    super.key,
    this.monitorDetailSidecar = true,
    this.storeError,
    this.startup,
    this.incomingPktService,
    this.restoreLastWorkspace = false,
  });
  @override
  State<NetBuilderApp> createState() => _NetBuilderAppState();
}

String _layoutStyleOf(NetworkIntent? intent) {
  for (final note in intent?.notes ?? const <String>[]) {
    final style = LayoutRequest.styleFromNote(note);
    if (style.isNotEmpty) return style;
  }
  return '';
}

class _NetBuilderAppState extends State<NetBuilderApp> {
  // CHAT-FIRST: the app opens straight into the conversation, the way an
  // AI app does. Every other screen is one tap away - the rail on a desktop,
  // the hub button, or Ctrl+K - and deep links still work, because this is
  // just the initial destination.
  AppDestination _destination = AppDestination.chat;
  late bool _workspaceKnown;
  BuildRecord? _openRecord;
  NetworkIntent? _openIntent;
  String _openConfig = '';
  String _activeProject = 'default';
  String _chatConversation = 'default';
  ChatActiveContext? _chatContext;

  /// Text the chat composer should open with, when a hub action sends the
  /// user there to ask something specific.
  String _chatDraft = '';

  /// Bumped when a new conversation is started, so the chat screen is rebuilt
  /// with an empty transcript instead of reusing the old one's state.
  int _chatEpoch = 0;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  // Dialogs, sheets and pushed routes need a context *below* MaterialApp,
  // where the Localizations and the Navigator live. This state's own context
  // is above it, which is exactly why opening the hub from here used to throw
  // "No MaterialLocalizations found".
  final _navKey = GlobalKey<NavigatorState>();

  static const _incomingPktRouteName = '/incoming-pkt-viewer';

  bool _storeErrorShown = false;
  bool _tourStarted = false;
  bool _openedIncomingPkt = false;
  bool _incomingReady = false;
  bool _showingIncoming = false;
  final _incomingQueue = <IncomingPktFile>[];
  String? _storeError;
  StreamSubscription<IncomingPktFile>? _incomingPktSub;

  IncomingPktService get _incomingPkt =>
      widget.incomingPktService ?? IncomingPktService.instance;

  @override
  void initState() {
    super.initState();
    _storeError = widget.storeError;
    _workspaceKnown = !widget.restoreLastWorkspace;
    if (!_workspaceKnown) unawaited(_restoreWorkspace());
    widget.startup?.addListener(_onStartupChanged);
    if (_incomingPkt.isEnabled) {
      _incomingPktSub = _incomingPkt.files.listen(_openIncomingPkt);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_incomingPkt.isEnabled) {
        unawaited(_initIncomingPkt());
      }
      _maybeShowTour();
      _maybeShowStoreError();
    });
  }

  @override
  void dispose() {
    widget.startup?.removeListener(_onStartupChanged);
    unawaited(_incomingPktSub?.cancel());
    super.dispose();
  }

  Future<void> _initIncomingPkt() async {
    final initial = await _incomingPkt.start();
    if (!mounted) return;
    _incomingReady = true;
    if (initial != null) {
      _openedIncomingPkt = true;
      _incomingQueue.insert(0, initial);
    }
    unawaited(_showNextIncomingPkt());
  }

  void _openIncomingPkt(IncomingPktFile file) {
    if (!mounted) return;
    _openedIncomingPkt = true;
    if (file.hasError) {
      _showIncomingNote(file.error!);
      return;
    }
    if (_incomingQueue.length >= 8) {
      _showIncomingNote(
        'The file queue is full. Reopen this file after reviewing the others.',
      );
      return;
    }
    _incomingQueue.add(file);
    if (_showingIncoming && _incomingQueue.length == 1) {
      _showIncomingNote('Next file queued. Go back to open it.');
    }
    unawaited(_showNextIncomingPkt());
  }

  void _showIncomingNote(String message) {
    _messengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
    );
  }

  Future<void> _showNextIncomingPkt() async {
    if (!mounted ||
        !_incomingReady ||
        _showingIncoming ||
        _incomingQueue.isEmpty) {
      return;
    }
    final nav = _navKey.currentState;
    if (nav == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_showNextIncomingPkt()),
      );
      return;
    }
    final file = _incomingQueue.removeAt(0);
    if (file.hasError) {
      _showIncomingNote(file.error!);
      unawaited(_showNextIncomingPkt());
      return;
    }
    _showingIncoming = true;
    unawaited(AppDiagnostics.instance.record('incoming_pkt', file.name));
    try {
      await nav.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: _incomingPktRouteName),
          builder: (_) => PktViewerScreen(
            filePath: file.path,
            displayName: file.name,
            intent: null,
          ),
        ),
      );
    } finally {
      _showingIncoming = false;
      if (mounted) unawaited(_showNextIncomingPkt());
    }
  }

  void _onStartupChanged() {
    final startup = widget.startup;
    if (startup == null) return;
    final memory = startup.value.statusOf('memory');
    if (memory != null && memory.isFailed && _storeError == null) {
      _storeError = 'Memory store unavailable: ${memory.detail}';
      _storeErrorShown = false;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeShowStoreError(),
      );
    }
    // The first-run tour waits for loaded settings. Startup now finishes after
    // the first frame, so this is the signal that it is safe to offer it.
    if (startup.value.statusOf('settings')?.isReady == true) {
      unawaited(_maybeShowTour());
    }
    if (mounted) setState(() {});
  }

  /// The memory store could not be opened, so nothing is being written. The
  /// app still runs - planning, the offline assistant and .pkt compilation
  /// are all in-memory - but the user is told rather than left wondering why
  /// their conversations vanish.
  void _maybeShowStoreError() {
    final error = _storeError;
    if (error == null || _storeErrorShown) return;
    _storeErrorShown = true;
    if (!mounted) return;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(error),
        duration: const Duration(seconds: 12),
        action: SnackBarAction(
          label: 'Details',
          onPressed: () => _showStoreError(error),
        ),
      ),
    );
  }

  Future<void> _savePhoneBuildJob() async {
    final jobs = PktBuildJobService.instance;
    final result = jobs.result;
    final reviewed = jobs.currentEntry;
    if (result == null || reviewed == null) return;
    final bytes = await pktReadReviewedSnapshot(
      result.file,
      reviewed.artifactHash,
    );
    if (!mounted) return;
    if (bytes == null || jobs.currentJobId != reviewed.id) {
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text(
            'The reviewed .pkt changed, disappeared, or was replaced by another build. Review it again before saving.',
          ),
        ),
      );
      return;
    }
    final exported = await PktExportService.saveToChosenFolder(
      result.file,
      suggestedName: result.file.uri.pathSegments.last,
      exactSnapshot: bytes,
    );
    if (!mounted) return;
    if (!exported.failed && !exported.cancelled && exported.path.isNotEmpty) {
      jobs.markHistoryItemSaved(reviewed.id, exported.path);
    }
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          '${exported.message}${exported.cancelled || exported.failed || exported.readBackVerified ? '' : ' The destination could not be independently read back.'}',
        ),
      ),
    );
  }

  void _showStoreError(String message) {
    final context = _shellContext;
    if (context == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Memory not being saved'),
        content: Text(
          '$message\n\n'
          'The app still plans, answers and compiles .pkt files in this '
          'session, but nothing is written to disk - so conversations, '
          'saved networks and learned rules will not be here next time.\n\n'
          'This app did not replace the unreadable database. Close other '
          'NetBuilder windows and try again. If the problem persists, keep '
          'the database and any journal files together. They may contain '
          'private chat and project data, so do not post them publicly.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  BuildContext? get _shellContext => _navKey.currentContext;

  /// Providers are nullable on purpose: this shell must render even when it is
  /// mounted without them (a widget test booting the app), and a missing
  /// provider should cost a setting, never the screen.
  SettingsService? get _settings {
    try {
      return context.read<SettingsService>();
    } catch (_) {
      return null;
    }
  }

  /// The first-run tour, offered once. It waits for settings to be loaded from
  /// prefs (so a widget test booting the shell without `load()` never gets an
  /// unexpected dialog) and for the shell context the Navigator lives under.
  Future<void> _maybeShowTour() async {
    if (_tourStarted || _openedIncomingPkt) return;
    final settings = _settings;
    if (settings == null || !settings.loaded || settings.tourDone) return;
    _tourStarted = true;
    // Let the chat paint first: the tour is an introduction, not a splash.
    // This waits for the frame to actually finish rather than guessing at a
    // delay: 600 ms opened the tour over a half-painted screen on a slow
    // machine and opened it 600 ms late on a fast one.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _openedIncomingPkt) return;
    final ctx = _shellContext;
    if (ctx == null || !ctx.mounted) return;
    // Finishing the tour opens the hub: the tour claims everything is a
    // button, so it should end by showing the buttons.
    await FirstRunTour(settings: settings, onFinish: _showHub).show(ctx);
  }

  Future<void> _restoreWorkspace() async {
    final saved = await LastWorkspace.load().timeout(
      const Duration(milliseconds: 650),
      onTimeout: () => AppDestination.chat,
    );
    if (!mounted || _workspaceKnown) return;
    setState(() {
      _workspaceKnown = true;
      // An explicit action or a deep-linked plan always wins over preferences.
      if (_destination == AppDestination.chat && !_openedIncomingPkt) {
        _destination = saved;
      }
    });
  }

  void _go(AppDestination destination) {
    if (!mounted || (_workspaceKnown && _destination == destination)) return;
    // Local-only navigation instrumentation. This is deliberately a log line,
    // not an analytics call: before changing the nine-destination shell we
    // need to know which destinations first-run users actually find, and the
    // tester diagnostics archive is the only place that data may go.
    unawaited(AppDiagnostics.instance.record('nav', destination.name));
    setState(() {
      _workspaceKnown = true;
      _destination = destination;
    });
    if (widget.restoreLastWorkspace) unawaited(LastWorkspace.save(destination));
  }

  void _push(Widget screen) {
    unawaited(
      AppDiagnostics.instance.record('screen', screen.runtimeType.toString()),
    );
    _navKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _openChat({required String project, String prefill = ''}) {
    _workspaceKnown = true;
    if (widget.restoreLastWorkspace) {
      unawaited(LastWorkspace.save(AppDestination.chat));
    }
    setState(() {
      final name = project.trim().isEmpty ? 'default' : project.trim();
      final conversation = name == _activeProject && _chatContext != null
          ? _chatContext!.conversationId
          : name;
      final isNew = conversation != _chatConversation;
      _activeProject = name;
      _chatConversation = conversation;
      _chatDraft = prefill;
      if (isNew) {
        _chatEpoch++;
        _chatContext = null;
        _openIntent = null;
        _openRecord = null;
        _openConfig = '';
      }
      if (_destination != AppDestination.chat) {
        unawaited(AppDiagnostics.instance.record('nav', 'chat'));
      }
      _destination = AppDestination.chat;
    });
  }

  void _onChatContextChanged(ChatActiveContext snapshot, int epoch) {
    // The chat is the live source of the open plan, on every destination.
    // Ignoring its updates while the user was on another screen left the
    // workspace header and "No open plan" card describing an older lab than
    // the one the chat, preview and export were acting on.
    if (!mounted || epoch != _chatEpoch) return;
    final plan = snapshot.intent;
    final samePlan =
        _chatContext?.conversationId == snapshot.conversationId &&
        _openIntent?.revision == plan?.revision;
    setState(() {
      _chatContext = snapshot;
      _chatConversation = snapshot.conversationId;
      _activeProject = snapshot.title;
      _openIntent = plan;
      if (plan == null) {
        _openRecord = null;
        _openConfig = '';
      } else {
        // A chat edit has no verified artifact/evidence. Never inherit the
        // previously opened build's record after a revision or chat changes.
        if (!samePlan || _openRecord == null) {
          _openRecord = BuildRecord(
            projectName: snapshot.title,
            instruction: snapshot.brief,
            intentJson: jsonEncode(plan.toJson(includeSecrets: false)),
            target: snapshot.target,
            status: 'planned',
            success: false,
            createdAt: DateTime.now(),
            projectKey: snapshot.conversationId,
          );
        }
        _openConfig = BuildArtifactService.renderLocal(plan, snapshot.target);
      }
    });
  }

  /// The host an action runs against. [host] is the context below MaterialApp,
  /// so a dialog an action opens is a child of this app's theme and
  /// localizations rather than a sibling of the whole tree.
  ActionContext _actionHost(BuildContext host) => ActionContext(
    context: host,
    current: _destination,
    intent: _openIntent,
    record: _openRecord,
    project: _activeProject,
    autopilot: AutopilotService.of(context),
    go: _go,
    push: _push,
    openChat: ({required project, prefill = ''}) =>
        _openChat(project: project, prefill: prefill),
    applyLayout: _applyLayout,
    savePlanEdit: _bindOpenPlanEditor(),
    saveBlankPlan: (intent) => _savePlanEdit(intent, newProject: true),
  );

  /// Remember the drawing the user picked for the open plan, as a note, so the
  /// next build of this plan uses exactly that picture. The note is the same
  /// "layout: <style>" stamp a build already reads back, written through
  /// [LayoutRequest.noteFor] so this path and the chat redraw cannot drift.
  void _applyLayout(String style) {
    final current = _openIntent;
    if (current == null) return;
    final cleaned = [
      for (final n in current.notes)
        if (!n.toLowerCase().startsWith('layout:')) n,
    ];
    // Picking a bare style from the gallery parks nothing unless the style is
    // the grouped one, which needs devices to park. Servers are the group a
    // person means by "grouped" far more often than anything else, and the
    // gallery's grouped tile already draws exactly this.
    final parked = style == 'grouped'
        ? resolveSideNames(current, kinds: LayoutRequest.defaultSideKinds)
        : const <String>[];
    // A named drawing is also this user's usual one, so a later network with
    // no drawing of its own starts from it. "grouped" is ignored inside.
    unawaited(LayoutPreferenceService.rememberStyle(style));
    _onOpenIntentChanged(
      current.copyWith(
        notes: [
          ...cleaned,
          LayoutRequest.noteFor(
            style,
            sideKinds: parked.isEmpty
                ? const <String>[]
                : LayoutRequest.defaultSideKinds,
            sideNames: parked,
            sideEdge: 'left',
          ),
        ],
      ),
    );
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(
          parked.isEmpty
              ? 'Layout set to "$style" - the next build uses it.'
              : 'Layout set to grouped - the next build parks '
                    '${parked.join(', ')} to the left.',
        ),
      ),
    );
  }

  /// Keep layout choices made from the workspace or feature hub with the
  /// saved plan. Pending plans are updated in place; a verified historical
  /// build gets a new planned version so its old evidence still describes the
  /// old file.
  void _onOpenIntentChanged(NetworkIntent intent) {
    final previousIntent = _openIntent;
    final previousRecord = _openRecord;
    setState(() {
      _openIntent = intent;
      if (_chatContext != null) {
        final current = _chatContext!;
        _chatContext = ChatActiveContext(
          conversationId: current.conversationId,
          title: intent.projectName,
          intent: intent,
          brief: current.brief,
          target: current.target,
        );
      }
    });
    if (_layoutStyleOf(previousIntent) == _layoutStyleOf(intent)) return;
    if (previousRecord == null) return;
    final memory = context.read<MemoryService>();
    if (!memory.ready) return;
    if (previousRecord.id != null && previousRecord.status == 'planned') {
      unawaited(_persistPendingDesign(memory, previousRecord, intent));
    } else {
      unawaited(_saveDesignVersion(previousRecord, intent));
    }
  }

  Future<void> _persistPendingDesign(
    MemoryService memory,
    BuildRecord previous,
    NetworkIntent intent,
  ) async {
    try {
      final updated = await memory.updatePlannedBuildIntent(
        id: previous.id!,
        intent: intent,
      );
      if (!updated && mounted && _openRecord?.id == previous.id) {
        await _saveDesignVersion(previous, intent);
      }
    } catch (error) {
      if (!mounted || _openRecord?.id != previous.id) return;
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not save the design choice: $error')),
      );
    }
  }

  Future<void> _saveDesignVersion(
    BuildRecord previous,
    NetworkIntent intent,
  ) async {
    if (!mounted ||
        _openRecord?.id != previous.id ||
        _openIntent?.revision != intent.revision) {
      return;
    }
    try {
      await _savePlanEdit(intent);
    } catch (error) {
      if (!mounted) return;
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not save the design choice: $error')),
      );
    }
  }

  Future<void> _showHub() async {
    final host = _shellContext;
    if (host == null) return;
    await showActionHub(host, _actionHost(host));
  }

  void _onBuilt(BuildRecord r, NetworkIntent i, String cfg) {
    setState(() {
      _openRecord = r;
      _openIntent = i;
      _openConfig = cfg;
      _activeProject = r.projectName;
      _destination = AppDestination.execution;
    });
  }

  void _reviewVerificationFailure(Map<String, dynamic> test) {
    final intent = _openIntent;
    if (intent == null) return;
    final kind = '${test['kind'] ?? 'network'}';
    final target = kind == 'dns'
        ? 'DNS query ${test['query'] ?? '?'} from ${test['src'] ?? '?'} '
              '(expected ${test['expectedIp'] ?? 'an address'})'
        : '${test['src'] ?? 'source'} to ${test['dst'] ?? 'destination'}';
    final evidence =
        '${test['evidence'] ?? test['detail'] ?? 'No evidence was recorded.'}';
    _openChat(
      project: intent.projectName,
      prefill:
          'Review this failed live network check and suggest the smallest '
          'safe plan change. Start with these evidence-based checks; treat '
          'them as hypotheses, not conclusions:\n'
          '${NetworkCheckDiagnostics.promptContext(test)}\n\n'
          'Explain the likely cause and the exact change '
          'before asking me to apply it. Do not change the live Packet Tracer '
          'network or start another run automatically.\n\n'
          'Check: $kind, $target\n'
          'Observed: $evidence\n\n'
          'Current plan (credentials omitted): '
          '${jsonEncode(intent.toPlannerJson())}',
    );
  }

  Future<void> Function(NetworkIntent) _bindOpenPlanEditor() {
    // A route that outlives the shell's active project still owns its original
    // plan, not whichever record has since been opened (even with the same name).
    final record = _openRecord;
    final scope = _openIntent?.buildRevision;
    return (draft) async {
      if (!mounted ||
          !identical(_openRecord, record) ||
          _openIntent?.buildRevision != scope) {
        throw const TopologySaveConflict();
      }
      await _savePlanEdit(draft);
    };
  }

  Future<void> _savePlanEdit(
    NetworkIntent intent, {
    bool newProject = false,
  }) async {
    // A blank-canvas save must not parent to whatever plan happens to be
    // open: only lineage-match when the project is the one already open.
    final open = _openRecord;
    final beforeEdit = _openIntent;
    final previous = !newProject && open?.projectName == intent.projectName
        ? open
        : null;
    final memory = context.read<MemoryService>();
    final saved = await PlanVersionService.saveEditedPlan(
      memory: memory,
      intent: intent,
      previous: previous,
    );
    if (!mounted) return;
    // The save is already durable in its original lineage. A project opened
    // while the save was in flight must not get replaced in the current view.
    if (!identical(_openRecord, open) || !identical(_openIntent, beforeEdit)) {
      return;
    }
    setState(() {
      _openIntent = intent;
      _openRecord = saved;
      _openConfig = BuildArtifactService.renderLocal(intent, saved.target);
      _activeProject = intent.projectName;
      _destination = AppDestination.execution;
    });
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text(
          'Plan saved as a new version. Review it before building.',
        ),
      ),
    );
  }

  /// Start from an empty canvas: the Packet Tracer workspace with the
  /// palette armed, no plan required. Saving from there creates the
  /// project's first planned record (see the lineage guard in
  /// [_savePlanEdit]).
  void _openBlankCanvas() {
    _push(
      TopologyPreviewScreen(
        intent: const NetworkIntent(projectName: 'Untitled network'),
        projectStorageId: LocalProjectScope.blankCanvas,
        onIntentSaved: (intent) => _savePlanEdit(intent, newProject: true),
        startInEditMode: true,
      ),
    );
  }

  Future<void> _openSavedBuild(BuildRecord record) async {
    try {
      // Async restore pulls AAA/VPN secrets from the OS keychain so the
      // reopened build carries the same credentials it was saved with.
      final restored = await BuildArtifactService.restoreAsync(record);
      if (!mounted) return;
      setState(() {
        _openRecord = restored.record;
        _openIntent = restored.intent;
        _openConfig = restored.configText;
        _activeProject = restored.intent.projectName;
        _destination = AppDestination.execution;
      });
    } catch (e) {
      final message = e.toString().replaceFirst('FormatException: ', '');
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not open saved project: $message')),
      );
    }
  }

  /// The visible screen, with a short cross-fade so switching destinations
  /// reads as moving between places rather than as the window repainting.
  /// The outgoing screen stays mounted for the length of the fade, so a
  /// half-finished list still paints instead of flashing empty.
  Widget _shellBody(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppTheme.motionFast,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.01),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: _workspaceKnown
          ? KeyedSubtree(key: ValueKey(_destination), child: _screen(context))
          : const Center(
              key: ValueKey('workspace-startup'),
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
    );
  }

  Widget _screen(BuildContext context) {
    switch (_destination) {
      case AppDestination.history:
        return HomeScreen(
          onOpen: _openSavedBuild,
          onBlankCanvas: _openBlankCanvas,
          onOpenFiles: () => _go(AppDestination.files),
          onInspectPkt: () => _go(AppDestination.importPkts),
          onNewBuild: () => _openChat(
            project: _activeProject,
            prefill: 'Describe the network you want to design and build.',
          ),
        );
      case AppDestination.labs:
        return LabsScreen(
          activePlan: _openIntent,
          onUseBrief: (brief, project) =>
              _openChat(project: project, prefill: brief),
        );
      case AppDestination.analyze:
        return AnalyzeScreen(
          initialProject: _activeProject,
          intent: _openIntent,
        );
      case AppDestination.chat:
        final chatEpoch = _chatEpoch;
        return ChatScreen(
          // Conversation identity is not the plan's display title. A committed
          // explicit name must update the header without remounting the chat.
          key: ValueKey('chat-$chatEpoch'),
          initialProject: _chatConversation,
          activeContext: _chatContext,
          onActiveContextChanged: (snapshot) =>
              _onChatContextChanged(snapshot, chatEpoch),
          initialDraft: _chatDraft,
          onOpenSettings: () => _go(AppDestination.settings),
          onOpenProject: (project) => setState(() {
            _activeProject = project.trim().isEmpty
                ? 'default'
                : project.trim();
            _destination = AppDestination.analyze;
          }),
        );
      case AppDestination.memory:
        return const MemoryScreen();
      case AppDestination.settings:
        return const SettingsScreen();
      case AppDestination.files:
        return PktFilesScreen(
          initialProject: _activeProject,
          intent: _openIntent,
          onAnalyze: (project) => setState(() {
            _activeProject = project.trim().isEmpty
                ? 'default'
                : project.trim();
            _destination = AppDestination.analyze;
          }),
        );
      case AppDestination.importPkts:
        return ImportScreen(
          planLoader: () async => _openIntent?.toJson(includeSecrets: false),
          onOpenImportedPlan: _onBuilt,
        );
      case AppDestination.execution:
        if (_openRecord != null && _openIntent != null) {
          return BuildWorkspaceScreen(
            record: _openRecord!,
            intent: _openIntent!,
            configText: _openConfig,
            monitorSidecar: widget.monitorDetailSidecar,
            onIntentChanged: _onOpenIntentChanged,
            onReviewFailure: _reviewVerificationFailure,
            onOpenChat: () => _openChat(project: _activeProject),
            onOpenAnalyze: () => _go(AppDestination.analyze),
          );
        }
        final ar = Localizations.localeOf(context).languageCode == 'ar';
        String say(String en, String localized) => ar ? localized : en;
        return AppEmptyState(
          icon: AppDestination.execution.icon,
          title: say('Start a network plan', 'ابدأ مخطط شبكة'),
          body: say(
            'Describe your network, start with a blank canvas, or open work you already saved.',
            'صِف شبكتك أو ابدأ بلوحة فارغة أو افتح عملاً محفوظاً.',
          ),
          actions: [
            FilledButton.icon(
              onPressed: () => _openChat(project: _activeProject),
              icon: const Icon(Icons.forum_outlined),
              label: Text(say('Plan in chat', 'التخطيط بالمحادثة')),
            ),
            OutlinedButton.icon(
              onPressed: _openBlankCanvas,
              icon: const Icon(Icons.dashboard_customize_outlined),
              label: Text(say('Blank canvas', 'لوحة فارغة')),
            ),
            OutlinedButton.icon(
              onPressed: () => _go(AppDestination.history),
              icon: const Icon(Icons.history),
              label: Text(say('Saved networks', 'الشبكات المحفوظة')),
            ),
            OutlinedButton.icon(
              onPressed: () => _go(AppDestination.importPkts),
              icon: const Icon(Icons.manage_search),
              label: Text(say('Open a .pkt file', 'افتح ملف .pkt')),
            ),
          ],
        );
    }
  }

  ThemeMode _themeMode(SettingsService? settings) =>
      switch (settings?.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// Null for 'system', so the device locale decides - the same shape as
  /// [_themeMode]. The watched settings above rebuild the app when the
  /// language picker changes it, exactly like a theme change.
  Locale? _localeOf(SettingsService? settings) =>
      switch (settings?.localeCode) {
        'en' => const Locale('en'),
        'ar' => const Locale('ar'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    SettingsService? settings;
    try {
      settings = context.watch<SettingsService>();
    } catch (_) {
      settings = _settings;
    }
    return MaterialApp(
      title: 'NetBuilder AI',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode(settings),
      locale: _localeOf(settings),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scaffoldMessengerKey: _messengerKey,
      home: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          // The hub is the app's index: every feature, one keystroke away
          // from whatever screen the user is on. Run control is deliberately
          // NOT bound to a bare key: a global Esc/F9 steals those keys from
          // Packet Tracer and from every text field, and stopping a run
          // belongs to the Stop button the user is looking at.
          const SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _showHub,
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _showHub,
        },
        child: Focus(
          autofocus: true,
          child: Builder(
            builder: (context) {
              // A phone gets real navigation instead of only the hub button.
              final width = MediaQuery.sizeOf(context).width;
              return PopScope(
                // Android back is the most-used control on a phone. From any
                // other destination it returns to the conversation instead of
                // closing the app; Chat is the root, so back there still
                // leaves.
                canPop: _destination == AppDestination.chat,
                onPopInvokedWithResult: (didPop, result) {
                  if (didPop) return;
                  _go(AppDestination.chat);
                },
                child: Scaffold(
                  // ONE header for every screen: the destination's name and what
                  // it is for, the engine's live state, and the feature index. The
                  // toolkit's calculator used to sit here AND on the rail AND in
                  // the drawer - it now has one home (the sidebar), and this bar
                  // shows state instead of repeating navigation.
                  appBar: AppBar(
                    title: _DestinationHeader(destination: _destination),
                    actions: [
                      Builder(
                        builder: (context) {
                          // On a narrow Windows window, the two status pills and
                          // the navigation/settings buttons used to compete for
                          // the same 360 pixels and overflow the app bar. The
                          // status stays available in the feature hub; the two
                          // primary controls remain visible at every width.
                          final compact =
                              MediaQuery.sizeOf(context).width < 560 ||
                              MediaQuery.textScalerOf(context).scale(14) > 18;
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!compact)
                                const Padding(
                                  padding: EdgeInsets.only(right: AppTheme.s8),
                                  child: _AiPill(),
                                ),
                              // Engine state lives in the sidebar/rail dot
                              // (and the hub's engine actions), not as a
                              // second pill competing with Assistant here.
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: AppTheme.s4,
                                ),
                                child: IconButton(
                                  tooltip: l10nOf(
                                    context,
                                  ).appBarSearchActionsTooltip,
                                  icon: const Icon(Icons.grid_view_rounded),
                                  onPressed: _showHub,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                  right: AppTheme.s8,
                                ),
                                child: IconButton(
                                  tooltip: l10nOf(context).destSettingsTitle,
                                  icon: const Icon(Icons.settings_outlined),
                                  onPressed: () => _go(AppDestination.settings),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                  body: Column(
                    children: [
                      if (widget.startup != null)
                        StartupBanner(
                          startup: widget.startup!,
                          onDetails: _storeError == null
                              ? null
                              : () => _showStoreError(_storeError!),
                        ),
                      if (settings?.loaded == true &&
                          settings?.allowsCloud == true &&
                          widget.startup?.value.statusOf('version')?.isReady ==
                              true)
                        const UpdateNotice(),
                      PktBuildJobBanner(onSave: _savePhoneBuildJob),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            // The sidebar on a desktop, a compact rail on a laptop, the
                            // drawer and the hub on a phone. This is how "every screen is
                            // reachable" is visible rather than merely true.
                            final width = constraints.maxWidth;
                            if (width < 700) return _shellBody(context);
                            final expanded = width >= 1240;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (expanded)
                                  AppSidebar(
                                    current: _destination,
                                    onSelect: _go,
                                    onHub: _showHub,
                                    onToolkit: () => _push(
                                      NetworkToolkitScreen(
                                        intent: _openIntent,
                                        onSavePlan: _bindOpenPlanEditor(),
                                      ),
                                    ),
                                    planProject: _openIntent == null
                                        ? ''
                                        : _activeProject,
                                    planSummary: _openIntent == null
                                        ? ''
                                        : '${HumanLanguage.count(_openIntent!.nodes.length, 'device')}, '
                                              '${HumanLanguage.count(_openIntent!.links.length, 'link')}',
                                    planTarget: _openIntent == null
                                        ? ''
                                        : _openRecord?.target ?? '',
                                    onOpenWorkspace: _openIntent == null
                                        ? null
                                        : () => _go(AppDestination.execution),
                                  )
                                else
                                  AppRail(
                                    current: _destination,
                                    onSelect: _go,
                                    onHub: _showHub,
                                    onToolkit: () => _push(
                                      NetworkToolkitScreen(
                                        intent: _openIntent,
                                        onSavePlan: _bindOpenPlanEditor(),
                                      ),
                                    ),
                                  ),
                                // The sidebar and the rail carry their own edge; the
                                // content starts with a clean line instead of a second
                                // divider a pixel away from the first.
                                Expanded(child: _shellBody(context)),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  // Run controls are FLOATING buttons, so they are shown only
                  // on tabs with no bottom composer, and the chat composer's send
                  // button owns the bottom-right corner there. Chat is the screen
                  // the app opens on, so no float is rendered at all: Pause/Stop
                  // live in the chat header and in the sidebar.
                  floatingActionButton: null,
                  // Portrait phones get the bar. Landscape phones (700-1000)
                  // get the compact rail below instead, so navigation never
                  // costs the transcript its height.
                  bottomNavigationBar: width < 700 ? _phoneNav(context) : null,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// The five primary places, fixed. The bar used to append the current
  /// destination as a fifth item, so its meaning rearranged itself under
  /// the user's thumb. Secondary doors (live audit, file screens) belong
  /// to Network/Library and highlight their primary place here.
  Widget _phoneNav(BuildContext context) {
    final items = AppDestination.primary;
    final nav = _destination.navDestination;
    final selected = items.contains(nav) ? items.indexOf(nav) : 0;
    final compactLabels =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(12) > 15;
    return NavigationBar(
      key: const ValueKey('phone-navigation'),
      labelBehavior: compactLabels
          ? NavigationDestinationLabelBehavior.onlyShowSelected
          : NavigationDestinationLabelBehavior.alwaysShow,
      selectedIndex: selected,
      onDestinationSelected: (index) => _go(items[index]),
      destinations: [
        for (final destination in items)
          NavigationDestination(
            tooltip: destination.titleFor(l10nOf(context)),
            icon: Icon(destination.icon),
            selectedIcon: Icon(destination.icon),
            label: destination.shortTitleFor(l10nOf(context)),
          ),
      ],
    );
  }
}

/// The destination's name and promise, in the top bar. The bar used to be
/// just the name; the second line is the sentence a person needs the first
/// time they land on a screen, and it costs one line of height.
class _DestinationHeader extends StatelessWidget {
  final AppDestination destination;

  const _DestinationHeader({required this.destination});

  @override
  Widget build(BuildContext context) {
    // Title only. The one-line promise used to repeat here what most
    // screens say again in their own header - two rows of chrome saying
    // the same thing on every screen.
    return Text(
      destination.titleFor(l10nOf(context)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// The AI's state, in the top bar next to the engine's: is an API key
/// active (and for which provider), is private mode on, or is the built-in
/// planner on its own. One glance answers "will the model answer this?"
/// without opening Settings - which is why the per-answer source lines in
/// the chat were retired: the mode is a property of the app, not of each
/// message, and the app bar is where the app's state lives.
class _AiPill extends StatelessWidget {
  const _AiPill();

  @override
  Widget build(BuildContext context) {
    // The shell renders without providers in widget tests; a missing
    // SettingsService costs the pill, never the screen - the same rule the
    // shell's own nullable settings getter follows.
    final SettingsService settings;
    try {
      settings = context.watch<SettingsService>();
    } catch (_) {
      return const SizedBox.shrink();
    }
    final l = l10nOf(context);
    final (detail, tone, tooltip) = switch ((
      settings.privacyMode,
      settings.canUseCurrentModel,
    )) {
      (PrivacyMode.offlineOnly, _) => (
        l.aiStatusOfflinePrivate,
        AppTone.info,
        settings.aiKeyPresent
            ? l.aiPillPrivatePausedKeyTooltip
            : l.aiPillPrivateOnlyTooltip,
      ),
      (PrivacyMode.localOnly, _) => (
        Localizations.localeOf(context).languageCode == 'ar'
            ? 'محلي فقط'
            : 'Local only',
        AppTone.info,
        Localizations.localeOf(context).languageCode == 'ar'
            ? 'مزودات السحابة متوقفة في هذا الوضع.'
            : 'Cloud providers are blocked in this mode.',
      ),
      (PrivacyMode.cloudAllowed, true) => (
        l.aiStatusOnline,
        AppTone.success,
        l.aiPillOnlineTooltip(
          settings.providerName == 'openai'
              ? 'OpenAI-compatible'
              : 'Google Gemini',
        ),
      ),
      (PrivacyMode.cloudAllowed, false) => (
        l.aiStatusOffline,
        AppTone.neutral,
        l.aiPillOfflineTooltip,
      ),
    };
    return Tooltip(
      message: tooltip,
      child: AppStatusPill(
        key: const ValueKey('shell-assistant-mode'),
        label: l.aiStatusLabel,
        detail: detail,
        tone: tone,
      ),
    );
  }
}
