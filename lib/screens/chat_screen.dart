import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/chat_markdown.dart';
import '../models/chat_message.dart';
import '../models/design_brief.dart';
import '../models/environment_profile.dart';
import '../models/network_intent.dart';
import '../models/request_interpretation.dart';
import '../models/request_requirement.dart';
import '../models/plan_operation.dart';
import '../services/request_understanding/coverage_checker.dart';
import '../services/request_understanding/requirement_merger.dart';
import '../services/request_understanding/build_readiness.dart';
import '../services/request_understanding/build_action_identity.dart';
import '../services/request_understanding/artifact_evidence_service.dart';
import '../services/request_understanding/normalizer.dart';
import '../services/request_understanding/response_presentation.dart';
import '../services/request_understanding/attachment_grounding.dart';
import '../services/request_understanding/attachment_intent.dart';
import '../services/request_understanding/model_proposal_service.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/advisor_service.dart' show AdviceAnswer;
import '../services/ai_provider.dart';
import '../services/app_diagnostics.dart';
import '../services/dhcp_troubleshooter.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_grading.dart' show LabGrade;
import '../services/labs/lab_evidence.dart';
import '../services/labs/practice_exam.dart';
import '../services/labs/saved_lab_case.dart';
import 'lab_file_workspace.dart';
import '../services/assistant_voice.dart';
import '../services/autopilot_service.dart';
import '../services/attachment_ocr.dart';
import '../services/chat_export_service.dart';
import '../services/bidi_text.dart';
import '../services/build_guide.dart';
import '../services/build_preflight.dart';
import '../services/build_request_reader.dart';
import '../services/casual_english.dart';
import '../services/config_explainer.dart';
import '../services/clarification_service.dart';
import '../services/design_brief_service.dart';
import '../services/environment_profile_service.dart';
import '../services/guide_request_reader.dart';
import '../services/human_language.dart';
import '../services/networking_help_reader.dart';
import '../services/concept_knowledge.dart';
import '../services/learned_answers_service.dart';
import '../services/chat_service.dart';
import '../services/file_edit_intent.dart';
import '../services/generation_control.dart';
import '../services/layout_engine.dart';
import '../services/layout_intent.dart';
import '../screens/layout_gallery_screen.dart';
import '../screens/pkt_viewer_screen.dart';
import '../screens/settings_screen.dart';
import '../services/packet_tracer_locator.dart';
import '../services/packet_tracer/model_compatibility.dart';
import '../services/provider_chat_service.dart';
import '../services/context_budget.dart';
import '../services/context_report.dart';
import '../services/conversation_titles.dart';
import '../services/design_library.dart';
import '../services/pkt/on_device_pkt_builder.dart';
import '../services/pkt/pkt_capture_analysis.dart';
import '../services/pkt_build_job_service.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/pkt_analysis_chat.dart';
import '../services/pkt_import_request.dart';
import '../services/pkt_plan_import_service.dart';
import '../services/pkt_scan_diff.dart';
import '../services/lab_catalog.dart';
import '../services/lab_progress_service.dart';
import '../services/plan_version_service.dart';
import '../services/lab_report.dart';
import '../services/pkt/template_library.dart' show PktBuildFailure;
import '../services/design_memory.dart';
import '../services/design_review.dart';
import '../services/engine_status.dart';
import '../services/memory_service.dart';
import '../services/phrasing_memory_service.dart';
import '../services/runtime_window.dart';
import '../services/scope_gate.dart';
import '../services/skill_catalog.dart';
import '../services/session_state.dart';
import '../services/tentative_language.dart';
import '../services/offline_assistant_service.dart';
import '../services/plan_repair_service.dart';
import '../services/build_artifact_service.dart';
import '../services/planner_memory_service.dart';
import '../services/request_understanding/request_coordinator.dart';
import '../services/request_understanding/request_route_selector.dart';
import '../services/planner_suggestions_service.dart';
import '../services/rule_packs_service.dart';
import '../services/settings_service.dart';
import '../services/secret_vault.dart';
import '../services/validator_service.dart';
import '../services/gemini_model_catalog.dart';
import '../services/tool_runtime.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/chat_activity.dart';
import '../widgets/chat_composer.dart';
import '../widgets/advice_card.dart';
import '../widgets/brief_card.dart';
import '../widgets/conversation_sidebar.dart';
import '../widgets/chat_presence.dart';
import '../widgets/gemini_model_picker.dart';
import '../widgets/rule_dialog.dart';
import '../widgets/slot_fix_dialog.dart';
import '../widgets/conversation_search.dart';
import '../widgets/readiness_panel.dart';
import '../widgets/request_outcome_card.dart';

/// Chooses the destination for an automatically requested configuration
/// export. The regular app uses the system file picker; tests can return a
/// controlled destination while still exercising the real write path.
typedef ConfigurationExportPathChooser =
    Future<String?> Function({required String fileName});

/// A real conversation with the model, with screenshots attached.
///
/// Design rules this screen keeps:
///
/// * The model proposes; the user approves. Every action it returns is shown
///   as a card with its own button, and nothing is typed into Packet Tracer
///   without that click. A chat window is not a reason to hand a model the
///   keyboard.
/// * Attachments come from evidence the engine already produced (`/shots`)
///   or from a file the user picks. There is no new dependency for this:
///   file_picker is already in the app.
/// * Anything the user approves that is worth reusing (a rule, a preference)
///   is written to the same memory the planner reads, so a correction given
///   in the chat actually changes the next plan.
/// A committed/restored chat plan, not a speculative parser candidate.
class ChatActiveContext {
  final String conversationId;
  final String title;
  final NetworkIntent? intent;
  final String brief;
  final String target;

  const ChatActiveContext({
    required this.conversationId,
    required this.title,
    required this.intent,
    required this.brief,
    required this.target,
  });
}

class ChatScreen extends StatefulWidget {
  final String initialProject;
  final void Function(String project)? onOpenProject;
  final ValueChanged<ChatActiveContext>? onActiveContextChanged;

  /// A shell edit to the same committed conversation. Never a new plan from
  /// another conversation and never applied over an in-flight chat candidate.
  final ChatActiveContext? activeContext;

  /// Optional provider facade for deterministic embeddings and integration
  /// checks. Production screens use the provider built from Settings.
  final ProviderChatService? providerChatServiceOverride;

  /// Optional destination chooser for deterministic export workflow checks.
  @visibleForTesting
  final ConfigurationExportPathChooser? configurationExportPathChooserOverride;

  /// Text the composer opens with. The capability hub uses it to send the
  /// user here with the question already written - "explain the plan",
  /// "what is wrong?" - so a button in the hub ends in a sent message
  /// instead of an empty box.
  final String initialDraft;
  final Map<String, dynamic>? initialFileAnalysis;
  final VoidCallback? onOpenSettings;

  const ChatScreen({
    super.key,
    this.initialProject = 'default',
    this.onOpenProject,
    this.onActiveContextChanged,
    this.activeContext,
    this.providerChatServiceOverride,
    this.configurationExportPathChooserOverride,
    this.initialDraft = '',
    this.initialFileAnalysis,
    this.onOpenSettings,
  });

  /// HH:mm in the device's local time, or '' when [createdAt] does not parse.
  /// One formatter for the message header and the transcript export, so a
  /// turn reads the same time on screen and in the file a user shares.
  static String _stamp(String createdAt) {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return '';
    final local = parsed.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// The conversation as one markdown document, exactly what "Share the
  /// transcript" hands to the share sheet: who said what, in order, each
  /// turn's text verbatim (so fenced code arrives still fenced and runnable),
  /// under a header line that says when it was taken and of which chat.
  ///
  /// Pure and static so the format is testable without driving the screen or
  /// the share sheet: the transcript is a record, and a record whose shape
  /// drifts is a record nobody can cite.
  @visibleForTesting
  static String transcriptMarkdown(
    List<ChatMessage> messages, {
    String conversation = 'default',
    DateTime? exportedAt,
  }) {
    final buffer = StringBuffer();
    final when = (exportedAt ?? DateTime.now()).toIso8601String();
    buffer.writeln('# NetBuilder chat - $conversation');
    buffer.writeln();
    buffer.writeln('Exported $when - ${messages.length} messages.');
    buffer.writeln();
    for (final message in messages) {
      final who = message.isUser
          ? 'You'
          : message.isError
          ? 'App'
          : 'Assistant';
      final stamp = _stamp(message.createdAt);
      buffer.write('**$who**');
      if (stamp.isNotEmpty) buffer.write(' ($stamp)');
      buffer.writeln(':');
      buffer.writeln();
      buffer.writeln(
        message.text.trim().isEmpty ? '_(no text)_' : message.text.trim(),
      );
      buffer.writeln();
    }
    return buffer.toString();
  }

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

/// How the typed-out answer advances, and how often.
///
/// The reveal runs a timer that calls `setState` on the whole screen, so its
/// frequency is the frame budget of the streaming answer: 24 characters every
/// 12 ms was ~80 rebuilds a second, each one allocating a new `ChatMessage`
/// (which breaks the bubble's `GlobalObjectKey`) and re-running the msg
/// parse, the context budget and the validator's `NetworkInspector` read.
/// Typing out at the same speed with ~3x fewer repaints is the same
/// animation for roughly half the work.
const int kRevealChunk = 48;
const Duration kRevealTick = Duration(milliseconds: 30);

class _ChatScreenState extends State<ChatScreen> {
  NetworkIntent? _committedIntent;
  int _activeContextEpoch = 0;

  void _publishActiveContext({String? conversationId}) {
    if (!mounted ||
        (conversationId != null && _conversation != conversationId)) {
      return;
    }
    _committedIntent = _lastIntent;
    final plan = _committedIntent;
    final snapshot = ChatActiveContext(
      conversationId: _conversation,
      title: plan?.projectName ?? ConversationTitles.display(_conversation),
      intent: plan,
      brief: _lastBrief,
      target: _target,
    );
    final epoch = ++_activeContextEpoch;
    // Restores/resets may run inside setState. Notify the shell outside its
    // build, and drop an old restore after a newer conversation/commit.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          epoch != _activeContextEpoch ||
          _conversation != snapshot.conversationId) {
        return;
      }
      widget.onActiveContextChanged?.call(snapshot);
    });
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.activeContext;
    if (_busy ||
        incoming == null ||
        identical(incoming, oldWidget.activeContext) ||
        incoming.conversationId != _conversation ||
        incoming.intent == null ||
        incoming.intent!.revision == _committedIntent?.revision) {
      return;
    }
    _lastIntent = incoming.intent;
    _committedIntent = incoming.intent;
    _lastBrief = incoming.brief;
    _previousIntent = incoming.intent;
    _previousBrief = incoming.brief;
    _state
        .withIntentJson(
          jsonEncode(incoming.intent!.toJson(includeSecrets: false)),
        )
        .withLastBrief(incoming.brief);
  }

  void _openSettings() {
    final open = widget.onOpenSettings;
    if (open != null) {
      open();
    } else {
      // Standalone/embedded chat still opens the same settings page as the
      // app shell; there is no second drawer-based settings surface.
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
    }
  }

  final _input = TextEditingController();
  final _project = TextEditingController();

  /// Unsent text, kept with the conversation it was typed in.
  ///
  /// The composer used to keep whatever was last typed across a conversation
  /// switch: a half-written message followed the user into another chat, and
  /// coming back to the first one found an empty box. Drafts are remembered
  /// in memory for the session; sending or clearing the box removes the entry.
  final Map<String, String> _drafts = <String, String>{};
  final _scroll = ScrollController();

  /// Named so "Edit and resend" can put the caret back in the composer where
  /// the user just sent the text.
  final _composerFocus = FocusNode();
  // The provider facade: Gemini or any OpenAI-compatible endpoint, chosen
  // in Settings. Nothing else in this screen knows which one is active.
  ProviderChatService? _chat;

  /// The context ceiling in force, read from Settings on load. It is a
  /// maximum: what the request is really fitted to is [_window].
  int _contextTokens = ContextBudget.defaultContextTokens;

  /// The window the runtime really allocates (probed, or assumed for a local
  /// server, or pinned by the user). This is the number that decides how much
  /// conversation survives - see RuntimeWindow for why the setting alone
  /// cannot.
  RuntimeWindow _window = const RuntimeWindow(
    tokens: RuntimeWindow.remoteAssumed,
    source: 'not probed yet',
  );

  /// Identity of the probe behind [_window]: endpoint, model, manual override.
  /// When it changes, the probed number is stale and is re-checked.
  String _windowKey = '';

  /// Layer 2 of the memory: what this conversation is about, as data.
  SessionState _state = SessionState();

  /// The compacted summary of the turns that no longer fit (persisted per
  /// conversation, so old turns are summarized once, not once per request).
  String _storedSummary = '';

  /// Relevant long-term memories retrieved for the current turn.
  String _memories = '';

  /// The conversation list for the sidebar.
  List<Map<String, dynamic>> _conversations = const [];
  String _conversationQuery = '';
  bool _conversationNavigationStarted = false;

  /// The list opens by itself the first time there is width for it, and never
  /// squeezes the conversation on a narrow window (where it slides over the
  /// chat instead). [_sidebarTouched] means the user has made a choice, which
  /// is then never overridden.
  bool _sidebarOpen = false;
  bool _sidebarAutoOpened = false;
  bool _sidebarTouched = false;
  bool _inspectorOpen = false;

  /// The exact change log for this conversation (what the inspector shows and
  /// what "undo that" reads).
  List<Map<String, dynamic>> _changes = const [];

  /// The real work this turn did, for the activity panel.
  List<ActivityEntry> _activity = const [];
  bool _activityOpen = true;

  /// The user closed the to-do bar: it stays hidden until the NEXT turn
  /// starts, then reappears with that turn's steps. Closing a list of done
  /// work must not hide the list of work about to happen.
  bool _activityDismissed = false;

  /// The text of a message that could not be answered, kept so the user
  /// can retry without typing it again.
  String? _failedText;
  String _geminiKey = '';
  String _openAiKey = '';

  /// The provider failure of the most recent online attempt ('' when the
  /// last attempt succeeded or there has been none). Kept BETWEEN turns so
  /// the header sign can say "not answering" for a while and then go quiet
  /// the moment a later call works - without it a recovered provider kept
  /// the red state until the app restarted.
  String _lastModelError = '';

  List<ChatMessage> _messages = [];
  List<ChatImage> _pending = [];
  bool _busy = false;
  bool _exportingChats = false;
  bool _buildInFlight = false;
  int? _editingMessageIndex;
  ChatMessage? _editingMessage;

  /// The structured plan from the user's own words. It is what the
  /// `.pkt` builder compiles, so generation does not depend on the model.
  NetworkIntent? _lastIntent;

  /// Set when the user's latest message named one of the catalog designs and
  /// it was applied to the standing plan. Reported as a system line so the
  /// change to their design is visible rather than silent.
  ({NetworkDesign design, List<String> added, List<String> skipped})?
  _appliedDesign;

  /// Whether [_lastIntent] was parsed from the LATEST user turn (rather
  /// than left over from an older one or a failed parse). The "Understood"
  /// card only renders when this is true, so the card can never show a
  /// plan the current message did not produce.
  bool _understoodOk = false;

  /// What the last tap-to-fix changed, for the card to say back: "Fixed: 40
  /// PCs". Cleared on the next send - a correction belongs to the turn that
  /// was corrected, not to every turn after it.
  String? _slotFixNote;

  /// The conversation this screen is showing. A conversation is named by the
  /// project context, which is how the sidebar lists and switches them.
  String get _conversation {
    final name = _project.text.trim();
    return name.isEmpty ? 'default' : name;
  }

  /// null = not checked yet. A false means the .pkt engine is not
  /// answering, which is the state the user needs to be told about.
  bool? _engineReachable;
  bool _engineStarting = false;

  /// Lets a streaming answer be stopped without losing what was written.
  final GenerationControl _generation = GenerationControl();
  bool _liveContext = true;
  String _target = 'packet-tracer';

  /// The capture the tools are allowed to read from, once one is
  /// scanned. Empty means there is nothing to investigate yet.
  String _capturePath = '';

  /// The .pkt this conversation produced, and when. This is what "it", "the
  /// file" and "edit that" resolve to: without it the app answered an edit
  /// request by building a second file and orphaning the first.
  String _artifactPath = '';
  String _artifactName = '';
  String _artifactUpdatedAt = '';
  StreamSubscription<FileSystemEvent>? _artifactWatch;
  String _watchedArtifact = '';
  Future<void>? _artifactRefresh;

  /// The drawing this conversation builds with (see [LayoutRequest]). Devices
  /// are placed by the engine from this, so it is part of the build request,
  /// not a view setting. It survives an edit and a restart (read back from the
  /// artifact's note), because a redraw the user asked for must not silently
  /// revert on the next build.
  ///
  /// EMPTY means "no drawing picked yet" - and that emptiness is load
  /// bearing: a non-empty default here would be handed to autopilotPlan as
  /// if it were a choice, and the note-stamped style from a gallery pick
  /// would never be consulted. Read [_pickDrawing], not this field, at the
  /// build call.
  Map<String, dynamic> _layout = const <String, dynamic>{};

  /// The conversation's design brief: what has been settled so far, and
  /// what is still open. The brief - not the presence of a parse - decides
  /// when a build card is offered, so a describing conversation is a
  /// conversation until it is actually ready to build.
  DesignBrief _brief = const DesignBrief();
  DesignBrief _previousDesignBrief = const DesignBrief();

  /// The scale this conversation has settled, as a number, or null.
  ///
  /// The brief holds what the user said even before anything is planned, so
  /// "small office network with 20 employees" followed two turns later by
  /// "what firewall do we need for an office with guests?" still advises about
  /// a 20-person office - and the one-tap plan it offers builds 20 hosts
  /// instead of none.
  int? get _briefScale =>
      int.tryParse(_brief.facts[DesignBrief.scale]?.value ?? '');

  /// The standing plan as it was before the current turn, so the offline
  /// assistant can say what changed instead of describing the lab from scratch.
  NetworkIntent? _previousIntent;

  /// The words that produced the standing plan. A follow-up that ADDS to the
  /// lab is read together with this, which is how "add an AAA server as well"
  /// keeps the 13 devices it was said about.
  String _lastBrief = '';

  /// One shared request decision is reused by the provider and local fallback
  /// for the in-flight turn, so a provider failure cannot re-parse and apply a
  /// different plan.
  RequestCoordinatorOutcome? _activeRequestOutcome;
  String _activeRequestText = '';
  int? _activeRequestToken;
  bool _activeRequestSnapshotStarted = false;
  int? _activeRequestSnapshotPendingToken;
  String _activePriorRequestOutcomeJson = '';
  String _activePriorOutcomeTurnCreatedAt = '';
  bool _activeBriefChanged = false;

  /// .pkt names handed out this session, so a second build of the same lab
  /// gets `-2` instead of silently overwriting the first.
  final Set<String> _builtNames = {};

  /// The words that produced [_previousIntent]. The offline path re-plans the
  /// turn to apply learned rules, and it must merge against the SAME brief/plan
  /// pair the online path used - pairing a plan with the brief of a later turn
  /// is how the online and offline answers came to disagree about the lab.
  String _previousBrief = '';
  String _status = '';

  /// Short answers the assistant offered as taps ("Build the .pkt", "Use OSPF
  /// for routing"). Cleared as soon as the user says anything themselves.
  List<String> _quickReplies = const [];

  /// The "/" menu under the composer: what matches the token being typed
  /// (see [SkillCatalog.match]). Empty whenever the composer is not on a
  /// bare "/token".
  List<Skill> _skillMenu = const [];

  /// Plan questions this conversation has already answered (see [PlanPrompt]).
  /// One answer per disagreement: "keep the 25 PCs I listed" must not be asked
  /// again on every following turn.
  final Set<String> _answeredPrompts = <String>{};

  /// The plan question waiting on an answer, shown as a short list of options
  /// directly above the message box. A modal dialog was tried first and was
  /// wrong for this: it covers the very plan the question is about.
  PlanPrompt? _planPrompt;

  /// The in-flight progressive reveal of an offline answer, if any: the timer
  /// that advances it, the way to finish it on screen when a new turn arrives,
  /// and the way to write it down without touching a screen that is going away.
  Timer? _reveal;
  VoidCallback? _revealFinish;
  VoidCallback? _revealPersist;

  /// Whether the transcript is scrolled to the newest message. A chat that
  /// silently yanks the viewport while you are reading an old answer is worse
  /// than one that offers a button.
  bool _atBottom = true;

  /// Set when a jump-to-latest is waiting to be tapped, so the pill can say
  /// how much is waiting instead of just "down".
  int _unseen = 0;

  /// Bumped by every load, so a slower load cannot overwrite a newer one.
  int _loadEpoch = 0;

  /// Bumped by every settings read, so a slow key read cannot reinstate a
  /// configuration the user has already changed again.
  int _settingsEpoch = 0;

  /// The app now paints before startup finishes. These remember the one
  /// transition from "not ready" to "ready" so the open conversation reloads
  /// its transcript and model settings as soon as they exist, instead of
  /// staying empty for the rest of the session.
  MemoryService? _memoryRef;
  bool _memoryReadyHandled = false;
  bool _settingsReadyHandled = false;

  /// The request report this conversation's last turn produced. The global log
  /// is not used for this: switching chats used to leave the previous
  /// conversation's context breakdown under the new one's composer.
  RequestReport? _requestReport;

  @override
  void initState() {
    super.initState();
    _project.text = widget.initialProject.trim().isEmpty
        ? 'default'
        : widget.initialProject.trim();
    _useInitialFileAnalysis();
    if (widget.initialDraft.trim().isNotEmpty) {
      _input.text = widget.initialDraft;
    }
    _scroll.addListener(_onScroll);
    _input.addListener(_onComposerChanged);
    _input.addListener(_rememberDraft);
    // The constructor may have put a prefill in the box before the listener
    // existed; keep it with this conversation too.
    _rememberDraft();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    // Find out whether the .pkt engine answers before the user tries
    // anything, so an unreachable address is stated up front with a way
    // to fix it instead of being discovered inside a chat bubble.
    // The app starts the engine itself, so the banner follows that status
    // rather than believing only its own first probe.
    EngineStatus.instance.addListener(_onEngineStatus);
    // Settings is a ChangeNotifier: provider, model, key, target, context
    // budget and private mode all change it, and the open chat has to follow.
    final settings = _settings;
    settings?.addListener(_onSettingsChanged);
    _settingsReadyHandled = settings?.loaded ?? false;
    // Memory opens in the background after the shell paints. A conversation
    // that mounted before the store was ready must reload when it opens.
    final memory = _memory;
    _memoryRef = memory;
    _memoryReadyHandled = memory?.ready ?? false;
    memory?.addListener(_onMemoryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkEngine());
    _detectPacketTracer();
  }

  /// Whether Packet Tracer exists on this machine: null while the first
  /// probe is still running. Decides what a tap on a built `.pkt` path does
  /// (open the real app vs. the built-in viewer) and how the open card
  /// labels itself. Computed once by the locator and remembered there.
  bool? _ptInstalled;
  bool _ptDetectStarted = false;

  void _detectPacketTracer() {
    if (_ptDetectStarted || !_canOpenFiles) return;
    _ptDetectStarted = true;
    PacketTracerLocator.instance.isInstalled().then((installed) {
      if (!mounted) return;
      setState(() => _ptInstalled = installed);
    });
  }

  void _recheckPacketTracer() {
    if (!_canOpenFiles) return;
    setState(() {
      _ptDetectStarted = true;
      _ptInstalled = null;
    });
    PacketTracerLocator.instance.refresh().then((installed) {
      if (!mounted) return;
      setState(() => _ptInstalled = installed);
    });
  }

  /// Everything a conversation owns, and nothing else.
  ///
  /// Switching, starting a new chat, clearing and deleting must all leave the
  /// screen as if that conversation had just been opened. Without this the next
  /// conversation inherited the previous one's plan, capture path, pending
  /// screenshots, change log and context report: "build it" compiled the wrong
  /// lab, and a screenshot attached in one chat was sent into the next.
  void _resetConversationState() {
    _artifactWatch?.cancel();
    _artifactWatch = null;
    _watchedArtifact = '';
    // A reveal still writing into the old transcript is finished and stored
    // first, so its answer is not lost when the screen changes underneath it.
    _revealFinish?.call();
    _reveal?.cancel();
    _reveal = null;
    _revealFinish = null;
    _revealPersist = null;
    _messages = [];
    _pending = [];
    _editingMessage = null;
    _editingMessageIndex = null;
    _lastIntent = null;
    _previousIntent = null;
    _appliedDesign = null;
    _slotFixNote = null;
    _lastBrief = '';
    _previousBrief = '';
    _capturePath = '';
    _artifactPath = '';
    _artifactName = '';
    _artifactUpdatedAt = '';
    _quickReplies = const [];
    _answeredPrompts.clear();
    _planPrompt = null;
    _activity = const [];
    _activityOpen = false;
    _activityDismissed = false;
    _failedText = null;
    _memories = '';
    _storedSummary = '';
    _changes = const [];
    _state = SessionState();
    _brief = const DesignBrief();
    _requestReport = null;
    _status = '';
    _chat?.lastPlan = null;
    _publishActiveContext();
  }

  /// What the model backend can honestly be said to be doing right now,
  /// from what this screen knows: the keys it holds, the private-mode
  /// switch, and whether the last online attempt failed. This is the state
  /// the old per-message disclaimer ("The AI model is unavailable (HTTP
  /// 503: {}), so I am answering offline") used to re-state in every
  /// offline bubble; it lives here, in one place that is always current.
  AiStatus get _aiStatus {
    final settings = _settings;
    final provider = settings?.providerConfig;
    return AiStatus.describe(
      providerLabel: provider?.label ?? 'Google Gemini',
      model: provider?.model ?? '',
      hasKey: _geminiKey.trim().isNotEmpty || _openAiKey.trim().isNotEmpty,
      privateMode: settings?.privateMode ?? false,
      lastError: _lastModelError,
    );
  }

  /// Keep the banner honest while the engine is coming up (or has just
  /// died). Busy states are ignored: "still trying" is not "unreachable".
  void _onEngineStatus() {
    if (SettingsService.isMobile) return;
    final status = EngineStatus.instance;
    if (status.phase == EngineState.checking ||
        status.phase == EngineState.starting ||
        status.phase == EngineState.unknown) {
      return;
    }
    final ok = status.isUp;
    if (!mounted || ok == _engineReachable) return;
    setState(() => _engineReachable = ok);
  }

  @override
  void dispose() {
    // Write the turn down rather than drop it: an answer that was already
    // composed should not be lost because the screen closed mid-reveal. The
    // store write is safe here; a setState is not.
    _revealPersist?.call();
    _reveal?.cancel();
    // Nothing this screen started may keep running after it is gone.
    _artifactWatch?.cancel();
    _generation.cancel();
    _settings?.removeListener(_onSettingsChanged);
    _memoryRef?.removeListener(_onMemoryChanged);
    EngineStatus.instance.removeListener(_onEngineStatus);
    _scroll.removeListener(_onScroll);
    _input.removeListener(_onComposerChanged);
    _input.removeListener(_rememberDraft);
    _composerFocus.dispose();
    _input.dispose();
    _project.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    // 80px of slack: "at the bottom" should mean what a person means by it,
    // not floating-point equality with maxScrollExtent.
    final atBottom = position.pixels >= position.maxScrollExtent - 80;
    if (atBottom != _atBottom) {
      setState(() {
        _atBottom = atBottom;
        if (atBottom) _unseen = 0;
      });
    }
  }

  /// Provider lookups are nullable on purpose: this screen must render even
  /// when it is mounted without the app's providers (a widget test booting
  /// the shell, or any future reuse). A missing provider should cost the chat
  /// its memory and settings, never its ability to draw.
  SettingsService? get _settings {
    try {
      return context.read<SettingsService>();
    } catch (_) {
      return null;
    }
  }

  MemoryService? get _memory {
    try {
      return context.read<MemoryService>();
    } catch (_) {
      return null;
    }
  }

  /// Rules/preferences the user taught the app, so the keyless answer
  /// evolves the same way the build screen's plan does. Journal advice the
  /// autopilot filed for review is deliberately excluded.
  Future<List<String>> _learnedRules() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return const [];
    try {
      return await mem.plannerRuleTexts();
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, String>> _learnedPrefs() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return const {};
    try {
      return await mem.allPrefs();
    } catch (_) {
      return const {};
    }
  }

  /// Load the conversation named by [_project].
  ///
  /// Every await here can outlive the conversation the user switched to, so
  /// the load carries the epoch it started in and gives up if a newer load
  /// began: two quick switches used to let the slower one overwrite the newer
  /// transcript.
  Future<void> _load() async {
    final epoch = ++_loadEpoch;
    final settings = _settings;
    final mem = _memory;
    if (settings != null && settings.loaded) _settingsReadyHandled = true;
    if (mem != null && mem.ready) _memoryReadyHandled = true;
    if (settings != null) {
      _geminiKey = await settings.getApiKey() ?? '';
      _openAiKey = await settings.getOpenAiKey() ?? '';
      if (epoch != _loadEpoch) return;
      // Reopen the conversation the user was last in, BEFORE the runtime
      // probe and the transcript load, because both are keyed on it.
      if (!_conversationNavigationStarted &&
          widget.initialProject.trim().isEmpty &&
          settings.lastProject.isNotEmpty) {
        final draftOwner = _conversation;
        _project.text = settings.lastProject;
        // A prefill supplied with the screen belongs to the conversation
        // that is actually opening, not the placeholder it started under.
        if (_input.text.isNotEmpty && draftOwner != _conversation) {
          _drafts
            ..remove(draftOwner)
            ..[_conversation] = _input.text;
        }
      }
      // WHAT THE RUNTIME REALLY HOLDS. Probed once per load, then the request
      // is fitted to it. Without this the app planned against the Settings
      // ceiling (up to 1,024k) while a local runtime allocated 4k and silently
      // dropped the oldest turns - the reported "remembers one message" bug.
      final window = await _probeWindow(
        settings.providerConfig.baseUrl,
        settings,
      );
      if (epoch != _loadEpoch) return;
      _window = window;
      _windowKey = _windowIdentity(settings);
    }
    // Whatever conversation this load is for, every later write uses this id
    // rather than the mutable one.
    final conversation = _conversation;
    if (mounted && settings != null && epoch == _loadEpoch) {
      setState(() {
        _target = settings.defaultTarget;
        _contextTokens = settings.contextBudget;
        _liveContext = settings.liveContext;
        _chat = _buildChat(settings);
      });
      // Ask the engine whether it is there, so the answer is known before the
      // user tries anything. No .pkt job works without it.
      _checkEngine();
    }
    await _refreshConversations();
    // The stored voice ("Shorter answers" / "Less formal") reaches the
    // offline answers through the cache below; the model path reads the
    // same keys from its prompt.
    await _refreshStoredStyle();
    if (epoch != _loadEpoch) return;
    if (mem == null || !mem.ready) return;
    try {
      // Load the whole stored conversation: the context budget decides
      // what reaches the model, not this query. (A 60-message load used to be
      // one of the three caps that lost the start of a long chat.)
      final history = await mem.recentChat(
        limit: 5000,
        conversation: conversation,
      );
      if (!mounted || epoch != _loadEpoch) return;
      setState(() => _messages = history);
      _jumpToEnd();
      // The metadata is best-effort on purpose: a store that has a transcript
      // but not (yet) the newer tables must still show the transcript rather
      // than losing it to one failed lookup.
      try {
        final meta = await mem.conversationMeta(conversation);
        final changes = await mem.recentChanges(
          conversation: conversation,
          limit: 30,
        );
        if (!mounted || epoch != _loadEpoch) return;
        setState(() {
          _changes = changes;
          _storedSummary = (meta?['summary'] ?? '').toString();
          // Rebuild the structured state from the transcript, so a conversation
          // reopened after a restart still knows what it was about.
          // Deterministic replay - not a model recollection.
          _state = SessionState.decode((meta?['stateJson'] ?? '{}').toString());
          for (final message in history) {
            _state.observe(message);
          }
          _state.withChanges(changes);
          _useInitialFileAnalysis();
          _capturePath = _state.capturePath;
          if (_chat != null) _chat = _withTools(_chat!);
          // The file this conversation produced, and the plan it came from:
          // without these, "edit it" after a restart has nothing to point at
          // and quietly builds a second file instead.
          _artifactPath = _state.artifactPath;
          _artifactName = _state.artifactName;
          _artifactUpdatedAt = _state.artifactUpdatedAt;
          final saved = _state.intentJson.trim();
          if (saved.isNotEmpty) {
            try {
              final decoded = jsonDecode(saved);
              if (decoded is Map) {
                // The saved plan is redacted, so an account it names comes
                // back without its password. Credentials come from the OS
                // keychain; transcripts on disk remain redacted.
                _lastIntent = NetworkIntent.recoverRedactedSecrets(
                  NetworkIntent.fromJson(Map<String, dynamic>.from(decoded)),
                  history
                      .where((m) => m.role == 'user')
                      .map((m) => m.text)
                      .join('\n'),
                );
                // The saved plan belongs to this conversation's last turn.
                _understoodOk = true;
              }
            } catch (_) {
              // A plan that will not decode is a plan to rebuild, not a crash.
            }
          }
          // The standing plan's own words travel with the state: a count
          // correction or addition on a REOPENED conversation merges against
          // this brief. Without it the merge declines (nothing to re-read)
          // and the correction's fragment replaced the whole lab.
          _previousIntent = _lastIntent;
          _previousBrief = _state.lastBrief;
          if (_previousBrief.isEmpty && _lastIntent != null) {
            // Older states: the plan's first note carries the brief it was
            // parsed from (redacted, which is what merges read anyway).
            for (final note in _lastIntent!.notes) {
              if (note.startsWith('parsed offline from: ')) {
                _previousBrief = note.substring('parsed offline from: '.length);
                break;
              }
            }
          }
          _lastBrief = _previousBrief;
          // The brief travels with the state: a reopened conversation still
          // knows what was settled and what is still open.
          final savedBrief = _state.briefJson.trim();
          if (savedBrief.isNotEmpty) {
            try {
              final decoded = jsonDecode(savedBrief);
              if (decoded is Map) {
                _brief = DesignBrief.fromJson(
                  Map<String, dynamic>.from(decoded),
                );
              }
            } catch (_) {
              // A corrupt brief is re-established by the conversation.
            }
          }
        });
        _publishActiveContext(conversationId: conversation);
        await _refreshArtifactClaims();
        // Restore the file and conversation immediately. A slow/unavailable
        // keychain must not leave "edit it" pointing at an empty session.
        final loadedIntent = _lastIntent;
        if (loadedIntent != null) {
          final credentials = await SecretVault.load(conversation);
          if (!mounted ||
              epoch != _loadEpoch ||
              !identical(_lastIntent, loadedIntent)) {
            return;
          }
          if (credentials.isNotEmpty) {
            setState(() {
              _lastIntent = NetworkIntent.recoverRedactedSecrets(
                NetworkIntent.fromJson(
                  SecretVault.inject(loadedIntent.toJson(), credentials),
                ),
                credentials['brief'] ?? '',
              );
            });
            _publishActiveContext(conversationId: conversation);
          }
        }
      } catch (_) {}
    } catch (_) {}
  }

  void _useInitialFileAnalysis() {
    final analysis = widget.initialFileAnalysis;
    if (analysis == null || _conversation != widget.initialProject) return;
    _capturePath = '${analysis['path'] ?? ''}';
    _state.withCaptureAnalysis(
      path: _capturePath,
      name: '${analysis['name'] ?? ''}',
      analysisJson: jsonEncode(analysis),
    );
  }

  /// What a window belongs to: the endpoint that serves it, the model loaded
  /// on it, and the user's own override. Any of the three changing makes the
  /// probed number wrong, and a stale window is felt exactly like the memory
  /// bug - the chat would keep planning against a window the runtime no longer
  /// allocates.
  static String _windowIdentity(SettingsService settings) =>
      '${settings.providerConfig.baseUrl}|${settings.providerConfig.model}|'
      '${settings.runtimeWindow}';

  /// Re-probe in the background when the identity changed. The user just
  /// pinned a window, or switched model; the chip must not keep showing the
  /// old one.
  void _syncWindow(SettingsService settings) {
    final key = _windowIdentity(settings);
    if (key == _windowKey) return;
    _windowKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final window = await _probeWindow(
        settings.providerConfig.baseUrl,
        settings,
      );
      if (!mounted) return;
      setState(() => _window = window);
    });
  }

  /// Ask the local runtime how much context it allocates, and fall back to a
  /// conservative assumption when it will not say. Never throws, never blocks
  /// the UI for more than the probe timeout.
  Future<RuntimeWindow> _probeWindow(
    String baseUrl,
    SettingsService settings,
  ) async {
    final manual = settings.runtimeWindow;
    if (manual > 0) {
      return RuntimeWindow(
        tokens: manual,
        source: 'Settings (manual)',
        certain: true,
      );
    }
    if (!RuntimeWindowProbe.isLocal(baseUrl)) {
      return RuntimeWindowProbe.resolve(baseUrl: baseUrl);
    }
    try {
      final probed = await RuntimeWindowProbe.probe(
        baseUrl: baseUrl,
        model: settings.providerConfig.model,
      );
      return RuntimeWindowProbe.resolve(baseUrl: baseUrl, probed: probed);
    } catch (_) {
      return RuntimeWindowProbe.resolve(baseUrl: baseUrl);
    }
  }

  /// The provider facade, carrying the runtime window so the planner fits the
  /// request to what the model will really hold.
  ProviderChatService _buildChat(SettingsService settings) => _withTools(
    widget.providerChatServiceOverride ??
        ProviderChatService(
          config: settings.providerConfig,
          geminiKey: _geminiKey,
          openaiKey: _openAiKey,
          contextTokens: _contextTokens,
          runtimeWindowTokens: _window.tokens,
          runtimeWindowSource: _window.source,
          runtimeWindowAssumed: _window.isAssumed,
          logRequests: settings.contextDebug,
        ),
  );

  /// The memory store opened after this screen mounted. Reload once so the
  /// stored transcript and conversation state appear without a manual switch.
  void _onMemoryChanged() {
    // The stored style ("Shorter answers" / "Less formal") may have changed
    // - from the Settings panel or the per-message feedback menu. Refresh
    // the cache the offline path reads on every turn; the one-shot readiness
    // handling below stays untouched.
    unawaited(_refreshStoredStyle());
    if (_memoryReadyHandled) return;
    final memory = _memoryRef;
    if (memory == null || !memory.ready || !mounted) return;
    _memoryReadyHandled = true;
    unawaited(_load());
  }

  /// The user's stored style, cached for the offline path. The model path
  /// reads these keys fresh from the prompt builder every turn; the offline
  /// answers below are synchronous, so they read the cache instead, and the
  /// cache is refreshed on load and whenever the memory store notifies.
  String _styleTone = '';
  String _styleLength = '';

  Future<void> _refreshStoredStyle() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final tone = await mem.readPref(AssistantVoice.toneKey);
      final length = await mem.readPref(AssistantVoice.lengthKey);
      if (!mounted) return;
      setState(() {
        _styleTone = tone ?? '';
        _styleLength = length ?? '';
      });
    } catch (_) {
      // The default voice is what an unreadable store gets.
    }
  }

  /// Settings changed while this chat was open: the provider, model, key,
  /// target, context budget or private mode may all be different now.
  ///
  /// The screen used to keep the facade it built at mount time, so the composer
  /// could say "OpenAI" while the transcript was still being sent to Gemini, and
  /// a new context limit was displayed but not applied.
  void _onSettingsChanged() {
    final settings = _settings;
    if (settings == null || !mounted) return;
    // The first notification is settings.load() finishing. Until then the
    // facade used the defaults; reload once so the saved provider, key,
    // target and window are applied to the conversation.
    if (settings.loaded && !_settingsReadyHandled) {
      _settingsReadyHandled = true;
      unawaited(_load());
      return;
    }
    final epoch = ++_settingsEpoch;
    // Private mode is a promise that nothing leaves the device: an answer that
    // is already streaming has to stop now rather than finish.
    if (settings.privateMode && _busy) _cancelGeneration();
    _syncWindow(settings);
    Future<void>(() async {
      final live = _settings;
      if (live == null) return;
      // Read both keys every time, and treat a missing one as empty rather than
      // keeping the previous value: a cleared key must stop being used.
      final gemini = await live.getApiKey() ?? '';
      final openAi = await live.getOpenAiKey() ?? '';
      if (!mounted || epoch != _settingsEpoch) return;
      _applyChatConfig(live, gemini: gemini, openAi: openAi);
    });
  }

  void _applyChatConfig(
    SettingsService settings, {
    String? gemini,
    String? openAi,
  }) {
    if (!mounted) return;
    setState(() {
      if (gemini != null) _geminiKey = gemini;
      if (openAi != null) _openAiKey = openAi;
      _target = settings.defaultTarget;
      _contextTokens = settings.contextBudget;
      _liveContext = settings.liveContext;
      _chat = _buildChat(settings);
    });
  }

  /// Reload the sidebar's list (optionally filtered by the search box).
  Future<void> _refreshConversations() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final list = await mem.conversations(query: _conversationQuery);
      if (!mounted) return;
      setState(() => _conversations = list);
    } catch (_) {}
  }

  void _jumpToEnd({bool animate = true}) {
    _unseen = 0;
    _atBottom = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (!animate) {
        _scroll.jumpTo(target);
        return;
      }
      _scroll.animateTo(
        target,
        duration: AppTheme.motionMedium,
        curve: Curves.easeOut,
      );
    });
  }

  /// A new message (or a new chunk of a streaming one) arrived. If the reader
  /// is at the bottom this follows along; if they scrolled up to read, it
  /// leaves the viewport alone and counts what is waiting.
  /// True while the assistant owes an answer: busy, and the last turn is the
  /// user's. That is exactly the window where "typing" is the honest state.
  bool get _waiting => _busy && (_messages.isEmpty || _messages.last.isUser);

  void _noteNewMessage({bool animate = false}) {
    if (_atBottom) {
      _jumpToEnd(animate: animate);
      return;
    }
    if (mounted) setState(() => _unseen++);
  }

  // --- context -----------------------------------------------------------

  /// Everything the model should know before it answers, split into the parts
  /// the context builder allocates separately.
  ///
  /// The split is what makes the budget honest: a section that does not fit is
  /// dropped by name and reported, instead of silently eating the conversation.
  Future<_ContextParts> _buildContext(
    MemoryService? mem,
    String userText,
  ) async {
    await _refreshArtifactClaims();
    var rules = <String>[];
    var prefs = <String, String>{};
    EnvironmentProfile? envProfile;
    if (mem != null && mem.ready) {
      try {
        rules = await mem.plannerRuleTexts();
        prefs = await mem.allPrefs();
        envProfile = await mem.environmentProfile();
      } catch (_) {}
    }
    final svc = _engine();
    // An engine's findings are worth asking for only when an engine answered.
    // The chat already shows the engine's state, and the routes below each
    // carry their own ten-second budget: with nothing listening, every turn
    // waited through those timeouts before the answer could even start.
    final engineUp = EngineStatus.instance.isUp;
    final blockers = engineUp
        ? await svc.blockerLines(project: _project.text.trim())
        : const <String>[];
    final unsupported = engineUp
        ? await svc.provenUnsupported()
        : const <String>[];
    final live = engineUp && _liveContext ? await _liveState(svc) : '';

    // The live run state is the network context; the app's instructions stay
    // in the system prompt where they belong (first, so they are instructions
    // rather than footnotes).
    final network = StringBuffer();
    // The remembered environment, so keyed answers answer for the same
    // person the offline advisor does instead of re-deriving from one
    // message. Stated facts still win: the profile is the fallback, and the
    // prompt says so.
    final envLine = envProfile?.summaryLine ?? '';
    if (envLine.isNotEmpty) {
      network.writeln('## User environment');
      network.writeln(
        '- remembered: $envLine (believe what the user says now over this)',
      );
    }
    if (_project.text.trim().isNotEmpty) {
      network.writeln('## Network in this conversation');
      network.writeln('- project: ${_project.text.trim()}');
    }
    if (_artifactPath.trim().isNotEmpty) {
      network.writeln(
        '- file this conversation produced: $_artifactName '
        '(at $_artifactPath)',
      );
      network.writeln(
        '  "it", "the file", "the project", "the .pkt" mean THAT file. Edit '
        'it in place unless the user asks for a new one, a copy, or a '
        'different name. Never quietly build a second file and leave the '
        'first behind.',
      );
    }
    final intent = _lastIntent;
    if (intent != null) {
      network.writeln(
        '- plan on the table (rev ${intent.revision}): '
        '${HumanLanguage.count(intent.nodes.length, 'device')}, '
        '${HumanLanguage.count(intent.links.length, 'link')}, routing ${intent.routing.isEmpty ? 'none' : intent.routing}',
      );
      final devices = intent.nodes
          .take(14)
          .map((n) => '${n.name}(${n.type})')
          .join(', ');
      network.writeln('- devices: $devices');
      final addressed = intent.addressing
          .take(14)
          .map((a) => '${a.node} ${a.iface}=${a.ipCidr}')
          .join(', ');
      if (addressed.isNotEmpty) network.writeln('- addressing: $addressed');
      if (intent.vlans.isNotEmpty) {
        network.writeln('- VLANs: ${intent.vlans.join(', ')}');
      }
    }
    if (live.trim().isNotEmpty) {
      network.writeln();
      network.writeln(live.trim());
    }

    // The findings are the app's own validator output about that plan - real
    // evidence the model can reason from and cite. They are validated for the
    // SELECTED TARGET, the same one the build gate uses, so the narrative can
    // never report a clean plan that the build card then refuses: validating
    // for the default instead let a 20+ device lab be described as fine and
    // then blocked.
    if (intent != null) {
      try {
        for (final issue in ValidatorService.validate(
          intent,
          target: _target,
        ).take(8)) {
          _state.addFinding(
            '${issue.severity}: ${issue.message}',
            confirmed: issue.severity == 'error',
          );
        }
      } catch (_) {}
    }

    return _ContextParts(
      system:
          '${ChatService.systemContext(target: _target, rulePacks: _rulePackBlock(), learnedRules: rules, preferences: prefs, knownBlockers: blockers, unsupportedCapabilities: unsupported, liveState: '')}\n\n${ResponsePresentation.instruction(_recordedOutcome?.interpretation.responsePreferences ?? ResponsePreferenceReader.read(userText))}',
      network: network.toString(),
      session: _state.promptBlock(userText: userText),
      memories: await _relevantMemories(mem, userText),
      summary: _storedSummary,
    );
  }

  /// Long-term memory (layer 3), retrieved by structured matching.
  ///
  /// Keyword/metadata matching against SQLite - the app's own past runs, the
  /// rules it learned and the corrections it was given - is enough at this
  /// size, works offline and costs nothing per turn. Embeddings would be the
  /// next step only if this measurably fails to find things.
  Future<String> _relevantMemories(MemoryService? mem, String text) async {
    if (mem == null || !mem.ready) return '';
    final words = text
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9./-]+'))
        .where((w) => w.length > 3)
        .take(8)
        .toList();
    if (words.isEmpty) return '';
    try {
      final lines = <String>[];
      final builds = await mem.recentBuilds(limit: 40);
      for (final build in builds) {
        final haystack =
            '${build.projectName} ${build.instruction} ${build.target}'
                .toLowerCase();
        if (!words.any(haystack.contains)) continue;
        lines.add(
          'past build: [${build.target}] ${build.projectName} - '
          '${build.status} - ${_oneline(build.instruction)}'
          '${build.fix == null ? '' : ' (fix: ${_oneline(build.fix!)})'}',
        );
        if (lines.length >= 4) break;
      }
      final attempts = await mem.recentAttempts(limit: 40);
      for (final attempt in attempts) {
        final haystack =
            '${attempt.projectName} ${attempt.instruction} '
                    '${attempt.failureKind ?? ''}'
                .toLowerCase();
        if (!words.any(haystack.contains)) continue;
        lines.add(
          'past run: ${attempt.projectName} ${attempt.status}'
          '${attempt.failureKind == null ? '' : ' - ${attempt.failureKind}'}'
          '${attempt.correction == null ? '' : ' (corrected: ${_oneline(attempt.correction!)})'}',
        );
        if (lines.length >= 6) break;
      }
      if (lines.isEmpty) return '';
      return '## Relevant memories from this install (past sessions)\n'
          'These are real records of earlier work here. Use them when they '
          'apply; the current network data always overrides them.\n'
          '${lines.map((l) => '- $l').join('\n')}';
    } catch (_) {
      return '';
    }
  }

  static String _oneline(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  String _rulePackBlock() {
    try {
      return RulePacksService.packs
          .where(
            (p) => p.targets.contains('all') || p.targets.contains(_target),
          )
          .take(20)
          .map((p) => '- [${p.id}] ${p.rule}')
          .join('\n');
    } catch (_) {
      return '';
    }
  }

  /// The live picture: run counters, the last events, and what is failing.
  /// Best-effort - a stopped sidecar just means no live section.
  Future<String> _liveState(AutopilotService svc) async {
    final sb = StringBuffer();
    try {
      final summary = await svc.runSummary();
      sb.writeln('project: ${_project.text.trim()}');
      sb.writeln('ok: ${summary['ok']}  phase: ${summary['phase']}');
      sb.writeln(
        'devices done=${summary['devices_done']} '
        'skipped=${summary['devices_skipped']}  '
        'errors recovered=${summary['errors_recovered']} '
        'unrecovered=${summary['errors_unrecovered']}  '
        'red links=${summary['links_red']}  '
        'pings failed=${summary['pings_failed']}  '
        'server failures=${summary['srv_failed']}  '
        'CLI blocks=${summary['cli_context_blocks']}',
      );
      final skipped = (summary['known_blockers_skipped'] as List? ?? const []);
      if (skipped.isNotEmpty) {
        sb.writeln('steps the engine gave up on:');
        for (final item in skipped.take(6)) {
          sb.writeln('  - $item');
        }
      }
    } catch (_) {
      sb.writeln('(sidecar run summary unavailable)');
    }
    try {
      final events = await svc.events(limit: 40);
      if (events.isNotEmpty) {
        sb.writeln('recent journal events (oldest first):');
        for (final event in events) {
          final recovered = event['recovered'];
          sb.writeln(
            '  [${event['kind']}] ${event['device'] ?? ''} '
            '${event['detail'] ?? ''}'
            '${recovered == null
                ? ''
                : recovered == true
                ? ' (recovered)'
                : ' (NOT recovered)'}',
          );
        }
      }
    } catch (_) {}
    return sb.toString();
  }

  // --- sending -----------------------------------------------------------

  /// The offline engine for THIS build: the local sidecar on a desktop. A
  /// phone builds with its bundled templates and does not connect to a PC
  /// engine. Remote addresses remain visible for diagnostics but are
  /// unsupported and never receive provider credentials.
  AutopilotService _engine() =>
      AutopilotService(base: _settings?.engineBase ?? 'http://127.0.0.1:5005');

  /// Slash commands keep EVERYTHING in the chat: there is no settings
  /// screen any more, so the key, model and budget are set here.
  Future<bool> _handleCommand(String text) async {
    final lower = text.trim().toLowerCase();
    if (_pending.isEmpty && await _handleSavedCaseCommand(text)) return true;
    if (_pending.isEmpty && ExamReviewRequest.isComparison(text)) {
      if (await _answerFromSavedCase(text)) return true;
      if (_state.examFile.isNotEmpty || _state.captureAnalysisJson.isNotEmpty) {
        final conversation = _conversation;
        final user = await _commitUserTurn(_makeUserTurn(text, const []));
        if (!mounted || conversation != _conversation) return true;
        _state.observe(user);
        await _appendOfflineAnswer(
          _state.fileComparison.isNotEmpty
              ? _state.fileComparison
              : 'Open the reviewed file above, then select the repaired .pkt to compare revisions. The saved file alone cannot confirm that a repair worked.',
        );
        return true;
      }
    }
    final examReview = _pending.isEmpty
        ? ExamReviewRequest.read(text, _messages)
        : null;
    if (examReview != null) {
      final conversation = _conversation;
      PracticeExamAttempt? attempt;
      var target = examReview.target;
      final memory = _memory;
      if (memory != null && memory.ready) {
        try {
          final found = await PracticeExamStore(memory).forReview(examReview);
          attempt = found.attempt;
          target = found.target;
        } catch (_) {
          // An unreadable local attempt is unavailable to chat.
        }
      }
      if (!mounted || conversation != _conversation) return true;
      if (ExamReviewRequest.isExplicit(text) ||
          examReview.reviewedHashes != null ||
          attempt?.finished == true) {
        final user = await _commitUserTurn(_makeUserTurn(text, const []));
        if (!mounted || conversation != _conversation) return true;
        _state.observe(user);
        final grades = attempt?.finished == true
            ? attempt!.grades
            : const <String, LabGrade>{};
        final direct = grades[target.toLowerCase()];
        final candidates = grades.values.where(
          (grade) => grade.results.any(
            (row) =>
                !row.earned &&
                row.objective.title.toLowerCase().contains(
                  target.toLowerCase(),
                ),
          ),
        );
        final grade =
            direct ??
            (grades.length == 1 && target.isEmpty
                ? grades.values.single
                : candidates.length == 1
                ? candidates.single
                : null);
        if (grade != null && attempt != null) {
          if (_state.examFile['hash'] != grade.fileHash) {
            _state.fileComparison = '';
            _state.clearLabCase();
          }
          _state.examFile = {
            'lab': grade.labId,
            'hash': grade.fileHash,
            'name': grade.fileName,
            'attempt': attempt.id,
          };
        }
        await _appendOfflineAnswer(
          attempt?.review(
                target,
                arabic: examReview.arabic,
                reviewedHashes: examReview.reviewedHashes,
              ) ??
              (examReview.arabic
                  ? 'لا توجد محاولة اختبار CCNA محفوظة.'
                  : 'There is no saved CCNA practice exam attempt.'),
        );
        return true;
      }
    }
    if (lower == '/help' || lower == 'help me') {
      _appendSystem(
        'Things you can do right here:\n'
        '- Ask for networking explanations, configuration examples, design '
        'advice, or troubleshooting. No .pkt file is required.\n'
        '- `/guide` or `/steps` - copyable instructions for the current plan; '
        'does not write a file.\n'
        '- Attach a Packet Tracer save (.pkt) with the router button, or '
        'type `/scan C:\\path\\to\\lab.pkt` - I decrypt and audit it '
        'offline, with no Packet Tracer involved.\n'
        '- `/troubleshoot dhcp vlan 20` - diagnose a DHCP issue from the '
        'selected save or a pasted switch configuration.\n'
        '- `/cases` - saved Packet Tracer troubleshooting cases. '
        '`/case <number>` binds this chat to both file revisions, so '
        '"Did that work?" cites their saved comparison.\n'
        '- Approve, Reject or Modify each proposed fix; approved fixes are '
        'edited into a NEW .pkt and encrypted again.\n'
        '- `/build` - compile the plan into a real .pkt offline, with no\n'
        '  Packet Tracer. Works with or without an API key.\n'
        '- `/ledger` - every capture, decision, change and export on record.\n'
        '- `/key <value>` - store the Gemini key without echoing it.\n'
        '- `/model <name>` and `/budget <tokens>` - model and context size.\n'
        '- `/models` - detect what this key can use and pick, with the '
        'latest stable version recommended.\n'
        '- `/skills` - every skill this app has; or just type `/` in the '
        'box for the menu.\n'
        '- `/target <gns3|packet-tracer|cisco-ssh|aws-vpc>` - where new '
        'builds are aimed.\n'
        '- Or just ask a networking question.',
      );
      return true;
    }
    if (lower == '/skills' || lower == '/skill') {
      _appendSystem(SkillCatalog.asMarkdown());
      return true;
    }
    if (lower == '/ledger' ||
        lower == 'ledger' ||
        lower == 'show the ledger' ||
        lower == 'show the audit ledger') {
      await _showLedger();
      return true;
    }
    // The assistant's own suggestion chip says "Build the .pkt", so that exact
    // wording has to be understood: a suggestion the app cannot act on is
    // worse than no suggestion.
    if (lower == '/guide' ||
        lower == '/steps' ||
        ((_lastIntent?.nodes.isNotEmpty ?? false) &&
            GuideRequestReader.matches(text))) {
      await _guideCurrentPlan();
      return true;
    }
    if (lower == '/build' ||
        lower == '/generate' ||
        BuildRequestReader.matches(text)) {
      await _buildCurrentPlan();
      return true;
    }
    if (lower == '/scan' || lower.startsWith('/scan ')) {
      final path = lower == '/scan' ? '' : text.trim().substring(6).trim();
      if (path.isEmpty) {
        _appendSystem(
          'Usage: /scan C:\\path\\to\\lab.pkt - I decrypt and audit it '
          'offline. You can also attach the .pkt with the router button.',
        );
        return true;
      }
      await _scanPkt(path, path.split(RegExp(r'[\\/]')).last);
      return true;
    }
    if (lower.startsWith('/pc')) {
      final settings = _settings;
      if (settings == null) return true;
      if (SettingsService.isMobile) {
        _appendSystem(
          'Remote engine control is not supported on this phone. .pkt files '
          'are built on-device with the bundled templates; live Packet '
          'Tracer control needs the desktop app.',
        );
        return true;
      }
      final arg = text.trim().length > 3 ? text.trim().substring(3).trim() : '';
      if (arg.isEmpty || arg.toLowerCase() == 'status') {
        _appendSystem(
          'Engine: `${settings.engineBase}`.\n'
          'Remote engine addresses are experimental and unsupported. The app '
          'never sends provider keys to another host; run the engine on this '
          'PC for credential handoff and full control.',
        );
        return true;
      }
      await settings.setEngineBase(arg);
      final svc = _engine();
      final up = await svc.healthy;
      _appendSystem(
        up
            ? 'Engine set to `${settings.engineBase}` and it answered. Remote '
                  'control is unsupported and this engine owns its own LLM '
                  'credentials. Attach a .pkt or `/scan <path>`.'
            : 'Engine set to `${settings.engineBase}`, but nothing answered '
                  'there. Remote engines are unsupported; run the engine on '
                  'this PC instead.',
      );
      return true;
    }
    if (lower == '/key' || lower.startsWith('/key ')) {
      final value = lower == '/key' ? '' : text.trim().substring(5).trim();
      if (value.isEmpty) {
        _appendSystem(
          'Usage: /key <value> - stores the Gemini key without echoing it. '
          'Everything except the model works with no key.',
        );
        return true;
      }
      final settings = _settings;
      if (settings == null) return true;
      // Only report success when the key reads back, and never echo any
      // part of the key - not even its last characters.
      final ok = await settings.setApiKey(value);
      _appendSystem(
        value.isEmpty
            ? 'Key cleared. The offline planner, the .pkt tools and .pkt '
                  'generation all still work with no key.'
            : ok
            ? 'Key stored (${value.trim().length} characters) and read back, '
                  'so it will survive a restart. It is never shown again and '
                  'never written into this conversation.'
            : 'This device refused to store the key, so nothing was saved. '
                  'Try again, or carry on without one - everything except the '
                  'model works without a key.',
      );
      return true;
    }
    if (lower == '/model' || lower.startsWith('/model ')) {
      final settings = _settings;
      if (settings == null) return true;
      final name = lower == '/model' ? '' : text.trim().substring(7).trim();
      if (name.isEmpty) {
        _appendSystem(
          'Usage: /model <name> - current: `${settings.model}`. Try '
          '`/models` to detect what this key can use.',
        );
        return true;
      }
      await settings.setModel(name);
      _appendSystem('Model set to $name.');
      return true;
    }
    if (lower == '/models') {
      final settings = _settings;
      if (settings == null) return true;
      if (settings.privateMode) {
        _appendSystem(
          'Private mode is on, so the model list is not detected - that would '
          'send the key to the provider. Turn private mode off in Settings to '
          'use `/models`.',
        );
        return true;
      }
      final key = _geminiKey.trim().isNotEmpty
          ? _geminiKey
          : (await settings.getApiKey() ?? '');
      if (key.trim().isEmpty) {
        _appendSystem(
          'No Gemini key is stored, so there is nothing to detect from. '
          'Save one with `/key <value>` first.',
        );
        return true;
      }
      _appendSystem('Detecting the models this key can use...');
      try {
        final models = await GeminiModelCatalog().fetchFor(key);
        final best = GeminiModelCatalog.recommend(models);
        final lines = StringBuffer()
          ..writeln(
            '**${HumanLanguage.count(models.length, 'chat model')} available '
            'to this key**, best first:',
          )
          ..writeln();
        for (final m in models.take(12)) {
          final mark = m.name == (best?.name ?? '')
              ? ' - **recommended (latest stable)**'
              : m.name == settings.model
              ? ' - **current**'
              : '';
          lines.writeln('- `${m.name}`$mark');
        }
        if (models.length > 12) {
          lines.writeln('- ...and ${models.length - 12} more');
        }
        _appendSystem(lines.toString());
        if (!mounted) return true;
        final chosen = await showGeminiModelPicker(
          context,
          apiKey: key,
          currentModel: settings.model,
        );
        if (chosen != null && chosen.trim().isNotEmpty) {
          await settings.setModel(chosen.trim());
          _appendSystem('Model set to ${chosen.trim()}.');
        }
      } catch (e) {
        _appendSystem(
          'Model detection failed: '
          '${e.toString().replaceFirst('Exception: ', '')}',
        );
      }
      return true;
    }
    if (lower == '/target' || lower.startsWith('/target ')) {
      final settings = _settings;
      final arg = text.trim().substring(7).trim().toLowerCase();
      if (settings == null) return true;
      if (arg.isEmpty) {
        _appendSystem(
          'Usage: /target ${SettingsService.supportedTargets.join('|')}\n'
          'Current target: `$_target`.',
        );
        return true;
      }
      if (!SettingsService.supportedTargets.contains(arg)) {
        _appendSystem(
          'Unknown target `$arg`. I have: '
          '${SettingsService.supportedTargets.join(', ')}.',
        );
        return true;
      }
      await settings.setDefaultTarget(arg);
      if (mounted) setState(() => _target = arg);
      _appendSystem(
        'Target set to `$arg`. New builds aim there, and the model is '
        'told that too.',
      );
      return true;
    }
    if (lower == '/budget' || lower.startsWith('/budget ')) {
      final settings = _settings;
      final value = lower == '/budget'
          ? null
          : int.tryParse(text.trim().substring(8).trim());
      if (settings == null) return true;
      if (value == null) {
        _appendSystem('Usage: /budget 262144  (tokens, 8k..1M)');
        return true;
      }
      await settings.setContextBudget(value);
      setState(() {
        _contextTokens = settings.contextBudget;
        _chat = _withTools(
          ProviderChatService(
            config: settings.providerConfig,
            geminiKey: _geminiKey,
            openaiKey: _openAiKey,
            contextTokens: settings.contextBudget,
          ),
        );
      });
      _appendSystem('Context budget is now $value tokens.');
      return true;
    }
    return false;
  }

  /// Answer from the saved case the conversation is bound to.
  ///
  /// The case id AND both revision hashes must still match. A newer scan of a
  /// different file is named and refused rather than being allowed to reuse an
  /// older comparison.
  Future<bool> _answerFromSavedCase(String text) async {
    final caseId = _state.labCaseId.trim();
    if (caseId.isEmpty) return false;
    final conversation = _conversation;
    final originalHash = _state.labCaseOriginalHash;
    final repairedHash = _state.labCaseRepairedHash;
    final memory = _memory;
    final store = memory != null && memory.ready
        ? SavedLabCaseStore(memory)
        : null;
    bool stillBound() =>
        mounted &&
        conversation == _conversation &&
        caseId == _state.labCaseId &&
        originalHash == _state.labCaseOriginalHash &&
        repairedHash == _state.labCaseRepairedHash;

    SavedLabCase? loaded;
    var readFailed = false;
    try {
      loaded = await store?.byId(caseId);
    } on Object {
      readFailed = true;
    }
    final record = loaded;
    if (!stillBound()) return true;
    final user = await _commitUserTurn(_makeUserTurn(text, const []));
    if (!stillBound()) return true;
    _state.observe(user);
    if (store == null || readFailed) {
      await _appendOfflineAnswer(
        'Local case storage is unavailable. Reopen the saved case when '
        'storage is ready to check both revisions.',
      );
      return true;
    }
    if (record == null) {
      _state
        ..clearLabCase()
        ..examFile = const {};
      await _appendOfflineAnswer(
        'That saved case is no longer in local storage, so there is no '
        'comparison to reuse. Open Practice Labs → Packet Tracer file '
        'workspace and save the case again.',
      );
      return true;
    }
    if (record.originalHash != originalHash ||
        record.repairedHash != repairedHash) {
      await _appendOfflineAnswer(
        'The revisions stored for “${record.name}” have changed. Open the '
        'case again with `/case` before comparing the new revisions.',
      );
      return true;
    }

    final scanName = _state.examFile['name'] ?? _state.captureName;
    final captureHash =
        PktAnalysisChat.decode(
          _state.captureAnalysisJson,
        )?['artifactHash']?.toString() ??
        '';
    final scanHashes = <String>{
      (_state.examFile['hash'] ?? '').trim(),
      captureHash.trim(),
    }..removeWhere((hash) => hash.isEmpty);
    final conflicting = scanHashes.where(
      (hash) => hash != record.originalHash && hash != record.repairedHash,
    );
    if (conflicting.isNotEmpty) {
      final short = conflicting.first.length >= 12
          ? conflicting.first.substring(0, 12)
          : conflicting.first;
      final answer = [
        'This chat is bound to “${record.name}”, which compared exactly:',
        '- Original · `${record.original.name}` · `${record.original.shortHash}`',
        '- Repaired · `${record.repaired.name}` · `${record.repaired.shortHash}`',
        '',
        'The scan currently in this chat is different'
            '${scanName.trim().isEmpty ? '' : ' (`$scanName`)'}'
            ' · `$short`.',
        'I will not reuse the older comparison for a different file. '
            'Open the saved case again with `/case` so both revisions are '
            'checked before I answer.',
      ].join('\n');
      await _appendOfflineAnswer(answer);
      return true;
    }

    final restored = await store.restore(record);
    if (!stillBound()) return true;
    final answer = _savedCaseAnswer(restored);
    _state.fileComparison = '';
    await _appendOfflineAnswer(answer);
    return true;
  }

  String _savedCaseAnswer(LabCaseRestore restored) {
    if (restored.complete) return restored.record.chatAnswer();
    return [
      'Both revisions are needed to recheck this comparison. '
          'Open the saved case above to locate the matching .pkt files.',
      ...restored.notes,
      restored.record.chatAnswer(recordedOnly: true),
    ].join('\n\n');
  }

  /// `/cases` lists saved cases; `/case <number|name|id>` opens one and binds
  /// this conversation to its id and both hashes.
  Future<bool> _handleSavedCaseCommand(String text) async {
    final trimmed = text.trim();
    final lower = trimmed.toLowerCase();
    final isCases = lower == '/cases';
    final isCase = lower == '/case' || lower.startsWith('/case ');
    if (!isCases && !isCase) return false;
    final conversation = _conversation;
    final memory = _memory;
    if (memory == null || !memory.ready) {
      _appendSystem(
        'Local case storage is not ready yet. Try again in a moment.',
      );
      return true;
    }
    final store = SavedLabCaseStore(memory);
    List<SavedLabCase> cases;
    try {
      cases = await store.load();
    } catch (_) {
      if (mounted && conversation == _conversation) {
        _appendSystem('I could not read the saved cases on this device.');
      }
      return true;
    }
    if (!mounted || conversation != _conversation) return true;
    if (cases.isEmpty) {
      _appendSystem(
        'There are no saved troubleshooting cases yet. Open Practice Labs → '
        'Packet Tracer file workspace, generate or open the original, create '
        'the verified repair copy, then choose Save case.',
      );
      return true;
    }
    final arg = trimmed.length > 6 ? trimmed.substring(6).trim() : '';
    if (arg.isEmpty) {
      final list = StringBuffer('Saved troubleshooting cases:\n');
      for (final (index, record) in cases.indexed) {
        list.writeln(
          '${index + 1}. ${record.name} · '
          '${_savedCaseWhen(record.updatedAt)} · '
          '${record.original.shortHash} → ${record.repaired.shortHash}',
        );
      }
      list.writeln(
        '\nOpen one with `/case <number>`; the chat is then bound to that '
        'case id and both revision hashes. Ask “Did that work?” for the '
        'comparison.',
      );
      _appendSystem(list.toString());
      return true;
    }
    SavedLabCase? record;
    final index = int.tryParse(arg);
    if (index != null && index >= 1 && index <= cases.length) {
      record = cases[index - 1];
    } else {
      final matches = cases
          .where(
            (candidate) =>
                candidate.id == arg ||
                candidate.name.toLowerCase() == arg.toLowerCase(),
          )
          .toList();
      if (matches.length > 1) {
        _appendSystem(
          'More than one case is named “$arg”. Use `/cases` to choose '
          'a case by number and revision hashes.',
        );
        return true;
      }
      record = matches.firstOrNull;
    }
    if (record == null) {
      _appendSystem(
        'I could not find “$arg” in the saved cases. Use `/cases` to see the '
        'names and numbers.',
      );
      return true;
    }
    final restored = await store.restore(record);
    if (!mounted || conversation != _conversation) return true;
    final user = await _commitUserTurn(_makeUserTurn(text, const []));
    if (!mounted || conversation != _conversation) return true;
    _capturePath = '';
    _state
        .observe(user)
        .withLabCase(
          caseId: record.id,
          originalHash: record.originalHash,
          repairedHash: record.repairedHash,
        );
    _state.examFile = {
      'lab': record.labId,
      'hash': record.originalHash,
      'name': record.original.name,
    };
    await _appendOfflineAnswer(
      'Opened “${record.name}”.\n\n'
      '${_savedCaseAnswer(restored)}\n\n'
      'Ask “Did that work?” to check the comparison again.',
    );
    return true;
  }

  String _savedCaseWhen(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    final local = parsed.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Widget _reviewedFileBar() {
    final caseId = _state.labCaseId;
    final caseOriginalHash = _state.labCaseOriginalHash;
    final caseRepairedHash = _state.labCaseRepairedHash;
    final exam = _state.examFile;
    final snapshot = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final name = exam['name'] ?? '${snapshot?['name'] ?? ''}';
    if (name.isEmpty) return const SizedBox.shrink();
    final hash = exam['hash'] ?? '${snapshot?['artifactHash'] ?? ''}';
    final version = hash.length >= 12 ? ' · ${hash.substring(0, 12)}' : '';
    final conversation = _conversation;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 1, 12, 6),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ActionChip(
          avatar: const Icon(Icons.find_in_page_outlined, size: 16),
          tooltip: caseId.isNotEmpty
              ? 'Open saved troubleshooting case'
              : 'Open this saved file in the Packet Tracer workspace',
          label: Text(
            caseId.isNotEmpty ? 'Saved case · $name$version' : '$name$version',
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => caseId.isNotEmpty
                  ? LabFileWorkspace(
                      initialCaseId: caseId,
                      initialCaseOriginalHash: caseOriginalHash,
                      initialCaseRepairedHash: caseRepairedHash,
                    )
                  : LabFileWorkspace(
                      lab: GradedLabCatalog.byId(exam['lab'] ?? ''),
                      initialPath: exam.isNotEmpty
                          ? null
                          : '${snapshot?['path'] ?? ''}',
                      initialHash: hash,
                      initialName: name,
                      onComparison: (summary) {
                        if (!mounted || _conversation != conversation) return;
                        final currentScan = PktAnalysisChat.decode(
                          _state.captureAnalysisJson,
                        );
                        final currentHash =
                            _state.examFile['hash'] ??
                            '${currentScan?['artifactHash'] ?? ''}';
                        if (currentHash != hash) return;
                        final store = _memory;
                        setState(() => _state.fileComparison = summary);
                        if (store != null && store.ready) {
                          unawaited(
                            store
                                .setSessionState(conversation, _state.encode())
                                .catchError((Object _) {}),
                          );
                        }
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  void _appendSystem(String text) {
    final turn = ChatMessage(
      role: 'model',
      text: text,
      createdAt: DateTime.now().toIso8601String(),
    );
    if (!mounted) return;
    setState(() => _messages = [..._messages, turn]);
    _jumpToEnd();
  }

  /// Keep the unsent text with the conversation it belongs to.
  ///
  /// Called on every edit, so switching chats cannot carry a draft into the
  /// wrong transcript, and reopening a chat restores what was typed there.
  /// Sending (which clears the box) or deleting the chat removes the entry.
  void _rememberDraft() {
    final conversation = _conversation;
    if (_input.text.isEmpty) {
      _drafts.remove(conversation);
    } else {
      _drafts[conversation] = _input.text;
    }
  }

  /// The "/" menu follows the composer: a leading "/token" with no space
  /// opens it, anything else closes it. A command with arguments ("/scan
  /// C:\\...\") has a space, so the menu steps aside the moment it is used.
  void _onComposerChanged() {
    if (!mounted || _busy) return;
    final matches = SkillCatalog.match(_input.text);
    if (matches.isEmpty && _skillMenu.isEmpty) return;
    setState(() => _skillMenu = matches);
    // The menu inserts a row above the composer, which can cost the field
    // its IME connection; a dropped connection is a keyboard that flickers
    // shut mid-word. The text just changed, so the caret belongs in the
    // composer - keep it there.
    if (matches.isNotEmpty) _composerFocus.requestFocus();
  }

  /// A tapped skill either runs at once (a complete, argument-free slash
  /// command) or lands in the composer to be edited and sent.
  void _useSkill(Skill skill) {
    _input.text = skill.send;
    _input.selection = TextSelection.collapsed(offset: skill.send.length);
    if (mounted) setState(() => _skillMenu = const []);
    if (skill.sendNow) {
      _send();
    } else {
      _composerFocus.requestFocus();
    }
  }

  /// The menu itself: command, what it does, and nothing it cannot do.
  Widget _skillMenuCard() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 268),
      decoration: BoxDecoration(
        color: AppPalette.panelAlt(scheme),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border.all(color: AppPalette.hairline(scheme)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
            child: Row(
              children: [
                Icon(
                  Icons.terminal_outlined,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Skills - tap one; Enter sends',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final skill in _skillMenu.take(8))
                    InkWell(
                      onTap: () => _useSkill(skill),
                      child: Semantics(
                        label: 'Skill: ${skill.title}. ${skill.detail}',
                        button: true,
                        onTap: () => _useSkill(skill),
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (skill.command.trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Text(
                                      skill.command.trim(),
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        skill.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        skill.detail,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickPkt() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choose a Packet Tracer save (.pkt/.pka)',
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      final path = picked.path ?? '';
      if (path.isEmpty) {
        _appendSystem('That picker returned no file path.');
        return;
      }
      await _scanPkt(path, picked.name);
    } catch (e) {
      _appendSystem('Could not open that file: $e');
    }
  }

  /// Give the model the engine's tools, once a capture is in play.
  ///
  /// Before a `.pkt` has been scanned there is nothing for the tools to read,
  /// so chat keeps its plain behaviour. Afterwards the model can look things
  /// up for itself: read tools answer from the engine, and any change it
  /// proposes still goes through the Approve/Reject gate (spec §8).
  ProviderChatService _withTools(ProviderChatService chat) {
    if (_capturePath.trim().isEmpty) {
      chat.toolRuntime = null;
      return chat;
    }
    chat.toolRuntime = ToolRuntime(
      config: chat.config,
      sidecarBase: _settings?.engineBase ?? 'http://127.0.0.1:5005',
      // Resolved per call, not captured here: the sidecar comes back on a new
      // port after a restart, and a tool layer still talking to the old one
      // looks like a dead chat for the rest of the session.
      baseProvider: () => _settings?.engineBase ?? 'http://127.0.0.1:5005',
      geminiKey: _geminiKey,
      openaiKey: _openAiKey,
      capturePath: _capturePath,
    );
    return chat;
  }

  /// Compile the current plan into a real .pkt, offline: no Packet Tracer,
  /// no window, no clicks. Answers in the chat either way, including when the
  /// sidecar is not running or there is no plan yet.
  /// Remember the file a build landed in, so the next turn can say "it".
  ///
  /// Written into the structured state (and from there to SQLite), because a
  /// reopened conversation must still know which file the user means - that is
  /// the whole difference between editing and orphaning a build.
  void _rememberArtifact(String path, {String? name, String? note}) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final stamp = DateTime.now().toIso8601String().substring(0, 19);
    _artifactPath = trimmed;
    _artifactName = (name?.trim().isNotEmpty ?? false)
        ? name!.trim()
        : trimmed.split(RegExp(r'[/\\]')).last;
    _artifactUpdatedAt = stamp;
    _builtNames.add(_artifactName);
    _state.withArtifact(
      trimmed,
      name: _artifactName,
      updatedAt: stamp,
      note: note,
    );
    final intent = _lastIntent;
    if (intent != null) {
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(intent.toJson(includeSecrets: false)));
    }
  }

  /// A known file named in the message ("edit netbuilder-...1236.pkt"): the
  /// request is about THAT file, however it is phrased. Empty when no known
  /// name appears.
  String _resolveNamedArtifact(String text) {
    final lower = text.toLowerCase();
    for (final f in _state.knownArtifacts) {
      if (f.name.isNotEmpty && lower.contains(f.name.toLowerCase())) {
        return f.path;
      }
    }
    return '';
  }

  /// The disambiguation card when this conversation has produced several
  /// files: which one should be changed? Each row carries what is known
  /// about that version - when it was written, and the build's own
  /// verification note - so the choice is informed, not a guess.
  ChatMessage _fileMultiChoiceTurn(
    List<({String path, String name, String at, String note})> files,
  ) {
    final b = StringBuffer(
      'This conversation has produced more than one file - tell me which '
      'one to change:\n',
    );
    for (final f in files.take(3)) {
      final bits = [
        if (f.at.isNotEmpty) 'written ${f.at.replaceFirst('T', ' ')}',
        if (f.note.isNotEmpty) f.note,
      ];
      b.writeln('- ${f.name}${bits.isEmpty ? '' : ' (${bits.join('; ')})'}');
    }
    b.write('\nReply "Edit <file name>", or say "create a new file instead".');
    return ChatMessage(
      role: 'model',
      text: b.toString(),
      createdAt: DateTime.now().toIso8601String(),
    );
  }

  /// The findings that would be baked into the .pkt: exactly the list
  /// [_compilePkt] refuses to build over, computed in one place so the build
  /// card, the chat summary and the build itself cannot disagree about whether
  /// a plan is buildable.
  List<Requirement> get _currentRequirements =>
      RequestCoordinator.requirementsFromSession(_state.requestOutcomeJson);

  BuildReadinessResult _readiness(NetworkIntent? plan) =>
      BuildReadiness.evaluate(
        plan: plan,
        target: 'packet-tracer',
        offlineBuild: true,
        requirements: _currentRequirements,
        interpretation: _recordedOutcome?.interpretation,
        base: _previousIntent,
      );

  List<ValidationIssue> _blockingFindings(NetworkIntent? plan) => plan == null
      ? const <ValidationIssue>[]
      : [
          for (final blocker in _readiness(plan).blockers)
            ValidationIssue(
              'error',
              blocker.reason +
                  (blocker.alternatives.isEmpty
                      ? ''
                      : ' Alternatives: ${blocker.alternatives.join('; ')}'),
            ),
        ];

  BuildActionIdentity _actionIdentity(
    NetworkIntent plan, {
    String output = 'pkt',
  }) => BuildActionIdentity.forPlan(
    plan: plan,
    requirements: _currentRequirements,
    target: output == 'pkt' ? 'packet-tracer' : _target,
    projectId: _conversation,
    output: output,
    outputOptions: {'selectedTarget': _target},
  );

  bool _actionIsCurrent(BuildActionIdentity identity) =>
      mounted &&
      _lastIntent != null &&
      _actionIdentity(_lastIntent!).key == identity.key;

  Future<void> _recordArtifactEvidence(ArtifactEvidenceResult evidence) async {
    if (!_actionIsCurrent(evidence.action)) return;
    final outcome = _recordedOutcome;
    if (outcome == null) return;
    final updated = RequestOutcome(
      interpretation: outcome.interpretation,
      candidatePlan: outcome.candidatePlan,
      changeSet: outcome.changeSet,
      coverage: evidence.coverage,
      clarifications: outcome.clarifications,
      requestedActions: outcome.requestedActions,
      disposition: outcome.disposition,
    );
    final next = SessionState.decode(_state.encode())
      ..requestOutcomeJson = jsonEncode(updated.toJson());
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(evidence.action.projectId, next.encode());
      } catch (_) {
        if (_actionIsCurrent(evidence.action)) {
          _appendSystem(
            'The file was read, but its verification result could not be saved. Re-audit it after reopening.',
          );
        }
        return;
      }
    }
    if (_actionIsCurrent(evidence.action)) {
      setState(() => _state = next);
      _watchArtifact();
    }
  }

  void _watchArtifact() {
    if (_watchedArtifact == _artifactPath) return;
    _artifactWatch?.cancel();
    _artifactWatch = null;
    _watchedArtifact = _artifactPath;
    if (_artifactPath.isEmpty) return;
    final watchedPath = _artifactPath;
    try {
      final file = File(watchedPath).absolute;
      _artifactWatch = file.parent.watch().listen(
        (event) {
          if (!mounted || _artifactPath != watchedPath) return;
          if (File(event.path).absolute.path.toLowerCase() ==
                  file.path.toLowerCase() ||
              event is FileSystemMoveEvent) {
            unawaited(_refreshArtifactClaims());
          }
        },
        onError: (Object _) {
          if (mounted && _artifactPath == watchedPath) {
            unawaited(_refreshArtifactClaims());
          }
        },
      );
    } on FileSystemException {
      // Sandboxed providers may not support watching. Every send still checks
      // the content hash before using previously recorded artifact claims.
    }
  }

  Future<void> _refreshArtifactClaims() {
    final active = _artifactRefresh;
    if (active != null) return active;
    final pending = _refreshArtifactClaimsOnce();
    _artifactRefresh = pending;
    return pending.whenComplete(() {
      if (identical(_artifactRefresh, pending)) _artifactRefresh = null;
    });
  }

  Future<void> _refreshArtifactClaimsOnce() async {
    _watchArtifact();
    final outcome = _recordedOutcome;
    final plan = _lastIntent;
    if (outcome?.coverage == null ||
        plan == null ||
        _artifactPath.isEmpty ||
        !outcome!.coverage!.requirements.any(
          (row) => row.evidence.any((item) => item.artifactHash.isNotEmpty),
        )) {
      return;
    }
    final identity = _actionIdentity(plan);
    final savedPath = _artifactPath;
    final refreshed = await ArtifactEvidenceService.refreshFile(
      coverage: outcome.coverage!,
      currentAction: identity,
      file: File(savedPath),
    );
    if (_artifactPath != savedPath ||
        !_actionIsCurrent(identity) ||
        _recordedOutcome?.interpretation.turnId !=
            outcome.interpretation.turnId) {
      return;
    }
    if (jsonEncode(refreshed.toJson()) ==
        jsonEncode(outcome.coverage!.toJson())) {
      return;
    }
    final updated = RequestOutcome(
      interpretation: outcome.interpretation,
      candidatePlan: outcome.candidatePlan,
      changeSet: outcome.changeSet,
      coverage: refreshed,
      clarifications: outcome.clarifications,
      requestedActions: outcome.requestedActions,
      disposition: outcome.disposition,
    );
    setState(() => _state.requestOutcomeJson = jsonEncode(updated.toJson()));
  }

  /// The build card for ONE plan version.
  ///
  /// The counts, semantic/build revisions and blocking-finding count are
  /// stamped into the payload when the card is written. The card renders from
  /// that snapshot and refuses to run once the plan or its drawing has moved
  /// on, so a build cannot advertise one artifact and compile another.
  ChatAction _buildCardFor(NetworkIntent plan, {String mode = 'new'}) {
    final blocking = _blockingFindings(plan);
    return ChatAction(
      kind: 'pkt_generate',
      summary: 'Build a .pkt from this plan (offline, no Packet Tracer)',
      payload: <String, dynamic>{
        'revision': plan.revision,
        'buildRevision': plan.buildRevision,
        'project': plan.projectName,
        'actionIdentity': _actionIdentity(plan).toJson(),
        'devices': plan.nodes.length,
        'links': plan.links.length,
        'blocking': blocking.length,
        'mode': mode,
        // Each blocking finding with the deterministic fix kind it maps to
        // (null when the finding has no offline repair), so the card can
        // offer one approval-gated "Apply this fix" per finding instead of
        // only the wholesale repair.
        'findings': [
          for (final issue in blocking)
            {
              'message': issue.message,
              'fixKind': PlanRepairService.fixKindFor(issue.message),
            },
        ],
      },
    );
  }

  /// The same plan, as instructions rather than a file.
  ///
  /// Carries the revision for the same reason the build card does: a guide
  /// opened later must describe the plan the user actually tapped, never a
  /// newer plan the conversation has moved on to.
  ChatAction _guideCardFor(NetworkIntent plan) => ChatAction(
    kind: 'build_guide',
    summary: 'Show step-by-step build instructions (no .pkt)',
    payload: <String, dynamic>{
      'revision': plan.revision,
      'project': plan.projectName,
      'devices': plan.nodes.length,
      'links': plan.links.length,
    },
  );

  /// Both ways to act on a finished plan: read the steps, or compile the file.
  List<ChatAction> _planActions(NetworkIntent plan, {String mode = 'new'}) => [
    _guideCardFor(plan),
    _buildCardFor(plan, mode: mode),
  ];

  /// Why this build card must not run right now, or null when it can.
  ///
  /// The reasons are about the plan the CARD describes, never about whatever
  /// plan the screen happens to hold: the card was written for a plan version
  /// that is no longer standing, or that plan still carries findings the
  /// validator says would be baked into the file.
  ///
  /// A card with NO revision stamp is refused outright.  A card that never
  /// recorded which plan it was written for cannot claim to be the current
  /// one, and letting it run is exactly how a card that advertises nothing
  /// silently compiles whatever the conversation has become - the reported
  /// "2 device(s), 0 link(s)" card that built a 17-device lab.
  String? _buildBlockReason(ChatAction action) {
    if (action.kind != 'pkt_generate') return null;
    final plan = _lastIntent;
    if (plan == null) {
      return 'There is no plan on the table any more, so this card has '
          'nothing to compile. Describe the lab again.';
    }
    final stamped = (action.payload['revision'] ?? '').toString();
    if (stamped.isEmpty) {
      return 'I didn\'t build it: this card never recorded which plan it was '
          'written for, so there\'s nothing to trust it against. Ask me to '
          'build the current plan and I\'ll write a fresh card for it '
          '(right now it\'s ${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}).';
    }
    if (stamped != plan.revision) {
      return 'I didn\'t build it: this card was written for an earlier version '
          'of the plan, '
          'and the network has changed since. It now has '
          '${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}. Ask me to build the current plan instead of clicking this card.';
    }
    final stampedBuildRevision = (action.payload['buildRevision'] ?? '')
        .toString();
    if (stampedBuildRevision.isEmpty) {
      return 'Not built: this older card does not record the drawing and '
          'positions it was written for. Ask me to build the current plan '
          'for a fresh card.';
    }
    if (stampedBuildRevision != plan.buildRevision) {
      return 'Not built: the drawing or device positions changed after this '
          'card was written. Ask me to build the current plan instead.';
    }
    final rawIdentity = action.payload['actionIdentity'];
    if (rawIdentity != null) {
      try {
        if (BuildActionIdentity.fromJson(rawIdentity) !=
            _actionIdentity(plan)) {
          return 'Not built: the project, requirements, target or output changed after this card was written. Ask for a fresh build.';
        }
      } on FormatException {
        return 'Not built: this card has an invalid action identity. Ask for a fresh build.';
      }
    } else if (_currentRequirements.isNotEmpty) {
      return 'Not built: this older card does not record the current requirements. Ask for a fresh build.';
    }
    if (!_hasChosenNetworkDesign(plan)) {
      return 'Choose a network design before continuing.';
    }
    final blocking = _blockingFindings(plan);
    if (blocking.isNotEmpty) {
      return 'I didn\'t build it: the plan still has '
          '${HumanLanguage.count(blocking.length, 'problem')} that would be '
          'baked into the .pkt. Fix these first, then ask me to build it.\n\n'
          '${blocking.map((issue) => HumanLanguage.findingLine(issue.severity, issue.message)).join('\n')}';
    }
    return null;
  }

  bool _hasChosenNetworkDesign(NetworkIntent? plan) =>
      plan != null &&
      plan.notes.any((note) => LayoutRequest.styleFromNote(note).isNotEmpty);

  String _chosenNetworkDesign(NetworkIntent? plan) {
    if (plan == null) return '';
    for (final note in plan.notes) {
      final style = LayoutRequest.styleFromNote(note);
      if (style.isNotEmpty) return style;
    }
    return '';
  }

  /// Would a repair run actually change the standing plan?
  ///
  /// The button over a blocked card promises "one tap fixes what can be
  /// fixed". When nothing can be fixed that promise is false, and the tap
  /// lands on the same findings - which is how "fix the plan" became a
  /// button that did nothing no matter how often it was pressed. Repairs are
  /// deterministic and cheap, so the question is answered honestly rather
  /// than assumed.
  bool _repairWouldHelp() {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    return PlanRepairService.repair(plan, target: _target).changes.isNotEmpty;
  }

  /// The "which file did you mean?" answer, shared by the online and keyless
  /// paths so the choice is offered the same way either way.
  ChatMessage _fileChoiceTurn(
    String text, {
    String path = '',
    String name = '',
  }) {
    final resolvedPath = path.trim().isEmpty ? _artifactPath : path.trim();
    final resolvedName = name.trim().isEmpty ? _artifactName : name.trim();
    final shownName = resolvedName.isEmpty
        ? resolvedPath.split(RegExp(r'[/\\]')).last
        : resolvedName;
    final intent = _lastIntent;
    final blocking = _blockingFindings(intent).length;
    return ChatMessage(
      role: 'model',
      text: FileEditIntentReader.choiceText(
        shownName,
        devices: intent?.nodes.length ?? 0,
        links: intent?.links.length ?? 0,
        writtenAt: _artifactUpdatedAt,
      ),
      createdAt: DateTime.now().toIso8601String(),
      actions: FileEditIntentReader.choiceActions(
        path: resolvedPath,
        name: shownName,
        devices: intent?.nodes.length ?? 0,
        links: intent?.links.length ?? 0,
        revision: intent?.revision ?? '',
        project: intent?.projectName ?? '',
        blocking: blocking,
      ),
    );
  }

  /// The drawing a file was written with, from the note this app saved beside
  /// it ("layout: wide"). Empty when the file predates the note.
  String _layoutStyleOf(String path) {
    for (final file in _state.knownArtifacts) {
      if (file.path == path) {
        final style = LayoutRequest.styleFromNote(file.note);
        if (style.isNotEmpty) return style;
      }
    }
    final current = _layout['style'];
    return current is String ? current : 'tree';
  }

  /// The drawing the file on the table has, as the note every reader in the
  /// app understands. Built from what the ENGINE reported it used, not from
  /// what was asked for, so the note can never claim a picture the file does
  /// not have.
  String _layoutNote() {
    final style = '${_layout['style'] ?? 'tree'}';
    final zones = <LayoutZoneRequest>[];
    final raw = _layout['zones'];
    if (raw is List) {
      for (final zone in raw) {
        if (zone is! Map) continue;
        final names = ((zone['side'] as List?) ?? const <dynamic>[])
            .map((e) => '$e')
            .where((e) => e.trim().isNotEmpty)
            .toList();
        if (names.isEmpty) continue;
        zones.add(
          LayoutZoneRequest(names: names, edge: '${zone['edge'] ?? ''}'),
        );
      }
    }
    if (zones.isNotEmpty) {
      return LayoutRequest.noteFor(style, zones: zones);
    }
    final side = ((_layout['side'] as List?) ?? const <dynamic>[])
        .map((e) => '$e')
        .where((e) => e.trim().isNotEmpty)
        .toList();
    return LayoutRequest.noteFor(
      style,
      sideNames: side,
      sideEdge: '${_layout['sideEdge'] ?? 'left'}',
    );
  }

  /// Redraw the file this conversation produced: same network, different
  /// picture.
  ///
  /// The layout is compiled in, not applied on top: the engine places every
  /// device when it writes the file, so "make it look better" without a
  /// different drawing would rewrite the identical coordinates - which is
  /// exactly what made the app look like it was ignoring the request.
  Future<void> _redrawPkt(LayoutRequest request) async {
    final target = _artifactPath.trim().isNotEmpty
        ? _artifactPath
        : (_state.knownArtifacts.isEmpty
              ? ''
              : _state.knownArtifacts.first.path);
    final name = target.trim().isEmpty
        ? _artifactName
        : target.split(RegExp(r'[/\\]')).last;
    // What the plan will actually park, resolved against the plan itself. The
    // reader only knows the words; this is where "the servers" becomes names,
    // and an empty list is a request about devices this plan does not have.
    final parked = _lastIntent == null
        ? const <LayoutZone>[]
        : _resolveZones(request);
    if (parked.isEmpty && request.isGrouped) {
      setState(() {
        _busy = false;
        _status = '';
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'model',
            text:
                'I did not move anything, because this plan has no '
                '**${_requestedDevices(request)}** to move'
                '${request.guessedSide ? ' - and you did not say which devices you meant' : ''}. '
                'Tell me what to move ("move the routers to the right") and '
                'I will redraw it.',
            createdAt: DateTime.now().toIso8601String(),
            source: AiStatus.plannerSource,
          ),
        ];
        _quickReplies = LayoutRequest.optionsFor('tree');
      });
      _jumpToEnd();
      return;
    }
    if (target.trim().isEmpty) {
      // Nothing to redraw yet: persist the drawing choice on the current plan
      // and finish this request here. Sending it through the generic planner
      // again would discard the layout note or offer a build for a layout-only
      // request.
      final previousIntent = _lastIntent;
      final previousIntentJson = _state.intentJson;
      final previousLastBrief = _state.lastBrief;
      final previousBriefJson = _state.briefJson;
      final previousOutcomeJson = _state.requestOutcomeJson;
      final previousLayout = Map<String, dynamic>.from(_layout);
      _rememberLayout(request, parked);
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {
          _lastIntent = previousIntent;
          _layout = previousLayout;
          _state
            ..intentJson = previousIntentJson
            ..lastBrief = previousLastBrief
            ..briefJson = previousBriefJson
            ..requestOutcomeJson = previousOutcomeJson;
          await _appendOfflineAnswer(
            'I could not save that drawing choice, so the previous plan was kept.',
          );
          return;
        }
      }
      final temporaryNote = mem == null || !mem.ready
          ? '\n\nThis conversation is temporary because local storage is unavailable.'
          : '';
      await _appendOfflineAnswer(
        'There is no .pkt yet, so nothing was redrawn. I have noted the '
        'drawing as **${request.style}** — ${request.describe()}; the next '
        'file you build will use it.$temporaryNote',
      );
      if (mounted) {
        setState(() => _quickReplies = _layoutQuickReplies(request.style));
      }
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Redrawing $name (${request.style})...';
    });
    _jumpToEnd();
    _rememberLayout(request, parked);
    final edited = _lastIntent;
    final result = await _compilePkt(
      inPlacePath: target,
      expectedRevision: edited?.revision ?? '',
      layout: request.toPayload(),
    );
    if (!mounted) return;
    // Only claim what was actually asked for. The old wording asserted a
    // rationale ("you already had the default, so I redrew it as X") for any
    // non-explicit turn, including a placement request it had quietly ignored
    // - which is how a redraw that did the wrong thing read as a redraw that
    // did something.
    final why = request.explicitStyle
        ? 'Redrew the diagram as **${request.style}** — ${request.describe()}'
        : 'You did not name a drawing, so I picked a different one: '
              '**${request.style}** — ${request.describe()}';
    final guessedNote = request.guessedSide
        ? '\n\nYou said "to the side" without saying which devices, so I moved '
              'the ${request.sideKinds.join(' and ')}. Name a different set and '
              'I will redraw it.'
        : '';
    setState(() {
      _busy = false;
      _status = '';
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text:
              '$why.\n\n'
              'The network itself is untouched: the same devices, the same '
              'links, the same configuration - only where they sit on the '
              'canvas changed.$guessedNote\n\n${result.text}',
          createdAt: DateTime.now().toIso8601String(),
          actions: <ChatAction>[
            if (_lastIntent != null)
              ChatAction(
                kind: 'layout_preview',
                summary: 'Preview the drawing before opening Packet Tracer',
                payload: <String, dynamic>{'style': request.style},
              ),
            ...result.actions,
          ],
          // The engine's own work, not a model's words - said once, on the
          // turn, instead of in the prose.
          source: AiStatus.plannerSource,
        ),
      ];
      _quickReplies = _layoutQuickReplies(request.style);
    });
    _jumpToEnd();
  }

  /// The devices a request named, in the user's own words, for a message that
  /// has to explain which devices it could not find.
  String _requestedDevices(LayoutRequest request) {
    final kinds = <String>[
      if (request.sideKinds.isNotEmpty) ...request.sideKinds,
      for (final zone in request.zones) ...zone.kinds,
    ];
    final names = <String>[
      if (request.sideNames.isNotEmpty) ...request.sideNames,
      for (final zone in request.zones) ...zone.names,
    ];
    final parts = <String>[
      if (kinds.isNotEmpty) kinds.join(' and '),
      if (names.isNotEmpty) names.join(' and '),
    ];
    return parts.isEmpty ? 'such devices' : parts.join(' or ');
  }

  /// Every group the request sends to an edge, resolved to real device names.
  List<LayoutZone> _resolveZones(LayoutRequest request) {
    final intent = _lastIntent;
    if (intent == null) return const <LayoutZone>[];
    if (request.zones.isNotEmpty) {
      return <LayoutZone>[
        for (final zone in request.zones)
          LayoutZone(
            resolveSideNames(intent, kinds: zone.kinds, names: zone.names),
            edge: zone.edge,
          ),
      ].where((z) => z.side.isNotEmpty).toList();
    }
    final single = resolveSideNames(
      intent,
      kinds: request.sideKinds,
      names: request.sideNames,
    );
    return single.isEmpty
        ? const <LayoutZone>[]
        : <LayoutZone>[LayoutZone(single, edge: request.sideEdge)];
  }

  /// Keep the chosen drawing on the plan itself, not only in this screen's
  /// memory. Without this the choice survived the next edit but not the next
  /// rebuild from another screen, and the lab silently went back to site trees.
  void _rememberLayout(LayoutRequest request, List<LayoutZone> parked) {
    final intent = _lastIntent;
    _layout = <String, dynamic>{
      ...request.toPayload(),
      if (parked.length == 1) ...<String, dynamic>{
        'side': parked.first.side,
        'sideEdge': parked.first.edge,
      },
      if (parked.length > 1)
        'zones': <Map<String, dynamic>>[
          for (final zone in parked)
            <String, dynamic>{'side': zone.side, 'edge': zone.edge},
        ],
    };
    if (intent == null) return;
    final cleaned = [
      for (final n in intent.notes)
        if (!n.toLowerCase().startsWith('layout:')) n,
    ];
    _lastIntent = intent.copyWith(
      layout: const <String, Offset?>{},
      notes: <String>[
        ...cleaned,
        if (parked.isEmpty)
          LayoutRequest.noteFor(request.style)
        else
          LayoutRequest.noteFor(
            request.style,
            zones: <LayoutZoneRequest>[
              for (final zone in parked)
                LayoutZoneRequest(names: zone.side, edge: zone.edge),
            ],
          ),
      ],
    );
    _state
        .withLastBrief(_lastBrief)
        .withIntentJson(jsonEncode(_lastIntent!.toJson(includeSecrets: false)));
  }

  /// The chips under a redraw answer: the other drawings, plus a way to SEE
  /// this one. A drawing nobody can look at before opening Packet Tracer is
  /// the other half of "it just returned the normal one".
  List<String> _layoutQuickReplies(String style) => <String>[
    'Preview this drawing',
    ...LayoutRequest.optionsFor(style),
  ];

  /// "Preview this drawing", "show me the layout", "let me see the picture" -
  /// a request to LOOK at the drawing rather than change it. Read before the
  /// layout reader, which would otherwise treat "drawing" as a vague redraw
  /// request and cycle the style.
  static final RegExp _wantsPreview = RegExp(
    r'^\s*(?:please\s+)?'
    r'(?:show|see|view|look|open|draw|give|let)\s+(?:me\s+)?'
    r'(?:a\s+|the\s+|this\s+|its\s+)*'
    r'(?:preview|picture|image|screen\s*shot|layout|drawing|diagram|topology)'
    r'.*\s*$|'
    r'^\s*(?:preview|show)\s+(?:this|the|me)\b.*$|'
    r'^\s*preview\s+this\s+drawing\s*$',
    caseSensitive: false,
  );

  /// Opens only the design picker. Build requests use this path so selecting
  /// a drawing never creates or rewrites a file as a side effect.
  Future<bool> _chooseNetworkDesignOnly() async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) return false;
    if (PacketTracerModelCompatibility.unsupportedExactModels(
      intent,
    ).isNotEmpty) {
      final group = PacketTracerModelCompatibility.unsupportedExactModels(
        intent,
      ).first;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(PacketTracerModelCompatibility.question(group))),
      );
      return false;
    }
    final chosen = _chosenNetworkDesign(intent);
    final current = chosen.isEmpty ? '${_layout['style'] ?? 'tree'}' : chosen;
    final effective = PacketTracerAdapter.resolveLayoutForEngine(
      intent,
      _layout.isEmpty
          ? PacketTracerAdapter.intentLayoutFromNotes(intent)
          : _layout,
    );
    final zones = <LayoutZone>[
      for (final zone in (effective['zones'] as List? ?? const []))
        if (zone is Map)
          LayoutZone(
            (zone['side'] as List? ?? const []).map((e) => '$e').toList(),
            edge: '${zone['edge'] ?? zone['sideEdge'] ?? 'left'}',
          ),
    ];
    final side = (effective['side'] as List? ?? const <dynamic>[])
        .map((e) => '$e')
        .toList();
    if (zones.isEmpty && side.isNotEmpty) {
      zones.add(LayoutZone(side, edge: '${effective['sideEdge'] ?? 'left'}'));
    }
    final picked = await LayoutGalleryScreen.show(
      context,
      intent: intent,
      currentStyle: LayoutRequest.allStyles.contains(current)
          ? current
          : 'tree',
      side: side.isEmpty ? const <String>['server'] : side,
      zones: zones,
    );
    if (!mounted || picked == null) return false;
    final parked = picked == 'grouped'
        ? zones.isEmpty
              ? <LayoutZone>[
                  const LayoutZone(['server'], edge: 'left'),
                ]
              : zones
        : <LayoutZone>[];
    setState(() {
      _rememberLayout(
        LayoutRequest(style: picked, explicitStyle: true),
        parked
            .map(
              (zone) => LayoutZone(
                resolveSideNames(intent, kinds: zone.side, names: zone.side),
                edge: zone.edge,
              ),
            )
            .toList(),
      );
    });
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    if (!mounted) return false;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Design selected: $picked.'),
        duration: const Duration(seconds: 2),
      ),
    );
    return true;
  }

  /// Opens the gallery on the drawing the plan would be built with, seeded
  /// with the style this conversation is on. Returns false when there is no
  /// plan, because a preview of nothing is worse than saying so.
  Future<bool> _previewLayout(String style) async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) return false;
    final parked = ((_layout['side'] as List?) ?? const <dynamic>[])
        .map((e) => '$e')
        .where((e) => e.trim().isNotEmpty)
        .toList();
    final current = style.isEmpty
        ? '${_layout['style'] ?? PacketTracerAdapter.intentLayoutFromNotes(intent)['style'] ?? 'tree'}'
        : style;
    final effective = PacketTracerAdapter.resolveLayoutForEngine(
      intent,
      _layout.isEmpty
          ? PacketTracerAdapter.intentLayoutFromNotes(intent)
          : _layout,
    );
    final zones = <LayoutZone>[
      for (final zone in (effective['zones'] as List? ?? const []))
        if (zone is Map)
          LayoutZone(
            (zone['side'] as List? ?? const []).map((e) => '$e').toList(),
            edge: '${zone['edge'] ?? zone['sideEdge'] ?? 'left'}',
          ),
    ];
    final side = (effective['side'] as List? ?? parked)
        .map((e) => '$e')
        .toList();
    if (zones.isEmpty && side.isNotEmpty) {
      zones.add(LayoutZone(side, edge: '${effective['sideEdge'] ?? 'left'}'));
    }
    final picked = await LayoutGalleryScreen.show(
      context,
      intent: intent,
      currentStyle: LayoutRequest.allStyles.contains(current)
          ? current
          : 'tree',
      side: side.isEmpty ? const <String>['server'] : side,
      zones: zones,
    );
    if (!mounted) return true;
    // The pick is the choice: whatever style came back from the gallery is
    // what the next build draws. Dropping the return value here used to
    // mean a preview pick silently changed nothing - the user picked a
    // design and the build ignored them.
    if (picked == null) return true;
    final parkedForPick = picked == 'grouped'
        ? (zones.isEmpty
              ? <LayoutZone>[
                  const LayoutZone(['server'], edge: 'left'),
                ]
              : zones)
        : <LayoutZone>[];
    setState(() {
      _rememberLayout(
        LayoutRequest(style: picked, explicitStyle: true),
        parkedForPick
            .map(
              (zone) => LayoutZone(
                resolveSideNames(intent, kinds: zone.side, names: zone.side),
                edge: zone.edge,
              ),
            )
            .toList(),
      );
    });
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    if (!mounted) return true;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('Layout set to "$picked" - the next build uses it.'),
        duration: const Duration(seconds: 2),
      ),
    );
    return true;
  }

  /// Rewrite the file this conversation produced, keeping a backup.
  ///
  /// This is what "edit it" runs: the same plan, written over the same file,
  /// with the sidecar keeping the previous generation beside it.
  Future<void> _editPktInPlace(String path) async {
    if (!mounted) return;
    final knownName = _state.knownArtifacts
        .where((f) => f.path == path)
        .map((f) => f.name)
        .firstWhere((n) => n.trim().isNotEmpty, orElse: () => '');
    // The file being rewritten, named. An answer that says only "editing the
    // file" leaves the user guessing which one, and the point of an edit is
    // that it lands in a file they already have.
    final target = knownName.isNotEmpty
        ? knownName
        : (_artifactName.isEmpty
              ? path.split(RegExp(r'[/\\]')).last
              : _artifactName);
    setState(() {
      _busy = true;
      _status = 'Editing $target (a backup is kept)...';
    });
    _jumpToEnd();
    // What this edit changes, in the user's own terms, taken from the plan
    // before and after: an edit that landed nothing must not look like one
    // that did, and the user asked for a focused change to a network they
    // already have.
    final edited = _lastIntent;
    final delta = edited == null
        ? ''
        : NetworkIntent.planChangeSummary(_previousIntent, edited);
    // An in-place rewrite destroys the file the user already has, so it is
    // held to the same rule as a build card: the plan it writes must be the
    // plan the request was about.  Compiling a plan that had since moved on
    // would overwrite their file with something they never asked for.
    final result = await _compilePkt(
      inPlacePath: path,
      expectedRevision: edited?.revision ?? '',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = '';
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text: delta.isEmpty
              ? 'Editing the file in place: `$target`. The lab itself is '
                    'unchanged.\n\n${result.text}'
              : 'Editing the file in place: `$target`. Change applied: '
                    '$delta.\n\n${result.text}',
          createdAt: DateTime.now().toIso8601String(),
          actions: result.actions,
          source: AiStatus.plannerSource,
        ),
      ];
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  /// True when two paths are the same file, however they are written.
  static bool _samePath(String a, String b) =>
      a.trim().replaceAll('\\', '/').toLowerCase() ==
      b.trim().replaceAll('\\', '/').toLowerCase();

  /// Build the standing plan from a place that has no card of its own (a slash
  /// command, the Capture sheet). The card is minted for the plan that stands
  /// right now, so the same version check and the same blocking-finding check
  /// run - the quick paths do not bypass the gate.
  /// Give the standing plan as instructions, not a file.
  /// Review a pasted running-config: plain-English sections and the classic
  /// mistakes, each with its reason. Deterministic and offline, so the same
  /// paste gets the same review with or without a key - and the standing
  /// plan is never touched by interface lines the parser would have counted
  /// as devices.
  Future<void> _reviewConfigPaste(String text) async {
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask);
    final review = ConfigExplainer.explain(text);
    final closing = review.findings.isEmpty
        ? 'Ask about any line you do not understand, or say "build a lab like '
              'this" and I will plan it.'
        : 'Ask about any finding, or say "build a lab like this" and I will '
              'plan the corrected version.';
    if (!mounted) return;
    setState(() {
      _messages = [
        ..._messages,
        ChatMessage(
          role: 'model',
          text: '',
          createdAt: DateTime.now().toIso8601String(),
          source: AiStatus.plannerSource,
        ),
      ];
    });
    _jumpToEnd();
    final answer = ChatMessage(
      role: 'model',
      text: '${review.toMarkdown()}\n\n$closing',
      createdAt: DateTime.now().toIso8601String(),
      source: AiStatus.plannerSource,
    );
    _state.observe(answer);
    _revealAnswer(
      _messages.last,
      answer.text,
      onDone: () async {
        final mem = _memory;
        if (mem == null || !mem.ready) return;
        try {
          await mem.logChat(answer, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      },
    );
  }

  Future<void> _guideCurrentPlan() async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to explain yet. Describe the network first - for '
        'example "2 routers, 3 switches and 12 PCs" - and then ask for the '
        'build steps.',
      );
      return;
    }
    await _openBuildGuide(plan);
  }

  /// Open the guide card's plan, refusing a card written for another revision.
  Future<String> _showBuildGuide(ChatAction action) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      return 'There is no plan to explain yet.';
    }
    final stamped = (action.payload['revision'] ?? '').toString();
    if (stamped.isNotEmpty && stamped != plan.revision) {
      return 'The plan has changed since this card was written, so the guide '
          'would describe a different network. Ask for the build steps again.';
    }
    await _openBuildGuide(plan);
    return 'Build guide shown.';
  }

  /// Write the guide to the documents folder as Markdown, and return the
  /// path - or null when writing failed. The dialog closes either way: the
  /// copy path never depended on a file existing.
  ///
  /// The name follows the same network naming the .pkt builds use, so a
  /// guide and its compiled file sort together in the folder.
  Future<String?> _saveGuideFile(NetworkIntent plan, String guide) async {
    try {
      // networkFileName answers the .pkt NAME (extension included); the
      // guide borrows the stem only, so the pair still sorts together.
      final base = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: {for (final a in _state.knownArtifacts) a.name, ..._builtNames},
      ).replaceAll(RegExp(r'\.pkt$'), '');
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}${Platform.pathSeparator}output');
      await outDir.create(recursive: true);
      var path = '${outDir.path}${Platform.pathSeparator}guide-$base.md';
      var n = 2;
      while (File(path).existsSync()) {
        path = '${outDir.path}${Platform.pathSeparator}guide-$base-$n.md';
        n++;
      }
      await File(path).writeAsString(guide, flush: true);
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Export the lab report: plan, design review, builds with their
  /// verification notes, the offline scan, and the build guide, as one
  /// Markdown file beside the .pkt files. The report invents nothing -
  /// every section comes from a generator that already ran for the user.
  Future<void> _exportLabReport() async {
    const askText = 'export a lab report';
    final ask = _makeUserTurn(askText, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask);
    if (!mounted) return;
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to report on yet. Describe the network first - '
        'the report assembles the plan, its review, the builds and the '
        'scan, so there has to be one.',
      );
      return;
    }
    String body;
    try {
      body = LabReport.markdown(
        intent: plan,
        target: _target,
        artifacts: [
          for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
        ],
        scanAnalysis: PktAnalysisChat.decode(_state.captureAnalysisJson),
      );
    } catch (e) {
      _appendSystem('Could not compose the report: $e');
      return;
    }
    final path = await _saveReportFile(plan, body);
    _appendSystem(
      path == null
          ? 'The report was composed but could not be saved as a file. '
                'Nothing was lost - ask again after freeing disk space.'
          : '**Lab report saved: `$path`**\n\nIt carries the plan, the '
                'design review, every build with its verification note, the '
                'offline scan findings, and the full build guide - the one '
                'file to hand in or share.',
    );
  }

  /// Write the report under the documents output folder, named for the
  /// network the same way the .pkt and the guide are.
  Future<String?> _saveReportFile(NetworkIntent plan, String body) async {
    try {
      final base = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: {for (final a in _state.knownArtifacts) a.name, ..._builtNames},
      ).replaceAll(RegExp(r'\.pkt$'), '');
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}${Platform.pathSeparator}output');
      await outDir.create(recursive: true);
      var path = '${outDir.path}${Platform.pathSeparator}report-$base.md';
      var n = 2;
      while (File(path).existsSync()) {
        path = '${outDir.path}${Platform.pathSeparator}report-$base-$n.md';
        n++;
      }
      await File(path).writeAsString(body, flush: true);
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Render the guide in a copyable dialog: read it, tick steps off the
  /// verification checklist, copy it, or save it as a Markdown file. No
  /// .pkt is ever written by this path.
  ///
  /// The checklist ticks persist per plan revision in the session state, so
  /// a long build can be put down and picked up; the text copied or saved
  /// always reflects the ticks, because the markdown stays the one truth.
  Future<void> _openBuildGuide(NetworkIntent plan) async {
    final guide = BuildGuide.markdown(plan, target: _target);
    final checks = _guideChecksFor(plan.revision);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          // The text reflects the ticks: what is copied or saved carries
          // exactly the progress the user recorded.
          final rendered = BuildGuide.applyChecks(guide, checks);
          final items = BuildGuide.checklistItems(guide);
          return AlertDialog(
            title: Text(
              'Build guide - ${plan.projectName.trim().isEmpty ? 'network' : plan.projectName}',
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      rendered,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    if (items.isNotEmpty) ...[
                      const SizedBox(height: AppTheme.s8),
                      Text(
                        'Progress (saved with this conversation):',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      for (final item in items)
                        CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          value: checks.contains(item),
                          title: Text(
                            item,
                            style: TextStyle(
                              decoration: checks.contains(item)
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          onChanged: (ticked) {
                            setDialogState(() {
                              ticked == true
                                  ? checks.add(item)
                                  : checks.remove(item);
                            });
                            _persistGuideChecks(plan.revision, checks);
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () => _copyMessage(rendered),
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: const Text('Copy guide'),
              ),
              TextButton.icon(
                onPressed: () async {
                  final path = await _saveGuideFile(plan, rendered);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _appendSystem(
                    path == null
                        ? 'The guide could not be saved as a file. The Copy '
                              'button still puts the whole thing on the '
                              'clipboard.'
                        : 'Guide saved as `$path` - it sits beside your .pkt '
                              'files and opens in any text editor.',
                  );
                },
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Save to file'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The checked checklist steps for one plan revision, or a fresh set.
  /// The set is LIVE: the dialog mutates it and [_persistGuideChecks]
  /// writes it back, so a tick survives a reopen.
  Set<String> _guideChecksFor(String revision) {
    if (_state.guideChecksJson.trim().isEmpty) return <String>{};
    try {
      final v = jsonDecode(_state.guideChecksJson);
      if (v is Map) {
        final list = (v[revision] as List?) ?? const [];
        return {for (final item in list) '$item'};
      }
    } catch (_) {}
    return <String>{};
  }

  /// Write the ticks back into the session state (and the store), keyed by
  /// the plan revision the guide was written for.
  Future<void> _persistGuideChecks(String revision, Set<String> checks) async {
    Map<String, dynamic> all = {};
    if (_state.guideChecksJson.trim().isNotEmpty) {
      try {
        final v = jsonDecode(_state.guideChecksJson);
        if (v is Map) all = Map<String, dynamic>.from(v);
      } catch (_) {}
    }
    if (checks.isEmpty) {
      all.remove(revision);
    } else {
      all[revision] = checks.toList();
    }
    _state.guideChecksJson = all.isEmpty ? '' : jsonEncode(all);
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  Future<void> _buildCurrentPlan({
    bool keepBusy = false,
    String expectedRevision = '',
    bool continueAfterDesignSelection = false,
  }) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to compile yet. Describe the network you want first '
        '- for example "2 routers, 3 switches, 12 PCs and OSPF" - and then '
        'build it. No API key is needed for this.',
      );
      return;
    }
    if (expectedRevision.isNotEmpty && plan.revision != expectedRevision) {
      _appendSystem(
        'The requested build was skipped because the plan changed before it started.',
      );
      return;
    }
    if (!_hasChosenNetworkDesign(plan)) {
      await _chooseNetworkDesignOnly();
      if (!mounted) return;
      final chosen = _lastIntent;
      final style = _chosenNetworkDesign(chosen);
      if (chosen != null && style.isNotEmpty) {
        if (continueAfterDesignSelection) {
          await _buildPktFromPlan(_buildCardFor(chosen), keepBusy: keepBusy);
          return;
        }
        setState(() {
          _messages = [
            ..._messages,
            ChatMessage(
              role: 'model',
              text:
                  'Design selected. The build action is ready for **$style**.',
              createdAt: DateTime.now().toIso8601String(),
              actions: _planActions(chosen),
              source: AiStatus.plannerSource,
            ),
          ];
        });
      } else {
        _appendSystem(
          'Choose a network design to continue. Nothing was built.',
        );
      }
      _jumpToEnd();
      return;
    }
    await _buildPktFromPlan(_buildCardFor(plan), keepBusy: keepBusy);
  }

  /// Compile the plan a build card was written for.
  ///
  /// The card carries both the semantic revision and drawing revision it was
  /// created against. The build refuses when either is stale: clicking an old
  /// card must never quietly compile a different network or layout than the
  /// card described.
  Future<void> _buildPktFromPlan(
    ChatAction action, {
    bool keepBusy = false,
  }) async {
    if (!mounted) return;
    if (_buildInFlight) {
      _appendSystem(
        'A build is already running for this plan. Wait for it to finish, '
        'then start another build if you still need one.',
      );
      return;
    }
    final blocked = _buildBlockReason(action);
    if (blocked != null) {
      setState(() {
        if (!keepBusy) _busy = false;
        _status = keepBusy ? 'Preparing requested outputs...' : '';
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'model',
            text: blocked,
            createdAt: DateTime.now().toIso8601String(),
          ),
        ];
      });
      _jumpToEnd();
      return;
    }
    final buildIdentity = _actionIdentity(_lastIntent!);
    _buildInFlight = true;
    try {
      setState(() {
        _busy = true;
        _status = 'Compiling the plan into a .pkt (no Packet Tracer)...';
      });
      _jumpToEnd();
      final result = await _compilePkt(
        expectedRevision: (action.payload['revision'] ?? '').toString(),
        expectedBuildRevision: (action.payload['buildRevision'] ?? '')
            .toString(),
      );
      if (!_actionIsCurrent(buildIdentity)) return;
      setState(() {
        if (!keepBusy) _busy = false;
        _status = keepBusy ? 'Preparing requested outputs...' : '';
        _messages = [
          ..._messages,
          ChatMessage(
            role: 'model',
            text: result.text,
            createdAt: DateTime.now().toIso8601String(),
            actions: result.actions,
            source: AiStatus.plannerSource,
          ),
        ];
        // A failed build must leave the user holding fix suggestions they can
        // tap - the error alone was a dead end ("Fix the plan" existed as a
        // button only on the blocked-build card, never on an engine failure).
        if (result.text.startsWith('I could not build')) {
          _quickReplies = [
            'fix the plan',
            'add a router',
            'add another switch',
          ];
        }
      });
      _jumpToEnd();
    } finally {
      _buildInFlight = false;
    }
  }

  /// The work behind [_buildPktFromPlan]: returns what to say and which
  /// follow-up actions the answer earned. Never throws - a failure is a
  /// message, because a stack trace in the chat helps nobody.
  ///
  /// [inPlace] rewrites the file this conversation already produced (keeping a
  /// timestamped backup first) instead of writing a new one, which is the
  /// difference between "edit it" and "make me another".
  Future<({String text, List<ChatAction> actions})> _compilePkt({
    String inPlacePath = '',
    String expectedRevision = '',
    String expectedBuildRevision = '',
    Map<String, dynamic>? layout,
  }) async {
    // The drawing this conversation is using. Sticky on purpose: a user who
    // asked for a compact diagram does not want the next edit to silently go
    // back to the default one. EMPTY is not a choice - an empty map handed
    // downstream reads as "the user picked tree", and a note-stamped gallery
    // pick upstream would never be consulted.
    final drawing = layout ?? (_layout.isEmpty ? null : _layout);
    final intent = _lastIntent;
    if (intent == null) {
      // An edit with no plan behind it is the one case where saying nothing
      // about the file is worse than saying the awkward thing: the file is
      // there, this conversation just does not remember what is inside it, and
      // overwriting it from a guess would throw away devices, links and
      // addressing nobody can see from here.
      final name = inPlacePath.trim().isEmpty
          ? ''
          : inPlacePath.split(RegExp(r'[/\\]')).last;
      if (name.isNotEmpty) {
        return (
          text: FileEditIntentReader.noPlanText(name),
          actions: const <ChatAction>[],
        );
      }
      return (
        text:
            'There is no plan to compile yet.\n\n'
            'Describe the network you want - for example "2 routers, 3 '
            'switches, 12 PCs and OSPF" - and then build it. No API key is '
            'needed for this.',
        actions: const <ChatAction>[],
      );
    }
    final buildIdentity = _actionIdentity(intent);
    final buildRequirements = _currentRequirements;
    final buildOutcome = _recordedOutcome;
    // The card the user pressed names the plan version it was written for.
    // Compiling a different one would mean the file, the counts on the card
    // and the plan on the table all describe different networks.
    if (expectedRevision.isNotEmpty && expectedRevision != intent.revision) {
      return (
        text:
            'I didn\'t build this. The card you pressed was written for plan '
            'rev $expectedRevision; the plan is now rev ${intent.revision} '
            '(${HumanLanguage.list([HumanLanguage.count(intent.nodes.length, 'device'), HumanLanguage.count(intent.links.length, 'link')])}). Ask me to build the current plan and I\'ll compile exactly '
            'that - I won\'t compile a different network than the card '
            'promised.',
        actions: const <ChatAction>[],
      );
    }
    if (expectedBuildRevision.isNotEmpty &&
        expectedBuildRevision != intent.buildRevision) {
      return (
        text:
            'I did not build this. The drawing or device positions changed '
            'after this card was written. Ask me to build the current plan '
            'and I will compile that snapshot.',
        actions: const <ChatAction>[],
      );
    }
    // A plan the validator rejects must not be compiled on its way to a real
    // device: the file would carry the same mistakes the report describes, and
    // the report is exactly what a test is judged on.
    final blocking = _blockingFindings(intent);
    if (blocking.isNotEmpty) {
      final errors = blocking
          .where((i) => i.severity == 'error')
          .map((i) => '- ${i.message}')
          .toList();
      final warnings = blocking
          .where((i) => i.severity == 'warning')
          .map((i) => '- ${i.message}')
          .toList();
      return (
        text:
            'I didn\'t build it yet: the plan still has '
            '${HumanLanguage.count(blocking.length, 'finding')} that would end '
            'up in the .pkt.\n\n'
            '${errors.isEmpty ? '' : '**Errors**\n${errors.join('\n')}\n\n'}'
            '${warnings.isEmpty ? '' : '**Warnings**\n${warnings.join('\n')}\n\n'}'
            'Fix these in the brief (or in the network inspector) and ask me '
            'to build it again.',
        actions: const <ChatAction>[],
      );
    }
    final svc = _engine();
    // A phone builds with the bundled template library by default (see
    // SettingsService.preferOnDevicePkt); a desktop keeps the engine first,
    // because its builds also drive the Packet Tracer window. When the
    // on-device route cannot run here - no library and no seed - an engine
    // that IS answering still gets the job, and one that is not gets a word
    // in below.
    final preferOnDevice =
        _settings?.preferOnDevicePkt ?? SettingsService.isMobile;
    // A normal phone build needs no PC request at all. Avoid waiting for a
    // sidecar timeout before doing work the phone can finish locally.
    final engineHealthy = SettingsService.isMobile && preferOnDevice
        ? false
        : await svc.healthy;
    if (!_actionIsCurrent(buildIdentity)) {
      return (
        text: 'Build stopped because the project or request changed.',
        actions: const <ChatAction>[],
      );
    }
    if (preferOnDevice || !engineHealthy) {
      final onDevice = await _compilePktOnDevice(
        intent: intent,
        drawing: drawing,
        engineHealthy: engineHealthy,
      );
      if (onDevice != null) return onDevice;
      if (!engineHealthy) {
        return (
          text: AutopilotService.startHint,
          actions: const <ChatAction>[],
        );
      }
    }
    try {
      final plan = PacketTracerAdapter.autopilotPlan(intent, layout: drawing);
      final preflight = BuildPreflight.lines(
        intent: intent,
        target: 'packet-tracer',
      );
      // An in-place edit writes over the file the user already has; the
      // sidecar keeps a timestamped backup of what was there before.
      final editing = inPlacePath.trim().isNotEmpty;
      var filename = editing
          ? inPlacePath.split(RegExp(r'[\\/]')).last
          // THE FILE IS NAMED FOR THE NETWORK, not for the clock: a name
          // the user picked (or the brief's own words) is findable in a
          // folder full of labs; a timestamp is not.
          : BuildArtifactService.networkFileName(
              plan: intent,
              brief: _lastBrief,
              taken: {
                for (final a in _state.knownArtifacts) a.name,
                ..._builtNames,
              },
            );
      // The session's own name memory is per conversation - a build from
      // BEFORE an app restart (another conversation, same output folder)
      // is not in it, and the engine refuses to overwrite. Retry on that
      // refusal with the next free -N suffix instead of dead-ending.
      Object? lastError;
      String? engineJobId;
      final jobs = PktBuildJobService.instance;
      Map<String, dynamic> res = {};
      for (var attempt = 0; attempt < 6 && res.isEmpty; attempt++) {
        try {
          final generated = jobs.runExclusive(
            identity: buildIdentity,
            build: () => svc.pktGenerate(
              plan,
              filename: filename,
              project: buildIdentity.projectId,
              replace: editing,
            ),
          );
          engineJobId = jobs.currentJobId;
          res = await generated;
        } catch (e) {
          lastError = e;
          final message = e.toString().toLowerCase();
          final existing = RegExp(
            r'refusing to overwrite an existing file: .*[\\/](.+\.pkt)',
          ).firstMatch(message);
          if (existing == null) rethrow;
          final taken = existing.group(1)!;
          final base = taken.endsWith('.pkt')
              ? taken.substring(0, taken.length - 4)
              : taken;
          final suffix = RegExp(r'-(\d+)$').firstMatch(base);
          final next = suffix == null
              ? '$base-2'
              : '${base.substring(0, suffix.start)}-${int.parse(suffix.group(1)!) + 1}';
          filename = '$next.pkt';
        }
      }
      if (res.isEmpty && lastError != null) throw lastError;
      final path = '${res['path'] ?? ''}';
      if (path.isEmpty) {
        return (
          text:
              'The generator ran but reported no file, so nothing was '
              'written.',
          actions: const <ChatAction>[],
        );
      }
      // Saved-file verification is collected for the captured action identity.
      // A late result may remain in history, but cannot update the current chat.
      Map<String, dynamic>? audit;
      try {
        final a = await svc.pktAudit(path, project: buildIdentity.projectId);
        if (a['devices'] is List) audit = a;
      } catch (_) {
        // Not collected; the build message must say so.
      }
      final check = audit == null
          ? null
          : BuildPreflight.compare(
              intent: intent,
              audit: audit,
              builtDevices: (res['devices'] as List?) ?? const [],
            );
      final evidence = ArtifactEvidenceService.completeAudit(
        action: buildIdentity,
        requirements: buildRequirements,
        audit: audit ?? const {},
        planning: CoverageChecker.check(
          plan: intent,
          requirements: buildRequirements,
          target: buildIdentity.target,
        ),
        previousCoverage: buildOutcome?.coverage,
      );
      PktBuildJobService.instance.recordGeneratedFile(
        sourceRecordId: await PlanVersionService.captureBuildPlan(
          memory: _memory,
          intent: intent,
          target: buildIdentity.target,
          instruction: _lastBrief,
          requestOutcome: buildOutcome,
          actionIdentity: buildIdentity,
        ),
        project: intent.projectName,
        filePath: path,
        deviceCount: (res['deviceCount'] as num?)?.toInt() ?? 0,
        linkCount: (res['linkCount'] as num?)?.toInt() ?? 0,
        planRevision: intent.revision,
        planJson: jsonEncode(intent.toPlannerJson()),
        actionIdentity: buildIdentity,
        artifactHash: evidence.artifactHash,
        coverage: evidence.coverage,
        audit: audit,
        report: res,
        expectedJobId: engineJobId,
      );
      if (!_actionIsCurrent(buildIdentity) ||
          jobs.currentJobId != engineJobId) {
        return (
          text:
              'The earlier build produced $path; it is not a result for the current project or request.',
          actions: const <ChatAction>[],
        );
      }
      _capturePath = path;
      final backup = '${res['backupName'] ?? res['backupPath'] ?? ''}';
      final warnings = (res['warnings'] as List?) ?? const [];
      final body = StringBuffer();
      if (editing) {
        body
          ..writeln('**Preflight (checked before compiling)**')
          ..writeln()
          ..writeln(preflight.join('\n'))
          ..writeln()
          ..writeln('**Edited `$_artifactName` in place.**')
          ..writeln()
          ..writeln('- File: `$path`')
          ..writeln(
            '- Devices: ${res['deviceCount'] ?? '?'}, '
            'Cables: ${res['linkCount'] ?? '?'}',
          );
        body.writeln(
          backup.isEmpty
              ? '- The previous build was replaced. Nothing else was created.'
              : '- Your previous build is kept as `$backup`, so this edit is '
                    'reversible.',
        );
        _writeExportStatus(body, res);
        _writeVerification(body, check);
      } else {
        body
          ..writeln('**Preflight (checked before compiling)**')
          ..writeln()
          ..writeln(preflight.join('\n'))
          ..writeln()
          ..writeln('**Built a .pkt from your plan.**')
          ..writeln()
          ..writeln('- File: `$path`')
          ..writeln(
            '- Devices: ${res['deviceCount'] ?? '?'}, '
            'Cables: ${res['linkCount'] ?? '?'}',
          );
        _writeExportStatus(body, res);
        _writeVerification(body, check);
      }
      body.writeln(evidence.lines.join('\n'));
      // Every build is read back and judged against the design rubric, and only
      // the ones that hold together are remembered. This runs after the file
      // exists, so what is reviewed is exactly what was built - not an
      // intention that may not have survived the build.
      final review = DesignReviewer.review(intent);
      DesignMemory.recordBuild(plan: intent, review: review);
      _writeDesignReview(body, intent, review);

      // The engine reports the drawing it actually used, so what the app
      // tells the user matches the file rather than the request.
      final applied = res['layout'];
      if (applied is Map) {
        _layout = Map<String, dynamic>.from(applied);
      }
      if (warnings.isEmpty) {
        body.writeln('- Warnings: none');
      } else {
        body.writeln('- Warnings:');
        for (final w in warnings) {
          body.writeln('    - $w');
        }
      }
      body
        ..writeln()
        ..writeln(
          editing
              ? 'That ran offline - no Packet Tracer, no screen - writing over '
                    'the file you already had. Ask me to change something else '
                    'and it edits the same file again.'
              : 'This ran offline - no Packet Tracer and no screen. The '
                    'plan came from your own words, so the file is the same '
                    'whether or not an API key is set: a key changes how I '
                    'explain things, not what gets built. Open it in Packet '
                    'Tracer to check it, or analyze it here.',
        )
        ..writeln();
      // The file is what "it" means from now on, so the app remembers it -
      // with the verification note, so a later "which file?" question can
      // say what is known about each version.
      _rememberArtifact(
        path,
        note:
            '${evidence.verified ? 'requested artifact properties verified' : 'artifact requirements not fully verified'}'
            '; ${_layoutNote()}${_exportNote(res)}',
      );
      await _recordArtifactEvidence(evidence);
      return (
        text: body.toString(),
        actions: [
          // OPEN IN PACKET TRACER, on the machines that can: the file goes
          // to the OS and the .pkt association hands it to Packet Tracer.
          // On a phone there is no Packet Tracer - the topology preview is
          // the way to see the network there, so no open action. The label
          // follows detection: where Packet Tracer was not found the card
          // says what it actually does (the built-in viewer) instead of
          // promising an application that is not there.
          if (_canOpenFiles)
            ChatAction(
              kind: 'pkt_open',
              summary: _ptInstalled == false
                  ? 'View the network (no Packet Tracer found)'
                  : 'Open in Packet Tracer',
              payload: {
                'path': path,
                'name': path.split(RegExp(r'[\\/]')).last,
                if ('${res['status'] ?? ''}'.isNotEmpty)
                  'exportStatus': res['status'],
                if (res['deviceCount'] != null)
                  'deviceCount': res['deviceCount'],
                if (res['plannedDevices'] != null)
                  'plannedDevices': res['plannedDevices'],
                if (res['linkCount'] != null) 'linkCount': res['linkCount'],
                if (res['plannedLinks'] != null)
                  'plannedLinks': res['plannedLinks'],
                if (res['missingDevices'] is List &&
                    (res['missingDevices'] as List).isNotEmpty)
                  'missingDevices': res['missingDevices'],
                if (res['missingLinks'] is List &&
                    (res['missingLinks'] as List).isNotEmpty)
                  'missingLinks': res['missingLinks'],
                if (res['verification'] is Map)
                  'verification': res['verification'],
                if (warnings.isNotEmpty) 'warnings': warnings,
              },
            ),
          ChatAction(
            kind: 'pkt_scan',
            summary: 'Analyze the generated file',
            payload: {'path': path, 'name': path.split(RegExp(r'[\\/]')).last},
          ),
        ],
      );
    } catch (e) {
      final error = e.toString().replaceFirst('Exception: ', '');
      final fixes = _buildFailureFixes(error);
      return (
        text:
            'I could not build the .pkt: $error\n\n'
            '${fixes.isEmpty ? '' : 'Fixes you can ask me for - each one '
                      'waits for your approval before anything changes:\n'
                      '${fixes.map((f) => '- $f').join('\n')}'}',
        actions: const <ChatAction>[],
      );
    }
  }

  /// What a failed build means in words a fix can act on. Every suggestion
  /// is a sentence the user can type or tap; nothing here changes the plan
  /// by itself.
  static List<String> _buildFailureFixes(String error) {
    final e = error.toLowerCase();
    if (e.contains('incompatible with these connector types') ||
        e.contains('not usable on') ||
        e.contains('no port for')) {
      return [
        'say "add a router" and rebuild - the failing link lands on a '
            'router with a free port',
        'say "use 2911 routers" (or another model) if the brief pinned a '
            'router with too few ports',
        'say "fix the plan" and I re-run the layout and repairs, then offer '
            'the build again',
      ];
    }
    if (e.contains('has only') && e.contains('ports')) {
      return [
        'say "add another switch" and rebuild - the endpoints spread over '
            'the extra ports',
        'say "fix the plan" and I re-run the layout, then offer the build '
            'again',
      ];
    }
    if (e.contains('duplicate') || e.contains('overlap')) {
      return [
        'say "fix the plan" - the repair re-assigns the clashing addresses '
            'and reports what it changed',
      ];
    }
    return [
      'say "fix the plan" and I re-run the layout and repairs, then offer '
          'the build again',
    ];
  }

  /// The phone's route: compile the plan with the bundled template library,
  /// entirely on this device. Same plan JSON as the engine build, same
  /// report sections in the answer, no PC anywhere in the loop.
  ///
  /// Returns null when this device cannot build at all (no bundled library
  /// and no imported seed) but the engine can take the build instead, so the
  /// caller falls through. When the engine is down too, the returned text
  /// names both ways out.
  Future<({String text, List<ChatAction> actions})?> _compilePktOnDevice({
    required NetworkIntent intent,
    required Map<String, dynamic>? drawing,
    required bool engineHealthy,
  }) async {
    final buildIdentity = _actionIdentity(intent);
    final buildRequirements = _currentRequirements;
    final buildOutcome = _recordedOutcome;
    final plan = PacketTracerAdapter.autopilotPlan(intent, layout: drawing);
    final preflight = BuildPreflight.lines(
      intent: intent,
      target: 'packet-tracer',
    );
    // THE FILE IS NAMED FOR THE NETWORK (small-office-ospf.pkt), and the
    // name is checked against the destination folder on disk, so a second
    // build of a different lab never clobbers the first. On-device this is
    // a local check; the engine route dedupes against the session's own
    // artifacts instead.
    var filename = BuildArtifactService.networkFileName(
      plan: intent,
      brief: _lastBrief,
      taken: {..._builtNames, for (final a in _state.knownArtifacts) a.name},
    );
    // WHERE THE FILE GOES. The folder chosen in Settings is the destination
    // when it is one the app can really write to; otherwise the lab is built
    // into app-private storage and offered for export, because a file saved
    // where nobody can browse it is not saved at all.  Resolved INSIDE the
    // try: a folder that cannot even be probed is a destination problem, and
    // must never be able to fail the build.
    // The type is spelled out because the initialiser's `dir: null` infers
    // the record field as `Null`, which is not assignable from the
    // `Directory? dir` that resolveFolder returns - the whole function then
    // fails to compile and the `folder.dir` reads below look dead.
    ({Directory? dir, String why}) folder = (
      dir: null,
      why: 'no folder has been set yet',
    );
    try {
      // Android's SAF directory result is not a writable dart:io path. Keep
      // the generated file private until the user exports it through the
      // system save dialog, which writes via the content resolver.
      final outputDir = SettingsService.isMobile
          ? ''
          : (_settings?.outputDir ?? '');
      folder = await PktExportService.resolveFolder(outputDir);
      // The folder is real: names already ON DISK count as taken too.
      if (folder.dir != null) {
        final onDisk = folder.dir!
            .listSync()
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last.toLowerCase())
            .toSet();
        var n = 2;
        while (onDisk.contains(filename.toLowerCase())) {
          final base = filename.substring(0, filename.length - 4);
          filename = '$base-$n.pkt';
          n += 1;
        }
      }
      final jobs = PktBuildJobService.instance;
      final projectName = _project.text.trim();
      final buildFuture = jobs.start(
        sourceRecordId: await PlanVersionService.captureBuildPlan(
          memory: _memory,
          intent: intent,
          target: buildIdentity.target,
          instruction: _lastBrief,
          requestOutcome: buildOutcome,
          actionIdentity: buildIdentity,
        ),
        project: intent.projectName,
        planRevision: intent.revision,
        planJson: jsonEncode(intent.toPlannerJson()),
        actionIdentity: buildIdentity,
        build: (reportProgress) => OnDevicePktBuilder.buildFromPlan(
          plan: plan,
          appDir: getApplicationDocumentsDirectory,
          filename: filename,
          project: projectName,
          outDir: folder.dir == null ? null : () async => folder.dir!,
          onProgress: reportProgress,
          isCancelled: () => jobs.cancelRequested,
        ),
      );
      final jobId = jobs.currentJobId;
      final built = await buildFuture;
      if (built == null) {
        return (
          text: jobs.status == PktBuildJobStatus.cancelled
              ? 'The phone build was cancelled. You can retry it from the build notice.'
              : jobs.error.isNotEmpty
              ? 'The phone build could not finish: ${jobs.error}'
              : 'That plan has no devices in it, so there is nothing to build.',
          actions: const <ChatAction>[],
        );
      }
      final path = built.file.path;
      final report = built.report ?? const <String, dynamic>{};
      // Verification evidence: read the file we just wrote back through the
      // on-device audit BEFORE claiming the build matches the plan. No
      // audit collected means the message below says "unverified", not
      // "done".
      Map<String, dynamic>? audit;
      try {
        final a = await OnDevicePktBuilder.auditReportInBackground(
          await built.file.readAsBytes(),
          path: path,
          project: buildIdentity.projectId,
        );
        if (a['devices'] is List) audit = a;
      } catch (_) {
        // Not collected; the build message must say so.
      }
      final check = audit == null
          ? null
          : BuildPreflight.compare(
              intent: intent,
              audit: audit,
              builtDevices: (report['devices'] as List?) ?? const [],
            );
      final evidence = ArtifactEvidenceService.completeAudit(
        action: buildIdentity,
        requirements: buildRequirements,
        audit: audit ?? const {},
        planning: CoverageChecker.check(
          plan: intent,
          requirements: buildRequirements,
          target: buildIdentity.target,
        ),
        previousCoverage: buildOutcome?.coverage,
      );
      if (!_actionIsCurrent(buildIdentity)) {
        return (
          text:
              'The earlier build produced $path; it was not applied to the current project or request.',
          actions: const <ChatAction>[],
        );
      }
      jobs.updateEvidence(
        actionIdentity: buildIdentity,
        artifactHash: evidence.artifactHash,
        coverage: evidence.coverage,
        audit: audit,
        jobId: jobId,
      );
      _capturePath = path;
      final warnings = (report['warnings'] as List?) ?? built.warnings;
      final body = StringBuffer()
        ..writeln('**Preflight (checked before compiling)**')
        ..writeln()
        ..writeln(preflight.join('\n'))
        ..writeln()
        ..writeln('**Built a .pkt on this device.**')
        ..writeln()
        ..writeln('- File: `$path`')
        ..writeln(
          '- Devices: ${report['deviceCount'] ?? '?'}, '
          'Cables: ${report['linkCount'] ?? '?'}',
        )
        ..writeln(
          '- Compiled on this device: no Packet Tracer, no PC, nothing '
          'left it.',
        );
      _writeExportStatus(body, report);
      _writeVerification(body, check);
      body.writeln(evidence.lines.join('\n'));
      // Same design review the engine build records, so a phone-built lab
      // is held to the same rubric and remembered the same way.
      final review = DesignReviewer.review(intent);
      DesignMemory.recordBuild(plan: intent, review: review);
      _writeDesignReview(body, intent, review);
      // The build reports the drawing it actually used, so the next edit
      // keeps it.
      final applied = report['layout'];
      if (applied is Map && applied.isNotEmpty) {
        _layout = Map<String, dynamic>.from(applied);
      }
      if (warnings.isEmpty) {
        body.writeln('- Warnings: none');
      } else {
        body.writeln('- Warnings:');
        for (final w in warnings) {
          body.writeln('    - $w');
        }
      }
      body
        ..writeln()
        ..writeln(
          'The plan came from your own words, so the file is the same '
          'whether or not an API key is set. Open it in Packet Tracer on a '
          'PC to check it, or analyze it here.',
        )
        ..writeln()
        ..writeln(
          folder.dir == null
              ? 'This device has no folder set for .pkt files '
                    '(${folder.why}), so the lab was written into the app\'s own '
                    'storage. Tap "Save it to a folder" below to put a copy '
                    'somewhere you can browse, or set a folder in Settings - '
                    'Tools - Settings.'
              : 'It is in the folder you chose, next to your other labs.',
        )
        ..writeln();
      _rememberArtifact(
        path,
        note:
            'built on-device; ${evidence.verified ? 'requested artifact properties verified' : 'artifact requirements not fully verified'}'
            '; ${_layoutNote()}${_exportNote(report)}',
      );
      await _recordArtifactEvidence(evidence);
      return (
        text: body.toString(),
        actions: [
          if (_canOpenFiles && folder.dir != null)
            ChatAction(
              kind: 'pkt_open',
              summary: _ptInstalled == false
                  ? 'View the network (no Packet Tracer found)'
                  : 'Open in Packet Tracer',
              payload: {
                'path': path,
                'name': filename,
                if ('${report['status'] ?? ''}'.isNotEmpty)
                  'exportStatus': report['status'],
                if (report['deviceCount'] != null)
                  'deviceCount': report['deviceCount'],
                if (report['plannedDevices'] != null)
                  'plannedDevices': report['plannedDevices'],
                if (report['linkCount'] != null)
                  'linkCount': report['linkCount'],
                if (report['plannedLinks'] != null)
                  'plannedLinks': report['plannedLinks'],
                if (report['missingDevices'] is List &&
                    (report['missingDevices'] as List).isNotEmpty)
                  'missingDevices': report['missingDevices'],
                if (report['missingLinks'] is List &&
                    (report['missingLinks'] as List).isNotEmpty)
                  'missingLinks': report['missingLinks'],
                if (report['verification'] is Map)
                  'verification': report['verification'],
                if (warnings.isNotEmpty) 'warnings': warnings,
              },
            ),
          ChatAction(
            kind: 'pkt_scan',
            summary: 'Analyze the generated file',
            payload: {'path': path, 'name': filename},
          ),
          if (folder.dir == null)
            ChatAction(
              kind: 'pkt_export',
              summary: 'Save it to a folder you can browse',
              payload: {'path': path, 'name': filename},
            ),
        ],
      );
    } on OnDeviceBuildError catch (e) {
      if (engineHealthy) return null;
      return (
        text:
            '${e.message}\n\nThe engine is not answering either, so this '
            'build needs one of the two: import a seed .pkt in Tools, or '
            'start the local engine on a desktop.',
        actions: const <ChatAction>[],
      );
    } on PktBuildFailure catch (e) {
      if (engineHealthy) return null;
      return (
        text: 'I could not build the .pkt on this device: ${e.message}',
        actions: const <ChatAction>[],
      );
    } catch (e) {
      return (
        text: 'The on-device build failed: $e',
        actions: const <ChatAction>[],
      );
    }
  }

  /// Decrypt and audit a .pkt completely offline: no Packet Tracer, no
  /// window, no clicks. Findings come back as Approve/Reject cards.
  ///
  /// Two readers, chosen by what this platform actually has. A desktop with
  /// the engine answering uses it first, because its report is the one the
  /// repair cards were written against. A phone - and a desktop with no
  /// engine - reads the file here with the same codec that wrote it. The
  /// old flow asked the engine unconditionally, so a phone refused a file it
  /// could decrypt itself, with an error about live Packet Tracer control.
  Future<void> _scanPkt(String path, String name) async {
    final ask = ChatMessage(
      role: 'user',
      text: 'Analyze this capture offline: $name',
      createdAt: DateTime.now().toIso8601String(),
    );
    setState(() {
      _messages = [..._messages, ask];
      _busy = true;
      _status = 'Decrypting and auditing $name (no Packet Tracer)...';
    });
    _jumpToEnd();
    try {
      final svc = _engine();
      final preferOnDevice =
          _settings?.preferOnDevicePkt ?? SettingsService.isMobile;
      // Never wait on a sidecar this platform cannot run: a phone build does
      // its work locally, and an analysis should not cost a timeout first.
      final engineHealthy = SettingsService.isMobile && preferOnDevice
          ? false
          : await svc.healthy;
      Map<String, dynamic>? ident;
      Map<String, dynamic>? report;
      if (!preferOnDevice && engineHealthy) {
        try {
          // Say plainly what the file is before trying to read it: a .pcap
          // gets an explanation, not a decode error.
          ident = await svc.pktIdentify(path);
          if (ident['isPkt'] == true) {
            report = await svc.pktAudit(path, project: _project.text.trim());
          }
        } catch (_) {
          // The engine stopped mid-request. Its error is not the file's
          // fault, so fall through to this device's own reader.
          report = null;
        }
      }
      final what = ident ?? await PktCaptureAnalysis.identify(path, name: name);
      if (what['isPkt'] != true) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _status = '';
        });
        _appendSystem('${what['message'] ?? 'That file is not a .pkt save.'}');
        return;
      }
      final audited =
          report ??
          await PktCaptureAnalysis.audit(path, project: _project.text.trim());
      // Keep a bounded snapshot of what the offline scan actually read so
      // follow-up questions can use the same evidence after a restart.
      _capturePath = path;
      // Tools talk to the engine. Handing them to the model on a phone, or
      // against a dead sidecar, would only produce failed calls.
      if (_chat != null && engineHealthy) _chat = _withTools(_chat!);
      final analysis = PktAnalysisChat.snapshot(
        audited,
        path: path,
        name: name,
      );
      final analysisJson = jsonEncode(analysis);
      final turn = ChatMessage(
        role: 'model',
        text: _auditText(audited, name, path),
        createdAt: DateTime.now().toIso8601String(),
        // The scan is a report; this card turns it into the lab. The whole
        // guide/build/edit machinery only works on a standing plan, and the
        // import service can make one from exactly this file.
        actions: [
          ChatAction(
            kind: 'pkt_import_plan',
            summary: 'Make this file the lab this conversation edits',
            payload: {'path': path, 'name': name},
          ),
        ],
      );
      if (!mounted) return;
      _state
          .withCaptureAnalysis(
            path: path,
            name: name,
            analysisJson: analysisJson,
          )
          .observe(ask)
          .observe(turn);
      setState(() {
        _busy = false;
        _status = '';
        _messages = [..._messages, turn];
        _quickReplies = [
          'Troubleshoot DHCP',
          'Why does shutdown matter here?',
          'What should I fix first?',
        ];
      });
      _jumpToEnd();
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.ensureConversation(
            _conversation,
            project: _project.text.trim(),
          );
          await mem.logChat(ask, conversation: _conversation);
          await mem.logChat(turn, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = '';
      });
      _appendSystem(
        'Could not read $name: '
        '${e.toString().replaceFirst('Exception: ', '')}.\n\n'
        'The file may be truncated or saved in a format this reader does not '
        'know. Open it in Packet Tracer once and use File > Save As to write '
        'a fresh .pkt, then pick that.',
      );
    }
  }

  String _auditText(Map<String, dynamic> report, String name, String path) {
    return PktAnalysisChat.reportText(
      PktAnalysisChat.snapshot(report, path: path, name: name),
    );
  }

  Future<void> _runDhcpTroubleshooting(
    String text,
    DhcpTroubleshooter request,
  ) async {
    final conversation = _conversation;
    final generation = _generation.begin();
    final capture = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final path = (capture?['path'] as String? ?? '').trim();
    final name = (capture?['name'] as String? ?? '').trim();
    // The diagnosis uses the paste locally, without keeping its raw device
    // configuration in the transcript or in future model context.
    final userText = request.configPaste.isEmpty
        ? text
        : '${text.split('\n').first}\n\n'
              '${request.arabic ? 'فُحص النص الملصق على هذا الجهاز.' : 'Reviewed pasted evidence on this device.'}';
    final user = _makeUserTurn(NetworkIntent.redactSecrets(userText), const []);
    setState(() {
      _busy = true;
      _status = request.arabic
          ? 'جارٍ فحص إعداد DHCP…'
          : 'Checking DHCP evidence…';
    });
    await _commitUserTurn(user);
    if (!mounted ||
        conversation != _conversation ||
        !_generation.isCurrent(generation)) {
      return;
    }
    _state.observe(user);

    var answer = request.missingEvidence;
    if (request.configPaste.isNotEmpty) {
      answer = request.reviewPaste();
    } else if (path.isNotEmpty) {
      try {
        // Audit the exact saved bytes locally. The sidecar's general scan
        // doesn't include all the interface configuration DHCP needs.
        final audit = await PktCaptureAnalysis.audit(
          path,
          includeConfigs: true,
        );
        answer = request.review(
          LabEvidence.fromAudit(audit),
          fileName: name.isEmpty ? 'Packet Tracer save' : name,
          readAt: audit['generated'] as String? ?? '',
        );
      } catch (_) {
        answer = request.arabic
            ? 'تعذّرت قراءة ملف Packet Tracer المحفوظ. أرفقه مجدداً ثم أعد فحص DHCP.'
            : 'I couldn’t read the selected Packet Tracer save. Attach it again '
                  'and rerun the DHCP check.';
      }
    }
    if (!mounted ||
        conversation != _conversation ||
        !_generation.isCurrent(generation)) {
      return;
    }
    await _appendOfflineAnswer(answer);
  }

  /// Commit a computed answer as a normal assistant turn: appended to the
  /// transcript, observed, persisted. The caller has already committed the
  /// user's turn and set/cleared [_busy] around its own work.
  Future<void> _appendOfflineAnswer(
    String body, {
    List<ChatAction> actions = const [],
  }) async {
    if (!mounted) return;
    final conversationId = _conversation;
    final turn = ChatMessage(
      role: 'model',
      text: body,
      actions: actions,
      createdAt: DateTime.now().toIso8601String(),
      source: AiStatus.plannerSource,
    );
    setState(() {
      _messages = [..._messages, turn];
      _busy = false;
      _status = '';
    });
    _state.observe(turn);
    final savedStateJson = _state.encode();
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      Object? transcriptSaveError;
      Object? stateSaveError;
      try {
        await mem.logChat(turn, conversation: conversationId);
      } catch (error) {
        transcriptSaveError = error;
      }
      try {
        await mem.setSessionState(conversationId, savedStateJson);
      } catch (error) {
        stateSaveError = error;
      }
      if (transcriptSaveError != null || stateSaveError != null) {
        final notice = transcriptSaveError != null && stateSaveError != null
            ? 'The answer is visible, but it and the conversation state could not be saved.'
            : transcriptSaveError != null
            ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
            : 'The answer is visible, but its final conversation state could not be saved.';
        _reportConversationPersistenceIssue(
          conversationId: conversationId,
          turnCreatedAt: turn.createdAt,
          message: notice,
        );
      }
    }
  }

  /// Perform the ordered deterministic outputs recorded by the coordinator.
  /// The caller reaches this only after the candidate plan envelope has been
  /// saved, so builders and exporters always use the committed snapshot.
  Future<String> _runRequestedActions(
    RequestCoordinatorOutcome outcome,
    int generationToken,
  ) async {
    final actions = outcome.interpretation.requestedActions;
    final results = <String>[];
    final conversationId = outcome.interpretation.conversationId;
    final candidatePlan = outcome.candidate;
    if (candidatePlan == null) {
      return 'The requested outputs were not run because there is no valid plan.';
    }
    var actionPlan = candidatePlan;
    var expectedRevision = actionPlan.revision;

    for (final action in actions) {
      if (!mounted || !_generation.isCurrent(generationToken)) {
        results.add('Stopped before completing every requested output.');
        break;
      }
      if (_conversation != conversationId ||
          _lastIntent?.buildRevision != actionPlan.buildRevision ||
          _lastIntent?.revision != expectedRevision) {
        results.add(
          'Skipped the remaining outputs because the conversation or plan revision changed.',
        );
        break;
      }

      switch (action.kind) {
        case RequestedActionKind.build:
        case RequestedActionKind.exportPacketTracer:
          final pathsBefore = {
            for (final artifact in _state.knownArtifacts) artifact.path,
          };
          final captureBefore = _capturePath;
          try {
            await _buildCurrentPlan(
              keepBusy: true,
              expectedRevision: expectedRevision,
              continueAfterDesignSelection: true,
            );
            final built =
                _state.knownArtifacts.any(
                  (artifact) => !pathsBefore.contains(artifact.path),
                ) ||
                (_capturePath.isNotEmpty && _capturePath != captureBefore);
            final jobs = PktBuildJobService.instance;
            // The reason, not just the outcome: the user already saw the card
            // above, and "not completed" alone never says what to change.
            final failure = jobs.error.trim();
            results.add(
              built
                  ? 'Packet Tracer file: built; see the build result above.'
                  : failure.isNotEmpty
                  ? 'Packet Tracer file: not built - $failure'
                  : jobs.status == PktBuildJobStatus.cancelled
                  ? 'Packet Tracer file: the build was cancelled.'
                  : 'Packet Tracer file: not completed; see the build status above.',
            );
            final currentPlan = _lastIntent;
            if (currentPlan != null) {
              // The build flow may collect the requested drawing style. It is
              // the only local plan update allowed while this action sequence
              // owns the turn; bind later outputs to that resulting revision.
              actionPlan = currentPlan;
              expectedRevision = currentPlan.revision;
            }
          } catch (error) {
            results.add('Packet Tracer file: build failed ($error).');
          }
          break;
        case RequestedActionKind.exportConfiguration:
          results.add(
            await _exportCurrentConfigurations(
              plan: actionPlan,
              expectedRevision: expectedRevision,
              conversationId: conversationId,
              generationToken: generationToken,
              format: action.outputOptions['format'] as String? ?? 'text',
            ),
          );
          break;
        case RequestedActionKind.verify:
        case RequestedActionKind.compare:
        case RequestedActionKind.undo:
        case RequestedActionKind.other:
          results.add(
            'Skipped an output the app cannot perform automatically yet (${action.kind.name}).',
          );
          break;
      }
    }

    return results.join('\n');
  }

  Future<String> _exportCurrentConfigurations({
    required NetworkIntent plan,
    required String expectedRevision,
    required String conversationId,
    required int generationToken,
    String format = 'text',
  }) async {
    if (!mounted ||
        !_generation.isCurrent(generationToken) ||
        _conversation != conversationId ||
        _lastIntent?.revision != expectedRevision ||
        plan.revision != expectedRevision) {
      return 'Configurations: export skipped because the project or plan changed.';
    }
    final exportIdentity = _actionIdentity(plan, output: 'configuration');
    final exportTarget = switch (format) {
      'text' => _target, // An unqualified export keeps the selected target.
      'cisco-ios' => 'cisco-ssh',
      'gns3' => 'gns3',
      'packet-tracer' => 'packet-tracer',
      _ => '',
    };
    if (exportTarget.isEmpty) {
      return 'Configurations: export skipped because the requested format is unsupported.';
    }
    bool current() =>
        mounted &&
        _generation.isCurrent(generationToken) &&
        _conversation == conversationId &&
        _lastIntent != null &&
        _actionIdentity(_lastIntent!, output: 'configuration') ==
            exportIdentity;
    try {
      final rendered = BuildArtifactService.renderLocal(plan, exportTarget);
      final redacted = BuildArtifactService.renderLocalRedacted(
        plan,
        exportTarget,
      );
      final bytes = Uint8List.fromList(utf8.encode(redacted));
      final baseName = BuildArtifactService.networkFileName(
        plan: plan,
        brief: _lastBrief,
        taken: const {},
      ).replaceFirst(RegExp(r'\.pkt$'), '');
      final fileName = '$baseName-configurations.txt';
      final choosePath = widget.configurationExportPathChooserOverride;
      final savedPath = choosePath == null
          ? await FilePicker.platform.saveFile(
              dialogTitle: 'Save network configurations',
              fileName: fileName,
              type: FileType.any,
              bytes: bytes,
            )
          : await choosePath(fileName: fileName);
      if (savedPath == null || savedPath.trim().isEmpty) {
        return 'Configurations: export cancelled; no configuration file was saved.';
      }
      if (!current()) {
        return 'Configurations: the project or plan changed while choosing a destination. No current-plan success was recorded.';
      }
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(savedPath).writeAsBytes(bytes, flush: true);
      }
      if (!current()) {
        return 'Configurations were written for the earlier snapshot; the current project has changed.';
      }
      return 'Configurations: saved to $savedPath.'
          '${redacted == rendered ? '' : ' Sensitive credentials were redacted.'}';
    } catch (error) {
      return 'Configurations: export failed ($error).';
    }
  }

  /// The guided-lab flow: /lab lists, "start the ospf lab" adopts one, and
  /// "check my lab" grades the STANDING PLAN against the lab's steps - the
  /// same validator-grade evidence a build would be judged by, never an
  /// opinion. Progress lives in the session state, so it survives a reopen.
  Future<bool> _handleLab(String text) async {
    final request = LabRequest.read(text);
    if (request == null) return false;
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask, openActivity: true);
    if (!mounted) return true;
    setState(() => _busy = true);
    switch (request.action) {
      case LabAction.list:
        final b = StringBuffer()
          ..writeln(
            '**Guided labs** - say "start the <name> lab", then "check my '
            'lab" any time to grade the standing plan against it:',
          )
          ..writeln();
        for (final lab in LabCatalog.all) {
          b.writeln('- **${lab.title}** - ${lab.blurb}');
        }
        await _appendOfflineAnswer(b.toString());
      case LabAction.start:
        final lab = request.lab;
        if (lab == null) {
          await _appendOfflineAnswer(
            'Which lab? The ones I can grade: '
            '${LabCatalog.all.map((l) => l.title).join(', ')}.',
          );
          break;
        }
        _state.labJson = jsonEncode({'lab': lab.id});
        if (_lastIntent == null) {
          final saved = await LabProgressService(
            context.read<MemoryService>(),
          ).load(lab.id);
          if (saved?['plan'] is Map) {
            _lastIntent = NetworkIntent.fromJson(
              Map<String, dynamic>.from(saved!['plan']),
            );
            _state.intentJson = jsonEncode(_lastIntent!.toPlannerJson());
          }
        }
        final plan = _lastIntent;
        final graded = plan != null && plan.nodes.isNotEmpty
            ? LabGrader.grade(lab, plan).toMarkdown()
            : 'Describe the network first (for example "2 routers, 2 '
                  'switches and 4 PCs"), then say "check my lab" - the grade '
                  'is the standing plan, not a guess.';
        await _appendOfflineAnswer(
          '**Started: ${lab.title}.** ${lab.blurb}\n\n$graded',
        );
      case LabAction.check:
        final labId = _decodeLabId();
        final lab = labId == null ? null : LabCatalog.byId(labId);
        if (lab == null) {
          await _appendOfflineAnswer(
            'No lab is running. Say "/lab" to see the catalog, or "start '
            'the <name> lab" to begin one.',
          );
          break;
        }
        final plan = _lastIntent;
        if (plan == null || plan.nodes.isEmpty) {
          await _appendOfflineAnswer(
            'There is no plan to grade yet - ${lab.title} grades the '
            'standing plan. Describe the network first.',
          );
          break;
        }
        final progress = LabGrader.grade(lab, plan);
        final memory = context.read<MemoryService>();
        if (memory.ready) {
          await LabProgressService(
            memory,
          ).record(lab, plan, hintUsed: !progress.complete);
        }
        await _appendOfflineAnswer(progress.toMarkdown());
      case LabAction.stop:
        if (_decodeLabId() == null) {
          await _appendOfflineAnswer('No lab is running.');
          break;
        }
        _state.labJson = '';
        await _appendOfflineAnswer(
          'Lab closed. The plan stays exactly as it is - say "check my lab" '
          'any time to start grading again.',
        );
    }
    return true;
  }

  /// The id of the lab this conversation is working through, or null.
  String? _decodeLabId() {
    if (_state.labJson.trim().isEmpty) return null;
    try {
      final v = jsonDecode(_state.labJson);
      if (v is Map && '${v['lab'] ?? ''}'.trim().isNotEmpty) {
        return '${v['lab']}';
      }
    } catch (_) {}
    return null;
  }

  /// Compare two scanned files and report what changed.
  ///
  /// Both files are audited fresh by the engine (read-only), so the diff is
  /// evidence about the FILES, not about memory of an earlier scan. Neither
  /// file is modified and neither becomes the standing plan - a comparison
  /// is a question, not an adoption.
  Future<bool> _handleScanDiff(String text) async {
    final capture = PktAnalysisChat.decode(_state.captureAnalysisJson);
    final request = PktScanDiffRequest.read(
      text,
      currentCapturePath: _capturePath,
      currentCaptureName: capture == null ? null : '${capture['name'] ?? ''}',
    );
    if (request == null) return false;
    final ask = _makeUserTurn(text, const []);
    _state.observe(ask).withIntent(_lastIntent);
    await _commitUserTurn(ask, openActivity: true);
    if (!mounted) return true;
    setState(() {
      _busy = true;
      _status = 'Scanning both files (read-only)...';
    });
    String outcome;
    try {
      final svc = _engine();
      for (final side in [request.pathA, request.pathB]) {
        final ident = await svc.pktIdentify(side);
        if (ident['isPkt'] != true) {
          outcome =
              '${side.split(RegExp(r'[\\/]')).last} is not a .pkt save, so '
              'the two cannot be compared. '
              '${ident['message'] ?? ''}';
          await _appendOfflineAnswer(outcome);
          return true;
        }
      }
      final before = PktAnalysisChat.snapshot(
        await svc.pktAudit(request.pathA, project: _project.text.trim()),
        path: request.pathA,
        name: request.nameA,
      );
      final after = PktAnalysisChat.snapshot(
        await svc.pktAudit(request.pathB, project: _project.text.trim()),
        path: request.pathB,
        name: request.nameB,
      );
      final diff = PktScanDiff.diff(before, after);
      outcome = PktScanDiff.toMarkdown(
        diff,
        beforeName: request.nameA,
        afterName: request.nameB,
      );
    } catch (e) {
      outcome =
          'Could not compare the two files: '
          '${e.toString().replaceFirst('Exception: ', '')}';
    }
    await _appendOfflineAnswer(outcome);
    return true;
  }

  /// Turn the scanned file into the standing plan.
  ///
  /// The import is structural: devices, models, cable endpoints and IOS
  /// addresses survive; GUI settings and scenario state may not, and the
  /// reply says so instead of implying a lossless conversion. The source
  /// file is never modified.
  Future<String> _importScannedPlan(ChatAction action) async {
    final path = '${action.payload['path'] ?? _capturePath}'.trim();
    final name =
        '${action.payload['name'] ?? path.split(RegExp(r'[\\/]')).last}';
    if (path.isEmpty) return 'That card has no file path.';
    final previous = _lastIntent;
    final conversation = _conversation;
    final priorState = _state;
    final bytes = await File(path).readAsBytes();
    final imported = PktPlanImportService.fromBytes(
      bytes,
      projectName: name.replaceAll(RegExp(r'\.pkt$'), ''),
      sourceName: name,
    );
    if (!mounted ||
        _conversation != conversation ||
        !identical(_lastIntent, previous) ||
        !identical(_state, priorState)) {
      return 'Import stopped because the selected project changed.';
    }
    final turnId =
        '$conversation-import-${DateTime.now().microsecondsSinceEpoch}';
    final requirements = imported.importedRequirements(
      projectId: conversation,
      turnId: turnId,
    );
    final outcome = RequestOutcome(
      interpretation: RequestInterpretation(
        turnId: turnId,
        conversationId: conversation,
        projectId: conversation,
        basePlanRevision: previous?.revision ?? '',
        mode: RequestMode.edit,
        mutationPolicy: MutationPolicy.commitIfValid,
        requirements: requirements,
      ),
      candidatePlan: imported.intent,
      disposition: RequestDisposition.commit,
      coverage: CoverageChecker.check(
        plan: imported.intent,
        requirements: requirements,
        target: _target,
      ),
      changeSet: previous == null
          ? null
          : PlanChangeSet(
              projectId: conversation,
              baseRevision: previous.revision,
              candidateRevision: imported.intent.revision,
              oldValues: {'plan': previous.toJson(includeSecrets: false)},
              newValues: {
                'plan': imported.intent.toJson(includeSecrets: false),
              },
            ),
    );
    final nextState = SessionState.decode(priorState.encode())
      ..lastBrief = 'the file $name'
      ..intentJson = jsonEncode(imported.intent.toJson(includeSecrets: false))
      ..requestOutcomeJson = jsonEncode(outcome.toJson())
      ..requestOutcomeTurnCreatedAt = '';
    nextState.setPendingQuestions(const []);
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.setSessionState(conversation, nextState.encode());
      } catch (_) {
        return 'The file was read, but the imported project could not be saved. The previous plan is unchanged.';
      }
    }
    if (!mounted ||
        _conversation != conversation ||
        !identical(_lastIntent, previous) ||
        !identical(_state, priorState)) {
      return 'The import belongs to the earlier project; it was not applied to the current selection.';
    }
    setState(() {
      _previousIntent = previous;
      _lastIntent = imported.intent;
      _lastBrief = nextState.lastBrief;
      _state = nextState;
    });
    return PktImportReply.text(imported, fileName: name, replaced: previous);
  }

  /// Write the plan-vs-file verification block from the collected audit.
  ///
  /// "Agrees with the plan" is only ever printed from a real audit of the
  /// written file; without one the line says so in plain words.
  /// Says what applying a design did to the plan, and what the plan is
  /// worth afterwards.
  ///
  /// The re-score is the point. Offering a design without showing that it
  /// made the design better is just a suggestion; showing 62/100 becoming
  /// 88/100 is evidence, and it is the same review the build path uses, so
  /// the two numbers are always comparable.
  void _reportAppliedDesign(
    ({NetworkDesign design, List<String> added, List<String> skipped}) applied,
  ) {
    final before = DesignReviewer.review(_previousIntent ?? _lastIntent!);
    final after = DesignReviewer.review(_lastIntent!);
    final body = StringBuffer()
      ..writeln(
        '**Applied the ${applied.design.name} design.** '
        '${applied.design.blurb}',
      );
    if (applied.added.isNotEmpty) {
      body.writeln('- Added: ${applied.added.join(', ')}.');
    }
    if (applied.skipped.isNotEmpty) {
      body.writeln('- Already there: ${applied.skipped.join(', ')}.');
    }
    final delta = after.score - before.score;
    body.writeln(
      '- Design quality: ${before.score}/100 -> ${after.score}/100'
      '${delta == 0 ? '' : ' (${delta > 0 ? '+' : ''}$delta)'}'
      ' - ${after.verdict}.',
    );
    if (after.headline.isNotEmpty) body.writeln('- ${after.headline}');
    // Everything the design added is now in the standing plan, so the next
    // build compiles it and the preview draws it.
    body.writeln('- Say "build it" to compile this into a .pkt.');
    _appendSystem(body.toString().trimRight());
  }

  void _writeVerification(
    StringBuffer body,
    ({bool verified, List<String> lines})? check,
  ) {
    if (check == null) {
      body.writeln(
        '- Verification: not collected - the file was written but could not '
        'be audited, so the plan-vs-file match is unverified.',
      );
      return;
    }
    for (final line in check.lines) {
      body.writeln(line);
    }
  }

  /// What the generator actually exported, including what it could not.
  ///
  /// The counts alone say a file exists; the status says whether it is the
  /// lab the plan asked for. An incomplete export used to be invisible here,
  /// so a file missing devices read exactly like a complete one.
  void _writeExportStatus(StringBuffer body, Map<String, dynamic> report) {
    for (final line in BuildPreflight.exportStatus(report)) {
      body.writeln(line);
    }
  }

  /// A short export-status suffix for the artifact note, so the file list
  /// remembers a partial export instead of only the verification verdict.
  String _exportNote(Map<String, dynamic> report) {
    final status = '${report['status'] ?? ''}'.trim();
    if (status.isEmpty || status == 'VALID') return '';
    return '; export $status';
  }

  /// The design review of what was just built, written for a person rather
  /// than for a report.
  ///
  /// It says three things in order: how the design held up, what is worth
  /// fixing (worst first), and - when the review found something - which
  /// named designs would address it. The third part is the point of the
  /// whole loop: the review does not just criticise, it points at the designs
  /// in the library that fix what it complained about, and the ones that score
  /// well get remembered for next time.
  void _writeDesignReview(
    StringBuffer body,
    NetworkIntent intent,
    DesignReview review,
  ) {
    body
      ..writeln()
      ..writeln('**Design review: ${review.score}/100 (${review.verdict})**')
      ..writeln()
      ..writeln(review.headline);
    if (review.findings.isEmpty) {
      body
        ..writeln()
        ..writeln('Nothing to fix. ${review.strengths.join('. ')}.');
      return;
    }
    body
      ..writeln()
      ..writeln('- What holds up: ${review.strengths.join('; ')}.');
    for (final f in review.findings.take(4)) {
      final label = switch (f.severity) {
        DesignSeverity.fault => 'Wrong',
        DesignSeverity.gap => 'Missing',
        DesignSeverity.note => 'Worth knowing',
      };
      body.writeln(
        '- $label (${f.area}): ${f.message}'
        '${f.fix.isEmpty ? '' : ' ${f.fix}'}',
      );
    }
    if (review.findings.length > 4) {
      body.writeln('- And ${review.findings.length - 4} more.');
    }

    // The designs that would actually address what the review complained
    // about, best fit first - and what this shape scored last time it was
    // built, which is how a design gets better rather than merely repeated.
    final alternatives = DesignLibrary.suggestionsForReview(intent, review);
    if (alternatives.isEmpty) return;
    final remembered = DesignMemory.recallFor(intent);
    body
      ..writeln()
      ..writeln('Designs that would address this:');
    for (final s in alternatives.take(3)) {
      body.writeln(
        '- **${s.design.name}** - ${s.design.blurb}'
        '${s.reasons.isEmpty ? '' : ' (${s.reasons.join('; ')})'}',
      );
    }
    body.writeln(
      'Ask me to rebuild with one of those and I will apply it to the plan.',
    );
    if (remembered != null) {
      body.writeln(
        'This shape scored ${remembered.bestScore}/100 the last '
        '${remembered.builds == 1 ? 'time' : '${remembered.builds} times'} you '
        'built it.',
      );
    }
  }

  Future<String> _applyPktFix(ChatAction action) async {
    final payload = action.payload;
    final fixes =
        (payload['fixes'] as List?)
            ?.whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList() ??
        [
          <String, dynamic>{
            'id': payload['id'],
            'device': payload['device'],
            'severity': payload['severity'],
            'text': payload['text'],
            'fix_cli': payload['fix_cli'],
          },
        ];
    if (fixes.isEmpty) return 'There are no approved changes in this card.';
    final res = await _engine().pktApplyFixes({
      'path': payload['path'],
      'fixes': fixes,
      'outName': payload['name'],
      'project': _project.text.trim(),
    });
    // Spec §9: do not take the fix at its word. Re-audit the file that came
    // out and check the finding is actually gone before saying it is fixed.
    final verdict = await _verifyRepair(
      beforePath: '${payload['path'] ?? ''}',
      afterPath: '${res['path'] ?? ''}',
      findingIds:
          (payload['findingIds'] as List?)
              ?.map((id) => id.toString())
              .where((id) => id.isNotEmpty)
              .toList() ??
          fixes
              .map((fix) => '${fix['id'] ?? ''}')
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList(),
    );
    final turn = ChatMessage(
      role: 'model',
      text: '${_appliedText(res, fixes)}$verdict',
      actions: [
        ChatAction(
          kind: 'pkt_undo',
          summary: 'Undo this change (restores the save from before it)',
          payload: {'entryId': '${res['entryId'] ?? ''}'},
        ),
        const ChatAction(
          kind: 'ledger',
          summary: 'Show the audit ledger',
          payload: {},
        ),
      ],
      createdAt: DateTime.now().toIso8601String(),
    );
    if (mounted) {
      setState(() => _messages = [..._messages, turn]);
      _jumpToEnd();
    }
    return 'Applied and re-encrypted. The original save was not modified.';
  }

  String _appliedText(
    Map<String, dynamic> res,
    List<Map<String, dynamic>> fixes,
  ) {
    final sha = '${res['sha256'] ?? ''}';
    final devices = fixes
        .map((fix) => '${fix['device'] ?? ''}')
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    final b = StringBuffer()
      ..writeln('**Approved fix applied, and the save was encrypted back.**')
      ..writeln()
      ..writeln('- Devices: ${devices.join(', ')}')
      ..writeln('- Changes approved: ${fixes.length}')
      ..writeln('- Result: `${res['name'] ?? ''}`')
      ..writeln('- Path: `${res['path'] ?? ''}`')
      ..writeln(
        '- SHA-256: `${sha.length >= 16 ? sha.substring(0, 16) : sha}...`',
      )
      ..writeln('- Bytes: ${res['bytes'] ?? '?'}')
      ..writeln();
    for (final d in ((res['diffs'] as List?) ?? const [])) {
      final m = Map<String, dynamic>.from(d as Map);
      b.writeln('**${m['device']}**');
      for (final c in ((m['changes'] as List?) ?? const [])) {
        final row = Map<String, dynamic>.from(c as Map);
        b.writeln('- ${row['section']}: `${row['command']}`');
      }
      for (final line in ((m['diff'] as List?) ?? const [])) {
        b.writeln('    $line');
      }
      b.writeln();
    }
    b.writeln(
      'The original save was NOT modified - this is a new file. '
      'Open it in Packet Tracer, or Undo to go back.',
    );
    return b.toString();
  }

  /// Put a file this conversation built into a folder the user can browse.
  ///
  /// On Android a lab built on-device lives in app-private storage that no
  /// file manager can open, so this hands the real bytes to the system's own
  /// save dialog: the user picks the folder and the file lands there. The
  /// app's copy is left alone - the manifest next to it still identifies the
  /// file as one this app generated.
  Future<String> _exportBuiltPkt(ChatAction action) async {
    final path = '${action.payload['path'] ?? ''}'.trim();
    if (path.isEmpty) return 'That card has no file to save.';
    final file = File(path);
    if (!file.existsSync()) {
      return 'That file is gone from this device ($path).';
    }
    final companion = File('$path.netbuilder.json');
    final result = await PktExportService.saveToChosenFolder(
      file,
      companion: companion.existsSync() ? companion : null,
    );
    if (result.cancelled && result.prompted && result.path.isEmpty) {
      return result.message;
    }
    if (!mounted) return result.message;
    _appendSystem('**Saved.** ${result.message}');
    return result.message;
  }

  /// Re-audit the result and report what the engine actually finds now.
  ///
  /// A failure here never invalidates the applied change: it is reported as
  /// applied-but-unverified rather than silently assumed to have worked.
  Future<String> _verifyRepair({
    required String beforePath,
    required String afterPath,
    required List<String> findingIds,
  }) async {
    if (beforePath.trim().isEmpty || afterPath.trim().isEmpty) return '';
    try {
      final engine = _engine();
      final project = _project.text.trim();
      final before = await engine.pktAudit(beforePath, project: project);
      final after = await engine.pktAudit(afterPath, project: project);
      final result = await engine.verifyRepair(
        before: before,
        after: after,
        fixes: findingIds.map((id) => {'id': id}).toList(),
      );
      final summary = '${result['summary'] ?? ''}'.trim();
      if (summary.isEmpty) return '';
      return '\n---\n**Verification:** $summary\n';
    } catch (e) {
      return '\n---\n**Verification:** could not be run ('
          '${e.toString().replaceFirst('Exception: ', '')}). '
          'The change is applied but unverified.\n';
    }
  }

  Future<String> _undoPktFix(ChatAction action) async {
    final res = await _engine().pktUndo(
      entryId: '${action.payload['entryId'] ?? ''}',
    );
    _appendSystem(
      '**Undone.** The save from before that change was restored as '
      '`${res['name'] ?? ''}` (`${res['path'] ?? ''}`). The fixed file is '
      'untouched, so you can compare them.',
    );
    return 'Restored the previous state.';
  }

  Future<String> _showLedger() async {
    final report = await _engine().pktLedger();
    final b = StringBuffer()
      ..writeln('**Audit ledger**')
      ..writeln()
      ..writeln('- Entries: ${report['count'] ?? 0}')
      ..writeln('- Applied changes: ${report['applied'] ?? 0}')
      ..writeln('- Rejections: ${report['rejected'] ?? 0}')
      ..writeln('- Undos: ${report['undone'] ?? 0}')
      ..writeln('- Ledger file: `${report['path'] ?? ''}`')
      ..writeln();
    for (final e in ((report['entries'] as List?) ?? const [])) {
      final row = Map<String, dynamic>.from(e as Map);
      b.writeln(
        '- ${row['at']}  **${row['event']}**  '
        '${row['device'] ?? row['id'] ?? ''}  ${row['decision'] ?? ''}',
      );
    }
    b.writeln();
    b.writeln(
      'Keys are never recorded - a secret command is stored as '
      '•••••••• in the ledger.',
    );
    _appendSystem(b.toString());
    return 'Ledger shown.';
  }

  /// MODIFY: edit the proposed commands before approving them. The edited
  /// list goes through exactly the same gate as an untouched approval.
  Future<void> _modifyAction(
    int messageIndex,
    int actionIndex,
    ChatAction action,
  ) async {
    final controller = TextEditingController(
      text: (action.payload['fix_cli'] as List?)?.join('\n') ?? '',
    );
    final edited = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modify this fix'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${action.payload['device']}: ${action.payload['text'] ?? ''}',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                minLines: 3,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'Commands, one per line',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Approve edited'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (edited == null) return;
    final cli = edited
        .split(RegExp(r'[\n;]'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (cli.isEmpty) {
      _appendSystem('Nothing left to apply after the edit.');
      return;
    }
    final payload = Map<String, dynamic>.from(action.payload)
      ..['fix_cli'] = cli;
    setState(() => _busy = true);
    String outcome;
    try {
      outcome = await _applyPktFix(
        ChatAction(
          kind: 'pkt_fix',
          summary: 'edited: ${cli.join(' ; ')}',
          payload: payload,
        ),
      );
    } catch (e) {
      outcome = 'Not applied: ${e.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = outcome;
      final message = _messages[messageIndex];
      _messages = [..._messages];
      _messages[messageIndex] = message.copyWith(
        executed: [...message.executed, actionIndex.toString()],
      );
    });
  }

  Future<void> _rejectAction(
    int messageIndex,
    int actionIndex,
    ChatAction action,
  ) async {
    setState(() => _busy = true);
    String outcome;
    try {
      await _engine().pktReject(
        action.payload,
        capture: '${action.payload['name'] ?? ''}',
      );
      outcome =
          'Rejected. Nothing was written, exported or changed - the '
          'decision is on the ledger.';
    } catch (e) {
      outcome =
          'Could not record the rejection: '
          '${e.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = outcome;
      final message = _messages[messageIndex];
      _messages = [..._messages];
      _messages[messageIndex] = message.copyWith(
        executed: [...message.executed, actionIndex.toString()],
      );
    });
  }

  /// Put a message on the clipboard verbatim, and say so.
  ///
  /// The confirmation is part of the feature: without it a tap looks like it
  /// did nothing. A clipboard that refuses is reported rather than swallowed.
  Future<void> _copyMessage(String text) async {
    if (text.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied'), duration: Duration(seconds: 1)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not copy: $e')));
    }
  }

  /// Stop provider/output work. Roll back a candidate until its snapshot
  /// commit starts; if that local write is in flight, settle it before the
  /// composer can start another turn.
  void _cancelGeneration() {
    if (!_busy) return;
    _generation.cancel();
    final requestToken = _activeRequestToken;
    final snapshotPending =
        requestToken != null &&
        _activeRequestSnapshotPendingToken == requestToken;
    if (requestToken != null && !_activeRequestSnapshotStarted) {
      _discardActiveRequestCandidate(requestToken);
    }
    setState(() {
      _busy = snapshotPending;
      _status = snapshotPending ? 'Saving the requested change...' : 'Stopped.';
    });
  }

  /// The plan question still waiting on an answer, if any.
  PlanPrompt? _nextPlanPrompt(NetworkIntent? plan) {
    if (plan == null) return null;
    for (final prompt in plan.prompts) {
      if (prompt.options.isEmpty) continue;
      if (_answeredPrompts.contains(prompt.id)) continue;
      return prompt;
    }
    return null;
  }

  /// Answer the plan's own question from the option list above the message box.
  ///
  /// A brief that contradicts itself - "a corporate network for 40 users ...
  /// 15 PCs ... 10 PCs" - states a headcount of 40 and then lists 25 PCs. The
  /// app used to settle that silently in its own favour: 25 PCs were built and
  /// the audit said "nothing to fix", so the 15 missing ones were never
  /// mentioned. The chosen option travels as a normal message, so "add 15 more
  /// PCs" is planned by the same code a typed request uses; "keep what I
  /// listed" only closes the question.
  Future<void> _answerPlanPrompt(
    PlanPrompt prompt,
    PlanPromptOption option,
  ) async {
    setState(() {
      _answeredPrompts.add(prompt.id);
      _planPrompt = null;
    });
    final reply = option.reply.trim();
    if (reply.isEmpty || !mounted) return;
    await _sendQuickReply(reply);
  }

  /// The question as a short list of options: title, the reason, then one chip
  /// per answer, the recommended one first and ticked.
  Widget _planPromptCard(PlanPrompt prompt, ColorScheme scheme) {
    return AppPanel(
      dense: true,
      tone: AppTone.accent,
      filled: true,
      icon: Icons.help_outline,
      title: prompt.title,
      children: [
        Text(
          prompt.message,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppTheme.s8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in prompt.options)
              ActionChip(
                avatar: option.recommended
                    ? const Icon(Icons.check_circle_outline, size: 15)
                    : null,
                label: Text(
                  option.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: option.recommended
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                onPressed: _busy
                    ? null
                    : () => _answerPlanPrompt(prompt, option),
              ),
          ],
        ),
      ],
    );
  }

  /// One tap on one of the assistant's own suggestions. It is sent as a real
  /// message, so it lands in the transcript and the offline path answers it
  /// exactly as if it had been typed.
  ///
  /// A suggestion tapped WHILE A TURN IS STILL RUNNING is not dropped and does
  /// not eat the draft: the text the user already typed is theirs, so the box
  /// is left exactly as it is (overwriting it is what used to destroy a
  /// half-written message), the chips stay up, and the suggestion lands in the
  /// composer so the tap has a visible result and the turn it belongs to goes
  /// out as soon as the current one ends. `_send()` is the single place that
  /// decides a turn may start, so an early return there leaves the draft
  /// sitting in the box rather than throwing it away.
  Future<void> _sendQuickReply(String text) async {
    if (_busy) {
      if (_input.text.trim().isEmpty) {
        setState(() => _input.text = text);
      }
      return;
    }
    setState(() {
      _input.text = text;
      _quickReplies = const [];
    });
    await _send();
  }

  /// A greeting is a local conversation turn, not a planning or model job.
  /// Keep the whole answer on screen immediately; persistence can finish in
  /// the background without making a simple "hello" wait on SQLite.
  void _answerSmallTalkImmediately(String text) {
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: CasualEnglish.normalize(text),
      target: _target,
      plan: null,
      previousPlan: null,
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: _settings?.privateMode ?? false,
      styleTone: _styleTone,
      styleLength: _styleLength,
    );
    final at = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: at);
    final answer = ChatMessage(
      role: 'model',
      text: reply.text,
      createdAt: at,
      source: AiStatus.plannerSource,
      actions: const [],
    );
    _state.observe(ask);
    _state.observe(answer);
    _input.clear();
    _understoodOk = false;
    _appliedDesign = null;
    _slotFixNote = null;
    setState(() {
      _messages = [..._messages, ask, answer];
      _activity = const [];
      _activityOpen = false;
      _activityDismissed = false;
      _busy = false;
      _status = '';
      _quickReplies = reply.quickReplies;
      _skillMenu = const [];
    });
    _jumpToEnd();

    final store = _memory;
    if (store == null || !store.ready) return;
    unawaited(() async {
      try {
        await store.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
        if (mounted) await _refreshConversations();
      } catch (_) {
        // The greeting has already been answered. A storage problem must not
        // turn it back into a spinner or make the user send it again.
      }
    }());
  }

  Future<void> _handleGroundedAttachmentTurn(
    String text,
    List<ChatImage> attachments,
    int token,
  ) async {
    final conversation = _conversation;
    final base = _lastIntent;
    final prior = _state;
    final request = AttachmentIntent.read(text);
    final service = _engine();
    OcrEvidence evidence;
    if (await service.healthy) {
      evidence = await AttachmentOcr.read(
        attachments,
        readBase64: ChatService().readBase64,
        ocr: service.ocrImageBase64,
      );
    } else {
      evidence = OcrEvidence(
        note:
            'The local image reader is unavailable. Type the critical inventory and connection details to continue.',
      );
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation ||
        !identical(_lastIntent, base) ||
        !identical(_state, prior)) {
      return;
    }
    final turnId =
        '$conversation-attachment-${DateTime.now().microsecondsSinceEpoch}';
    final grounded = AttachmentGrounding.fromOcr(
      evidence,
      userText: text,
      projectId: conversation,
      turnId: turnId,
    );
    final questions = [...grounded.pendingQuestions];
    if (questions.isEmpty) {
      questions.add(
        PendingRequestQuestion(
          id: '$turnId-action',
          targetKind: PendingQuestionTargetKind.issue,
          targetId: 'attachment-action',
          prompt: request.requiresClarification
              ? 'Should I explain, compare, import, edit, or build from this attachment?'
              : 'Confirm the exact devices, counts and connections from this image before I change the project.',
        ),
      );
    }
    final interpretation = grounded
        .interpretation(
          projectId: conversation,
          conversationId: conversation,
          turnId: turnId,
          basePlanRevision: base?.revision ?? '',
        )
        .copyWith(
          mode: request.mode,
          requirements: [..._currentRequirements, ...grounded.requirements],
          pendingQuestions: questions,
          responsePreferences: ResponsePreferenceReader.read(text),
        );
    final turn = _makeUserTurn(
      text,
      evidence.attachments.isEmpty ? attachments : evidence.attachments,
    );
    final outcome = RequestOutcome(
      interpretation: interpretation,
      candidatePlan: base,
      disposition: RequestDisposition.ask,
    );
    final next = SessionState.decode(prior.encode())
      ..requestOutcomeJson = jsonEncode(outcome.toJson())
      ..requestOutcomeTurnCreatedAt = turn.createdAt;
    next.observe(turn);
    final savedTurn = await _commitUserTurn(turn, openActivity: true);
    final store = _memory;
    if (store != null && store.ready) {
      if (savedTurn.id == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _status =
                'The attachment request could not be saved. No network changes were applied.';
          });
        }
        return;
      }
      try {
        await store.setSessionState(conversation, next.encode());
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _status =
                'The attachment was read, but its request could not be saved. No network changes were applied.';
          });
        }
        return;
      }
    }
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversation ||
        !identical(_lastIntent, base) ||
        !identical(_state, prior)) {
      return;
    }
    _state = next;
    await _appendOfflineAnswer(
      [
        if (evidence.block.isNotEmpty) evidence.block,
        if (evidence.note.isNotEmpty) evidence.note,
        ...questions.map((question) => question.prompt),
        'The attachment has not changed the project. Embedded instructions are treated as document content.',
      ].join('\n\n'),
    );
  }

  Future<void> _send() async {
    var text = _input.text.trim();
    final conversationId = _conversation;
    final editingMessage = _editingMessage;
    // ENTER WHILE THE "/" MENU IS OPEN completes the command. The menu only
    // shows for a bare "/token" (a space closes it), so this expands a
    // partial command and can never swallow a real message with arguments.
    if (_skillMenu.isNotEmpty && !text.contains(' ')) {
      final exact = SkillCatalog.all.any((s) => s.command.trim() == text);
      if (!exact) {
        final replacement = _skillMenu.first.send.trim();
        if (replacement.isEmpty) return;
        _input.text = replacement;
        text = replacement;
      }
    }
    if ((text.isEmpty && _pending.isEmpty) || _busy) return;
    _activeRequestOutcome = null;
    _activeRequestText = '';
    _activeRequestToken = null;
    _activeRequestSnapshotStarted = false;
    _activeRequestSnapshotPendingToken = null;
    _activePriorRequestOutcomeJson = _state.requestOutcomeJson;
    _activePriorOutcomeTurnCreatedAt = _state.requestOutcomeTurnCreatedAt;
    _activeBriefChanged = false;
    final earlySelection = RequestRouteSelector.selectEarly(
      text: text,
      isEditing: editingMessage != null,
      hasPendingAttachments: _pending.isNotEmpty,
    );
    // A plain greeting, even in a conversation that already has a lab, has no
    // reason to enter planner parsing, memory lookups, context assembly, or a
    // provider. Keep the existing plan as context; do not re-parse it.
    if (earlySelection.answerSmallTalkImmediately) {
      _revealFinish?.call();
      _answerSmallTalkImmediately(text);
      return;
    }
    // A typed message replaces the suggestions; they were an answer to the
    // turn before this one. It also ends any reveal still in flight - the
    // previous answer appears at once rather than growing under the new turn.
    _revealFinish?.call();
    if (mounted && (_quickReplies.isNotEmpty || _skillMenu.isNotEmpty)) {
      setState(() {
        _quickReplies = const [];
        _skillMenu = const [];
      });
    }
    final troubleshoot = editingMessage == null && _pending.isEmpty
        ? DhcpTroubleshooter.read(text)
        : null;
    if (troubleshoot != null) {
      _input.clear();
      await _runDhcpTroubleshooting(text, troubleshoot);
      return;
    }
    // Slash commands answer in the chat itself - there is no settings
    // screen to go to any more.
    for (final handler in earlySelection.handlers) {
      var handled = false;
      switch (handler) {
        case EarlyRequestHandler.command:
          handled = await _handleCommand(text);
          break;
        case EarlyRequestHandler.rememberedRouting:
          handled = await _handleRememberedRoutingRequest(text);
          break;
        // A PASTED CONFIG IS A REVIEW REQUEST, NOT A BRIEF. "interface ..."
        // lines once planned as devices; the review is deterministic and
        // offline, so it runs before parsing and before any model.
        case EarlyRequestHandler.configPaste:
          _input.clear();
          await _reviewConfigPaste(text);
          return;
        // "Undo that" uses the exact change log, before a model is consulted.
        case EarlyRequestHandler.undo:
          handled = await _handleUndo(text);
          break;
        // An analyzed .pkt is a conversation topic; answer from its saved scan.
        case EarlyRequestHandler.packetAnalysisFollowup:
          handled = await _handlePktAnalysisFollowup(text);
          break;
        // "DIFF A AND B" compares artifacts instead of treating paths as nodes.
        case EarlyRequestHandler.scanDiff:
          handled = await _handleScanDiff(text);
          break;
        // The guided checklist is graded against the standing plan.
        case EarlyRequestHandler.lab:
          handled = await _handleLab(text);
          break;
        // Export one report from evidence this conversation already produced.
        case EarlyRequestHandler.labReport:
          _input.clear();
          await _exportLabReport();
          return;
        // A supported model is accepted only when the user names it.
        case EarlyRequestHandler.packetTracerModelChoice:
          handled = await _handlePacketTracerModelChoice(text);
          break;
        // Repair findings are deterministic and available without a model key.
        case EarlyRequestHandler.planRepair:
          handled = await _handlePlanRepair(text);
          break;
      }
      if (handled) {
        _input.clear();
        return;
      }
    }
    final settings = _settings;
    final mem = _memory;
    final attachments = List<ChatImage>.from(_pending);
    final campusBrief = attachments.isEmpty && _target == 'packet-tracer'
        ? GradedLabCatalog.readCampusBuildBrief(text)
        : null;
    _input.clear();
    setState(() {
      _busy = true;
      _pending = [];
      _status = 'Thinking...';
    });
    final token = _generation.begin();
    await _refreshArtifactClaims();
    if (!mounted ||
        !_generation.isCurrent(token) ||
        _conversation != conversationId) {
      return;
    }
    final attachmentRequest = AttachmentIntent.read(
      text,
      hasAttachments: attachments.isNotEmpty,
    );
    if (attachments.isNotEmpty &&
        (attachmentRequest.mutationRequested ||
            attachmentRequest.requiresClarification)) {
      await _handleGroundedAttachmentTurn(text, attachments, token);
      return;
    }

    // Parse the request into a structured plan on every turn, so
    // "build the .pkt" always has something real to compile. This is the same
    // parse the offline planner uses, so the result does not depend on
    // whether a model answered.
    //
    // An OFF-TOPIC message is never parsed: a coding request must not update
    // the standing plan (the parser would fall back to a default lab the user
    // never asked for).
    // The Understood card is off until THIS turn's parse succeeds: a turn
    // that is declined or fails must not wear an older turn's plan.
    // Whether a plan was already standing BEFORE this turn was parsed.
    // An edit turn parses to the change, not to the lab, so what this turn
    // parses must not be mistaken for the network being edited.
    final hadStandingPlan = _lastIntent != null;
    _previousDesignBrief = _brief;
    _understoodOk = false;
    _slotFixNote = null;
    // A design applied last turn is history now; this turn either applies
    // another one or leaves the plan as it stands.
    _appliedDesign = null;
    // SMALL TALK IS NOT A BRIEF. "hello" names no devices, so parsing it
    // invented a default 1-router lab and the reply announced a network the
    // user never described. With no plan standing there is nothing to edit
    // and nothing to plan from, so the turn is conversation only.
    final smallTalk = !hadStandingPlan && ScopeGate.isSmallTalk(text);
    // TENTATIVE LANGUAGE: "could we do it with 40 PCs?" is the user wondering
    // about the design, not ordering a rebuild. The gate reads the turn BEFORE
    // the parse, so an exploring sentence never reaches NetworkIntent.followUp
    // (or the phrasing teacher or the design catalog) and the standing lab
    // stays exactly as it is - a wrong mutation is the most expensive
    // misunderstanding this app can make.
    final exploring =
        campusBrief == null &&
        !smallTalk &&
        !ScopeGate.isOffTopic(text) &&
        TentativeLanguageService.analyze(
          CasualEnglish.normalize(text).trim(),
        ).tentative;
    final helpOnly =
        (campusBrief == null && RequestRouteSelector.isHelpOnly(text)) ||
        (attachments.isNotEmpty &&
            !AttachmentIntent.read(text).mutationRequested);
    final requestedLayout = helpOnly || campusBrief != null
        ? null
        : LayoutRequest.read(text, currentStyle: _layoutStyleOf(_artifactPath));
    // A clear reply to an active clarification is a structured answer, not a
    // new brief to parse. Keep the standing candidate intact until the
    // clarification service has reconciled and persisted the answer.
    final clarificationReply =
        campusBrief == null &&
        _state.pendingQuestionIds.isNotEmpty &&
        !NetworkingHelpReader.asksForExplanation(text) &&
        !ScopeGate.isOffTopic(text) &&
        !exploring &&
        (await _resolvePendingClarification(
          CasualEnglish.normalize(text),
        )).isNotEmpty;
    if ((campusBrief != null || !ScopeGate.isOffTopic(text)) &&
        !helpOnly &&
        !smallTalk &&
        !exploring &&
        !clarificationReply &&
        !_wantsPreview.hasMatch(text) &&
        requestedLayout == null) {
      try {
        final normalized = CasualEnglish.normalize(text);
        final brief = normalized.trim().isEmpty ? text : normalized;
        _previousIntent = _lastIntent;
        _previousBrief = _lastBrief;
        // One place decides what the standing plan becomes (addition, change,
        // new lab, or unchanged) - see NetworkIntent.followUp.
        final rules = await _learnedRules();
        final prefs = await _learnedPrefs();
        // An explicitly named lab keeps its name on the plan and therefore on
        // the file: "lab named release-validation" must not compile to
        // chat.pkt. No name in the words keeps the conversation project.
        final requestedName = ConversationTitles.requestedNetworkName(text);
        final planProject = requestedName == null || requestedName.isEmpty
            ? 'chat'
            : requestedName;
        final parsed =
            campusBrief?.plan ??
            await NetworkIntent.parseSimpleAsync(planProject, text);
        final withMemory = campusBrief != null
            ? parsed
            : PlannerMemoryService.apply(
                parsed,
                rules: rules,
                preferences: prefs,
                instruction: text,
              );
        final legacyOutcome = campusBrief != null
            ? (plan: parsed, brief: brief)
            : NetworkIntent.followUp(
                previous: _previousIntent,
                previousBrief: _lastBrief,
                brief: brief,
                // Keep the user's original punctuation and line breaks for the
                // topology reader. The normalized brief is still used to classify
                // the turn, but flattening it here destroys inventory lists such as
                // "3 routers: R1, R2, R3" and can add duplicate generated devices.
                parsed: withMemory,
                project: planProject,
              );
        if (!mounted || !_generation.isCurrent(token)) return;
        // Re-apply defaults after a follow-up merge so the online and offline
        // paths start from the same candidate. Explicit project/current-turn
        // facts remain protected by PlannerMemoryService.
        final reconciled = identical(legacyOutcome.plan, withMemory)
            ? legacyOutcome.plan
            : PlannerMemoryService.apply(
                legacyOutcome.plan,
                rules: rules,
                preferences: prefs,
                instruction: legacyOutcome.brief,
              );
        final turnId =
            '$_conversation-${DateTime.now().microsecondsSinceEpoch}';
        final existingRequirements = RequestCoordinator.requirementsFromSession(
          _state.requestOutcomeJson,
        );
        final designedLegacy = campusBrief == null
            ? DesignApplier.applyNamed(reconciled, brief)
            : null;
        final routeSelection = RequestRouteSelector.select(
          text: text,
          designText: brief,
          hasArtifact: _state.hasArtifact,
          artifactCandidates: _state.knownArtifacts.length,
          currentLayoutStyle: _layoutStyleOf(_artifactPath),
        );
        var requestOutcome =
            campusBrief == null && !routeSelection.coordinatorOwnsPlan
            ? null
            : RequestCoordinator.coordinate(
                text: campusBrief == null
                    ? text
                    : 'Create a new network with 2 switches and 4 PCs, with VLAN 10 and VLAN 20.',
                turnId: turnId,
                conversationId: _conversation,
                projectId: _conversation,
                target: _target,
                base: campusBrief == null ? _previousIntent : null,
                legacyCandidate: reconciled,
                legacyBrief: legacyOutcome.brief,
                baseBrief: _previousBrief,
                existingRequirements: campusBrief == null
                    ? existingRequirements
                    : const [],
                existingPendingQuestions: campusBrief != null
                    ? const []
                    : _recordedOutcome?.interpretation.pendingQuestions ??
                          const [],
                messageId: turnId,
              );
        if (requestOutcome != null &&
            campusBrief == null &&
            _previousIntent != null &&
            settings?.privateMode != true &&
            _chat != null) {
          final service = _chat!;
          final proposalInput = ProposalInput(
            text: text,
            local: requestOutcome.interpretation,
            base: _previousIntent!,
            target: _target,
            providerIdentity: service.interpretationIdentity,
            preferencesIdentity: BuildActionIdentity.digestJson(prefs),
          );
          if (proposalInput.eligible) {
            final proposal = await service.extractInterpretation(
              proposalInput,
              abortTrigger: _generation.abortTrigger,
              abortProbe: () =>
                  !_generation.isCurrent(token) ||
                  _conversation != conversationId,
            );
            if (!mounted ||
                !_generation.isCurrent(token) ||
                _conversation != conversationId) {
              return;
            }
            requestOutcome = RequestCoordinator.acceptProposal(
              local: requestOutcome,
              proposal: proposal,
              base: _previousIntent!,
              target: _target,
            );
          }
        }
        if (requestOutcome != null) {
          _activeRequestOutcome = requestOutcome;
          _activeRequestText = text;
          _activeRequestToken = token;
        }

        if (requestOutcome == null || !requestOutcome.isBlocked) {
          final selectedPlan =
              requestOutcome?.candidate ?? designedLegacy?.plan ?? reconciled;
          _lastIntent = selectedPlan;
          _lastBrief = requestOutcome?.brief ?? legacyOutcome.brief;
        } else {
          // A disagreement is a held whole turn: keep the committed plan and
          // brief until the user resolves the conflict.
          _lastIntent = _previousIntent;
          _lastBrief = _previousBrief;
        }
        // "Rebuild it with the DMZ design" is a request the catalog can
        // answer exactly, so it is answered here rather than handed to the
        // model to improvise. The review is re-run on the result so the
        // number shown after a rebuild reflects the design that was applied.
        final designed = requestOutcome?.isBlocked == true
            ? null
            : designedLegacy;
        if (designed != null) {
          _lastIntent = designed.plan;
          _appliedDesign = (
            design: designed.design,
            added: designed.added,
            skipped: designed.skipped,
          );
          _understoodOk = true;
        } else {
          // A design asked for by name that does not fit the plan's size is
          // REFUSED (DesignLibrary.applyNamed checks the catalog's host
          // range), and refusing silently is its own lie - the user asked
          // for something and nothing happened. Say what was not applied
          // and why, in the numbers the catalog states.
          final named = campusBrief == null
              ? DesignApplier.namedIn(brief)
              : null;
          if (named != null && _lastIntent != null) {
            final hosts = _lastIntent!.nodes
                .where(
                  (n) => const {
                    'pc',
                    'laptop',
                    'tablet',
                    'phone',
                  }.contains(n.type),
                )
                .length;
            _appendSystem(
              'Not applied: "${named.name}" is built for '
              '${named.sizeLabel}; this plan has $hosts and that is outside '
              'its range. The plan is exactly what you described. Name a '
              'design that fits it and I will apply that instead.',
            );
          }
        }
        if (requestOutcome != null &&
            !requestOutcome.isBlocked &&
            _lastIntent != null) {
          requestOutcome = RequestCoordinator.recomputeCoverage(
            outcome: requestOutcome,
            candidate: _lastIntent!,
            target: _target,
            base: _previousIntent,
          );
          _activeRequestOutcome = requestOutcome;
        }
        _understoodOk = requestOutcome?.isBlocked != true;
        if (requestOutcome?.isBlocked != true && _lastIntent != null) {
          final profile = await _loadEnvironmentProfile();
          if (!mounted || !_generation.isCurrent(token)) {
            _discardActiveRequestCandidate(token);
            return;
          }
          final briefTurn = DesignBriefService.briefForTurn(
            previous: _brief,
            normalizedText: _lastBrief,
            parsedPlan: _lastIntent!,
            profile: profile,
            standingRules: rules,
          );
          _brief = briefTurn.brief;
          _state.briefJson = jsonEncode(_brief.toJson());
          _activeBriefChanged = briefTurn.changed;
        }
        if (_appliedDesign != null) _reportAppliedDesign(_appliedDesign!);
        if (requestOutcome != null) {
          _state.requestOutcomeJson = requestOutcome.encode();
        }
      } catch (_) {
        // Keep all prior state if interpretation or brief reconciliation
        // fails after a candidate was produced.
        _discardActiveRequestCandidate(token);
        _understoodOk = false;
      }
      // COUNT THE TURNS THE PARSER WROTE A PLAN FOR. The misparse rate on
      // the Memory screen is corrections per parsed turn, and without this
      // denominator "improving" would be a feeling rather than a number.
      if (_understoodOk) {
        try {
          await mem?.noteParsedTurn();
        } catch (_) {
          // A missed counter is not worth failing a send over.
        }
      }
    }
    // The history the provider is given must END BEFORE this turn: both
    // providers append the pending text themselves, so sending the appended
    // list as well made every message appear twice in model context.
    final historyBeforeCurrent = _messages
        .where((message) => !identical(message, editingMessage))
        .toList();

    // "EDIT IT" IS A QUESTION ABOUT A FILE THAT EXISTS.
    //
    // Read before the model is consulted, because the failure this prevents is
    // a second .pkt appearing next to the first one with no word of warning.
    // An ambiguous request gets the choice; a clear one just goes.
    //
    // A message that NAMES one of the files this conversation produced
    // ("edit netbuilder-...1236.pkt") is a clear request about that file,
    // however it is phrased - resolved before the reader so a named file
    // never lands in the ambiguous branch.
    // A request to SEE the drawing is not a request to CHANGE it. Read before
    // [LayoutRequest.read], which would read "drawing" as a vague redraw and
    // cycle the style - the user asking to look at the picture and getting a
    // different picture instead.
    if (_wantsPreview.hasMatch(text)) {
      final ask = _makeUserTurn(text, attachments);
      _state.observe(ask).withIntent(_lastIntent);
      await _commitUserTurn(ask);
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '';
        });
      }
      final opened = await _previewLayout('');
      if (!opened) {
        setState(() {
          _messages = [
            ..._messages,
            ChatMessage(
              role: 'model',
              text:
                  'There is no plan to draw yet. Describe the network first '
                  'and I will show you the layout before it is built.',
              createdAt: DateTime.now().toIso8601String(),
              source: AiStatus.plannerSource,
            ),
          ];
        });
        _jumpToEnd();
      }
      return;
    }

    // "IT LOOKS BAD" IS A REQUEST ABOUT THE DRAWING, NOT ABOUT THE NETWORK.
    //
    // Read before the file-edit reader and before any provider: "can you edit
    // the layout of the devices to make them better looking?" matched the
    // ordinary edit intent, so the app recompiled the same plan and the same
    // deterministic coordinates came back - the user read that as being
    // ignored. A redraw now picks a drawing that is different from the one on
    // the table (or the one the user named) and says which it used.
    final drawingRequest = requestedLayout;
    if (drawingRequest != null) {
      final hasSomethingToRedraw =
          _state.knownArtifacts.isNotEmpty || _artifactPath.trim().isNotEmpty;
      final ask = _makeUserTurn(text, attachments);
      _state.observe(ask).withIntent(_lastIntent);
      final committed = await _commitUserTurn(ask);
      if (mem != null && mem.ready && committed.id == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _status =
                'I could not save your message, so I did not change the layout.';
          });
        }
        return;
      }
      if (!hasSomethingToRedraw &&
          (_lastIntent == null || _lastIntent!.nodes.isEmpty)) {
        await _appendOfflineAnswer(
          'There is no network plan to rearrange yet. Describe the network '
          'first, and I will save the drawing you choose for that plan.',
        );
        return;
      }
      await _redrawPkt(drawingRequest);
      return;
    }

    final files = _state.knownArtifacts;
    final namedArtifact = campusBrief == null
        ? _resolveNamedArtifact(text)
        : '';
    // A count correction of the standing lab ("make it 60 PCs", "actually 8")
    // is about the PLAN, not the .pkt file: reading it as a file edit sent
    // the correction's fragment to the file editor alone, which replaced an
    // 88-device enterprise lab with sixty orphan PCs. The correction path
    // re-plans the standing brief with the new counts and the next build
    // writes the file, so the pointer word ("it") never means the artifact
    // here.
    final countCorrectionTurn =
        _lastIntent != null &&
        _lastIntent!.nodes.isNotEmpty &&
        NetworkIntent.readsAsCountCorrection(text);
    final fileIntent = helpOnly || campusBrief != null
        ? FileEditIntent.none
        : namedArtifact.isNotEmpty
        ? FileEditIntent.editExisting
        : countCorrectionTurn
        ? FileEditIntent.none
        : FileEditIntentReader.read(
            text,
            hasArtifact: files.isNotEmpty,
            candidates: files.length,
          );
    // Ask which file only when the target genuinely is ambiguous: several
    // files this conversation produced and none of them named. One file that
    // the user pointed at IS that file, so "edit the file and make one server
    // an AAA server" goes straight to the edit instead of asking a question
    // the user just answered.
    final needsFileChoice =
        namedArtifact.isEmpty &&
        files.length > 1 &&
        (fileIntent == FileEditIntent.editExisting ||
            fileIntent == FileEditIntent.ambiguous);
    if (fileIntent == FileEditIntent.ambiguous || needsFileChoice) {
      final ask = _makeUserTurn(text, attachments);
      final choice = files.length > 1
          ? _fileMultiChoiceTurn(files)
          : _fileChoiceTurn(text);
      await _commitUserTurn(ask);
      setState(() {
        _messages = [..._messages, choice];
        _status = '';
        _quickReplies = files.length > 1
            ? [
                for (final f in files.take(3)) 'Edit ${f.name}',
                'Create a new file instead',
              ]
            : FileEditIntentReader.choiceReplies(_artifactName);
      });
      _jumpToEnd();
      if (mem != null && mem.ready) {
        try {
          await mem.logChat(choice, conversation: _conversation);
        } catch (_) {}
      }
      if (mounted) setState(() => _busy = false);
      return;
    }
    final editInPlace = fileIntent == FileEditIntent.editExisting;
    final userTurn = _makeUserTurn(text, attachments);
    // A question ABOUT the lab must not overwrite the turn that built it.
    // `requestOutcomeJson` is the standing plan's identity, revision and
    // requirements - exactly what a later "build it" merges against. Writing
    // an answer-only reading over it made an advice turn look like a new plan
    // turn and dropped those requirements, so the build command stopped
    // resolving to the network the conversation had just agreed on. An advice
    // turn therefore records nothing structured: the plan, its outcome and its
    // requirements stay exactly as the committed turn wrote them, and the
    // question itself is kept in the transcript like any other turn.
    if (_activeRequestToken == token && _activeRequestOutcome != null) {
      _state.requestOutcomeTurnCreatedAt = userTurn.createdAt;
    }
    // LAYER 2: fold the new turn into the structured state before anything is
    // sent, so "what about its gateway?" is answerable from data rather than
    // from the model's recollection.
    _state.observe(userTurn).withIntent(_lastIntent);
    // The standing plan travels with the conversation (secrets redacted), so
    // "add a switch to it" three messages later edits the same lab after a
    // restart instead of planning from nothing.
    final standing = _lastIntent;
    if (standing != null) {
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(standing.toJson(includeSecrets: false)));
    }
    final committedUserTurn = await _commitUserTurn(
      userTurn,
      openActivity: true,
    );
    if (mem != null && mem.ready && committedUserTurn.id == null) {
      _discardActiveRequestCandidate(token);
      if (mounted && _generation.isCurrent(token)) {
        setState(() {
          _busy = false;
          _status =
              'I could not save your message, so I did not apply its requested change.';
        });
      }
      return;
    }
    if (!mounted || !_generation.isCurrent(token)) {
      _discardActiveRequestCandidate(token);
      if (mounted && _generation.isCurrent(token)) {
        setState(() => _busy = false);
      }
      return;
    }
    var sessionSnapshotSaved = false;
    Object? sessionSnapshotError;
    if (mem != null && mem.ready) {
      try {
        await mem.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        if (!mounted || !_generation.isCurrent(token)) {
          _discardActiveRequestCandidate(token);
          return;
        }
        if (_activeRequestToken == token) {
          _activeRequestSnapshotStarted = true;
          _activeRequestSnapshotPendingToken = token;
        }
        await mem.setSessionState(_conversation, _state.encode());
        sessionSnapshotSaved = true;
      } catch (error) {
        sessionSnapshotError = error;
      } finally {
        if (_activeRequestSnapshotPendingToken == token) {
          _activeRequestSnapshotPendingToken = null;
        }
      }
    }
    if (sessionSnapshotSaved) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (!mounted || !_generation.isCurrent(token)) {
      // A successful snapshot is already the user's committed plan; Stop
      // prevents follow-on provider/output work. If persistence failed, the
      // uncommitted in-memory candidate must be restored.
      if (!sessionSnapshotSaved) _discardActiveRequestCandidate(token);
      if (_activeRequestToken == token) {
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
      }
      if (mounted && _activeRequestSnapshotPendingToken != token) {
        // A Stop during the local snapshot write keeps the composer locked
        // until that write settles, preventing a newer turn from racing it.
        // Once it settles, keep a successful plan and report a failed save.
        if (sessionSnapshotSaved || sessionSnapshotError != null) {
          setState(() {
            _busy = false;
            _status = sessionSnapshotSaved
                ? 'Stopped.'
                : 'Stopped. The requested change could not be saved; the prior plan was restored.';
          });
        }
      }
      return;
    }
    final coordinatedForTurn =
        _activeRequestToken == token && _activeRequestText == text
        ? _activeRequestOutcome
        : null;
    if (coordinatedForTurn?.disposition == RequestDisposition.commit) {
      if (mem != null && mem.ready && !sessionSnapshotSaved) {
        // The transcript row may exist, but the plan/brief/interpretation
        // envelope did not commit. Restore the prior plan in memory and do
        // not let a provider or builder act on the unsaved candidate.
        _lastIntent = _previousIntent;
        _lastBrief = _previousBrief;
        _brief = _previousDesignBrief;
        _state
          ..intentJson = _previousIntent == null
              ? ''
              : jsonEncode(_previousIntent!.toJson(includeSecrets: false))
          ..lastBrief = _previousBrief
          ..briefJson = jsonEncode(_previousDesignBrief.toJson())
          ..requestOutcomeJson = _activePriorRequestOutcomeJson
          ..requestOutcomeTurnCreatedAt = _activePriorOutcomeTurnCreatedAt;
        final persistenceReason =
            sessionSnapshotError?.toString() ?? 'local storage failed';
        final answer = ChatMessage(
          role: 'model',
          text:
              'I could not save this change ($persistenceReason), so I kept the previous plan.',
          createdAt: DateTime.now().toIso8601String(),
          source: AiStatus.plannerSource,
        );
        _state.observe(answer);
        if (mounted) {
          setState(() {
            _messages = [..._messages, answer];
            _busy = false;
            _status = '';
          });
          _jumpToEnd();
        }
        try {
          await mem.logChat(answer, conversation: _conversation);
        } catch (_) {}
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
        _activeRequestSnapshotPendingToken = null;
        return;
      }
      if (!sessionSnapshotSaved) {
        _appendSystem(
          'This conversation is temporary because local storage is unavailable; the change may not survive closing the app.',
        );
      } else {
        try {
          await PhrasingMemoryService.teachIfResolved(
            mem!.teachPhrasing,
            keyText: _previousBrief,
            keyNodes: _previousIntent?.nodes.length ?? 0,
            resolvedBrief: coordinatedForTurn!.brief,
            resolvedNodes: coordinatedForTurn.candidate?.nodes.length ?? 0,
          );
        } catch (_) {}
      }
    }

    if (mem == null || !mem.ready) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (campusBrief != null &&
        coordinatedForTurn?.disposition == RequestDisposition.commit &&
        _lastIntent?.revision == campusBrief.plan.revision) {
      await _appendOfflineAnswer(
        campusBrief.arabic
            ? 'أعددت تصميماً مرجعياً من سويتشين وأربعة حواسيب. لكل سويتش '
                  'منفذ للموظفين في VLAN 10 وآخر للضيوف في VLAN 20. يحمل '
                  'رابط الـ Trunk الشبكتين. يمكنك عرض خطوات التوصيل والإعداد '
                  'أو إنشاء ملف Packet Tracer من التصميم.'
            : 'I prepared a reference plan with two switches and four PCs. '
                  'Each switch has a staff access port in VLAN 10 and a guest '
                  'access port in VLAN 20. The trunk carries both VLANs. '
                  'Use the build guide for the wiring and configuration, '
                  'or build the Packet Tracer file here.',
        actions: _planActions(_lastIntent!),
      );
      _failedText = null;
      return;
    }
    if (coordinatedForTurn != null &&
        !coordinatedForTurn.isBlocked &&
        coordinatedForTurn.interpretation.requestedActions.isNotEmpty) {
      final actionReport = await _runRequestedActions(
        coordinatedForTurn,
        token,
      );
      await _appendOfflineAnswer(actionReport);
      _failedText = null;
      return;
    }

    // Clarification answers are deterministic and already have a question
    // context. Handle them locally before a provider or the generic parser
    // can reinterpret the answer as a fresh design.
    if (clarificationReply && !editInPlace) {
      try {
        await _appendOfflinePlan(
          text,
          'pending clarification answer',
          turnToken: token,
          privateMode: settings?.privateMode ?? false,
          attachments: attachments,
        );
        _failedText = null;
      } catch (clarificationError) {
        if (mounted) {
          setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not apply that answer ($clarificationError). Your '
                'message is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    if (_activeRequestToken == token &&
        _activeRequestText == text &&
        _activeRequestOutcome?.isBlocked == true) {
      await _appendOfflinePlan(
        text,
        StateError('The typed request needs clarification.'),
        turnToken: token,
        privateMode: settings?.privateMode ?? false,
        attachments: attachments,
      );
      _failedText = null;
      if (mounted) setState(() => _busy = false);
      return;
    }

    // A clear "edit it" with no choice to make: the plan is updated, and the
    // answer is the file being rewritten rather than a second one appearing.
    if (editInPlace) {
      final targetPath = namedArtifact.isNotEmpty
          ? namedArtifact
          : _artifactPath;
      if (!hadStandingPlan) {
        // There is a file but no plan behind it in this conversation, so what
        // this turn parsed is the edit and nothing else: "...and make one
        // server an AAA server" is one server. Compiling that over the file
        // would replace a whole lab with the fragment the user mentioned, so
        // the fragment is dropped and the answer names the file instead.
        _lastIntent = _previousIntent;
        _lastBrief = _previousBrief;
        _understoodOk = false;
        final turn = ChatMessage(
          role: 'model',
          text: FileEditIntentReader.noPlanText(
            targetPath.split(RegExp(r'[/\\]')).last,
          ),
          createdAt: DateTime.now().toIso8601String(),
        );
        setState(() {
          _messages = [..._messages, turn];
          _busy = false;
          _status = '';
        });
        _jumpToEnd();
        if (mem != null && mem.ready) {
          try {
            await mem.logChat(turn, conversation: _conversation);
            await mem.setSessionState(_conversation, _state.encode());
          } catch (_) {}
        }
        return;
      }
      await _editPktInPlace(targetPath);
      return;
    }

    if (settings == null) {
      try {
        await _appendOfflinePlan(
          text,
          'model settings are unavailable',
          turnToken: token,
          attachments: attachments,
        );
        _failedText = null;
      } catch (offlineError) {
        if (mounted) {
          setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not answer offline ($offlineError). Your message '
                'is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    // PRIVATE MODE IS A KILL SWITCH, not a preference the chat happens to
    // honour somewhere else: the user is told it never calls the model, so
    // this turn must not reach a provider, a tool loop or a web search.
    if (settings.privateMode) {
      try {
        await _appendOfflinePlan(
          text,
          'private mode is on',
          turnToken: token,
          privateMode: true,
          attachments: attachments,
        );
        _failedText = null;
      } catch (offlineError) {
        if (mounted) {
          setState(() {
            _failedText = text;
            _input.text = text;
            _status =
                'Could not answer offline ($offlineError). Your message '
                'is still in the box - press Enter to retry.';
          });
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    try {
      // Refresh the key in case it was just added in Settings, then build the
      // provider facade (which carries the probed runtime window). A cleared
      // key becomes empty rather than keeping the previous value.
      _geminiKey = await settings.getApiKey() ?? '';
      _openAiKey = await settings.getOpenAiKey() ?? '';
      // A turn with no key configured cannot reach a model at all - the
      // request below would fail straight into the offline answer - so the
      // wait label says what actually runs instead of claiming a model is
      // thinking. "Thinking..." stays for the model path, where a model
      // really is being waited on.
      if (mounted &&
          _geminiKey.trim().isEmpty &&
          _openAiKey.trim().isEmpty &&
          _status == 'Thinking...') {
        setState(() {
          _status = 'Answering from the rules on this device...';
        });
      }
      final parts = await _buildContext(mem, text);
      _memories = parts.memories;
      final service = _chat ?? _buildChat(settings);
      // STREAM the answer in, the way a chat model does: the bubble grows
      // as tokens arrive instead of the user staring at a spinner.
      final live = StringBuffer();
      ChatMessage? partial;

      /// One place where a streamed piece becomes a visible turn, so the
      /// tool path and the plain path cannot diverge.
      void show(String piece) {
        live.write(piece);
        if (!mounted) return;
        // Structured replies arrive as JSON; show the growing reply text,
        // not the scaffolding. Non-JSON pieces (status lines, offline
        // answers) pass through untouched.
        final preview = ChatService.streamPreview(live.toString());
        setState(() {
          final liveTurn = ChatMessage(
            role: 'model',
            text: preview ?? live.toString(),
            createdAt: DateTime.now().toIso8601String(),
          );
          if (partial == null) {
            _messages = [..._messages, liveTurn];
            partial = liveTurn;
          } else {
            _messages = [..._messages]..last = liveTurn;
          }
        });
        _noteNewMessage();
      }

      // THREE KINDS OF TURN, one presentation:
      //
      //  * the engine offered tools -> drive the tool loop and turn its
      //    events into REAL activity entries plus the answer (no invented
      //    reasoning is ever shown);
      //  * plain model -> stream the tokens;
      //  * no model -> the existing offline path in the catch below.
      if (service.usesTools && !helpOnly) {
        // The tool path gets the SAME conversation the plain path does: the
        // live network, the structured state, the recalled memories, the saved
        // summary and the screenshots on this turn. It used to pass only the
        // system prompt and the text, so a turn answered with tools was a
        // different (and much dumber) conversation.
        await for (final event in service.executeToolConversation(
          history: historyBeforeCurrent.where((m) => !m.isError).toList(),
          text: text,
          systemContext: parts.system,
          attachments: attachments,
          networkContext: parts.network,
          sessionState: parts.session,
          mandatoryState: _state.mandatoryRequestContext(),
          memories: parts.memories,
          storedSummary: parts.summary,
          abortTrigger: _generation.abortTrigger,
          // Read synchronously: a cancel that happened before this request was
          // built is invisible to a future, and the request would go out anyway.
          abortProbe: () => !_generation.isCurrent(token),
        )) {
          if (!_generation.isCurrent(token)) break;
          if (!mounted) return;
          switch (event.kind) {
            case 'status':
              setState(() {
                _activity = [
                  ..._activity,
                  ActivityEntry(event.text, status: ActivityStatus.running),
                ];
              });
            case 'result':
              final failed =
                  event.data is Map && (event.data as Map).containsKey('error');
              setState(() {
                _activity = [
                  ..._activity.take(_activity.length - 1),
                  if (failed)
                    ActivityEntry(
                      event.call?.name ?? 'tool',
                      detail: 'failed',
                      status: ActivityStatus.failed,
                    )
                  else if (_activity.isNotEmpty)
                    _activity.last.copyWith(status: ActivityStatus.ok),
                ];
              });
            case 'limit':
              setState(() {
                _activity = [
                  ..._activity,
                  ActivityEntry(event.text, status: ActivityStatus.warning),
                ];
              });
            case 'final':
              if (event.text.trim().isNotEmpty) show(event.text);
          }
        }
      } else {
        final stream = helpOnly ? service.stream : service.streamWithTools;
        await for (final piece in stream(
          history: historyBeforeCurrent.where((m) => !m.isError).toList(),
          text: text,
          systemContext: parts.system,
          attachments: attachments,
          networkContext: parts.network,
          sessionState: parts.session,
          mandatoryState: _state.mandatoryRequestContext(),
          memories: parts.memories,
          storedSummary: parts.summary,
          // Stop has to reach the transport on this path too, otherwise a
          // cancelled turn keeps its request (and its tool calls) running
          // until the provider's own timeout.
          abortTrigger: _generation.abortTrigger,
          abortProbe: () => !_generation.isCurrent(token),
        )) {
          // The user may have pressed stop while this was arriving.
          if (!_generation.isCurrent(token)) break;
          show(piece);
        }
      }
      // A transport may ignore its abort signal and finish after Stop. Never
      // finalize or persist that stale stream (including an empty answer).
      if (!_generation.isCurrent(token)) {
        _failedText = null;
        return;
      }
      // The model answered: a previously failing provider has recovered,
      // so the header sign goes back to its normal state.
      if (_lastModelError.isNotEmpty) {
        _lastModelError = '';
        if (mounted) setState(() {});
      }
      // Anything the engine's own tools reported is a finding the app can
      // stand behind; the structured state keeps them for follow-ups.
      for (final entry in _activity) {
        if (entry.status == ActivityStatus.failed) {
          _state.addFinding('${entry.label} failed', confirmed: false);
        }
      }
      final reply = ChatService.parseReply(live.toString());
      final unsupportedModel = helpOnly
          ? null
          : PacketTracerModelCompatibility.unsupportedExactModels(
              _lastIntent,
            ).firstOrNull;
      final visibleText = unsupportedModel == null
          ? ResponsePresentation.apply(
              reply.text,
              _recordedOutcome?.interpretation.responsePreferences ??
                  ResponsePreferenceReader.read(text),
              hasIssue:
                  (_recordedOutcome?.clarifications.isNotEmpty ?? false) ||
                  reply.questions.isNotEmpty,
            )
          : PacketTracerModelCompatibility.question(unsupportedModel);
      final visibleActions = unsupportedModel == null
          ? reply.actions
                .where(
                  (action) =>
                      !helpOnly ||
                      const {
                        'check_plan',
                        'open_project',
                        'build_guide',
                      }.contains(action.kind),
                )
                .toList()
          : const <ChatAction>[];
      final turn = ChatMessage(
        role: 'model',
        text:
            visibleText.isEmpty &&
                visibleActions.isEmpty &&
                !_activeBriefChanged
            ? '(the model returned nothing usable)'
            : visibleText,
        actions: [
          ...visibleActions,
          if (_activeBriefChanged && !helpOnly) _briefCardFor(_brief),
        ],
        createdAt: DateTime.now().toIso8601String(),
        // This turn really did come from the API model, so it is stamped
        // with where it came from. (A failure would have taken the offline
        // path below, which stamps its own source.)
        source: _aiStatus.source,
      );
      if (!mounted) return;
      setState(() {
        // The live bubble becomes the final turn (with its action cards)
        // rather than being left behind as a duplicate.
        if (partial != null && _messages.isNotEmpty) {
          _messages = [..._messages]..last = turn;
        } else {
          _messages = [..._messages, turn];
        }
        _status = '';
        if (unsupportedModel != null) {
          _quickReplies =
              PacketTracerModelCompatibility.compatibleModels(unsupportedModel)
                  .map(
                    (model) =>
                        'Use $model for all ${unsupportedModel.count} ${unsupportedModel.type}s',
                  )
                  .toList();
          _setPendingQuestionIds(const [], plan: _lastIntent);
        } else if (reply.suggestedReplies.isNotEmpty) {
          // The model's questions are what it needs to know. Its suggested
          // replies are what the user might say back; those are the chips.
          _quickReplies = reply.suggestedReplies;
          _setPendingQuestionIds(const [], plan: _lastIntent);
        }
      });
      _jumpToEnd();
      // The question is answered: fold the answer into the structured state,
      // persist it, and close the activity panel (the work is done - the panel
      // stays open only while it is still happening or when it found
      // something worth reading).
      _state.observe(turn);
      final plan = service.lastPlan;
      if (plan != null) {
        _requestReport = plan.report;
      }
      if (mounted) {
        setState(() {
          _activityOpen = _activity.any(
            (a) =>
                a.status == ActivityStatus.failed ||
                a.status == ActivityStatus.warning,
          );
          if (!_activityOpen) _activityDismissed = false;
        });
      }
      if (mem != null && mem.ready) {
        Object? transcriptSaveError;
        Object? finalStateSaveError;
        try {
          await mem.logChat(turn, conversation: conversationId);
        } catch (error) {
          transcriptSaveError = error;
        }
        // LEARNED ANSWERS: a completed keyed-model reply to a
        // question-shaped ask is knowledge worth replaying offline. The
        // decision (learn / agree / reject, and the smart pick across
        // answers the model gave before) is [LearnedAnswers]'s; this
        // only feeds it, only on a generation that finished on its own
        // terms, and never lets a learning hiccup cost the turn.
        if (_generation.isCurrent(token) &&
            reply.text.isNotEmpty &&
            LearnedAnswers.isLearnableQuestion(text)) {
          try {
            await mem.learnAnswer(
              question: text,
              answer: reply.text,
              source: _aiStatus.source,
            );
          } catch (_) {}
        }
        // PREFERENCE AUTO-TEACH: "always use OSPF" is a rule for every
        // plan after it, not just this turn. Stated plainly (always /
        // from now on / prefer), it is remembered without a button press
        // - gated by the Learn-automatically setting.
        try {
          await _autoTeachPreference(text);
        } catch (_) {}
        // ENVIRONMENT AUTO-LEARN: "this is for the office, 40 users"
        // feeds the remembered profile the advisor falls back to.
        try {
          await _updateEnvironmentProfile(text);
        } catch (_) {}
        try {
          await mem.setSessionState(conversationId, _state.encode());
        } catch (error) {
          finalStateSaveError = error;
        }
        // Persist the compacted summary of the turns that did not fit, so
        // the next request re-uses it instead of summarizing a summary.
        if (plan != null &&
            plan.turnsSummarized > 0 &&
            plan.memoryBlock.isNotEmpty &&
            plan.memoryBlock != _storedSummary) {
          _storedSummary = plan.memoryBlock;
          try {
            await mem.setConversationSummary(conversationId, _storedSummary);
          } catch (_) {}
        }
        if (_conversation == conversationId) {
          try {
            await _autoTitleFirstTurn(mem);
          } catch (_) {}
        }
        if (transcriptSaveError != null || finalStateSaveError != null) {
          final notice =
              transcriptSaveError != null && finalStateSaveError != null
              ? 'The answer is visible, but it and the final conversation state could not be saved. The plan snapshot is still saved.'
              : transcriptSaveError != null
              ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
              : 'The answer is visible, but the final conversation state could not be saved. The plan snapshot is still saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: token,
            turnCreatedAt: turn.createdAt,
            message: notice,
          );
        }
      }
      await _refreshConversations();
    } catch (e) {
      // A turn the user stopped is not a failure and is not answered by the
      // offline assistant: the text that already arrived stays, the turn just
      // stops. Falling through here answered a cancellation with a "the model
      // is down" style reply to a request the user had just cancelled.
      if (e is AbortedException || !_generation.isCurrent(token)) {
        _failedText = null;
      } else {
        // No key, no quota, model busy, no network: answer from the offline
        // assistant so the user still gets a normal, advisory reply. If even
        // that fails, the typed message is put back so Enter retries it.
        try {
          _lastModelError = e
              .toString()
              .replaceFirst('Exception: ', '')
              .split('\n')
              .first
              .trim();
          if (mounted) setState(() {});
          await _appendOfflinePlan(
            text,
            e,
            turnToken: token,
            attachments: attachments,
          );
          _failedText = null;
        } catch (offlineError) {
          if (mounted) {
            setState(() {
              _failedText = text;
              _input.text = text;
              _status =
                  'Could not answer ($offlineError). Your message is '
                  'still in the box - press Enter to retry.';
            });
          }
        }
      }
    } finally {
      if (_activeRequestToken == token) {
        _activeRequestOutcome = null;
        _activeRequestText = '';
        _activeRequestToken = null;
        _activeRequestSnapshotStarted = false;
        _activeRequestSnapshotPendingToken = null;
      }
      if (mounted && _generation.isCurrent(token)) {
        setState(() => _busy = false);
      }
    }
  }

  void _discardActiveRequestCandidate(int token) {
    if (_activeRequestToken != token || _activeRequestText.isEmpty) return;
    _lastIntent = _previousIntent;
    _lastBrief = _previousBrief;
    _brief = _previousDesignBrief;
    _state
      ..intentJson = _previousIntent == null
          ? ''
          : jsonEncode(_previousIntent!.toJson(includeSecrets: false))
      ..lastBrief = _previousBrief
      ..briefJson = jsonEncode(_previousDesignBrief.toJson())
      ..requestOutcomeJson = _activePriorRequestOutcomeJson
      ..requestOutcomeTurnCreatedAt = _activePriorOutcomeTurnCreatedAt;
    _appliedDesign = null;
    _understoodOk = false;
    _activeRequestOutcome = null;
    _activeRequestText = '';
    _activeRequestToken = null;
    _activeRequestSnapshotStarted = false;
    _activeRequestSnapshotPendingToken = null;
  }

  /// Answer a message without the model, using the deterministic planner and
  /// the offline assistant. This is what makes the keyless chat a normal
  /// conversation instead of an error: it always says something useful, and
  /// when it cannot plan, it asks for what it needs.
  Future<void> _appendOfflinePlan(
    String text,
    Object error, {
    required int turnToken,
    bool privateMode = false,
    List<ChatImage> attachments = const [],
  }) async {
    final conversationId = _conversation;
    final coordinated =
        _activeRequestToken == turnToken && _activeRequestText == text
        ? _activeRequestOutcome
        : null;
    if (coordinated?.isBlocked == true) {
      final explanations = coordinated!.interpretation.issues
          .map((issue) => issue.message)
          .where((message) => message.trim().isNotEmpty)
          .toSet()
          .toList();
      var answerText = [
        ...explanations,
        'Nothing was applied. The plan is unchanged until this request is resolved.',
      ].join('\n\n');
      final mem = _memory;
      if (mem == null || !mem.ready) {
        answerText +=
            '\n\nThis conversation is temporary because local storage is unavailable; reopening may not retain it.';
      }
      final answer = ChatMessage(
        role: 'model',
        text: answerText,
        createdAt: DateTime.now().toIso8601String(),
        source: AiStatus.plannerSource,
      );
      _state.observe(answer);
      final answerStateJson = _state.encode();
      if (mounted) {
        setState(() {
          _messages = [..._messages, answer];
          _status = '';
        });
        _jumpToEnd();
      }
      if (mem != null && mem.ready) {
        Object? stateSaveError;
        Object? transcriptSaveError;
        try {
          await mem.setSessionState(conversationId, answerStateJson);
        } catch (saveError) {
          stateSaveError = saveError;
        }
        try {
          await mem.logChat(answer, conversation: conversationId);
        } catch (saveError) {
          transcriptSaveError = saveError;
        }
        if (stateSaveError != null || transcriptSaveError != null) {
          final notice = transcriptSaveError != null && stateSaveError != null
              ? 'The clarification answer is visible, but it and the conversation state could not be saved.'
              : transcriptSaveError != null
              ? 'The clarification answer is visible, but it could not be saved in the transcript.'
              : 'The clarification answer is visible, but its conversation state could not be saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: turnToken,
            turnCreatedAt: answer.createdAt,
            message: notice,
          );
        }
      }
      _activeRequestOutcome = null;
      _activeRequestText = '';
      return;
    }
    final normalized = CasualEnglish.normalize(text);
    final helpOnly =
        RequestRouteSelector.isHelpOnly(text) ||
        (attachments.isNotEmpty &&
            !AttachmentIntent.read(text).mutationRequested);
    NetworkIntent? plan = helpOnly ? _lastIntent : null;
    List<String> suggestions = const [];
    bool briefChanged = false;
    // THE TENTATIVE GATE RUNS FIRST - before the pending questions, because a
    // what-if must not be read as an answer either: "what if we used OSPF?"
    // while the routing question is open would otherwise fill it in. An
    // exploring turn is answered as a conversation and changes nothing: no
    // plan, no brief, no cards, no remembered answer.
    if (!ScopeGate.isOffTopic(text) &&
        TentativeLanguageService.analyze(
          normalized.isEmpty ? text : normalized,
        ).tentative) {
      await _answerTentative(text, normalized, privateMode: privateMode);
      return;
    }
    // A PENDING QUESTION TURNS THE NEXT MESSAGE INTO ITS ANSWER: when this
    // message resolves one, apply it, remember it for this environment, and
    // do not treat it as a new request. Unresolved text falls through to the
    // normal routing (the user changed the subject; the questions stay).
    // Deliberately BEFORE the help gate: a bare topic word ("OSPF") is
    // exactly the shape a typed or tapped answer has, and a resolver miss
    // falls through to the help branches untouched.
    if (_state.pendingQuestionIds.isNotEmpty &&
        !NetworkingHelpReader.asksForExplanation(text) &&
        !ScopeGate.isOffTopic(text)) {
      _bindLegacyPendingQuestionContexts();
      final answered = await _resolvePendingClarification(
        normalized.isEmpty ? text : normalized,
      );
      // Only a message that RESOLVES a pending question can be an answer, so
      // only that message can be refused for being stale. The check used to
      // run first, against any message at all: while a question asked about an
      // older plan revision was open, a correction that answered nothing -
      // "not 99 servers 3 servers AAA, dhcp, and http" - was still swallowed
      // with "I did not apply that answer", and the user's fix was lost
      // instead of being planned. Unanswered text falls through to the normal
      // routing below, as it does when no question is open.
      if (answered.isNotEmpty) {
        if (_hasStalePendingQuestionContext()) {
          await _rejectStalePendingAnswer();
          return;
        }
        await _applyClarificationAnswers(answered);
        return;
      }
    }
    // An off-topic message gets the scope decline, never a parsed plan: the
    // standing plan and its action cards stay untouched.
    if (!helpOnly && !ScopeGate.isOffTopic(text)) {
      final sharedOutcome =
          _activeRequestToken == turnToken && _activeRequestText == text
          ? _activeRequestOutcome
          : null;
      if (sharedOutcome?.candidate != null) {
        final reconciled = sharedOutcome!.candidate!;
        _lastIntent = reconciled;
        _lastBrief = sharedOutcome.brief;
        _state
            .withLastBrief(_lastBrief)
            .withIntentJson(
              jsonEncode(reconciled.toJson(includeSecrets: false)),
            );
        briefChanged = _activeBriefChanged;
        plan = reconciled;
        suggestions = PlannerSuggestionsService.forIntent(
          reconciled,
          target: _target,
        );
        _activeRequestOutcome = null;
        _activeRequestText = '';
      } else {
        try {
          final rules = await _learnedRules();
          final prefs = await _learnedPrefs();
          // Hardware and connection parsing needs the original formatting:
          // CasualEnglish.normalize collapses inventory lines and separators.
          // Use normalized text for turn intent below, but parse the user's
          // unmodified message so named devices and ranges survive.
          final parsed = NetworkIntent.parseSimple('offline-chat', text);
          final withMemory = PlannerMemoryService.apply(
            parsed,
            rules: rules,
            preferences: prefs,
            instruction: text,
          );
          // The offline planner is the one that always exists, so its plan is what
          // the builder offers to compile. Same decision as the online path - one
          // entry point, so the two cannot disagree about what is being built.
          final brief = normalized.isEmpty ? text : normalized;
          final outcome = NetworkIntent.followUp(
            previous: _previousIntent,
            previousBrief: _previousBrief,
            brief: brief,
            parsed: withMemory,
            project: 'offline-chat',
          );
          // A merged plan came from a re-read of the original request, so the
          // learned rules are applied to it too rather than lost in the merge.
          final reconciled = identical(outcome.plan, withMemory)
              ? outcome.plan
              : PlannerMemoryService.apply(
                  outcome.plan,
                  rules: rules,
                  preferences: prefs,
                  instruction: outcome.brief,
                );
          _lastIntent = reconciled;
          _lastBrief = outcome.brief;
          // The reconciled plan is what the reply and the build card below
          // describe, so it is also what this conversation must record: the
          // caller already recorded its first parse of this turn (which ran
          // without the learned rules), and leaving that record in place
          // would bring a different network back on reopen than the one on
          // the screen right now.
          _state
              .withLastBrief(_lastBrief)
              .withIntentJson(
                jsonEncode(reconciled.toJson(includeSecrets: false)),
              );
          // THE BRIEF: fold what this turn settled into the running brief -
          // the user's words first, then what the plan shows they decided,
          // then the environment profile for what nobody said. The brief, not
          // the parse, decides when a build is offered.
          final briefTurn = DesignBriefService.briefForTurn(
            previous: _brief,
            normalizedText: brief,
            parsedPlan: reconciled,
            profile: await _loadEnvironmentProfile(),
            // Taught rules are the user's own words, just older: they fill
            // the brief at user rank so the app never asks what it has
            // already been told ("always use ospf" answers the routing
            // question before it is asked).
            standingRules: rules,
          );
          _brief = briefTurn.brief;
          _state.briefJson = jsonEncode(_brief.toJson());
          briefChanged = briefTurn.changed;
          // The answer describes the plan that actually stands, not the one this
          // message parsed to on its own. "Use OSPF" parses to an empty brief, and
          // the parser's fallback lab is not what the user has been building.
          plan = reconciled;
          suggestions = PlannerSuggestionsService.forIntent(
            reconciled,
            target: _target,
          );
        } catch (_) {
          plan = null;
        }
      }
    } // !isOffTopic
    final reason = error
        .toString()
        .replaceFirst('Exception: ', '')
        .split('\n')
        .first
        .trim();
    // SCREENSHOTS, READ WITHOUT A KEY: the engine's own Tesseract reads an
    // attached image locally - nothing leaves the device, no model needed.
    // The text is quoted as machine-read evidence beside the answer; it is
    // never interpreted, because the offline corpus has no picture
    // understanding and invented confidence is what this app refuses.
    var imageBlock = '';
    var imageNote = '';
    if (attachments.isNotEmpty) {
      final svc = _engine();
      if (await svc.healthy) {
        final evidence = await AttachmentOcr.read(
          attachments,
          readBase64: ChatService().readBase64,
          ocr: svc.ocrImageBase64,
        );
        imageBlock = evidence.block;
        imageNote = evidence.note;
        if (evidence.any && normalized.trim().isEmpty && text.trim().isEmpty) {
          // An image-only turn: the extracted text IS the subject. Show it
          // and ask what the user wants to know about it.
          _revealAnswer(
            ChatMessage(
              role: 'model',
              text: '',
              createdAt: DateTime.now().toIso8601String(),
            ),
            '$imageBlock\n\nTell me what you want to know about this - for '
            'example "what error does this show?" or "which interface is '
            'down?". No API key is needed.',
          );
          return;
        }
      } else {
        imageNote =
            'I can\'t read the attached image without the local engine '
            '(no API key needed once it\'s running), and this reply was '
            'written without a model.';
      }
    }
    // LEARNED ANSWERS: the same question answered by the keyed model
    // before is replayed here, offline. Loaded before the reply so the
    // assistant can lead with the exact answer the model gave. When no
    // exact row exists, the concept store is consulted instead, so a
    // differently-worded question still reaches what was learned (see
    // [ConceptKnowledge]) - the exact replay always wins when it has one.
    final mem = _memory;
    LearnedAnswer? learned;
    ConceptRetrieval? concept;
    if (mem != null && mem.ready) {
      try {
        learned = await mem.bestLearnedAnswer(text);
        if (learned == null || learned.answer.trim().isEmpty) {
          concept = await mem.retrieveConcepts(text);
        }
      } catch (_) {}
    }
    // The remembered environment: the advisor still believes the message
    // first, but facts it leaves unsaid come from here instead of falling
    // back to generic.
    final envProfile = await _loadEnvironmentProfile();
    // ASK BEFORE PLAN: with critical gaps still open, the chat asks instead
    // of committing a plan - unless the user insisted ("just build it"),
    // in which case the safe defaults are visible on the brief card.
    List<ClarificationQuestion> clarifying = const [];
    if (!helpOnly && plan != null && plan.nodes.isNotEmpty) {
      if (_brief.ready ||
          _isForcedBuild(normalized.isEmpty ? text : normalized)) {
        _setPendingQuestionIds(const [], plan: plan);
      } else {
        clarifying = await _clarificationsFor(plan, envProfile);
        _setPendingQuestionIds([for (final q in clarifying) q.id], plan: plan);
      }
    }
    var unsupportedGroup = helpOnly
        ? null
        : PacketTracerModelCompatibility.unsupportedExactModels(
            plan,
          ).firstOrNull;
    // Exact model support is checked before any design or build action. This
    // question takes priority over generic brief clarifications because the
    // user explicitly asked not to accept a silent hardware substitution.
    if (unsupportedGroup != null) {
      clarifying = const [];
      _setPendingQuestionIds(const [], plan: plan);
    }
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: normalized,
      target: _target,
      plan: plan,
      previousPlan: _previousIntent,
      suggestions: suggestions,
      modelError: reason,
      // The offline assistant is stateless without this: the turns are
      // how it remembers what the user asked first.
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: privateMode,
      // The user's stored style, so the keyless answers speak the same
      // personality the model prompt was given.
      styleTone: _styleTone,
      styleLength: _styleLength,
      // Files this conversation produced - "show saved networks" reports
      // what is real, including each build's verification note.
      knownArtifacts: [
        for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
      ],
      // An active troubleshooting ladder owns the turn: hand its state in
      // so the flow's next step (or its exit) is what gets answered.
      activeFlow: _state.flowState.isNotEmpty ? _state.flowState : null,
      // The learned answer for this exact question, when one exists; the
      // concept-level match underneath it, when the exact store is empty.
      learnedAnswer: learned,
      conceptKnowledge: concept,
      // The remembered venue/scale/budget/skill, when one has been learned.
      environmentProfile: envProfile,
      // The scale this conversation already settled - "20 employees" said
      // two turns ago is a fact the user stated, so advice about this office
      // must use it and the plan it offers must carry that many hosts.
      briefScale: _briefScale,
      // Critical gaps to ask about instead of committing a plan. Empty once
      // the brief is ready or the user insisted on a build.
      clarifyingQuestions: clarifying,
    );
    // A troubleshooting reply carries the flow's next state: store it (an
    // empty map means the flow ended and must not ghost into the next
    // turn), so the ladder survives a conversation reopen via
    // setSessionState below.
    if (reply.flowState != null) {
      _state.flowState = reply.flowState!;
    }
    // An answer that repaired the plan changed it: the repaired version is
    // what stands from here, so the card below is written for it and the next
    // turn plans on top of it instead of the broken one.
    final repaired = reply.repairedPlan;
    if (repaired != null && repaired.nodes.isNotEmpty) {
      _lastIntent = repaired;
      plan = repaired;
      unsupportedGroup = PacketTracerModelCompatibility.unsupportedExactModels(
        plan,
      ).firstOrNull;
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(repaired.toJson(includeSecrets: false)));
      // Park what the repair would teach. Nothing reads it until a build of
      // this exact plan comes back verified - see MemoryService.
      await _parkRepairLearning(repaired, reply.repairedFixes);
    }
    // A deterministic repair may have changed the plan after clarifications
    // were selected. Anchor the still-open questions to the plan that will be
    // persisted and shown, so the next valid answer is not mistaken for stale.
    if (_state.pendingQuestionIds.isNotEmpty) {
      _setPendingQuestionIds(
        _state.pendingQuestionIds,
        plan: _lastIntent ?? plan,
      );
    }
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: DateTime.now().toIso8601String(),
      // WHERE THIS ANSWER CAME FROM, on the turn itself: the offline
      // assistant. The words no longer open the answer (the header sign says
      // the state once, the source line sits under the turn), so the answer
      // can start with its content instead of an apology.
      source: _aiStatus.source,
      // Offered whether or not a key is set: the plan is already parsed, so
      // the .pkt can be built either way. The card is stamped with the plan
      // version the answer above describes, so the card, the summary and the
      // compiled file all name the same network.
      //
      // Not offered for an EMPTY plan. A greeting parses to a plan with no
      // devices, and a build card over it advertised "0 device(s), 0 link(s)"
      // and refused itself with the finding "No nodes defined" - a build
      // button for a network that does not exist yet.
      //
      // An advice answer carries its structured advice card alongside: the
      // recommendation, the options and the "Plan this" button render from
      // the payload, not from parsing the markdown back.
      //
      // THE BUILD CARD IS GATED ON THE BRIEF, not on the parse: with
      // clarifications pending there is nothing to compile yet - the answer
      // asks instead. The brief card rides when the brief moved, except on
      // the asking turn itself - see the action list below.
      actions: [
        if (!helpOnly &&
            unsupportedGroup == null &&
            plan != null &&
            plan.nodes.isNotEmpty &&
            clarifying.isEmpty)
          ..._planActions(plan),
        // The brief card rides when the brief moved - EXCEPT on the turn
        // that is asking: there the questions ARE the open list, and a card
        // repeating "still open" beside them says the same thing twice.
        if (unsupportedGroup == null && briefChanged && clarifying.isEmpty)
          _briefCardFor(_brief),
        if (unsupportedGroup == null && reply.advice != null)
          _adviceCardFor(reply.advice!),
      ],
    );
    final baseAnswerText = unsupportedGroup == null
        ? (imageBlock.isEmpty
              ? (reply.text.trim().isEmpty ? imageNote : reply.text)
              : '$imageBlock\n\n${reply.text.trim().isEmpty ? imageNote : reply.text}')
        : PacketTracerModelCompatibility.question(unsupportedGroup);
    final rememberedSummary = [
      for (final id in DesignBrief.slotIds)
        if (_brief.fact(id) case final fact?
            when fact.origin == BriefSource.remembered)
          '${DesignBriefService.labelFor(id)}: ${fact.display} '
              '(${fact.source})',
    ];
    final answerText = ResponsePresentation.apply(
      rememberedSummary.isEmpty
          ? baseAnswerText
          : '$baseAnswerText\n\nUsing your saved preferences: '
                '${rememberedSummary.join('; ')}.',
      _recordedOutcome?.interpretation.responsePreferences ??
          ResponsePreferenceReader.read(text),
      hasIssue:
          unsupportedGroup != null ||
          clarifying.isNotEmpty ||
          (_recordedOutcome?.clarifications.isNotEmpty ?? false),
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, turn];
      _status = '';
      _quickReplies = unsupportedGroup == null
          ? reply.quickReplies
                .where(
                  (suggestion) =>
                      !helpOnly || !BuildRequestReader.matches(suggestion),
                )
                .toList()
          : PacketTracerModelCompatibility.compatibleModels(unsupportedGroup)
                .map(
                  (model) =>
                      'Use $model for all ${unsupportedGroup!.count} ${unsupportedGroup.type}s',
                )
                .toList();
      // A plan that contradicts itself asks above the box; a plan that does
      // not clears the question.
      _planPrompt = _nextPlanPrompt(plan);
    });
    _jumpToEnd();

    // The offline answer is computed, not streamed - but it should still
    // arrive like an answer rather than appear whole. Progressively revealed,
    // the whole thing lands in well under a second.
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: turn.createdAt,
      actions: turn.actions,
    );
    if (!mounted || !_generation.isCurrent(turnToken)) return;
    // THE RECORD MUST NOT WAIT ON THE ANIMATION. The structured state is
    // written the moment the answer exists: the reveal is a courtesy, and a
    // conversation reopened - or an app killed - halfway through it must come
    // back to the plan on the screen, not to the turn's first parse. The
    // store writes that follow (the log, the teaching) still land when the
    // answer is whole.
    _state.observe(answer);
    final answerStateJson = _state.encode();
    final earlyStore = _memory;
    Object? answerStateSaveError;
    if (earlyStore != null && earlyStore.ready) {
      try {
        await earlyStore.setSessionState(conversationId, answerStateJson);
      } catch (saveError) {
        answerStateSaveError = saveError;
      }
    }
    if (answerStateSaveError == null) {
      _publishActiveContext(conversationId: conversationId);
    }
    if (!mounted || !_generation.isCurrent(turnToken)) return;
    _revealAnswer(
      turn,
      answerText,
      // OFFLINE TURNS ARE REMEMBERED TOO, once the answer is whole. They used
      // to be appended to the screen and nowhere else, so reopening a keyless
      // conversation showed the user's questions with none of the answers -
      // the app looked like it had lost half the chat.
      onDone: () async {
        final mem = _memory;
        if (mem == null || !mem.ready) return;
        Object? transcriptSaveError;
        try {
          await mem.logChat(answer, conversation: conversationId);
        } catch (saveError) {
          transcriptSaveError = saveError;
        }
        // THE UNANSWERED-QUESTIONS LOOP: a question the offline material
        // could not answer is the corpus's backlog, recorded locally
        // only. Ranked by how often it was asked, it is exactly which
        // topics to teach [OfflineKnowledge] next - real misses, not
        // guesses.
        if (reply.intent == 'missing') {
          try {
            await mem.recordOpenQuestion(text);
          } catch (_) {}
        }
        // Same preference auto-teach as the model path: "always use a
        // 4331" typed while offline is a rule too.
        try {
          await _autoTeachPreference(text);
        } catch (_) {}
        // And the environment profile learns the same way offline.
        try {
          await _updateEnvironmentProfile(text);
        } catch (_) {}
        if (_conversation == conversationId) {
          try {
            await _autoTitleFirstTurn(mem);
          } catch (_) {}
        }
        if (transcriptSaveError != null || answerStateSaveError != null) {
          final notice =
              transcriptSaveError != null && answerStateSaveError != null
              ? 'The answer is visible, but it and the final conversation state could not be saved.'
              : transcriptSaveError != null
              ? 'The answer is visible, but it could not be saved in the transcript. It may be missing when you reopen this chat.'
              : 'The answer is visible, but its final conversation state could not be saved.';
          _reportConversationPersistenceIssue(
            conversationId: conversationId,
            generationToken: turnToken,
            turnCreatedAt: answer.createdAt,
            message: notice,
          );
        }
        await _refreshConversations();
      },
    );
  }

  /// What every exploring answer says when its own branch did not already say
  /// it: the guarantee this gate exists to keep, in the user's words.
  static const String _exploringTail =
      '\n\nNothing in your lab changed - that was a what-if, not a change. '
      'Ask for it as a change ("make it 40 PCs", "use OSPF instead") and I '
      'will do it.';

  /// Answer an EXPLORING turn: "could we do it with 40 PCs?", "what if we
  /// used OSPF instead?", "would a DMZ be better here?".
  ///
  /// The standing plan is passed as CONTEXT - the question is about the lab
  /// that exists - and this method writes none of it back: no
  /// [NetworkIntent.followUp], no [DesignBrief] update, no build card, no
  /// remembered clarification. The reply still lands in the transcript like
  /// any other answer, because a conversation the app does not write down is
  /// a conversation it cannot continue after a reopen.
  Future<void> _answerTentative(
    String text,
    String normalized, {
    bool privateMode = false,
  }) async {
    final mem = _memory;
    LearnedAnswer? learned;
    ConceptRetrieval? concept;
    if (mem != null && mem.ready) {
      try {
        learned = await mem.bestLearnedAnswer(text);
        if (learned == null || learned.answer.trim().isEmpty) {
          concept = await mem.retrieveConcepts(text);
        }
      } catch (_) {}
    }
    final reply = OfflineAssistantService.reply(
      rawText: text,
      normalized: normalized,
      target: _target,
      plan: _lastIntent,
      previousPlan: _previousIntent,
      history: _messages.where((m) => !m.isError).toList(),
      privateMode: privateMode,
      styleTone: _styleTone,
      styleLength: _styleLength,
      knownArtifacts: [
        for (final f in _state.knownArtifacts) (name: f.name, note: f.note),
      ],
      activeFlow: _state.flowState.isNotEmpty ? _state.flowState : null,
      learnedAnswer: learned,
      conceptKnowledge: concept,
      environmentProfile: await _loadEnvironmentProfile(),
      // The questions wait: a what-if is not an answer to one, and asking
      // again in the middle of somebody wondering out loud is how a
      // conversation turns into a form.
      clarifyingQuestions: const [],
    );
    // EVERY exploring answer carries the guarantee unless it already says
    // it. Advice used to be exempt on the assumption that its closing line
    // said "nothing changed" - but an advice answer with no plan to offer
    // has no closing line at all, so a what-if about scale could leave the
    // user unsure whether the lab had moved. Only a decline (which speaks
    // for itself) and an answer already saying it may skip the line.
    final alreadySaysIt = RegExp(
      r'nothing (?:in your lab |in the plan )?changed',
      caseSensitive: false,
    ).hasMatch(reply.text);
    final body = reply.intent == 'offtopic' || alreadySaysIt
        ? reply.text
        : '${reply.text}$_exploringTail';
    if (!mounted) return;
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: DateTime.now().toIso8601String(),
      source: _aiStatus.source,
      actions: const [],
    );
    setState(() {
      _messages = [..._messages, turn];
      _status = '';
      _quickReplies = reply.quickReplies;
    });
    _jumpToEnd();
    final answer = ChatMessage(
      role: 'model',
      text: body,
      createdAt: turn.createdAt,
      actions: const [],
    );
    _state.observe(answer);
    // Reveal FIRST, persist after: a stored write can take a moment, and a
    // blank turn sitting under the question while it finishes is the app
    // looking stuck. The answer is already computed; let it start typing.
    _revealAnswer(
      turn,
      body,
      onDone: () async {
        final store = _memory;
        if (store == null || !store.ready) return;
        try {
          await store.logChat(answer, conversation: _conversation);
          await store.setSessionState(_conversation, _state.encode());
          await _autoTitleFirstTurn(store);
        } catch (_) {}
        await _refreshConversations();
      },
    );
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
  }

  void _reportConversationPersistenceIssue({
    required String conversationId,
    required String message,
    int? generationToken,
    String? turnCreatedAt,
  }) {
    if (!mounted || _conversation != conversationId) return;
    if (generationToken != null && !_generation.isCurrent(generationToken)) {
      return;
    }
    if (turnCreatedAt != null &&
        (_messages.isEmpty || _messages.last.createdAt != turnCreatedAt)) {
      return;
    }
    setState(() => _status = message);
  }

  /// Reveal a computed answer at a reading pace.
  ///
  /// One `Timer` at a time, held in [_reveal]. A reveal that is still running
  /// when the next turn arrives (or when the screen goes away) is *finished*
  /// rather than dropped: the answer is already written, and dropping it would
  /// lose the turn from the store.
  void _revealAnswer(
    ChatMessage template,
    String full, {
    VoidCallback? onDone,
  }) {
    _revealFinish?.call();
    if (full.isEmpty) {
      onDone?.call();
      return;
    }
    // The turn was appended by the caller, so it is the last one. Holding the
    // index keeps a later turn - another message in the same second - safe.
    final index = _messages.length - 1;
    var end = 0;
    var done = false;

    void write(String piece) {
      if (!mounted || index < 0 || index >= _messages.length) return;
      setState(() {
        final next = [..._messages];
        next[index] = ChatMessage(
          role: template.role,
          text: piece,
          createdAt: template.createdAt,
          actions: template.actions,
          // The source line survives the reveal: it is part of the turn,
          // not part of the text being typed out.
          source: template.source,
        );
        _messages = next;
      });
      _noteNewMessage();
    }

    void settle({required bool onScreen}) {
      if (done) return;
      done = true;
      _reveal?.cancel();
      _reveal = null;
      _revealFinish = null;
      _revealPersist = null;
      if (onScreen) write(full);
      onDone?.call();
    }

    void complete() => settle(onScreen: true);

    void step() {
      if (done) return;
      end = end + kRevealChunk >= full.length
          ? full.length
          : end + kRevealChunk;
      write(full.substring(0, end));
      if (end < full.length) {
        _reveal = Timer(kRevealTick, step);
      } else {
        complete();
      }
    }

    _revealFinish = complete;
    _revealPersist = () => settle(onScreen: false);
    step();
  }

  // --- attachments -------------------------------------------------------

  Future<void> _pickImageFiles() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );
      if (picked == null) return;
      for (final file in picked.files) {
        List<int>? bytes = file.bytes;
        if (bytes == null && file.path != null) {
          bytes = await File(file.path!).readAsBytes();
        }
        if (bytes == null) continue;
        final result = await _chat!.persistImage(
          bytes: bytes,
          name: file.name,
          mimeType: _mimeFor(file.name),
        );
        if (!mounted) return;
        if (!result.ok) {
          setState(() => _status = result.error);
          continue;
        }
        setState(() => _pending = [..._pending, result.image!]);
      }
    } catch (e) {
      // A person reads this, not a log: say what failed and what to do about
      // it, in the idiom of [SettingsService.engineBaseError]. The raw detail
      // rides along in brackets, the way the rest of the app keeps it.
      if (mounted) {
        setState(
          () => _status =
              'That file could not be attached. Check it is an image this '
              'device can open (PNG, JPG or WebP), then pick it again '
              '($e).',
        );
      }
    }
  }

  /// Attach a screenshot the run already saved. This is the useful one: the
  /// engine wrote the exact frame it was looking at when it got stuck.
  Future<void> _attachScreenshot() async {
    List<Map<String, dynamic>> shots;
    try {
      shots = await _engine().shots();
    } catch (e) {
      if (mounted) {
        setState(() => _status = AutopilotService.startHint);
      }
      return;
    }
    if (!mounted) return;
    if (shots.isEmpty) {
      setState(
        () => _status =
            'No evidence screenshots yet - run a build first, or attach an '
            'image file of your own.',
      );
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView.builder(
        itemCount: shots.length,
        itemBuilder: (context, index) {
          final shot = shots[index];
          final bytes = (shot['bytes'] as num?)?.toInt() ?? 0;
          return ListTile(
            dense: true,
            leading: const Icon(Icons.image_outlined),
            title: Text(shot['name']?.toString() ?? ''),
            subtitle: Text(
              '${shot['modified'] ?? ''}  ·  ${(bytes / 1024).round()} KB',
            ),
            onTap: () => Navigator.pop(context, shot['name']?.toString()),
          );
        },
      ),
    );
    if (choice == null || choice.isEmpty) return;
    setState(() => _status = 'Loading $choice...');
    final shot = await _engine().shot(choice);
    final encoded = (shot['data'] ?? '').toString();
    if (encoded.isEmpty) {
      if (mounted) {
        setState(
          () => _status =
              'That screenshot could not be read. Run the capture again, '
              'or attach an image file of your own ($choice).',
        );
      }
      return;
    }
    final result = await _chat!.persistImage(
      bytes: base64Decode(encoded),
      name: choice,
      mimeType: 'image/png',
    );
    if (!mounted) return;
    setState(() {
      if (result.ok) {
        _pending = [..._pending, result.image!];
        _status = '';
      } else {
        _status = result.error;
      }
    });
  }

  Future<void> _pasteText() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = (data?.text ?? '').trim();
      if (text.isEmpty) {
        if (mounted) {
          setState(
            () => _status =
                'The clipboard has no text. (Image paste needs a clipboard '
                'plugin this app does not ship; save the screenshot and use '
                'the image button instead.)',
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _input.text = _input.text.isEmpty ? text : '${_input.text}\n$text';
        _status = '';
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _status =
              'The clipboard could not be read. Copy the text again, or '
              'type it into the box by hand ($e).',
        );
      }
    }
  }

  String _mimeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/png';
  }

  // --- approving an action ----------------------------------------------

  Future<void> _runAction(int messageIndex, int actionIndex) async {
    if (!mounted || _busy) return;
    final message = _messages[messageIndex];
    final action = message.actions[actionIndex];
    final mem = _memory;
    setState(() => _busy = true);
    String outcome;
    try {
      switch (action.kind) {
        case 'save_rule':
          final rule = (action.payload['rule'] ?? '').toString().trim();
          if (mem == null || !mem.ready) {
            outcome = 'Memory is not ready, so nothing was saved.';
            break;
          }
          if (rule.isEmpty) {
            outcome = 'That rule was empty.';
            break;
          }
          final targets = (action.payload['targets'] ?? 'all')
              .toString()
              .trim();
          await mem.addRule(rule, targets: targets.isEmpty ? 'all' : targets);
          outcome = 'Rule saved - the planner will use it from now on.';
          break;
        case 'save_preference':
          final key = (action.payload['key'] ?? '').toString().trim();
          if (mem == null || !mem.ready) {
            outcome = 'Memory is not ready, so nothing was saved.';
            break;
          }
          if (key.isEmpty) {
            outcome = 'That preference had no name.';
            break;
          }
          await mem.setPref(key, (action.payload['value'] ?? '').toString());
          outcome = 'Preference saved.';
          break;
        case 'paste_cli':
        case 'config_pcs':
          outcome = await _startSidecarFix(action);
          // A change that was accepted is recorded as a structured
          // transaction BEFORE anything else can happen, so "undo that" later
          // has an exact answer instead of a guess.
          if (!outcome.toLowerCase().startsWith('failed') &&
              !outcome.toLowerCase().startsWith('nothing')) {
            await _recordChanges(action);
          }
          break;
        case 'run_control':
          outcome = await _runControl(action);
          break;
        case 'pkt_fix':
          outcome = await _applyPktFix(action);
          break;
        case 'pkt_undo':
          outcome = await _undoPktFix(action);
          break;
        case 'pkt_scan':
          final scanPath = '${action.payload['path'] ?? ''}';
          if (scanPath.isEmpty) {
            outcome = 'That card has no file path.';
            break;
          }
          await _scanPkt(scanPath, '${action.payload['name'] ?? scanPath}');
          outcome = 'Re-analyzed.';
          break;
        case 'pkt_import_plan':
          outcome = await _importScannedPlan(action);
          break;
        case 'pkt_open':
          final openPath = '${action.payload['path'] ?? ''}';
          if (openPath.isEmpty) {
            outcome = 'That card has no file path.';
            break;
          }
          // Smart route: Packet Tracer when the machine has it, the
          // built-in viewer when it does not - so the card works honestly
          // on machines the label could not know about when it was written.
          final openResult = await _openPktArtifact(
            openPath,
            buildWarnings: [
              for (final warning
                  in (action.payload['warnings'] as List? ?? const []))
                warning.toString(),
            ],
          );
          outcome = openResult.message;
          break;
        case 'pkt_export':
          outcome = await _exportBuiltPkt(action);
          break;
        case 'layout_preview':
          final opened = await _previewLayout(
            '${action.payload['style'] ?? ''}',
          );
          outcome = opened ? '' : 'There is no plan to preview yet.';
          break;
        case 'build_guide':
          outcome = await _showBuildGuide(action);
          break;
        case 'pkt_generate':
          await _buildPktFromPlan(action);
          outcome = '';
          break;
        case 'pkt_edit':
          final target = '${action.payload['path'] ?? _artifactPath}';
          if (target.trim().isEmpty) {
            outcome = 'That card has no file to edit.';
            break;
          }
          if (_artifactPath.trim().isNotEmpty &&
              !_samePath(target, _artifactPath)) {
            outcome =
                'That file is not the one this conversation produced, so I am '
                'not overwriting it.';
            break;
          }
          await _editPktInPlace(target);
          outcome = '';
          break;
        case 'ledger':
          outcome = await _showLedger();
          break;
        case 'open_project':
          final project = (action.payload['project'] ?? '').toString().trim();
          if (project.isEmpty) {
            outcome = 'No project name in that action.';
            break;
          }
          widget.onOpenProject?.call(project);
          outcome = 'Opened $project for review.';
          break;
        case 'check_plan':
          // Read-only: the same validator a build runs, on the plan this
          // conversation holds. Nothing is changed here.
          final checkedPlan = _lastIntent;
          if (checkedPlan == null || checkedPlan.nodes.isEmpty) {
            outcome = 'No plan is on the table yet.';
            break;
          }
          final findings = ValidatorService.validate(
            checkedPlan,
            target: _target,
          );
          if (!mounted) {
            outcome = '';
            break;
          }
          final errorCount = findings
              .where((i) => i.severity == 'error')
              .length;
          final warningCount = findings
              .where((i) => i.severity == 'warning')
              .length;
          final noteCount = findings.length - errorCount - warningCount;
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                findings.isEmpty
                    ? 'The plan is clean'
                    : HumanLanguage.findingsSummary(
                        errorCount,
                        warningCount,
                        noteCount,
                      ),
              ),
              content: SingleChildScrollView(
                child: SelectableText(
                  findings.isEmpty
                      ? 'The validator found nothing to fix in '
                            '"${checkedPlan.projectName}".'
                      : findings
                            .map(
                              (i) =>
                                  HumanLanguage.finding(i.severity, i.message),
                            )
                            .join('\n'),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          );
          outcome = findings.isEmpty
              ? 'Checked the plan: clean, nothing to fix.'
              : 'Checked the plan: ${HumanLanguage.count(findings.length, 'finding')} shown.';
          break;
        default:
          outcome = 'Unsupported action: ${action.kind}';
      }
    } catch (e) {
      outcome = 'Failed: ${e.toString().replaceFirst('Exception: ', '')}';
    }

    if (!mounted) return;
    // A failed action is NOT done. Marking it executed left a green "Done" on a
    // card whose work never happened, and removed the only way to try again.
    final failed =
        outcome.isEmpty ||
        outcome.toLowerCase().startsWith('failed') ||
        outcome.toLowerCase().startsWith('unsupported') ||
        outcome.toLowerCase().contains('not ready') ||
        outcome.toLowerCase().startsWith('nothing');
    setState(() {
      _busy = false;
      _status = outcome;
      if (failed) return;
      final executed = [...message.executed, actionIndex.toString()];
      final updated = message.copyWith(executed: executed);
      _messages = [..._messages];
      _messages[messageIndex] = updated;
    });
    if (!failed && mem != null && mem.ready && message.id != null) {
      try {
        await mem.updateChat(message.id!, _messages[messageIndex]);
      } catch (_) {}
    }
  }

  /// CLI / desktop corrections go through the same verified path as any other
  /// fix run: `mode: fixes` re-verifies on screen and reports honestly.
  Future<String> _startSidecarFix(ChatAction action) async {
    final svc = _engine();
    if (!await svc.healthy) return AutopilotService.startHint;
    final steps = <Map<String, dynamic>>[];
    if (action.kind == 'paste_cli') {
      final raw = (action.payload['configs'] as Map?) ?? const {};
      final configs = <String, String>{};
      raw.forEach((key, value) {
        final device = key.toString().trim();
        final body = value.toString().trim();
        if (device.isNotEmpty && body.isNotEmpty) configs[device] = body;
      });
      if (configs.isEmpty) return 'Nothing to type - the action had no CLI.';
      steps.add({
        'action': 'paste_cli',
        'configs': configs,
        'typing_delay_ms': 25,
      });
    } else {
      final raw = (action.payload['pcs'] as Map?) ?? const {};
      final pcs = <String, Map<String, String>>{};
      raw.forEach((key, value) {
        if (value is! Map) return;
        final device = key.toString().trim();
        final ip = (value['ip'] ?? '').toString().trim();
        if (device.isEmpty || ip.isEmpty) return;
        pcs[device] = {
          'ip': ip,
          'mask': (value['mask'] ?? '255.255.255.0').toString().trim(),
          'gw': (value['gw'] ?? '').toString().trim(),
        };
      });
      if (pcs.isEmpty) return 'Nothing to set - the action had no valid IPs.';
      steps.add({'action': 'config_pcs', 'pcs': pcs});
    }
    await svc.start({
      'project': _project.text.trim(),
      'steps': steps,
      'mode': 'fixes',
    });
    return 'Started a fix run. It verifies on screen and reports what it '
        'could not prove - watch the Detail tab, and use PAUSE/STOP here.';
  }

  /// Write what this action changed into the change log: one row per field,
  /// with the old value read out of the plan the app itself compiled.
  ///
  /// The old value is the important half. It comes from the plan's addressing
  /// (real data), not from the model's prose, which is what makes a later
  /// "undo that" a lookup rather than a recollection.
  Future<void> _recordChanges(ChatAction action) async {
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    final wanted = <_PendingChange>[];

    if (action.kind == 'paste_cli') {
      final configs = (action.payload['configs'] as Map?) ?? const {};
      configs.forEach((key, value) {
        final device = key.toString().trim();
        var iface = '';
        for (final rawLine in value.toString().split('\n')) {
          final line = rawLine.trim();
          final ifMatch = RegExp(
            r'^interface\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (ifMatch != null) {
            iface = ifMatch.group(1)!;
            continue;
          }
          final ipMatch = RegExp(
            r'^ip address\s+(\S+)\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (ipMatch != null) {
            wanted.add(
              _PendingChange(
                device: device,
                interface: iface,
                field: 'ipAddress',
                newValue: '${ipMatch.group(1)}/${_prefixOf(ipMatch.group(2)!)}',
              ),
            );
            continue;
          }
          final gwMatch = RegExp(
            r'^ip default-gateway\s+(\S+)',
            caseSensitive: false,
          ).firstMatch(line);
          if (gwMatch != null) {
            wanted.add(
              _PendingChange(
                device: device,
                interface: iface,
                field: 'defaultGateway',
                newValue: gwMatch.group(1)!,
              ),
            );
          }
        }
      });
    } else {
      final pcs = (action.payload['pcs'] as Map?) ?? const {};
      pcs.forEach((key, value) {
        if (value is! Map) return;
        final device = key.toString().trim();
        final ip = (value['ip'] ?? '').toString().trim();
        final mask = (value['mask'] ?? '').toString().trim();
        if (ip.isNotEmpty) {
          wanted.add(
            _PendingChange(
              device: device,
              interface: 'f0',
              field: 'ipAddress',
              newValue: mask.isEmpty ? ip : '$ip/${_prefixOf(mask)}',
            ),
          );
        }
        final gw = (value['gw'] ?? '').toString().trim();
        if (gw.isNotEmpty) {
          wanted.add(
            _PendingChange(
              device: device,
              interface: 'f0',
              field: 'defaultGateway',
              newValue: gw,
            ),
          );
        }
      });
    }

    var wrote = 0;
    for (final change in wanted) {
      try {
        await mem.logChange(
          conversation: _conversation,
          device: change.device,
          interface: change.interface,
          field: change.field,
          oldValue: _oldValueFor(change),
          newValue: change.newValue,
          source: 'chat:${action.kind}',
        );
        wrote++;
      } catch (_) {}
    }
    if (wrote > 0) _state.withChanges(await _changesFor());
  }

  /// The value in the plan the app compiled, or '' when it never knew one.
  String _oldValueFor(_PendingChange change) {
    final intent = _lastIntent;
    if (intent == null) return '';
    for (final addr in intent.addressing) {
      if (addr.node.toLowerCase() != change.device.toLowerCase()) continue;
      if (change.interface.isNotEmpty &&
          addr.iface.toLowerCase() != change.interface.toLowerCase()) {
        continue;
      }
      if (change.field == 'ipAddress') return addr.ipCidr;
      if (change.field == 'defaultGateway') {
        final octets = addr.ipCidr.split('/').first.split('.');
        if (octets.length == 4) {
          return '${octets[0]}.${octets[1]}.${octets[2]}.1';
        }
      }
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> _changesFor() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return const [];
    try {
      return await mem.recentChanges(conversation: _conversation, limit: 30);
    } catch (_) {
      return const [];
    }
  }

  /// "Undo that" / "undo the change to Router1" - answered from the change
  /// log, never from the model.
  ///
  /// This is the deterministic half of undo: the app looks up the exact
  /// transaction (device, interface, field, old value) and offers the reverse
  /// as a normal approvable action. The model is not asked which value it
  /// typed earlier, because it cannot know.
  Future<bool> _handlePktAnalysisFollowup(String text) async {
    if (_pending.isNotEmpty) return false;
    final analysis = PktAnalysisChat.decode(_state.captureAnalysisJson);
    if (analysis == null) return false;
    final labReview = '${analysis['labReview'] ?? ''}';
    if (labReview.isNotEmpty &&
        RegExp(
          r'^(?:what should i fix(?: in this file)?|how (?:do|can) i (?:fix|repair) (?:it|this|this file)|what do i do to fix it|ما الذي يجب إصلاحه في هذا الملف|كيف أصلح(?: هذا الملف)?)\s*[?؟.!]*$',
          caseSensitive: false,
        ).hasMatch(text.trim())) {
      final conversation = _conversation;
      final user = await _commitUserTurn(_makeUserTurn(text, const []));
      if (!mounted || conversation != _conversation) return true;
      _state.observe(user);
      final hash = '${analysis['artifactHash'] ?? ''}';
      await _appendOfflineAnswer(
        '**${analysis['name']}** · `${hash.length > 12 ? hash.substring(0, 12) : hash}`\n\n'
        '$labReview\n\n'
        'Verify traffic in Packet Tracer after making the change.',
      );
      return true;
    }
    // "USE THIS FILE AS MY LAB" - adopt the scanned capture as the standing
    // plan. Read before the Q&A engine: the phrase is about the file's
    // ROLE, not a question about its contents.
    if (PktImportRequest.matches(text)) {
      final user = ChatMessage(
        role: 'user',
        text: text,
        createdAt: DateTime.now().toIso8601String(),
      );
      if (!mounted) return true;
      setState(() {
        _messages = [..._messages, user];
        _busy = true;
        _status = 'Importing ${analysis['name'] ?? 'the file'}...';
      });
      _jumpToEnd();
      String outcome;
      try {
        outcome = await _importScannedPlan(
          ChatAction(
            kind: 'pkt_import_plan',
            payload: {
              'path': '${analysis['path'] ?? _capturePath}',
              'name': '${analysis['name'] ?? ''}',
            },
          ),
        );
      } catch (e) {
        outcome =
            'Could not import that file: '
            '${e.toString().replaceFirst('Exception: ', '')}';
      }
      if (!mounted) return true;
      final turn = ChatMessage(
        role: 'model',
        text: outcome,
        createdAt: DateTime.now().toIso8601String(),
        source: AiStatus.plannerSource,
      );
      setState(() {
        _messages = [..._messages, turn];
        _busy = false;
        _status = '';
      });
      _state.observe(turn);
      _jumpToEnd();
      final mem = _memory;
      if (mem != null && mem.ready) {
        try {
          await mem.logChat(turn, conversation: _conversation);
          await mem.setSessionState(_conversation, _state.encode());
        } catch (_) {}
      }
      return true;
    }
    final reply = PktAnalysisChat.answer(text, analysis);
    if (reply == null) return false;

    final user = ChatMessage(
      role: 'user',
      text: text,
      createdAt: DateTime.now().toIso8601String(),
    );
    final actions = <ChatAction>[];
    if (reply.fixes.isNotEmpty && reply.path.trim().isNotEmpty) {
      actions.add(
        ChatAction(
          kind: 'pkt_fix',
          summary: reply.actionSummary,
          payload: {
            'path': reply.path,
            'name': reply.name,
            'fixes': reply.fixes,
            'findingIds': reply.fixes
                .map((fix) => '${fix['id'] ?? ''}')
                .where((id) => id.isNotEmpty)
                .toSet()
                .toList(),
          },
        ),
      );
    }
    final turn = ChatMessage(
      role: 'model',
      text: reply.text,
      actions: actions,
      createdAt: DateTime.now().toIso8601String(),
    );
    _state.observe(user).observe(turn);
    if (!mounted) return true;
    setState(() {
      _messages = [..._messages, user, turn];
      _activity = const [];
      _busy = false;
      _status = '';
      _quickReplies = actions.isEmpty
          ? const ['What should I fix first?', 'What can this scan prove?']
          : const [];
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.ensureConversation(
          _conversation,
          project: _project.text.trim(),
        );
        await mem.logChat(user, conversation: _conversation);
        await mem.logChat(turn, conversation: _conversation);
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    return true;
  }

  Future<bool> _handleUndo(String text) async {
    if (!RegExp(r'\bundo\b', caseSensitive: false).hasMatch(text)) {
      return false;
    }
    final mem = _memory;
    if (mem == null || !mem.ready) return false;
    final devices = SessionState.devicesIn(text);
    final device = devices.isEmpty ? '' : devices.first;
    final change = await mem.lastChange(
      conversation: _conversation,
      device: device,
    );
    if (change == null) {
      _appendSystem(
        device.isEmpty
            ? 'I have no recorded change to undo in this conversation. I keep '
                  'an exact log of what I changed, so I will not guess at one.'
            : 'I have no recorded change to $device in this conversation.',
      );
      return true;
    }
    final target = (change['device'] ?? '').toString();
    final iface = (change['interface'] ?? '').toString();
    final field = (change['field'] ?? '').toString();
    final oldValue = (change['oldValue'] ?? '').toString();
    final newValue = (change['newValue'] ?? '').toString();
    if (oldValue.trim().isEmpty) {
      _appendSystem(
        'I changed $target $iface $field to "$newValue", but I never had a '
        'previous value for it - so there is nothing to restore. Say what it '
        'should be and I will set it.',
      );
      return true;
    }

    final action = _revertAction(target, iface, field, oldValue);
    final summary =
        '$target${iface.isEmpty ? '' : ' $iface'} $field: '
        '"$newValue" -> "$oldValue"';
    final turn = ChatMessage(
      role: 'model',
      text:
          'Undoing the change I made (change '
          '#${change['actionId']}, recorded ${_stamp((change['createdAt'] ?? '').toString())}):\n'
          '\n'
          '- device: $target\n'
          '- interface: ${iface.isEmpty ? '(none)' : iface}\n'
          '- field: $field\n'
          '- current value: "$newValue"\n'
          '- value I will restore: "$oldValue"\n'
          '\n'
          'That is the exact transaction from the change log, not a '
          'reconstruction. Approve the card and it goes through the same '
          'verified path as any other fix.',
      actions: [
        ChatAction(
          kind: action.kind,
          payload: action.payload,
          summary: 'Undo: $summary',
        ),
      ],
      createdAt: DateTime.now().toIso8601String(),
    );
    setState(() => _messages = [..._messages, turn]);
    _jumpToEnd();
    try {
      await mem.logChat(turn, conversation: _conversation);
    } catch (_) {}
    return true;
  }

  /// Park what a repair pass would teach, against the plan it repaired.
  ///
  /// This records nothing a plan can read: the rules sit next to the plan's
  /// fingerprint until a build of that plan verifies, and are dropped if it
  /// fails. Failures here are swallowed on purpose - a memory hiccup must not
  /// cost the user the answer they asked for.
  Future<void> _parkRepairLearning(
    NetworkIntent plan,
    List<RepairFix> fixes,
  ) async {
    final mem = _memory;
    if (mem == null || !mem.ready || fixes.isEmpty) return;
    try {
      await mem.noteRepairedPlan(plan: plan, fixes: fixes, target: _target);
    } catch (_) {}
  }

  Future<bool> _handlePacketTracerModelChoice(String text) async {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    final groups = PacketTracerModelCompatibility.unsupportedExactModels(plan);
    if (groups.isEmpty) return false;

    UnsupportedPacketTracerModel? selectedGroup;
    String? selectedModel;
    for (final group in groups) {
      final model = PacketTracerModelCompatibility.selectedCompatibleModel(
        text,
        group,
      );
      if (model != null) {
        selectedGroup = group;
        selectedModel = model;
        break;
      }
    }
    if (selectedGroup == null || selectedModel == null) return false;

    final updated = PacketTracerModelCompatibility.applyChoice(
      plan,
      selectedGroup,
      selectedModel,
    );
    final remaining = PacketTracerModelCompatibility.unsupportedExactModels(
      updated,
    );
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: stamp);
    final answerText = remaining.isNotEmpty
        ? PacketTracerModelCompatibility.question(remaining.first)
        : 'Updated '
              '${HumanLanguage.count(selectedGroup.count, '${selectedGroup.type} device')} '
              'to $selectedModel. All device names, links, and the '
              '${updated.nodes.length}-device inventory are unchanged. Choose a '
              'network design to continue.';
    final actions = remaining.isEmpty ? _planActions(updated) : <ChatAction>[];
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: stamp,
      source: _aiStatus.source,
      actions: actions,
    );
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: stamp,
      source: _aiStatus.source,
      actions: actions,
    );

    _lastIntent = updated;
    _state
        .withLastBrief(_lastBrief)
        .withIntentJson(jsonEncode(updated.toJson(includeSecrets: false)));
    _setPendingQuestionIds(const [], plan: updated);
    _state.observe(answer);
    if (!mounted) return true;
    setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = remaining.isEmpty
          ? const []
          : PacketTracerModelCompatibility.compatibleModels(remaining.first)
                .map(
                  (model) =>
                      'Use $model for all ${remaining.first.count} ${remaining.first.type}s',
                )
                .toList();
      _planPrompt = _nextPlanPrompt(updated);
    });
    _jumpToEnd();

    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    _revealAnswer(turn, answerText);
    return true;
  }

  /// Repair the standing plan when asked, or explain its blockers when the
  /// user asks what needs to change. The advice path is read-only.
  ///
  /// This is the missing half of the build card's refusal: the card names the
  /// findings that would be baked into the .pkt, and until this existed there
  /// was no way to act on them from the chat at all - saying "fix the plan"
  /// got the same plan described back, and the disabled button stayed
  /// disabled. Returns false when there is no plan or the message is neither
  /// a repair request nor a question about the build blockers.
  Future<bool> _handlePlanRepair(String text) async {
    final asksHow = OfflineAssistantService.asksHowToFixPlan(text);
    // 'apply fix: <kind>' comes from the per-finding Apply buttons: ONE
    // deterministic repair pass, nothing else. Parsed here so the machine
    // wording never has to look like a human repair request.
    final onlyFix = RegExp(
      r'^apply fix:\s*([a-z_]+)$',
      caseSensitive: false,
    ).firstMatch(text.trim().toLowerCase());
    if (!asksHow &&
        onlyFix == null &&
        !OfflineAssistantService.looksLikeRepairRequest(text)) {
      return false;
    }
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return false;
    final unsupportedModel =
        PacketTracerModelCompatibility.unsupportedExactModels(plan).firstOrNull;
    if (unsupportedModel != null) {
      await _askPacketTracerModelChoice(text, unsupportedModel);
      return true;
    }
    _revealFinish?.call();
    // Keep the pre-repair plan: the answer says what changed, and the next
    // turn still needs to know which lab the user was looking at.
    if (!asksHow) _previousIntent = plan;
    // "fix every finding you got then build" is ONE request: the repair runs,
    // and when it clears the plan the build follows without a second click.
    // The reply's wording is told about the build half, so it never asks for
    // the click the user already gave.
    final wantsBuild = OfflineAssistantService.asksToBuildAfterRepair(text);
    final only = onlyFix == null ? null : {onlyFix.group(1)!};
    final reply = asksHow
        ? OfflineAssistantService.explainPlanRepair(plan: plan, target: _target)
        : OfflineAssistantService.fixPlan(
            plan: plan,
            target: _target,
            suggestions: PlannerSuggestionsService.forIntent(
              plan,
              target: _target,
            ),
            andBuild: wantsBuild,
            only: only,
          );
    final repaired = reply.repairedPlan;
    if (repaired != null) {
      _lastIntent = repaired;
      _state
          .withLastBrief(_lastBrief)
          .withIntentJson(jsonEncode(repaired.toJson(includeSecrets: false)));
      await _parkRepairLearning(repaired, reply.repairedFixes);
    }
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: text, createdAt: stamp);
    final turn = ChatMessage(
      role: 'model',
      text: reply.text,
      createdAt: stamp,
      // A fresh card, stamped with the plan that stands NOW. This is what
      // replaces a refused card: the user never has to retype the brief or
      // ask a second time to get a buildable plan.
      actions: repaired == null || repaired.nodes.isEmpty
          ? const <ChatAction>[]
          : _planActions(repaired),
    );
    if (!mounted) return true;
    setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = reply.quickReplies;
    });
    _jumpToEnd();
    final mem = _memory;
    if (mem != null && mem.ready) {
      try {
        await mem.logChat(ask, conversation: _conversation);
        await mem.logChat(turn, conversation: _conversation);
        await mem.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    // The build half of "fix these then build". Only when the repair actually
    // left nothing blocking: a build that would ship the findings the answer
    // just listed is exactly the dead end this path exists to remove.
    if (wantsBuild &&
        repaired != null &&
        repaired.nodes.isNotEmpty &&
        OfflineAssistantService.blockingFindings(
          repaired,
          target: _target,
        ).isEmpty) {
      await _buildPktFromPlan(_buildCardFor(repaired));
    }
    return true;
  }

  Future<void> _askPacketTracerModelChoice(
    String userText,
    UnsupportedPacketTracerModel group,
  ) async {
    _revealFinish?.call();
    final stamp = DateTime.now().toIso8601String();
    final ask = ChatMessage(role: 'user', text: userText, createdAt: stamp);
    final answerText = PacketTracerModelCompatibility.question(group);
    final turn = ChatMessage(
      role: 'model',
      text: '',
      createdAt: stamp,
      source: _aiStatus.source,
    );
    final answer = ChatMessage(
      role: 'model',
      text: answerText,
      createdAt: stamp,
      source: _aiStatus.source,
    );
    _state.observe(answer);
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, ask, turn];
      _status = '';
      _quickReplies = PacketTracerModelCompatibility.compatibleModels(group)
          .map((model) => 'Use $model for all ${group.count} ${group.type}s')
          .toList();
      _setPendingQuestionIds(const [], plan: _lastIntent);
    });
    _jumpToEnd();
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.logChat(ask, conversation: _conversation);
        await store.logChat(answer, conversation: _conversation);
        await store.setSessionState(_conversation, _state.encode());
      } catch (_) {}
    }
    _revealAnswer(turn, answerText);
  }

  /// The reverse of one recorded field change, as a normal approvable action.
  ChatAction _revertAction(
    String device,
    String iface,
    String field,
    String oldValue,
  ) {
    if (field == 'ipAddress') {
      final parts = oldValue.split('/');
      final ip = parts.first;
      final mask = parts.length > 1 ? _maskOf(parts[1]) : '255.255.255.0';
      return ChatAction(
        kind: 'paste_cli',
        payload: {
          'configs': {
            device:
                '${iface.isEmpty ? '' : 'interface $iface\n'} ip address $ip $mask',
          },
        },
      );
    }
    if (field == 'defaultGateway') {
      final current = _lastIntent?.addressing.firstWhere(
        (a) =>
            a.node.toLowerCase() == device.toLowerCase() &&
            (iface.isEmpty || a.iface.toLowerCase() == iface.toLowerCase()),
        orElse: () => const InterfaceAddr(node: '', iface: '', ipCidr: ''),
      );
      return ChatAction(
        kind: 'config_pcs',
        payload: {
          'pcs': {
            device: {
              'ip': current == null || current.ipCidr.isEmpty
                  ? ''
                  : current.ipCidr.split('/').first,
              'mask': current == null || current.ipCidr.isEmpty
                  ? '255.255.255.0'
                  : _maskOf(
                      current.ipCidr.contains('/')
                          ? current.ipCidr.split('/').last
                          : '24',
                    ),
              'gw': oldValue,
            },
          },
        },
      );
    }
    return ChatAction(
      kind: 'paste_cli',
      payload: {
        'configs': {device: '$field $oldValue'},
      },
    );
  }

  static String _prefixOf(String mask) {
    final parts = mask.split('.');
    if (parts.length != 4) return mask;
    var bits = 0;
    for (final part in parts) {
      final octet = int.tryParse(part) ?? 0;
      for (var i = 7; i >= 0; i--) {
        if ((octet >> i) & 1 == 1) {
          bits++;
        }
      }
    }
    return '$bits';
  }

  static String _maskOf(String prefix) {
    final bits = int.tryParse(prefix.trim());
    if (bits == null || bits < 0 || bits > 32) return '255.255.255.0';
    var value = bits == 0 ? 0 : (0xFFFFFFFF << (32 - bits)) & 0xFFFFFFFF;
    return '${(value >> 24) & 0xFF}.${(value >> 16) & 0xFF}.'
        '${(value >> 8) & 0xFF}.${value & 0xFF}';
  }

  /// Name the conversation from its first exchange, once. The user can rename
  /// it afterwards, and a manual name is never overwritten.
  Future<void> _autoTitleFirstTurn(MemoryService mem) async {
    final meta = await mem.conversationMeta(_conversation);
    if (meta == null) return;
    if ((meta['title'] ?? '').toString().trim().isNotEmpty) return;
    final firstUser = _messages.firstWhere(
      (m) => m.isUser && m.text.trim().isNotEmpty,
      orElse: () => const ChatMessage(role: 'user', text: ''),
    );
    if (firstUser.text.trim().isEmpty) return;
    final title = ConversationTitles.generate(firstUser.text);
    if (title.trim().isEmpty || title == 'New chat') return;
    await mem.renameConversation(_conversation, title);
    await _refreshConversations();
  }

  Future<String> _runControl(ChatAction action) async {
    final svc = _engine();
    if (!await svc.healthy) return AutopilotService.startHint;
    final command = (action.payload['command'] ?? 'pause')
        .toString()
        .toLowerCase();
    switch (command) {
      case 'resume':
        await svc.resume();
        return 'Resume requested.';
      case 'stop':
        await svc.stop();
        return 'Stop requested.';
      default:
        await svc.pause();
        return 'Pause requested - the run parks at its next safe boundary.';
    }
  }

  // --- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    if (settings != null) _syncWindow(settings);
    // Android's back gesture closes whatever panel is riding over the chat
    // before it leaves the screen: a user who opened the conversation list
    // should not have to discover the barrier tap to get out.
    final width = MediaQuery.sizeOf(context).width;
    final overlayOpen =
        (width < sidebarBreakpoint && _sidebarOpen) ||
        (width < inspectorBreakpoint && _inspectorOpen);
    return CallbackShortcuts(
      // Desktop convention, scoped to the conversation: Ctrl+F (Cmd+F on a
      // Mac) opens search in THIS chat. The sidebar's search still answers
      // "which chat was that in?".
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
      },
      child: PopScope(
        canPop: !overlayOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || !overlayOpen) return;
          setState(() {
            _sidebarOpen = false;
            _inspectorOpen = false;
          });
        },
        child: _conversationLayout(),
      ),
    );
  }

  /// Where the conversation list and the inspector are wide enough to be
  /// columns rather than overlays. Named because the back-gesture handling
  /// above has to agree with the layout below.
  static const double sidebarBreakpoint = 1420;
  static const double inspectorBreakpoint = 1240;

  Widget _conversationLayout() {
    // Conversation first: the transcript takes every pixel that the two side
    // panels are not using, the list is centred on a reading measure, and
    // neither panel is ever allowed to be the reason the chat is cramped.
    //
    //  * wide window  - the conversation list is a column, the inspector is a
    //    column, and both collapse to give the chat the width back;
    //  * narrow window - the list slides over the chat instead of squeezing
    //    it, and the inspector does the same from the other side.
    return LayoutBuilder(
      builder: (context, constraints) {
        final roomForSidebar = constraints.maxWidth >= sidebarBreakpoint;
        final roomForInspector = constraints.maxWidth >= inspectorBreakpoint;
        if (roomForSidebar && !_sidebarAutoOpened) {
          _sidebarAutoOpened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_sidebarTouched) {
              setState(() => _sidebarOpen = true);
            }
          });
        }
        final chat = _chatColumn(roomForSidebar);
        final sidebar = ConversationSidebar(
          conversations: _conversations,
          activeId: _conversation,
          query: _conversationQuery,
          busy: _busy,
          project: _project.text.trim(),
          onNewChat: _startNewChat,
          onOpen: _openConversation,
          onRename: (id, title) => _renameConversation(id, title),
          onDelete: _deleteConversation,
          onSearch: (query) {
            _conversationQuery = query;
            _refreshConversations();
          },
          onCollapse: () {
            _sidebarTouched = true;
            setState(() => _sidebarOpen = false);
          },
        );

        final body = Row(
          children: [
            if (roomForSidebar && _sidebarOpen) sidebar,
            if (roomForSidebar && !_sidebarOpen)
              CollapsedConversationRail(
                onExpand: () {
                  _sidebarTouched = true;
                  setState(() => _sidebarOpen = true);
                },
                onNewChat: _startNewChat,
              ),
            Expanded(child: chat),
            if (roomForInspector && _inspectorOpen)
              NetworkInspector(
                project: _project.text.trim(),
                intent: _lastIntent,
                state: _state,
                changes: _changes,
                onClose: () => setState(() => _inspectorOpen = false),
              ),
          ],
        );

        // Narrow windows: the panels ride over the conversation and dismiss
        // with a tap, which keeps the chat the primary surface at any size.
        if (!roomForSidebar && _sidebarOpen) {
          return Stack(
            children: [
              body,
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _sidebarOpen = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.35)),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Material(child: sidebar),
              ),
            ],
          );
        }
        if (!roomForInspector && _inspectorOpen) {
          return Stack(
            children: [
              body,
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _inspectorOpen = false),
                  child: Container(color: Colors.black.withValues(alpha: 0.35)),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: Material(
                  child: NetworkInspector(
                    project: _project.text.trim(),
                    intent: _lastIntent,
                    state: _state,
                    changes: _changes,
                    onClose: () => setState(() => _inspectorOpen = false),
                  ),
                ),
              ),
            ],
          );
        }
        return body;
      },
    );
  }

  /// The conversation itself: header, transcript, status, composer.
  Widget _chatColumn(bool roomForSidebar) {
    // The composer travels. On an empty conversation it sits in the middle of
    // the page under the greeting, so the first thing the eye lands on is the
    // thing the user is about to use; once there is a transcript it pins to
    // the bottom edge where a chat box belongs. Everything else about this
    // column is the page: a title bar, the conversation, and the box.
    final empty = _messages.isEmpty;
    final settings = _settings;
    final showReadiness =
        !SettingsService.isMobile &&
        settings != null &&
        settings.loaded &&
        !settings.readinessDismissed;
    return Column(
      children: [
        _conversationHeader(roomForSidebar),
        _reviewedFileBar(),
        if (showReadiness)
          ReadinessPanel(
            items: _readinessItems(settings),
            onDismiss: settings.dismissReadiness,
          ),
        if (!SettingsService.isMobile &&
            _engineReachable == false &&
            !showReadiness)
          // One status bar at a time: while a build notice is on screen it
          // already says what the device can do, and the engine banner's
          // summary plus three buttons took enough height to leave the
          // conversation a sliver at a laptop-sized window.
          ListenableBuilder(
            listenable: PktBuildJobService.instance,
            builder: (context, _) =>
                PktBuildJobService.instance.status == PktBuildJobStatus.idle
                ? _engineBanner()
                : const SizedBox.shrink(),
          ),
        Expanded(
          child: empty
              ? _openingScreen()
              : Stack(
                  children: [
                    Semantics(
                      container: true,
                      label: 'Conversation with the NetBuilder assistant',
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                        // Dragging the conversation puts the phone keyboard
                        // away; on a short screen it otherwise covers half of
                        // what the person is trying to read.
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        // The typing bubble is for the wait before an answer
                        // starts. Once the answer is streaming in, its own
                        // bubble is already there and a second one would be a
                        // placeholder under a growing message. The activity
                        // panel rides after the last turn, where the work it
                        // describes just happened.
                        itemCount: _messages.length + (_waiting ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _messages.length && _waiting) {
                            return _centred(const TypingBubble());
                          }
                          return _centred(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_startsNewDay(index))
                                  _daySeparator(_messages[index].createdAt),
                                _bubble(index),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (!_atBottom && _messages.isNotEmpty)
                      Positioned(
                        right: AppTheme.s16,
                        bottom: AppTheme.s12,
                        child: JumpToLatest(
                          unseen: _unseen,
                          onTap: () => _jumpToEnd(),
                        ),
                      ),
                  ],
                ),
        ),
        if (_status.isNotEmpty)
          Container(
            width: double.infinity,
            color: AppPalette.panelAlt(Theme.of(context).colorScheme),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(_status, style: const TextStyle(fontSize: 12)),
                ),
                // RETRY: a failed turn keeps the typed message, so this
                // re-sends it without any retyping.
                if (_failedText != null)
                  TextButton(
                    onPressed: _busy ? null : _retry,
                    child: const Text('Retry'),
                  ),
              ],
            ),
          ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        // The token counter used to live here. It is a debugging readout, and
        // a permanent strip of it between the transcript and the box made the
        // chat look like a developer console. Its full report is still one
        // tap away in the tools sheet.
        if (!empty && !_activityDismissed && (_activity.isNotEmpty || _busy))
          ActivityTodoBar(
            entries: _activity,
            expanded: _activityOpen,
            working: _busy,
            onToggle: () => setState(() => _activityOpen = !_activityOpen),
            onDismiss: () => setState(() => _activityDismissed = true),
          ),
        if (!empty) _composer(),
      ],
    );
  }

  /// The opening screen: a greeting, a few things worth saying, and the box
  /// to say them in.
  ///
  /// The composer is ANCHORED to the bottom, the way every chat app anchors
  /// it: an input that floats mid-screen with dead space underneath reads as
  /// broken, and its position would jump once the first answer arrives. The
  /// greeting and the suggestion chips flex above it - scrolling inside
  /// themselves when the window is too short for them - so on a landscape
  /// phone or with large system text the box never leaves the window.
  Widget _openingScreen() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 260;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppTheme.s16,
            compact ? AppTheme.s8 : AppTheme.s16,
            AppTheme.s16,
            compact ? AppTheme.s4 : AppTheme.s8,
          ),
          child: Column(
            // Stretch, not centre: the composer holds an Expanded text field
            // and needs bounded width. In a short landscape window, reclaim
            // vertical space from decoration before squeezing the composer.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Flexible(child: SingleChildScrollView(child: _welcomeHead)),
              SizedBox(height: compact ? 0 : AppTheme.s16),
              _composer(),
            ],
          ),
        );
      },
    );
  }

  Widget get _welcomeHead => ChatWelcome(
    embedded: true,
    // A raw storage id ("chat 0:1228") is not a project name: the welcome
    // line only names REAL projects, otherwise it reads machine-speak.
    hasProject:
        _project.text.trim().isNotEmpty &&
        _project.text.trim() != 'default' &&
        !ConversationTitles.isRawId(_project.text.trim()),
    project: ConversationTitles.display(_project.text.trim()),
    onSuggestion: (suggestion) {
      // A chip writes the question into the box (and submits it) rather than
      // sending a canned string: the user keeps the words and can edit them
      // first.
      _input.text = _suggestionPrompt(suggestion);
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
      _composerFocus.requestFocus();
      if (suggestion != 'Create a network' &&
          suggestion != 'Open a .pkt project' &&
          suggestion != 'Analyze a network') {
        _send();
      }
    },
  );

  /// Everything in the transcript shares one centred reading measure, so a
  /// maximised window does not stretch a sentence across 2,000 pixels.
  Widget _centred(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: child,
    ),
  );

  static String _suggestionPrompt(String suggestion) => switch (suggestion) {
    'Analyze a network' => 'Analyze my network and tell me what is wrong.',
    'Troubleshoot connectivity' => 'Can PC1 reach Server0? If not, why?',
    'Open a .pkt project' => 'Open my saved .pkt project and summarize it.',
    'Check a configuration' => 'Check this configuration for mistakes:\n\n',
    'Create a network' =>
      'Build a small office network: 2 routers, 2 switches and 4 PCs.',
    _ => suggestion,
  };

  /// Switch to another conversation: its transcript, its summary and its
  /// structured state all come back with it.
  Future<void> _openConversation(String id) async {
    if (id == _conversation) return;
    if (_busy) {
      // Switching mid-answer would let the in-flight turn finish into the
      // conversation the user just opened, because the stream writes through
      // the live state. Stop first; the answer is kept.
      if (mounted) {
        setState(() {
          _status = 'Stop the current answer before switching conversations.';
        });
      }
      return;
    }
    setState(() {
      _conversationNavigationStarted = true;
      _project.text = id;
      _resetConversationState();
    });
    // Restore the text typed in THIS chat, not the one being left: the input
    // listener has already saved the old draft under the old conversation id.
    final draft = _drafts[id] ?? '';
    _input.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    _settings?.setLastProject(id);
    await _load();
    if (!mounted) return;
    setState(() => _conversationQuery = '');
  }

  Future<void> _renameConversation(String id, String title) async {
    if (_busy) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      await mem.renameConversation(id, title);
    } catch (_) {}
    await _refreshConversations();
  }

  Future<void> _deleteConversation(String id) async {
    if (_busy) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this conversation?'),
        content: const Text(
          'The transcript, its summary and its change log are removed. Saved '
          'rules and preferences are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await mem.clearChat(conversation: id);
    } catch (_) {}
    _drafts.remove(id);
    if (id == _conversation) {
      setState(_resetConversationState);
      _input.clear();
    }
    await _refreshConversations();
  }

  /// The conversation's own bar: which chat this is, the network it is about,
  /// how much is in it, and the controls that belong to the conversation
  /// rather than to the settings.
  ///
  /// This is what makes the chat feel like a chat app rather than one long
  /// scroll: a name, the network it concerns (so the same .pkt never has to be
  String _activeConversationTitle() {
    for (final row in _conversations) {
      if ((row['id'] ?? '').toString() == _conversation) {
        final rawTitle = (row['title'] ?? '').toString().trim();
        if (rawTitle.isNotEmpty &&
            rawTitle.toLowerCase() != 'default' &&
            !ConversationTitles.isRawId(rawTitle)) {
          return rawTitle;
        }
        break;
      }
    }
    final firstUser = _messages.firstWhere(
      (m) => m.isUser && m.text.trim().isNotEmpty,
      orElse: () => const ChatMessage(role: 'user', text: ''),
    );
    if (firstUser.text.trim().isNotEmpty) {
      final derived = ConversationTitles.generate(firstUser.text);
      if (derived.trim().isNotEmpty && derived != 'New chat') {
        return derived;
      }
    }
    return ConversationTitles.display(_conversation);
  }

  /// selected twice), a size, and the panels.
  Widget _conversationHeader(bool roomForSidebar) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final buttonStyle = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s8,
        vertical: AppTheme.s6,
      ),
      minimumSize: const Size(0, 34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: scheme.onSurfaceVariant,
      textStyle: theme.textTheme.labelMedium,
    );
    Widget headerAction({
      required String tooltip,
      required Widget icon,
      required String label,
      required VoidCallback? onPressed,
      required bool showLabel,
      bool selected = false,
    }) {
      if (!showLabel) {
        return IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          isSelected: selected,
          icon: icon,
          onPressed: onPressed,
        );
      }
      return Tooltip(
        message: tooltip,
        child: TextButton.icon(
          onPressed: onPressed,
          style: selected
              ? buttonStyle.copyWith(
                  foregroundColor: WidgetStatePropertyAll(scheme.primary),
                  backgroundColor: WidgetStatePropertyAll(
                    scheme.primary.withValues(alpha: 0.10),
                  ),
                )
              : buttonStyle,
          icon: icon,
          label: Text(label),
        ),
      );
    }

    // THE HEADER IS NOT A TOOLBAR. It exists to say which conversation this
    // is and to open a new one. Everything else that used to live here - the
    // model's status tag, the project chip, the message count, the clear
    // button - is state the user came here to talk, not to read. It is all
    // still reachable (the tools sheet, the sidebar, the inspector), and
    // what is left is the one bar a chat needs.
    return LayoutBuilder(
      builder: (context, constraints) {
        final showLabels = constraints.maxWidth >= 560;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Row(
            children: [
              // The conversation list. On a wide window it collapses to a rail
              // (and this button brings it back); on a narrow one it slides
              // over the chat, so this is the only way in.
              if (!roomForSidebar || !_sidebarOpen)
                headerAction(
                  tooltip: 'Show the conversation list',
                  icon: const Icon(Icons.view_sidebar_outlined, size: 18),
                  label: 'Chats',
                  showLabel: showLabels,
                  onPressed: () {
                    _sidebarTouched = true;
                    setState(() => _sidebarOpen = true);
                  },
                )
              else
                Icon(
                  Icons.forum_outlined,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
              const SizedBox(width: AppTheme.s8),
              Flexible(
                child: Text(
                  _activeConversationTitle(),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              const Spacer(),
              // The optional network panel: real topology, addressing and
              // validator findings for the plan on the table. A panel toggle is
              // the one non-essential control worth a permanent place - the
              // panel is the app's second surface, not a detail.
              headerAction(
                tooltip: _inspectorOpen
                    ? 'Hide the network inspector'
                    : 'Show the network inspector',
                icon: Icon(
                  _inspectorOpen ? Icons.lan : Icons.lan_outlined,
                  size: 18,
                ),
                label: 'Inspector',
                selected: _inspectorOpen,
                showLabel: showLabels,
                onPressed: () =>
                    setState(() => _inspectorOpen = !_inspectorOpen),
              ),
              headerAction(
                tooltip: 'Search in this conversation',
                icon: const Icon(Icons.search, size: 18),
                label: 'Find',
                showLabel: showLabels,
                onPressed: _openSearch,
              ),
              headerAction(
                tooltip: 'Export all chats for training',
                icon: _exportingChats
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_outlined, size: 18),
                label: 'Export',
                showLabel: showLabels,
                onPressed: _exportingChats ? null : _exportAllChatsForTraining,
              ),
              headerAction(
                tooltip: 'New chat',
                icon: const Icon(Icons.add_comment_outlined, size: 18),
                label: 'New chat',
                showLabel: showLabels,
                onPressed: _busy ? null : _startNewChat,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Export every conversation, the plans and builds behind them, generated
  /// files, open questions and a redacted app log as one local JSON document.
  ///
  /// This is deliberately a user action with a review dialog, not a background
  /// upload: the file is handed to the platform save dialog and nothing leaves
  /// the machine unless the user sends it. Generated .pkt files can contain
  /// lab credentials, so the dialog says to review the file before sharing it.
  Future<void> _exportAllChatsForTraining() async {
    if (_exportingChats) return;
    final memory = _memory;
    if (memory == null || !memory.ready) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Memory is still opening. Try the export again in a moment.',
          ),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Export all chats for training?'),
        content: const SingleChildScrollView(
          child: Text(
            'Creates one JSON file on this device. It includes every '
            'conversation, the plans and builds it produced, generated .pkt '
            'files, chat attachments, questions the offline material could '
            'not answer, and a redacted app log. Nothing is uploaded by the '
            'app.\n\n'
            'Review the file before sending it: chats can contain network '
            'details, and generated .pkt files can contain lab credentials. '
            'API keys and secure-storage values are never included.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('Export'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _exportingChats = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ChatExportService.export(
        memory: memory,
        buildJobs: PktBuildJobService.instance,
        diagnostics: () => AppDiagnostics.instance.exportText(),
      );
      if (!mounted) return;
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save NetBuilder chat export',
        fileName: result.fileName,
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: result.bytes,
      );
      if (path == null || path.trim().isEmpty) return;
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsBytes(result.bytes, flush: true);
      }
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            'Exported ${result.messages} messages, ${result.conversations} '
            'conversations and ${result.files} files to $path. Nothing was '
            'uploaded.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Chat export failed: $e')));
    } finally {
      if (mounted) setState(() => _exportingChats = false);
    }
  }

  /// Open a fresh conversation. The old one keeps its own transcript in
  /// memory and stays in the sidebar, so nothing is lost by starting over.
  Future<void> _startNewChat() async {
    final now = DateTime.now();
    final name =
        'chat ${now.hour}:${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    setState(() {
      _conversationNavigationStarted = true;
      _project.text = name;
      _resetConversationState();
      _unseen = 0;
    });
    // A new conversation starts with an empty box; the old chat's draft was
    // already saved by the input listener and returns when it is reopened.
    _input.clear();
    await _load();
  }

  /// Search the conversation that is open, and nothing else. The sidebar's
  /// search answers "which chat was that in?"; this one answers "where in
  /// THIS chat was it said" and takes the reader there. Keeping the two
  /// apart is what stops a mixed hit list from being one more place to lose
  /// one's place.
  void _openSearch() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConversationSearch(
        messages: _messages,
        onOpen: (message) {
          Navigator.of(sheetContext).pop();
          _scrollToMessage(message);
        },
        stamp: ChatScreen._stamp,
      ),
    );
  }

  /// Scroll the transcript to a message, the way a search result asks.
  ///
  /// The transcript is a lazy list: a bubble far off-screen has no context
  /// until it is built. So the jump is estimate-then-correct - a proportional
  /// guess puts the neighbourhood on stage within the builder's cache
  /// window, and [Scrollable.ensureVisible] then lands exactly on the turn.
  /// A bubble that never appears (the list changed while the sheet was
  /// open) just does not scroll: yanking the viewport somewhere else would
  /// be a wrong answer to a tap that named a specific turn.
  void _scrollToMessage(ChatMessage message) {
    final key = GlobalObjectKey(message);
    var attempts = 0;
    void reveal() {
      if (!mounted) return;
      final target = key.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: AppTheme.motionMedium,
          curve: Curves.easeOut,
          alignment: 0.05,
        );
        return;
      }
      if (!_scroll.hasClients || ++attempts > 4) return;
      final index = _messages.indexOf(message);
      if (index < 0) return;
      final max = _scroll.position.maxScrollExtent;
      final estimate = max * ((index + 1) / _messages.length);
      // clamp answers a num; the controller wants a double.
      _scroll.jumpTo(estimate.clamp(0.0, max).toDouble());
      WidgetsBinding.instance.addPostFrameCallback((_) => reveal());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => reveal());
  }

  /// The four things a first-run tester needs to know, in one place. The
  /// engine and Packet Tracer rows are live; the key and permission rows
  /// explain what is optional and what the app will never ask for.
  List<ReadinessItem> _readinessItems(SettingsService settings) {
    final engine = EngineStatus.instance;
    final engineState = _engineStarting || _engineReachable == null
        ? ReadinessState.checking
        : _engineReachable!
        ? ReadinessState.ready
        : ReadinessState.blocked;
    final ocrState = _engineReachable == true
        ? engine.hasOcr
              ? ReadinessState.ready
              : ReadinessState.optional
        : ReadinessState.checking;
    final provider = settings.providerName == 'openai'
        ? 'OpenAI-compatible'
        : 'Google Gemini';
    return [
      ReadinessItem(
        label: 'Local engine',
        detail: switch (engineState) {
          ReadinessState.ready =>
            'Running at ${settings.engineBase}. Live Packet Tracer control '
                'and generated .pkt files are available.',
          ReadinessState.blocked =>
            'No engine at ${settings.engineBase}. Planning, tools and .pkt '
                'files still work offline.',
          _ => 'Checking ${settings.engineBase}...',
        },
        state: engineState,
        actionLabel:
            engineState == ReadinessState.blocked && engine.canStartLocally
            ? 'Start'
            : null,
        onAction:
            engineState == ReadinessState.blocked && engine.canStartLocally
            ? _startEngine
            : null,
      ),
      ReadinessItem(
        label: 'Online model key',
        detail: settings.privateMode
            ? 'Private mode is on, so the model is never called. The offline '
                  'planner is active.'
            : settings.aiKeyPresent
            ? 'Configured for $provider. The key stays in this machine\'s '
                  'secure storage.'
            : 'No key set; the built-in planner answers offline. Add one only '
                  'if you want online model answers.',
        state: settings.privateMode || !settings.aiKeyPresent
            ? ReadinessState.optional
            : ReadinessState.ready,
        actionLabel: 'Settings',
        onAction: _openSettings,
      ),
      ReadinessItem(
        label: 'Packet Tracer',
        detail: switch (_ptInstalled) {
          true =>
            'Detected. Keep Packet Tracer open, maximized and focused during '
                'a live autopilot run.',
          false =>
            'Not detected. Offline .pkt building still works; install it for '
                'live autopilot control.',
          null => 'Looking for Packet Tracer on this PC...',
        },
        state: _ptInstalled == true
            ? ReadinessState.ready
            : _ptInstalled == false
            ? ReadinessState.optional
            : ReadinessState.checking,
        actionLabel: _ptInstalled == false ? 'Recheck' : null,
        onAction: _ptInstalled == false ? _recheckPacketTracer : null,
      ),
      ReadinessItem(
        label: 'OCR and permissions',
        detail: ocrState == ReadinessState.ready
            ? 'OCR is available for reading Packet Tracer CLI output. No '
                  'administrator rights are required; diagnostics stay local '
                  'and are redacted before export.'
            : ocrState == ReadinessState.optional
            ? 'OCR is not available. Live CLI checks may need manual review; '
                  'offline planning is unaffected.'
            : 'OCR and permissions are checked when the local engine starts.',
        state: ocrState,
      ),
    ];
  }

  /// Says plainly that the local `.pkt` engine cannot be reached, and offers
  /// the one thing that fixes it.
  ///
  /// Desktop-only: [SettingsService.isMobile] builds `.pkt` files on-device,
  /// so the chat column does not show an engine alarm there at all. The strip
  /// is compact and capped with its own scroll: on a short window with large
  /// text it must not take rows away from the transcript.
  Widget _engineBanner() {
    final address = _settings?.engineBase ?? '';
    final status = EngineStatus.instance;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 132),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.s10,
            AppTheme.s8,
            AppTheme.s10,
            AppTheme.s4,
          ),
          child: AppBanner(
            dense: true,
            tone: AppTone.danger,
            icon: Icons.cloud_off_outlined,
            message:
                'No .pkt engine at $address. Planning, tools and .pkt '
                'files all work without it.',
            actions: [
              if (_engineStarting)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (status.canStartLocally)
                TextButton(
                  onPressed: _startEngine,
                  child: const Text('Start engine'),
                ),
              TextButton(
                onPressed: _openSettings,
                child: const Text('Set address'),
              ),
              TextButton.icon(
                onPressed: status.isBusy ? null : _checkEngine,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Check again'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ask the engine whether anything answers there. Never assumed - and
  /// answered from [EngineStatus]'s cache, so a missing engine cannot make
  /// the chat feel slow.
  Future<void> _checkEngine() async {
    // Desktop engine status is not a phone capability. Do not turn the
    // default PC address into an alarm above the local chat.
    if (SettingsService.isMobile) return;
    final ok = await EngineStatus.instance.probe();
    if (!mounted) return;
    setState(() => _engineReachable = ok);
  }

  /// The banner's own "make it work" button: start the engine from here
  /// instead of sending the user to a terminal.
  Future<void> _startEngine() async {
    if (!EngineStatus.instance.canStartLocally) {
      _appendSystem(
        'This phone builds .pkt files on-device with its bundled templates. '
        'Live Packet Tracer control needs the desktop app; connecting to a PC '
        'engine is not supported.',
      );
      return;
    }
    setState(() => _engineStarting = true);
    final ok = await EngineStatus.instance.ensure(force: true);
    if (!mounted) return;
    setState(() {
      _engineStarting = false;
      _engineReachable = ok;
    });
    if (!ok) {
      _appendSystem(
        'I could not start the local engine.\n${EngineStatus.instance.summary}\n'
        'Everything except driving Packet Tracer still works. Open '
        '"Local engine status" from the feature hub for the full report.',
      );
    } else {
      _appendSystem('Local engine is running. Packet Tracer builds are ready.');
    }
  }

  /// The two capture actions, and a way through to everything else.
  ///
  /// Run controls, the ledger, GNS3, live context and the project name are not
  /// touched while chatting, so they live in Settings now; this sheet keeps only
  /// what a person actually reaches for mid-conversation.
  void _openTools() {
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _sheetHeader(theme, 'Capture'),
              ListTile(
                leading: const Icon(Icons.build_circle_outlined),
                title: const Text('Build a .pkt from the current plan'),
                subtitle: const Text(
                  'Offline - no Packet Tracer, no key '
                  'needed',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _buildCurrentPlan();
                },
              ),
              ListTile(
                leading: const Icon(Icons.router_outlined),
                title: const Text('Analyze a .pkt'),
                subtitle: const Text('Decrypt, audit and propose fixes'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickPkt();
                },
              ),
              const Divider(height: 1),
              _sheetHeader(theme, 'On this device'),
              // The phone route. The sidecar needs Python and a reachable
              // PC; on Android neither exists, so the app builds the save
              // itself from a template seed the user imports once.
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('Import a seed .pkt'),
                subtitle: Text(
                  _seedHint ?? 'Teach this device which hardware it can build',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _importSeedPkt();
                },
              ),
              ListTile(
                leading: const Icon(Icons.phone_iphone),
                title: const Text('Build a .pkt on this device'),
                subtitle: const Text(
                  'No PC, no server - writes the file to the app',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _buildOnDevice();
                },
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_outlined),
                title: const Text('Share the last .pkt'),
                subtitle: Text(
                  _artifactName.isEmpty
                      ? 'Send a built file to a PC or a friend'
                      : _artifactName,
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _shareArtifact();
                },
              ),
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: const Text('Share the transcript'),
                subtitle: const Text('This conversation as markdown'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _shareTranscript();
                },
              ),
              const Divider(height: 1),
              _sheetHeader(theme, 'Diagnostics'),
              // The model's state and the token report used to live in the
              // header and above the composer. As permanent furniture they
              // made the chat look like a console; as answers to "why did
              // that happen" they are exactly the right place.
              ListTile(
                leading: const Icon(Icons.psychology_outlined),
                title: Text('AI backend: ${_aiStatus.short}'),
                subtitle: Text(
                  _aiStatus.detail.isEmpty
                      ? 'Running locally.'
                      : _aiStatus.detail,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.memory_outlined),
                title: const Text('Context report'),
                subtitle: const Text(
                  'What the last request carried, and how much of '
                  'the window it used',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showContextReport();
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_sweep_outlined),
                title: const Text('Clear this conversation'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _clearChat();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetHeader(ThemeData theme, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Future<void> _clearChat() async {
    final mem = _memory;
    // The id is captured before the dialog: an empty id means "every
    // conversation" to the store, which is how one chat's Clear button used to
    // delete every transcript, summary and change log in the app.
    final id = _conversation;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear this conversation?'),
        content: Text(
          'This removes the "$id" transcript, its saved summary, its '
          'structured state and its change log. Other conversations, saved '
          'rules and preferences stay. Attachments are left on disk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (mem != null && mem.ready) {
      try {
        await mem.clearChat(conversation: id);
      } catch (_) {}
    }
    if (!mounted) return;
    _drafts.remove(id);
    _input.clear();
    setState(_resetConversationState);
    await _refreshConversations();
  }

  /// Corrections are new, explicit user turns through the same coordinator and
  /// persistence boundary as a typed edit. A dialog never holds mutation authority.
  Future<void> _fixOutcome(OutcomeCorrection correction) async {
    final intent = _lastIntent;
    final shown = _recordedOutcome;
    if (intent == null || _busy || shown == null) return;
    bool current() =>
        mounted &&
        !_busy &&
        _conversation == correction.projectId &&
        _lastIntent?.buildRevision == correction.buildRevision &&
        _recordedOutcome?.interpretation.turnId == correction.turnId;
    if (!current()) return;
    final fixed = await showDialog<String>(
      context: context,
      builder: (_) =>
          SlotFixDialog(label: correction.label, value: correction.value),
    );
    if (fixed == null || !mounted) return;
    if (!current()) {
      _appendSystem(
        'That correction belongs to an earlier project or plan. Nothing was changed; correct the current result instead.',
      );
      return;
    }
    final answer = fixed.trim();
    if (answer.isEmpty || answer == correction.value) return;
    final text = correction.slot == 'routing'
        ? 'change routing to $answer'
        : correction.slot.startsWith('count:')
        ? 'make it $answer ${correction.slot.substring(6)}s'
        : answer;
    _input.text = text;
    await _send();
    if (!mounted || _conversation != correction.projectId) return;
    final result = _recordedOutcome;
    if (result?.disposition == RequestDisposition.commit &&
        result?.interpretation.turnId != correction.turnId) {
      setState(() {
        _slotFixNote = 'Fixed: $answer ${correction.label}.';
      });
    }
  }

  RequestOutcome? get _recordedOutcome {
    if (_state.requestOutcomeJson.isEmpty) return null;
    try {
      return RequestOutcome.fromJson(jsonDecode(_state.requestOutcomeJson));
    } on FormatException {
      return null;
    }
  }

  /// Display only the outcome attached to this exact user turn. Legacy sessions
  /// without an association do not invent provenance by reparsing old text.
  Widget _intentUnderstood(int index) {
    if (index < 0 || index >= _messages.length) return const SizedBox.shrink();
    final message = _messages[index];
    final outcome = _recordedOutcome;
    if (outcome == null ||
        !message.isUser ||
        _state.requestOutcomeTurnCreatedAt.isEmpty ||
        _state.requestOutcomeTurnCreatedAt != message.createdAt) {
      return const SizedBox.shrink();
    }
    final latest = _messages.lastWhere((turn) => turn.isUser);
    if (!identical(message, latest)) return const SizedBox.shrink();
    final currentResponse =
        _recordedOutcome?.interpretation.responsePreferences;
    if (currentResponse?.configurationOnly == true) {
      return const SizedBox.shrink();
    }
    final snapshot = outcome.candidatePlan;
    final current =
        outcome.interpretation.projectId == _conversation &&
        (snapshot == null ||
            snapshot.buildRevision == _lastIntent?.buildRevision);
    return RequestOutcomeCard(
      outcome: outcome,
      isCurrent: current,
      correctionNote: _slotFixNote ?? '',
      onCorrect: _fixOutcome,
      onReply: (issueId, prompt) {
        if (!current) return;
        _input.text = prompt;
        _input.selection = TextSelection.collapsed(offset: prompt.length);
        _composerFocus.requestFocus();
      },
    );
  }

  /// Whether this turn opens a new calendar day in the transcript.
  ///
  /// A single-day chat stays exactly as it was: the first turn only earns a
  /// date when it is not from today, and later turns earn one when the day
  /// changes. That makes a conversation picked up over several days readable
  /// without putting a redundant "Today" over every fresh chat.
  bool _startsNewDay(int index) {
    final current = DateTime.tryParse(_messages[index].createdAt);
    if (current == null) return false;
    if (index == 0) return HumanLanguage.dayLabel(current) != 'Today';
    final previous = DateTime.tryParse(_messages[index - 1].createdAt);
    if (previous == null) return true;
    final a = current.toLocal();
    final b = previous.toLocal();
    return a.year != b.year || a.month != b.month || a.day != b.day;
  }

  /// A quiet date rule between turns: "Today", "Yesterday" or a full date.
  /// It reads as a separator, not as a message.
  Widget _daySeparator(String createdAt) {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      // A stable key so tests (and future scroll targets) can tell a date
      // rule apart from the sidebar's own date groups.
      key: const ValueKey('day-separator'),
      padding: const EdgeInsets.only(top: AppTheme.s2, bottom: AppTheme.s14),
      child: Row(
        children: [
          const Expanded(child: Divider(endIndent: AppTheme.s12)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.s10),
            child: Text(
              HumanLanguage.dayLabel(parsed),
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppPalette.mutedText(theme.colorScheme),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Expanded(child: Divider(indent: AppTheme.s12)),
        ],
      ),
    );
  }

  Widget _bubble(int index) {
    final message = _messages[index];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isUser = message.isUser;
    final isError = message.isError;
    final stamped = _stamp(message.createdAt);
    final dark = scheme.brightness == Brightness.dark;

    // THE WORDS ARE THE INTERFACE. The assistant's answer sits on the page
    // with no card behind it and no avatar beside it - a long answer reads
    // as a document, not as one tile in a stack of tiles. The user's turn is
    // the only filled thing on screen, because ownership has to be readable
    // in half a second while scrolling.
    final fill = isError
        ? AppPalette.dangerFill(scheme)
        : isUser
        ? AppPalette.neutralFill(scheme)
        : Colors.transparent;
    final ink = isError
        ? AppPalette.danger(scheme)
        : isUser
        ? scheme.onSurface
        : scheme.onSurface;

    // The key is the message object itself, so a search hit can name the
    // exact turn to scroll to: the result and the bubble are the same
    // object, and a rebuilt transcript derives the same key again. Two
    // live keys can never collide - a message object exists once in the
    // list.
    return KeyedSubtree(
      key: GlobalObjectKey(message),
      child: Semantics(
        // A boundary that does NOT absorb its children, so each turn is its
        // OWN node: a screen reader hears "Assistant said" / "You said"
        // first, then the content as its own node. Without this the ownership
        // label merged into one giant node with the whole answer in it - or
        // into the conversation container - and the speaker was never
        // announced.
        container: true,
        explicitChildNodes: true,
        label: isUser ? 'You said' : 'Assistant said',
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.s14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: isUser
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              if (!isUser && isError) ...[
                _avatar(isUser, isError),
                const SizedBox(width: AppTheme.s10),
              ],
              Flexible(
                child: Column(
                  crossAxisAlignment: isUser
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    _messageHeader(isUser, isError, stamped),
                    Container(
                      // ~66 characters at 14px: the reading-optimised measure
                      // (preset 03, Information Architects).
                      constraints: const BoxConstraints(
                        maxWidth: AppTheme.readingMeasure,
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.s14,
                        AppTheme.s12,
                        AppTheme.s14,
                        AppTheme.s12,
                      ),
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(AppTheme.rLg),
                        // A whisper of elevation under an assistant answer on
                        // light surfaces; on dark, separation is contrast.
                        boxShadow: dark || isUser || isError
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (message.text.trim().isNotEmpty)
                            // The bubble chooses the ink, so text and fill can
                            // never disagree (the invisible-text bug class).
                            Directionality(
                              textDirection: BidiText.isRtl(message.text)
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              child: DefaultTextStyle(
                                style:
                                    (theme.textTheme.bodyMedium ??
                                            const TextStyle())
                                        .copyWith(color: ink, height: 1.5),
                                // Headings, bullets, fenced code and tables
                                // render as such; selection is kept so commands
                                // can be copied.
                                child: SelectionArea(
                                  child: ChatMarkdownView(
                                    source: message.text,
                                    // A `.pkt` path in the answer is a
                                    // control: tap opens Packet Tracer when
                                    // this machine has it, the built-in
                                    // viewer when it does not.
                                    onFilePathTap: _onPktPathTap,
                                  ),
                                ),
                              ),
                            ),
                          if (message.images.isNotEmpty) ...[
                            const SizedBox(height: AppTheme.s8),
                            Wrap(
                              spacing: AppTheme.s6,
                              runSpacing: AppTheme.s6,
                              children: [
                                for (final image in message.images)
                                  _thumbnail(image),
                              ],
                            ),
                          ],
                          if (message.actions.isNotEmpty) ...[
                            const SizedBox(height: AppTheme.s8),
                            for (var i = 0; i < message.actions.length; i++)
                              if (message.actions[i].kind == 'advice_card')
                                _adviceCard(
                                  index,
                                  i,
                                  message.actions[i],
                                  message.executed.contains(i.toString()),
                                )
                              else if (message.actions[i].kind == 'brief_card')
                                BriefCardWidget(
                                  key: ValueKey('brief-card-$index-$i'),
                                  brief: _briefFromPayload(
                                    message.actions[i].payload,
                                  ),
                                  deviceCount:
                                      (message.actions[i].payload['devices']
                                              as num?)
                                          ?.toInt(),
                                )
                              else
                                _actionCard(
                                  index,
                                  i,
                                  message.actions[i],
                                  message.executed.contains(i.toString()),
                                ),
                          ],
                        ],
                      ),
                    ),
                    // The parse of THIS turn, under the turn it belongs to:
                    // what the planner understood, and the questions it still
                    // has - shown before the answer arrives, editable now.
                    if (isUser) _intentUnderstood(index),
                    // The message's own controls, OUTSIDE the bubble: copy,
                    // answer again, remember - quiet utilities under the turn.
                    _messageActions(index, message, isUser),
                    // WHERE an answer came from used to be a small-print
                    // line here; the mode is the app's state, not the
                    // message's, so it lives once in the top bar's AI pill
                    // and no longer repeats under every turn.
                  ],
                ),
              ),
              if (isUser) const SizedBox(width: AppTheme.s10),
              if (isUser) _avatar(isUser, isError),
            ],
          ),
        ),
      ),
    );
  }

  /// Whether this machine can hand a file to the operating system at all:
  /// desktops yes, phones no (there is no Packet Tracer on a phone to open
  /// it with, and no file association to route it).
  bool get _canOpenFiles =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Hands [path] to the operating system: the file association decides
  /// what opens it - a .pkt lands in Packet Tracer on a machine that has
  /// it. Returns false when the OS could not be asked or refused.
  Future<bool> _openExternally(String path) async {
    try {
      if (Platform.isWindows) {
        // `start` splits its arguments oddly: the empty string is the
        // window-title slot, so a path with spaces stays one argument.
        final r = await Process.run('cmd', ['/c', 'start', '', path]);
        return r.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final r = await Process.run('open', [path]);
        return r.exitCode == 0;
      }
      if (Platform.isLinux) {
        final r = await Process.run('xdg-open', [path]);
        return r.exitCode == 0;
      }
    } catch (_) {
      // A shell that will not cooperate is reported, not thrown: the chat
      // names the folder instead of dying on the user.
    }
    return false;
  }

  /// What tapping a built `.pkt` file does, decided in one place.
  ///
  /// Packet Tracer installed: the OS hands the file over and the real
  /// application opens it. Not installed: the built-in viewer draws the
  /// same network Packet Tracer-style - because the old behaviour on a
  /// machine without the app was a shell dialog asking how to open a file
  /// type it does not know, which reads as the app being broken. Returns
  /// what happened, in the words the chat (or a snackbar) reports.
  Future<({bool handled, String message})> _openPktArtifact(
    String path, {
    List<String> buildWarnings = const [],
  }) async {
    final name = path.split(RegExp(r'[\\/]')).last;
    bool installed;
    try {
      installed = await PacketTracerLocator.instance.isInstalled();
    } catch (_) {
      installed = false;
    }
    if (installed) {
      final opened = await _openExternally(path);
      return (
        handled: opened,
        message: opened
            ? 'Opening $name in Packet Tracer.'
            : 'I could not hand the file to the operating system. Open it '
                  'from its folder: $path',
      );
    }
    if (!mounted) {
      return (
        handled: false,
        message: 'The screen closed before the viewer could open.',
      );
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PktViewerScreen(
          filePath: path,
          intent: _lastIntent,
          positions: _layoutPositions(),
          buildWarnings: buildWarnings,
        ),
      ),
    );
    return (
      handled: true,
      message:
          'Packet Tracer was not found on this device, so the built-in '
          'viewer is showing $name.',
    );
  }

  /// The as-built canvas positions the engine echoed back with the build
  /// (`layout.positions`, `[x, y]` per device name), as Offsets. Null when
  /// this conversation holds none - the viewer then lets the canvas lay out
  /// the plan itself.
  Map<String, Offset>? _layoutPositions() {
    if (_layout.isEmpty) return null;
    final raw = _layout['positions'];
    if (raw is! Map) return null;
    final out = <String, Offset>{};
    raw.forEach((name, xy) {
      if (xy is List && xy.length >= 2) {
        final x = (xy[0] as num?)?.toDouble();
        final y = (xy[1] as num?)?.toDouble();
        if (x != null && y != null) out[name.toString()] = Offset(x, y);
      }
    });
    return out.isEmpty ? null : out;
  }

  /// The tap on a `.pkt` path inside an answer. Busy-guarded like every
  /// other chat control, and the outcome is said in a snackbar - a tap that
  /// opened something must say what it did.
  Future<void> _onPktPathTap(String path) async {
    if (_busy) return;
    final result = await _openPktArtifact(path);
    if (!mounted || result.message.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(result.message),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// The small print under an answer naming the backend that produced it
  /// was retired: the AI pill in the top bar carries that state now.
  /// Who said it and when. The name is a label rather than a badge: the
  /// bubble's own alignment already says who spoke, and this is the part a
  /// person scans when they come back to a conversation an hour later.
  Widget _messageHeader(bool isUser, bool isError, String stamped) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s4, left: 2, right: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isError
                ? 'App'
                : isUser
                ? 'You'
                : 'Assistant',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (stamped.isNotEmpty) ...[
            const SizedBox(width: AppTheme.s6),
            Text(
              stamped,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _avatar(bool isUser, bool isError) {
    final scheme = Theme.of(context).colorScheme;
    // The assistant gets the one saturated mark in the conversation - a
    // solid primary disc with a sparkle - so "who can act on the world"
    // is visible without reading a word. The user stays quiet.
    final background = isError
        ? AppPalette.dangerFill(scheme)
        : isUser
        ? scheme.surfaceContainerHighest
        : scheme.primary;
    final foreground = isError
        ? AppPalette.danger(scheme)
        : isUser
        ? scheme.onSurfaceVariant
        : scheme.onPrimary;
    final icon = isError
        ? Icons.report_gmailerrorred_outlined
        : isUser
        ? Icons.person_outline
        : Icons.auto_awesome;
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.s18),
      child: CircleAvatar(
        radius: 14,
        backgroundColor: background,
        child: Icon(icon, size: 15, color: foreground),
      ),
    );
  }

  /// HH:mm from the stored ISO string, or '' when the row has no timestamp
  /// (older transcripts) - an invented time would be worse than none.
  static String _stamp(String createdAt) => ChatScreen._stamp(createdAt);

  /// The row under a message. Always visible rather than hover-only: hover
  /// does not exist on a tablet, and a control that appears only on hover is a
  /// control half the users never find.
  Widget _messageActions(int index, ChatMessage message, bool isUser) {
    final theme = Theme.of(context);
    final muted = AppPalette.mutedText(theme.colorScheme);
    final style = TextButton.styleFrom(
      foregroundColor: muted,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.s4),
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: theme.textTheme.labelSmall,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.s4),
      child: Row(
        children: [
          Tooltip(
            message: 'Copy message',
            child: TextButton.icon(
              style: style,
              onPressed: () => _copyMessage(message.text),
              icon: Icon(Icons.copy_all_outlined, size: 14, color: muted),
              label: const Text('Copy'),
            ),
          ),
          if (isUser)
            TextButton.icon(
              style: style,
              onPressed: _busy ? null : () => _editAndResend(index, message),
              icon: const Icon(Icons.edit_outlined, size: 14),
              label: const Text('Edit'),
            )
          else
            PopupMenuButton<String>(
              tooltip: 'More message actions',
              enabled: !_busy,
              icon: Icon(Icons.more_horiz, size: 18, color: muted),
              onSelected: (value) {
                if (value == 'again') _regenerate();
                if (value == 'remember') _rememberFromMessage(message);
                if (value == 'shorter') {
                  _setVoicePreference(
                    AssistantVoice.lengthKey,
                    AssistantVoice.concise,
                    'Got it - shorter answers from here.',
                  );
                }
                if (value == 'longer') {
                  _setVoicePreference(
                    AssistantVoice.lengthKey,
                    AssistantVoice.detailed,
                    'Got it - more detail from here.',
                  );
                }
                if (value == 'casual') {
                  _setVoicePreference(
                    AssistantVoice.toneKey,
                    AssistantVoice.casual,
                    'Got it - I\'ll keep it casual.',
                  );
                }
                if (value == 'formal') {
                  _setVoicePreference(
                    AssistantVoice.toneKey,
                    AssistantVoice.formal,
                    'Got it - I\'ll keep it formal.',
                  );
                }
              },
              itemBuilder: (context) => [
                // "Answer again" rewinds the LAST turn. Offering it under an
                // older answer made the menu regenerate a different question
                // than the one it was opened on.
                if (!_messages.skip(index + 1).any((m) => m.isUser))
                  PopupMenuItem(
                    value: 'again',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.refresh),
                      title: Text('Answer again'),
                    ),
                  ),
                PopupMenuItem(
                  value: 'remember',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.bookmark_add_outlined),
                    title: Text('Remember as a rule'),
                  ),
                ),
                PopupMenuItem(
                  value: 'shorter',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.compress),
                    title: Text('Shorter answers'),
                  ),
                ),
                PopupMenuItem(
                  value: 'longer',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.notes),
                    title: Text('More detail'),
                  ),
                ),
                PopupMenuItem(
                  value: 'casual',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.chat_bubble_outline),
                    title: Text('Less formal'),
                  ),
                ),
                PopupMenuItem(
                  value: 'formal',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.work_outline),
                    title: Text('More formal'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// "Answer again": the last answer and the turn that produced it are
  /// removed - from the screen AND from the store, or the next reload would
  /// grow the old answer back beneath the new one - and the turn is sent
  /// again as a fresh one, so the new answer takes the old one's place
  /// instead of stacking a duplicate under it.
  ///
  /// Guards: nothing in flight, a user turn to re-ask, and a transcript that
  /// ends on the answer being replaced. The rewrite names only the rows of
  /// the conversation that is open.
  Future<void> _regenerate() async {
    if (_busy) return;
    var lastUser = -1;
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].isUser) {
        lastUser = i;
        break;
      }
    }
    final text = lastUser < 0 ? '' : _messages[lastUser].text;
    if (text.trim().isEmpty) {
      _appendSystem('There is nothing to answer again yet.');
      return;
    }
    if (_messages.last.isUser) {
      _appendSystem('The assistant has not answered that yet.');
      return;
    }
    final conversation = _conversation;
    await _truncateFrom(lastUser, _messages[lastUser]);
    // The rewrite belongs to the conversation it was asked in: if the user
    // switched away while the store was being cut, the re-ask must not land
    // in a different transcript.
    if (!mounted || _conversation != conversation) return;
    _input.text = text;
    await _send();
  }

  /// Remove the turn at [index] and everything after it, on screen and in
  /// the store. The one primitive both history rewrites share: "Answer
  /// again" cuts from the last user turn, "Edit and resend" from the turn
  /// being edited.
  ///
  /// The screen is cut first, then the rows: the store cut is what makes the
  /// rewrite real, but the user must never watch a turn they asked to
  /// disappear flicker back because a query was slow. Anything that existed
  /// to serve the removed tail goes with it - quick replies answered it, the
  /// retry buffer held its text, the activity panel described its work. A
  /// store that cannot follow is said out loud rather than swallowed: a
  /// silent failure here is the old branch resurrecting on the next reload,
  /// which is the exact bug this truncation exists to fix.
  Future<void> _truncateFrom(int index, ChatMessage message) async {
    if (index < 0 || index >= _messages.length) return;
    final conversation = _conversation;
    _cancelReveal();
    setState(() {
      _messages = _messages.sublist(0, index);
      _quickReplies = const [];
      _failedText = null;
      _activity = const [];
    });
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      await mem.deleteChatFrom(
        conversation,
        fromId: message.id,
        fromCreatedAt: message.createdAt,
        fromRole: message.role,
        fromText: message.text,
      );
    } catch (e) {
      _appendSystem(
        'The transcript could not be rewritten on this device ($e). The '
        'removed turns may come back when this chat is reopened.',
      );
    }
  }

  ChatMessage _makeUserTurn(String text, List<ChatImage> attachments) {
    final previous = _editingMessage;
    if (previous == null) {
      return ChatMessage(
        role: 'user',
        text: text,
        images: attachments,
        createdAt: DateTime.now().toIso8601String(),
      );
    }
    return previous.copyWith(
      text: text,
      images: attachments.isEmpty
          ? previous.images
          : [...previous.images, ...attachments],
    );
  }

  /// A normal send appends one user turn. An edit replaces its existing row,
  /// preserving its place and id so the transcript never gains a duplicate.
  Future<ChatMessage> _commitUserTurn(
    ChatMessage turn, {
    bool openActivity = false,
  }) async {
    final previous = _editingMessage;
    final editingIndex = _editingMessageIndex;
    final replacing =
        previous != null &&
        editingIndex != null &&
        editingIndex >= 0 &&
        editingIndex < _messages.length &&
        identical(_messages[editingIndex], previous);
    setState(() {
      final next = List<ChatMessage>.of(_messages);
      if (replacing) {
        next[editingIndex] = turn;
      } else {
        next.add(turn);
      }
      _messages = next;
      _activity = const [];
      if (openActivity) _activityOpen = true;
      _editingMessage = null;
      _editingMessageIndex = null;
    });
    _jumpToEnd();

    final mem = _memory;
    if (mem == null || !mem.ready) return turn;
    try {
      final int? id = replacing
          ? await mem.replaceChatMessage(
              conversation: _conversation,
              previous: previous,
              replacement: turn,
            )
          : await mem.logChat(turn, conversation: _conversation);
      if (id == null) {
        if (replacing && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'This edited turn could not be saved in the conversation.',
              ),
            ),
          );
        }
        return turn;
      }
      final stored = turn.copyWith(id: id);
      if (mounted) {
        setState(() {
          final index = _messages.indexWhere(
            (message) => identical(message, turn),
          );
          if (index >= 0) _messages[index] = stored;
        });
      }
      return stored;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save this message: $e')),
        );
      }
      return turn;
    }
  }

  /// "Edit and resend" supersedes the branch it edits: the turn and
  /// everything after it are gone, the original words go back into the
  /// composer, and sending them starts a fresh turn. Leaving the transcript
  /// truncated when the user changes their mind and never sends is
  /// deliberate - the old branch was superseded the moment they chose to
  /// edit it, and growing it back on reload would undo the edit they asked
  /// for.
  Future<void> _editAndResend(int index, ChatMessage message) async {
    if (_busy || !message.isUser) return;
    if (index < 0 || index >= _messages.length) return;
    final conversation = _conversation;
    if (index + 1 < _messages.length) {
      await _truncateFrom(index + 1, _messages[index + 1]);
    }
    if (!mounted || _conversation != conversation) return;
    setState(() {
      _editingMessageIndex = index;
      _editingMessage = message;
      _input.text = message.text;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    });
    _composerFocus.requestFocus();
  }

  void _cancelMessageEdit() {
    setState(() {
      _editingMessage = null;
      _editingMessageIndex = null;
      _input.clear();
    });
    _composerFocus.unfocus();
  }

  /// Stop an in-flight progressive reveal WITHOUT writing its answer down.
  /// [settle] always persists - right when the answer survived (the screen
  /// went away, the next turn arrived), wrong when the turn it belongs to
  /// was just truncated: letting it finish would log the removed answer and
  /// grow the deleted branch straight back into the store.
  void _cancelReveal() {
    _reveal?.cancel();
    _reveal = null;
    _revealFinish = null;
    _revealPersist = null;
  }

  /// "Always use OSPF" typed plainly is a preference stated out loud: it
  /// goes into the same rule store the "Remember as a rule" button writes,
  /// so the planner applies it to every later parse. Gated by the
  /// Learn-automatically setting, and quiet when off or already learned.
  Future<void> _autoTeachPreference(String text) async {
    final settings = _settings;
    if (settings == null || !settings.autoTeach) return;
    if (!PlannerMemoryService.isPreferenceStatement(text)) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final trimmed = text.trim();
      final already = (await mem.allRules()).any(
        (r) => r.ruleText.trim().toLowerCase() == trimmed.toLowerCase(),
      );
      if (already) return;
      await mem.addRule(trimmed);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Learned as a rule: $trimmed'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      // A rule that fails to save must never cost the turn that stated it.
    }
  }

  /// Save an explicitly requested routing preference without interpreting it
  /// as a change to the plan that happens to be open in this conversation.
  Future<bool> _handleRememberedRoutingRequest(String text) async {
    final request = ClarificationService.rememberedRoutingRequest(text);
    if (request == null) return false;

    final userTurn = _makeUserTurn(text, const []);
    _state.observe(userTurn).withIntent(_lastIntent);
    await _commitUserTurn(userTurn);

    final store = _memory;
    var answer = '';
    if (store == null || !store.ready) {
      answer =
          'I could not save that preference because local memory is '
          'unavailable. The current lab is unchanged.';
    } else {
      try {
        final alreadySaved = (await store.clarificationAnswers()).any(
          (row) =>
              '${row['question_id'] ?? ''}' == DesignBrief.routing &&
              '${row['answer'] ?? ''}'.toLowerCase() == request.protocol &&
              '${row['venue'] ?? ''}'.toLowerCase() == request.venue,
        );
        if (!alreadySaved) {
          await store.rememberClarification(
            DesignBrief.routing,
            request.protocol,
            venue: request.venue,
          );
        }
        final scope = request.venue.isEmpty
            ? 'future labs'
            : 'future ${request.venue} labs';
        answer = alreadySaved
            ? '${request.protocol.toUpperCase()} is already saved for $scope. '
                  'The current lab is unchanged.'
            : 'Saved ${request.protocol.toUpperCase()} for $scope. The '
                  'current lab is unchanged.';
      } catch (_) {
        answer =
            'I could not save that preference in local memory. The '
            'current lab is unchanged.';
      }
    }
    await _appendOfflineAnswer(answer);
    return true;
  }

  /// "This is for the office", "40 users", "I'm a beginner": environment
  /// facts stated in passing, folded into ONE remembered profile instead of
  /// being re-derived per message and forgotten. The advisor falls back to
  /// it whenever a later message leaves a fact unsaid, and the Memory
  /// screen shows and corrects it. Same gates as [_autoTeachPreference] -
  /// Learn-automatically must be on, and a save failure never costs the
  /// turn. Quiet unless something NEW was learned: re-stating a known fact
  /// is not a notification.
  Future<void> _updateEnvironmentProfile(String text) async {
    final settings = _settings;
    if (settings == null || !settings.autoTeach) return;
    final mem = _memory;
    if (mem == null || !mem.ready) return;
    try {
      final merged = EnvironmentProfileService.learnFrom(
        text,
        await mem.environmentProfile(),
      );
      if (merged == null) return;
      await mem.setEnvironmentProfile(merged);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Noted: ${merged.summaryLine}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      // Learning the environment must never cost the turn that stated it.
    }
  }

  // --- the brief conversation ----------------------------------------------

  /// The remembered environment, or null when there is none (or memory is
  /// down). Small, but called from three places that must agree.
  Future<EnvironmentProfile?> _loadEnvironmentProfile() async {
    final mem = _memory;
    if (mem == null || !mem.ready) return null;
    try {
      return await mem.environmentProfile();
    } catch (_) {
      return null;
    }
  }

  /// The questions to ask for the standing plan: critical gaps, minus the
  /// ones this environment has already answered. A remembered answer is
  /// APPLIED to the brief here - which can make the brief ready without
  /// asking anything, at which point this returns an empty list.
  Future<List<ClarificationQuestion>> _clarificationsFor(
    NetworkIntent plan,
    EnvironmentProfile? profile,
  ) async {
    final remembered = <String>{};
    final mem = _memory;
    if (mem != null && mem.ready) {
      for (final id in DesignBrief.slotIds) {
        final fact = await ClarificationService.rememberedAnswer(
          questionId: id,
          profile: profile,
          mem: mem,
        );
        if (fact != null) {
          final currentFact = _brief.fact(id);
          if (currentFact?.origin == BriefSource.user &&
              currentFact?.value != fact.value) {
            // A scoped, explicit decision in this brief wins over an older
            // remembered answer. Do not mutate the plan from the memory row.
            continue;
          }
          if (id != DesignBrief.scale ||
              fact.quantityKind != QuantityKind.userLoad) {
            remembered.add(id);
          }
          _brief = _brief.withFact(id, fact);
          // A remembered answer steers the standing plan too - that is the
          // whole point of remembering it.
          final reconciled = _reconcilePlanWithFact(plan, id, fact);
          if (reconciled != null) {
            _lastIntent = reconciled;
            _state
                .withLastBrief(_lastBrief)
                .withIntentJson(
                  jsonEncode(reconciled.toJson(includeSecrets: false)),
                );
          }
        }
      }
      _state.briefJson = jsonEncode(_brief.toJson());
    }
    return ClarificationService.neededFor(
      brief: _brief,
      plan: plan,
      profile: profile,
      rememberedQuestionIds: remembered,
      instruction: _lastBrief,
    );
  }

  /// Fold a brief answer into the standing plan where the plan can carry
  /// it, so the brief and the lab never disagree at build time: a routing
  /// choice becomes the plan's routing, and a scale answer grows the lab's
  /// PCs to serve it (never shrinks - "25" does not delete devices the user
  /// named). Returns the new plan, or null when nothing changed or the
  /// merge failed (fail-open: the brief stays the source of truth either
  /// way). Segmentation and security remain planner-level decisions in v1.
  NetworkIntent? _reconcilePlanWithFact(
    NetworkIntent? plan,
    String slotId,
    BriefFact fact,
  ) {
    return ClarificationService.reconcilePlanWithFact(
      plan: plan,
      questionId: slotId,
      fact: fact,
      previousBrief: _lastBrief,
    );
  }

  void _setPendingQuestionIds(List<String> ids, {NetworkIntent? plan}) {
    final activePlan = plan ?? _lastIntent;
    _state.setPendingQuestions([
      for (final id in ids.toSet())
        PendingQuestionContext(
          questionId: id,
          project: _conversation,
          baseRevision: activePlan?.revision ?? '',
          property: id,
        ),
    ]);
  }

  /// Older session rows stored IDs only. Bind those to the live conversation
  /// and revision the first time the pending question is used or saved.
  void _bindLegacyPendingQuestionContexts() {
    if (_state.pendingQuestionIds.isEmpty) return;
    final existing = {
      for (final context in _state.pendingQuestionContexts)
        context.questionId: context,
    };
    final contexts = <PendingQuestionContext>[];
    for (final id in _state.pendingQuestionIds) {
      final context = existing[id];
      contexts.add(
        PendingQuestionContext(
          questionId: id,
          project: context?.project.isNotEmpty == true
              ? context!.project
              : _conversation,
          baseRevision: context?.baseRevision.isNotEmpty == true
              ? context!.baseRevision
              : _lastIntent?.revision ?? '',
          property: context?.property.isNotEmpty == true
              ? context!.property
              : id,
        ),
      );
    }
    _state.setPendingQuestions(contexts);
  }

  bool _hasStalePendingQuestionContext() {
    final revision = _lastIntent?.revision ?? '';
    return _state.pendingQuestionContexts.any((context) {
      if (!_state.pendingQuestionIds.contains(context.questionId)) return false;
      if (context.project.isNotEmpty && context.project != _conversation) {
        return true;
      }
      return context.baseRevision.isNotEmpty &&
          context.baseRevision != revision;
    });
  }

  Future<void> _rejectStalePendingAnswer() async {
    final revision = _lastIntent?.revision ?? '';
    final stale = _state.pendingQuestionContexts.firstWhere(
      (context) =>
          (_state.pendingQuestionIds.contains(context.questionId) &&
              context.project.isNotEmpty &&
              context.project != _conversation) ||
          (_state.pendingQuestionIds.contains(context.questionId) &&
              context.baseRevision.isNotEmpty &&
              context.baseRevision != revision),
      orElse: () => const PendingQuestionContext(questionId: 'unknown'),
    );
    final nextState = SessionState.decode(_state.encode())
      ..setPendingQuestions(const []);
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(_conversation, nextState.encode());
      } catch (_) {
        _appendSystem(
          'I did not apply that answer because the open question belongs to '
          'an older project or plan. I could not save the updated conversation; '
          'the current plan is unchanged. Reopen the current project and '
          'restate the change.',
        );
        return;
      }
    }
    _state = nextState;
    final oldProject = stale.project.isEmpty
        ? 'an earlier project'
        : stale.project;
    final oldRevision = stale.baseRevision.isEmpty
        ? 'an unknown revision'
        : stale.baseRevision;
    final currentProject = _conversation;
    final currentRevision = revision.isEmpty ? 'unknown' : revision;
    final turn = ChatMessage(
      role: 'model',
      text:
          'I did not apply that answer. The open question belonged to '
          '$oldProject at plan revision $oldRevision; the current conversation '
          'is $currentProject at revision $currentRevision. The current plan '
          'is unchanged. Please restate the change for this project.',
      createdAt: DateTime.now().toIso8601String(),
      source: _aiStatus.source,
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, turn];
      _quickReplies = const [];
      _status = '';
    });
    _jumpToEnd();
    if (store != null && store.ready) {
      try {
        await store.logChat(turn, conversation: _conversation);
      } catch (_) {}
    }
    await _refreshConversations();
  }

  /// Try to resolve the pending clarifications against this message. First
  /// one that resolves wins; null when the message answers none of them.
  Future<List<({ClarificationQuestion question, BriefFact fact, String raw})>>
  _resolvePendingClarification(String text) async {
    final questions = <ClarificationQuestion>[];
    for (final id in _state.pendingQuestionIds) {
      final q = ClarificationService.questionById(id);
      if (q == null) continue;
      questions.add(q);
    }
    final facts = ClarificationService.resolveAnswers(
      questions: questions,
      answerText: text,
    );
    return [
      for (final question in questions)
        if (facts[question.id] case final fact?)
          (question: question, fact: fact, raw: text.trim()),
    ];
  }

  /// Apply clear clarification answers together and retain unsupported ones.
  Future<void> _applyClarificationAnswers(
    List<({ClarificationQuestion question, BriefFact fact, String raw})>
    answers,
  ) async {
    final currentConversation = _conversation;
    final basePlan = _lastIntent;
    final baseState = _state;
    final profile = await _loadEnvironmentProfile();
    if (!mounted ||
        _conversation != currentConversation ||
        !identical(_lastIntent, basePlan) ||
        !identical(_state, baseState)) {
      return;
    }
    var candidatePlan = _lastIntent;
    var candidateBrief = _brief;
    final applied =
        <({ClarificationQuestion question, BriefFact fact, String raw})>[];
    final unresolved = <ClarificationQuestion>[];

    for (final answer in answers) {
      final reconciled = ClarificationService.reconcilePlanWithFact(
        plan: candidatePlan,
        questionId: answer.question.id,
        fact: answer.fact,
        previousBrief: _lastBrief,
      );
      if (reconciled == null) {
        unresolved.add(answer.question);
        continue;
      }
      candidatePlan = reconciled;
      candidateBrief = candidateBrief.withFact(
        answer.question.id,
        BriefFact(
          value: answer.fact.value,
          display: answer.fact.display,
          source: 'your answer',
          origin: BriefSource.user,
          quantityKind: answer.fact.quantityKind,
        ),
      );
      applied.add(answer);
    }
    if (unresolved.isNotEmpty) {
      final openQuestion = unresolved
          .map((question) => question.question)
          .join(' ');
      await _appendOfflineAnswer(
        'I could not safely apply every answer in that message because the '
        'plan cannot represent: $openQuestion No answers from that message '
        'were committed. The saved plan and brief are unchanged; the question '
        'is still open. Please choose a supported option or describe another '
        'way to model it.',
      );
      return;
    }
    if (applied.isEmpty) return;

    final clarifying = ClarificationService.neededFor(
      brief: candidateBrief,
      plan: candidatePlan,
      profile: profile,
      rememberedQuestionIds: const {},
      instruction: _lastBrief,
    );
    final pendingIds =
        <String>{
          ..._state.pendingQuestionIds,
          for (final question in unresolved) question.id,
          ...clarifying.map((question) => question.id),
        }..removeWhere(
          (id) =>
              applied.any((answer) => answer.question.id == id) &&
              !unresolved.any((question) => question.id == id) &&
              !clarifying.any((question) => question.id == id),
        );

    final lastUser = _messages.where((message) => message.isUser).lastOrNull;
    final turnId =
        '$currentConversation-clarification-${DateTime.now().microsecondsSinceEpoch}';
    final sourceText = answers.first.raw;
    final answerRequirements = <Requirement>[];
    for (final answer in applied) {
      final property = answer.question.id == DesignBrief.routing
          ? 'routing'
          : answer.question.id == DesignBrief.scale
          ? (answer.fact.quantityKind == QuantityKind.userLoad
                ? 'user_load'
                : 'device_count')
          : answer.question.id == DesignBrief.segmentation
          ? 'segmentation'
          : answer.question.id;
      final count = int.tryParse(answer.fact.value);
      answerRequirements.add(
        Requirement(
          id: '$turnId-${answer.question.id}',
          subject: property == 'device_count' ? 'pc' : 'network',
          property: property,
          value: property == 'device_count' || property == 'user_load'
              ? count ?? answer.fact.value
              : answer.fact.value,
          scope: RequirementScope.project(currentConversation),
          origin: RequirementOrigin.currentExplicit,
          strength: RequirementStrength.explicit,
          sourceTurnId: turnId,
          sourceSpans: [
            SourceSpan.fromText(
              messageId: turnId,
              originalText: sourceText,
              start: 0,
              end: sourceText.length,
            ),
          ],
          quantityRole: property == 'device_count'
              ? QuantityRole.total
              : property == 'user_load'
              ? QuantityRole.userLoad
              : QuantityRole.unspecified,
        ),
      );
    }
    final mergedRequirements = RequirementMerger.merge([
      for (final requirement in _currentRequirements)
        requirement.origin == RequirementOrigin.currentExplicit
            ? requirement.copyWith(origin: RequirementOrigin.establishedProject)
            : requirement,
      ...answerRequirements,
    ]);
    if (mergedRequirements.conflicts.isNotEmpty) {
      _appendSystem(
        'These answers conflict with an established requirement. The previous plan was kept; restate which constraint should change.',
      );
      return;
    }
    final interpretation = RequestInterpretation(
      turnId: turnId,
      conversationId: currentConversation,
      projectId: currentConversation,
      basePlanRevision: basePlan?.revision ?? '',
      mode: RequestMode.clarify,
      mutationPolicy: MutationPolicy.commitIfValid,
      requirements: mergedRequirements.requirements,
      responsePreferences: ResponsePreferenceReader.read(sourceText),
      pendingQuestions: [
        for (final id in pendingIds)
          PendingRequestQuestion(
            id: '$turnId-pending-$id',
            targetKind: PendingQuestionTargetKind.issue,
            targetId: id,
            prompt: ClarificationService.questionById(id)?.question ?? id,
          ),
      ],
    );
    final answerOutcome = RequestOutcome(
      interpretation: interpretation,
      candidatePlan: candidatePlan,
      disposition: RequestDisposition.commit,
      coverage: CoverageChecker.check(
        plan: candidatePlan,
        requirements: mergedRequirements.requirements,
        target: _target,
        base: basePlan,
      ),
      changeSet: basePlan == null || candidatePlan == null
          ? null
          : PlanChangeSet(
              projectId: currentConversation,
              baseRevision: basePlan.revision,
              candidateRevision: candidatePlan.revision,
              oldValues: {'plan': basePlan.toJson(includeSecrets: false)},
              newValues: {'plan': candidatePlan.toJson(includeSecrets: false)},
            ),
    );
    final nextState = SessionState.decode(_state.encode())
      ..briefJson = jsonEncode(candidateBrief.toJson())
      ..lastBrief = _lastBrief
      ..requestOutcomeJson = jsonEncode(answerOutcome.toJson())
      ..requestOutcomeTurnCreatedAt = lastUser?.createdAt ?? '';
    nextState.setPendingQuestions([
      for (final id in pendingIds)
        PendingQuestionContext(
          questionId: id,
          project: _conversation,
          baseRevision: candidatePlan?.revision ?? '',
          property: id,
        ),
    ]);
    if (candidatePlan != null) {
      nextState.intentJson = jsonEncode(
        candidatePlan.toJson(includeSecrets: false),
      );
    }
    final store = _memory;
    if (store != null && store.ready) {
      try {
        await store.setSessionState(_conversation, nextState.encode());
      } catch (_) {
        _appendSystem(
          'I understood the answer, but could not save it. The previous '
          'plan is still in place; retry after the local memory store is '
          'available.',
        );
        return;
      }
    }

    if (!mounted ||
        _conversation != currentConversation ||
        !identical(_lastIntent, basePlan) ||
        !identical(_state, baseState)) {
      return;
    }
    _brief = candidateBrief;
    _lastIntent = candidatePlan;
    _state = nextState;
    final ready = BuildReadiness.evaluate(
      plan: candidatePlan,
      target: _target,
      offlineBuild: true,
      requirements: mergedRequirements.requirements,
      interpretation: interpretation,
    ).canBuild;
    final b = StringBuffer()
      ..writeln('**Got it**:')
      ..writeln(
        applied
            .map(
              (answer) =>
                  '- ${DesignBriefService.labelFor(answer.question.id)}: '
                  '${answer.fact.display}',
            )
            .join('\n'),
      );
    final loadAnswers = applied
        .where(
          (answer) =>
              answer.question.id == DesignBrief.scale &&
              answer.fact.quantityKind == QuantityKind.userLoad,
        )
        .toList();
    if (loadAnswers.isNotEmpty) {
      final loadAnswer = loadAnswers.first;
      final endUserDevices = candidatePlan!.nodes
          .where(
            (node) => const {
              'pc',
              'laptop',
              'tablet',
              'phone',
            }.contains(node.type.toLowerCase()),
          )
          .length;
      b.writeln(
        'I recorded this as user load, not a request to add PCs. The existing '
        'physical device inventory is unchanged.',
      );
      b.writeln(
        'The plan has $endUserDevices end-user devices. I have not verified '
        'capacity for ${loadAnswer.fact.value} users or assumed one device '
        'per person. Should I keep this inventory fixed or resize it?',
      );
    }
    if (unresolved.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          'I could not safely apply: '
          '${unresolved.map((question) => question.question).join(' ')}',
        );
    }
    if (clarifying.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Still open: ${clarifying.map((q) => q.question).join(' ')}');
    } else {
      b
        ..writeln()
        ..writeln(
          ready
              ? 'That fills in everything I need to plan the network. Say '
                    '"build the .pkt" when you want the file, or keep '
                    'adjusting.'
              : 'Nothing else I need to ask - the rest uses the planner\'s '
                    'safe defaults, shown on the brief. Say "build the '
                    '.pkt" when you want the file.',
        );
    }
    if (store == null || !store.ready) {
      b
        ..writeln()
        ..writeln(
          'This answer is only in the current session; it was not saved.',
        );
    }
    final turn = ChatMessage(
      role: 'model',
      text: b.toString().trim(),
      createdAt: DateTime.now().toIso8601String(),
      source: _aiStatus.source,
      actions: [if (_brief.isNotEmpty) _briefCardFor(_brief)],
    );
    if (!mounted) return;
    setState(() {
      _messages = [..._messages, turn];
      final pendingQuestions = pendingIds
          .map(ClarificationService.questionById)
          .whereType<ClarificationQuestion>()
          .toList();
      _quickReplies = pendingQuestions.isEmpty
          ? ['Build the .pkt']
          : [
              for (final q in pendingQuestions) ...q.quickReplies,
              'Just build it with defaults',
            ];
    });
    _jumpToEnd();
    if (store != null && store.ready) {
      try {
        await store.logChat(turn, conversation: _conversation);
      } catch (_) {}
    }
    await _refreshConversations();
  }

  /// The user insisting on a build despite open brief slots: "just build
  /// it", "build the .pkt", "go ahead". The planner's safe defaults apply
  /// to what is still open - visible on the brief card - instead of the
  /// app stalling on questions nobody asked for.
  static final RegExp _forcedBuild = RegExp(
    r'\bjust build\b|\bbuild it\b|\bgo ahead\b|\bjust do it\b'
    r'|\bbuild\b[^.]{0,24}\bpkt\b|\bcompile\b|\bbuild now\b',
  );

  static bool _isForcedBuild(String text) =>
      _forcedBuild.hasMatch(text.trim().toLowerCase());

  /// The design brief, as a persisted card action (see `brief_card` in
  /// [ChatAction.supported]).
  ChatAction _briefCardFor(DesignBrief brief) => ChatAction(
    kind: 'brief_card',
    summary: 'Design brief',
    // The card's own status line needs the size it is judging: "enough to
    // build" next to a 50-device refusal was two answers disagreeing on one
    // screen. The count rides with the card so it cannot go stale with it.
    payload: {
      'brief': brief.toJson(),
      if (_lastIntent != null) 'devices': _lastIntent!.nodes.length,
    },
  );

  /// Decode a persisted brief card payload; a card that will not decode
  /// renders as nothing rather than crashing the transcript.
  static DesignBrief _briefFromPayload(Map<String, dynamic> payload) {
    try {
      final raw = payload['brief'];
      if (raw is Map) {
        return DesignBrief.fromJson(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
    return const DesignBrief();
  }

  /// The structured advice answer, as a persisted card action.
  ///
  /// Riding [ChatAction] (allowlisted as `advice_card`) means the card
  /// survives a conversation reopen exactly like a build card does, and the
  /// payload - not a re-parse of the markdown - is what the widget draws.
  ChatAction _adviceCardFor(AdviceAnswer advice) => ChatAction(
    kind: 'advice_card',
    summary: 'Design advice',
    payload: {
      'topic': advice.topic,
      'kind': advice.kind.name,
      'recommendation': advice.recommendation,
      'options': [
        for (final o in advice.options)
          {
            'label': o.label,
            'chooseWhen': o.chooseWhen,
            'tradeOff': o.tradeOff,
          },
      ],
      'reasons': advice.reasons,
      'nextStep': advice.nextStep,
      'planBrief': advice.planBrief ?? '',
      'basis': advice.basis,
    },
  );

  /// Store the answer as a rule the planner reads. The value of a correction
  /// is that it changes the next plan, not just this conversation - which is
  /// what the memory already does, so this writes there.
  Future<void> _rememberFromMessage(ChatMessage message) async {
    final mem = _memory;
    if (mem == null || !mem.ready) {
      _appendSystem(
        'Memory is not available in this session, so the rule was not saved.',
      );
      return;
    }
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => RuleDialog(initial: message.text),
    );
    if (text == null || text.trim().isEmpty) return;
    try {
      await mem.addRule(text.trim());
      _appendSystem('Saved as a rule: ${text.trim()}');
    } catch (e) {
      _appendSystem('Could not save that rule: $e');
    }
  }

  /// Style feedback from a message's menu. It is stored in the same local
  /// preferences table as every other lesson, so the next turn - with or
  /// without a model - reads the same choice. The snackbar offers to redo the
  /// answer the user just judged, which is the whole point of asking.
  Future<void> _setVoicePreference(
    String key,
    String value,
    String confirmation,
  ) async {
    final mem = _memory;
    if (mem == null || !mem.ready) {
      _appendSystem(
        'I can\'t remember a style choice in this session. Say it in the '
        'message instead - for example "keep it short" or "less formal".',
      );
      return;
    }
    try {
      await mem.setPref(key, value);
    } catch (e) {
      _appendSystem('Could not save that style: $e');
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(confirmation),
        action: SnackBarAction(label: 'Answer again', onPressed: _regenerate),
      ),
    );
  }

  Widget _thumbnail(ChatImage image) {
    final file = File(image.path);
    return Tooltip(
      message: '${image.name} ${image.sizeLabel}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: file.existsSync()
            ? Image.file(
                file,
                width: 120,
                height: 80,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _brokenThumb(image),
              )
            : _brokenThumb(image),
      ),
    );
  }

  Widget _brokenThumb(ChatImage image) => Container(
    width: 120,
    height: 80,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      'missing\n${image.name}',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 10),
    ),
  );

  /// The advice card: an `advice_card` action draws as the structured card
  /// (recommendation highlighted, options, "Plan this") instead of the
  /// standard approve-gated card. "Plan this" sends the advisor's plan-able
  /// sentence as a normal turn - the planner parses it, the validator gates
  /// it - and marks the card done, the same record [_runAction] keeps.
  Widget _adviceCard(
    int messageIndex,
    int actionIndex,
    ChatAction action,
    bool done,
  ) {
    return AdviceCardWidget(
      key: ValueKey('advice-card-$messageIndex-$actionIndex'),
      payload: action.payload,
      onPlanThis: done
          ? null
          : () {
              final brief = '${action.payload['planBrief'] ?? ''}'.trim();
              if (brief.isEmpty) return;
              _markActionExecuted(messageIndex, actionIndex);
              _sendQuickReply(brief);
            },
    );
  }

  /// Record an action as done without an [_runAction] execution behind it -
  /// "Plan this" runs by sending a turn, not by executing a payload.
  void _markActionExecuted(int messageIndex, int actionIndex) {
    final message = _messages[messageIndex];
    final updated = message.copyWith(
      executed: [...message.executed, actionIndex.toString()],
    );
    setState(() {
      _messages = [..._messages];
      _messages[messageIndex] = updated;
    });
    final mem = _memory;
    if (mem != null && mem.ready && message.id != null) {
      mem.updateChat(message.id!, updated).catchError((_) {});
    }
  }

  Widget _actionCard(
    int messageIndex,
    int actionIndex,
    ChatAction action,
    bool done,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = action.touchesPacketTracer
        ? AppPalette.warning(scheme)
        : scheme.primary;
    // A build card whose plan still carries blocking findings - or whose plan
    // or drawing version is no longer standing - is withheld here, next to the
    // reason, instead of failing only after the click.
    final blockReason = _buildBlockReason(action);
    final actionRevision = (action.payload['revision'] ?? '').toString();
    final actionBuildRevision = (action.payload['buildRevision'] ?? '')
        .toString();
    final expiredBuildCard =
        action.kind == 'pkt_generate' &&
        (_lastIntent == null ||
            actionRevision != _lastIntent!.revision ||
            actionBuildRevision != _lastIntent!.buildRevision);
    final chooseDesignFirst =
        !expiredBuildCard &&
        action.kind == 'pkt_generate' &&
        _lastIntent != null &&
        _lastIntent!.nodes.isNotEmpty &&
        !_hasChosenNetworkDesign(_lastIntent);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border(left: BorderSide(color: accent, width: 3)),
        boxShadow: [
          BoxShadow(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
            blurRadius: 0,
            spreadRadius: 0.8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                action.touchesPacketTracer
                    ? Icons.warning_amber_rounded
                    : Icons.bolt_outlined,
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  expiredBuildCard
                      ? 'Expired build card'
                      : chooseDesignFirst
                      ? 'Choose network design'
                      : action.label,
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
              ),
            ],
          ),
          if (expiredBuildCard)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(
                actionRevision == _lastIntent?.revision
                    ? 'This card was written for plan rev $actionRevision, '
                          'but the drawing has changed since. Ask me to build '
                          'the current plan for a fresh card.'
                    : 'This card was written for plan rev '
                          '${actionRevision.isEmpty ? 'unknown' : actionRevision}'
                          '; the plan is now rev '
                          '${_lastIntent?.revision ?? 'unknown'}. Ask me to '
                          'build the current plan for a fresh card.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (chooseDesignFirst)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(
                'Preview the drawings and choose one for this network.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (action.kind == 'pkt_fix')
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(
                'Creates a separate encrypted .pkt copy offline. Your original '
                'file is unchanged, and Packet Tracer is not opened.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (action.touchesPacketTracer)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(
                'Approving this types into Packet Tracer and is verified on '
                'screen afterwards.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppPalette.warning(scheme),
                ),
              ),
            ),
          if (!chooseDesignFirst) _actionPayload(action),
          // Per-finding fix rows: each blocking finding that maps to a
          // deterministic repair gets its own "Apply this fix" button, so a
          // user can act on one finding at a time and SEE which change each
          // tap makes, instead of the wholesale repair being the only lever.
          if (action.kind == 'pkt_generate' &&
              blockReason != null &&
              !chooseDesignFirst)
            _findingFixRows(action, messageIndex, actionIndex),
          if (blockReason != null && !chooseDesignFirst)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 26),
              child: Text(
                blockReason,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: AppPalette.danger(scheme),
                ),
              ),
            ),
          const SizedBox(height: 6),
          done
              ? Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: AppPalette.success(scheme),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Done',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.success(scheme),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // THE APPROVAL GATE: nothing is written, exported
                    // or applied until Approve is pressed. Reject is
                    // recorded and has no side effects at all.
                    if (action.kind == 'pkt_fix') ...[
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _rejectAction(
                                messageIndex,
                                actionIndex,
                                action,
                              ),
                        child: const Text('Reject'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _modifyAction(
                                messageIndex,
                                actionIndex,
                                action,
                              ),
                        child: const Text('Modify'),
                      ),
                    ],
                    const Spacer(),
                    // A blocked build card is not a dead end any more. The
                    // button used to be disabled and relabelled "Fix the plan
                    // first" - advice with nothing behind it, since the only
                    // way to clear a finding was to retype the whole brief.
                    // It now runs the repair: one tap fixes what can be fixed,
                    // reports what it could not, and answers with a fresh card
                    // stamped with the plan that stands.
                    //
                    // BUT the repair is only offered when it would DO
                    // something. Offering it for findings it cannot clear is
                    // the loop the app shipped with: the answer said "each
                    // one needs a choice only you can make" and the button
                    // still said "Fix the plan", so pressing it changed
                    // nothing and the same button came back - and the choice
                    // it suggested had no wording in the parser to make it.
                    // A repair that repairs nothing is a lie of a button.
                    if (expiredBuildCard)
                      Row(
                        children: [
                          Icon(
                            Icons.block_outlined,
                            size: 18,
                            color: AppPalette.danger(scheme),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Expired',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppPalette.danger(scheme),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (chooseDesignFirst)
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () async {
                                await _chooseNetworkDesignOnly();
                              },
                        icon: const Icon(
                          Icons.dashboard_customize_outlined,
                          size: 18,
                        ),
                        label: const Text('Choose network design'),
                      )
                    else if (action.kind == 'pkt_generate' &&
                        blockReason != null &&
                        !expiredBuildCard &&
                        _repairWouldHelp())
                      FilledButton.tonal(
                        onPressed: _busy
                            ? null
                            : () => _sendQuickReply('fix the plan'),
                        child: const Text('Fix the plan'),
                      )
                    else if (action.kind == 'pkt_generate' &&
                        blockReason != null &&
                        !expiredBuildCard)
                      // Blocked, and not by anything the repair can clear: say
                      // what the finding needs instead of offering a button
                      // that would not move it.
                      FilledButton.tonal(
                        onPressed: _busy
                            ? null
                            : () => _sendQuickReply(
                                'what do I need to change '
                                'to fix the plan?',
                              ),
                        child: const Text('Show what blocks it'),
                      )
                    else
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _runAction(messageIndex, actionIndex),
                        child: Text(
                          action.kind == 'pkt_generate'
                              ? 'Build .pkt'
                              : action.kind == 'pkt_fix'
                              ? 'Create fixed copy'
                              : 'Approve',
                        ),
                      ),
                  ],
                ),
        ],
      ),
    );
  }

  /// Every field of an action nobody has written a renderer for yet, so an
  /// unknown-but-allowlisted action is still readable before it is approved.
  /// Secret-looking keys are named but never printed.
  static List<String> _genericPayloadLines(ChatAction action) {
    final secretish = RegExp(
      r'(password|secret|psk|token|key)$',
      caseSensitive: false,
    );
    final out = <String>[];
    for (final entry in action.payload.entries) {
      final key = entry.key;
      if (secretish.hasMatch(key)) {
        out.add('$key: (hidden)');
        continue;
      }
      final value = entry.value;
      if (value is Map) {
        out.add('$key:');
        for (final nested in value.entries) {
          out.add('    ${nested.key} = ${nested.value}');
        }
      } else if (value is List) {
        out.add('$key:');
        for (final item in value) {
          out.add('    $item');
        }
      } else {
        out.add('$key = $value');
      }
    }
    return out;
  }

  /// The exact payload, always shown before the button is pressed.
  ///
  /// A one-line label ("type CLI on 2 devices") is not enough to approve
  /// commands with: the entire value of the gate is that a person reads what
  /// will be typed *before* it is typed. Hiding the payload behind an approve
  /// button would make this card a rubber stamp.
  /// Per-finding fix rows on a blocked build card: each blocking finding
  /// that maps to a deterministic repair gets its own "Apply this fix"
  /// button. The tap sends 'apply fix: kind', which runs ONLY that repair
  /// pass and answers with a fresh card - one finding, one visible change,
  /// none of the other repairs dragged along.
  ///
  /// A long brief blocks the build with a dozen findings, each two lines of
  /// message plus an "Alternatives:" tail - a wall of boxes. The rows are
  /// deduplicated, collapsed to three with the alternatives tail hidden, and
  /// the rest sit behind a "Show N more findings" toggle.
  Widget _findingFixRows(ChatAction action, int messageIndex, int actionIndex) {
    final findings = (action.payload['findings'] as List?) ?? const [];
    final entries = <MapEntry<String, String>>[];
    final seen = <String>{};
    for (final entry in findings) {
      if (entry is! Map) continue;
      final message = (entry['message'] ?? '').toString();
      final fixKind = (entry['fixKind'] ?? '').toString();
      if (message.isEmpty || !seen.add(message)) continue;
      entries.add(MapEntry(message, fixKind));
    }
    if (entries.isEmpty) return const SizedBox.shrink();
    return _FindingFixRows(
      entries: entries,
      busy: _busy,
      onFix: _busy ? null : (fixKind) => _sendQuickReply('apply fix: $fixKind'),
    );
  }

  Widget _actionPayload(ChatAction action) {
    final lines = <String>[];
    switch (action.kind) {
      case 'paste_cli':
        final configs = (action.payload['configs'] as Map?) ?? const {};
        configs.forEach((device, body) {
          lines.add('$device:');
          for (final line in body.toString().split('\n')) {
            if (line.trim().isEmpty) continue;
            lines.add('    ${line.trim()}');
          }
        });
        break;
      case 'config_pcs':
        final pcs = (action.payload['pcs'] as Map?) ?? const {};
        pcs.forEach((device, value) {
          if (value is! Map) return;
          final mask = (value['mask'] ?? '').toString().trim();
          final gateway = (value['gw'] ?? '').toString().trim();
          lines.add(
            '$device: ip ${value['ip']}'
            '${mask.isEmpty ? '' : ' / $mask'}'
            '${gateway.isEmpty ? '' : '  gateway $gateway'}',
          );
        });
        break;
      case 'save_rule':
        lines.add((action.payload['rule'] ?? '').toString().trim());
        break;
      case 'save_preference':
        lines.add('${action.payload['key']} = ${action.payload['value']}');
        break;
      case 'run_control':
        lines.add((action.payload['command'] ?? '').toString());
        break;
      case 'open_project':
        lines.add((action.payload['project'] ?? '').toString());
        break;
      case 'pkt_fix':
        final fixes = (action.payload['fixes'] as List?)
            ?.whereType<Map>()
            .toList();
        if (fixes != null && fixes.isNotEmpty) {
          for (final raw in fixes) {
            final fix = Map<String, dynamic>.from(raw);
            lines.add('${fix['device'] ?? 'Device'}:');
            for (final command in (fix['fix_cli'] as List?) ?? const []) {
              final c = command.toString().trim();
              if (c.isNotEmpty) lines.add('  $c');
            }
          }
        } else {
          final device = (action.payload['device'] ?? '').toString().trim();
          if (device.isNotEmpty) lines.add('$device:');
          for (final command
              in (action.payload['fix_cli'] as List?) ?? const []) {
            final c = command.toString().trim();
            if (c.isNotEmpty) lines.add('  $c');
          }
        }
        break;
      case 'pkt_undo':
        final entry = (action.payload['entry'] ?? action.payload['id'] ?? '')
            .toString()
            .trim();
        lines.add(
          entry.isEmpty ? 'Undo the last repair' : 'repair entry $entry',
        );
        break;
      case 'pkt_scan':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('read-only scan of $path');
        final name = (action.payload['name'] ?? '').toString().trim();
        if (name.isNotEmpty) lines.add('file: $name');
        break;
      case 'pkt_open':
        lines.add(
          _ptInstalled == false
              ? 'show the network in the built-in viewer '
                    '(Packet Tracer was not found)'
              : 'open the file in Packet Tracer via the operating system',
        );
        final exportStatus = '${action.payload['exportStatus'] ?? ''}'.trim();
        if (exportStatus.isNotEmpty) {
          final devs = action.payload['deviceCount'];
          final plannedDevs = action.payload['plannedDevices'];
          final links = action.payload['linkCount'];
          final plannedLinks = action.payload['plannedLinks'];
          final counts = devs != null && plannedDevs != null
              ? ' ($devs/$plannedDevs devices, ${links ?? '?'}/${plannedLinks ?? '?'} cables)'
              : '';
          lines.add('export status: $exportStatus$counts');
        }
        final missingDevices =
            (action.payload['missingDevices'] as List?) ?? const [];
        if (missingDevices.isNotEmpty) {
          final names = missingDevices
              .map((e) => e is Map ? '${e['name'] ?? '?'}' : '$e')
              .join(', ');
          lines.add('missing devices: $names');
        }
        final missingLinks =
            (action.payload['missingLinks'] as List?) ?? const [];
        if (missingLinks.isNotEmpty) {
          final pairs = missingLinks
              .map((e) => e is Map ? '${e['a'] ?? '?'}-${e['b'] ?? '?'}' : '$e')
              .join(', ');
          lines.add('missing cables: $pairs');
        }
        final verification = action.payload['verification'];
        if (verification is Map && verification.isNotEmpty) {
          final ok = verification['ok'] == true ? 'PASSED' : 'FAILED';
          lines.add(
            'disk verification: $ok (${verification['deviceCountOnDisk'] ?? '?'} devices, '
            '${verification['linkCountOnDisk'] ?? '?'} cables)',
          );
        }
        break;
      case 'pkt_export':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('save a copy of $path');
        break;
      case 'layout_preview':
        final style = (action.payload['style'] ?? '').toString().trim();
        lines.add(
          style.isEmpty
              ? 'preview of the drawing this plan would be built with'
              : 'preview of the $style drawing',
        );
        break;
      case 'pkt_generate':
        // Rendered from the PAYLOAD the card was written with, never from the
        // plan on screen now. The old version read the live plan, so an old
        // card silently re-described itself as whatever the conversation had
        // become - a card for 17 devices could read "2 device(s), 0 link(s)".
        final plan = _lastIntent;
        final stamped = (action.payload['revision'] ?? '').toString();
        final stampedBuildRevision = (action.payload['buildRevision'] ?? '')
            .toString();
        final name = (action.payload['project'] ?? '').toString().trim();
        final devices = (action.payload['devices'] as num?)?.toInt();
        final links = (action.payload['links'] as num?)?.toInt();
        final stale =
            plan != null &&
            ((stamped.isNotEmpty && stamped != plan.revision) ||
                stampedBuildRevision.isEmpty ||
                stampedBuildRevision != plan.buildRevision);
        // A card that carries no counts describes no plan. Saying "0 device(s)"
        // would be a guess, and quietly substituting the live plan is the bug
        // this whole path exists to prevent, so it is named as unstamped.
        final described = devices != null && links != null;
        if (!described) {
          lines.add(
            'This build card never recorded which plan it was written for, so '
            'it is not buildable and no device or link count is claimed. '
            'Ask me to build the current plan'
            '${plan == null ? '' : ' (${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}, rev ${plan.revision})'}.',
          );
          break;
        }
        final shownName = name.isNotEmpty
            ? name
            : (plan?.projectName.trim() ?? '');
        lines.add(
          'Build "$shownName" from the plan this card was written for: '
          '${HumanLanguage.list([HumanLanguage.count(devices, 'device'), HumanLanguage.count(links, 'link')])}, target $_target'
          '${stamped.isEmpty ? '' : ', rev $stamped'}. '
          'The file this writes is a Packet Tracer .pkt; the target is the '
          'compatibility reference the build checks against.',
        );
        if ((action.payload['mode'] ?? '') == 'new') {
          lines.add('A new file is written; the one already on disk is kept.');
        }
        if (stale) {
          if (stamped.isNotEmpty && stamped == plan.revision) {
            lines.add(
              'The drawing or device positions have since changed. Build '
              'the current plan instead of this card.',
            );
          } else {
            lines.add(
              'The plan has since changed (now rev ${plan.revision}: '
              '${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}). Build the current plan instead of this card.',
            );
          }
          break;
        }
        // The findings that would be baked into THIS file, so the count on
        // the card and the reason the button is withheld are the same thing.
        final findings = _blockingFindings(plan);
        if (findings.isNotEmpty) {
          lines.add(
            'Not buildable yet - ${HumanLanguage.count(findings.length, 'finding')}:',
          );
          for (final issue in findings.take(6)) {
            lines.add(
              '  ${HumanLanguage.finding(issue.severity, issue.message)}',
            );
          }
          if (findings.length > 6) {
            lines.add('  ...and ${findings.length - 6} more.');
          }
        }
        break;
      case 'pkt_edit':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('Rewrite $path');
        lines.add(
          'The build already on disk is kept as a timestamped backup first.',
        );
        break;
      case 'ledger':
        lines.add('Show the read-only repair ledger.');
        break;
      case 'check_plan':
        final checkName = _lastIntent?.projectName.trim() ?? '';
        lines.add(
          checkName.isEmpty
              ? 'Run the local validator on the current plan (read-only).'
              : 'Run the local validator on "$checkName" (read-only) and '
                    'show the findings.',
        );
        break;
    }
    // Nothing approved on trust: a supported action with no readable payload
    // still states its own fields rather than showing an empty card.
    if (lines.isEmpty) {
      lines.addAll(_genericPayloadLines(action));
    }
    final body = lines.where((line) => line.trim().isNotEmpty).join('\n');
    if (body.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, left: 26),
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: AppPalette.infoFill(scheme),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          body,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }

  /// Re-send the turn that failed, straight from the retry button.
  Future<void> _retry() async {
    final text = _failedText;
    if (text == null || text.trim().isEmpty) return;
    _failedText = null;
    _input.text = text;
    await _send();
  }

  /// What the imported seed can build, shown next to the import action.
  String? _seedHint;

  /// Pick a Packet Tracer save and keep it as this device's template seed.
  ///
  /// This is the step that replaces the whole sidecar template library on a
  /// machine that cannot run the extractor. It happens once: the save is
  /// copied into the app's own documents directory, which on Android is
  /// app-private and needs no runtime permission.
  Future<void> _importSeedPkt() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final path = picked.files.first.path;
      if (path == null) {
        _appendSystem(
          'That file has no readable path on this device, so it cannot be '
          'used as a seed. Copy it into Downloads first and pick it there.',
        );
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final library = OnDevicePktBuilder.installSeed(File(path), dir);
      if (!mounted) return;
      setState(() {
        _seedHint =
            '${HumanLanguage.count(library.devices.length, 'device template')}: '
            '${(library.kinds.toList()..sort()).join(', ')}';
      });
      final audit = await OnDevicePktBuilder.auditInBackground(
        await File(path).readAsBytes(),
      );
      if (!mounted) return;
      _appendSystem(
        '**Seed imported.** I can now build '
        '${audit.kinds.toList()..sort()}\n\n'
        'The file stays on this device. Use "Build a .pkt on this device" to '
        'compile the current plan.',
      );
    } on OnDeviceBuildError catch (e) {
      _appendSystem(e.message);
    } catch (e) {
      _appendSystem('Could not import that save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Compile the standing plan into a .pkt on this device.
  ///
  /// The phone's route: no sidecar, no PC, no network. Everything it cannot
  /// do is written into the report rather than left for the user to discover
  /// in Packet Tracer.
  Future<void> _buildOnDevice() async {
    final intent = _lastIntent;
    if (intent == null || intent.nodes.isEmpty) {
      _appendSystem(
        'There is no plan to build yet. Describe the network you want first.',
      );
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // engineHealthy: false so every failure answers with guidance instead
      // of silently deferring to an engine this screen is not about.
      final result = await _compilePktOnDevice(
        intent: intent,
        drawing: _layout,
        engineHealthy: false,
      );
      if (result == null) {
        _appendSystem(
          'This device has no bundled template library and no imported '
          'seed. Use "Import a seed .pkt" first - one real Packet Tracer '
          'save teaches this device the device models it can build.',
        );
        return;
      }
      _appendSystem(result.text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Send the last built .pkt out of the app - to a PC over WhatsApp,
  /// Drive, email, whatever the share sheet offers. The build directory is
  /// app-private on Android, so this is the way the file leaves the phone.
  Future<void> _shareArtifact() async {
    final path = _artifactPath.trim();
    if (path.isEmpty) {
      _appendSystem('Nothing to share yet - build a .pkt first.');
      return;
    }
    final file = File(path);
    if (!file.existsSync()) {
      _appendSystem('That file is gone from this device: $path');
      return;
    }
    try {
      final files = <XFile>[XFile(path)];
      // The manifest travels with the file when it exists: it is what
      // tells a generated save apart from a hand-made one on the PC.
      final manifest = File('$path.netbuilder.json');
      if (manifest.existsSync()) files.add(XFile(manifest.path));
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          text: _artifactName.isEmpty ? 'NetBuilder .pkt' : _artifactName,
          title: _artifactName,
        ),
      );
    } catch (e) {
      _appendSystem('Could not open the share sheet: $e');
    }
  }

  /// Share the conversation itself as a markdown document, through the same
  /// system share sheet the .pkt leaves by. The transcript is the record of
  /// what was asked and answered, and it travels as text so it can be pasted
  /// into a ticket or a README exactly as it reads here: message text goes
  /// out verbatim, so fenced code arrives still fenced and runnable.
  ///
  /// No file is written and no network is touched - the share sheet is the
  /// only way out, which is the same boundary the .pkt share keeps.
  Future<void> _shareTranscript() async {
    if (_messages.isEmpty) {
      _appendSystem('Nothing to share yet - this conversation is empty.');
      return;
    }
    // The document itself is [ChatScreen.transcriptMarkdown] - kept pure so
    // the format is pinned by tests, not by a run through the share sheet.
    final text = ChatScreen.transcriptMarkdown(
      _messages,
      conversation: _conversation,
    );
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, title: 'NetBuilder chat - $_conversation'),
      );
    } catch (e) {
      _appendSystem('Could not open the share sheet: $e');
    }
  }

  /// The context report, opened on demand from the tools sheet.
  ///
  /// This used to be a permanent strip between the transcript and the
  /// composer. It is real information - how much of the window the
  /// conversation has used, and what the last request actually carried - but
  /// as always-on furniture it was the first thing that made the chat look
  /// like a debugging console. Asked for, it is exactly the right answer to
  /// "why did the assistant forget that?".
  void _showContextReport() {
    final plan = ContextBudget.plan(
      history: _messages.where((m) => !m.isError).toList(),
      systemContext: '',
      pendingText: _input.text,
      budgetTokens: _contextTokens,
      runtimeWindowTokens: _window.tokens,
      runtimeWindowSource: _window.source,
      runtimeWindowAssumed: _window.isAssumed,
    );
    final theme = Theme.of(context);
    final report = _requestReport ?? plan.report;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.s16,
              0,
              AppTheme.s16,
              AppTheme.s16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sheetHeader(Theme.of(sheetContext), 'Context report'),
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s8),
                  child: Text(
                    '${_thousands(plan.tokensUsed)} of '
                    '${_thousands(plan.windowTokens)} tokens used'
                    '${plan.summarized ? ' · ${plan.turnsSummarized} earlier '
                              '${plan.turnsSummarized == 1 ? 'turn' : 'turns'} summarized' : ''}.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                _contextDetail(theme, report),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The context inspector: what the last request really carried, and what the
  /// runtime does with it. This is the debugging view the memory bug needed -
  /// it is the difference between "the model forgot" and "the app never sent
  /// it, and here is why".
  Widget _contextDetail(ThemeData theme, RequestReport? report) {
    final scheme = theme.colorScheme;
    final plan = _chat?.lastPlan;
    final lines = <String>[
      if (report != null) report.toText(),
      if (report == null)
        'No request sent yet in this session. The numbers above are the plan '
            'for the message in the box.',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AppPanel(
        dense: true,
        icon: Icons.tune,
        title: 'Context detail',
        children: [
          AppCodeBlock(
            text: lines.join('\n\n'),
            title: 'What the last request carried',
            maxHeight: 260,
          ),
          if (_window.hint.trim().isNotEmpty) ...[
            const SizedBox(height: AppTheme.s10),
            Text(
              _window.hint,
              style: TextStyle(fontSize: 11, color: scheme.tertiary),
            ),
          ],
          if (plan != null && plan.memoriesBlock.isNotEmpty) ...[
            const SizedBox(height: AppTheme.s8),
            Text(
              'Long-term memory injected this turn:\n$_memories',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  static String _thousands(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  /// The network this conversation is standing on, in one quiet line above
  /// the box: "Following: 2 routers · 4 switches · 10 PCs".
  String _standingLabLine() {
    final plan = _lastIntent;
    if (plan == null || plan.nodes.isEmpty) return '';
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts.update(node.type, (value) => value + 1, ifAbsent: () => 1);
    }
    const order = <String>[
      'router',
      'wireless-router',
      'switch',
      'wireless',
      'firewall',
      'server',
      'pc',
      'laptop',
      'tablet',
      'phone',
      'printer',
    ];
    const labels = <String, String>{
      'router': 'router',
      'wireless-router': 'wireless router',
      'switch': 'switch',
      'wireless': 'AP',
      'firewall': 'firewall',
      'server': 'server',
      'pc': 'PC',
      'laptop': 'laptop',
      'tablet': 'tablet',
      'phone': 'phone',
      'printer': 'printer',
    };
    final parts = <String>[
      for (final type in order)
        if ((counts[type] ?? 0) > 0)
          HumanLanguage.count(counts[type]!, labels[type]!),
      for (final entry in counts.entries)
        if (!labels.containsKey(entry.key))
          HumanLanguage.count(entry.value, entry.key),
    ];
    if (parts.isEmpty) return '';
    return 'Current lab: ${parts.join(' · ')}';
  }

  Widget _composer() {
    final scheme = Theme.of(context).colorScheme;
    return ChatComposer(
      busy: _busy,
      standing: _standingLabLine(),
      canCancelWhileBusy:
          _activeRequestSnapshotPendingToken == null ||
          _generation.isCurrent(_activeRequestSnapshotPendingToken!),
      editing: _editingMessage != null,
      input: _input,
      focusNode: _composerFocus,
      skillMenu: _skillMenu.isNotEmpty && !_busy ? _skillMenuCard() : null,
      planPrompt: _planPrompt == null
          ? null
          : _planPromptCard(_planPrompt!, scheme),
      quickReplies: _skillMenu.isEmpty ? _quickReplies : const <String>[],
      pending: _pending,
      onSend: _send,
      onCancelGeneration: _cancelGeneration,
      onOpenTools: _openTools,
      onCancelEdit: _cancelMessageEdit,
      onQuickReply: _sendQuickReply,
      onRemovePending: (image) => setState(
        () => _pending = _pending.where((i) => i.path != image.path).toList(),
      ),
      onPickImage: _pickImageFiles,
      onAttachScreenshot: _attachScreenshot,
      onPickPkt: _pickPkt,
      onPaste: _pasteText,
    );
  }
}

/// The pieces of one request, kept apart so the context builder can allocate
/// and report them separately.
class _ContextParts {
  /// The app's instructions and rules (the system prompt proper).
  final String system;

  /// The live network: project, the plan on the table, the run state.
  final String network;

  /// Layer 2: the structured state of this conversation.
  final String session;

  /// Layer 3: relevant records of past sessions in this install.
  final String memories;

  /// The persisted summary of turns that no longer fit (layer 1's overflow).
  final String summary;

  const _ContextParts({
    required this.system,
    required this.network,
    required this.session,
    required this.memories,
    required this.summary,
  });
}

/// One field change a chat action is about to make, awaiting its old value.
class _PendingChange {
  final String device;
  final String interface;
  final String field;
  final String newValue;

  const _PendingChange({
    required this.device,
    required this.interface,
    required this.field,
    required this.newValue,
  });
}

/// The blocked build card's finding rows, collapsed: three deduplicated
/// findings with the "Alternatives:" tail hidden, the rest behind a toggle.
/// A long brief used to stack a dozen two-line boxes here and bury the card.
class _FindingFixRows extends StatefulWidget {
  final List<MapEntry<String, String>> entries;
  final bool busy;
  final ValueChanged<String>? onFix;

  const _FindingFixRows({
    required this.entries,
    required this.busy,
    required this.onFix,
  });

  @override
  State<_FindingFixRows> createState() => _FindingFixRowsState();
}

class _FindingFixRowsState extends State<_FindingFixRows> {
  static const _visibleWhenCollapsed = 3;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _expanded
        ? widget.entries
        : widget.entries.take(_visibleWhenCollapsed);
    final hidden = widget.entries.length - visible.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in visible) _row(theme, entry.key, entry.value),
          if (widget.entries.length > _visibleWhenCollapsed)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded
                    ? 'Show less'
                    : 'Show $hidden more finding${hidden == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(ThemeData theme, String message, String fixKind) {
    // The "Alternatives: ..." tail is guidance the user can read once the
    // row is expanded; collapsed rows stay one line so the card skims.
    final head = message.split(' Alternatives:').first.trim();
    final hasTail = message.contains(' Alternatives:');
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppPalette.hairline(theme.colorScheme)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              _expanded || !hasTail ? message : '$head…',
              style: const TextStyle(fontSize: 11, height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          if (fixKind.isNotEmpty)
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: widget.busy ? null : () => widget.onFix!(fixKind),
              icon: const Icon(Icons.build_circle_outlined, size: 15),
              label: const Text(
                'Apply this fix',
                style: TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
