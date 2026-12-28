import '../../models/network_intent.dart';
import '../casual_english.dart';
import '../config_paste_reader.dart';
import '../design_library.dart';
import '../dialogue_followup.dart';
import '../fault_report.dart';
import '../file_edit_intent.dart';
import '../lab_report.dart';
import '../layout_intent.dart';
import '../networking_help_reader.dart';
import '../nlu/parser.dart' show bridgeBrief;
import '../scope_gate.dart';
import 'requested_action_reader.dart';

enum RequestDispatch { helpOnly, specialized, generalPlan }

/// Early handlers that must run before general request parsing.
///
/// Keep this order aligned with the handler order in chat. Several handlers
/// inspect saved conversation state or perform asynchronous reads, so this
/// list selects an ordered candidate path without invoking those effects.
enum EarlyRequestHandler {
  command,
  rememberedRouting,
  configPaste,
  undo,
  packetAnalysisFollowup,
  scanDiff,
  lab,
  labReport,
  packetTracerModelChoice,
  planRepair,
}

class EarlyRequestSelection {
  final bool answerSmallTalkImmediately;
  final bool answerUnclearImmediately;
  final List<EarlyRequestHandler> handlers;

  const EarlyRequestSelection({
    required this.answerSmallTalkImmediately,
    this.answerUnclearImmediately = false,
    required this.handlers,
  });
}

/// Side-effect-free routing evidence shared by online and offline chat.
/// Existing domain readers still decide what a layout, file edit, or named
/// design means; this selector only decides which path owns the turn.
class RequestRouteSelection {
  final RequestDispatch dispatch;
  final bool hasNamedDesign;
  final LayoutRequest? layoutRequest;
  final FileEditIntent fileIntent;

  const RequestRouteSelection({
    required this.dispatch,
    required this.hasNamedDesign,
    required this.layoutRequest,
    required this.fileIntent,
  });

  bool get helpOnly => dispatch == RequestDispatch.helpOnly;
  bool get coordinatorOwnsPlan => dispatch == RequestDispatch.generalPlan;
}

class RequestRouteSelector {
  const RequestRouteSelector._();

  static const List<EarlyRequestHandler> _handlersWithoutTextMatches = [
    EarlyRequestHandler.command,
    EarlyRequestHandler.rememberedRouting,
    EarlyRequestHandler.undo,
    EarlyRequestHandler.packetAnalysisFollowup,
    EarlyRequestHandler.scanDiff,
    EarlyRequestHandler.lab,
    EarlyRequestHandler.packetTracerModelChoice,
    EarlyRequestHandler.planRepair,
  ];

  /// Chooses the ordered pre-parser handler candidates without running them.
  ///
  /// The command and conversation-state handlers still decide whether they
  /// own the turn. Config-paste and lab-report readers are pure, so their
  /// candidates are included only when their existing match rules succeed.
  /// Edits skip this entire early path, matching the current chat behavior.
  static EarlyRequestSelection selectEarly({
    required String text,
    required bool isEditing,
    required bool hasPendingAttachments,
    bool continuesTroubleshooting = false,
    bool hasPendingQuestions = false,
    bool hasOpenAnalysis = false,
  }) {
    if (isEditing) {
      return const EarlyRequestSelection(
        answerSmallTalkImmediately: false,
        handlers: [],
      );
    }

    if (!hasPendingAttachments &&
        !continuesTroubleshooting &&
        ScopeGate.isSmallTalk(text)) {
      return const EarlyRequestSelection(
        answerSmallTalkImmediately: true,
        handlers: [],
      );
    }

    // A message with no device, count, verb or networking word is not a
    // brief. It used to become a default 1-router + 1-switch lab, which is
    // how a misspelled greeting turned into a network.
    // An analyzed .pkt is an open topic: a rough two-word follow-up ("trnik
    // ded") belongs to that file, not to the unclear answer. The same holds
    // while a question is open, where a bare "50" is a real answer.
    if (!hasPendingAttachments &&
        !continuesTroubleshooting &&
        !hasPendingQuestions &&
        !hasOpenAnalysis &&
        _isUnclear(text)) {
      return const EarlyRequestSelection(
        answerSmallTalkImmediately: false,
        answerUnclearImmediately: true,
        handlers: [],
      );
    }

    final handlers = <EarlyRequestHandler>[];
    for (final handler in _handlersWithoutTextMatches) {
      if (handler == EarlyRequestHandler.undo &&
          ConfigPasteReader.matches(text)) {
        // Pasted configs are reviewed before undo requests, just as in chat.
        handlers.add(EarlyRequestHandler.configPaste);
      }
      if (handler == EarlyRequestHandler.packetTracerModelChoice &&
          LabReportRequest.matches(text)) {
        // Reports are read after the guided lab handler and before model
        // compatibility choices.
        handlers.add(EarlyRequestHandler.labReport);
      }
      handlers.add(handler);
    }

    return EarlyRequestSelection(
      answerSmallTalkImmediately: false,
      handlers: handlers,
    );
  }

  /// Words that are answers or commands, never a brief on their own.
  static final RegExp _answerOrCommand = RegExp(
    r'^(?:yes|yeah|yep|yup|no|nope|nah|ok|okay|sure|correct|right|wrong|'
    r'both|none|all|first|second|third|option|continue|more|again|next|back|'
    r'done|stop|cancel|undo|redo|help|fix|repair|check|test|scan|analyze|'
    r'show|open|save|export|import|load|delete|remove|rename|start|go|'
    r'example|examples|why|how|what|who|when|where|which)\b',
    caseSensitive: false,
  );

  /// Verbs that make a short message a request.
  static final RegExp _planVerb = RegExp(
    r'\b(?:add|build|create|design|make|set\s?up|connect|configure|plan|'
    r'give|need|want|use|change|update|apply|enable|remove|delete|replace|'
    r'convert|include|attach|edit|revise|draw|generate|deploy|install)\b',
    caseSensitive: false,
  );

  /// Short words that may sit next to an answer or a command ("undo that",
  /// "yes please") without making the message a brief.
  static const Set<String> _filler = {
    'that',
    'this',
    'it',
    'them',
    'the',
    'last',
    'previous',
    'one',
    'please',
    'thanks',
    'thank',
    'you',
    'again',
    'now',
    'all',
    'both',
    'of',
    'and',
    'to',
    'for',
    'me',
    'my',
    'a',
    'an',
  };

  /// True when the message carries nothing to plan from: no device, no
  /// count, no verb, no networking word, and only one or two words.
  ///
  /// A bare number is not a brief either ("123" used to plan a default
  /// lab); a number that answers a pending question is handled by the
  /// caller, which skips this guard while a question is open.
  static bool _isUnclear(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    if (t.startsWith('/')) return false;
    if (ScopeGate.isNetworking(t)) return false;
    if (ScopeGate.isAssistantAsk(t)) return false;
    if (_planVerb.hasMatch(t)) return false;
    final words = t
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length > 2) return false;
    // One word must be a real answer or command. Without this, a lone
    // filler word ("and", "to", "a") counted as known and planned a lab.
    if (!words.any(_answerOrCommand.hasMatch)) return true;
    return !words.every(
      (w) => _answerOrCommand.hasMatch(w) || _filler.contains(w),
    );
  }

  /// Keep output requests and direct edits out of the advice-only path.
  /// This same gate is used before online parsing and during offline fallback.
  static bool isHelpOnly(String text) {
    // The readers below are English patterns, so an Arabic question used to
    // fall straight through to the planner: "ما هو الـ VLAN" came back as an
    // invented 1-router lab. Route Arabic through the vocabulary bridge the
    // planner already uses. ScopeGate keeps the RAW text - its Arabic lists
    // match spellings the bridge rewrites ("شو فيك تعمل" -> "what فيك create").
    final routed = _arabicScript.hasMatch(text) ? bridgeBrief(text) : text;
    // A question about the output formats ("can you make packet tracer
    // files?") and frustration at the assistant are conversation, not a
    // brief. They used to reach the planner, which answered with a default
    // 1-router lab and a "how many PCs?" question the user never asked.
    if (ScopeGate.capabilityKind(text) != null ||
        ScopeGate.isFrustration(text) ||
        ScopeGate.isAssistantAsk(text)) {
      return true;
    }
    final hasRequestedAction = RequestedActionReader.read(
      text: text,
      turnId: 'route',
    ).isNotEmpty;
    if (hasRequestedAction) return false;
    if (_poweredPortCheck.hasMatch(text) || _powerCheckArabic.hasMatch(text)) {
      return true;
    }
    // A fault statement ("the link between the switches is down") and a
    // follow-up ("and the timers?") are help as well. Read as a brief, the
    // first was planned into a default lab it never described and the second
    // was treated as a new design. A counted inventory keeps its existing
    // routing: the classifier already reads "2 routers and 4 switches" as a
    // brief, and a counted sentence that also asks something keeps the
    // question.
    if (!_deviceCount.hasMatch(routed) &&
        (FaultReport.isReport(text) || DialogueFollowup.isFollowUp(text))) {
      return true;
    }
    return NetworkingHelpReader.matches(routed) ||
        const {'howto', 'question', 'advice', 'social', 'empty'}.contains(
          NetworkIntent.classifyBrief(CasualEnglish.normalize(routed)),
        );
  }

  static final _poweredPortCheck = RegExp(
    r'\b(?:powered\s+ports?|poe|power over ethernet|budget)\b'
    r'.{0,200}\bwatts?\b.{0,70}\b(?:is|would)\s+(?:that|it|this)\s+(?:be\s+)?enough(?:\s+now)?\s*\?\s*$',
    caseSensitive: false,
    dotAll: true,
  );
  static final _powerCheckArabic = RegExp(
    r'(?:بتغذي|بتغذّي|تغذية|ميزاني(?:ة|ته)|الميزانية).{0,180}(?:واط|وات).{0,70}(?:بكفي|بيكفي|يكفي)\s*[؟?]\s*$',
    dotAll: true,
  );

  static final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF]');

  /// A counted inventory ("2 routers and 4 switches"): a lab brief, whatever
  /// else the sentence says.
  static final RegExp _deviceCount = RegExp(
    r'\b\d{1,3}\s*(?:routers?|switches|switch|pcs?|servers?|laptops?|'
    r'printers?|phones?|firewalls?|tablets?|access\s+points?|aps?)\b',
  );

  static RequestRouteSelection select({
    required String text,
    String? designText,
    required bool hasArtifact,
    int artifactCandidates = 0,
    String currentLayoutStyle = 'tree',
  }) {
    final helpOnly = isHelpOnly(text);
    if (helpOnly) {
      return const RequestRouteSelection(
        dispatch: RequestDispatch.helpOnly,
        hasNamedDesign: false,
        layoutRequest: null,
        fileIntent: FileEditIntent.none,
      );
    }

    final namedDesign = DesignApplier.namedIn(designText ?? text) != null;
    final layoutRequest = LayoutRequest.read(
      text,
      currentStyle: currentLayoutStyle,
    );
    final fileIntent = FileEditIntentReader.read(
      text,
      hasArtifact: hasArtifact,
      candidates: artifactCandidates,
    );
    final specialized =
        namedDesign ||
        layoutRequest != null ||
        fileIntent != FileEditIntent.none;
    return RequestRouteSelection(
      dispatch: specialized
          ? RequestDispatch.specialized
          : RequestDispatch.generalPlan,
      hasNamedDesign: namedDesign,
      layoutRequest: layoutRequest,
      fileIntent: fileIntent,
    );
  }
}
