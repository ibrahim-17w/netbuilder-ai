import '../widgets/gns3_cabling_preview.dart';
import 'dart:convert';
import 'dart:io' show File;

import 'package:file_picker/file_picker.dart';

import 'action_ar.dart';
import 'file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:path_provider/path_provider.dart';

import '../app/destinations.dart';
import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../screens/engine_screen.dart';
import '../screens/network_toolkit_screen.dart';
import '../screens/layout_gallery_screen.dart';
import '../screens/topology_preview_screen.dart';
import '../widgets/app_dialogs.dart';
import '../widgets/packet_tracer_catalog.dart';
import 'adapters/cisco_adapter.dart';
import 'human_language.dart';
import 'adapters/gns3_adapter.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'adapters/terraform_adapter.dart';
import 'autopilot_service.dart';
import 'build_artifact_service.dart';
import 'engine_status.dart';
import 'export_support.dart';
import 'layout_engine.dart';
import 'layout_intent.dart';
import 'topology_draft_store.dart';
import 'memory_service.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'pkt/on_device_pkt_builder.dart';
import 'pkt_build_job_service.dart';
import 'pkt/pkt_export_service.dart';
import 'pkt_handoff_receipt.dart';
import 'planner_suggestions_service.dart';
import 'privacy_search_service.dart';
import 'settings_service.dart';
import 'sidecar_supervisor.dart';
import 'validator_service.dart';

/// What an action is allowed to do: navigate the shell, open a screen, ask
/// the chat a question, and read the plan that is currently open.
///
/// The registry passes this in rather than letting an action reach for a
/// global, so an action is a plain function of what the user has open, and
/// the hub that calls it can be used from a test with a fake host.
class ActionContext {
  final BuildContext context;
  final AppDestination current;

  /// The plan currently open, if any. Actions that need one declare it with
  /// [AppAction.needsPlan] and the hub keeps them disabled instead of letting
  /// them fail.
  final NetworkIntent? intent;
  final BuildRecord? record;

  /// The project/chat name the app is on.
  final String project;

  /// The app's one engine client, so an action talks to the address the user
  /// configured rather than building a client of its own.
  final AutopilotService? autopilot;

  final void Function(AppDestination destination) go;
  final void Function(Widget screen) push;
  final void Function({required String project, String prefill}) openChat;

  /// Persist a chosen drawing style back onto the open plan. Null when the
  /// host cannot do it (a test, a preview) - the caller then just previews.
  final void Function(String style)? applyLayout;

  /// Save an edited topology as a new plan version, retaining the previous
  /// build record so it remains available for comparison and rollback.
  final Future<void> Function(NetworkIntent intent)? savePlanEdit;
  final Future<void> Function(NetworkIntent intent)? saveBlankPlan;

  const ActionContext({
    required this.context,
    required this.current,
    required this.go,
    required this.push,
    required this.openChat,
    this.intent,
    this.record,
    this.project = 'default',
    this.autopilot,
    this.applyLayout,
    this.savePlanEdit,
    this.saveBlankPlan,
  });

  bool get hasPlan => intent != null;

  bool get hasChosenLayout =>
      intent?.notes.any(
        (note) => LayoutRequest.styleFromNote(note).isNotEmpty,
      ) ??
      false;

  /// The drawing style the open plan already has, read from its notes (a
  /// build stamps "layout: <style>"). Falls back to the default.
  String get layoutStyle {
    for (final note in intent?.notes ?? const <String>[]) {
      final style = LayoutRequest.styleFromNote(note);
      if (style.isNotEmpty) return style;
    }
    return 'tree';
  }

  /// The devices the open plan parks to one side, resolved to real names, so
  /// the gallery's grouped tile draws the picture the build would actually
  /// produce instead of a grouped tree with nothing in it.
  List<String> get layoutSide {
    final plan = intent;
    if (plan == null) return const <String>[];
    for (final note in plan.notes) {
      if (LayoutRequest.styleFromNote(note) != 'grouped') continue;
      return resolveSideNames(
        plan,
        kinds: LayoutRequest.sideKindsFromNote(note),
        names: LayoutRequest.sideNamesFromNote(note),
      );
    }
    return const <String>[];
  }

  /// Every group the open plan sends to an edge, so the gallery shows the same
  /// arrangement the next build will use.
  List<LayoutZone> get layoutZones {
    final plan = intent;
    if (plan == null) return const <LayoutZone>[];
    for (final note in plan.notes) {
      if (LayoutRequest.styleFromNote(note) != 'grouped') continue;
      final recorded = LayoutRequest.zonesFromNote(note);
      if (recorded.isEmpty) continue;
      return <LayoutZone>[
        for (final zone in recorded)
          LayoutZone(
            resolveSideNames(plan, kinds: zone.kinds, names: zone.names),
            edge: zone.edge,
          ),
      ].where((z) => z.side.isNotEmpty).toList();
    }
    final single = layoutSide;
    return single.isEmpty
        ? const <LayoutZone>[]
        : <LayoutZone>[LayoutZone(single, edge: 'left')];
  }

  /// The engine client, never null: the one the shell passed in, else the
  /// app-scoped one, else a client bound to the settings in reach.
  AutopilotService get engine => autopilot ?? AutopilotService.of(context);

  MemoryService? get memory {
    try {
      return context.read<MemoryService>();
    } catch (_) {
      return null;
    }
  }

  SettingsService? get settings {
    try {
      return context.read<SettingsService>();
    } catch (_) {
      return null;
    }
  }

  void toast(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}

/// One capability, as a button.
class AppAction {
  final String id;
  final String label;
  final String description;
  final IconData icon;
  final String group;

  /// The destination this action opens, when it is a navigation entry. The
  /// action hub uses it to show the destination description in the app's
  /// current language instead of the English [description].
  final AppDestination? destination;

  /// Extra words a search should match, beyond the label and description.
  final List<String> keywords;

  /// Disabled (with a reason) until a plan is open.
  final bool needsPlan;

  /// Changes something outside the app - typed into Packet Tracer, run on
  /// real devices, saved to disk. Marked in the UI, never run silently.
  final bool touchesDevices;

  /// Whether this action has a real phone implementation. The hub hides
  /// desktop-engine controls on Android instead of letting them fail there.
  final bool phoneAvailable;

  final Future<void> Function(ActionContext context) run;

  const AppAction({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
    required this.group,
    required this.run,
    this.destination,
    this.keywords = const [],
    this.needsPlan = false,
    this.touchesDevices = false,
    this.phoneAvailable = true,
  });

  bool matches(String query) {
    final q = normalizeActionSearch(query.trim());
    if (q.isEmpty) return true;
    final haystack = normalizeActionSearch(
      '$label $description ${keywords.join(' ')} $group ${arabicActions[id] ?? ''} ${arabicActionDetails[id] ?? ''} ${arabicActions[group] ?? ''}',
    );
    // Every word in the query has to appear somewhere, so "pkt fix" doesn't
    // match something that only says "fix".
    return q.split(RegExp(r'\s+')).every(haystack.contains);
  }
}

/// Every feature in the app, declared once, with the button that reaches it.
///
/// This exists because the app had features with no way in: the memory
/// screen, the .pkt file screen, the saved-network history, the Terraform
/// adapter and the whole subnet/gateway library were implemented, tested and
/// then never shown to anyone. A feature without a button is not a feature.
///
/// Keeping the list declarative also means it can be *checked*: a test walks
/// every entry and asserts it has a unique id, a group and a runner, and the
/// hub renders all of them as buttons. Adding a capability to the app is now
/// one entry here plus the code behind it, and forgetting the entry is a test
/// failure instead of a silent dead end.
class CapabilityRegistry {
  const CapabilityRegistry._();

  static const String planGroup = 'Plan a network';
  static const String toolsGroup = 'Network tools';
  static const String analyzeGroup = 'Analyze and repair';
  static const String pktGroup = 'Packet Tracer';
  static const String exportGroup = 'Exports';
  static const String chatGroup = 'Chat';
  static const String memoryGroup = 'Memory and learning';
  static const String systemGroup = 'Settings and system';

  static const List<String> groupOrder = [
    planGroup,
    toolsGroup,
    analyzeGroup,
    pktGroup,
    exportGroup,
    chatGroup,
    memoryGroup,
    systemGroup,
  ];

  static List<AppAction> get all => _all;

  static List<AppAction> inGroup(String group) => [
    for (final action in _all)
      if (action.group == group) action,
  ];

  static List<AppAction> search(String query) => [
    for (final action in _all)
      if (action.matches(query)) action,
  ];

  /// True when [destination] has at least one button that reaches it. The
  /// shell asserts this while it builds the hub, which is how "every screen
  /// is reachable" stops being a promise and becomes a property.
  static bool reaches(AppDestination destination) => _all.any(
    (action) => action.keywords.contains('destination:${destination.name}'),
  );

  // --- helpers the entries share ------------------------------------------

  static String _pretty(Object? value) {
    if (value == null) return '';
    if (value is String) return value;
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return value.toString();
    }
  }

  /// A read-only call to the sidecar (or a local service) rendered as a
  /// result dialog. The failure text is shown verbatim.
  ///
  /// The probe receives the app's engine client rather than making one, so it
  /// is called against whatever address the user configured.
  static AppAction _probe({
    required String id,
    required String label,
    required String description,
    required IconData icon,
    required String group,
    required Future<({String title, String text})> Function(
      AutopilotService engine,
    )
    probe,
    List<String> keywords = const [],
    bool needsPlan = false,
    bool touchesDevices = false,
    bool phoneAvailable = false,
  }) => AppAction(
    id: id,
    label: label,
    description: description,
    icon: icon,
    group: group,
    keywords: keywords,
    needsPlan: needsPlan,
    touchesDevices: touchesDevices,
    phoneAvailable: phoneAvailable,
    run: (context) async {
      final result = await runWithFeedback<({String title, String text})>(
        context.context,
        busyLabel: '$label...',
        action: () => probe(context.engine),
      );
      if (result == null || !context.context.mounted) return;
      await showArtifactDialog(
        context.context,
        title: result.title,
        subtitle: description,
        text: result.text,
      );
    },
  );

  /// Open the toolkit on a named section.
  static AppAction _toolkitSection({
    required String id,
    required String label,
    required ToolkitSection section,
    List<String> keywords = const [],
  }) => AppAction(
    id: id,
    label: label,
    description: section.blurb,
    icon: section.icon,
    group: toolsGroup,
    keywords: keywords,
    run: (context) => Future.sync(
      () => context.push(
        NetworkToolkitScreen(initialSection: section, intent: context.intent),
      ),
    ),
  );

  static List<String> _destinations(AppDestination destination) => [
    'destination:${destination.name}',
  ];

  static AppAction _go({
    required String id,
    required String label,
    required AppDestination destination,
    IconData? icon,
    String description = '',
    bool needsPlan = false,
    bool phoneAvailable = true,
    List<String> keywords = const [],
  }) => AppAction(
    id: id,
    label: label,
    description: description.isEmpty ? destination.description : description,
    icon: icon ?? destination.icon,
    group: planGroup,
    destination: destination,
    needsPlan: needsPlan,
    phoneAvailable: phoneAvailable,
    keywords: [..._destinations(destination), ...keywords],
    run: (context) => Future.sync(() => context.go(destination)),
  );

  /// Pick one file, remembering the last folder the user was in.
  static Future<String?> _pickPkt() async {
    final picked = await FileDialogs.instance.pickFile(
      dialogTitle: 'Choose a .pkt file',
      type: FileType.any,
    );
    final path = picked?.path;
    return path == null || path.trim().isEmpty ? null : path;
  }

  static String _filesLocked(NetworkIntent? intent) => intent == null
      ? 'no plan is open'
      : '${intent.nodes.length} devices, ${intent.links.length} links';

  /// The file summary plus the target's support notes, so an export says
  /// what is automatic and what stays manual before it is used anywhere.
  static String _withSupportNotes(
    String base,
    NetworkIntent? intent,
    String target,
  ) {
    if (intent == null) return base;
    final notes = ExportSupport.notesFor(intent, target).take(4).toList();
    if (notes.isEmpty) return base;
    return '$base\n\nSupport notes:\n${notes.map((n) => '• $n').join('\n')}';
  }

  /// Build and export the current plan without a Python sidecar. This is the
  /// phone implementation of the Packet Tracer build action; it uses the
  /// saved layout note so the exported file follows the chosen design.
  static Future<void> _buildPktOnPhone(
    ActionContext context,
    NetworkIntent intent,
  ) async {
    if (!context.hasChosenLayout) {
      final picked = await LayoutGalleryScreen.show(
        context.context,
        intent: intent,
        currentStyle: context.layoutStyle,
        side: context.layoutSide,
        zones: context.layoutZones,
      );
      if (picked != null && context.context.mounted) {
        context.applyLayout?.call(picked);
      }
      return;
    }
    final issues = ValidatorService.validate(
      intent,
      target: context.settings?.defaultTarget ?? 'packet-tracer',
    );
    final errors = issues.where((issue) => issue.severity == 'error').toList();
    if (errors.isNotEmpty) {
      await showLinesDialog(
        context.context,
        title: 'Fix these plan errors first',
        subtitle:
            '${intent.nodes.length} devices, ${intent.links.length} links',
        icon: Icons.error_outline,
        warn: true,
        lines: [for (final issue in errors) issue.message],
      );
      return;
    }

    final layout = PacketTracerAdapter.intentLayoutFromNotes(intent);
    final plan = PacketTracerAdapter.autopilotPlan(intent, layout: layout);
    final jobs = PktBuildJobService.instance;
    final build = jobs.start(
      project: intent.projectName,
      sourceRecordId: context.record?.id,
      planRevision: intent.revision,
      planJson: jsonEncode(intent.toPlannerJson()),
      build: (reportProgress) async {
        final appDir = await getApplicationDocumentsDirectory();
        final outputDir = OnDevicePktBuilder.outDirIn(appDir);
        final taken = <String>{};
        if (outputDir.existsSync()) {
          for (final entry in outputDir.listSync(followLinks: false)) {
            if (entry is File) {
              taken.add(entry.uri.pathSegments.last.toLowerCase());
            }
          }
        }
        final filename = BuildArtifactService.networkFileName(
          plan: intent,
          taken: taken,
        );
        return OnDevicePktBuilder.buildFromPlan(
          plan: plan,
          appDir: getApplicationDocumentsDirectory,
          filename: filename,
          project: intent.projectName,
          onProgress: reportProgress,
          isCancelled: () => jobs.cancelRequested,
        );
      },
    );
    final jobId = jobs.currentJobId;
    final built = await build;
    if (built == null || !context.context.mounted) return;

    final reviewed = jobs.history.where((e) => e.id == jobId).firstOrNull;
    final snapshot = await pktReadReviewedSnapshot(
      built.file,
      reviewed?.artifactHash ?? '',
    );
    if (!context.context.mounted) return;
    if (snapshot == null || jobs.currentJobId != jobId) {
      await showLinesDialog(
        context.context,
        title: 'Review the .pkt again',
        subtitle: 'The reviewed build snapshot is no longer available.',
        icon: Icons.warning_amber,
        warn: true,
        lines: const ['Nothing was saved.'],
      );
      return;
    }
    final saved = await PktExportService.saveToChosenFolder(
      built.file,
      suggestedName: built.file.uri.pathSegments.last,
      exactSnapshot: snapshot,
    );
    if (!context.context.mounted) return;
    final savedOk = !saved.failed && !saved.cancelled && saved.path.isNotEmpty;
    if (savedOk && jobId != null) jobs.markHistoryItemSaved(jobId, saved.path);

    final report = built.report ?? const <String, dynamic>{};
    final reportLayout = report['layout'];
    final layoutName = reportLayout is Map ? reportLayout['style'] : null;
    final warnings = (report['warnings'] as List? ?? const [])
        .map((warning) => warning.toString())
        .toList();
    await showArtifactDialog(
      context.context,
      title: savedOk ? 'The .pkt is saved' : 'The .pkt was not copied',
      subtitle: saved.message,
      text: [
        'Built on this phone using the bundled Packet Tracer device library.',
        'Devices: ${report['deviceCount'] ?? intent.nodes.length}',
        'Cables: ${report['linkCount'] ?? intent.links.length}',
        'Layout: ${layoutName ?? layout['style'] ?? 'saved design'}',
        if (savedOk) 'Saved file: ${saved.path}',
        if (savedOk && !saved.readBackVerified)
          'The destination could not be independently read back.',
        if (!savedOk)
          'The build is still in app storage at ${built.file.path}. '
              'Choose a save location next time to make it visible in Files.',
        if (warnings.isNotEmpty) '',
        if (warnings.isNotEmpty) 'Warnings:',
        ...warnings.map((warning) => '- $warning'),
      ].join('\n'),
    );
  }

  // --- the capabilities ---------------------------------------------------

  static final List<AppAction> _all = [
    // Chat is the one place to describe, design, and build a network.
    AppAction(
      id: 'plan.new',
      label: 'Plan a network in chat',
      description:
          'Describe the network in plain words. Chat creates the design, asks you to choose it, then builds the .pkt.',
      icon: Icons.add_circle_outline,
      group: planGroup,
      keywords: ['create', 'design', 'build', 'start', 'network'],
      run: (context) async {
        context.openChat(
          project: context.project,
          prefill: 'Describe the network you want to design and build.',
        );
      },
    ),
    _go(
      id: 'labs.open',
      label: 'Guided practice labs',
      destination: AppDestination.labs,
      description:
          'Practice VLANs and DHCP, DNS and web services, OSPF, and secure device management with checks against the generated configuration.',
      keywords: ['practice', 'labs', 'training', 'exercise', 'learn'],
    ),
    _go(
      id: 'plan.review',
      label: 'Review the current plan',
      destination: AppDestination.analyze,
      description:
          'What was understood, what was assumed, what the checks say, and '
          'what is worth fixing before anything is touched.',
      phoneAvailable: false,
      keywords: ['audit', 'review', 'inspect', 'live'],
    ),
    _go(
      id: 'plan.execute',
      label: 'Open the build workspace',
      destination: AppDestination.execution,
      needsPlan: true,
      phoneAvailable: false,
      description:
          'Run the plan, approve each typed command, and prove the result on '
          'screen.',
      keywords: ['run', 'execute', 'autopilot', 'workspace'],
    ),
    AppAction(
      id: 'analyze.drift',
      label: 'Diagnose & Fix',
      description:
          'Compare a running configuration with the current plan and review IOS corrections.',
      icon: Icons.troubleshoot,
      group: analyzeGroup,
      needsPlan: true,
      keywords: [
        'running-config',
        'config drift',
        'troubleshoot',
        'حل مشاكل الشبكة',
        'فحص الاعدادات',
      ],
      run: (context) => Future.sync(
        () => context.push(
          TopologyPreviewScreen(
            intent: context.intent!,
            projectStorageId: LocalProjectScope.record(context.record),
            artifactTarget: context.record?.target,
            diagnose: true,
            onIntentSaved: context.savePlanEdit,
          ),
        ),
      ),
    ),
    AppAction(
      id: 'plan.topology',
      label: 'Preview the topology',
      description:
          'See the plan as a diagram before building it: layered devices, '
          'VLAN colors, drag to rearrange - the arrangement is saved with '
          'the plan.',
      icon: Icons.hub_outlined,
      group: planGroup,
      needsPlan: true,
      keywords: ['topology', 'diagram', 'preview', 'map', 'graph', 'draw'],
      run: (context) => Future.sync(
        () => context.push(
          TopologyPreviewScreen(
            intent: context.intent!,
            projectStorageId: LocalProjectScope.record(context.record),
            artifactTarget: context.record?.target,
            onIntentSaved: context.savePlanEdit,
          ),
        ),
      ),
    ),
    AppAction(
      id: 'plan.blankCanvas',
      label: 'Start from a blank canvas',
      description:
          'Open an empty topology workspace and place devices from the '
          'palette - or ask in chat to finish it for you.',
      icon: Icons.dashboard_customize_outlined,
      group: planGroup,
      keywords: ['blank', 'canvas', 'scratch', 'palette', 'draw', 'topology'],
      run: (context) => Future.sync(
        () => context.push(
          TopologyPreviewScreen(
            intent: const NetworkIntent(projectName: 'Untitled network'),
            projectStorageId: LocalProjectScope.blankCanvas,
            onIntentSaved: context.saveBlankPlan ?? context.savePlanEdit,
            startInEditMode: true,
          ),
        ),
      ),
    ),
    AppAction(
      id: 'plan.layouts',
      label: 'Choose a layout',
      description:
          'See every drawing the engine can make - site trees, wide, compact, '
          'straight rows - side by side, and pick one before building. The '
          'build uses exactly the drawing you choose.',
      icon: Icons.grid_view_outlined,
      group: planGroup,
      needsPlan: true,
      keywords: [
        'layout',
        'arrange',
        'draw',
        'style',
        'compare',
        'preview',
        'tree',
        'rows',
        'compact',
        'wide',
      ],
      run: (context) async {
        final chosen = await LayoutGalleryScreen.show(
          context.context,
          intent: context.intent!,
          currentStyle: context.layoutStyle,
          side: context.layoutSide,
          zones: context.layoutZones,
        );
        if (chosen == null) return;
        context.applyLayout?.call(chosen);
      },
    ),
    _go(
      id: 'plan.history',
      label: 'Saved networks',
      destination: AppDestination.history,
      description: 'Every network this app has built, with its outcome.',
      keywords: ['history', 'projects', 'recent', 'open'],
    ),
    _go(
      id: 'plan.files',
      label: 'Packet Tracer files',
      destination: AppDestination.files,
      description: 'Open, verify, back up and report on .pkt saves.',
      phoneAvailable: false,
      keywords: ['pkt', 'save', 'open', 'backup', 'file'],
    ),
    AppAction(
      id: 'plan.validate',
      label: 'Check the plan for errors',
      description:
          'Runs the same validator a build runs: addressing, sizes, cabling '
          'and target limits.',
      icon: Icons.fact_check_outlined,
      group: planGroup,
      needsPlan: true,
      keywords: ['validate', 'check', 'errors', 'lint'],
      run: (context) async {
        final intent = context.intent!;
        final issues = ValidatorService.validate(
          intent,
          target: context.settings?.defaultTarget ?? 'packet-tracer',
        );
        if (!context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: issues.isEmpty
              ? 'The plan is clean'
              : HumanLanguage.count(issues.length, 'finding'),
          subtitle: '${intent.projectName} - ${_filesLocked(intent)}',
          icon: Icons.fact_check_outlined,
          warn: issues.any((i) => i.severity == 'error'),
          lines: [
            for (final issue in issues)
              HumanLanguage.finding(issue.severity, issue.message),
          ],
        );
      },
    ),
    AppAction(
      id: 'plan.suggestions',
      label: 'What to improve in the plan',
      description:
          'The planner\'s own advice: redundancy, naming, services that are '
          'missing for what was asked.',
      icon: Icons.tips_and_updates_outlined,
      group: planGroup,
      needsPlan: true,
      keywords: ['suggestions', 'improve', 'advice', 'best practice'],
      run: (context) async {
        final intent = context.intent!;
        final suggestions = PlannerSuggestionsService.forIntent(
          intent,
          target: context.settings?.defaultTarget ?? 'packet-tracer',
        );
        if (!context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: suggestions.isEmpty
              ? 'Nothing to add'
              : '${suggestions.length} suggestion(s)',
          subtitle: intent.projectName,
          icon: Icons.tips_and_updates_outlined,
          lines: suggestions,
        );
      },
    ),

    // ---- Network tools ----
    AppAction(
      id: 'tools.open',
      label: 'Open the network toolkit',
      description:
          'The engineering console: subnet maths, VLSM, summarization, ACL '
          'masks, diagnostics, exports.',
      icon: Icons.calculate_outlined,
      group: toolsGroup,
      keywords: ['toolkit', 'console', 'tools'],
      run: (context) => Future.sync(
        () => context.push(NetworkToolkitScreen(intent: context.intent)),
      ),
    ),
    _toolkitSection(
      id: 'tools.subnet',
      label: 'Subnet calculator',
      section: ToolkitSection.subnet,
      keywords: ['subnet', 'mask', 'broadcast', 'wildcard', 'cidr', 'hosts'],
    ),
    _toolkitSection(
      id: 'tools.ipv6',
      label: 'IPv6 inspector',
      section: ToolkitSection.ipv6,
      keywords: [
        'ipv6',
        'eui-64',
        'eui64',
        'solicited-node',
        'link-local',
        'slaac',
        'prefix',
      ],
    ),
    _toolkitSection(
      id: 'tools.vlsm',
      label: 'VLSM and subnet splitting',
      section: ToolkitSection.vlsm,
      keywords: ['vlsm', 'allocate', 'split', 'subnets', 'sizing'],
    ),
    _toolkitSection(
      id: 'tools.summarize',
      label: 'Summarization and ranges',
      section: ToolkitSection.summarize,
      keywords: [
        'summarize',
        'aggregate',
        'supernet',
        'summary route',
        'range',
      ],
    ),
    _toolkitSection(
      id: 'tools.addressing',
      label: 'Address plan checks',
      section: ToolkitSection.addressing,
      keywords: ['duplicate', 'overlap', 'addressing', 'ip conflict'],
    ),
    _toolkitSection(
      id: 'tools.acl',
      label: 'ACL and mask helper',
      section: ToolkitSection.acl,
      keywords: [
        'acl',
        'wildcard',
        'inverse mask',
        'access list',
        'reverse dns',
      ],
    ),
    _toolkitSection(
      id: 'tools.diagnostics',
      label: 'Live diagnostics: DNS, ports, HTTP, ping',
      section: ToolkitSection.diagnostics,
      keywords: ['ping', 'dns', 'port', 'scan', 'http', 'traceroute', 'probe'],
    ),
    _toolkitSection(
      id: 'tools.local',
      label: 'This machine: interfaces, ARP, routes',
      section: ToolkitSection.local,
      keywords: ['interfaces', 'arp', 'route table', 'netstat', 'mac'],
    ),
    AppAction(
      id: 'tools.duplicates',
      label: 'Find duplicate addresses in the plan',
      description:
          'Any address used twice on the same segment is a real fault, and '
          'this names both devices that claim it.',
      icon: Icons.rule_folder_outlined,
      group: toolsGroup,
      needsPlan: true,
      keywords: ['duplicate', 'conflict', 'clone', 'same ip'],
      run: (context) async {
        final intent = context.intent!;
        final duplicates = NetworkTools.duplicateAddresses([
          for (final a in intent.addressing)
            {'node': a.node, 'iface': a.iface, 'ipCidr': a.ipCidr},
        ]);
        if (!context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: duplicates.isEmpty
              ? 'No duplicate addresses'
              : HumanLanguage.count(duplicates.length, 'duplicate address'),
          subtitle: intent.projectName,
          icon: Icons.rule_folder_outlined,
          warn: duplicates.isNotEmpty,
          lines: [
            for (final d in duplicates)
              '${d['address']} is claimed by ${(d['usedBy'] as List).join(' and ')}',
          ],
        );
      },
    ),
    AppAction(
      id: 'tools.overlaps',
      label: 'Check the subnets for overlaps',
      description:
          'Overlapping subnets on different links are a routing fault waiting '
          'to happen.',
      icon: Icons.layers_outlined,
      group: toolsGroup,
      needsPlan: true,
      keywords: ['overlap', 'conflict', 'subnet', 'collision'],
      run: (context) async {
        final intent = context.intent!;
        // A set literal, so two interfaces in the same subnet are compared
        // against each other only once.
        final cidrs = <String>{
          for (final a in intent.addressing)
            if (a.ipCidr.contains('/')) a.ipCidr,
        }.toList();
        final pairs = NetworkMath.overlappingPairs(cidrs);
        if (!context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: pairs.isEmpty
              ? 'No overlapping subnets'
              : '${pairs.length} overlapping pair(s)',
          subtitle:
              'Checked ${cidrs.length} distinct subnets in '
              '${intent.projectName}',
          icon: Icons.layers_outlined,
          warn: pairs.isNotEmpty,
          lines: [
            for (final pair in pairs)
              '${pair.$1} and ${pair.$2} share addresses '
                  '(${NetworkMath.coveringPrefix(pair.$1, pair.$2) ?? '?'})',
          ],
        );
      },
    ),

    // ---- Analyze and repair ----
    _go(
      id: 'analyze.live',
      label: 'Audit a live lab',
      destination: AppDestination.analyze,
      description:
          'Read the devices that are on the screen now, list the faults and '
          'apply the fixes you approve.',
      phoneAvailable: false,
      keywords: ['audit', 'scan', 'fault', 'repair', 'diagnose'],
    ),
    AppAction(
      id: 'analyze.pkt',
      label: 'Audit a saved .pkt offline',
      description:
          'The sidecar reads the file directly - no Packet Tracer, no window, '
          'no clicks - and reports what is wrong inside it.',
      icon: Icons.plagiarism_outlined,
      group: analyzeGroup,
      phoneAvailable: false,
      keywords: ['audit', 'pkt', 'offline', 'fault', 'check file'],
      run: (context) async {
        final path = await _pickPkt();
        if (path == null || !context.context.mounted) return;
        final report = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Auditing $path...',
          action: () => context.engine.pktAudit(path, project: context.project),
        );
        if (report == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'Offline audit',
          subtitle: path,
          text: _pretty(report),
        );
      },
    ),
    AppAction(
      id: 'analyze.verify',
      label: 'Verify a build',
      description:
          'Checks gateway and service reachability and resolves configured DNS '
          'records in Packet Tracer, then lists DHCP, web, authentication, and '
          'security checks for manual confirmation with clear pass/fail evidence.',
      icon: Icons.fact_check_outlined,
      group: analyzeGroup,
      phoneAvailable: false,
      needsPlan: true,
      keywords: ['verify', 'test', 'ping', 'evidence', 'proof', 'works'],
      run: (context) async {
        final intent = context.intent;
        final baseCtx = context.context;
        if (intent == null || !baseCtx.mounted) return;
        final svc = context.engine;
        if (!await svc.healthy) {
          if (!baseCtx.mounted) return;
          await showArtifactDialog(
            baseCtx,
            title: 'Sidecar not running',
            text: svc.hint,
          );
          return;
        }
        if (!baseCtx.mounted) return;
        final plan = PacketTracerAdapter.autopilotPlan(intent);
        final report =
            // ignore: use_build_context_synchronously - baseCtx is captured
            // before the await and re-checked with .mounted after it.
            await runWithFeedback<Map<String, dynamic>?>(
              baseCtx,
              busyLabel: 'Checking reachability and DNS in Packet Tracer...',
              action: () async {
                await svc.verifyRun(plan);
                Map<String, dynamic>? rep;
                for (var i = 0; i < 150; i++) {
                  await Future<void>.delayed(const Duration(seconds: 4));
                  rep = await svc.verifyReport();
                  if (rep != null &&
                      ((rep['total'] ?? 0) > 0 || rep['error'] != null)) {
                    break;
                  }
                }
                return rep;
              },
            );
        if (report == null || !baseCtx.mounted) return;
        await showArtifactDialog(
          baseCtx,
          title: 'Verification',
          subtitle: report['summary']?.toString() ?? '',
          text: (report['tests'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (t) =>
                    '${(t['status'] ?? '').toString().toUpperCase()}'
                    '  ${t['src']} -> ${t['dst']}'
                    '  ${t['detail'] ?? ''}',
              )
              .join('\n'),
        );
      },
    ),
    AppAction(
      id: 'analyze.dryrun',
      label: 'Dry-run the plan (no PT)',
      description:
          'Walks the current plan against Packet Tracer constraints offline: '
          'what gets placed, cabled, typed and IP-configured, plus warnings '
          'for dead transits and incomplete configs - before anything runs.',
      icon: Icons.slow_motion_video_outlined,
      group: analyzeGroup,
      phoneAvailable: false,
      needsPlan: true,
      keywords: [
        'dry run',
        'dry-run',
        'preview',
        'simulate',
        'rehearse',
        'what if',
      ],
      run: (context) async {
        final intent = context.intent;
        final baseCtx = context.context;
        if (intent == null || !baseCtx.mounted) return;
        final svc = context.engine;
        if (!await svc.healthy) {
          if (!baseCtx.mounted) return;
          await showArtifactDialog(
            baseCtx,
            title: 'Sidecar not running',
            text: svc.hint,
          );
          return;
        }
        if (!baseCtx.mounted) return;
        final plan = PacketTracerAdapter.autopilotPlan(intent);
        final report = await runWithFeedback<Map<String, dynamic>?>(
          baseCtx,
          busyLabel: 'Walking the plan...',
          action: () => svc.dryRun(plan),
        );
        if (report == null || !baseCtx.mounted) return;
        final summary = report['summary'] as Map? ?? const {};
        final warnings = (report['warnings'] as List? ?? const [])
            .whereType<String>()
            .toList();
        await showArtifactDialog(
          baseCtx,
          title: 'Dry run',
          subtitle:
              '${summary['devices'] ?? 0} devices, '
              '${summary['links'] ?? 0} links, '
              '${summary['cliDevices'] ?? 0} CLI, '
              '${summary['ipConfigured'] ?? 0} IP-configured, '
              '${HumanLanguage.count(warnings.length, 'warning')}',
          text: [
            if (warnings.isNotEmpty) ...[
              'WARNINGS:',
              ...warnings.map((w) => ' ! $w'),
              '',
            ],
            'ACTIONS:',
            ...(report['actions'] as List? ?? const []).whereType<Map>().map(
              (a) =>
                  ' ${(a['device'] ?? '')}: ${(a['action'] ?? '')}'
                  '${a['detail'] != null ? ' - ${a['detail']}' : ''}',
            ),
          ].join('\n'),
        );
      },
    ),
    AppAction(
      id: 'analyze.blockers',
      label: 'What is blocking builds',
      description:
          'Failures the engine has seen often enough to treat as known '
          'blockers for this project.',
      icon: Icons.block_outlined,
      group: analyzeGroup,
      phoneAvailable: false,
      keywords: ['blocker', 'stuck', 'failure', 'known issue'],
      run: (context) async {
        final lines = await runWithFeedback<List<String>>(
          context.context,
          busyLabel: 'Reading the failure journal...',
          action: () => context.engine.blockerLines(project: context.project),
        );
        if (lines == null || !context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: lines.isEmpty
              ? 'Nothing is blocking this project'
              : '${lines.length} known blocker(s)',
          subtitle: 'Project ${context.project}',
          icon: Icons.block_outlined,
          warn: lines.isNotEmpty,
          lines: lines,
        );
      },
    ),
    AppAction(
      id: 'analyze.unsupported',
      label: 'What the engine cannot do',
      description:
          'Operations the engine has proven unsupported, so the planner stops '
          'promising them.',
      icon: Icons.not_interested,
      group: analyzeGroup,
      phoneAvailable: false,
      keywords: ['unsupported', 'limits', 'cannot', 'capability'],
      run: (context) async {
        final lines = await runWithFeedback<List<String>>(
          context.context,
          busyLabel: 'Reading proven limits...',
          action: () => context.engine.provenUnsupported(),
        );
        if (lines == null || !context.context.mounted) return;
        await showLinesDialog(
          context.context,
          title: lines.isEmpty
              ? 'No proven limits recorded'
              : '${lines.length} proven limitation(s)',
          icon: Icons.not_interested,
          lines: lines,
        );
      },
    ),
    _go(
      id: 'analyze.corrections',
      label: 'Corrections and learned rules',
      destination: AppDestination.memory,
      description:
          'Every correction the app has been taught, the rules it distilled, '
          'and the failure journal behind them.',
      keywords: ['corrections', 'rules', 'teach', 'revert', 'learn'],
    ),
    _go(
      id: 'import.inspect',
      label: 'Open & inspect .pkt files',
      destination: AppDestination.importPkts,
      description:
          'Audit any saved .pkt for faults, diff two saves to see what '
          'changed, or grade one against the open plan.',
      keywords: [
        'import',
        'audit',
        'diff',
        'grade',
        'inspect',
        'open',
        'reverse',
      ],
    ),

    // ---- Packet Tracer ----
    AppAction(
      id: 'pt.chooseLayout',
      label: 'Choose network design',
      description:
          'Preview the available network drawings and choose the layout used '
          'by the next build on Android or Windows.',
      icon: Icons.dashboard_customize_outlined,
      group: pktGroup,
      needsPlan: true,
      phoneAvailable: true,
      keywords: ['design', 'layout', 'drawing', 'topology', 'pkt', 'build'],
      run: (context) async {
        final intent = context.intent;
        if (intent == null) return;
        final picked = await LayoutGalleryScreen.show(
          context.context,
          intent: intent,
          currentStyle: context.layoutStyle,
          side: context.layoutSide,
          zones: context.layoutZones,
        );
        if (picked != null && context.context.mounted) {
          context.applyLayout?.call(picked);
        }
      },
    ),
    AppAction(
      id: 'pt.generate',
      label: 'Build a .pkt from the plan',
      description:
          'Compiles the open plan into a Packet Tracer save file with no '
          'Packet Tracer and no GUI run.',
      icon: Icons.build_circle_outlined,
      group: pktGroup,
      needsPlan: true,
      touchesDevices: true,
      keywords: ['pkt', 'generate', 'build file', 'offline', 'create save'],
      run: (context) async {
        final intent = context.intent!;
        if (!context.hasChosenLayout) {
          final picked = await LayoutGalleryScreen.show(
            context.context,
            intent: intent,
            currentStyle: context.layoutStyle,
            side: context.layoutSide,
            zones: context.layoutZones,
          );
          if (picked != null && context.context.mounted) {
            context.applyLayout?.call(picked);
          }
          return;
        }
        if (SettingsService.isMobile) {
          await _buildPktOnPhone(context, intent);
          return;
        }
        final plan = PacketTracerAdapter.autopilotPlan(
          intent,
          layout: PacketTracerAdapter.intentLayoutFromNotes(intent),
        );
        final report = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Compiling ${intent.projectName}.pkt...',
          action: () => context.engine.pktGenerate(
            plan,
            project: intent.projectName,
            replace: true,
          ),
        );
        if (report == null || !context.context.mounted) return;
        PktBuildJobService.instance.recordGeneratedFile(
          project: intent.projectName,
          filePath: '${report['path'] ?? ''}',
          deviceCount: (report['deviceCount'] as num?)?.toInt() ?? 0,
          linkCount: (report['linkCount'] as num?)?.toInt() ?? 0,
          sourceRecordId: context.record?.id,
          planRevision: intent.revision,
          planJson: jsonEncode(intent.toPlannerJson()),
        );
        await showArtifactDialog(
          context.context,
          title: 'Generated .pkt',
          subtitle: 'Project ${intent.projectName}',
          text: _pretty(report),
        );
      },
    ),
    AppAction(
      id: 'pt.saveVerified',
      label: 'Save the live topology as a verified .pkt',
      description:
          'Saves what is on the Packet Tracer screen now, with a companion '
          'manifest and a reopened proof that it loads.',
      icon: Icons.save_outlined,
      group: pktGroup,
      phoneAvailable: false,
      touchesDevices: true,
      keywords: ['save', 'pkt', 'verified', 'manifest', 'backup'],
      run: (context) async {
        final confirmed = await confirmAction(
          context.context,
          title: 'Save the live topology?',
          body:
              'The engine will save the topology Packet Tracer is showing '
              'into a .pkt in your output folder, alongside a companion '
              'manifest, and reopen it to prove it loads.',
          icon: Icons.save_outlined,
          confirmLabel: 'Save it',
        );
        if (!confirmed || !context.context.mounted) return;
        final result = await runWithFeedback<String>(
          context.context,
          busyLabel: 'Saving the live topology...',
          action: () => context.engine.pktSaveVerified(
            project: context.project,
            outDir: context.settings?.outputDir ?? '',
            force: true,
            reopen: true,
          ),
        );
        if (result == null || !context.context.mounted) return;
        context.toast(result);
      },
    ),
    AppAction(
      id: 'pt.open',
      label: 'Open a .pkt (with a backup first)',
      description:
          'The engine copies the file out of the way, then opens it in '
          'Packet Tracer.',
      icon: Icons.open_in_new,
      group: pktGroup,
      phoneAvailable: false,
      touchesDevices: true,
      keywords: ['open', 'pkt', 'load', 'restore'],
      run: (context) async {
        final path = await _pickPkt();
        if (path == null || !context.context.mounted) return;
        final result = await runWithFeedback<String>(
          context.context,
          busyLabel: 'Opening $path...',
          action: () => context.engine.pktOpen(path),
          successLabel: 'Opened',
        );
        if (result == null || !context.context.mounted) return;
        context.toast(result);
      },
    ),
    AppAction(
      id: 'pt.verify',
      label: 'Verify a .pkt opens',
      description:
          'Reopens a saved file and reports whether Packet Tracer accepts it.',
      icon: Icons.verified_outlined,
      group: pktGroup,
      phoneAvailable: false,
      keywords: ['verify', 'pkt', 'check', 'load test'],
      run: (context) async {
        final path = await _pickPkt();
        if (path == null || !context.context.mounted) return;
        final result = await runWithFeedback<String>(
          context.context,
          busyLabel: 'Verifying $path...',
          action: () => context.engine.pktVerify(path),
          successLabel: 'Verified',
        );
        if (result == null || !context.context.mounted) return;
        context.toast(result);
      },
    ),
    _probe(
      id: 'pt.report',
      label: 'Last .pkt save report',
      description: 'Where the last save went, and planned-vs-recorded.',
      icon: Icons.description_outlined,
      group: pktGroup,
      keywords: ['report', 'last save', 'comparison', 'artifact'],
      probe: (engine) async {
        final report = await engine.pktReport();
        return (
          title: 'Last saved .pkt',
          text: report == null
              ? 'Nothing has been saved yet on this machine.'
              : _pretty(report),
        );
      },
    ),
    _probe(
      id: 'pt.ledger',
      label: 'Fix ledger',
      description:
          'Every fix applied to a .pkt, with its undo entry - the audit trail '
          'behind a changed file.',
      icon: Icons.history_edu_outlined,
      group: pktGroup,
      keywords: ['ledger', 'undo', 'audit trail', 'history'],
      probe: (engine) async {
        final ledger = await engine.pktLedger();
        return (title: 'Fix ledger', text: _pretty(ledger));
      },
    ),
    AppAction(
      id: 'pt.templates',
      label: 'Packet Tracer devices and cables',
      description:
          'Device models and cables the machine-local template library '
          'covers today.',
      icon: Icons.category_outlined,
      group: pktGroup,
      keywords: ['templates', 'models', 'library', 'harvest', 'pkt builder'],
      run: (context) async {
        await PacketTracerCatalogSheet.show(context.context);
      },
    ),
    AppAction(
      id: 'pt.harvest',
      label: 'Learn device models from local .pkt files',
      description:
          'Extends the template library from Packet Tracer\'s own sample '
          'saves, so a plan asking for a 2911 gets a real 2911.',
      icon: Icons.auto_awesome_motion,
      group: pktGroup,
      phoneAvailable: false,
      keywords: ['harvest', 'templates', 'models', 'samples'],
      run: (context) async {
        final report = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Harvesting models (this can take a minute)...',
          action: () => context.engine.pktTemplatesHarvest(),
        );
        if (report == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'Template harvest',
          text: _pretty(report),
        );
      },
    ),
    AppAction(
      id: 'pt.templatesBuild',
      label: 'Build the template library from my own .pkt files',
      description:
          'Point it at the saves you already have and the generator learns '
          'the exact device models inside them.',
      icon: Icons.library_add_outlined,
      group: pktGroup,
      phoneAvailable: false,
      keywords: ['templates', 'library', 'build', 'models', 'import pkt'],
      run: (context) async {
        final picked = await FileDialogs.instance.pickFiles(
          dialogTitle: 'Choose the .pkt files to learn from',
          type: FileType.any,
        );
        final paths = <String>[
          for (final file in picked)
            if ((file.path ?? '').trim().isNotEmpty) file.path!,
        ];
        if (paths.isEmpty || !context.context.mounted) return;
        final report = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Reading ${paths.length} file(s)...',
          action: () => context.engine.pktTemplatesBuild(
            paths,
            outDir: context.settings?.outputDir ?? '',
          ),
        );
        if (report == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'Template library built',
          subtitle: 'From ${paths.length} file(s)',
          text: _pretty(report),
        );
      },
    ),
    _probe(
      id: 'pt.engine',
      label: 'Engine health',
      description:
          'Whether the .pkt engine answers, and what it says about itself.',
      icon: Icons.monitor_heart_outlined,
      group: pktGroup,
      keywords: ['engine', 'sidecar', 'health', 'status', 'connection'],
      probe: (engine) async {
        final health = await engine.healthDetails();
        return (title: 'Engine health', text: _pretty(health));
      },
    ),
    _probe(
      id: 'pt.inventory',
      label: 'Live inventory',
      description:
          'The devices, modules and ports the engine last captured from the '
          'Packet Tracer window.',
      icon: Icons.inventory_2_outlined,
      group: pktGroup,
      keywords: ['inventory', 'devices', 'ports', 'capture'],
      probe: (engine) async {
        final inventory = await engine.inventory();
        return (title: 'Live inventory', text: _pretty(inventory));
      },
    ),
    _probe(
      id: 'pt.events',
      label: 'Engine events',
      description: 'The journal tail: what the engine did, newest last.',
      icon: Icons.receipt_long_outlined,
      group: pktGroup,
      keywords: ['events', 'log', 'journal', 'trace'],
      probe: (engine) async {
        final events = await engine.events(limit: 120);
        return (
          title: 'Engine events',
          text: events.isEmpty
              ? 'No events recorded yet.'
              : [
                  for (final event in events)
                    '${event['ts'] ?? ''}  ${event['kind'] ?? ''}  '
                        '${event['message'] ?? event['text'] ?? ''}',
                ].join('\n'),
        );
      },
    ),
    _probe(
      id: 'pt.shots',
      label: 'Screenshots from the run',
      description:
          'The evidence the engine saved while it worked, with their paths.',
      icon: Icons.photo_library_outlined,
      group: pktGroup,
      keywords: ['screenshots', 'evidence', 'shots', 'images'],
      probe: (engine) async {
        final shots = await engine.shots();
        return (
          title: 'Run screenshots',
          text: shots.isEmpty
              ? 'No screenshots have been captured yet.'
              : [
                  for (final shot in shots)
                    '${shot['name'] ?? shot['path'] ?? '?'}'
                        '${shot['when'] == null ? '' : '  ${shot['when']}'}',
                ].join('\n'),
        );
      },
    ),
    _probe(
      id: 'pt.suggest',
      label: 'Ask the engine for a suggestion',
      description:
          'Rule suggestions distilled from recurring failure patterns.',
      icon: Icons.lightbulb_outline,
      group: pktGroup,
      keywords: ['suggest', 'advice', 'rules', 'patterns'],
      probe: (engine) async {
        final suggestion = await engine.aiSuggest(project: 'default');
        return (title: 'Engine suggestion', text: _pretty(suggestion));
      },
    ),
    _probe(
      id: 'pt.prove',
      label: 'Prove the click grid',
      description:
          'Test mode: checks that the engine can still find and move on the '
          'Packet Tracer canvas.',
      icon: Icons.my_location,
      group: pktGroup,
      touchesDevices: true,
      keywords: ['prove', 'calibrate', 'click', 'grid', 'test'],
      probe: (engine) async {
        final result = await engine.prove();
        return (title: 'Click grid proof', text: result);
      },
    ),
    _probe(
      id: 'pt.inspect',
      label: 'Inspect the Packet Tracer window',
      description: 'What the engine sees right now: window, canvas, state.',
      icon: Icons.visibility_outlined,
      group: pktGroup,
      keywords: ['inspect', 'window', 'state', 'screenshot'],
      probe: (engine) async {
        final result = await engine.inspect();
        return (title: 'Window inspection', text: result);
      },
    ),
    AppAction(
      id: 'pt.run.stop',
      label: 'Emergency stop',
      description:
          'Cancels the running job immediately. The run releases the Packet '
          'Tracer window at its next safe boundary.',
      icon: Icons.stop_circle_outlined,
      group: pktGroup,
      phoneAvailable: false,
      touchesDevices: true,
      keywords: ['stop', 'cancel', 'abort', 'emergency'],
      run: (context) async {
        try {
          await context.engine.stop();
          context.toast('Emergency stop requested');
        } catch (e) {
          context.toast('Stop could not reach the engine: $e');
        }
      },
    ),
    AppAction(
      id: 'pt.run.pause',
      label: 'Pause or resume the run',
      description:
          'Holds the job at a safe boundary with its progress kept, or '
          'releases it.',
      icon: Icons.pause_circle_outline,
      group: pktGroup,
      phoneAvailable: false,
      touchesDevices: true,
      keywords: ['pause', 'resume', 'hold', 'f9'],
      run: (context) async {
        final result = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Toggling pause...',
          action: () => context.engine.pauseToggle(),
        );
        if (result == null) return;
        context.toast(
          (result['state'] ?? '').toString() == 'paused'
              ? 'Autopilot paused'
              : 'Autopilot resumed',
        );
      },
    ),
    AppAction(
      id: 'pt.gns3',
      label: 'Push the plan to GNS3',
      description:
          'Creates the project and its nodes on the GNS3 server configured in '
          'Settings, and wires the links.',
      icon: Icons.hub_outlined,
      group: pktGroup,
      phoneAvailable: false,
      needsPlan: true,
      touchesDevices: true,
      keywords: ['gns3', 'push', 'server', 'import', 'remote'],
      run: (context) async {
        final settings = context.settings;
        if (settings == null) return;
        final confirmed = await confirmGns3Cabling(
          context.context,
          context.intent!,
          settings.gns3Endpoint,
        );
        if (!confirmed || !context.context.mounted) return;
        final report = await runWithFeedback<String>(
          context.context,
          busyLabel: 'Pushing to GNS3...',
          action: () => Gns3Adapter.push(
            context.intent!,
            endpoint: settings.gns3Endpoint,
            user: settings.gns3User,
            pass: settings.gns3Pass,
          ),
        );
        if (report == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'GNS3 push',
          text: report,
        );
      },
    ),

    // ---- Exports ----
    AppAction(
      id: 'export.artifacts',
      label: 'Export the plan: IOS, PT, GNS3, Terraform',
      description:
          'Every compiled artifact for the open plan, ready to copy into a '
          'device, a simulator or a cloud account.',
      icon: Icons.ios_share,
      group: exportGroup,
      needsPlan: true,
      keywords: ['export', 'config', 'terraform', 'gns3', 'cisco', 'artifacts'],
      run: (context) => Future.sync(
        () => context.push(
          NetworkToolkitScreen(
            initialSection: ToolkitSection.exporters,
            intent: context.intent,
          ),
        ),
      ),
    ),
    AppAction(
      id: 'export.cisco',
      label: 'Cisco IOS configuration',
      description: 'The whole plan as IOS CLI, device by device.',
      icon: Icons.terminal,
      group: exportGroup,
      needsPlan: true,
      keywords: ['cisco', 'ios', 'ssh', 'cli', 'config'],
      run: (context) async {
        final rendered = CiscoAdapter.render(context.intent!);
        await showArtifactDialog(
          context.context,
          title: 'Cisco IOS configuration',
          subtitle: _withSupportNotes(
            _filesLocked(context.intent),
            context.intent,
            'cisco-ssh',
          ),
          text: rendered.entries
              .map((entry) => '! ===== ${entry.key} =====\n${entry.value}')
              .join('\n\n'),
        );
      },
    ),
    AppAction(
      id: 'export.packetTracer',
      label: 'Packet Tracer CLI configuration',
      description: 'The same plan shaped for Packet Tracer devices.',
      icon: Icons.router_outlined,
      group: exportGroup,
      needsPlan: true,
      keywords: ['packet tracer', 'cli', 'config', 'pt'],
      run: (context) async {
        final rendered = PacketTracerAdapter.deviceConfigs(context.intent!);
        await showArtifactDialog(
          context.context,
          title: 'Packet Tracer CLI configuration',
          subtitle: _withSupportNotes(
            _filesLocked(context.intent),
            context.intent,
            'packet-tracer',
          ),
          text: rendered.entries
              .map((entry) => '! ===== ${entry.key} =====\n${entry.value}')
              .join('\n\n'),
        );
      },
    ),
    AppAction(
      id: 'export.gns3',
      label: 'GNS3 project JSON',
      description:
          'Topology recipe and IOS configs; push through the GNS3 adapter.',
      icon: Icons.hub_outlined,
      group: exportGroup,
      needsPlan: true,
      keywords: ['gns3', 'json', 'project', 'import'],
      run: (context) async {
        await showArtifactDialog(
          context.context,
          title: 'GNS3 project JSON',
          subtitle: _withSupportNotes(
            _filesLocked(context.intent),
            context.intent,
            'gns3',
          ),
          text: Gns3Adapter.exportJson(context.intent!),
        );
      },
    ),
    AppAction(
      id: 'export.terraform',
      label: 'Terraform (AWS VPC)',
      description:
          'A minimal AWS VPC example, with explicit topology limitations.',
      icon: Icons.cloud_outlined,
      group: exportGroup,
      needsPlan: true,
      keywords: ['terraform', 'aws', 'vpc', 'iac', 'cloud'],
      run: (context) async {
        await showArtifactDialog(
          context.context,
          title: 'Terraform - AWS VPC',
          subtitle: _withSupportNotes(
            _filesLocked(context.intent),
            context.intent,
            'aws-vpc',
          ),
          text: TerraformAdapter.renderAwsVpc(context.intent!),
        );
      },
    ),
    AppAction(
      id: 'export.diagnostics',
      label: 'Export a diagnostics archive',
      description:
          'A redacted archive of how the app behaved, for a bug report. '
          'Screenshots are excluded.',
      icon: Icons.archive_outlined,
      group: exportGroup,
      phoneAvailable: false,
      keywords: ['diagnostics', 'export', 'support', 'bug report', 'logs'],
      run: (context) async {
        final archive = await runWithFeedback<Map<String, dynamic>>(
          context.context,
          busyLabel: 'Building the archive...',
          action: () => context.engine.exportDiagnostics(),
        );
        if (archive == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'Diagnostics archive',
          text: _pretty(archive),
        );
      },
    ),

    // ---- Chat ----
    AppAction(
      id: 'chat.open',
      label: 'Open the chat',
      description: 'Talk to the assistant about the lab, a config or a fault.',
      icon: AppDestination.chat.icon,
      group: chatGroup,
      keywords: [..._destinations(AppDestination.chat), 'chat', 'ask', 'talk'],
      run: (context) => Future.sync(() => context.go(AppDestination.chat)),
    ),
    AppAction(
      id: 'chat.new',
      label: 'Start a new conversation',
      description:
          'A fresh transcript for a new topic, kept alongside the others.',
      icon: Icons.add_comment_outlined,
      group: chatGroup,
      keywords: ['new chat', 'conversation', 'topic', 'thread'],
      run: (context) async {
        final name = await promptText(
          context.context,
          title: 'Name this conversation',
          label: 'Conversation',
          initial: 'chat ${DateTime.now().toIso8601String().substring(11, 16)}',
          helper:
              'The name is the conversation - it shows in the sidebar and '
              'keeps its own transcript.',
        );
        if (name == null || name.trim().isEmpty) return;
        context.openChat(project: name.trim());
      },
    ),
    AppAction(
      id: 'chat.explainPlan',
      label: 'Ask the assistant to explain the plan',
      description:
          'Opens the chat with the question already written, so you press '
          'send and nothing else.',
      icon: Icons.question_answer_outlined,
      group: chatGroup,
      keywords: ['explain', 'plain english', 'ask', 'plan review'],
      run: (context) => Future.sync(
        () => context.openChat(
          project: context.project,
          prefill:
              'Explain the current plan (${_filesLocked(context.intent)}) in '
              'plain English: what each device does, how the subnets are laid '
              'out, and what I should check first.',
        ),
      ),
    ),
    AppAction(
      id: 'chat.troubleshoot',
      label: 'Ask the assistant what is wrong',
      description:
          'Opens the chat with a troubleshooting question already written.',
      icon: Icons.health_and_safety_outlined,
      group: chatGroup,
      keywords: ['troubleshoot', 'broken', 'wrong', 'why', 'diagnose'],
      run: (context) => Future.sync(
        () => context.openChat(
          project: context.project,
          prefill:
              'Something is not working in this lab. Ask me for the evidence '
              'you need (configs, show output, a screenshot) and then tell me '
              'the most likely cause and the exact commands to confirm it.',
        ),
      ),
    ),

    // ---- Memory and learning ----
    _go(
      id: 'memory.open',
      label: 'Memory, rules and corrections',
      destination: AppDestination.memory,
      description:
          'What the app remembers: corrections you taught, rules it distilled '
          'and the failure journal behind them.',
      keywords: ['memory', 'rules', 'corrections', 'learning'],
    ),
    AppAction(
      id: 'memory.export',
      label: 'Export everything the app remembers',
      description:
          'Builds, attempts, rules, preferences and chat, as JSON - yours to '
          'keep or move.',
      icon: Icons.download_outlined,
      group: memoryGroup,
      keywords: ['export', 'backup', 'json', 'memory', 'move'],
      run: (context) async {
        final mem = context.memory;
        if (mem == null || !mem.ready) {
          context.toast('Memory is not available in this session.');
          return;
        }
        final json = await runWithFeedback<String>(
          context.context,
          busyLabel: 'Collecting memory...',
          action: () => mem.exportJson(),
        );
        if (json == null || !context.context.mounted) return;
        await showArtifactDialog(
          context.context,
          title: 'Memory export',
          subtitle: 'Builds, attempts, rules, preferences and chat',
          text: json,
        );
      },
    ),
    _probe(
      id: 'memory.learning',
      label: 'What the engine learned',
      description:
          'Failed actions plus the successful recoveries it can reuse.',
      icon: Icons.school_outlined,
      group: memoryGroup,
      keywords: ['learning', 'experiences', 'reuse', 'strategies'],
      probe: (engine) async {
        final experiences = await engine.learningExperiences();
        return (
          title: 'Learned experiences',
          text: experiences.isEmpty
              ? 'Nothing has been learned yet on this machine.'
              : _pretty(experiences),
        );
      },
    ),
    _probe(
      id: 'memory.stats',
      label: 'Failure journal statistics',
      description: 'Which kinds of failure recur, and how often.',
      icon: Icons.insights_outlined,
      group: memoryGroup,
      keywords: ['stats', 'statistics', 'journal', 'failures'],
      probe: (engine) async {
        final stats = await engine.stats();
        return (title: 'Failure journal', text: _pretty(stats));
      },
    ),

    // Settings has one entry point in the shell app bar; app-wide values are
    // not repeated as individual commands in the feature launcher.
    AppAction(
      id: 'settings.privacy',
      label: 'Check what a web lookup would send',
      description:
          'Redacts an error into a generic search query and shows you exactly '
          'what would leave this machine - which is why addresses and names '
          'never do.',
      icon: Icons.privacy_tip_outlined,
      group: systemGroup,
      keywords: ['privacy', 'redact', 'search', 'leak', 'query'],
      run: (context) async {
        final errorText = await promptText(
          context.context,
          title: 'What went wrong?',
          label: 'Error text',
          hint: 'OSPF authentication mismatch on Gi0/1',
          helper: 'The preview shows the redacted query, not your text.',
        );
        if (errorText == null || errorText.trim().isEmpty) return;
        if (!context.context.mounted) return;
        final query = PrivacySearchService.buildQuery(
          errorText: errorText.trim(),
          target: context.settings?.defaultTarget ?? 'packet-tracer',
        );
        await showArtifactDialog(
          context.context,
          title: 'Redacted search query',
          subtitle:
              'This is everything the app would send. Addresses, hostnames '
              'and device names are removed before this point.',
          text:
              '${PrivacySearchService.previewPayload(query)}\n\n'
              '--- query ---\n$query',
        );
      },
    ),
    AppAction(
      id: 'system.engine',
      label: 'Local engine status',
      description:
          'Start, restart or stop the local .pkt engine, see what it can do '
          '(Packet Tracer control, OCR) and read its log when a start fails.',
      icon: Icons.dns_outlined,
      group: systemGroup,
      phoneAvailable: false,
      keywords: [
        'sidecar',
        'engine',
        'start',
        'stop',
        'restart',
        'python',
        'service',
        'log',
        'diagnose',
      ],
      run: (context) => Future.sync(
        () => context.push(EngineScreen(settings: context.settings)),
      ),
    ),
    AppAction(
      id: 'system.sidecar',
      label: 'Start the local engine now',
      description:
          'Brings the local .pkt engine up and reports exactly what happened, '
          'so a failure comes with a reason instead of a dead end.',
      icon: Icons.power_settings_new,
      group: systemGroup,
      phoneAvailable: false,
      keywords: ['sidecar', 'engine', 'start', 'python', 'service'],
      run: (context) async {
        // On a phone there is nothing here to start. The phone builds .pkt
        // files locally; trying a PC engine is what produced "install
        // Python 3" on Android.
        if (!EngineStatus.instance.canStartLocally) {
          context.toast(SidecarSupervisor.phoneEngineMessage);
          return;
        }
        // Nor is there anything to start when the configured engine is on
        // another machine: that process is not this app's to start.
        if (!EngineStatus.instance.isLocalEngine) {
          context.toast(EngineStatus.instance.remoteEngineMessage);
          return;
        }
        final started = await runWithFeedback<bool>(
          context.context,
          busyLabel: 'Starting the local engine...',
          action: () => EngineStatus.instance.ensure(force: true),
        );
        if (started == null) return;
        context.toast(
          started
              ? 'The local engine is running.'
              : EngineStatus.instance.summary,
        );
      },
    ),
    _probe(
      id: 'system.runSummary',
      label: 'Run summary',
      description:
          'What the last run did: answered, skipped, failed, and where it is '
          'now.',
      icon: Icons.summarize_outlined,
      group: systemGroup,
      keywords: ['summary', 'run', 'progress', 'report'],
      probe: (engine) async {
        final summary = await engine.runSummary();
        return (title: 'Run summary', text: _pretty(summary));
      },
    ),
    _probe(
      id: 'system.llm',
      label: 'Model connection status',
      description:
          'Whether the configured provider answers, and which model is live.',
      icon: Icons.smart_toy_outlined,
      group: systemGroup,
      keywords: ['llm', 'model', 'api', 'status', 'provider'],
      probe: (engine) async {
        final status = await engine.llmStatus();
        return (title: 'Model status', text: _pretty(status));
      },
    ),
  ];
}
