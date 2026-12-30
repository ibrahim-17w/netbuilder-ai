import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:crypto/crypto.dart' as digest;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'expand_department.dart' as expansion;
import '../services/request_understanding/campus_scope_clarifier.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'design_comparison_screen.dart';
import '../widgets/chat_markdown.dart';
import '../widgets/chat_support_report_dialog.dart';
import '../widgets/chat_diagnostic_templates.dart';
import '../services/chat_support_report.dart';
import '../widgets/pkt_conversion_review.dart';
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
import '../services/diagnosis_case.dart';
import '../services/dialogue_followup.dart';
import '../services/file_dialogs.dart';
import '../services/cross_device_evidence.dart';
import '../services/trunk_output_diagnosis.dart';
import '../services/dns_output_diagnosis.dart';
import '../services/unified_cli_analyzer.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_grading.dart' show LabGrade;
import '../services/labs/lab_evidence.dart';
import '../services/labs/practice_exam.dart';
import '../services/labs/saved_lab_case.dart';
import 'lab_file_workspace.dart';
import '../services/assistant_voice.dart';
import '../services/autopilot_service.dart';
import '../services/attachment_ocr.dart';
import '../services/image_ocr_service.dart';
import '../services/image_topology_service.dart';
import '../services/speech_service.dart';
import '../services/chat_export_service.dart';
import '../services/bidi_text.dart';
import '../services/build_guide.dart';
import '../services/build_preflight.dart';
import '../widgets/pkt_build_review.dart';
import '../services/build_request_reader.dart';
import '../services/casual_english.dart';
import '../services/chat_turn_continuity.dart';
import '../services/beginner_network_advice.dart';
import '../services/read_only_network_advice.dart';
import '../services/routed_draft_followup.dart';
import '../services/student_ethernet_ring.dart';
import '../services/tagged_services_lab.dart';
import '../services/two_building_campus_lab.dart';
import '../services/routed_branch_vlan_lab.dart';
import '../services/small_ospf_triangle_lab.dart';
import '../services/contextual_quantitative.dart';
import '../services/camera_poe_triage.dart';
import '../services/beginner_rate_budget.dart';
import '../services/wired_growth_context.dart';
import '../services/shared_desk_ports.dart';
import '../services/physical_port_layouts.dart';
import '../services/peak_wired_seats.dart';
import '../services/measured_network_math.dart';
import '../services/beginner_remaining_budget.dart';
import '../services/starter_business_conversation.dart';
import '../services/counted_addition.dart';
import '../services/config_drift_service.dart';
import '../services/config_explainer.dart';
import '../services/clarification_service.dart';
import '../services/design_brief_service.dart';
import '../services/environment_profile_service.dart';
import '../services/guide_request_reader.dart';
import '../services/human_language.dart';
import '../services/pkt/ai_intent_translator.dart';
import '../services/assistant_pipeline.dart';
import '../services/knowledge_index.dart';
import '../services/local_rag_service.dart';
import '../services/device_prompt_scope.dart';
import '../services/semantic/semantic_encoder_service.dart';
import '../services/semantic/semantic_vector_index.dart';
import '../services/unified_knowledge_store.dart';
import '../services/networking_help_reader.dart';
import '../services/networking_lookup_service.dart';
import '../services/concept_knowledge.dart';
import '../services/learned_answers_service.dart';
import '../services/chat_service.dart';
import '../services/file_edit_intent.dart';
import '../services/generation_control.dart';
import '../services/layout_engine.dart';
import '../services/layout_intent.dart';
import '../services/layout_preference_service.dart';
import '../services/misparse_ledger.dart';
import '../screens/layout_gallery_screen.dart';
import '../screens/pkt_viewer_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/topology_preview_screen.dart';
import '../services/topology_reasoner.dart';
import '../services/packet_tracer_locator.dart';
import '../services/packet_tracer/model_compatibility.dart';
import '../services/provider_chat_service.dart';
import '../services/context_budget.dart';
import '../services/context_report.dart';
import '../services/conversation_titles.dart';
import '../services/design_library.dart';
import '../services/pkt/on_device_pkt_builder.dart';
import '../services/pkt/on_device_pkt_fixer.dart';
import '../services/pkt/pkt_capture_analysis.dart';
import '../services/pkt/saved_gateway_edit.dart';
import '../services/pkt/pkt_followup_resolver.dart';
import '../services/pkt_build_job_service.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/pkt_handoff_receipt.dart';
import '../services/pkt_analysis_chat.dart';
import '../services/pkt_capture_continuation.dart';
import '../services/pkt_import_request.dart';
import '../services/network_advice_evidence.dart';
import '../services/pkt_plan_import_service.dart';
import '../services/pkt_scan_diff.dart';
import '../services/lab_catalog.dart';
import '../services/lab_progress_service.dart';
import '../services/plan_version_service.dart';
import '../services/plan_version_diff.dart';
import '../services/lab_report.dart';
import '../services/pkt/template_library.dart' show PktBuildFailure;
import '../services/design_memory.dart';
import '../services/design_review.dart';
import '../services/engine_status.dart';
import '../services/memory_service.dart';
import '../services/local_plan_diff.dart';
import '../services/phrasing_memory_service.dart';
import '../services/runtime_window.dart';
import '../services/scope_gate.dart';
import '../services/skill_catalog.dart';
import '../services/session_state.dart';
import '../services/tentative_language.dart';
import '../services/offline_assistant_service.dart';
import '../services/english_networking_help.dart';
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
import '../widgets/chat_action_card.dart';
import '../widgets/addition_interpretation_dialog.dart';
import '../widgets/chat_composer.dart';
import '../widgets/plan_change_review_body.dart';
import '../widgets/chat_context_report.dart';
import '../widgets/context_window_notice.dart';
import '../widgets/advice_card.dart';
import '../widgets/brief_card.dart';
import '../widgets/image_plan_card.dart';
import '../widgets/conversation_sidebar.dart';
import '../widgets/chat_presence.dart';
import '../widgets/gemini_model_picker.dart';
import '../widgets/rule_dialog.dart';
import '../widgets/slot_fix_dialog.dart';
import '../widgets/conversation_search.dart';
import '../widgets/readiness_panel.dart';
import '../widgets/request_outcome_card.dart';

part 'chat/chat_screen_context.dart';
part 'chat/chat_screen_commands.dart';
part 'chat/chat_screen_pkt.dart';
part 'chat/chat_screen_send.dart';
part 'chat/chat_screen_actions.dart';
part 'chat/chat_screen_ui.dart';
part 'chat/chat_screen_plan_undo.dart';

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

  /// Deterministic review fixtures can provide an already-read plan without
  /// constructing or parsing a Packet Tracer save.
  @visibleForTesting
  final Future<ImportedPktPlan> Function(List<int> bytes, String name)?
  pktReviewLoaderOverride;

  /// Text the composer opens with. The capability hub uses it to send the
  /// user here with the question already written - "explain the plan",
  /// "what is wrong?" - so a button in the hub ends in a sent message
  /// instead of an empty box.
  final String initialDraft;
  final Map<String, dynamic>? initialFileAnalysis;
  final VoidCallback? onOpenSettings;

  /// Images already staged in the composer. Tests use this to exercise the
  /// image-to-plan flow without the system file picker.
  @visibleForTesting
  final List<ChatImage> initialPendingImages;

  const ChatScreen({
    super.key,
    this.initialProject = 'default',
    this.onOpenProject,
    this.onActiveContextChanged,
    this.activeContext,
    this.providerChatServiceOverride,
    this.configurationExportPathChooserOverride,
    this.pktReviewLoaderOverride,
    this.initialDraft = '',
    this.initialFileAnalysis,
    this.onOpenSettings,
    this.initialPendingImages = const [],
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

  /// Voice input is listening to the microphone right now.
  bool _listening = false;
  int _voiceSession = 0;
  bool? _voiceArabicOverride;
  void _syncVoiceState() {
    if (mounted && _listening != SpeechService.instance.listening.value) {
      setState(() => _listening = SpeechService.instance.listening.value);
    }
  }

  /// The text of the answer that is being read aloud, or ''.
  String _speakingKey = '';

  /// Unsent text, kept with the conversation it was typed in.
  ///
  /// The composer used to keep whatever was last typed across a conversation
  /// switch: a half-written message followed the user into another chat, and
  /// coming back to the first one found an empty box. Drafts are remembered
  /// in memory for the session; sending or clearing the box removes the entry.
  final Map<String, String> _drafts = <String, String>{};
  final _scroll = ScrollController();
  ChatMessage? _transcriptAnchor;
  int _transcriptSeek = 0;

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

  /// The conversation list starts closed and opens from its button or the
  /// collapsed rail; on a narrow window it slides over the chat instead of
  /// squeezing it.
  bool _sidebarOpen = false;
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
  ChatMessage? _editingMessage;
  String _pendingChatPlanCheckpoint = '';
  bool _additionReviewShowing = false;
  bool _chatPlanForkPending = false;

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
  String _pendingPhrasingSource = '';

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
    if (widget.initialPendingImages.isNotEmpty) {
      _pending = [...widget.initialPendingImages];
    }
    _scroll.addListener(_onScroll);
    _input.addListener(_onComposerChanged);
    _input.addListener(_rememberDraft);
    SpeechService.instance.listening.addListener(_syncVoiceState);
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
    _pendingChatPlanCheckpoint = '';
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
    final localRuntime =
        settings != null &&
        settings.usesOpenAi &&
        LocalModelProber.isLocal(settings.openAiBaseUrl);
    final permitted =
        settings == null ||
        settings.canUseProviderUrl(
          settings.openAiBaseUrl,
          isOpenAiCompat: settings.usesOpenAi,
        );
    return AiStatus.describe(
      providerLabel: provider?.label ?? 'Google Gemini',
      model: provider?.model ?? '',
      hasKey:
          _geminiKey.trim().isNotEmpty ||
          _openAiKey.trim().isNotEmpty ||
          localRuntime,
      privateMode: !permitted,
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
    SpeechService.instance.listening.removeListener(_syncVoiceState);
    unawaited(SpeechService.instance.stopListening());
    unawaited(SpeechService.instance.stopSpeaking());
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
  Future<void> _load({bool localPlanFork = false}) async {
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
        if (localPlanFork) return;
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
    // Stop streaming if the new privacy mode blocks the current provider.
    if (!settings.canUseProviderUrl(
          settings.openAiBaseUrl,
          isOpenAiCompat: settings.usesOpenAi,
        ) &&
        _busy) {
      _cancelGeneration();
    }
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

  String? _seedHint;

  void _setState(VoidCallback fn) => setState(fn);

  // --- sending -----------------------------------------------------------

  /// The offline engine for THIS build: the local sidecar on a desktop. A
  /// phone builds with its bundled templates and does not connect to a PC
  /// engine. Remote addresses remain visible for diagnostics but are
  /// unsupported and never receive provider credentials.
  AutopilotService _engine() =>
      AutopilotService(base: _settings?.engineBase ?? 'http://127.0.0.1:5005');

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
}

/// True when two paths are the same file, however they are written.
bool _samePath(String a, String b) =>
    a.trim().replaceAll('\\', '/').toLowerCase() ==
    b.trim().replaceAll('\\', '/').toLowerCase();

/// "Preview this drawing", "show me the layout", "let me see the picture" -
/// a request to LOOK at the drawing rather than change it.
final RegExp _wantsPreview = RegExp(
  r'^\s*(?:please\s+)?'
  r'(?:show|see|view|look|open|draw|give|let)\s+(?:me\s+)?'
  r'(?:a\s+|the\s+|this\s+|its\s+)*'
  r'(?:preview|picture|image|screen\s*shot|layout|drawing|diagram|topology)'
  r'.*\s*$|'
  r'^\s*(?:preview|show)\s+(?:this|the|me)\b.*$|'
  r'^\s*preview\s+this\s+drawing\s*$',
  caseSensitive: false,
);

/// The user insisting on a build despite open brief slots.
final RegExp _forcedBuild = RegExp(
  r'\bjust build\b|\bbuild it\b|\bgo ahead\b|\bjust do it\b'
  r'|\bbuild\b[^.]{0,24}\bpkt\b|\bcompile\b|\bbuild now\b',
);

bool _isForcedBuild(String text) =>
    _forcedBuild.hasMatch(text.trim().toLowerCase());

/// Decode a persisted brief card payload; a card that will not decode
/// renders as nothing rather than crashing the transcript.
DesignBrief _briefFromPayload(Map<String, dynamic> payload) {
  try {
    final raw = payload['brief'];
    if (raw is Map) {
      return DesignBrief.fromJson(Map<String, dynamic>.from(raw));
    }
  } catch (_) {}
  return const DesignBrief();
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
