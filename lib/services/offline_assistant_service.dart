import '../models/chat_message.dart';
import '../models/environment_profile.dart';
import '../models/network_intent.dart';
import '../models/request_interpretation.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'advisor_service.dart';
import 'arabic_knowledge_renderer.dart';
import 'arabic_networking_bridge.dart';
import 'arabizi_bridge.dart';
import 'arabic_social_words.dart';
import 'assistant_voice.dart';
import 'beginner_network_advice.dart';
import 'read_only_network_advice.dart';
import 'student_ethernet_ring.dart';
import 'tagged_services_lab.dart';
import 'routed_branch_vlan_lab.dart';
import 'novice_layout_advice.dart';
import 'beginner_port_budget.dart';
import 'beginner_rate_budget.dart';
import 'wired_growth_context.dart';
import 'shared_desk_ports.dart';
import 'physical_port_layouts.dart';
import 'peak_wired_seats.dart';
import 'explicit_design_questions.dart';
import 'explicit_equipment_capacity.dart';
import 'explicit_forwarding_questions.dart';
import 'explicit_network_observations.dart';
import 'explicit_service_questions.dart';
import 'explicit_transfer_measurements.dart';
import 'measured_network_math.dart';
import 'beginner_remaining_budget.dart';
import 'casual_english.dart';
import 'chat_capabilities.dart';
import 'clarification_service.dart';
import 'compositional_fallback.dart';
import 'concept_knowledge.dart';
import 'config_auditor_service.dart';
import 'conversation_memory.dart';
import 'contextual_quantitative.dart';
import 'camera_poe_triage.dart';
import 'diagnosis_case.dart';
import 'diagnostic_playbooks.dart';
import 'dialogue_followup.dart';
import 'domain_vocabulary.dart';
import 'english_networking_help.dart';
import 'fault_report.dart';
import 'human_language.dart';
import 'knowledge_index.dart';
import 'learned_answers_service.dart';
import 'lan_capacity_question.dart';
import 'network_study.dart';
import 'network_advice_evidence.dart';
import 'networking_catalog.dart';
import 'networking_fact_book.dart';
import 'networking_help_reader.dart';
import 'networking_intellect.dart';
import 'networking_language.dart';
import 'networking_playbooks.dart';
import 'networking_triage.dart';
import 'network_tools.dart';
import 'plan_device_explainer.dart';
import 'offline_knowledge.dart';
import 'net_design_knowledge.dart';
import 'net_design_registry.dart';
import 'plan_config_composer.dart';
import 'plan_repair_service.dart';
import 'request_understanding/normalizer.dart';
import 'scope_gate.dart';
import 'text_normalization_pipeline.dart';
import 'topology_reasoner.dart';
import 'troubleshoot_flows.dart';
import 'cross_device_evidence.dart';
import 'trunk_output_diagnosis.dart';
import 'wired_failure_knowledge.dart';
import 'dns_output_diagnosis.dart';
import 'unified_cli_analyzer.dart';
import 'unified_knowledge_store.dart';
import 'validator_service.dart';

part 'offline_assistant/offline_concepts.dart';
part 'offline_assistant/offline_followups.dart';
part 'offline_assistant/offline_plan_answers.dart';
part 'offline_assistant/offline_fallbacks.dart';
part 'offline_assistant/offline_guardrails.dart';

/// A conversational reply produced without any model.
class AssistantReply {
  final String text;

  /// What the assistant still needs to know. Kept structured as well as in
  /// [text] so the chat can offer them as tappable answers.
  final List<String> questions;

  /// Short messages the user can send with one tap - the conversational
  /// equivalent of a follow-up. Every one of them is something the offline
  /// path can actually act on, so a tap is never a dead end.
  final List<String> quickReplies;

  /// build | advice | howto | change | fix | vague | greeting | bye | recall
  /// | ack | confirm | deny | identity | capability | missing | offtopic
  final String intent;

  /// The plan as it stands AFTER this answer, when the answer repaired it.
  ///
  /// "fix the plan" changes the plan rather than describing it, so the caller
  /// has to store what came back: without this the repaired plan would be
  /// reported and then thrown away, and the next turn would find the same
  /// findings in place.
  final NetworkIntent? repairedPlan;

  /// The troubleshooting-flow state to persist after this turn, or null to
  /// leave the caller's state untouched. An EMPTY map ends (and clears) the
  /// flow; a non-empty one is the live state to pass back as [reply]'s
  /// `activeFlow` on the next turn. See [TroubleshootFlows] - the state is
  /// JSON-serializable primitives, so it survives a conversation reopen.
  final Map<String, dynamic>? flowState;

  /// What the repair changed, in machine form (see [RepairFix]).
  ///
  /// The caller parks these against [repairedPlan] until a build of that plan
  /// verifies; nothing reads them before then. Carrying them here is what lets
  /// the learning loop key off the fix itself rather than off the sentence
  /// written for the user, which names this plan's addresses and ports.
  final List<RepairFix> repairedFixes;

  /// The structured advice answer behind an `intent: 'advice'` reply.
  ///
  /// [text] already renders it (via [AdviceAnswer.toText]); this carries the
  /// parts, so the chat can show a real advice card - recommendation
  /// highlighted, options laid out, "Plan this" wired to [AdviceAnswer
  /// .planBrief] - instead of asking a markdown table to be a button.
  final AdviceAnswer? advice;

  /// Structured reachability trace behind an `intent: 'reachability'` reply.
  final ReachabilityVerdict? reachabilityVerdict;

  /// A diagnostic answer that should not advertise actions on the open lab.
  final bool readOnlyDiagnostics;

  const AssistantReply(
    this.text, {
    this.questions = const [],
    this.quickReplies = const [],
    this.intent = 'build',
    this.repairedPlan,
    this.flowState,
    this.repairedFixes = const [],
    this.advice,
    this.reachabilityVerdict,
    this.readOnlyDiagnostics = false,
  });
}

/// The keyless assistant: a normal, advisory answer instead of a plan dump or
/// a "could not reach the model" error.
///
/// It is deterministic on purpose. It recognises what the user is asking for,
/// answers questions from a small Cisco/Packet-Tracer knowledge base, plans a
/// build request, and - when the request is too vague - asks for what it
/// needs. It never invents credentials and never claims anything was built or
/// verified.
class OfflineAssistantService {
  const OfflineAssistantService._();

  static final RegExp _contextualLabFollowUp = RegExp(
    r'^(?:how\s+(?:to|do\s+i|can\s+i)\s+fix\s+(?:the\s+|this\s+|my\s+)?lab|'
    r'what\s+(?:should|do)\s+i\s+do\s+(?:with\s+it|next)|'
    r'what\s+(?:errors?|issues?|problems?)\s+(?:are\s+)?(?:in|with)\s+(?:it|this(?:\s+lab)?|the\s+lab))'
    r'\s*[?.!؟]*$',
    caseSensitive: false,
  );

  static final RegExp _whitespace = RegExp(r'\s+');

  /// "I already did that", "same result", "still not working" - the turns
  /// that ask to move a case forward rather than restart it.
  static final RegExp _alreadyChecked = RegExp(
    r"\b(?:already\s+(?:did|ran|tried|checked)|did\s+(?:that|this|it)|ran\s+"
    r"(?:that|this|it)|tried\s+(?:that|this|it)|checked\s+(?:that|this|it)|"
    r"same\s+result|still\s+(?:not|n't)\s+work(?:ing)?|still\s+red)\b",
    caseSensitive: false,
  );

  // ARABIC VAGUE BUILD guard (see the check before NetworkingIntellect in
  // reply): an Arabic build imperative, anchored on a non-Arabic letter
  // because \b is ASCII-only here - so "سوي" cannot fire inside "سويتش"
  // (switch) and "اعمل" cannot fire inside a longer word. Longer forms
  // (ابنيلي / اعمل لي) precede their prefixes.
  static final RegExp _arabicBuildVerb = RegExp(
    r'(?:^|[^\u0621-\u064A])'
    r'(?:ابنيلي|ابنلي|ابني|ابن[\u064B-\u0652]?|اعمللي|اعملي|اعمل لي|اعمل|عملي|سويلي|سو[\u0651]?ي|انشئلي|انشئ لي|انشئ|أنشئ|جهزلي|جهز)'
    r'(?:$|[^\u0621-\u064A])',
  );

  static final RegExp _anyDigit = RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9]');

  // A spelled-out number counting an Arabic device noun ("ثلاثة راوترات"):
  // the bridge only expands some of these into t, so the raw text is read
  // too. Duals carry their count in the noun itself (راوترين = 2 routers).
  static final RegExp _arabicDeviceCount = RegExp(
    r'(?:واحد|واحدة|اثنان|اثنين|اتنين|ثلاثة|ثلاث|تلاتة|أربعة|أربع|خمسة|خمس|ستة|ست|سبعة|سبع|ثمانية|ثمان|تسعة|تسع|عشرة|عشر)'
    r'\s*(?:من\s+)?'
    r'(?:راوتر|راوترات|سويتش|سويتشات|حاسوب|حواسيب|كمبيوتر|أجهزة|اجهزة|جهاز|جهازا|خادم|سيرفر|طابعة|هاتف|هواتف|مودم|فايروول)',
  );

  static final RegExp _arabicDualCount = RegExp(
    r'(?:راوترين|سويتشين|جهازين|جهازان|حاسوبين|كمبيوترين|سيرفرين|طابعتين|هاتفين|هاتفان|فايروولين|شبكتين|فرعين|موقعين)',
  );

  // "كيف أعمل شبكة...؟" / "ما هي الشبكة الافتراضية؟" ask HOW or WHAT:
  // they keep their concept/how-to answers and never reach the guard.
  static final RegExp _arabicHowQuestion = RegExp(
    r'^\s*(?:كيف|شلون|ازاي|إزاي|لماذا|ليه|ليش|ما هو|ما هي|ما الفرق|هل)\s',
  );

  static AssistantReply reply({
    required String rawText,
    required String normalized,
    required String target,
    NetworkIntent? plan,
    NetworkIntent? previousPlan,
    List<String> suggestions = const [],
    String modelError = '',
    List<ChatMessage> history = const [],
    bool privateMode = false,
    // Files this conversation produced, for "show saved networks" - the
    // chat owns the artifact list; the answer only reports what is real.
    List<({String name, String note})> knownArtifacts = const [],
    // A live troubleshooting flow ({'flow', 'step', 'data'}) from
    // [SessionState.flowState]: when one is active, this turn is answered
    // INSIDE the flow (the user is tapping diagnostic options), and the
    // reply carries the next state back in AssistantReply.flowState.
    Map<String, dynamic>? activeFlow,
    // The answer this exact question earned from the keyed model before
    // (see [LearnedAnswers]): replayed verbatim, offline, before any other
    // branch - "same question, same answer" is the promise.
    LearnedAnswer? learnedAnswer,
    // The concept-level match for this question (see [ConceptKnowledge]):
    // knowledge filed under the THING the question is about, so a
    // differently-worded ask still reaches what was learned. Only consulted
    // when the exact replay above has nothing; a build request never gets
    // here (the caller gates on ConceptKnowledge.isKnowledgeAsk, and the
    // branch re-checks).
    ConceptRetrieval? conceptKnowledge,
    // The remembered environment (see [EnvironmentProfile]): fills in the
    // venue/scale/budget the message leaves unsaid, so advice written for a
    // remembered office does not fall back to generic.
    EnvironmentProfile? environmentProfile,
    // Critical gaps the chat wants clarified before a plan is committed
    // (see [ClarificationService]). When non-empty and the turn is
    // build-shaped, the answer asks these instead of describing a plan.
    List<ClarificationQuestion> clarifyingQuestions = const [],
    // The scale the design brief already settled in this conversation. The
    // advisor uses it only for advice (and for the one-tap plan that advice
    // offers) - it never touches the plan - but without it a follow-up like
    // "what firewall do we need for an office with guests?" advises at no
    // scale at all, and the plan it then builds carries zero hosts.
    int? briefScale,
    // The read-only checks already performed in this troubleshooting case
    // (see [DiagnosisCase]). "I already did that" then advances to the next
    // check instead of repeating the ladder from the top.
    DiagnosisCase? diagnosisCase,
    // Hybrid retrieval hits (FTS5 + optional multilingual-e5-small semantic
    // vectors), already RRF-merged by [AssistantPipeline]. Only a genuinely
    // confident, in-scope hit is promoted into an answer below, so precision
    // is never traded for recall.
    List<UnifiedKnowledgeHit> semanticHits = const [],
    // The user's stored style ("Shorter answers" / "Less formal"), written
    // by the chat's per-message feedback menu and the Settings panel. The
    // model path reads these from its prompt; the offline path applies them
    // here, so the keyless answers speak the same personality the user
    // asked for. A phrase in the message itself ("less formal", "briefly")
    // still wins for that turn, exactly as it does on the model path.
    String styleTone = '',
    String styleLength = '',
  }) {
    // MEMORY: the earlier turns of this conversation are the difference
    // between a useful answer and a generic one. The offline path has no
    // model, so it reads them directly.
    final originalProposalWording = rawText;
    if (ReadOnlyNetworkAdvice.defersExport(rawText)) {
      rawText = ReadOnlyNetworkAdvice.draftWording(rawText);
      normalized = CasualEnglish.normalize(rawText);
      if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(rawText)) {
        return AssistantReply(
          'Export deferred. Nothing was written.',
          intent: 'ack',
        );
      }
    }
    final asks = ConversationMemory.userAsks(history);
    final originalAsk = asks.isEmpty ? '' : asks.first;
    final bridgedInput = ArabiziBridge.hasArabizi(rawText)
        ? ArabicNetworkingBridge.bridge(ArabiziBridge.toArabic(rawText))
        : ArabicNetworkingBridge.hasArabic(rawText)
        ? ArabicNetworkingBridge.bridge(rawText)
        : normalized;
    final stage = TextNormalizationPipeline.run(
      bridgedInput.isEmpty ? rawText : bridgedInput,
      keepQuestionMark: true,
    );
    var t = (stage.canonical.isEmpty ? normalized : stage.canonical)
        .trim()
        .toLowerCase();
    // How addresses and acronyms are said out loud ("192 dot 168 ... slash
    // 26", "what is o s p f") folded onto the written form before any
    // reader sees them. Voice input writes what it hears.
    t = NetworkingLanguage.spokenForms(t);
    // A GREETING THAT CARRIES A REQUEST OR A QUESTION ("hi, what is OSPF?",
    // "hey, build me a lab") is that request wearing a hello. The greeting
    // branch below used to win outright, so the question two words later was
    // never read. Only a message that is nothing but a greeting ("hi", "hi
    // there", "hello, how are you") stays one; otherwise the hello is
    // dropped and the rest of the turn is answered as if it had not been
    // typed.
    final hello = _greetingContent(t);
    if (hello != null) t = hello;
    // Casual English strips filler words, and "thanks" / "please" are filler:
    // a bare thank-you normalizes to nothing. Keep a lightly cleaned original
    // for the social branches so they still recognize it.
    final socialText = t.isEmpty
        ? rawText.toLowerCase().replaceAll(RegExp(r'[.!؟?،,]+$'), '').trim()
        : t;
    if (NetworkingHelpReader.isFollowup(t) &&
        (activeFlow == null || activeFlow.isEmpty)) {
      // Walk back through the turns for the topic this "give me an example"
      // points at. Acknowledgements in between ("thanks", "ok") are skipped:
      // they are turns of the conversation, not topics of it, and stopping
      // at one lost the question two messages up.
      var looked = 0;
      for (final message in history.reversed) {
        if (!message.isUser) continue;
        final prior = message.text.trim().toLowerCase();
        if (prior == t || NetworkingHelpReader.isFollowup(prior)) continue;
        if (_isAck(prior) || _isYes(prior) || _isNo(prior) || prior.isEmpty) {
          continue;
        }
        if (NetworkingHelpReader.matches(prior) ||
            const {
              'advice',
              'howto',
              'question',
            }.contains(NetworkIntent.classifyBrief(prior))) {
          t = '$prior $t';
          break;
        }
        looked++;
        if (looked >= 6) break;
      }
    }
    // A misspelled protocol is put right before any reader sees the text.
    // The correction only ever touches a whole word of letters that sits one
    // edit from a single known term (see KnowledgeIndex.correctTypos).
    t = KnowledgeIndex.correctTypos(t);
    // Deterministic variety: the same question gets the same words, but two
    // consecutive turns do not get the same opener.
    final seed = history.length;
    // The user's language: when the message carries Arabic script, answers
    // keep their English technical content (device commands ARE English) but
    // are framed in Arabic, so a mixed "كيف أعمل ssh" conversation is
    // answered, not ignored.
    final responsePreferences = ResponsePreferenceReader.read(
      rawText.isEmpty ? normalized : rawText,
    );
    final arabic = responsePreferences.isArabic;
    // THE PERSONALITY THE USER CHOSE. A stored "casual"/"formal" tone and a
    // stored "concise" length shape every answer below through [tone] and
    // [concise]; a phrase in THIS message ("less formal", "briefly")
    // overrides the stored choice for the turn, matching the precedence the
    // model path gives its response preferences. An unset choice ('' or an
    // unknown value) leaves every answer exactly as it reads by default.
    final messageTone = responsePreferences.isCasual
        ? 'casual'
        : responsePreferences.isFormal
        ? 'formal'
        : '';
    final tone = messageTone.isNotEmpty
        ? messageTone
        : styleTone.trim().toLowerCase() == AssistantVoice.casual
        ? 'casual'
        : styleTone.trim().toLowerCase() == AssistantVoice.formal
        ? 'formal'
        : '';
    final concise =
        responsePreferences.brevity == ResponseBrevity.concise ||
        styleLength.trim().toLowerCase() == AssistantVoice.concise;

    // The answer starts with its CONTENT. Which brain produced it - the
    // planner, a model, a learned answer - is the app's state, shown once
    // in the top bar's AI pill, not a line repeated under every message.
    const opening = '';

    final responseText = NetworkIntent.bridgeBrief(
      rawText.isEmpty ? normalized : rawText,
    ).toLowerCase();
    // Exact offline design questions use the original script: normalizing into
    // English first loses Arabic lesson anchors and digits. Never take build
    // commands, pending flows, stored exact answers, or plan/review commands.
    final explicitDesignQuestion = RegExp(
      r'^(?:what|why|when|where|which|how|explain|identify|define|ما|ماهو|ماذا|شو|كيف|ليش|لماذا|هل|اشرح|ايش|أي|اي)(?:\s|$)',
      caseSensitive: false,
    ).hasMatch(rawText.trim());
    if (explicitDesignQuestion &&
        !responsePreferences.configurationOnly &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty) {
      final exact =
          NetDesignRegistry.answer(rawText) ??
          NetDesignKnowledge.answer(rawText);
      if (exact != null) return AssistantReply(exact, intent: 'question');
    }
    if (responsePreferences.maxSentences != null &&
        RegExp(r'\b(?:explain|difference|compare)\b').hasMatch(responseText) &&
        RegExp(r'\bstatic\b').hasMatch(responseText) &&
        RegExp(r'\bospf\b').hasMatch(responseText)) {
      final oneSentence = responsePreferences.maxSentences == 1;
      return AssistantReply(
        arabic
            ? oneSentence
                  ? 'في static تُضبط المسارات يدوياً، أما OSPF فيتبادل المسارات ويتكيف مع تغيّر الشبكة تلقائياً.'
                  : 'في static تُضبط المسارات يدوياً، وهو أبسط للشبكات الصغيرة والمستقرة. أما OSPF فيتبادل المسارات تلقائياً ويتكيف مع تغيّر الروابط، لذا يناسب الشبكات الأكبر.'
            : oneSentence
            ? 'Static routing uses manually configured paths, while OSPF exchanges routes and adapts to link changes automatically.'
            : 'Static routing uses manually configured paths and suits small, stable networks. OSPF exchanges routes and adapts to link changes automatically, making it more useful as a network grows.',
        intent: 'howto',
      );
    }
    if (responsePreferences.configurationOnly) {
      if (plan == null || plan.nodes.isEmpty) {
        return AssistantReply(
          arabic
              ? 'أي شبكة تريد تصدير إعداداتها؟ لا توجد خطة نشطة.'
              : 'Which network should I export? There is no active plan.',
          intent: 'clarify',
        );
      }
      final configs = PacketTracerAdapter.deviceConfigs(plan);
      if (configs.isEmpty) {
        return AssistantReply(
          arabic
              ? 'لا توجد إعدادات مدعومة للتصدير في هذه الخطة.'
              : 'This plan has no supported device configurations to export.',
          intent: 'missing',
        );
      }
      return AssistantReply(
        configs.entries
            .map((entry) => '! ${entry.key}\n${entry.value.trimRight()}')
            .join('\n\n'),
        intent: 'howto',
      );
    }

    if (t.isEmpty &&
        !_isAck(socialText) &&
        !_isGreeting(socialText) &&
        !_isBye(socialText)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _vagueAnswerAr
              : _vagueAnswer(originalAsk, tone: tone, concise: concise),
        ),
        questions: _vagueQuestions,
        quickReplies: _exampleReplies,
        intent: 'vague',
      );
    }
    if (_isRecall(t)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _recallAnswerAr(asks, plan)
              : _recallAnswer(asks, normalized, plan),
        ),
        quickReplies: _nextStepsFor(plan),
        intent: 'recall',
      );
    }
    if (_isGreeting(socialText)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _pick(const [
                  'مرحباً! أنا مساعد NetBuilder وأعمل دون اتصال - لا حاجة إلى مفتاح API، ولا شيء يخرج من جهازك. أخبرني ماذا تريد أن تبني (مثلاً "2 routers, 1 switch and 4 PCs with OSPF") أو اسألني عن الشبكات.',
                  'أهلاً بك! المساعد يعمل دون اتصال - بلا مفتاح وبلا انتظار. صِف الشبكة التي تريدها أو اسألني عن أي تقنية (الأوامر بالإنجليزية).',
                ], seed)
              : _pickTone(
                  tone,
                  const [
                    'Hi! I\'m the NetBuilder assistant, running offline on your '
                        'device. In offline mode your messages stay on this '
                        'device. Tell me what to build (for example "2 routers, '
                        '1 switch and 4 PCs with OSPF"), or ask me a networking '
                        'question and I\'ll answer with advice.',
                    'Hello! Offline assistant here - no key, nothing leaves '
                        'this device, and no waiting on a model. Describe the '
                        'lab you want and I\'ll plan it, or ask me a networking '
                        'question.',
                  ],
                  seed,
                  casual: const [
                    'Hey! I\'m your offline networking copilot - no key, no '
                        'cloud, and nothing you type leaves this device. Say '
                        'what you want to build ("2 routers, 1 switch and 4 '
                        'PCs with OSPF") or just ask me a networking question.',
                    'Hi there! Everything here runs on this device - no key, '
                        'no waiting. Tell me the lab you\'re after, or fire a '
                        'networking question at me and I\'ll take it from '
                        'there.',
                  ],
                  formal: const [
                    'Hello. I am the NetBuilder assistant, running fully '
                        'offline - no API key is required and nothing you type '
                        'leaves this device. Describe the lab you need (for '
                        'example "2 routers, 1 switch and 4 PCs with OSPF"), '
                        'or ask a networking question.',
                    'Good day. This assistant runs entirely on this device - '
                        'no key, no cloud. State the network you want planned, '
                        'or ask about a technology, and I will answer from what '
                        'I know on this device.',
                  ],
                ),
        ),
        quickReplies: _exampleReplies,
        intent: 'greeting',
      );
    }
    // BYE: a farewell is a turn, not a request. Answered warmly and honestly
    // - everything the conversation produced stays on this device - with the
    // example briefs as the way back in. Read BEFORE the yes/no branch,
    // because "later" is a goodbye here, not a "no".
    if (_isBye(socialText)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _pick(const [
                  'مع السلامة! كل شيء محفوظ على جهازك - عُد في أي وقت وسنكمل '
                      'من حيث توقفنا.',
                  'إلى اللقاء! لا يخرج شيء مما بنيناه من جهازك - وأنا هنا '
                      'عندما تعود.',
                ], seed)
              : _pickTone(
                  tone,
                  const [
                    'Take care! Everything stays on this device - come back '
                        'any time and we\'ll pick up right where we left off.',
                    'See you! The plans and .pkt files are all saved on this '
                        'device - nothing leaves it, and I\'m here when '
                        'you\'re back.',
                  ],
                  seed,
                  casual: const [
                    'Catch you later! It\'s all saved on this device - pick '
                        'up any time and we\'ll carry on from where we '
                        'stopped.',
                    'See you around! Nothing leaves this device, and I\'ll '
                        'be here when you\'re back.',
                  ],
                  formal: const [
                    'Goodbye. Everything is stored on this device - the '
                        'conversation will resume exactly where it stopped '
                        'when you return.',
                    'Farewell. The plans and .pkt files remain saved here, '
                        'and nothing leaves this device.',
                  ],
                ),
        ),
        quickReplies: _exampleReplies,
        intent: 'bye',
      );
    }
    // A thank-you or an "ok" is a real turn in a conversation. Answering it
    // with a plan dump reads like a form; answering it like a person, with the
    // plan still in reach, is what makes the offline chat feel continuous.
    final originalText = rawText.trim().isEmpty ? normalized : rawText;
    // STRUCTURAL GUARDRAILS: invalid addresses, unsafe asks, destructive
    // "all of it" requests and impossible premises are named as such before
    // any concept or build reader can answer a nearby topic instead.
    final guardrail = _guardrailReply(
      rawText: originalText,
      t: t,
      arabic: arabic,
      history: history,
    );
    if (guardrail != null) return guardrail;
    if (!responsePreferences.configurationOnly && clarifyingQuestions.isEmpty) {
      final paired = CrossDeviceEvidence.review(originalText, arabic: arabic);
      if (paired != null) {
        return AssistantReply(
          paired.text,
          intent: 'howto',
          readOnlyDiagnostics: true,
        );
      }
      final observed = TrunkOutputDiagnosis.maybeAnswer(
        originalText,
        arabic: arabic,
      );
      if (observed != null) {
        return AssistantReply(observed.text, intent: 'howto');
      }
      final dns = DnsOutputDiagnosis.maybeAnswer(originalText, arabic: arabic);
      if (dns != null) {
        return AssistantReply(dns, intent: 'howto', readOnlyDiagnostics: true);
      }
    }
    // These precise operational symptoms are more useful than a generic
    // protocol overview. Live CLI, named lab reachability and active flows
    // retain precedence.
    final reportedSymptoms =
        (activeFlow == null || activeFlow.isEmpty) &&
            learnedAnswer == null &&
            clarifyingQuestions.isEmpty &&
            !responsePreferences.configurationOnly
        ? WiredFailureKnowledge.matchSymptoms(originalText)
        : const <WiredFailureCase>[];
    if ((reportedSymptoms.length > 1 ||
            reportedSymptoms.any((c) => c.preferBeforeConcept)) &&
        (plan == null ||
            ReachabilityQuestion.parseQuestion(t, plan).question == null) &&
        UnifiedCliAnalyzer.analyze(rawText) == null) {
      return AssistantReply(
        WiredFailureKnowledge.triage(originalText, arabic: arabic)!,
        intent: 'troubleshoot',
        readOnlyDiagnostics: true,
      );
    }
    if (target == 'packet-tracer' &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly) {
      final branch = RoutedBranchVlanLab.draft(
        'offline-proposal',
        originalProposalWording,
      );
      if (branch != null) {
        return AssistantReply(
          RoutedBranchVlanLab.describe(branch, arabic: arabic, saved: false),
          intent: 'howto',
        );
      }
    }
    final invalidDraft = ReadOnlyNetworkAdvice.infeasibleDraft(
      originalText,
      arabic: arabic,
    );
    if (invalidDraft != null) {
      return AssistantReply(invalidDraft, intent: 'howto');
    }
    // An explicit explanation of a whole curated topic is the exact answer.
    // The keyword concept reply below ("explain ... switch ... router") is
    // for questions no curated entry owns; it used to shadow the beginner
    // lesson "two local computers through a switch no router".
    final ownedTopic = NetworkStudy.exactEntry(originalText);
    if (ownedTopic != null) {
      return AssistantReply(
        NetworkAdviceEvidence.study(ownedTopic, arabic: arabic),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    final authority = ReadOnlyNetworkAdvice.authority(
      originalText,
      arabic: arabic,
    );
    if (authority != null) return AssistantReply(authority, intent: 'howto');
    if ((activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly) {
      final explicitCalculation =
          // An explicitly requested payload amount must not be mistaken for
          // a rate question just because the premise mentions transfer rate.
          BeginnerRateBudget.answer(
            originalText,
            arabic: arabic,
            transferOnly: true,
          ) ??
          ExplicitTransferMeasurements.answer(originalText, arabic: arabic) ??
          ExplicitEquipmentCapacity.answer(originalText, arabic: arabic) ??
          ExplicitNetworkObservations.answer(originalText, arabic: arabic) ??
          ExplicitForwardingQuestions.answer(originalText, arabic: arabic) ??
          ExplicitServiceQuestions.answer(originalText, arabic: arabic) ??
          ExplicitDesignQuestions.answer(originalText, arabic: arabic);
      if (explicitCalculation != null) {
        return AssistantReply(explicitCalculation, intent: 'howto');
      }
      // An explicit inventory calculation is more specific than nearby
      // troubleshooting terms such as 'printer' or 'Wi-Fi'.
      final remainingBudget =
          BeginnerRemainingBudget.declaredPowerCeilings(
            originalText,
            arabic: arabic,
          ) ??
          BeginnerRemainingBudget.explicitAddressRemainder(
            originalText,
            arabic: arabic,
          ) ??
          BeginnerRateBudget.singleFlowIdealCeiling(
            originalText,
            arabic: arabic,
          ) ??
          BeginnerRemainingBudget.answer(originalText, arabic: arabic);
      if (remainingBudget != null) {
        return AssistantReply(remainingBudget, intent: 'howto');
      }
      final servicesLab = target == 'packet-tracer'
          ? TaggedServicesLab.draft('offline-proposal', originalProposalWording)
          : null;
      if (servicesLab != null) {
        return AssistantReply(
          TaggedServicesLab.describe(servicesLab, arabic: arabic, saved: false),
          intent: 'howto',
        );
      }
      final ring = target == 'packet-tracer'
          ? StudentEthernetRing.draft('offline-proposal', originalText)
          : null;
      if (ring != null) {
        return AssistantReply(
          StudentEthernetRing.describe(ring, arabic: arabic, saved: false),
          intent: 'howto',
        );
      }
      final measuredMath = MeasuredNetworkMath.answer(
        originalText,
        arabic: arabic,
      );
      if (measuredMath != null) {
        return AssistantReply(measuredMath, intent: 'howto');
      }
      final peakSeatAdvice = PeakWiredSeats.answer(
        originalText,
        arabic: arabic,
      );
      if (peakSeatAdvice != null) {
        return AssistantReply(peakSeatAdvice, intent: 'howto');
      }
      final proposal = PhysicalPortLayouts.proposalSizing(
        originalProposalWording,
        arabic: arabic,
      );
      if (proposal != null) return AssistantReply(proposal, intent: 'howto');
      final physicalLayout = PhysicalPortLayouts.answer(
        originalText,
        arabic: arabic,
      );
      if (physicalLayout != null) {
        return AssistantReply(physicalLayout, intent: 'howto');
      }
      final sharedDesks = SharedDeskPorts.answer(
        originalText,
        arabic: arabic,
        history: history,
      );
      if (sharedDesks != null) {
        return AssistantReply(sharedDesks, intent: 'howto');
      }
      final contextGrowth = WiredGrowthContext.answer(
        originalText,
        arabic: arabic,
        history: history,
      );
      if (contextGrowth != null) {
        return AssistantReply(contextGrowth, intent: 'howto');
      }
      final exactRates = BeginnerRateBudget.answer(
        originalText,
        arabic: arabic,
      );
      if (exactRates != null) {
        return AssistantReply(exactRates, intent: 'howto');
      }
      final exactPorts = BeginnerPortBudget.explicitLedger(
        originalText,
        arabic: arabic,
      );
      if (exactPorts != null) {
        return AssistantReply(exactPorts, intent: 'advice');
      }
      final unknownCalculation = ReadOnlyNetworkAdvice.uncertainCalculation(
        originalText,
        arabic: arabic,
      );
      if (unknownCalculation != null) {
        return AssistantReply(unknownCalculation, intent: 'howto');
      }
      final layoutAdvice = NoviceLayoutAdvice.answer(
        originalText,
        arabic: arabic,
      );
      if (layoutAdvice != null) {
        return AssistantReply(layoutAdvice, intent: 'advice');
      }
      final printPath = BeginnerNetworkAdvice.printerTriage(
        originalText,
        arabic: arabic,
      );
      if (printPath != null) {
        return AssistantReply(
          printPath.text,
          questions: [if (printPath.question != null) printPath.question!],
          intent: 'howto',
        );
      }
      final connectionPath = BeginnerNetworkAdvice.connectionTriage(
        originalText,
        arabic: arabic,
      );
      if (connectionPath != null) {
        return AssistantReply(connectionPath, intent: 'howto');
      }
      final localPrint = BeginnerNetworkAdvice.localPrintingOutage(
        originalText,
        arabic: arabic,
      );
      if (localPrint != null) {
        return AssistantReply(localPrint, intent: 'howto');
      }
      final coverage = BeginnerNetworkAdvice.roomCoverage(
        originalText,
        arabic: arabic,
      );
      if (coverage != null) {
        return AssistantReply(
          coverage.text,
          questions: [if (coverage.question != null) coverage.question!],
          intent: 'howto',
        );
      }
      final officeStarter = BeginnerNetworkAdvice.openingOffice(
        originalText,
        arabic: arabic,
        previousUser: history.reversed
            .where(
              (m) => m.role == 'user' && m.text.trim() != originalText.trim(),
            )
            .firstOrNull
            ?.text,
      );
      if (officeStarter != null) {
        return AssistantReply(
          officeStarter.text,
          questions: officeStarter.questions,
          intent: 'advice',
        );
      }
      final singleDevice = BeginnerNetworkAdvice.singleDeviceBrowsing(
        originalText,
        arabic: arabic,
        previousUser: history.reversed
            .where((m) => m.isUser && m.text.trim() != originalText.trim())
            .firstOrNull
            ?.text,
      );
      if (singleDevice != null) {
        return AssistantReply(
          singleDevice.text,
          questions: [
            if (singleDevice.question != null) singleDevice.question!,
          ],
          intent: 'howto',
        );
      }
      final novice = BeginnerNetworkAdvice.wifiPrinting(
        originalText,
        arabic: arabic,
        previousUser: history.reversed
            .where(
              (m) => m.role == 'user' && m.text.trim() != originalText.trim(),
            )
            .firstOrNull
            ?.text,
      );
      if (novice != null) {
        return AssistantReply(
          novice.text,
          questions: [if (novice.question != null) novice.question!],
          intent: 'howto',
        );
      }
      final dhcpRange = ContextualQuantitative.inclusiveDhcpRange(
        originalText,
        arabic: arabic,
      );
      if (dhcpRange != null) return AssistantReply(dhcpRange, intent: 'howto');
      final physicalPorts = arabic
          ? BeginnerPortBudget.arabicLinkedPair(originalText)
          : BeginnerPortBudget.linkedPair(originalText);
      if (physicalPorts != null) {
        return AssistantReply(physicalPorts, intent: 'advice');
      }
      final power =
          ContextualQuantitative.statedPoeBudget(
            originalText,
            arabic: arabic,
          ) ??
          ContextualQuantitative.correctedPoeBudget(
            originalText,
            arabic: arabic,
            previousUser: history.reversed
                .where((m) => m.isUser && m.text.trim() != originalText.trim())
                .firstOrNull
                ?.text,
          );
      if (power != null) return AssistantReply(power, intent: 'howto');
      final cameraPoe = CameraPoeTriage.answer(originalText, arabic: arabic);
      if (cameraPoe != null) return AssistantReply(cameraPoe, intent: 'howto');
    }
    // A fully specified educational title must not be swallowed by broad
    // keywords such as "ping", "wildcard", or "limit".
    final unknownCompatibility = NetworkAdviceEvidence.unknownVersionSupport(
      originalText,
      arabic: arabic,
    );
    if (unknownCompatibility != null) {
      return AssistantReply(
        unknownCompatibility,
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    if ((activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly &&
        NetworkStudy.isOperationalInquiry(originalText)) {
      final math = ContextualQuantitative.planningAnswer(
        originalText,
        arabic: arabic,
      );
      if (math != null) return AssistantReply(math, intent: 'howto');
    }
    if (!arabic &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly) {
      final capacity =
          LanCapacityQuestion.answer(originalText) ??
          (NetworkStudy.isOperationalInquiry(originalText)
              ? ContextualQuantitative.answer(originalText)
              : null);
      if (capacity != null) {
        return AssistantReply(capacity, intent: 'howto');
      }
    }
    if (!arabic &&
        plan == null &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly &&
        NetworkStudy.isOperationalInquiry(originalText)) {
      final beginner = BeginnerPortBudget.answer(originalText);
      if (beginner != null) return AssistantReply(beginner, intent: 'advice');
    }
    AssistantReply? replyWithAdvisor() {
      final advice = AdvisorService.advise(
        // The normalized text, not the raw one: a typo'd question ("what
        // routr for 30 staff?") must reach the advisor's topic words, and
        // CasualEnglish already fixed it on the planner path.
        t.isEmpty ? rawText : t,
        plan: plan,
        target: target,
        environmentProfile: environmentProfile,
        briefScale: briefScale,
      );
      if (advice != null) {
        return AssistantReply(
          _join(
            opening,
            '${arabic ? '$_arabicLead\n\n' : ''}'
            '${_localizedContinuity(plan, t, history, arabic: arabic)}${advice.toText(seed: seed, tone: tone, concise: concise)}',
          ),
          questions: advice.questions,
          quickReplies: advice.quickReplies.isNotEmpty
              ? advice.quickReplies
              : _nextStepsFor(plan),
          intent: 'advice',
          advice: advice,
        );
      }
      return null;
    }

    // A recommendation between actual options belongs to the structured
    // advisor, not a definition that happens to share the words.
    final meshChoice = RegExp(
      r'\bmesh\b.{0,45}\b(?:or|vs|versus)\b.{0,28}\b(?:access points?|wired aps?)\b|'
      r'\b(?:access points?|wired aps?)\b.{0,45}\b(?:or|vs|versus)\b.{0,28}\bmesh\b',
    ).hasMatch(t);
    final upsChoice =
        RegExp(
          r'\b(?:do (?:i|we) need|should (?:i|we) (?:get|buy|use)|worth it)\b',
        ).hasMatch(t) &&
        RegExp(r'\bups\b').hasMatch(t) &&
        RegExp(r'\b(?:router|modem|ont|switch|wifi)\b').hasMatch(t);
    final distinctSchoolGroups =
        RegExp(r'\bstudents?\b').hasMatch(t) &&
        RegExp(r'\bstaff\b').hasMatch(t) &&
        RegExp(r'\bguests?\b').hasMatch(t) &&
        RegExp(r'\b(?:separate|segment)\b').hasMatch(t);
    final firewallChoice =
        RegExp(r'\b(?:which|what) firewall\b').hasMatch(t) &&
        RegExp(r'\b(?:need|choose|get|buy|use|recommend)\b').hasMatch(t);
    if ((meshChoice || upsChoice || distinctSchoolGroups || firewallChoice) &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly &&
        NetworkStudy.isOperationalInquiry(originalText)) {
      final recommendation = replyWithAdvisor();
      if (recommendation != null) return recommendation;
    }
    final explicitStudy =
        NetworkStudy.exactEntry(originalText) ??
        ((activeFlow == null || activeFlow.isEmpty) &&
                learnedAnswer == null &&
                clarifyingQuestions.isEmpty &&
                !responsePreferences.configurationOnly
            ? NetworkStudy.specificContextualQuestion(originalText) ??
                  NetworkStudy.specificOperationalQuestion(originalText)
            : null);
    if (explicitStudy != null) {
      return AssistantReply(
        _join(
          opening,
          NetworkAdviceEvidence.study(explicitStudy, arabic: arabic),
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    if (!arabic &&
        plan == null &&
        (activeFlow == null || activeFlow.isEmpty) &&
        learnedAnswer == null &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly &&
        NetworkStudy.isOperationalInquiry(originalText)) {
      final advice = BeginnerNetworkAdvice.answer(originalText);
      if (advice != null) return AssistantReply(advice, intent: 'advice');
    }
    if (arabic &&
        (activeFlow == null || activeFlow.isEmpty) &&
        clarifyingQuestions.isEmpty &&
        !responsePreferences.configurationOnly) {
      final gatewayOnly = EnglishNetworkingHelp.arabicGatewayOnlyEvidence(
        originalText,
      );
      if (gatewayOnly != null) {
        return AssistantReply(
          gatewayOnly,
          intent: 'howto',
          readOnlyDiagnostics: true,
        );
      }
    }
    if (!arabic &&
        EnglishNetworkingHelp.applies(originalText) &&
        (activeFlow == null || activeFlow.isEmpty) &&
        clarifyingQuestions.isEmpty) {
      final gatewayOnly = EnglishNetworkingHelp.gatewayOnlyEvidence(
        originalText,
      );
      if (gatewayOnly != null) {
        return AssistantReply(
          gatewayOnly,
          intent: 'howto',
          readOnlyDiagnostics: true,
        );
      }
      final ping = _englishPingReply(originalText, plan, target, history);
      if (ping != null) return ping;
      if (EnglishNetworkingHelp.isRetry(originalText)) {
        final previous = EnglishNetworkingHelp.previousRequest(
          originalText,
          history.reversed
              .where((message) => message.isUser)
              .map((m) => m.text),
        );
        final check = previous == null
            ? null
            : EnglishNetworkingHelp.followupCheck(previous);
        if (check != null) {
          return AssistantReply(check, questions: [check], intent: 'clarify');
        }
      }
    }
    if (_isAck(socialText)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _ackAnswerAr(plan, seed)
              : _ackAnswer(plan, seed, tone: tone),
        ),
        quickReplies: _nextStepsFor(plan),
        intent: 'ack',
      );
    }
    // LEARNED ANSWER: this exact question was answered by the keyed model
    // before and the answer passed the capture checks, so the same
    // question asked offline gets the same answer - verbatim, with a
    // provenance line. Exact-key only on purpose: the question the user
    // actually asked gets the answer they were actually given, while
    // paraphrases stay with the curated corpus, which is the better
    // answer for wording it has never seen.
    if (learnedAnswer != null && learnedAnswer.answer.trim().isNotEmpty) {
      return AssistantReply(
        _join(opening, learnedAnswer.answer),
        quickReplies: _nextStepsFor(plan),
        intent: 'learned',
      );
    }

    // A FOLLOW-UP ABOUT THE ANSWER BEFORE IT: "why", "give me the commands",
    // "and the timers?", "shorter", "still red". None of them names a topic,
    // so read as a fresh message each one fell through to the plan prompt.
    // The topic is the last thing that was answered, so the follow-up is
    // rendered against that. Runs after the acknowledgements and the ping
    // follow-ups, which already know what they continue.
    if (activeFlow == null || activeFlow.isEmpty) {
      final resumed = _resumeLastAnswer(
        originalText,
        history: history,
        plan: plan,
        target: target,
        arabic: arabic,
      );
      if (resumed != null) return resumed;
    }
    final englishFlowActive =
        !arabic && activeFlow != null && activeFlow.isNotEmpty;
    if (!englishFlowActive && (_isYes(socialText) || _isYesAr(t))) {
      final blocked = plan == null
          ? const <ValidationIssue>[]
          : _blocking(plan, target);
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _confirmAnswerAr(plan, seed, target)
              : _confirmAnswer(plan, suggestions, blocked, seed, tone),
        ),
        quickReplies: _nextStepsFor(plan, blocked: blocked),
        intent: 'confirm',
      );
    }
    if (!englishFlowActive && (_isNo(socialText) || _isNoAr(t))) {
      return AssistantReply(
        _join(
          opening,
          arabic ? _denyAnswerAr(plan) : _denyAnswer(plan, seed, tone),
        ),
        intent: 'deny',
      );
    }
    // FLOW CONTINUATION: an active troubleshooting flow owns this turn. The
    // user is answering a diagnostic question ("what does the port show?"),
    // so the flow's next step - or its fix - IS the answer. An explicit
    // exit ("never mind") drops the ladder instead of asking it a
    // question. Anything the flow cannot match re-asks with a hint, which
    // is the engine's own fail-closed behavior.
    if (activeFlow != null && activeFlow.isNotEmpty) {
      if (_flowExit.hasMatch(t)) {
        return AssistantReply(
          _join(
            opening,
            'Ladder dropped - say the symptom again any time (for example '
            '"PC1 cannot ping PC2") and I\'ll start it fresh.',
          ),
          quickReplies: _exampleReplies,
          intent: 'troubleshoot',
          flowState: const {},
        );
      }
      // A pasted capture may contain a timeout, an echo and an error. Do
      // not turn a word inside it into a selected branch of the ladder.
      final captured = rawText.contains('\n')
          ? UnifiedCliAnalyzer.analyze(rawText)
          : null;
      if (captured != null &&
          const {'ping', 'tracert', 'traceroute'}.contains(captured.command)) {
        final current = TroubleshootFlowEngine.advance(activeFlow, '');
        final message = captured.toText(arabic: arabic);
        return AssistantReply(
          _join(opening, '$message\n\n${current.fix ?? current.prompt}'),
          quickReplies: [for (final option in current.options) option.label],
          intent: 'troubleshoot',
          flowState: current.done ? const {} : current.state,
          readOnlyDiagnostics: true,
        );
      }
      final turn = TroubleshootFlowEngine.advance(activeFlow, t);
      return AssistantReply(
        _join(opening, (turn.fix ?? turn.prompt)),
        quickReplies: turn.done
            ? _nextStepsFor(plan)
            : [for (final o in turn.options) o.label],
        intent: 'troubleshoot',
        flowState: turn.done ? const {} : turn.state,
      );
    }
    // CONCEPT KNOWLEDGE: the question is worded differently than anything
    // the exact replay holds, but the THING it asks about was learned
    // before. Answered from the saved concept with an honest confidence
    // tier: an alias-anchored hit answers directly, an overlap-only hit is
    // phrased as qualified ("this may be about..."), and a question naming
    // two concepts of which only one is known is answered PARTIALLY - the
    // known part explained, the missing part named as missing. Everything
    // below comes from stored text and fixed templates; nothing is
    // generated, and a build request can never reach this branch (the
    // knowledge-ask gate mirrors the capture gate's planner guards).
    if (conceptKnowledge != null &&
        ConceptKnowledge.isKnowledgeAsk(t) &&
        conceptKnowledge.known.isNotEmpty) {
      final body = ConceptKnowledge.composeAnswer(conceptKnowledge);
      final qualified =
          conceptKnowledge.missing.isEmpty &&
          conceptKnowledge.score < 1.0 &&
          conceptKnowledge.confidence == 'medium';
      final lead = qualified
          ? 'This looks like it may be about ${conceptKnowledge.known.first.displayName} '
                '- here is the saved knowledge I have on it:\n\n'
          : '';
      final provenance = conceptKnowledge.known.length == 1
          ? '\n\n${ConceptKnowledge.provenanceLine(conceptKnowledge.known.first)}'
          : '\n\nFrom saved knowledge on this device - '
                '${conceptKnowledge.known.map((r) => r.source.isEmpty ? 'your AI provider' : r.source).toSet().join(', ')} '
                '· ${conceptKnowledge.known.every((r) => r.verified) ? 'verified' : 'unverified'}.';
      return AssistantReply(
        _join(opening, '$lead$body$provenance'),
        quickReplies: _nextStepsFor(plan),
        intent: 'learned',
      );
    }
    // A CASE THAT ALREADY HAS EVIDENCE: "I already did that", "same result",
    // "still not working". The evidence is the case file, not a guess, so the
    // answer names what was already run and the one command that moves the
    // case forward.
    if (diagnosisCase != null &&
        diagnosisCase.checks.isNotEmpty &&
        _alreadyChecked.hasMatch('$rawText\n$t')) {
      final checked = diagnosisCase.checkedCommands.toSet().toList();
      final next = diagnosisCase.nextCommand;
      final ran = checked.isEmpty
          ? 'The checks so far are in context'
          : 'You have already run ${checked.join(', ')}';
      return AssistantReply(
        next == null
            ? '$ran. Paste the output you have, or tell me what changed '
                  'since it last worked, and I will take the next step.'
            : '$ran. The next read-only check is:\n\n- `$next`\n\nPaste its '
                  'output and I will read it against the evidence.',
        quickReplies: const ['Not what I meant?'],
        intent: 'howto',
      );
    }
    // IDENTITY: "who are you", "what can you do", "how are you" - questions
    // about the assistant itself. They used to fall through to the scope
    // gate or, worse, to the missing-coverage line - an odd answer to "who
    // are you" from an assistant that plans whole labs. The guard below is
    // what keeps this from swallowing real work: a message that carries
    // networking vocabulary is a network question wearing an identity
    // opener ("what can you do about the OSPF adjacency"), the same way a
    // greeting that names a lab is a build request wearing a hello.
    final identity =
        _identityKind(t) ??
        (!ScopeGate.isNetworking(originalText) &&
                _identityLimits.hasMatch(originalText.toLowerCase())
            ? 'limits'
            : null);
    if (identity != null) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _identityAnswerAr(identity, seed)
              : _identityAnswer(identity, seed, tone: tone),
        ),
        quickReplies: identity.startsWith('files')
            ? const [
                'Build the .pkt',
                '2 routers, 1 switch and 4 PCs with OSPF',
                'What can you do?',
              ]
            : _identityReplies,
        intent: 'identity',
      );
    }
    // FRUSTRATION: "are you stupid?" is feedback about the last answer, not a
    // request for a product description. Answered calmly and with the way
    // forward - the scope decline used to tell a frustrated user what the app
    // does NOT do, which is the least useful thing to say at that moment.
    if (ScopeGate.isFrustration(originalText)) {
      return AssistantReply(
        _join(opening, ScopeGate.frustrationFor(originalText)),
        quickReplies: const [
          '2 routers, 1 switch and 4 PCs with OSPF',
          'What can you do?',
          'How do I configure OSPF?',
        ],
        intent: 'offtopic',
      );
    }
    // SCOPE: this assistant is networking-only. A coding request, homework
    // or general chit-chat gets the one-line decline - never a plan, never a
    // guess. The gate is conservative: anything carrying networking
    // vocabulary passes, so a real network question is never refused.
    if (ScopeGate.isOffTopic(rawText.isNotEmpty ? rawText : normalized)) {
      return AssistantReply(
        _join(opening, ScopeGate.declineFor(rawText)),
        quickReplies: const [
          'Plan a network for 10 employees on two floors',
          'What is better, OSPF or static routing?',
        ],
        intent: 'offtopic',
      );
    }
    // REACHABILITY: "why can't PC1 ping PC2" is answered by WALKING THE
    // PLAN - cabled path, addressing, subnet, gateway, duplicates, routing,
    // cable sanity - and reporting the first blocking rung with its fix.
    // This is the app reasoning over its own model, not matching text, so
    // it runs before the advice reader and the knowledge table (whose
    // generic "cannot ping" ladder would otherwise eat the question).
    // Needs a plan: without one there is no topology to reason about, and
    // the question falls through to the generic answers.
    if (plan != null) {
      final question = ReachabilityQuestion.parseQuestion(t, plan);
      if (question.question != null) {
        final verdict = TopologyReasoner.explain(
          plan: plan,
          from: question.question!.from,
          to: question.question!.to,
          target: target,
        );
        return AssistantReply(
          _join(opening, verdict.toText()),
          quickReplies: verdict.quickReplies,
          intent: 'reachability',
          reachabilityVerdict: verdict,
        );
      }
    }
    // FLOW OPENER: an OPEN symptom ("PC cannot ping anything", "no
    // internet") opens an interactive diagnostic ladder instead of a
    // static answer - the assistant asks what the verification command
    // shows and the user taps the reply. Deliberately AFTER the
    // reachability reasoner (a named device pair is reasoned over the
    // plan, not turned into a questionnaire) and after the named-target
    // guard inside matchStart (a specific "cannot ping the gateway" gets
    // the corpus ladder, which answers it directly). Runs before the
    // knowledge table: the ladder IS the deeper version of that answer.
    final cliReport = UnifiedCliAnalyzer.analyze(rawText);
    // A tightly scoped wired symptom deserves a discriminating check rather
    // than the generic flow opener. Named project reachability above and real
    // CLI output keep precedence; a narrative alone never supplies a finding.
    final wiredCase =
        cliReport == null &&
            (activeFlow == null || activeFlow.isEmpty) &&
            clarifyingQuestions.isEmpty &&
            !responsePreferences.configurationOnly
        ? WiredFailureKnowledge.triage(originalText, arabic: arabic)
        : null;
    if (wiredCase != null) {
      return AssistantReply(
        _join(opening, wiredCase),
        intent: 'troubleshoot',
        readOnlyDiagnostics: true,
      );
    }
    // A named ping-works-but-browse-fails state has its own fixed ladder in
    // the triage layer (inside NetworkingIntellect). The flow opener's
    // ping-plus-fault-word heuristic would claim it for a switch-port
    // questionnaire ("ping works but the browser does not" contains a
    // fault word), so that one state bypasses the flow, like a named
    // target does inside matchStart.
    final pingNoBrowse =
        !arabic && NetworkingTriage.scenario(t)?.topic == 'ping-no-browse';
    // A printer that cannot join the wifi has its own three checks in the
    // knowledge table (security match, address, range); the generic
    // connectivity flow would claim it for a switch-port questionnaire
    // (it opens "start at the switch port the PC uses"), so it bypasses
    // the flow the same way the ping-no-browse state does.
    final printerWifi =
        !arabic &&
        t.contains('printer') &&
        (t.contains('wifi') || t.contains('wi-fi') || t.contains('wireless'));
    // A REPORT THAT ALREADY NAMES ITS BOUNDARY is answered with that scope:
    // "ping works by IP but not by name", "wifi works downstairs but not
    // upstairs", "only remote users cannot connect". The triage layer states
    // what each one rules out and the test that proves it, while the generic
    // questionnaire opens "start at the switch port the PC uses" - asking
    // what the report just said. Three kinds of scope are not boundaries and
    // keep the flow: a time pattern ("it keeps dropping" still needs the
    // flow's first question), a change or reboot (the fault itself is
    // unnamed), and "my PC cannot ..." without the word "only", which says
    // whose PC it is and not that nobody else is affected.
    const notABoundary = {
      'intermittent',
      'periodic',
      'delay-onset',
      'after-reboot',
      'steady-state',
      'after-change',
      'one-host',
    };
    final namedBoundary =
        !arabic &&
        NetworkingTriage.scopeIds(t).any((id) => !notABoundary.contains(id));
    final namedOspfCheck = arabic || responsePreferences.configurationOnly
        ? null
        : EnglishNetworkingHelp.namedOspfCheck(originalText);
    final flowId =
        (arabic ||
            cliReport != null ||
            pingNoBrowse ||
            printerWifi ||
            namedBoundary ||
            namedOspfCheck != null)
        ? null
        : TroubleshootFlows.matchStart(t);
    if (flowId != null) {
      var turn = TroubleshootFlows.open(flowId)!;
      // The intermittent flow's first question is the medium, and "the wifi
      // keeps dropping" has already answered it. Stepping past the question
      // gives the wireless fix instead of asking what the message just said.
      if (flowId == 'intermittent') {
        final wifi = RegExp(r'\b(?:wifi|wi-?fi|wireless|wlan)\b').hasMatch(t);
        final wired = RegExp(r'\b(?:wired|ethernet|cable)\b').hasMatch(t);
        final medium = wifi
            ? 'wifi'
            : wired
            ? 'wired'
            : null;
        if (medium != null) {
          turn = TroubleshootFlowEngine.advance(turn.state, medium);
        }
      }
      return AssistantReply(
        // A turn stepped on to its fix carries the answer in [fix]; an
        // opening turn carries its first question in [prompt].
        _join(opening, turn.fix ?? turn.prompt),
        quickReplies: [for (final o in turn.options) o.label],
        intent: 'troubleshoot',
        // A turn that was stepped to its fix is finished: no state to resume.
        flowState: turn.done ? const {} : turn.state,
      );
    }
    // ADVICE: "what router should I use in this case?", "how many access
    // points for 50 users?", "fiber or copper?", "review my design".
    // These used to fall through to the plan dump (a router was named, so
    // the missing-coverage reply refused them) or to "I need a bit more to
    // go on". The advisor leads with a recommendation, then the options and
    // their trade-offs, grounds them in what the user said and in the plan
    // on the table - and never touches the plan.
    //
    // It runs BEFORE the capability table: "review my design" is advice,
    // while "review the plan" keeps routing to the plan-suggestions
    // capability (the advisor does not claim it).
    // SENIOR NETWORKING LAYER: deterministic depth for the technical
    // questions the advisor and the concept table were never built to cover -
    // route selection, VLSM, wildcards, protocol internals, technology
    // comparisons, design trade-offs and diagnosis. It runs BEFORE the
    // advisor because "what is" and "how do I" are not purchase decisions,
    // and before the concept table because that table answers a short list of
    // topics only. Its own gates keep build briefs and buying questions out.
    if (cliReport != null) {
      return AssistantReply(
        _join(
          opening,
          cliReport.toText(
            priorChecks: diagnosisCase?.checks.length ?? 0,
            arabic: arabic,
          ),
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    if (ConfigAuditorService.looksLikeRunningConfig(rawText)) {
      final report = ConfigAuditorService.audit(rawText);
      return AssistantReply(
        _join(opening, report.toMarkdown(arabic: arabic)),
        quickReplies: arabic
            ? const [
                'كيف أقوّي SSH؟',
                'كيف يعمل DHCP snooping؟',
                'كيف أضبط port security؟',
              ]
            : const [
                'How do I harden SSH?',
                'How does DHCP snooping work?',
                'How do I configure port security?',
              ],
        intent: 'howto',
      );
    }
    // A PASTED SYSLOG LINE: the normalizer strips the "%" and the ":" that
    // make a line a syslog line, so the raw text is read here. Without this,
    // "%LINEPROTO-5-UPDOWN: ..." reached the retrieval index as ordinary
    // words and came back as "closest to what you asked".
    final syslog = NetworkingTriage.syslog(originalText);
    if (syslog != null) {
      return AssistantReply(
        _join(opening, syslog.text),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    final firstCheck = arabic
        ? null
        : namedOspfCheck ?? EnglishNetworkingHelp.firstCheck(originalText);
    if (firstCheck != null) return AssistantReply(firstCheck, intent: 'howto');
    // ARABIC VAGUE BUILD: "ابني لي شبكة افتراضية" (build me a virtual
    // network) names a build and a network but no devices. Left to the
    // readers below, the bridged "vlan" token made it a what-is-VLAN
    // lecture instead of entering the build/clarification flow. Narrow
    // on purpose: an Arabic build imperative + شبكة + no device counts
    // (no digit anywhere, no English _deviceCount in t, no spelled-out
    // or dual Arabic count) - and never a كيف/ما هو question, so
    // "ما هي الشبكة الافتراضية؟" still gets the concept explanation.
    // A counted brief keeps its existing route below untouched.
    final vagueArabicBuild =
        arabic &&
        !_arabicHowQuestion.hasMatch(originalText) &&
        _arabicBuildVerb.hasMatch(originalText) &&
        (originalText.contains('شبكة') || originalText.contains('شبكات')) &&
        !_deviceCount.hasMatch(t) &&
        !_anyDigit.hasMatch(originalText) &&
        !_anyDigit.hasMatch(t) &&
        !_arabicDeviceCount.hasMatch(originalText) &&
        !_arabicDualCount.hasMatch(originalText);
    if (vagueArabicBuild) {
      return AssistantReply(
        _join(opening, _vagueAnswerAr),
        questions: _vagueQuestions,
        quickReplies: _exampleReplies,
        intent: 'vague',
      );
    }
    // QUIZ ME: "quiz me on subnetting", "test me on VLANs". The user asked
    // to be examined, not lectured - the concept/intellect layers would
    // otherwise answer with the topic explanation. Ask one real question
    // on the named topic with the answer revealed under it (a stateless
    // offline reply cannot grade a follow-up reliably), and point at the
    // scored CCNA practice exam for a full run. Narrow triggers only, so
    // "test my ccna prep, quiz me on subnetting" is the shape that lands.
    if (!arabic &&
        RegExp(
          r'\b(?:quiz|test)\s+(?:me|my)\b|\bask\s+me\s+a\s+question\b',
          caseSensitive: false,
        ).hasMatch(t)) {
      final (topic, question, answer) = t.contains('subnet')
          ? (
              'subnetting',
              'How many usable host addresses are in a /26?',
              '62 usable hosts: 64 addresses total (2^6) minus the network '
                  'and broadcast addresses. Mask 255.255.255.192.',
            )
          : t.contains('vlan')
          ? (
              'VLANs',
              'A switch port is in VLAN 10 (access). A PC on it must use '
                  'which gateway?',
              'The router (or L3-switch SVI) address on VLAN 10\'s own '
                  'subnet - for example 192.168.10.1 on 192.168.10.0/24. '
                  'A gateway on another VLAN is unreachable at layer 2.',
            )
          : t.contains('ospf')
          ? (
              'OSPF',
              'Two routers in area 0 form no adjacency. Which two interface '
                  'settings must match first?',
              'The subnet/mask on the shared link and the hello/dead timers '
                  '(defaults 10s/40s) - plus the same area id. Check with '
                  '`show ip ospf neighbor`.',
            )
          : (
              'networking',
              'A PC shows 169.254.x.x. What does that address tell you?',
              'APIPA: DHCP never answered. Check the DHCP server reachability, '
                  'the pool, and any relay (`ip helper-address`) between the '
                  'PC\'s VLAN and the server.',
            );
      return AssistantReply(
        _join(
          opening,
          'Quiz - $topic: $question\n\nAnswer: $answer\n\n'
          'Say "quiz me" again for another one, or open Practice labs for '
          'the scored CCNA practice exam.',
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // A BRIEF WITH NO NUMBERS IN IT: "a few routers and a couple of
    // switches". The count is the plan - it decides the addressing, the
    // ports and the file - so it is the one thing that must not be invented.
    // These used to come back as a switch-versus-hub lesson or as the
    // nearest-topic dump; the honest answer is to ask for the numbers.
    if (!arabic && _vagueDeviceCount(t)) {
      final kinds = _pluralDeviceKinds(t);
      final question =
          'How many ${kinds.isEmpty ? 'devices' : _naturalizeLastComma(kinds.join(', '))} do you want?';
      return AssistantReply(
        _join(
          opening,
          'I can plan that, but not by guessing the number - the count '
          'decides the addressing, the ports and the file. $question For '
          'example "3 routers, 2 switches and 20 PCs".',
        ),
        questions: [question],
        quickReplies: _exampleReplies,
        intent: 'vague',
      );
    }
    final intellect = NetworkingIntellect.answer(t);
    // A cable question that names devices ("what cable between router and
    // switch") is about the cable, not about the devices: the device
    // comparison would otherwise claim it. When the normal answer already
    // talks about cabling, keep its detail (serial clocking, for example);
    // otherwise answer the cable sheet directly.
    final cableWords = RegExp(
      r'\b(?:cable|wire|connector)\b',
      caseSensitive: false,
    );
    final deviceMentions = RegExp(
      r'\b(?:router|switch|pc|server|hub|firewall|laptop|access\s*point|ap)\b',
      caseSensitive: false,
    ).allMatches(t).length;
    if (cableWords.hasMatch(t) &&
        (deviceMentions >= 1 ||
            t.contains('between') ||
            t.contains('connect'))) {
      // A unique measurement topic beats the wiring cheat sheet. Do not
      // promote loose matches or reinterpret an active design/edit request.
      final physicalStudy =
          (activeFlow == null || activeFlow.isEmpty) &&
              clarifyingQuestions.isEmpty &&
              !responsePreferences.configurationOnly &&
              NetworkStudy.isOperationalInquiry(originalText)
          ? NetworkStudy.find(originalText, canonical: t)
          : null;
      if (physicalStudy != null && physicalStudy.id.startsWith('phy-')) {
        return AssistantReply(
          _join(
            opening,
            NetworkAdviceEvidence.study(physicalStudy, arabic: arabic),
          ),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
      final found = OfflineKnowledge.answerFor(t);
      final alreadyAboutCabling =
          found != null &&
          RegExp(
            r'\b(?:cable|crossover|straight-through|rollover)\b',
            caseSensitive: false,
          ).hasMatch(found);
      final cable = alreadyAboutCabling
          ? found
          : OfflineKnowledge.cableCheatSheet();
      return AssistantReply(
        _join(
          opening,
          arabic
              ? (ArabicKnowledgeRenderer.renderFor(
                      understood: t,
                      rawText: rawText,
                    ) ??
                    '$_arabicLead\n\n$cable')
              : cable,
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // Wireless clients that cannot get an address are a DHCP path problem,
    // not an AP-count one: the Wi-Fi design entry would otherwise claim them.
    if (RegExp(
          r'\b(?:wifi|wi-fi|wireless|wlan)\b',
          caseSensitive: false,
        ).hasMatch(t) &&
        RegExp(
          r'\b(?:no|not|getting|get|obtain)\s+(?:an?\s+)?(?:ip|address|dhcp)\b|'
          r'\b169\.254\b|\bdhcp\b',
          caseSensitive: false,
        ).hasMatch(t)) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? 'العميل يتصل بالواي فاي لكن لا يحصل على عنوان - هذه مشكلة مسار DHCP لا مشكلة تغطية. تحقق من: أن الـ SSID مربوط بالـ VLAN الصحيح، وأن الـ AP/الـ WLC يصل إلى خادم DHCP أو relay، وأن الـ pool غير ممتلئ، وأن uptime الـ AP ليس سبباً في انقطاعه. على الجهاز شغّل ipconfig /all لترى خادم DHCP الذي حاول الاتصال به، وعلى السويتش تحقق من show ip dhcp snooping binding وثقة منفذ الـ AP.'
              : 'The client associates but gets no address - that is a DHCP path '
                    'problem, not a coverage one. Check that the SSID maps to the '
                    'right VLAN, that the AP/WLC can reach the DHCP server (or its '
                    'relay), that the pool is not exhausted, and whether the client '
                    'shows 169.254.x.x. On the client, `ipconfig /all` names the '
                    'DHCP server it tried; on the switch, check '
                    '`show ip dhcp snooping binding` and that the AP uplink port is '
                    'trusted.',
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // PRINTER WIFI: the intellect's generic stack ladder would claim a
    // printer join failure ("work up the stack from the switch port");
    // the knowledge table's printer entry (security match, address,
    // range) is the answer the question actually needs, so it goes
    // first - the cable-question branch above uses the same shape.
    if (printerWifi) {
      final found = OfflineKnowledge.answerFor(t);
      if (found != null) {
        return AssistantReply(
          _join(opening, found),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
    }
    // Narrow, bilingual reference answers. They are not plan mutations and
    // do not replace specialized diagnosis or exact subnet arithmetic.
    final study =
        !_isChange(t) &&
            !_isFix(t) &&
            (intellect == null ||
                !ArabicKnowledgeRenderer.isComputedTopic(intellect.topic))
        ? NetworkStudy.find(rawText, canonical: t)
        : null;
    if (study != null) {
      return AssistantReply(
        _join(opening, NetworkAdviceEvidence.study(study, arabic: arabic)),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    if (intellect != null) {
      final body = !arabic
          ? intellect.text
          : ArabicKnowledgeRenderer.isComputedTopic(intellect.topic)
          ? ArabicKnowledgeRenderer.wrapComputedArabic(intellect.text)
          : (ArabicKnowledgeRenderer.renderFor(
                  topicId: intellect.topic,
                  understood: t,
                  rawText: rawText,
                ) ??
                '$_arabicLead\n\n${intellect.text}');
      return AssistantReply(
        _join(opening, body),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: intellect.intent,
      );
    }
    final advisorFallback = replyWithAdvisor();
    if (advisorFallback != null) return advisorFallback;
    // APP CAPABILITIES: "validate the plan", "any duplicate IPs", "what
    // should I improve" are things this app really does - they are Action
    // Hub buttons, and the same services behind those buttons answer here.
    // The checks are read-only, run on the plan that is actually open, and
    // say so; anything that changes a device or a file keeps its existing
    // approval-gated path instead of running from the chat.
    final capability = ChatCapabilities.match(
      rawText.trim().isEmpty ? t : rawText.toLowerCase(),
    );
    if (capability != null) {
      return AssistantReply(
        _join(
          opening,
          ChatCapabilities.answer(
            capability,
            plan: plan,
            target: target,
            knownArtifacts: knownArtifacts,
          ),
        ),
        quickReplies: _nextStepsFor(plan),
        intent: 'capability',
      );
    }
    if (plan != null &&
        plan.nodes.isNotEmpty &&
        !_isChange(t) &&
        !_isFix(t) &&
        !t.startsWith('what if ')) {
      final inventoryAnswer = _planInventoryAnswer(t, plan);
      if (inventoryAnswer != null) {
        return AssistantReply(
          _join(opening, inventoryAnswer),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
    }
    // A one- or two-word opener with no device in it ("help", "hmm",
    // "what") must not be planned as if it were a brief: the parser would
    // invent a router and a switch. Ask instead.
    //
    // A short message that names a real topic ("and vlans?", "why stp?") is
    // not an opener - it is a follow-up, and it gets an answer.
    final words = t.split(_whitespace).where((w) => w.isNotEmpty).toList();
    final hasDeviceWord = _deviceWords.hasMatch(t);
    final concept = _concept(t);
    if (words.length <= 2 &&
        !hasDeviceWord &&
        concept == null &&
        // "why" and "shorter" are short, and neither is an opener: they
        // continue the answer before them and are answered below.
        DialogueFollowup.read(originalText).isNone &&
        OfflineKnowledge.answerFor(t) == null) {
      return AssistantReply(
        _join(opening, _vagueAnswer(originalAsk, tone: tone, concise: concise)),
        questions: _vagueQuestions,
        quickReplies: _exampleReplies,
        intent: 'vague',
      );
    }
    // A question about the conversation, however it is phrased: "what were we
    // doing", "do you still remember my first ask", "which file did you make".
    if (_isRecall(t) && asks.isNotEmpty) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _recallAnswerAr(asks, plan)
              : _recallAnswer(asks, normalized, plan),
        ),
        quickReplies: _nextStepsFor(plan),
        intent: 'recall',
      );
    }
    if (_isChange(t) &&
        ReadOnlyNetworkAdvice.operationConstraint(originalText)) {
      return AssistantReply(
        ReadOnlyNetworkAdvice.observation(arabic: arabic),
        intent: 'howto',
      );
    }
    if (_isChange(t)) {
      // A change is only worth claiming if it landed. The plan is compared with
      // the one before this turn, so "nothing changed" is said out loud instead
      // of leaving the user to build a file and find out.
      final delta = plan == null
          ? ''
          : NetworkIntent.planChangeSummary(previousPlan, plan);
      final hasLab = plan != null && plan.nodes.isNotEmpty;
      // A change that landed on a plan the build will refuse has still not
      // produced anything usable, so the closing line is chosen from the same
      // findings the card shows rather than always advertising the build.
      final blocked = hasLab
          ? _blocking(plan, target)
          : const <ValidationIssue>[];
      final buildLine = blocked.isEmpty
          ? 'Press "Build the .pkt" below and I compile the whole lab, not '
                'just the change - offline, with no Packet Tracer.'
          : 'I can\'t build this yet - the plan still has '
                '${HumanLanguage.count(blocked.length, 'problem')} that would go into the .pkt '
                '(first: ${blocked.first.message}). Fix that and the build '
                'unlocks.';
      final body = StringBuffer()..writeln(_describeChange(t));
      if (hasLab && delta.isNotEmpty) {
        body
          ..writeln()
          ..writeln('Here\'s what changed: $delta.')
          ..writeln()
          ..writeln('The lab is now ${_labLine(plan)}. $buildLine');
      } else if (hasLab) {
        body
          ..writeln()
          ..writeln(
            'Nothing changed in the plan - it still reads '
            '${_labLine(plan)}. If that was meant to add or alter something, '
            'say it as a request ("add an AAA server with 3 users", "use '
            'OSPF") and I\'ll plan it in.',
          );
      }
      body
        ..writeln()
        ..writeln(
          'To make it stick for future plans, save it as a rule (Memory, or '
          'the "Teach a correction" box) - for example "always use a 4331 '
          'router" or "LANs in 10.20.0.0/24". Saved rules are applied to the '
          'next plan automatically.',
        );
      return AssistantReply(
        _join(opening, body.toString().trimRight()),
        quickReplies: _nextStepsFor(plan, blocked: blocked),
        intent: 'change',
      );
    }
    // REPAIR: "fix the plan", "fix these", "fix it", "solve these findings".
    // This used to be answered by the build branch below - the same plan dump,
    // with the same finding the user had just been told to clear - so saying
    // "fix the plan" in the chat did nothing at all. The repair pass is
    // deterministic and offline, so it can be run here rather than described.
    if (_isFix(t)) {
      return fixPlan(
        plan: plan,
        target: target,
        suggestions: suggestions,
        opening: opening,
        // "fix every finding then build" is one request, not two: the reply
        // must not ask for the click the user already asked for.
        andBuild: asksToBuildAfterRepair(rawText),
      );
    }
    // TWO INTENTS, ONE TURN: "2 routers and 4 switches, what is the best
    // colour for the cable" describes a lab AND asks about something else.
    // Answering only the question throws the brief away; answering only the
    // brief answers something nobody asked. [mixed] marks that this turn
    // carries both, and [briefNote] is the one line that carries the half of
    // it no branch below would otherwise speak. It only ever APPENDS - the
    // answer to the question is still the answer.
    //
    // A WH-question is read anywhere in the sentence, because that is where
    // the second intent actually sits ("..., what is the best ..."), while a
    // bare "..." is only a question when the user wrote a "?".
    final wh = _whWord.hasMatch(t);
    final mixed =
        _deviceCount.hasMatch(t) &&
        (wh || _howtoShaped(t) || rawText.trim().endsWith('?'));
    final briefNote = mixed ? _briefNote(plan, clarifyingQuestions) : '';
    if (concept != null) {
      // PLAN-AWARE: with a lab on the table the generic explainer is
      // followed by the section composed from THIS plan - their routers,
      // their subnets - and the "tell me the lab" tail is dropped, because
      // the lab is known and the commands below are already specific.
      final grounded = _groundedSection(concept, plan, target);
      final arabicConcept = arabic
          ? ArabicKnowledgeRenderer.renderFor(
              topicId: concept,
              understood: t,
              rawText: rawText,
            )
          : null;
      final conceptText = arabic
          ? (arabicConcept ?? '$_arabicLead\n\n${_conceptAnswer(concept)}')
          : _conceptAnswer(concept);
      final ungroundedTail = arabic
          ? '\n\nإذا أخبرتني بتفاصيل الشبكة أو الأجهزة التي تعمل عليها يمكنني تخصيص الأوامر لها مباشرة.'
          : '\n\nIf you tell me the lab you are building '
                'I can tailor the steps to your equipment or simulator if you share '
                'the relevant devices and addressing; no file is required.';
      return AssistantReply(
        _join(
          opening,
          '${_localizedContinuity(plan, t, history, arabic: arabic)}'
          '$conceptText'
          '${grounded == null ? ungroundedTail : '\n\n$grounded'}'
          '${briefNote.isEmpty ? '' : '\n\n$briefNote'}',
        ),
        // Related questions first - they are the natural next tap after an
        // explainer - then the standing plan's own next steps. Every chip
        // routes to a real answer (enforced by test), so a tap never
        // dead-ends.
        quickReplies: [
          ..._conceptFollowUps[concept] ?? const <String>[],
          ..._nextStepsFor(plan, help: true),
        ],
        intent: 'howto',
      );
    }
    // OFFLINE KNOWLEDGE: the answer battery. Concepts, configuration steps,
    // verification and the classic faults - plus real arithmetic for subnet
    // questions - answered deterministically, with no model and no API key.
    // A build request never reaches this table (device counts were already
    // routed to the planner, and build asks return nothing here).
    final knowledge = OfflineKnowledge.answerFor(t);
    if (knowledge != null) {
      // PLAN-AWARE, knowledge path: the corpus entry answers the topic
      // generically; when the text maps to a composable topic and a plan
      // stands, the lab-specific section follows it.
      final grounded = _groundedSection(
        PlanConfigComposer.topicFor(t),
        plan,
        target,
      );
      final hasAddrOrPrefix = RegExp(
        r'\b\d{1,3}(?:\.\d{1,3}){3}\b|/\d{1,2}\b',
      ).hasMatch(t);
      final renderedBody = !arabic
          ? knowledge
          : hasAddrOrPrefix
          ? ArabicKnowledgeRenderer.wrapComputedArabic(knowledge)
          : (ArabicKnowledgeRenderer.renderFor(
                  understood: t,
                  rawText: rawText,
                ) ??
                '$_arabicLead\n\n$knowledge');
      final ungroundedNote = arabic
          ? '\n\nإذا أخبرتني بتفاصيل الشبكة أو الأجهزة التي تعمل عليها يمكنني تخصيص الأوامر لها مباشرة.'
          : '\n\nIf you tell me the lab you are building '
                'I can tailor the steps to your equipment or simulator if you share '
                'the relevant devices and addressing; no file is required.';
      return AssistantReply(
        _join(
          opening,
          '${_localizedContinuity(plan, t, history, arabic: arabic)}$renderedBody'
          '${grounded == null ? ungroundedNote : '\n\n$grounded'}'
          '${briefNote.isEmpty ? '' : '\n\n$briefNote'}',
        ),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // BARE-TOPIC RESCUE: "how do I configure ospf" has no concept hook and
    // no corpus entry, so without a plan it falls to missing coverage - but
    // WITH a plan the composed lab-specific section IS the answer, and a
    // better one than any generic text. Fail-closed both ways: no plan
    // means the normal near-miss reply, and an unsupported topic means
    // null here exactly as before.
    final rescueTopic = PlanConfigComposer.topicFor(t);
    if (rescueTopic != null &&
        plan != null &&
        // The same guard the concept reader applies: a device COUNT in a
        // non-question ("...OSPF area 0, 15 PCs") is a build brief, not a
        // config question - the build answer must keep it. A device count in
        // a QUESTION is the other way round: the question is the ask, and
        // [mixed] lets the composed lab answer it instead of being dropped
        // back to the plan dump.
        (!_deviceCount.hasMatch(t) || _howtoShaped(t) || mixed)) {
      final grounded = _groundedSection(rescueTopic, plan, target);
      if (grounded != null) {
        return AssistantReply(
          _join(
            opening,
            '${arabic ? '$_arabicLead\n\n' : ''}'
            '${_localizedContinuity(plan, t, history, arabic: arabic)}$grounded'
            '${briefNote.isEmpty ? '' : '\n\n$briefNote'}',
          ),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
    }
    if (plan != null &&
        plan.nodes.isNotEmpty &&
        _contextualLabFollowUp.hasMatch(t)) {
      final blocking = _blocking(plan, target);
      if (blocking.isNotEmpty) {
        return explainPlanRepair(plan: plan, target: target);
      }
      return AssistantReply(
        'Your current lab has ${_labLine(plan)} and no blocking issues.\n\n'
        'You can ask me to "build the .pkt", explain any device '
        '(e.g. "explain ${plan.nodes.first.name}"), or adjust the design '
        '(e.g. "use OSPF" or "add a DHCP server").',
        quickReplies: _nextStepsFor(plan),
        intent: 'build',
      );
    }
    if (NetworkingHelpReader.matches(t)) {
      // A DEVICE OF THE STANDING PLAN, ASKED ABOUT BY NAME: the plan itself
      // is the whole answer - type, addresses, cables, roles, and the
      // read-only commands that show the same facts on the real device.
      final askedDevice = plan == null || plan.nodes.isEmpty
          ? null
          : PlanDeviceExplainer.namedDevice(t, plan);
      if (askedDevice != null) {
        return AssistantReply(
          _join(opening, PlanDeviceExplainer.explain(plan!, askedDevice)),
          quickReplies: _nextStepsFor(plan, help: true),
          intent: 'howto',
        );
      }
      // Anything else uncovered is answered by [_uncovered]: the entry the
      // question names, the method for a fault, or the nearest ground.
      return _withLabLine(
        _missingReply(
          t,
          rawText: rawText,
          arabic: arabic,
          opening: opening,
          plan: plan,
          semanticHits: semanticHits,
        ),
        plan,
        arabic: arabic,
      );
    }
    // A FAULT REPORT IS NEVER ANSWERED WITH THE LAB. "pc3 suddenly lost
    // connection" with a plan on the table used to come back as the build
    // answer: a statement is not question-shaped, so the standing plan took
    // the turn. The report is answered, with a plan or without one.
    if (FaultReport.isReport('$rawText\n$t')) {
      final resolved = _uncovered(
        rawText: rawText,
        t: t,
        plan: plan,
        opening: opening,
        arabic: arabic,
        semanticHits: semanticHits,
      );
      if (resolved != null) return resolved;
    }
    // NOT COVERED: a real question this material does not know. Say exactly
    // that - a guess dressed as fact is worse than an honest gap - but first
    // offer the ground that IS covered and sits nearest to the question.
    // (A short opener still gets the "tell me what you want" reply below.)
    if (_openQuestion(
      t,
      words.length,
      hasPlan: plan != null && plan.nodes.isNotEmpty,
    )) {
      final gap = _missingReply(
        t,
        rawText: rawText,
        arabic: arabic,
        opening: opening,
        plan: plan,
        semanticHits: semanticHits,
      );
      // The turn asked something AND described a lab: the gap answer is the
      // answer, but the lab it also wrote must not be dropped on the floor.
      if (briefNote.isEmpty) return gap;
      return AssistantReply(
        _join(gap.text, briefNote),
        questions: gap.questions,
        quickReplies: gap.quickReplies,
        intent: gap.intent,
      );
    }
    // The standing plan is described only when this turn is actually about
    // it: a new/changed brief, a change, or wording that points at the lab.
    // Without this guard every unmatched message - "can you make coffee?",
    // "do you sleep?", "sing me a song" - echoed the standing lab back as if
    // the user had just asked for it, and the reply offered a Build button
    // for a network nobody mentioned.
    final shaped = NetworkIntent.classifyBrief(originalText);
    final planChanged =
        plan != null &&
        (previousPlan == null || plan.revision != previousPlan.revision);
    final briefAsk =
        shaped == 'build' ||
        shaped == 'addition' ||
        (shaped == 'change' && _deviceWords.hasMatch(t));
    if (plan != null &&
        plan.nodes.isNotEmpty &&
        !_faultSymptom.hasMatch(t) &&
        (planChanged ||
            briefAsk ||
            _isChange(t) ||
            _planReference.hasMatch(t))) {
      // ASK BEFORE PLAN: the brief has critical gaps and the chat supplied
      // the questions to ask. The plan-shaped parse still stands (so the
      // conversation keeps its context), but the answer asks instead of
      // dumping a plan with a build button - the user said they want a
      // network, not that they want THIS network yet.
      if (clarifyingQuestions.isNotEmpty) {
        return _clarifyReply(clarifyingQuestions, opening, arabic, plan: plan);
      }
      // TWO ASKS, ONE ANSWER, NEITHER ANSWERED: a counted WH-question whose
      // topic has no offline coverage used to fall through to the plan dump,
      // so the reply described the lab and never said a thing about what was
      // asked. Answer the gap honestly and then name the brief, instead of
      // putting a Build button under a question.
      //
      // A yes/no turn ("2 routers and 4 switches, is that enough?") stays on
      // the build path deliberately: there the plan IS the answer, and
      // trading it for "not in my offline material" would answer worse.
      if (mixed && wh) {
        final gap = _missingReply(
          t,
          rawText: rawText,
          arabic: arabic,
          opening: opening,
          semanticHits: semanticHits,
        );
        final chips = <String>[
          ...gap.quickReplies,
          ..._nextStepsFor(plan, blocked: _blocking(plan, target)),
        ];
        return AssistantReply(
          _join(gap.text, briefNote),
          questions: gap.questions,
          quickReplies: [
            ...{for (final c in chips) c},
          ],
          intent: gap.intent,
        );
      }
      return AssistantReply(
        _buildAnswer(
          plan,
          suggestions,
          // The first turn has no stored history to read the ask from; the
          // message itself is then the ask, so a capability named in it is
          // still reported as unsupported.
          originalAsk.isEmpty ? rawText : originalAsk,
          target: target,
          opening: opening,
          previousPlan: previousPlan,
          seed: seed,
          tone: tone,
          concise: concise,
        ),
        // The quick replies are the same gate the card uses: offering "Build
        // the .pkt" for a plan the card is going to refuse is the reported
        // "press build, it says it did not build" dead end.
        quickReplies: _nextStepsFor(
          plan,
          building: true,
          blocked: _blocking(plan, target),
        ),
        intent: 'build',
      );
    }
    // Last stop for a message with networking in it that no reader matched:
    // a question, a fault or a statement about the network gets the entry it
    // names, the method, or the nearest ground - never the plan prompt. A
    // message shaped like a brief is still a brief, and keeps asking for one.
    if (!const {'build', 'change', 'addition'}.contains(shaped) &&
        !_isChange(t)) {
      final uncovered = _uncovered(
        rawText: rawText,
        t: t,
        plan: plan,
        opening: opening,
        arabic: arabic,
        semanticHits: semanticHits,
      );
      if (uncovered != null) {
        return _withLabLine(uncovered, plan, arabic: arabic);
      }
    }
    return AssistantReply(
      _join(
        opening,
        arabic
            ? _vagueAnswerAr
            : _vagueAnswer(originalAsk, tone: tone, concise: concise),
      ),
      questions: _vagueQuestions,
      quickReplies: _exampleReplies,
      intent: 'vague',
    );
  }

  // Public entry points kept on the class; their implementations live in the
  // part files so this file stays the API surface, not the whole brain.

  static AssistantReply explainPlanRepair({
    required NetworkIntent? plan,
    required String target,
    List<String> pendingQuestionIds = const [],
  }) => _oaExplainPlanRepair(
    plan: plan,
    target: target,
    pendingQuestionIds: pendingQuestionIds,
  );

  static AssistantReply fixPlan({
    required NetworkIntent? plan,
    required String target,
    List<String> suggestions = const [],
    String opening = '',
    bool andBuild = false,
    Set<String>? only,
  }) => _oaFixPlan(
    plan: plan,
    target: target,
    suggestions: suggestions,
    opening: opening,
    andBuild: andBuild,
    only: only,
  );

  static bool looksLikeRepairRequest(String text) =>
      _oaLooksLikeRepairRequest(text);

  static bool asksHowToFixPlan(String text) => _oaAsksHowToFixPlan(text);

  static bool asksToBuildAfterRepair(String text) =>
      _oaAsksToBuildAfterRepair(text);

  static List<ValidationIssue> blockingFindings(
    NetworkIntent plan, {
    String target = 'packet-tracer',
  }) => _oaBlockingFindings(plan, target: target);
}
