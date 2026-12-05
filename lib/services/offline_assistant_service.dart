import '../models/chat_message.dart';
import '../models/environment_profile.dart';
import '../models/network_intent.dart';
import '../models/request_interpretation.dart';
import 'adapters/packet_tracer_adapter.dart';
import 'advisor_service.dart';
import 'assistant_voice.dart';
import 'casual_english.dart';
import 'chat_capabilities.dart';
import 'clarification_service.dart';
import 'concept_knowledge.dart';
import 'conversation_memory.dart';
import 'diagnosis_case.dart';
import 'diagnostic_playbooks.dart';
import 'dialogue_followup.dart';
import 'domain_vocabulary.dart';
import 'english_networking_help.dart';
import 'fault_report.dart';
import 'human_language.dart';
import 'knowledge_index.dart';
import 'learned_answers_service.dart';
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
import 'plan_config_composer.dart';
import 'plan_repair_service.dart';
import 'pkt/cli_output_diagnostics.dart';
import 'request_understanding/normalizer.dart';
import 'scope_gate.dart';
import 'semantic_intent_normalizer.dart';
import 'topology_reasoner.dart';
import 'troubleshoot_flows.dart';
import 'validator_service.dart';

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

  const AssistantReply(
    this.text, {
    this.questions = const [],
    this.quickReplies = const [],
    this.intent = 'build',
    this.repairedPlan,
    this.flowState,
    this.repairedFixes = const [],
    this.advice,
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
    final asks = ConversationMemory.userAsks(history);
    final originalAsk = asks.isEmpty ? '' : asks.first;
    final semanticNorm = SemanticIntentNormalizer.normalize(
      normalized,
      keepQuestionMark: true,
    );
    var t = (semanticNorm.isEmpty ? normalized : semanticNorm)
        .trim()
        .toLowerCase();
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

    if (t.isEmpty) {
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
    if (_isGreeting(t)) {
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
                    'Hi! I\'m the NetBuilder assistant, running offline - no '
                        'API key needed, and nothing you type leaves this '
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
    if (_isBye(t)) {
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
    if (!arabic &&
        EnglishNetworkingHelp.applies(originalText) &&
        (activeFlow == null || activeFlow.isEmpty) &&
        clarifyingQuestions.isEmpty) {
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
    if (_isAck(t)) {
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
    if (!arabic && (activeFlow == null || activeFlow.isEmpty)) {
      final resumed = _resumeLastAnswer(
        originalText,
        history: history,
        plan: plan,
        target: target,
      );
      if (resumed != null) return resumed;
    }
    final englishFlowActive =
        !arabic && activeFlow != null && activeFlow.isNotEmpty;
    if (!englishFlowActive && (_isYes(t) || _isYesAr(t))) {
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
    if (!englishFlowActive && (_isNo(t) || _isNoAr(t))) {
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
    final identity = _identityKind(t);
    if (identity != null) {
      return AssistantReply(
        _join(
          opening,
          arabic
              ? _identityAnswerAr(identity, seed)
              : _identityAnswer(identity, seed, tone: tone),
        ),
        quickReplies: _identityReplies,
        intent: 'identity',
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
    final cliDiag = CliOutputDiagnostics.analyze(rawText);
    final flowId = !arabic && cliDiag != null
        ? null
        : TroubleshootFlows.matchStart(t);
    if (flowId != null) {
      final turn = TroubleshootFlows.open(flowId)!;
      return AssistantReply(
        _join(opening, turn.prompt),
        quickReplies: [for (final o in turn.options) o.label],
        intent: 'troubleshoot',
        flowState: turn.state,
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
    if (cliDiag != null) {
      return AssistantReply(
        _join(opening, cliDiag.text),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // A PASTED SYSLOG LINE: the normalizer strips the "%" and the ":" that
    // make a line a syslog line, so the raw text is read here. Without this,
    // "%LINEPROTO-5-UPDOWN: ..." reached the retrieval index as ordinary
    // words and came back as "closest to what you asked".
    final syslog = arabic ? null : NetworkingTriage.syslog(originalText);
    if (syslog != null) {
      return AssistantReply(
        _join(opening, syslog.text),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    final firstCheck = arabic
        ? null
        : EnglishNetworkingHelp.firstCheck(originalText);
    if (firstCheck != null) return AssistantReply(firstCheck, intent: 'howto');
    final intellect = NetworkingIntellect.answer(t);
    if (intellect != null) {
      return AssistantReply(
        _join(opening, intellect.text),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: intellect.intent,
      );
    }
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
          '${_continuity(plan, t, history)}${advice.toText(seed: seed, tone: tone, concise: concise)}',
        ),
        questions: advice.questions,
        quickReplies: advice.quickReplies.isNotEmpty
            ? advice.quickReplies
            : _nextStepsFor(plan),
        intent: 'advice',
        advice: advice,
      );
    }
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
      return AssistantReply(
        _join(
          opening,
          '${arabic ? '$_arabicLead\n\n' : ''}${_continuity(plan, t, history)}'
          '${_conceptAnswer(concept)}'
          '${grounded == null ? '\n\nIf you tell me the lab you are building '
                    'I can tailor the steps to your equipment or simulator if you share '
                    'the relevant devices and addressing; no file is required.' : '\n\n$grounded'}'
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
      return AssistantReply(
        _join(
          opening,
          '${arabic ? '$_arabicLead\n\n' : ''}${_continuity(plan, t, history)}$knowledge'
          '${grounded == null ? '\n\nIf you tell me the lab you are building '
                    'I can tailor the steps to your equipment or simulator if you share '
                    'the relevant devices and addressing; no file is required.' : '\n\n$grounded'}'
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
            '${_continuity(plan, t, history)}$grounded'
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
        ),
        plan,
      );
    }
    // A FAULT REPORT IS NEVER ANSWERED WITH THE LAB. "pc3 suddenly lost
    // connection" with a plan on the table used to come back as the build
    // answer: a statement is not question-shaped, so the standing plan took
    // the turn. The report is answered, with a plan or without one.
    if (!arabic && FaultReport.isReport('$rawText\n$t')) {
      final resolved = _uncovered(
        rawText: rawText,
        t: t,
        plan: plan,
        opening: opening,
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
    if (plan != null && plan.nodes.isNotEmpty) {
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
    final shaped = NetworkIntent.classifyBrief(originalText);
    if (!arabic &&
        !const {'build', 'change', 'addition'}.contains(shaped) &&
        !_isChange(t)) {
      final uncovered = _uncovered(
        rawText: rawText,
        t: t,
        plan: plan,
        opening: opening,
      );
      if (uncovered != null) return _withLabLine(uncovered, plan);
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

  // --- conversational moves -----------------------------------------------

  /// The half of a two-intent turn that no answer branch speaks: the lab
  /// the user described while asking their question.
  ///
  /// Two states, two different things to say. A brief that is still missing
  /// critical scale is not a lab yet, so the note carries the questions and
  /// says it is not planned; a brief that is ready says so and names the
  /// words that build it. Either way it is ONE line at the end of a real
  /// answer - the question stays the point of the reply.
  ///
  /// The lab is named with [_labLine], the same rendering the ack, change and
  /// "nothing changed" replies use, so a lab reads one way wherever the chat
  /// mentions it.
  static String _briefNote(
    NetworkIntent? plan,
    List<ClarificationQuestion> clarifying,
  ) {
    if (plan == null || plan.nodes.isEmpty) return '';
    final described = _labLine(plan);
    if (described.isEmpty) return '';
    if (clarifying.isNotEmpty) {
      final asks = [
        for (final q in clarifying)
          if (q.question.trim().isNotEmpty) q.question.trim(),
      ];
      return asks.isEmpty
          ? 'You\'re also describing a lab with $described. It\'s not '
                'planned yet - tell me the rest and I\'ll plan it.'
          : 'You are also describing a lab with $described, which I have not '
                'planned yet: ${asks.join(' ')}';
    }
    return 'You are also describing a lab with $described - say "build the '
        '.pkt" and I\'ll compile it offline.';
  }

  /// The ask-before-plan reply: the questions, the way out ("just build
  /// it"), and quick replies that are the answers themselves. The plan
  /// already parsed - it just is not being committed in this reply.
  static AssistantReply _clarifyReply(
    List<ClarificationQuestion> questions,
    String opening,
    bool arabic, {
    NetworkIntent? plan,
  }) {
    final localized = [
      for (final question in questions)
        ClarificationService.localize(question, arabic: arabic),
    ];
    final b = StringBuffer();
    if (opening.isNotEmpty) b.writeln('$opening\n\n');
    if (plan != null && plan.nodes.isNotEmpty) {
      final description = _naturalizeLastComma(_labLine(plan));
      b
        ..writeln(
          arabic
              ? 'سجّلت الأجهزة المذكورة: $description.'
              : 'I have noted $description.',
        )
        ..writeln();
    }
    b
      ..writeln(
        arabic
            ? 'أحتاج توضيحاً قبل تثبيت الخطة.'
            : questions.length == 1
            ? '**One quick thing before I plan this:**'
            : '**Two quick things before I plan this:**',
      )
      ..writeln();
    for (var i = 0; i < questions.length; i++) {
      b.writeln('${i + 1}. ${localized[i].question}');
    }
    b
      ..writeln()
      ..writeln(
        arabic
            ? 'أجب عن المطلوب؛ لم أغيّر الشبكة أو أبنِ ملفاً.'
            : 'Tap an answer, or say "just build it" and I\'ll use safe '
                  'defaults for what is still open. Nothing is compiled until you '
                  'say so.',
      );
    return AssistantReply(
      b.toString().trim(),
      // Chip order serves the composer's 4-chip cap: the FIRST question's
      // answers, then the way out, then the rest. The second question is
      // fully readable in the text and becomes the next turn's chips once
      // the first is answered - the ack loop carries the conversation.
      quickReplies: [
        if (localized.isNotEmpty) ...localized.first.quickReplies,
        if (!arabic) 'Just build it with defaults',
        for (final q in localized.skip(1)) ...q.quickReplies,
      ],
      intent: 'clarify',
    );
  }

  static String _naturalizeLastComma(String value) {
    final separator = value.lastIndexOf(', ');
    if (separator < 0) return value;
    final tail = value.substring(separator + 2);
    if (RegExp(r'^and\b', caseSensitive: false).hasMatch(tail.trimLeft())) {
      return '${value.substring(0, separator)} $tail';
    }
    return '${value.substring(0, separator)} and $tail';
  }

  /// Openers that are answered rather than planned - a full plan dump in reply
  /// to "thanks" is how a conversation turns into a form.
  static const List<String> _exampleReplies = [
    '2 routers, 1 switch and 4 PCs with OSPF',
    'A small office with guest wifi and port security',
    'Connect two routers over a serial WAN',
  ];

  static final RegExp _ackPattern = RegExp(
    r'^(thanks|thank you|thx|ty|ok|okay|k|cool|nice|great|perfect|got it|'
    r'understood|sounds good|good|alright|awesome|will do|that works|'
    r'works for me|that.s fine|good job|lovely|done|'
    r'شكرا|شكرًا|شكراً|تسلم|تمام|طيب|ماشي|اوكي|أوكي|حسنا|حسناً|أوك|اوك|'
    r'يعطيك العافية)[.!؟]*$',
  );

  static bool _isAck(String t) => _ackPattern.hasMatch(t);

  /// "yes, do that", "yeah go ahead", "sure, build it" - agreement with an
  /// offer, which people rarely type as a bare "yes". The Arabic bare forms
  /// (نعم, أيوه, ايوة) ride along: an Arabic "yes" used to fall through to
  /// the vague reply, so the confirm branch it was meant to reach never
  /// fired.
  static final RegExp _yesPattern = RegExp(
    r'^(yes|yeah|yep|yup|sure|do it|go ahead|go on|please do|please|of '
    r'course|correct|right|y|ok|okay|alright|absolutely|definitely|'
    r'(yes|yeah|sure|ok|okay)[,!.]?\s+(please\s+)?(do|go|build|make|create|'
    r'run|start|apply|edit|write|save)\b.*|'
    r'(go ahead|do it|build it|make it|run it|try it|please do|sounds good)'
    r'[.!]*$)',
  );

  static bool _isYes(String t) => _yesPattern.hasMatch(t);

  /// The bare Arabic agreements: نعم (yes) and the dialectal أيوه/ايوة/
  /// أي والله spellings. Checked as whole words anchored to the turn, the
  /// same way the English forms are, so a longer sentence is never eaten.
  static final RegExp _arabicYesPattern = RegExp(
    r'^[.!؟?]*(نعم|انعم|ايوه|أيوه|ايوة|أيوة|اي والله|أي والله|اجل|إجل)[.!؟?]*$',
  );

  static bool _isYesAr(String t) => _arabicYesPattern.hasMatch(t);

  static final RegExp _noPattern = RegExp(
    r'^(no|nope|nah|not now|later|stop|dont|do not|no thanks|not yet|n)[.!]*$',
  );

  static bool _isNo(String t) => _noPattern.hasMatch(t);

  /// The bare Arabic refusals: لا / لأ / لاء (no). "لا شكراً" (no thanks)
  /// and longer phrases stay outside - this only owns the bare word, the
  /// way the English pattern does.
  static final RegExp _arabicNoPattern = RegExp(
    r'^[.!؟?]*(لا|لأ|لاء|مش دلوقتي|ليس الان)[.!؟?]*$',
  );

  static bool _isNoAr(String t) => _arabicNoPattern.hasMatch(t);

  /// The findings that would be baked into the file, computed with the same
  /// validator call and the same target the build card uses, so this service
  /// and the card can never disagree about whether a plan is buildable.
  static List<ValidationIssue> _blocking(NetworkIntent plan, String target) {
    try {
      return ValidatorService.validate(
        plan,
        target: target,
      ).where((i) => i.blocks).toList();
    } catch (_) {
      return const [];
    }
  }

  /// What a tap could say next. Only things the offline path can act on, so a
  /// tap never dead-ends.  A plan with findings that block the build does not
  /// offer the build: the chip would only lead back to a refusal.
  static List<String> _nextStepsFor(
    NetworkIntent? plan, {
    bool building = false,
    List<ValidationIssue> blocked = const [],
    bool help = false,
  }) {
    if (plan == null || plan.nodes.isEmpty) return const [];
    return [
      if (!help && blocked.isEmpty) 'Build the .pkt',
      'Show me the build instructions',
      if (!help && plan.routing != 'ospf') 'Use OSPF for routing',
      if (!help && plan.routing == 'ospf') 'Use static routing instead',
    ];
  }

  static String _ackAnswer(NetworkIntent? plan, int seed, {String tone = ''}) {
    if (plan != null && plan.nodes.isNotEmpty) {
      return _pickTone(
        tone,
        [
          'Any time. Your lab is still here - ${_labLine(plan)}. Tell me what '
              'to change, or say "build the .pkt" and I\'ll compile it '
              'offline.',
          'No problem. ${_labLine(plan)} is still the plan I\'m holding, so '
              'we can pick up exactly there.',
        ],
        seed,
        casual: [
          'Any time! ${_labLine(plan)} is still sitting right here - say the '
              'word and I\'ll change it or build the .pkt.',
          'You got it. Still holding ${_labLine(plan)} for you - where were '
              'we?',
        ],
        formal: [
          'You are welcome. The lab stands as planned: ${_labLine(plan)}. '
              'State any adjustment, or request the .pkt build.',
          'With pleasure. ${_labLine(plan)} remains the current plan; we '
              'may continue from there.',
        ],
      );
    }
    return _pickTone(
      tone,
      const [
        'Any time. Whenever you\'re ready, describe the lab you want - for '
            'example "2 routers, 1 switch and 4 PCs with OSPF" - or ask me a '
            'networking question.',
        'Any time. Tell me the lab to build, or ask me about a technology, '
            'and I\'ll take it from there.',
      ],
      seed,
      casual: const [
        'Any time! Whenever you\'re ready - describe the lab ("2 routers, 1 '
            'switch and 4 PCs with OSPF") or just ask me something.',
        'No worries. Say what you want built, or throw me a networking '
            'question - I\'ve got it from there.',
      ],
      formal: const [
        'You are welcome. Whenever you are ready, describe the lab you want '
            '- for example "2 routers, 1 switch and 4 PCs with OSPF" - or '
            'ask a networking question.',
        'With pleasure. Name the lab to build, or the technology to ask '
            'about, and I will answer.',
      ],
    );
  }

  /// The Arabic companion of [_ackAnswer]: the conversation stays continuous
  /// in the user's language.
  static String _ackAnswerAr(NetworkIntent? plan, int seed) {
    if (plan != null && plan.nodes.isNotEmpty) {
      return _pick([
        'على الرحب والسعة. الشبكة لا تزال محفوظة: ${_labLine(plan)}. '
            'قل لي ما تريد تغييره أو "build the .pkt" لأبني الملف دون اتصال.',
        'لا مشكلة. ${_labLine(plan)} لا تزال الخطة الحالية - نكمل من حيث '
            'توقفنا.',
      ], seed);
    }
    return _pick(const [
      'على الرحب والسعة. عندما تجهز، صِف الشبكة التي تريدها أو اسألني عن أي '
          'تقنية.',
      'على الرحب والسعة. أخبرني ماذا نبني، أو اسألني عن الشبكات، ونكمل من '
          'هناك.',
    ], seed);
  }

  /// The Arabic companion of [_confirmAnswer]: the same gates (a blocked
  /// plan never advertises the build button) in the user's language, with
  /// the technical content - findings, device names, the .pkt phrase -
  /// kept in English because that is what the app and the file speak.
  static String _confirmAnswerAr(NetworkIntent? plan, int seed, String target) {
    if (plan == null || plan.nodes.isEmpty) {
      return 'ممتاز - ماذا تريد أن أبني؟ مثلاً "2 routers, 1 switch and 4 '
          'PCs with OSPF"، أو "شبكة مكتب صغيرة مع واي فاي للضيوف".';
    }
    final b = StringBuffer()..writeln('لنمضِ بهذه الخطة: ${_labLine(plan)}.');
    final blocked = _blocking(plan, target);
    if (blocked.isNotEmpty) {
      // Arabic plural rules differ from English: one problem is "مشكلة
      // واحدة", 3-10 take the plural "مشاكل", and 11+ take the singular
      // with the number - HumanLanguage.count only knows English plurals,
      // so the count is worded here.
      final count = blocked.length == 1
          ? 'مشكلة واحدة'
          : '${blocked.length} ${blocked.length <= 10 ? 'مشاكل' : 'مشكلة'}';
      b
        ..writeln()
        ..writeln(
          'لا أستطيع البناء بعد: $count ستُكتب في ملف .pkt، لذا أوقفت زر '
          'البناء.',
        )
        ..writeln()
        ..writeln('أصلح هذه أولاً:');
      for (final issue in blocked.take(6)) {
        b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
      }
      if (blocked.length > 6) {
        b.writeln('- ...و${blocked.length - 6} غيرها.');
      }
      b
        ..writeln()
        ..writeln(
          'قل لي بما يجب تغييره أو عدّل الخطة في مستعرض الشبكة، وسأعيد '
          'التخطيط - كله دون مفتاح API.',
        );
      return b.toString().trimRight();
    }
    b
      ..writeln()
      ..writeln(
        'اضغط "Build the .pkt" بالأسفل وسأبني الملف على هذا الجهاز - دون '
        'Packet Tracer ودون مفتاح API.',
      );
    return b.toString().trimRight();
  }

  /// The Arabic companion of [_denyAnswer].
  static String _denyAnswerAr(NetworkIntent? plan) {
    final lab = plan == null || plan.nodes.isEmpty
        ? ''
        : ' ما زلت أحتفظ بهذه الخطة: ${_labLine(plan)}.';
    return 'حسناً - لم يتغير شيء.$lab قل لي بما تريد التعديل: مثلاً "استخدم '
        'OSPF بدلاً من static" أو "اجعلها 2 routers و20 PCs".';
  }

  static String _confirmAnswer(
    NetworkIntent? plan,
    List<String> suggestions, [
    List<ValidationIssue> blocked = const [],
    int seed = 0,
    String tone = '',
  ]) {
    if (plan == null || plan.nodes.isEmpty) {
      return _pickTone(
        tone,
        const [
          'Great - what should I build? For example "2 routers, 1 switch and '
              '4 PCs with OSPF", or "a small office with guest wifi".',
          'Okay. Describe the lab - counts and a routing choice is all I '
              'need, like "2 routers, 1 switch and 4 PCs with OSPF".',
        ],
        seed,
        casual: const [
          'Awesome - so what are we building? "2 routers, 1 switch and 4 PCs '
              'with OSPF", or "a small office with guest wifi" - your call.',
          'Alright! Describe the lab and I\'m on it - counts and a routing '
              'choice is all I need.',
        ],
        formal: const [
          'Very well. What should be built? For example "2 routers, 1 switch '
              'and 4 PCs with OSPF", or "a small office with guest wifi".',
          'Understood. Describe the lab - the device counts and a routing '
              'choice are all that is required.',
        ],
      );
    }
    final b = StringBuffer()..writeln('Let\'s go with ${_labLine(plan)}.');
    // A confirmation must not advertise a build the card is going to refuse:
    // "press Build" followed by "I did not build: 2 findings" is the dead end
    // that was reported. Say what is in the way and how to clear it instead.
    if (blocked.isNotEmpty) {
      b
        ..writeln()
        ..writeln(
          'I can\'t build this yet: ${HumanLanguage.count(blocked.length, 'problem')} '
          'would end up in the .pkt, so I held back the build button.',
        )
        ..writeln()
        ..writeln('Fix these first:');
      for (final issue in blocked.take(6)) {
        b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
      }
      if (blocked.length > 6) {
        b.writeln('- ...and ${blocked.length - 6} more.');
      }
      b
        ..writeln()
        ..writeln(
          _pickTone(
            tone,
            const [
              'Tell me what to change, or edit the plan in the network '
                  'inspector, and I\'ll re-plan it. You don\'t need an API '
                  'key for any of it.',
              'Fix one and I\'ll re-check - here in the chat or in the '
                  'network inspector, whichever you prefer.',
            ],
            seed,
            casual: const [
              'Fix one and I\'ll re-check it right away - here or in the '
                  'network inspector, whatever\'s easier.',
              'Sort any of those out and I\'ll take another look - your call '
                  'how.',
            ],
            formal: const [
              'Resolve any finding and I will re-check the plan - here or in '
                  'the network inspector. No API key is required.',
              'Correct one item and I will re-validate; the network '
                  'inspector offers the same edits.',
            ],
          ),
        );
      return b.toString().trimRight();
    }
    b
      ..writeln()
      ..writeln(
        '${_pickTone(tone, const ['Press "Build the .pkt" below and I\'ll compile it offline - no '
            'Packet Tracer and no API key.', '"Build the .pkt" below writes the file on this device - no '
            'Packet Tracer and no API key.'], seed, casual: const ['Hit "Build the .pkt" below and I\'ll write the file right here '
            '- no Packet Tracer, no key.', '"Build the .pkt" below does the whole thing on this device - '
            'just say when.'], formal: const ['Press "Build the .pkt" below to compile the file offline - '
            'neither Packet Tracer nor an API key is required.', 'The "Build the .pkt" button below compiles the file on this '
            'device when you are ready.'])}${suggestions.isEmpty ? '' : ' One thing worth '
                  'fixing first: ${suggestions.first}'}',
      );
    return b.toString().trimRight();
  }

  static String _denyAnswer(
    NetworkIntent? plan, [
    int seed = 0,
    String tone = '',
  ]) {
    final lab = plan == null || plan.nodes.isEmpty
        ? ''
        : ' I still have ${_labLine(plan)}.';
    final openers = _pickTone(
      tone,
      const [
        'Understood - nothing changes.',
        "Okay - I've left the lab exactly as it was.",
        'Fine - nothing moves until you say so.',
      ],
      seed,
      casual: const [
        "Got it - nothing's moved.",
        'Cool - leaving it exactly as it is.',
        'Sure - hands off until you say otherwise.',
      ],
      formal: const [
        'Understood. The plan remains unchanged.',
        'Very well - no change has been made.',
        'As you wish; the plan stands.',
      ],
    );
    return '$openers$lab Tell me what to adjust: for example '
        '"use OSPF instead of static" or "make it 2 routers and 20 PCs".';
  }

  /// Explain the blockers on the plan without changing it. This is used by
  /// the build card's "What should I change?" button and by equivalent
  /// questions typed into chat.
  static AssistantReply explainPlanRepair({
    required NetworkIntent? plan,
    required String target,
    List<String> pendingQuestionIds = const [],
  }) {
    if (plan == null || plan.nodes.isEmpty) {
      return const AssistantReply(
        'There\'s no plan to check yet.',
        intent: 'fix',
      );
    }
    final blocking = _blocking(plan, target);
    if (blocking.isEmpty) {
      if (pendingQuestionIds.isNotEmpty) {
        final questions = <ClarificationQuestion>[
          for (final id in pendingQuestionIds)
            ?ClarificationService.questionById(id),
        ];
        final prompts = questions.isEmpty
            ? 'the pending design question(s)'
            : questions.map((q) => '"${q.question}"').join(' ');
        final quickReplies = <String>[
          'Just build it with defaults',
          for (final q in questions) ...q.quickReplies,
        ].take(5).toList();
        return AssistantReply(
          'Nothing structural blocks this plan, but the Build card is waiting '
          'for your answer to $prompts.\n\n'
          'Reply with your choice (or say "just build it with defaults") to '
          'unlock the Build button.',
          quickReplies: quickReplies,
          intent: 'clarify',
        );
      }
      return AssistantReply(
        'Nothing in this plan blocks the build. If an older build card is '
        'still disabled, it belongs to an earlier plan version; ask me to '
        'build the current plan for a fresh card.',
        intent: 'fix',
      );
    }

    final repair = PlanRepairService.repair(plan, target: target);
    final overLimit =
        ValidatorService.isPacketTracerTarget(target) &&
        plan.nodes.length > ValidatorService.packetTracerMaxDevices;
    final b = StringBuffer();
    if (overLimit) {
      b
        ..writeln(
          'This plan has ${plan.nodes.length} devices, but this app’s '
          'Packet Tracer builder is limited to '
          '${ValidatorService.packetTracerMaxDevices}. It is '
          '${plan.nodes.length - ValidatorService.packetTracerMaxDevices} '
          'over the limit, so cable or IP repairs cannot make it buildable.',
        )
        ..writeln(
          'I won\'t remove or replace devices without your choice. Tell me '
          'the intended total and counts by device type, and which unsupported '
          'models to replace or remove.',
        );
    } else if (repair.changes.isNotEmpty) {
      b
        ..writeln(
          'I can safely fix ${HumanLanguage.count(repair.changes.length, 'issue')} '
          'without changing the requested device types. Say "fix the plan" '
          'to apply them.',
        )
        ..writeln()
        ..writeln('The rest need a decision from you:');
    } else {
      b.writeln(
        'I can\'t fix these automatically - each one needs a choice from you:',
      );
    }
    b.writeln();
    for (final issue in blocking.take(5)) {
      b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
    }
    if (blocking.length > 5) {
      b.writeln('- ...and ${blocking.length - 5} more.');
    }
    final remedy = _remedyFor(blocking, plan: plan);
    if (remedy.isNotEmpty) {
      b
        ..writeln()
        ..writeln(remedy);
    }
    return AssistantReply(
      b.toString().trimRight(),
      // Oversized plans may still have a safe local credential repair. Keep
      // the action available when the repair pass found one; applying it does
      // not pretend to clear the independent size/model blockers.
      quickReplies: repair.changes.isNotEmpty
          ? const ['Fix the plan']
          : const [],
      intent: 'fix',
    );
  }

  /// The answer to a repair request: run the deterministic repair pass over
  /// the standing plan, say exactly what changed, and - when the pass could
  /// not clear everything by itself - say which findings are left and that
  /// they need a decision from the user.
  ///
  /// Public because the chat runs this same path BEFORE it consults a model,
  /// so "fix the plan" behaves identically with and without a key.
  static AssistantReply fixPlan({
    required NetworkIntent? plan,
    required String target,
    List<String> suggestions = const [],
    String opening = '',

    /// The user asked for the build in the same message ("...then build").
    /// The wording then promises what happens next instead of asking for the
    /// click that was already given.
    bool andBuild = false,

    /// When named, the repair runs ONLY the passes for these fix kinds: the
    /// per-finding "Apply this fix" cards each promise one change, and a
    /// single-kind tap must not drag every other repair along with it.
    Set<String>? only,
  }) {
    if (plan == null || plan.nodes.isEmpty) {
      return AssistantReply(
        _join(
          opening,
          'There\'s no plan to fix yet. Describe the lab - for example '
          '"2 routers, 2 switches and 15 PCs with OSPF" - and I\'ll plan it '
          'and clear any finding that comes up.',
        ),
        quickReplies: _exampleReplies,
        intent: 'fix',
      );
    }
    final blocking = _blocking(plan, target);
    if (blocking.isEmpty) {
      // The plan is clean, so the only thing that can still be wrong is the
      // CARD: it was written for an earlier revision of this same network
      // (a build card whose button says "Fix the plan first" for a plan with
      // nothing wrong with it). The fresh card on this reply is what replaces
      // it, so say that instead of pretending to repair something.
      final b = StringBuffer()
        ..writeln(
          'This plan is clean - the checks found nothing that would end up '
          'in the .pkt (${_labLine(plan)}).',
        )
        ..writeln()
        ..writeln(
          andBuild
              ? 'Nothing to repair, so I\'m compiling it as it stands: the '
                    '.pkt is written offline, with no Packet Tracer and no API '
                    'key.'
              : 'If you pressed Build on an older card, that card was written '
                    'for an earlier version of this network. The card on this '
                    'reply matches the plan you can see now, so it builds that.',
        );
      if (suggestions.isNotEmpty) {
        b
          ..writeln()
          ..writeln('Worth knowing:')
          ..writeln('- ${suggestions.first}');
      }
      return AssistantReply(
        _join(opening, b.toString().trimRight()),
        quickReplies: _nextStepsFor(plan),
        intent: 'fix',
        repairedPlan: plan,
      );
    }

    final repair = PlanRepairService.repair(plan, target: target);
    final b = StringBuffer();
    final remedy = _remedyFor(repair.remaining, plan: plan);
    final overLimit =
        ValidatorService.isPacketTracerTarget(target) &&
        plan.nodes.length > ValidatorService.packetTracerMaxDevices;
    if (repair.changes.isEmpty) {
      if (overLimit) {
        b
          ..writeln(
            andBuild
                ? 'I didn\'t build or change this plan. It has '
                      '${plan.nodes.length} devices, above the '
                      '${ValidatorService.packetTracerMaxDevices}-device '
                      'Packet Tracer build limit (up to '
                      '${ValidatorService.packetTracerOfflineMaxDevices} '
                      'offline).'
                : 'I left this plan unchanged: it has ${plan.nodes.length} '
                      'devices, above the '
                      '${ValidatorService.packetTracerMaxDevices}-device '
                      'Packet Tracer build limit (up to '
                      '${ValidatorService.packetTracerOfflineMaxDevices} '
                      'offline). Cable and IP repairs can\'t clear that.',
          )
          ..writeln(
            'I won\'t guess which devices to remove or replace. Tell me the '
            'intended total and counts by device type, plus what to do with '
            'models the bundled templates can\'t build.',
          )
          ..writeln()
          ..writeln('What is still blocking it:');
      } else {
        b
          ..writeln(
            andBuild
                ? 'I didn\'t build it, and I can\'t repair these from here - '
                      'each one needs a choice only you can make:'
                : 'I can\'t repair these from here - each one needs a choice '
                      'only you can make:',
          )
          ..writeln();
      }
      for (final issue in repair.remaining.take(6)) {
        b.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
      }
      if (repair.remaining.length > 6) {
        b.writeln('- ...and ${repair.remaining.length - 6} more.');
      }
      if (remedy.isNotEmpty) {
        b
          ..writeln()
          ..writeln(remedy);
      }
      b
        ..writeln()
        ..writeln(
          'Tell me what to change - for example "move the branch onto '
          '192.168.20.0/24", "add another switch", or "use 192.168.30.0/24" '
          '- and I\'ll plan it in and run the checks again.',
        );
    } else {
      b.writeln(
        'Fixed ${HumanLanguage.count(repair.changes.length, 'issue')}:',
      );
      for (final change in repair.changes.take(8)) {
        b.writeln('- $change');
      }
      if (repair.changes.length > 8) {
        b.writeln('- ...and ${repair.changes.length - 8} more.');
      }
      b.writeln();
      if (repair.remaining.isEmpty) {
        b.writeln(
          andBuild
              ? 'The plan is buildable now (${_labLine(repair.plan)}), so I\'m '
                    'compiling it into a .pkt - offline, no Packet Tracer and '
                    'no API key.'
              : 'The plan is buildable now (${_labLine(repair.plan)}). Press '
                    '"Build the .pkt" below and I compile the whole lab '
                    'offline - no Packet Tracer, no API key.',
        );
      } else {
        b
          ..writeln(
            andBuild
                ? 'I didn\'t build it: these findings would end up in the '
                      '.pkt and they need your call:'
                : 'These still block the build and need your call:',
          )
          ..writeln();
        if (overLimit) {
          b.writeln(
            'The local repair is complete, but the plan still has '
            '${repair.plan.nodes.length} devices, above the '
            '${ValidatorService.packetTracerMaxDevices}-device Packet Tracer '
            'build limit. The file remains blocked until you choose the '
            'intended total and device counts, and what to do with unsupported '
            'models.',
          );
          b.writeln();
        }
        for (final issue in repair.remaining.take(6)) {
          b.writeln(
            '- ${HumanLanguage.finding(issue.severity, issue.message)}',
          );
        }
        if (remedy.isNotEmpty) {
          b
            ..writeln()
            ..writeln(remedy);
        }
        b
          ..writeln()
          ..writeln(
            'Tell me how you want them handled and I\'ll fix the rest - the '
            'build follows by itself once nothing is left.',
          );
      }
    }
    return AssistantReply(
      _join(opening, b.toString().trimRight()),
      quickReplies: overLimit
          ? const []
          : _nextStepsFor(repair.plan, blocked: repair.remaining),
      intent: 'fix',
      repairedPlan: repair.plan,
      repairedFixes: repair.fixes,
    );
  }

  static final RegExp _missingAccountRule = RegExp(
    r'^(\S+)\s+(\S+)\s+rule has an account missing username or password',
  );

  /// What is left to say for the findings the repair pass could NOT clear.
  ///
  /// The generic examples "fix the plan" otherwise offers are the wrong
  /// advice for a missing credential: no amount of topology talk adds a
  /// password, and a user who kept saying "fix the plan" was told to move
  /// subnets instead of being told the one thing the app needs from them. The
  /// same is true of the other classes the app cannot decide on its own - how
  /// many ports a switch needs, which VLANs to create - so each one is named
  /// with the sentence that settles it.
  static String _remedyFor(
    List<ValidationIssue> issues, {
    NetworkIntent? plan,
  }) {
    final logins = <String>[];
    final extra = <String>[];
    void addLogin(String label) {
      if (!logins.contains(label)) logins.add(label);
    }

    void addRemedy(String remedy) {
      if (!extra.contains(remedy)) extra.add(remedy);
    }

    for (final issue in issues) {
      final m = _missingAccountRule.firstMatch(issue.message);
      if (m != null) {
        addLogin('${m.group(1)!} (${m.group(2)!.toUpperCase()})');
        continue;
      }
      // The same gap said the other way round: the server exists and holds no
      // account at all, which is the shape a profile-based brief lands in.
      if (issue.message.contains('has no AAA login yet')) {
        final server = plan?.security.aaaServer?.trim() ?? '';
        addLogin(server.isEmpty ? 'the AAA server' : '$server (AAA)');
        continue;
      }
      if (issue.message.contains('has no addressing entry')) {
        addRemedy(
          'a device with no address needs a LAN to take one from: say which '
          'subnet it is on, or ask me to add the switch it belongs to',
        );
        continue;
      }
      if (issue.message.contains('has only') &&
          issue.message.contains('ports')) {
        addRemedy(
          'a switch with more cables than ports needs another switch: say '
          '"add another switch" (or name a bigger model - a 3560 has 24 '
          'FastEthernet plus 4 GigabitEthernet) and I plan it in',
        );
        continue;
      }
      if (issue.message.contains('Inter-VLAN routing') ||
          issue.message.contains('VLAN')) {
        addRemedy(
          'VLAN work needs the VLAN list: say "VLANs 10, 20 and 30" and I '
          'create them and put the ports in them',
        );
      }
    }
    final b = StringBuffer();
    if (logins.isNotEmpty) {
      // The repair now clears this one, so the advice changes with it: ask
      // for the repair instead of dictating a sentence. The sentence used to
      // be given as the ONLY way the finding could clear, and it cleared
      // nothing - no phrasing with "AAA username", "aaa client name" or "add
      // username" turns into an account, so a user who followed it exactly
      // pressed Fix again forever.
      b.writeln(
        'Press "Fix the plan" below and I write a placeholder account on '
        '${logins.join(', ')} and report it in the same answer - then change '
        'it to a real one before you rely on it.',
      );
    }
    for (final remedy in extra) {
      if (b.isNotEmpty) b.writeln();
      b.writeln('$remedy.');
    }
    return b.toString().trimRight();
  }

  /// A short question asked while a plan exists is a follow-up about that plan,
  /// not a fresh start - say so, the way a person keeping notes would.
  static String _continuity(
    NetworkIntent? plan,
    String t,
    List<ChatMessage> history,
  ) {
    if (plan == null || plan.nodes.isEmpty || history.isEmpty) return '';
    final words = t.split(_whitespace).where((w) => w.isNotEmpty).length;
    if (words > 6) return '';
    return 'For the lab you have planned (${_labLine(plan)}):\n\n';
  }

  /// The plan in one clause, using plurals a person would use.
  static String _labLine(NetworkIntent plan) {
    String many(int n, String one, String plural) =>
        '$n ${n == 1 ? one : plural}';
    int count(String type) => plan.nodes.where((n) => n.type == type).length;
    final bits = <String>[
      if (count('router') > 0) many(count('router'), 'router', 'routers'),
      if (count('switch') > 0) many(count('switch'), 'switch', 'switches'),
      if (count('pc') > 0) many(count('pc'), 'PC', 'PCs'),
      if (count('server') > 0) many(count('server'), 'server', 'servers'),
      if (plan.vlans.isNotEmpty) 'VLANs ${plan.vlans.join(', ')}',
      if (plan.routing != 'static') plan.routing.toUpperCase(),
      if (plan.security.requested) 'security controls',
    ];
    return bits.isEmpty
        ? HumanLanguage.count(plan.nodes.length, 'device')
        : HumanLanguage.list(bits);
  }

  static String _join(String a, String b) => a.trim().isEmpty ? b : '$a\n\n$b';

  /// Deterministic variety: the same conversation always gets the same words.
  static String _pick(List<String> options, int seed) =>
      options[seed.abs() % options.length];

  /// The variant pool for the user's stored tone: a senior engineer who is
  /// warm and direct by default, looser with a casual "yes, that's me", and
  /// more precise with a formal one. The neutral pool is what the assistant
  /// has always said, so an unset preference changes nothing; a tone with no
  /// pool of its own falls back to it too. Seeded like [_pick], so a
  /// conversation still reads the same way on every reload.
  static String _pickTone(
    String tone,
    List<String> neutral,
    int seed, {
    List<String> casual = const [],
    List<String> formal = const [],
  }) {
    final pool = tone == 'casual' && casual.isNotEmpty
        ? casual
        : tone == 'formal' && formal.isNotEmpty
        ? formal
        : neutral;
    return _pick(pool, seed);
  }

  // --- intent detection ---------------------------------------------------

  /// Greetings only. "thanks" and "ok" are acknowledgements ([_isAck]), and
  /// answering them as a hello is what made the chat feel deaf.
  static const Set<String> _greetings = {
    'hi', 'hello', 'hey', 'yo', 'sup', 'salam', 'salaam', 'hola',
    'hiya', 'heyo', 'howdy', 'greetings', 'good day',
    'good morning', 'good evening', 'good afternoon',
    // Arabic greetings, so an Arabic opener gets the greeting branch (and
    // the Arabic greeting text) rather than the vague fallback.
    'مرحبا',
    'مرحباً',
    'مرحبتين',
    'اهلا',
    'أهلا',
    'أهلاً',
    'هلا',
    'السلام عليكم',
    'صباح الخير', 'مساء الخير',
  };

  static bool _isGreeting(String t) =>
      _greetings.contains(t) ||
      t.startsWith('hi ') ||
      t.startsWith('hello ') ||
      t.startsWith('hey ') ||
      t.startsWith('hiya ') ||
      t.startsWith('heyo ') ||
      t.startsWith('howdy ') ||
      t.startsWith('greetings ') ||
      t.startsWith('good day ') ||
      t.startsWith('مرحبا ') ||
      t.startsWith('اهلا ') ||
      t.startsWith('أهلا ');

  /// Farewells. "later" is a goodbye here, not a "no", so this is read
  /// before the yes/no branch; "cheers" stays an acknowledgement on purpose.
  static final RegExp _byePattern = RegExp(
    r'^(bye|bye bye|goodbye|good\s+bye|see\s+ya|see\s+you|see\s+you\s+later|'
    r'later|catch\s+you\s+later|good\s+night|goodnight|farewell|'
    r'مع السلامة|الى اللقاء|إلى اللقاء|وداعا|باي باي|باي|تصبح على خير)'
    r'[.!؟]*$',
  );

  static bool _isBye(String t) => _byePattern.hasMatch(t);

  // --- identity ------------------------------------------------------------

  /// "who made you", "who created you" - answered without inventing a
  /// maker: there is no company or person to name, and making one up is
  /// exactly the kind of confidence the offline path exists to avoid.
  static final RegExp _identityMadeBy = RegExp(
    r'who\s+(made|created|built|designed|programmed)\s+you\b',
  );

  /// "are you an AI / a bot / a human?" - the honesty question.
  static final RegExp _identityAi = RegExp(
    r'are\s+you\s+((really|actually|just)\s+)?(an?\s+)?'
    r'(ai|a\.i|bot|human|person|robot|real)\b|'
    r'do\s+you\s+(use|run)\s+(a\s+)?(model|llm|gpt|gemini)\b',
  );

  /// "who are you", "what are you", "what's your name".
  static final RegExp _identityWho = RegExp(
    r'\b(who|what)\s+(are|r)\s+you\b|'
    r"what(?:'?s|\s+is)\s+your\s+name\b|"
    r'who\s+am\s+i\s+talking\s+to\b',
  );

  /// "what can you do", "what do you do", "what are you for", "what's new".
  static final RegExp _identitySkills = RegExp(
    r'\bwhat\s+(can|could)\s+(this\s+)?(app|assistant|you)\s+do\b|'
    r'\bwhat\s+(else\s+)?do\s+(you|this\s+(app|assistant))\s+do\b|'
    r'\bwhat\s+are\s+you\s+for\b|'
    r'\bwhat\s+does\s+(this\s+)?(app|assistant|netbuilder)\s+do\b|'
    r'\bwhat\s+do\s+you\s+support\b|'
    r'\bwhat\s+are\s+your\s+(features|skills|abilities|capabilities)\b|'
    r'\bwhat\s+is\s+(this\s+)?(app|netbuilder)\b|'
    r"what(?:'?s|\s+is)\s+new\b",
  );

  /// "what isn't implemented", "what can't you do", "your limitations". The
  /// honest gap list, not the capability list: a user who asks this has
  /// usually just hit a boundary and wants it named.
  static final RegExp _identityLimits = RegExp(
    r'\bwhat\s+(is\s+not|isn.?t|features?\s+(are\s+not|aren.?t))\s+'
    r'(implemented|supported|built|done|missing|there)\b|'
    r'\bwhat\s+(can.?t|cannot|do\s+you\s+not)\s+(you\s+)?(do|support)\b|'
    r'\bwhat\s+(is|are)\s+(missing|not\s+implemented)\b|'
    r'\b(limitations?|missing\s+features?)\b',
  );

  /// "how are you", "how's it going" - small talk, but about the assistant.
  static final RegExp _identityWellbeing = RegExp(
    r'\bhow\s+(are|r)\s+you\b|'
    r"how.?s\s+it\s+going\b|"
    r'are\s+you\s+(ok|okay|alright|good)\s*[?.!]*$',
  );

  /// "are you offline", "do you need internet/wifi", "can you work
  /// offline". Matched BEFORE the networking-vocabulary guard, because
  /// these name the very words the guard looks for: "do you need wifi?" is
  /// a question about the assistant even though it says wifi.
  static final RegExp _identityOfflineNet = RegExp(
    r'are\s+you\s+((really|fully|always|actually)\s+)?'
    r'(offline|local|on(ne)?\s+this\s+device|on\s+device)\b|'
    r'\b(can|do|does)\s+(you|it|this)\s+work\s+'
    r'(offline|without\s+(the\s+)?internet|without\s+(the\s+)?wifi)\b|'
    r'\bdo\s+you\s+need\s+(the\s+)?(internet|wifi|wi-fi|a\s+model|an\s+api)\b',
  );

  /// The key variants of the offline ask. These wait until AFTER the guard:
  /// "do you need a key" can just as easily be an SSH or WPA question, and
  /// the networking vocabulary in the sentence ('ssh', 'wpa') is what tells
  /// those apart from a question about the assistant's own API key.
  static final RegExp _identityOfflineKey = RegExp(
    r'\bdo\s+you\s+need\s+(an?\s+)?(api\s+)?key\b|'
    r'\bdo\s+you\s+work\s+without\s+(a\s+key|an\s+api\s+key)\b|'
    r'\bwork(s|ing)?\s+(without|with\s+no)\s+(an?\s+)?(api\s+)?key\b|'
    r'\bkey\s+(needed|required)\b',
  );

  /// Arabic identity questions, matched by substring: word-boundary regexes
  /// do not behave on Arabic script (every Arabic letter is a non-word char
  /// to \b), so contains() is the honest matcher here. The dialect forms
  /// people actually type sit next to the MSA ones. Kept to question
  /// shapes, so an Arabic build request that happens to mention them is
  /// never swallowed.
  static const List<String> _arabicIdentityWho = [
    'من أنت',
    'من انت',
    'مين انت',
    'ما اسمك',
    'شو اسمك',
    'من صنعك',
    'من أنشأك',
    'هل أنت ذكاء',
    'هل انت ذكاء',
    'هل أنت إنسان',
    'هل انت انسان',
    'هل أنت روبوت',
    'هل أنت بوت',
    'هل انت بوت',
  ];
  static const List<String> _arabicIdentitySkills = [
    'ماذا تفعل',
    'ماذا تستطيع',
    'ما الذي تستطيع',
    'وش تقدر',
    'ايش تقدر',
    'إيش تقدر',
    'وش تقدم',
    'ماذا تقدم',
    'ما الجديد',
    'وش الجديد',
    'ايش الجديد',
    'إيش الجديد',
  ];
  static const List<String> _arabicIdentityWellbeing = [
    'كيف حالك',
    'كيف الحال',
    'كيفك',
    'شخبارك',
    'اخبارك',
    'أخبارك',
  ];
  static const List<String> _arabicIdentityOffline = [
    'هل تعمل دون اتصال',
    'هل تعمل بدون انترنت',
    'هل تعمل بدون إنترنت',
    'هل تحتاج انترنت',
    'هل تحتاج إنترنت',
    'هل تحتاج مفتاح',
    'هل يعمل بدون مفتاح',
    'هل يعمل بدون انترنت',
  ];

  /// Which identity question [t] asks, or null when it is not one. The
  /// guard comes first (except for the offline asks about the internet or
  /// wifi, which name the very words the guard looks for): a message that
  /// carries networking vocabulary keeps its route.
  static String? _identityKind(String t) {
    if (_identityOfflineNet.hasMatch(t)) return 'offline';
    if (_deviceWords.hasMatch(t) || _networkWords.hasMatch(t)) return null;
    if (_identityOfflineKey.hasMatch(t)) return 'offline';
    if (_identityMadeBy.hasMatch(t)) return 'made';
    if (_identityAi.hasMatch(t)) return 'ai';
    if (_identityLimits.hasMatch(t)) return 'limits';
    if (_identitySkills.hasMatch(t)) return 'skills';
    if (_identityWho.hasMatch(t)) return 'who';
    if (_identityWellbeing.hasMatch(t)) return 'wellbeing';
    return _arabicIdentityKind(t);
  }

  static String? _arabicIdentityKind(String t) {
    if (_arabicIdentityOffline.any(t.contains)) return 'offline';
    if (_arabicIdentityWellbeing.any(t.contains)) return 'wellbeing';
    if (_arabicIdentitySkills.any(t.contains)) return 'skills';
    if (_arabicIdentityWho.any(t.contains)) return 'who';
    return null;
  }

  /// Example prompts for the identity replies - all three are things the
  /// offline path answers for real, so a tap is never a dead end.
  static const List<String> _identityReplies = [
    '2 routers, 1 switch and 4 PCs with OSPF',
    'What is better, OSPF or static routing?',
    'How do I configure PAT overload?',
  ];

  /// What the assistant says about itself, by kind. Honest by design: it is
  /// a rule-based local assistant, and every answer says where the line is.
  static String _identityAnswer(String kind, int seed, {String tone = ''}) {
    switch (kind) {
      case 'made':
        return 'I\'m built into NetBuilder AI as its offline brain - rules '
            'that run on this device, not a model in a cloud. There\'s no '
            'company to call and no account to sign into; every answer is '
            'computed right here.';
      case 'ai':
        return 'I\'m a local, rule-based assistant - no model, no cloud, no '
            'API key. That\'s why the same question always gets the same '
            'answer, and why nothing you type ever leaves this device. When '
            'a question needs one more detail, I ask for it instead of '
            'guessing.';
      case 'skills':
        return 'I can do a few concrete things, all on this device:\n\n'
            '- Plan a lab from plain words: "2 routers, 1 switch and 4 PCs '
            'with OSPF".\n'
            '- Build the real .pkt file - no Packet Tracer needed.\n'
            '- Answer config questions: "how do I configure SSH?", "what is '
            'a wildcard mask?".\n'
            '- Do subnet math: "what is the broadcast address of '
            '192.168.10.5/26?".\n'
            '- Give design advice: "which router should I get for a home?".\n'
            '- Repair a plan: say "fix the plan" and I clear what can be '
            'cleared.\n\n'
            'Ask one of these, or just describe your network.';
      case 'limits':
        // Named boundaries, because a capability list that hides its gaps is
        // worse than no list: the user asking this has just met one.
        return 'Here is the honest line, because a list that hides its gaps '
            'is useless:\n\n'
            '- Works offline on this device: planning from plain words, '
            'building the .pkt from bundled templates, subnet math, the config '
            'corpus, plan checks and repairs.\n'
            '- Desktop only: driving the real Packet Tracer window (open, '
            'place, cable, verify) needs Windows with Packet Tracer installed. '
            'That is live control, not file work.\n'
            '- Needs an API key: a question that needs a model\'s wider '
            'reading. Without one I answer from what I have, ask for the one '
            'detail that narrows it, or offer the closest topic - never a '
            'guess.\n'
            '- Not implemented anywhere: reading a device screenshot or photo '
            '(the OCR step also runs only with the desktop engine), non-Cisco '
            'platforms, and anything outside networking.\n'
            '- On a phone it is the on-device build path only: a phone cannot '
            'host the engine, so live control is out of reach there by '
            'design.\n\n'
            'Everything else is real - try "2 routers, 1 switch and 4 PCs with '
            'OSPF", "what is the wildcard mask for /27", or "fix the plan".';
      case 'wellbeing':
        return _pickTone(
          tone,
          const [
            'Running fast - everything is local, so there is no server to '
                'wait on. What are we building?',
            'All good - no key to check and no server to wait on. What are '
                'we building?',
          ],
          seed,
          casual: const [
            "Running great - it's all local, so nothing's waiting on a "
                "server. What are we building?",
            "Never better - no key, no server, no waiting. What's next?",
          ],
          formal: const [
            'Operating normally. Everything runs locally, so there is no '
                'server to wait on. What would you like to build?',
            'All functions are working. No key is required and nothing is '
                'waiting on a server.',
          ],
        );
      case 'offline':
        return 'Yes - fully offline. Planning, building the .pkt, the '
            'answers and the repairs all run on this device: no API key, no '
            'cloud and no internet needed, and nothing you type leaves it.';
      default: // 'who'
        return 'I\'m the NetBuilder assistant - a fully offline networking '
            'copilot. I plan labs from plain language, compile real Packet '
            'Tracer .pkt files on this device, answer Cisco config and '
            'subnet questions, and repair plans. No API key, and nothing '
            'you type leaves this device.';
    }
  }

  /// The Arabic companions of [_identityAnswer]: the same honesty, in the
  /// user's language, with the technical examples kept in English (commands
  /// ARE English).
  static String _identityAnswerAr(String kind, int seed) {
    switch (kind) {
      case 'made':
        return 'أني مدمج في NetBuilder AI كعقل يعمل دون اتصال - قواعد تعمل '
            'على جهازك، لا نموذج في السحابة. لا شركة تُستدعى ولا حساب '
            'يُسجَّل فيه؛ كل جواب يُحسب هنا.';
      case 'ai':
        return 'أنا مساعد محلي يعمل بالقواعد - لا نموذج ولا سحابة ولا مفتاح '
            'API. لهذا يكون الجواب نفسه دائماً للسؤال نفسه، ولا يخرج شيء '
            'مما تكتبه من جهازك. وأقول بصراحة عندما يكون السؤال خارج ما '
            'أغطيه دون اتصال.';
      case 'skills':
        return 'أستطيع أشياء محددة، وكلها على جهازك:\n\n'
            '- تخطيط معمل من وصف بسيط: "2 routers, 1 switch and 4 PCs with '
            'OSPF".\n'
            '- بناء ملف .pkt حقيقي دون Packet Tracer.\n'
            '- الإجابة عن أسئلة الإعداد: "how do I configure SSH?".\n'
            '- حسابات الشبكات الفرعية: "what is a wildcard mask?".\n'
            '- نصائح التصميم: "which router should I get for a home?".\n'
            '- إصلاح الخطة: قل "fix the plan".\n\n'
            'جرّب أحدها، أو صِف شبكتك بكلماتك.';
      case 'limits':
        return 'هذا هو الخط الصريح، لأن قائمة قدرات تخفي ثغراتها لا فائدة منها:\n\n'
            '- يعمل دون اتصال على جهازك: التخطيط، وبناء ملف .pkt من القوالب '
            'المرفقة، وحسابات الشبكات، ومادة الإعداد، وفحص الخطة وإصلاحها.\n'
            '- سطح المكتب فقط: التحكم في نافذة Packet Tracer نفسها (فتح، '
            'إضافة، توصيل، تحقق) يحتاج Windows مع Packet Tracer مثبتاً.\n'
            '- يحتاج مفتاح API: الأسئلة المفتوحة التي لا تغطيها مادتي دون '
            'اتصال؛ وبدونه تحصل على جواب صريح لا على تخمين.\n'
            '- غير منفَّذ أصلاً: قراءة صورة أو لقطة شاشة لجهاز (خطوة OCR تعمل '
            'مع محرك سطح المكتب فقط)، والمنصات غير Cisco، وكل ما هو خارج '
            'الشبكات.\n'
            '- على الهاتف: مسار البناء على الجهاز فقط؛ لا يمكن استضافة المحرك '
            'على هاتف، فالتحكم المباشر غير متاح هناك بحكم التصميم.';
      case 'wellbeing':
        return _pick(const [
          'بخير - كل شيء محلي على جهازك، فلا انتظار لأي خادم. ماذا نبني؟',
          'تمام - لا مفتاح ولا خادم ننتظره. ماذا نبني؟',
        ], seed);
      case 'offline':
        return 'نعم - دون اتصال تماماً. التخطيط وبناء ملف .pkt والإجابات '
            'والإصلاحات كلها تعمل على جهازك: لا مفتاح API ولا سحابة ولا '
            'إنترنت، ولا شيء مما تكتبه يخرج منه.';
      default: // 'who'
        return 'أنا مساعد NetBuilder - يعمل بالكامل دون اتصال. أخطط المعامل '
            'من وصف بسيط، وأبني ملفات Packet Tracer حقيقية على جهازك، وأجيب '
            'عن أسئلة إعداد Cisco وحسابات الشبكات، وأصلح الخطط. بلا مفتاح '
            'API، ولا شيء مما تكتبه يخرج من جهازك.';
    }
  }

  /// "what did I ask you to build?", "remind me", "as I said" - a
  /// question about the conversation itself, answered from memory.
  ///
  /// The spellings are the ones people actually type: "what was i asking for",
  /// "what were we doing", "do you still remember", "what did you just build".
  static final RegExp _recallPattern = RegExp(
    r'\b(what (did|was|were) (i|my|we|you)|remind me|what did i (ask|say|tell|'
    r'mean|want)|my (first|original|earlier) (ask|request|message|idea)|'
    r'as i (asked|said)|what was the (original|first)|do you remember|'
    r'do you still remember|what (were|are) we (doing|building|working on)|'
    r'what did you (just )?(build|make|create)|what have you (built|made)|'
    r'what file|which file|where (is|was) the file)\b',
  );

  /// The Arabic recall cues. Dart's RegExp `\b` is ASCII-only, so the
  /// `\b...\b` anchors in [_recallPattern] can never match around Arabic
  /// text - these phrases are matched bare instead, and they are distinct
  /// enough that a bare match cannot collide with a build request.
  static final RegExp _arabicRecallPattern = RegExp(
    r'(ماذا طلبت|ماذا قلت|ماذا كتبت|ما كان الطلب|هل تتذكر|هل تذكر|ذكرني بما)',
  );

  static bool _isRecall(String t) =>
      _recallPattern.hasMatch(t) || _arabicRecallPattern.hasMatch(t);

  /// Answer a recall question with the user's own words, oldest first.
  static String _recallAnswer(
    List<String> asks,
    String normalized,
    NetworkIntent? plan,
  ) {
    final current = normalized.trim().toLowerCase();
    final prior = <String>[
      for (final ask in asks)
        if (current.isEmpty ||
            !current.contains(
              ask.toLowerCase().substring(0, ask.length < 24 ? ask.length : 24),
            ))
          ask,
    ];
    if (prior.isEmpty) {
      return 'This is the start of our conversation - you haven\'t asked me '
          'for anything yet. Tell me what you want to build and I\'ll plan '
          'it, or ask me a networking question.';
    }
    final b = StringBuffer()
      ..writeln('Here\'s what you\'ve asked me, oldest first:')
      ..writeln();
    for (var i = 0; i < prior.length; i++) {
      b.writeln('${i + 1}. ${prior[i]}');
    }
    b.writeln();
    b.writeln('Your original ask was: "${prior.first}".');
    if (plan != null && plan.nodes.isNotEmpty) {
      b.writeln(
        'The plan for it is still here: '
        '${plan.nodes.map((n) => n.name).join(', ')}.',
      );
    }
    return b.toString().trimRight();
  }

  /// The Arabic companion of [_recallAnswer]: the asks are quoted as the
  /// user typed them (their own words, whatever language they are in), the
  /// framing is Arabic.
  static String _recallAnswerAr(List<String> asks, NetworkIntent? plan) {
    if (asks.isEmpty) {
      return 'هذه بداية محادثتنا - لم تطلب مني شيئاً بعد. قل لي ماذا تريد '
          'أن تبني وسأخططه، أو اسألني سؤالاً عن الشبكات.';
    }
    final b = StringBuffer()
      ..writeln('هذا ما طلبته مني، بالترتيب:')
      ..writeln();
    for (var i = 0; i < asks.length; i++) {
      b.writeln('${i + 1}. ${asks[i]}');
    }
    b.writeln();
    b.writeln('طلبك الأصلي كان: "${asks.first}".');
    if (plan != null && plan.nodes.isNotEmpty) {
      b.writeln(
        'الخطة ما تزال محفوظة: '
        '${plan.nodes.map((n) => n.name).join(', ')}.',
      );
    }
    return b.toString().trimRight();
  }

  static final RegExp _changeVerb = RegExp(
    r'\b(add|adding|change|changing|set|update|remove|delete|rename|convert|replace|switch it|make it|turn it|modify)\b',
  );
  static final RegExp _deviceCount = RegExp(
    r'\d+\s*(routers?|switches|switch|pcs?|servers?|laptops?|printers?|firewalls?)',
  );

  /// A WH-word, anywhere in the sentence. [_howtoShaped] only looks at the
  /// START of the message, which is why "2 routers and 4 switches, what is
  /// the best colour for the cable" read as a build request and the question
  /// in the middle of it went unanswered.
  static final RegExp _whWord = RegExp(
    r'\b(what|why|how|which|where|who|whose|when)\b',
    caseSensitive: false,
  );

  /// Devices and protocols that make a short message a topic ("and vlans?")
  /// rather than an opener ("hmm") - and that mark an identity opener
  /// wearing a network question ("what can you do about the OSPF
  /// adjacency") as a real question. One list, so both readers agree.
  static final RegExp _deviceWords = RegExp(
    r'\b(router|routers|switch|switches|pc|pcs|server|servers|laptop|'
    r'laptops|printer|printers|firewall|ap|wifi|wireless|vlan|vlans|ospf|'
    r'eigrp|bgp|subnet|subnets|network|networks|lab|labs|office|site|'
    r'sites|dhcp|dns|aaa|vpn|acl|tacacs|nat|rip|isis|bgp|phone|phones|'
    r'camera|cameras|ip phone|wireless router|access point)\b',
  );

  /// Networking words the device list above misses, but that still say
  /// "this is a network question" to the identity guard: PAT, the internet
  /// itself, interfaces, neighbours.
  static final RegExp _networkWords = RegExp(
    r'\b(internet|pat|interfaces?|gateways?|wans?|lans?|spanning|'
    r'adjacency|adjacencies|neighbou?rs?|ethernet|packet tracer|ios|cli)\b',
  );

  static final RegExp _useChange = RegExp(
    r'\buse\s+(?:ospf|eigrp|bgp|rip|static|a\s+\d|'
    r'\d{1,3}(?:\.\d{1,3}){3})',
  );

  static bool _isChange(String t) {
    if (t.isEmpty) return false;
    // "After adding an ACL the network broke" reports a fault that followed a
    // change; it is not an instruction to add one.
    if (FaultReport.isReport(t)) return false;
    // "add 2 routers" is a build request, not a change to an existing plan.
    if (_deviceCount.hasMatch(t)) return false;
    // "how do I change the hostname?" asks HOW it is done; it is not an
    // instruction to change the standing plan.
    if (_howtoShaped(t)) {
      return false;
    }
    // "use ospf" / "use a 4331" / "use 192.168.30.0/24" are instructions to
    // change the standing plan - they are literally the phrasings the
    // app's own suggestion chips and examples use. Without this clause
    // they fell to the build answer, whose change-delta line happened to
    // carry the news; with the plan-aware composer on that path, the
    // change must be claimed here first.
    final useChange = _useChange.hasMatch(t);
    return _changeVerb.hasMatch(t) || useChange;
  }

  /// A question about HOW something is done rather than an instruction:
  /// the shape check the concept reader and the plan-aware rescue both
  /// apply before a device count can mean "build brief".
  static bool _howtoShaped(String t) =>
      t.startsWith('how ') ||
      t.startsWith('what ') ||
      t.startsWith('where ') ||
      t.startsWith('which ') ||
      t.startsWith('why ') ||
      t.endsWith('?');

  static final RegExp _fixVerb = RegExp(
    r'^(fix|repair|solve|resolve|correct|mend|clear)\b',
  );
  static final RegExp _fixTarget = RegExp(
    r'\b(plan|it|them|these|those|this|everything|all|errors?|findings?|'
    r'problems?|issues?|duplicates?|conflicts?|warnings?|blockers?|network|'
    r'lab)\b',
  );

  static final RegExp _questionLead = RegExp(
    r'^(how|what|why|when|where|which|who|is|are|does|do)\b',
  );

  static final RegExp _politeLead = RegExp(
    r'^(?:can|could|would|will|please|kindly)\s+(?:you\s+)?',
  );

  static final RegExp _trailingPunct = RegExp(r'[?.!,;\u061f\u060c\s]+$');

  static final RegExp _bareFixVerb = RegExp(
    r'^(fix|repair|solve|resolve|correct|mend|clear)$',
  );

  /// True when the message is an INSTRUCTION to repair the standing plan
  /// rather than a question about repair.
  ///
  /// This is the reader behind the reported "I told it in the chat to fix the
  /// plan and it didn't": "fix" was not a change verb, so the message fell
  /// through to the build branch and the answer described the same broken plan
  /// again. Public because the chat runs the same test before it consults a
  /// model, so the behaviour does not depend on whether a key is set.
  static bool looksLikeRepairRequest(String text) {
    var t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    // "how do I fix an OSPF neighbour?" asks how, and "why is it broken?"
    // asks why: neither is an instruction to change this plan.
    if (_questionLead.hasMatch(t)) {
      return false;
    }
    // "Can you fix the plan?" is a request, however politely it is phrased.
    t = t.replaceFirst(_politeLead, '');
    t = t.replaceAll(_trailingPunct, '');
    if (!_fixVerb.hasMatch(t)) return false;
    // "fix 2 routers" is a build request, not a repair of what stands.
    if (_deviceCount.hasMatch(t)) return false;
    // A bare verb, or a verb with the thing it repairs named.
    return _fixTarget.hasMatch(t) || _bareFixVerb.hasMatch(t);
  }

  /// True for a question asking what is stopping the current plan from being
  /// built. Keep this separate from [looksLikeRepairRequest]: asking for an
  /// explanation must not mutate the plan or get parsed as a new lab.
  static bool asksHowToFixPlan(String text) {
    final t = text.trim().toLowerCase();
    if (t.isEmpty) return false;
    return RegExp(
      r'\bwhat\s+(?:(?:do|should|must)\s+i\s+)?(?:need\s+to\s+)?'
      r'(?:change|choose|select)\b.*\b(?:fix|build|unblock|clear)\b|'
      r'\bwhat\s+is\s+(?:blocking|stopping)\s+(?:the\s+)?(?:build|plan)\b|'
      r'\bwhy\s+(?:can\s*not|can.t|won.t)\s+i\s+build\b',
    ).hasMatch(t);
  }

  static bool _isFix(String t) => looksLikeRepairRequest(t);

  static final RegExp _thenBuild = RegExp(
    r'\b(then|and|then\s+please|after\s+that|afterwards|after)\b[^.]{0,20}?'
    r'\b(build|compile|generate|produce|write|create|make)\b',
  );

  static final RegExp _buildIt = RegExp(
    r'\b(build|compile|generate|produce|write)\s+(it|that|them|the\s+'
    r"(?:file|\.?pkt|lab|network))\b",
  );

  /// True when a repair request also asks for the BUILD in the same breath:
  /// "fix every finding you got then build", "repair the plan and compile it".
  ///
  /// Without this the sentence was answered literally - the app repaired the
  /// plan and then waited for a second click on a card the user had already
  /// asked for, which is what "fix every finding then build is still a no-op"
  /// was describing. The repair runs first either way; this only decides
  /// whether the build follows it without being asked twice.
  static bool asksToBuildAfterRepair(String text) {
    if (!looksLikeRepairRequest(text)) return false;
    final t = text.toLowerCase();
    return _thenBuild.hasMatch(t) || _buildIt.hasMatch(t);
  }

  /// The findings that would withhold a build for [plan], with the same
  /// validator call and target the build card uses. Public so the chat can ask
  /// "did the repair clear it?" and act on the answer (build now, or say what
  /// is still in the way) without duplicating the gate.
  static List<ValidationIssue> blockingFindings(
    NetworkIntent plan, {
    String target = 'packet-tracer',
  }) => _blocking(plan, target);

  static final RegExp _modelNumber = RegExp(
    r'\b(4331|4321|2911|2901|1941|2960|2950|3560|829)\b',
  );

  static final RegExp _cidrPrefix = RegExp(
    r'\b(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})\b',
  );

  static final Map<String, RegExp> _routingWords = {
    for (final p in const ['ospf', 'eigrp', 'bgp', 'static'])
      p: RegExp('\\b$p\\b'),
  };

  static String _describeChange(String t) {
    final bits = <String>[];
    final model = _modelNumber.firstMatch(t);
    if (model != null && t.contains('router')) {
      bits.add('use the ${model.group(1)} model for the routers');
    } else if (model != null && t.contains('switch')) {
      bits.add('use the ${model.group(1)} model for the switches');
    } else if (model != null) {
      bits.add('use model ${model.group(1)}');
    }
    final cidr = _cidrPrefix.firstMatch(t);
    if (cidr != null) bits.add('move the LANs onto ${cidr.group(1)}');
    if (t.contains('vlan')) {
      bits.add('create the VLAN on the switches and put its ports in it');
    }
    for (final p in const ['ospf', 'eigrp', 'bgp', 'static']) {
      if (_routingWords[p]!.hasMatch(t)) {
        bits.add('use $p for routing');
        break;
      }
    }
    if (bits.isEmpty) {
      bits.add('apply the change you described to the current plan');
    }
    return 'Got it - I would ${bits.join(', and ')}.';
  }

  /// A plan-composed "Your lab:" section for [topic], or null. Null when
  /// there is no plan, the topic is not one the composer can ground, or the
  /// plan cannot support the topic - in all three the generic answer stands
  /// alone, which is exactly the fail-closed contract.
  static String? _groundedSection(
    String? topic,
    NetworkIntent? plan,
    String target,
  ) {
    if (topic == null || plan == null) return null;
    if (!PlanConfigComposer.topics.contains(topic)) return null;
    return PlanConfigComposer.compose(plan: plan, topic: topic, target: target);
  }

  /// Explicit exits from an active troubleshooting flow. Anchored so a
  /// real answer to the flow's question ("no, never mind that port") is
  /// not mistaken for an exit - only a leading "stop/never mind/..." quits.
  static final RegExp _flowExit = RegExp(
    r"^\s*(stop|never\s?mind|forget\s+it|quit\s+this|cancel\s+(this|the)\s+"
    r'(diagnos|flow|troubleshoot)|exit\s+this)\b',
  );

  static final RegExp _ipv4Address = RegExp(r'\d{1,3}(?:\.\d{1,3}){3}');

  static final RegExp _stpWord = RegExp(r'\bstp\b');

  static final RegExp _loopWord = RegExp(r'\bloops?\b');

  static final RegExp _ipv6Prefix = RegExp(r'[0-9a-f:]{3,}\s*/\s*\d{1,3}');

  static final Map<String, RegExp> _conceptWords = {
    for (final w in const [
      'ospf',
      'eigrp',
      'bgp',
      'static',
      'vs',
      'difference',
      'which',
      'trunk',
      'dhcp',
      'dns',
      'vlan',
      'vlans',
      'router',
      'routers',
      'nat',
      'acl',
      'acls',
      'nd',
      'dr',
    ])
      w: RegExp('\\b$w\\b'),
  };

  /// Tappable follow-ups for a concept answer, keyed by the concept key
  /// [_concept] returns. Every chip is a sample from [_topicCatalog] - the
  /// questions documented as ones the offline path REALLY answers - for a
  /// topic adjacent to the concept just explained, so a tap is never a dead
  /// end. A test walks this whole map and asserts each chip routes to a
  /// real answer, the same guarantee the advice chips carry.
  static const Map<String, List<String>> _conceptFollowUps = {
    'routing': ['how do I verify OSPF neighbors', 'static route syntax'],
    'trunk': [
      'what is the difference between a trunk and an access port',
      'how do VLANs work',
    ],
    'dhcp': ['how does DHCP work', 'how do I point the PCs at a DNS server'],
    'dns': ['how do I point the PCs at a DNS server', 'how does DHCP work'],
    'vlan': ['how do VLANs work', 'what is router-on-a-stick'],
    'two_routers': ['how do I verify OSPF neighbors', 'static route syntax'],
    'internet': ['how do I configure PAT overload', 'what is an ACL'],
    'acl': ['what is an ACL', 'how do I enable port security on a switch'],
    'subnet': [
      'how many hosts does a /28 subnet support',
      'what is the wildcard mask for /27',
    ],
    'stp': ['how does spanning tree work', 'how does EtherChannel work'],
    'etherchannel': [
      'how does EtherChannel work',
      'how does spanning tree work',
    ],
    'mtu': ['request timed out when pinging across routers'],
    'tcp': ['request timed out when pinging across routers'],
    'wireless': ['how to secure wifi with WPA2'],
    'ipv6': ['how does IPv6 addressing work'],
    'ospf_internals': ['how do I verify OSPF neighbors'],
    'eigrp': ['how does EIGRP work'],
    'bgp': ['how does BGP work'],
    'default_route': ['static route syntax'],
  };

  /// [_conceptFollowUps] as data, for tests: the guarantee under test is
  /// that every chip routes to a real answer, which only a walk over the
  /// whole map can prove.
  static Map<String, List<String>> get conceptFollowUpsView =>
      _conceptFollowUps;

  static String? _concept(String rawText) {
    // Full names and fault phrasings are canonicalized to the short forms
    // this chain matches on ("border gateway protocol" reaches the bgp
    // explainer, "network address translation" the NAT one). The knowledge
    // table applies the same canonicalization to its own input, so a
    // paraphrase that has no concept hook still reaches its corpus entry.
    final t = CasualEnglish.canonical(rawText);
    // A device COUNT means a build request, not a concept question. A model
    // number inside a how-to ("...a 2960 switch") is not a count, so a
    // question still gets its answer. (The battery test caught the old
    // behaviour: "how do I configure a trunk port on a 2960 switch" fell
    // through to the vague reply because of the 2960.)
    final howtoShaped =
        t.startsWith('how ') ||
        t.startsWith('what ') ||
        t.startsWith('where ') ||
        t.startsWith('which ') ||
        t.startsWith('why ') ||
        t.endsWith('?');
    if (!howtoShaped && _deviceCount.hasMatch(t)) return null;
    // A recommendation request ("what is your recommendations?", "what
    // would you do?") is answered by [AdvisorService] BEFORE this reader is
    // consulted, so the old 'enterprise' shortcut that turned every
    // "recommend" into one canned blueprint is gone: the advisor's answer
    // is grounded in the request and the plan instead of always naming a
    // two-site company network.
    bool has(String w) => _conceptWords[w]!.hasMatch(t);
    if ((has('ospf') || has('eigrp') || has('bgp')) &&
        (has('static') ||
            has('vs') ||
            has('difference') ||
            has('which') ||
            t.contains('better') ||
            t.contains(' or '))) {
      return 'routing';
    }
    if (has('trunk') || t.contains('access port')) return 'trunk';
    if (has('dhcp') &&
        // DHCPv6 is its own topic (RA flags, M/O bits), so a dhcpv6
        // question - even a mixed "dhcpv6 vs dhcp" one, or phrased as
        // "dhcp for ipv6" - falls through to the knowledge table instead
        // of getting the DHCPv4 answer.
        !t.contains('dhcpv6') &&
        !t.contains('ipv6') &&
        !t.contains('snoop') &&
        !t.contains('relay') &&
        !t.contains('helper')) {
      return 'dhcp';
    }
    if (has('dns') && !t.contains('reverse') && !t.contains('ptr')) {
      return 'dns';
    }
    // "and vlans?" gets the VLAN answer, but a message that is really
    // about DHCP relay or snooping on a VLAN belongs to that topic's
    // answer (the knowledge table below owns them).
    if ((has('vlan') || has('vlans')) &&
        !t.contains('relay') &&
        !t.contains('helper') &&
        !t.contains('snoop')) {
      return 'vlan';
    }
    // A cable question that names a router ("which cable connects a router
    // to a switch") is the cabling answer, not the two-router lesson.
    if (!t.contains('cable') &&
        (t.contains('connect') ||
            t.contains('link') ||
            t.contains('between')) &&
        (has('router') || has('routers'))) {
      return 'two_routers';
    }
    if (has('nat') || t.contains('internet')) return 'internet';
    // "acls", plural, is the same entry: the exact-word test used to miss it,
    // and "how do acls work" then had no route at all.
    if (has('acl') || has('acls') || t.contains('access list')) return 'acl';
    // A subnet question carrying a real address/prefix is computed by the
    // offline knowledge table (network, broadcast, usable hosts); the
    // generic explainer only answers the "what is a subnet mask" style
    // question.
    if ((t.contains('subnet') || t.contains('mask')) &&
        !t.contains('/') &&
        !_ipv4Address.hasMatch(t)) {
      return 'subnet';
    }
    // The wider expert set: routing, switching, services, transport,
    // security, wireless and IPv6.
    // Whole-word 'stp' only: 'rstp' is rapid spanning tree - a different
    // mode with its own commands - and the old substring test swallowed it
    // into the classic STP answer.
    if (_stpWord.hasMatch(t) ||
        t.contains('spanning') ||
        _loopWord.hasMatch(t)) {
      return 'stp';
    }
    if (t.contains('etherchannel') ||
        t.contains('port-channel') ||
        // Whole-word 'lag' only: 'flag' and 'flags' are ordinary words in
        // troubleshooting questions and must not become EtherChannel.
        RegExp(r'\blag\b').hasMatch(t)) {
      return 'etherchannel';
    }
    if (t.contains('mtu') || t.contains('mss') || t.contains('fragment')) {
      return 'mtu';
    }
    if (t.contains('retransmit') ||
        t.contains('tcp') ||
        t.contains('window') ||
        t.contains('handshake')) {
      return 'tcp';
    }
    // Whole-word 'pat' only: 'path' ("bgp path selection") contains the
    // letters p-a-t and used to be answered as NAT.
    if (t.contains('nat') || RegExp(r'\bpat\b').hasMatch(t)) return 'internet';
    if (t.contains('qos') ||
        t.contains('priority queue') ||
        t.contains('dscp')) {
      return 'qos';
    }
    if (t.contains('roam') ||
        t.contains('channel') ||
        t.contains('802.11') ||
        t.contains('rssi')) {
      return 'wireless';
    }
    // A concrete IPv6 address/prefix is computed by the knowledge table;
    // the generic explainer answers the concept question. An ask that is
    // really about DHCP on IPv6 ("set up dhcp for ipv6") falls through to
    // the DHCPv6 corpus entry - the address plan, not the concept.
    if ((t.contains('ipv6') || t.contains('slaac') || has('nd')) &&
        !has('dhcp') &&
        !_ipv6Prefix.hasMatch(t)) {
      return 'ipv6';
    }
    if (t.contains('ospf area') || has('dr') || t.contains('lsa')) {
      return 'ospf_internals';
    }
    if (t.contains('eigrp')) return 'eigrp';
    if (t.contains('bgp')) return 'bgp';
    if (t.contains('default route') || t.contains('gateway of last')) {
      return 'default_route';
    }
    return null;
  }

  static String _conceptAnswer(String key) {
    switch (key) {
      case 'routing':
        return 'Static routes are fine for one router or a single path - simple '
            'and predictable. OSPF is better once you have two or more routers: '
            'it learns the paths, converges around a failed link, and you stop '
            'hand-writing every network. For a graded lab with 2+ routers I '
            'would pick OSPF (single area 0).';
      case 'trunk':
        return 'An access port belongs to a single VLAN and faces an end device '
            '(PC, printer). A trunk carries several VLANs at once and faces '
            'another switch or a router. So: access ports for the PCs, a trunk '
            'between the switches.';
      case 'dhcp':
        return 'If DHCP is not handing out addresses, check three things: the '
            'pool network/mask matches the interface, the pool default gateway '
            'is the router LAN IP, and for a remote LAN you need "ip '
            'helper-address <server>" on that router interface.';
      case 'dns':
        return 'Point every client at the DNS server IP (set it on the DHCP pool '
            'or statically on the PC), then add A records on the server for the '
            'names you want to resolve.';
      case 'vlan':
        return 'Create the VLAN on the switch, put the user ports in it as access '
            'ports, and trunk the uplink so the VLAN reaches the rest of the '
            'network. Hosts in different VLANs need a router or an L3 switch to '
            'talk to each other.';
      case 'two_routers':
        return 'Connect two routers either with a serial link (s0/0/0 on both '
            'ends, clock rate on the DCE side) or with an Ethernet /30 transit '
            'link. Give each LAN its own subnet, then either add static routes '
            'or run OSPF.';
      case 'internet':
        return 'For internet access put a Cloud-PT or a firewall at the edge '
            'and give the router a default route toward it. The NAT itself '
            'is PAT overload on the WAN interface:\n'
            '1. Name the two sides: `ip nat inside` on the LAN interface, '
            '`ip nat outside` on the WAN one.\n'
            '2. Define the inside addresses that may go out: `access-list '
            '100 permit ip 192.168.1.0 0.0.0.255 any`.\n'
            '3. Tie them together: `ip nat inside source list 100 interface '
            'g0/1 overload`.\n'
            'One inside server that must stay reachable from the outside '
            'gets a static mapping instead: `ip nat inside source static '
            'tcp 192.168.1.10 80 interface g0/1 80`.\n'
            'Verify with `show ip nat translations` and `show ip nat '
            'statistics` - translations piling up on the outside interface '
            'means it is working.';
      case 'acl':
        return 'Standard ACLs filter by source only - place them near the '
            'destination. Extended ACLs filter by source, destination, protocol '
            'and port - place them near the source. Remember the implicit "deny '
            'any" at the end.';
      case 'subnet':
        return 'Give each LAN its own subnet with the router holding the first '
            'usable address (.1) as the gateway. A /24 gives 254 hosts; a /30 is '
            'the usual choice for a point-to-point link between two routers.';
      case 'stp':
        return 'Spanning tree breaks Layer-2 loops by blocking redundant '
            'ports. One root bridge is elected (lowest bridge ID), then every '
            'other switch keeps one root port and each segment one designated '
            'port. Check with `show spanning-tree` and find the blocked port by '
            'walking the topology towards the root.';
      case 'etherchannel':
        return 'EtherChannel bundles up to 8 same-speed links into one logical '
            'link. Match the settings on both ends (mode, allowed VLANs, speed) '
            'or the bundle stays down: `channel-group 1 mode active` with LACP '
            'on both sides, then verify with `show etherchannel summary` (flag '
            'SU = in use).';
      case 'mtu':
        return 'TCP MSS is the payload size that fits the path MTU minus the '
            'IP+TCP headers. A tunnel adds overhead, so set the inside MSS with '
            '`ip tcp adjust-mss 1360` on the tunnel interface when MTU 1500 '
            'breaks. Symptoms of an MSS/MTU problem: small pings work, large '
            'pings and logins hang.';
      case 'tcp':
        return 'A TCP session is SYN, SYN-ACK, ACK. Retransmissions mean an '
            'unacknowledged segment was resent (loss, congestion or a broken '
            'return path); duplicate ACKs hint at one dropped segment, while a '
            'zero-window says the receiver is full. Check RTT and window '
            'scaling before blaming the application.';
      case 'qos':
        return 'Classify first, then queue: mark at the edge (DSCP EF for '
            'voice, AF41 for video), trust DSCP on the uplinks, and give the '
            'latency-sensitive classes a priority queue while everything else '
            'shares a weighted queue. Policing drops, shaping delays - choose '
            'per direction.';
      case 'wireless':
        return 'Roaming is the client\'s decision: it moves when the new AP is '
            'better by about 10-15 dBm. Make sure the same SSID and security '
            'exist on every AP, keep 2.4 GHz on channels 1/6/11 and use 5 GHz '
            'for throughput. Sticky clients usually mean the coverage overlap is '
            'too small.';
      case 'ipv6':
        return 'IPv6 has no broadcast and no NAT. A router advertises prefixes '
            'with RA, and hosts can self-configure with SLAAC; if you want a '
            'managed DHCPv6 address, set the RA flags M/O. Verify with `show '
            'ipv6 interface brief` and `show ipv6 route`.';
      case 'ospf_internals':
        return 'In a broadcast segment OSPF elects a DR and BDR to cut the '
            'number of adjacencies; everyone else stays in 2-WAY with them. Set '
            'the router-id and interface priorities deliberately. `show ip ospf '
            'neighbor` shows the state, `show ip ospf database` the LSAs.';
      case 'eigrp':
        return 'EIGRP picks routes by composite metric (bandwidth and delay '
            'by default) and keeps a feasible successor for instant '
            'failover. Configuring it (classic mode - the AS number must '
            'match on every router):\n'
            '1. `router eigrp 100`.\n'
            '2. `network 10.1.0.0 0.0.0.255` - the wildcard mask, not the '
            'subnet mask.\n'
            '3. `passive-interface g0/0` on interfaces with no EIGRP '
            'neighbour (or `passive-interface default`, then `no '
            'passive-interface s0/0/0` for the WAN link).\n'
            'Verify with `show ip eigrp neighbors` and `show ip route '
            'eigrp` - the neighbour must be up before any route appears.';
      case 'bgp':
        return 'BGP chooses by weight, then local preference, then AS-path '
            'length, then origin, then MED. Basic eBGP between two '
            'routers:\n'
            '1. `router bgp 65001` - your AS number.\n'
            '2. `neighbor 10.0.0.2 remote-as 65002` - the peer address and '
            'its AS; the two routers must be able to ping each other '
            'first.\n'
            '3. `network 192.168.1.0 mask 255.255.255.0` - only prefixes '
            'already in the routing table get advertised.\n'
            'Verify with `show ip bgp summary`: State/PfxRcd should show a '
            'prefix count, not Idle or Active. Packet Tracer supports this '
            'basic eBGP session.';
      case 'default_route':
        return 'A default route (0.0.0.0/0) is the gateway of last resort. '
            'Static: `ip route 0.0.0.0 0.0.0.0 <next-hop>`. In OSPF inject it '
            'with `default-information originate`; in EIGRP or BGP redistribute '
            'it. Nothing more specific may exist, or that wins instead.';
      default:
        return 'Tell me the platform and the symptom and I\'ll pin it '
            'down. Useful shape for any networking problem: (1) what changed '
            'last, (2) what is the exact symptom and scope (one host, one '
            'VLAN, one direction?), (3) work up the stack - link, addressing, '
            'routing, then service - and check each with one command before '
            'moving on.';
    }
  }

  // --- answers ------------------------------------------------------------

  static String _buildAnswer(
    NetworkIntent plan,
    List<String> suggestions,
    String originalAsk, {
    String opening = '',
    NetworkIntent? previousPlan,
    String target = 'packet-tracer',
    int seed = 0,
    String tone = '',
    bool concise = false,
  }) {
    final routers = plan.nodes.where((n) => n.type == 'router').length;
    final switches = plan.nodes.where((n) => n.type == 'switch').length;
    final statedTotal = _statedDeviceTotal(originalAsk);
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      counts[node.type] = (counts[node.type] ?? 0) + 1;
    }
    final types = counts.keys.toList()..sort(_byDeviceOrder);
    final parts = <String>[
      for (final type in types)
        HumanLanguage.count(counts[type]!, _deviceLabel(type)),
    ];

    final sb = StringBuffer();
    // A capability the offline service model cannot deliver is stated in the
    // answer that describes the plan, not only in a ledger card: the GUI
    // stress run asked for Active Directory and DHCP failover and got a lab
    // description that never said either was unsupported.
    final unsupported = UnsupportedServiceCapabilities.namedIn(originalAsk);
    if (unsupported.isNotEmpty) {
      sb
        ..writeln(
          'I can plan the hardware, but not '
          '${HumanLanguage.list(unsupported)}: this is not implemented by '
          'the offline service model or the Packet Tracer server generator, '
          'and the plan below does not claim it.',
        )
        ..writeln();
    }
    if (opening.trim().isNotEmpty) {
      sb
        ..writeln(opening)
        ..writeln();
    }
    // What changed since the last turn, so a follow-up reads as a continuation
    // of one conversation rather than a fresh description of a lab. The
    // opener is one of a few equivalent wordings, picked by the same
    // conversation seed as the rest of the chat's variety.
    final delta = NetworkIntent.planChangeSummary(previousPlan, plan);
    if (delta.isNotEmpty) {
      sb
        ..writeln(
          '${_pick(const ["Here's what changed:", 'Since last time:', 'I updated it:'], seed)} $delta.',
        )
        ..writeln();
    }
    // The total is stated as well as the breakdown, so the number the user
    // reads here is the same number the build card and the .pkt report. A
    // summary that only listed the parts left nothing to compare against a
    // card that said "2 device(s), 0 link(s)".
    sb.writeln(
      "Here's the lab: ${parts.isEmpty ? 'no devices' : HumanLanguage.list(parts)}"
      ' — ${HumanLanguage.count(plan.nodes.length, 'device')} in total.',
    );
    if (statedTotal != null && statedTotal != plan.nodes.length) {
      sb.writeln(
        "Your brief says $statedTotal devices but this plan has "
        '${plan.nodes.length}. I haven\'t guessed which to drop - confirm the '
        'counts before building.',
      );
    }
    // A brief that named only servers gets the gear a person would draw to
    // connect them. Say so: three extra devices appearing without a word is
    // as confusing as the blocked build it replaced.
    final addedGear = <String>[
      for (final node in plan.nodes)
        if (node.type == 'router') node.name,
      for (final node in plan.nodes)
        if (node.type == 'switch') node.name,
    ];
    final mentionsGear = RegExp(
      r'\b(?:routers?|switches?)\b',
      caseSensitive: false,
    ).hasMatch(originalAsk);
    if (!mentionsGear &&
        addedGear.isNotEmpty &&
        plan.nodes.any((node) => node.type == 'server')) {
      final router = plan.security.aaaRouter;
      sb.writeln(
        'I added ${HumanLanguage.list(addedGear)} to connect them'
        '${plan.security.aaa && router != null ? '; the AAA logins are '
                  'applied on $router' : ''}.',
      );
    }
    sb.writeln(_inventoryLine(plan));
    // Link count and routing share one sentence so the numbers in this
    // paragraph match the build card and the .pkt report without a revision
    // hash the user cannot check.
    sb.writeln(
      '${HumanLanguage.count(plan.links.length, 'link')}'
      '${plan.routing.trim().isEmpty ? '' : ', running ${plan.routing.toLowerCase() == 'static' ? 'static routing' : plan.routing.toUpperCase()}'}.',
    );
    if (plan.addressing.isNotEmpty) {
      sb.writeln(
        'Addressing: ${plan.addressing.take(6).map((a) => '${a.node} ${a.iface} is ${a.ipCidr}').join(', ')}'
        '${plan.addressing.length > 6 ? ' ...' : ''}',
      );
    }
    // Which server does what, in one line. A brief that names roles and a
    // count can be read two ways ("2 servers ... and an HTTP server"); this
    // shows the reading the plan took, so a wrong guess is visible and easy
    // to correct instead of hiding behind a device count.
    final serverRoles = <String>[
      for (final node in plan.nodes)
        if (node.type == 'server' && node.services.isNotEmpty)
          '${node.name} runs ${_serviceSentence(node.services)}',
    ];
    if (serverRoles.isNotEmpty) {
      // Four is as many as fits in a readable sentence; a big server farm
      // says how many more it has instead of running on for a paragraph.
      final shown = serverRoles.take(4).toList();
      final extra = serverRoles.length - shown.length;
      sb.writeln(
        'Server roles: ${HumanLanguage.list(shown)}'
        '${extra > 0 ? ', plus $extra more' : ''}.',
      );
    }
    final advice = <String>[];
    if (plan.routing == 'static' && routers > 1) {
      advice.add(
        '- With more than one router, OSPF is usually easier than '
        'hand-written static routes - say "use ospf" to switch.',
      );
    }
    if (switches > 1) {
      // Advice has to describe the plan that will actually be built: telling
      // the user to trunk a link that is not in the plan sends them looking
      // for a cable that does not exist.
      final switchNames = plan.nodes
          .where((n) => n.type == 'switch')
          .map((n) => n.name.toLowerCase())
          .toSet();
      final trunk = plan.links.any(
        (l) =>
            switchNames.contains(l.a.toLowerCase()) &&
            switchNames.contains(l.b.toLowerCase()),
      );
      if (trunk) {
        advice.add(
          '- Make the switch-to-switch cable a trunk and leave the '
          'device ports as access ports.',
        );
      } else {
        advice.add(
          '- The switches are not cabled to each other in this plan, '
          'so there is no trunk yet - say "add a trunk between the '
          'switches" and I\'ll add the link as well as the config.',
        );
      }
    }
    if (!plan.security.requested) {
      advice.add(
        '- If this is a secure/graded lab, add port security on the '
        'user ports plus an ACL or VPN - I can plan those too.',
      );
    }
    // A "shorter answers" preference drops the suggestions block - the lab
    // description and the build path stay; the unsolicited extras go. The
    // blocking findings never go: they are the reason the build button is
    // off, and a warning is never trimmed for style.
    if (advice.isNotEmpty && !concise) {
      sb.writeln();
      sb.writeln(
        _pick(const [
          'Worth doing:',
          'While you are at it:',
          'Two thoughts:',
        ], seed),
      );
      for (final line in advice) {
        sb.writeln(line);
      }
    }
    // The findings that hold the build card back, stated as the same list the
    // card shows, so the advice and the disabled button tell one story.
    final blocking = _blocking(plan, target);
    if (blocking.isNotEmpty) {
      sb.writeln();
      sb.writeln('Fix these first:');
      for (final issue in blocking.take(6)) {
        sb.writeln('- ${HumanLanguage.finding(issue.severity, issue.message)}');
      }
      if (blocking.length > 6) {
        sb.writeln('- ...and ${blocking.length - 6} more.');
      }
    } else if (suggestions.isNotEmpty && !concise) {
      sb.writeln();
      sb.writeln('Worth knowing:');
      for (final s in suggestions.take(6)) {
        sb.writeln('- $s');
      }
    }
    sb.writeln();
    if (blocking.isNotEmpty) {
      // Saying "press Build" here while the card below refuses to build is
      // the dead end the user reported. Name the blocker and the way out.
      if (ValidatorService.isPacketTracerTarget(target) &&
          plan.nodes.length > ValidatorService.packetTracerMaxDevices) {
        sb.writeln(
          'One size limit is in the way: this app can\'t build more than '
          '${ValidatorService.packetTracerMaxDevices} devices in a live '
          'Packet Tracer session (or '
          '${ValidatorService.packetTracerOfflineMaxDevices} offline). Tell '
          'me which device counts and unsupported models to keep - repeating '
          '"fix the plan" won\'t clear it.',
        );
      } else {
        sb.writeln(
          'The build button stays off until those are cleared. Tell me what '
          'to change, or edit the plan in the network inspector, and it '
          'unlocks.',
        );
      }
      return sb.toString();
    }
    sb.writeln(
      concise
          ? '"Build the .pkt" below compiles this plan offline and reports '
                'what the read-back verified.'
          : _pickTone(
              tone,
              const [
                'When you\'re ready, press "Build the .pkt" on this reply. It '
                    'compiles the plan into a real file offline - no Packet '
                    'Tracer and no API key - and I\'ll report what the '
                    'read-back verified.',
                'Happy with it? "Build the .pkt" below compiles the file on '
                    'this device and reports what the read-back verified.',
                'Say the word or press "Build the .pkt" and I\'ll write the '
                    'file offline, then check it matches this plan.',
              ],
              seed,
              casual: const [
                'Good to go? Hit "Build the .pkt" and I\'ll write the file '
                    'right here, then tell you exactly what checked out.',
                'Whenever you\'re happy - "Build the .pkt" below, and I\'ll '
                    'report what the read-back verified.',
              ],
              formal: const [
                'When ready, press "Build the .pkt" below; the file is '
                    'compiled offline and the read-back result is reported.',
                'Approve with "Build the .pkt" - the file is written on this '
                    'device and verified by read-back.',
              ],
            ),
    );
    return sb.toString();
  }

  static int? _statedDeviceTotal(String text) {
    if (text.trim().isEmpty) return null;
    final patterns = [
      RegExp(
        r'\b(\d{1,4})[-\s]*devices?\s+'
        r'(?:design|lab|network|topology)\b',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(?:exactly|total\s+of)\s+(\d{1,4})\s+devices?\b',
        caseSensitive: false,
      ),
      RegExp(
        r'\b(\d{1,4})\s+devices?\s+(?:in\s+total|overall|in\s+all)\b',
        caseSensitive: false,
      ),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      final value = int.tryParse(match?.group(1) ?? '');
      if (value != null && value > 0) return value;
    }
    return null;
  }

  /// Keep an inventory readable when a malformed or stress-test plan is far
  /// larger than the Packet Tracer builder can accept. Small labs still show
  /// every exact name, so ordinary plans retain their useful detail.
  static String _inventoryLine(NetworkIntent plan) {
    if (plan.nodes.length <= ValidatorService.packetTracerMaxDevices) {
      return 'Devices: ${plan.nodes.map((n) => n.name).join(', ')}.';
    }
    final byType = <String, List<String>>{};
    for (final node in plan.nodes) {
      byType.putIfAbsent(node.type, () => <String>[]).add(node.name);
    }
    final entries = byType.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final groups = <String>[];
    for (final entry in entries.take(10)) {
      final names = entry.value.take(4).join(', ');
      final more = entry.value.length > 4
          ? ', plus ${entry.value.length - 4} more'
          : '';
      groups.add(
        '${HumanLanguage.pluralize(_deviceLabel(entry.key))} '
        '(${entry.value.length}): $names$more',
      );
    }
    final extraTypes = entries.length > 10
        ? '; ${entries.length - 10} more device types omitted'
        : '';
    return 'By type: ${groups.join('; ')}$extraTypes.';
  }

  static String _serviceSentence(List<String> services) => HumanLanguage.list([
    for (final service in services) DomainVocabulary.serviceRoleLabel(service),
  ]);

  /// The words a person uses for a device type, singular.
  static const _deviceLabels = <String, String>{
    'router': 'router',
    'switch': 'switch',
    'pc': 'PC',
    'server': 'server',
    'printer': 'printer',
    'wireless': 'access point',
    'phone': 'IP phone',
    'laptop': 'laptop',
    'firewall': 'firewall',
    'cloud': 'cloud',
    'wlc': 'wireless controller',
    'tablet': 'tablet',
    'smartphone': 'smartphone',
    'hub': 'hub',
    'modem': 'modem',
    'cable-modem': 'cable modem',
    'meraki-server': 'Meraki server',
    'iot': 'IoT device',
    'mcu': 'MCU',
  };

  static String _deviceLabel(String type) {
    final key = type.trim().toLowerCase();
    final known = _deviceLabels[key];
    if (known != null) return known;
    final spaced = type.replaceAll(RegExp(r'[-_]+'), ' ').trim();
    return spaced.isEmpty ? 'device' : spaced;
  }

  /// The order a lab is normally described in: the gear that carries the
  /// network first, then what is plugged into it.
  static const _deviceOrder = <String>[
    'router',
    'switch',
    'pc',
    'server',
    'printer',
    'wireless',
    'phone',
    'laptop',
    'firewall',
    'cloud',
    'wlc',
    'tablet',
    'smartphone',
  ];

  static int _byDeviceOrder(String a, String b) {
    final ai = _deviceOrder.indexOf(a);
    final bi = _deviceOrder.indexOf(b);
    if (ai != bi) {
      if (ai < 0) return 1;
      if (bi < 0) return -1;
      return ai.compareTo(bi);
    }
    return a.compareTo(b);
  }

  /// The answer when there is nothing to parse. The three example briefs
  /// and the three completing questions are ALREADY on this reply as
  /// tappable chips ([_exampleReplies] and [_vagueQuestions]), so the prose
  /// names one example and the shape of a complete plan instead of
  /// repeating every chip as a numbered list - the wall of text that made
  /// the vague reply read like a form.
  static String _vagueAnswer(
    String originalAsk, {
    String tone = '',
    bool concise = false,
  }) {
    final trimmedAsk = originalAsk.trim();
    final isQuestionAsk =
        trimmedAsk.contains('?') ||
        trimmedAsk.contains('؟') ||
        RegExp(
          r'^(?:what|why|how|when|where|which|who|can|could|would|should|is|are|do|does|did)\b',
          caseSensitive: false,
        ).hasMatch(trimmedAsk);
    if (trimmedAsk.isNotEmpty && !isQuestionAsk) {
      return 'Tell me what to add to "$trimmedAsk" (devices, routing, or a question), or pick an example below.';
    }
    if (concise) {
      return 'Tell me the devices and routing you want (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or pick an example below.';
    }
    return _pickTone(
      tone,
      const [
        'Tell me the devices and routing you want (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or pick an example below.',
      ],
      0,
      casual: const [
        'Tell me what gear and routing you want (like "2 routers, 1 switch and 4 PCs with OSPF"), or tap an example below!',
      ],
      formal: const [
        'Please specify the devices and routing you require (for example, "2 routers, 1 switch and 4 PCs with OSPF"), or select an example below.',
      ],
    );
  }

  /// The short Arabic opener answer: honest, in the user's language, without
  /// pretending to have parsed a plan request it cannot read.
  static const _vagueAnswerAr =
      'أنا هنا - أخبرني ماذا تريد أن تبني أو اسألني سؤالاً عن الشبكات '
      '(بالعربية أو الإنجليزية)، وسأجاوِبك دون اتصال.\n\n'
      'استخدم أسماء الأجهزة بالإنجليزية، مثلاً: "2 routers, 1 switch and '
      '4 PCs with OSPF".';

  /// The Arabic framing line prepended to English technical answers: device
  /// commands really are English, and saying so beats a wall of unexplained
  /// English.
  static const _arabicLead =
      'أوامر الأجهزة إنجليزية، لذا سأشرح بالإنجليزية - واطلب توضيح أي خطوة '
      'وسأعيدها بالعربية.';

  /// The Arabic reply when nothing near the question matches. It leads with
  /// the next useful move, never with a statement about what the assistant
  /// does or does not hold: the user asked for help, not a coverage report.
  static const _arabicMissing =
      'سآخذك إلى أقرب ما لديّ: سمِّ الجهاز أو البروتوكول أو العَرَض (مثلاً '
      '"how do OSPF areas work") وسأتابع من هناك. وإذا كانت المشكلة أمامك '
      'الآن، صف ما تراه وسأبدأ من أول فحص.';

  /// A question about the standing plan's own inventory - its devices, links
  /// or addressing - answered from the plan itself.
  static String? _planInventoryAnswer(String t, NetworkIntent plan) {
    if (RegExp(
      r'\b(?:show|list|what|which)\s+(?:are\s+the\s+)?devices\b',
    ).hasMatch(t)) {
      final b = StringBuffer()
        ..writeln(
          '**Devices in `${plan.projectName}` (${plan.nodes.length} total)**',
        )
        ..writeln();
      for (final node in plan.nodes.take(40)) {
        final model = node.model == null || node.model!.isEmpty
            ? ''
            : ' · ${node.model}';
        b.writeln('- `${node.name}` (${node.type}$model)');
      }
      if (plan.nodes.length > 40) {
        b.writeln('- …and ${plan.nodes.length - 40} more devices.');
      }
      return b.toString().trimRight();
    }
    if (RegExp(
      r'\b(?:show|list|what)\s+(?:are\s+the\s+)?(?:links|connections|cables)\b',
    ).hasMatch(t)) {
      if (plan.links.isEmpty) {
        return 'No links are defined in `${plan.projectName}` yet.';
      }
      final b = StringBuffer()
        ..writeln(
          '**Links in `${plan.projectName}` (${plan.links.length} total)**',
        )
        ..writeln();
      for (final link in plan.links.take(40)) {
        b.writeln('- `${link.a}` ${link.aIf} <-> `${link.b}` ${link.bIf}');
      }
      if (plan.links.length > 40) {
        b.writeln('- …and ${plan.links.length - 40} more links.');
      }
      return b.toString().trimRight();
    }
    if (RegExp(
      r'\b(?:show|list|what)\s+(?:are\s+the\s+)?(?:ips?|ip\s+addresses|interfaces|addressing)\b',
    ).hasMatch(t)) {
      final dhcpNodes = [
        for (final node in plan.nodes)
          if ((node.serviceRules['addressing'] as Map?)?['mode'] == 'dhcp')
            node.name,
      ];
      if (plan.addressing.isEmpty && dhcpNodes.isEmpty) {
        return 'No IP addressing entries are recorded in `${plan.projectName}` yet.';
      }
      final b = StringBuffer()
        ..writeln('**Addressing in `${plan.projectName}`**')
        ..writeln();
      for (final addr in plan.addressing.take(40)) {
        b.writeln('- `${addr.node}` ${addr.iface}: `${addr.ipCidr}`');
      }
      if (plan.addressing.length > 40) {
        b.writeln('- …and ${plan.addressing.length - 40} more addresses.');
      }
      if (dhcpNodes.isNotEmpty) {
        b.writeln(
          '- DHCP clients (${dhcpNodes.length}): ${dhcpNodes.join(', ')}',
        );
      }
      return b.toString().trimRight();
    }
    final askedDevice = PlanDeviceExplainer.namedDevice(t, plan);
    if (askedDevice != null &&
        RegExp(
          r'\b(?:tell\s+me\s+about|describe|inspect|explain|what\s+is|what\s+are|gateway|ip\b|configured|details|info)\b',
        ).hasMatch(t)) {
      return PlanDeviceExplainer.explain(plan, askedDevice);
    }
    return null;
  }

  /// The reply to a real question the exact readers did not match.
  ///
  /// English is answered by [_uncovered]: the entry the question names, the
  /// method for a fault, or the nearest ground - and never a line about what
  /// the assistant does not cover. Arabic keeps the reply it had: the
  /// question is matched against [_topicCatalog], the nearest topics are
  /// named with their sample questions as quick replies, and with nothing
  /// near the honest line stays. Every sample is a question the offline path
  /// really answers, so a tap is never a dead end.
  static AssistantReply _missingReply(
    String t, {
    required String rawText,
    required bool arabic,
    required String opening,
    NetworkIntent? plan,
  }) {
    if (!arabic) {
      return _uncovered(rawText: rawText, t: t, plan: plan, opening: opening) ??
          AssistantReply(_join(opening, _vagueAnswer(t)), intent: 'missing');
    }
    final near = _nearTopics(t);
    if (near.isEmpty) {
      final contextualCues =
          plan != null &&
          plan.nodes.isNotEmpty &&
          RegExp(
            r'\b(?:error|warning|fix|edit|change|file|pkt|subnet|vlan|dhcp|ospf|config|gateway|ip)\b',
          ).hasMatch(t);
      final baseChips = contextualCues
          ? const ['Check the plan for errors', 'Show devices', 'Show IPs']
          : _nextStepsFor(plan, help: true).take(3).toList();
      return AssistantReply(
        _join(opening, _arabicMissing),
        // help: true - a gap answer must not advertise a build; the plan is
        // context for the question, not an offer.
        quickReplies: [
          ...baseChips,
          if (baseChips.isNotEmpty) 'Not what I meant?',
        ],
        intent: 'missing',
      );
    }
    final b = StringBuffer()
      ..writeln('Here is the ground that fits best. Which one is closest?')
      ..writeln();
    for (final entry in near) {
      b.writeln('- ${entry.topic}');
    }
    return AssistantReply(
      _join(opening, '$_arabicLead\n\n${b.toString().trimRight()}'),
      quickReplies: [
        for (final entry in near.take(3)) entry.sample,
        'Not what I meant?',
      ],
      intent: 'missing',
    );
  }

  // --- uncovered asks, and the last answer continued -----------------------

  /// The chips that continue any entry the retrieval index answered with.
  /// Each one is a follow-up [DialogueFollowup] reads, so a tap continues the
  /// answer instead of starting over.
  static const List<String> _followUpChips = [
    'Why?',
    'Give me the commands',
    'How do I verify it?',
    'Simpler',
    'More detail',
  ];

  /// Samples from [_topicCatalog], for a reply that has nothing nearer to
  /// offer. Each is a question the offline path answers (enforced by test).
  static const List<String> _catalogSamples = [
    'How do I configure SSH on a switch',
    'What is router-on-a-stick',
    'Request timed out when pinging across routers',
  ];

  /// The reply for an English message with networking in it that none of the
  /// exact readers matched. This is the end of the line for an uncovered
  /// ask, and it is not a dead end:
  ///
  /// 1. a follow-up with nothing to continue is asked what it refers to;
  /// 2. a fault gets the playbook that fits it, or the method for narrowing
  ///    one that fits nothing yet ([NetworkingTriage.unmatched]);
  /// 3. a question that names an entry gets that entry;
  /// 4. otherwise the nearest entries are offered as chips beside a question
  ///    that would narrow the ask.
  ///
  /// What it never says is that the question is outside some body of
  /// material. The user asked for help, not for a coverage report. A message
  /// with no networking in it at all gets the scope decline instead.
  static AssistantReply? _uncovered({
    required String rawText,
    required String t,
    required NetworkIntent? plan,
    required String opening,
  }) {
    if (t.trim().isEmpty) return null;
    final fault = FaultReport.isReport('$rawText\n$t');
    final followUp = DialogueFollowup.read(rawText);
    if (!followUp.isNone) {
      // "hmm" or "and 2 switches" with nothing before them is an opener or
      // a lab continuation, not a follow-up; the ordinary reply is right.
      if ((followUp.kind == FollowUpKind.retry && followUp.bare) ||
          DialogueFollowup.isCountedAspect(followUp)) {
        return null;
      }
      // A follow-up gets here only when there was no answer to continue
      // ([_resumeLastAnswer] runs first). Its own words get one chance
      // before it is asked what it refers to: "what about the routers and
      // switches?" is about routers and switches.
      if (followUp.kind == FollowUpKind.aspect) {
        final own = _ownAnswer(followUp.aspect, plan: plan);
        if (own != null) return own;
      }
      // Nothing to continue is a question, never a refusal: the message is
      // networking dialogue that lost its thread. With a lab on the table
      // the lab is the most likely subject, so it is offered by name.
      final hasLab = plan != null && plan.nodes.isNotEmpty;
      final question = followUp.kind == FollowUpKind.retry
          ? _retryQuestion
          : hasLab
          ? 'Which part of this lab should ${_followUpFocus(followUp.kind)} '
                'focus on?'
          : 'About which part? Name the device or the protocol and I\'ll '
                'take it from there.';
      return AssistantReply(
        _join(opening, question),
        questions: [question],
        quickReplies: hasLab
            ? [
                for (final node in plan.nodes.take(4)) 'Explain ${node.name}',
                'Not what I meant?',
              ]
            : const [
                'What is OSPF?',
                'How do I configure SSH on a switch',
                'Not what I meant?',
              ],
        intent: 'missing',
      );
    }
    final understood = NetworkingLanguage.understand(
      KnowledgeIndex.correctTypos(CasualEnglish.canonical(t)),
    );
    // A lab brief with a question attached ("2 routers and 4 switches, where
    // do I start?") is not a topic search: the goal is what is missing, and
    // the nearest entries would be the devices the user has just counted.
    if (_deviceCount.hasMatch(t) && !fault) {
      final question = EnglishNetworkingHelp.clarification(t);
      return AssistantReply(
        _join(opening, question),
        questions: [question],
        quickReplies: [..._exampleReplies, 'Not what I meant?'],
        intent: 'missing',
      );
    }
    final named = KnowledgeIndex.named(understood, fault: fault);
    if (named != null) {
      return AssistantReply(
        _join(opening, _renderHit(named, understood)),
        quickReplies: [..._followUpChips, ..._nextStepsFor(plan, help: true)],
        intent: 'howto',
      );
    }
    if (fault) {
      // Two or more playbooks each name part of the report, with a real
      // symptom phrase and most of what was said: they are offered, because
      // the user can tell which one is theirs at a glance.
      final candidates =
          KnowledgeIndex.search(
                understood,
                kind: KnowledgeKind.playbook,
                limit: 4,
              )
              .where(
                (hit) =>
                    hit.named &&
                    hit.score >= 6 &&
                    hit.coverage >= 0.6 &&
                    hit.phrase.length >= 8,
              )
              .toList();
      if (candidates.length >= 2) {
        final b = StringBuffer()..writeln('That reads like one of these:');
        for (final hit in candidates) {
          b.writeln('- **${hit.title}** - ${_oneLine(hit)}');
        }
        b
          ..writeln()
          ..writeln(
            'Pick the closest one, or tell me the scope (one device, one '
            'VLAN, or everything) and I\'ll narrow it:',
          );
        return AssistantReply(
          _join(opening, b.toString().trimRight()),
          quickReplies: [
            for (final hit in candidates) KnowledgeIndex.sampleQuestion(hit),
          ],
          intent: 'howto',
        );
      }
      return AssistantReply(
        _join(opening, NetworkingTriage.unmatched(understood)),
        quickReplies: _nextStepsFor(plan, help: true),
        intent: 'howto',
      );
    }
    // The nearest ground, from the corpus index and from the sample
    // questions that are traced to real answers. Each line names the entry
    // and says what it is about; each chip asks for it.
    final hits = KnowledgeIndex.suggest(understood);
    final entries = _nearTopics(t);
    final offers = <String>[];
    for (final sample in [
      for (final hit in hits) KnowledgeIndex.sampleQuestion(hit),
      for (final entry in entries) entry.sample,
    ]) {
      if (offers.length >= 4) break;
      if (!offers.contains(sample)) offers.add(sample);
    }
    if (offers.isNotEmpty) {
      // ANSWER FIRST: the nearest entry is not a coverage report, it is the
      // best ground the question has. Lead with its one-line substance, then
      // ask the ONE detail that decides which branch the user needs. The
      // rest of the near entries stay as chips, not as a wall of text.
      final b = StringBuffer();
      if (hits.isNotEmpty) {
        final lead = _oneLine(hits.first);
        b.writeln('**${hits.first.title}**${lead.isEmpty ? '' : ' - $lead'}');
        b.writeln();
      }
      final samples = [
        for (final hit in hits.skip(hits.isEmpty ? 0 : 1))
          '**${hit.title}** - ${_oneLine(hit)}',
        for (final entry in entries.take(2))
          '**${entry.topic}** - for example: "${entry.sample}"',
      ];
      if (samples.isNotEmpty) {
        b.writeln(samples.take(3).join('\n'));
        b.writeln();
      }
      b.writeln(
        'Which part do you need - how it works, the configuration, or the '
        'fault? Name the device, protocol or symptom and I\'ll go straight '
        'to that part.',
      );
      return AssistantReply(
        _join(opening, b.toString().trimRight()),
        quickReplies: [...offers, 'Not what I meant?'],
        intent: 'missing',
      );
    }
    // Nothing near. A message with no networking in it at all is outside
    // what this assistant does, and the scope decline is the honest answer.
    // The test is whether an entry was NAMED: a shared ordinary word
    // ("set up an email campaign") is not networking.
    final nearest = KnowledgeIndex.search(understood, limit: 1).firstOrNull;
    if (!ScopeGate.isNetworking(t) &&
        (nearest == null || !nearest.named || nearest.score < 5)) {
      return AssistantReply(
        _join(
          opening,
          ScopeGate.declineFor(rawText.trim().isNotEmpty ? rawText : t),
        ),
        quickReplies: const [
          'Plan a network for 10 employees on two floors',
          'What is better, OSPF or static routing?',
        ],
        intent: 'offtopic',
      );
    }
    // A networking message with no near entry is one answer away.
    final question = EnglishNetworkingHelp.clarification(t);
    return AssistantReply(
      _join(opening, question),
      questions: [question],
      quickReplies: [..._catalogSamples, 'Not what I meant?'],
      intent: 'missing',
    );
  }

  /// What a follow-up is asking for, in a sentence: "the example", "the
  /// commands", "the check".
  static String _followUpFocus(FollowUpKind kind) => switch (kind) {
    FollowUpKind.example => 'the example',
    FollowUpKind.commands => 'the commands',
    FollowUpKind.verify => 'the check',
    FollowUpKind.why => 'the explanation',
    FollowUpKind.aspect => 'that',
    FollowUpKind.longer => 'the detail',
    FollowUpKind.shorter || FollowUpKind.simpler => 'the shorter version',
    FollowUpKind.retry || FollowUpKind.tone || FollowUpKind.none => 'that',
  };

  /// The gap answer followed by the standing lab, named device by device:
  /// when the reply is still a question, the lab's own devices are ground
  /// the reply does not name by itself.
  static AssistantReply _withLabLine(AssistantReply gap, NetworkIntent? plan) {
    if (plan == null || plan.nodes.isEmpty || gap.intent != 'missing') {
      return gap;
    }
    return AssistantReply(
      '${gap.text}\n\nYour lab on the table: ${_labLine(plan)}. Name one of '
      'its devices (for example ${plan.nodes.first.name}) and I\'ll '
      'explain exactly what it does there.',
      questions: gap.questions,
      quickReplies: gap.quickReplies,
      intent: gap.intent,
    );
  }

  /// True when [text] names a kind of device a lab is made of.
  static final RegExp _deviceKind = RegExp(
    r'\b(?:routers?|switches?|pcs?|servers?|firewalls?|access\s+points?)\b',
  );

  /// What the words of an aspect follow-up answer by themselves ("and
  /// vlans?" is the VLAN answer), or null when they only mean something
  /// together with the topic before them. When the words name a kind of
  /// device and a lab stands, the answer also points at the lab's own ones.
  static AssistantReply? _ownAnswer(String words, {NetworkIntent? plan}) {
    final text = words.trim();
    if (text.isEmpty) return null;
    final answer = OfflineKnowledge.answerFor(text);
    if (answer == null || answer.trim().isEmpty) return null;
    final reply = AssistantReply(
      answer.trim(),
      quickReplies: [..._followUpChips, 'Not what I meant?'],
      intent: 'howto',
    );
    if (plan == null || !_deviceKind.hasMatch(text.toLowerCase())) {
      return reply;
    }
    return AssistantReply(
      '${reply.text}\n\nYour lab on the table: ${_labLine(plan)}. Name one of '
      'its devices (for example ${plan.nodes.first.name}) and I\'ll explain '
      'exactly what it does there.',
      quickReplies: [
        for (final node in plan.nodes.take(4)) 'Explain ${node.name}',
        'Not what I meant?',
      ],
      intent: 'howto',
    );
  }

  /// "Still red" with nothing behind the last answer to continue.
  static const String _retryQuestion =
      'Then that did not clear it, and what you see now is the evidence. '
      'Three things decide the next step:\n'
      '1. What exactly is on screen or in the output - the colour, the '
      'message, the line that looks wrong.\n'
      '2. What changed since it last worked - a cable, a command, a restart, '
      'a new device.\n'
      '3. How wide it is - one device, one link, one VLAN, or everything.\n\n'
      'Tell me those and I\'ll take it from there.';

  static String _renderHit(KnowledgeHit hit, String question) {
    final playbook = hit.playbook;
    if (playbook != null) return NetworkingPlaybooks.render(playbook);
    final fact = hit.fact;
    if (fact != null) return fact.answer;
    final tech = hit.topic;
    if (tech == null) return '';
    return NetworkingIntellect.renderTopic(question, tech);
  }

  /// One line about an entry, for the "closest to what you asked" list.
  static String _oneLine(KnowledgeHit hit) {
    final playbook = hit.playbook;
    if (playbook != null) return _firstSentence(playbook.meaning);
    final fact = hit.fact;
    if (fact != null) return _firstSentence(fact.answer);
    return hit.topic?.summary ?? '';
  }

  static String _firstSentence(String text) {
    final trimmed = text.trim();
    final stop = trimmed.indexOf('. ');
    final cut = stop < 0 || stop > 170 ? trimmed.length : stop + 1;
    return trimmed.substring(0, cut);
  }

  /// A follow-up turn, rendered against the topic of the answer before it.
  ///
  /// The topic is not stored anywhere; it is read back out of the
  /// conversation, the same way the user would: the last thing that was
  /// asked, resolved again by the same readers that answered it. That keeps
  /// the assistant stateless - a reopened conversation continues exactly
  /// where it stopped, with nothing new to persist.
  ///
  /// Returns null when the follow-up has nothing to continue (the last turn
  /// was a greeting, a lab description or a question of the assistant's own),
  /// so the turn is handled as an ordinary message.
  static AssistantReply? _resumeLastAnswer(
    String rawText, {
    required List<ChatMessage> history,
    required NetworkIntent? plan,
    required String target,
  }) {
    final followUp = DialogueFollowup.read(rawText);
    if (followUp.isNone) return null;
    // "and 2 switches" continues a lab, not an answer: the planner owns it.
    if (DialogueFollowup.isCountedAspect(followUp)) return null;
    if (followUp.kind == FollowUpKind.tone) {
      // The chat stores a typed tone preference the way its message menu
      // does. This is only reached if it did not.
      return const AssistantReply('Got it.', intent: 'ack');
    }
    // "And vlans?" is the VLAN answer; "and rstp?" the RSTP one. Words that
    // answer by themselves are answered by themselves, whatever was said
    // before - but only when they really do: "and the timers?" does not.
    if (followUp.kind == FollowUpKind.aspect) {
      final own = _ownAnswer(followUp.aspect, plan: plan);
      if (own != null) return own;
      // "What is <something>?" looks like a continuation and is a whole
      // question. With no answer of its own it is handled as one, below.
      if (followUp.standalone) return null;
    }
    final last = _lastAnsweredAsk(history, current: rawText);
    if (last == null) {
      // No earlier answer to continue, but a lab on the table: "the
      // commands" are the lab's own. That answer was the plan dump. "Give me
      // an example" stays what it was - a question about which part.
      final wantsCommands = followUp.kind == FollowUpKind.commands;
      return wantsCommands ? _planCommands(plan, target) : null;
    }
    final focus = _answerFocus(last.ask);
    final tech = focus.tech;
    final playbook = focus.playbook;
    final String? body = switch (followUp.kind) {
      FollowUpKind.shorter =>
        tech != null
            ? _shortVersion(tech)
            : playbook != null
            ? _shortPlaybook(playbook)
            : _condense(last.answer),
      FollowUpKind.simpler =>
        tech != null
            ? _plainVersion(tech)
            : playbook != null
            ? _shortPlaybook(playbook)
            : _condense(last.answer),
      FollowUpKind.longer =>
        tech != null
            ? NetworkingIntellect.renderAs(tech, 'what')
            : playbook != null
            ? NetworkingPlaybooks.render(playbook)
            : null,
      FollowUpKind.why =>
        tech == null ? null : NetworkingIntellect.renderAs(tech, 'why'),
      FollowUpKind.commands || FollowUpKind.example =>
        tech == null ? null : NetworkingIntellect.renderAs(tech, 'how'),
      FollowUpKind.verify =>
        tech == null || tech.verify.isEmpty ? null : _verifyVersion(tech),
      FollowUpKind.retry => _afterRetry(
        last.ask,
        tech: tech,
        playbook: playbook,
      ),
      FollowUpKind.aspect =>
        tech == null ? null : _aspectAnswer(followUp, tech),
      FollowUpKind.tone || FollowUpKind.none => null,
    };
    if (body == null || body.trim().isEmpty) return null;
    return AssistantReply(
      body,
      quickReplies: [
        ..._resumeChips(followUp.kind, hasEntry: tech != null),
        ..._nextStepsFor(plan, help: true),
      ],
      intent: 'howto',
    );
  }

  /// "Give me the commands" with a lab on the table and no earlier answer to
  /// continue: the commands are the lab's own, composed from its devices,
  /// addressing and routing. Null when the plan carries nothing to compose.
  static AssistantReply? _planCommands(NetworkIntent? plan, String target) {
    if (plan == null || plan.nodes.isEmpty) return null;
    final routing = plan.routing.toLowerCase();
    final routingTopic = routing.contains('ospf')
        ? 'ospf'
        : routing.contains('eigrp')
        ? 'eigrp'
        : 'static';
    final sections = <String>[];
    for (final topic in [routingTopic, if (plan.vlans.length > 1) 'vlan']) {
      final section = _groundedSection(topic, plan, target);
      if (section != null && section.trim().isNotEmpty) sections.add(section);
    }
    final addressing = _addressingCommands(plan);
    if (addressing != null) sections.add(addressing);
    if (sections.isEmpty) return null;
    return AssistantReply(
      'The commands for the lab on the table (${_labLine(plan)}), built from '
      'its own devices and addressing:\n\n'
      '${sections.join('\n\n')}\n\n'
      'For one device, name it ("explain R1"). To change the design, say '
      'the change ("use OSPF").',
      quickReplies: _nextStepsFor(plan, help: true),
      intent: 'howto',
    );
  }

  /// The plan's addressing as configuration: every router interface with its
  /// `ip address` line, and every host with the address, mask and gateway
  /// it is given. Nothing is invented - only interfaces the plan addressed
  /// appear.
  static String? _addressingCommands(NetworkIntent plan) {
    if (plan.addressing.isEmpty) return null;
    final kind = {
      for (final node in plan.nodes)
        node.name.toLowerCase(): node.type.toLowerCase(),
    };
    final routers = plan.addressing
        .where((a) => kind[a.node.toLowerCase()] == 'router')
        .toList();
    final hosts = plan.addressing
        .where(
          (a) =>
              kind[a.node.toLowerCase()] != 'router' &&
              kind[a.node.toLowerCase()] != 'switch' &&
              kind[a.node.toLowerCase()] != 'cloud',
        )
        .toList();
    final b = StringBuffer();
    if (routers.isNotEmpty) {
      var current = '';
      for (final a in routers.take(12)) {
        if (a.node.toLowerCase() != current) {
          current = a.node.toLowerCase();
          b
            ..writeln()
            ..writeln(current.toUpperCase());
        }
        final slash = a.ipCidr.indexOf('/');
        final ip = slash < 0 ? a.ipCidr : a.ipCidr.substring(0, slash);
        final prefix = slash < 0
            ? 24
            : int.tryParse(a.ipCidr.substring(slash + 1)) ?? 24;
        b
          ..writeln('interface ${a.iface}')
          ..writeln(' ip address $ip ${NetworkTools.prefixToMask(prefix)}')
          ..writeln(' no shutdown');
      }
    }
    if (hosts.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Hosts (Desktop > IP Configuration):');
      for (final a in hosts.take(10)) {
        final slash = a.ipCidr.indexOf('/');
        final ip = slash < 0 ? a.ipCidr : a.ipCidr.substring(0, slash);
        final prefix = slash < 0
            ? 24
            : int.tryParse(a.ipCidr.substring(slash + 1)) ?? 24;
        final gateway = routers
            .where((r) => NetworkTools.sameSubnet(r.ipCidr, a.ipCidr))
            .firstOrNull;
        final gatewayIp = gateway == null
            ? ''
            : ' gateway ${gateway.ipCidr.split('/').first}';
        b.writeln(
          '- ${a.node}: $ip ${NetworkTools.prefixToMask(prefix)}$gatewayIp',
        );
      }
      if (hosts.length > 10) b.writeln('- ... and ${hosts.length - 10} more');
    }
    final text = b.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// The last exchange that answered a real question: the user's ask and the
  /// answer that followed it. Acknowledgements, yes/no turns, earlier
  /// follow-ups and build requests are not topics and are stepped over; so
  /// is the turn being answered now ([current]), which the chat has already
  /// appended.
  static ({String ask, String answer})? _lastAnsweredAsk(
    List<ChatMessage> history, {
    required String current,
  }) {
    final now = current.trim().toLowerCase();
    for (var i = history.length - 1; i >= 0; i--) {
      final message = history[i];
      if (!message.isUser) continue;
      final text = message.text.trim().toLowerCase();
      if (text.isEmpty || text == now) continue;
      if (_isAck(text) || _isYes(text) || _isNo(text)) continue;
      if (DialogueFollowup.isFollowUp(message.text)) continue;
      if (NetworkingHelpReader.isFollowup(message.text)) continue;
      // A lab request ("add a PC", "2 routers and a switch") changes the
      // plan; it is not a topic a "why" or a "shorter" continues.
      if (_isChange(text) ||
          const {
            'build',
            'change',
            'addition',
          }.contains(NetworkIntent.classifyBrief(message.text))) {
        continue;
      }
      for (var j = i + 1; j < history.length; j++) {
        final reply = history[j];
        if (reply.isUser) break;
        if (reply.isError) continue;
        return (ask: message.text, answer: reply.text);
      }
      return (ask: message.text, answer: '');
    }
    return null;
  }

  /// What an earlier question was about, read with the same readers that
  /// answered it: the senior layer's own topic id first, then the concept
  /// layer's key, then the retrieval index.
  static ({NetworkTech? tech, DiagnosticPlaybook? playbook}) _answerFocus(
    String ask,
  ) {
    final t = KnowledgeIndex.correctTypos(
      NetworkingLanguage.understand(CasualEnglish.canonical(ask.toLowerCase())),
    );
    var id = NetworkingIntellect.answer(t)?.topic ?? '';
    // A comparison names two entries; the first is the one to continue. A
    // fact is not an entry to continue at all.
    if (id.contains('-vs-')) id = id.split('-vs-').first;
    if (id == 'fact') id = '';
    final concept = id.isEmpty ? _concept(ask) : null;
    if (concept != null) {
      // The concept layer's own explainers have no catalog entry to
      // continue, and no neighbour should be guessed in their place.
      id = _conceptCatalogIds[concept] ?? '';
      if (id.isEmpty) return (tech: null, playbook: null);
    }
    final direct = _corpusEntry(id);
    if (direct.tech != null || direct.playbook != null) return direct;
    final fault = FaultReport.isReport(ask);
    final named = KnowledgeIndex.named(t, fault: fault);
    if (named != null) {
      return (tech: named.topic, playbook: named.playbook);
    }
    final near = KnowledgeIndex.search(t, limit: 1).firstOrNull;
    if (near != null && near.score >= 6 && near.coverage >= 0.5) {
      return (tech: near.topic, playbook: near.playbook);
    }
    return (tech: null, playbook: null);
  }

  /// The catalog entry behind each concept-layer key that has one.
  static const Map<String, String> _conceptCatalogIds = {
    'internet': 'nat',
    'ospf_internals': 'ospf',
    'wireless': 'wifi',
    'stp': 'stp',
    'etherchannel': 'lacp',
    'qos': 'qos',
    'tcp': 'tcp',
    'mtu': 'mtu',
    'eigrp': 'eigrp',
    'bgp': 'bgp',
  };

  static ({NetworkTech? tech, DiagnosticPlaybook? playbook}) _corpusEntry(
    String id,
  ) {
    if (id.isEmpty) return (tech: null, playbook: null);
    return (
      tech: networkCatalog.where((e) => e.id == id).firstOrNull,
      playbook: NetworkingPlaybooks.byId(id),
    );
  }

  static String _shortVersion(NetworkTech tech) {
    final b = StringBuffer()..writeln('In short: ${tech.summary}');
    if (tech.commands.trim().isNotEmpty) {
      b
        ..writeln()
        ..writeln('On the box:')
        ..write(_firstLines(tech.commands, 3));
    }
    b
      ..writeln()
      ..writeln()
      ..write('Say "more detail" for the full version.');
    return b.toString();
  }

  static String _plainVersion(NetworkTech tech) {
    final b = StringBuffer()..writeln('In plain terms: ${tech.summary}');
    b.writeln();
    b.writeln('- Why it exists: ${tech.whenToUse}');
    if (tech.pitfalls.isNotEmpty) {
      b.writeln('- Where it bites: ${tech.pitfalls}');
    }
    if (tech.verify.isNotEmpty) {
      b.writeln('- How you can see it working: ${tech.verify}');
    }
    return b.toString().trimRight();
  }

  static String _verifyVersion(NetworkTech tech) {
    final b = StringBuffer()..writeln('Check it, read-only:');
    b.writeln(tech.verify);
    if (tech.pitfalls.isNotEmpty) {
      b
        ..writeln()
        ..write(
          'If the check shows nothing, this is what usually hides '
          'behind it: ${tech.pitfalls}',
        );
    }
    return b.toString().trimRight();
  }

  static String _shortPlaybook(DiagnosticPlaybook playbook) {
    final b = StringBuffer()
      ..writeln('${playbook.title}: ${_firstSentence(playbook.meaning)}')
      ..writeln();
    if (playbook.causes.isNotEmpty) b.writeln('- ${playbook.causes.first}');
    if (playbook.checks.isNotEmpty) {
      final check = playbook.checks.first;
      b.writeln('- Check: `${check.command}` - ${check.proves}.');
    }
    return b.toString().trimRight();
  }

  /// "Still red": the last answer did not fix it. The checks that separate
  /// the causes are the next rung, and the next playbook that fits the same
  /// report is the one after that.
  static String? _afterRetry(
    String ask, {
    required NetworkTech? tech,
    required DiagnosticPlaybook? playbook,
  }) {
    if (playbook != null) {
      final b = StringBuffer(
        'So that did not clear it. Run these read-only checks and tell me '
        'what the first odd-looking one shows:',
      );
      b.writeln();
      b.writeln();
      for (final check in playbook.checks.take(4)) {
        b.writeln('- `${check.command}` - ${check.proves}.');
      }
      final understood = NetworkingLanguage.understand(
        CasualEnglish.canonical(ask.trim().toLowerCase()),
      );
      final next = KnowledgeIndex.search(
        understood,
        limit: 4,
        kind: KnowledgeKind.playbook,
      ).where((hit) => hit.id != playbook.id && hit.score >= 6).firstOrNull;
      if (next?.playbook != null) {
        b
          ..writeln()
          ..writeln(
            'If all of those look normal, **${next!.title}** is the next '
            'thing that fits: ${_firstSentence(next.playbook!.meaning)}',
          );
      }
      return b.toString().trimRight();
    }
    if (tech != null) {
      final b = StringBuffer(
        'Then the answer above was not the whole story. Check these, in '
        'order:',
      );
      b.writeln();
      if (tech.verify.isNotEmpty) b.writeln('- ${tech.verify}');
      if (tech.pitfalls.isNotEmpty) {
        b.writeln('- What usually hides behind it: ${tech.pitfalls}');
      }
      if (tech.commands.trim().isNotEmpty) {
        b.writeln('- The exact configuration, in case a line is missing:');
        b.write(_firstLines(tech.commands, 6));
      }
      b
        ..writeln()
        ..writeln()
        ..write('Tell me what you see and I\'ll narrow it down.');
      return b.toString().trimRight();
    }
    // Nothing behind the last answer to continue: the next step is what the
    // user sees now, and asking for it beats repeating the first answer.
    return _retryQuestion;
  }

  /// "And the timers?": the words added to the topic of the last answer. The
  /// fact book is asked first, because a number or a short list is the whole
  /// answer to "the timers" and the entry's full lesson is what the user
  /// has just read; then the entry's own sentences about it; with neither,
  /// the combined question goes through the ordinary readers.
  static String? _aspectAnswer(FollowUp followUp, NetworkTech tech) {
    final aspect = followUp.aspect;
    // Words that answer by themselves are their own question ("and vlans?").
    if (!followUp.combine && _answersAlone(aspect)) return null;
    final names = [tech.name.toLowerCase(), ...tech.aliases]
      ..sort((a, b) => b.length.compareTo(a.length));
    // "Is it secure?" is answered by what the entry says about
    // authentication and security, and by what is on by default.
    final asked = aspect == 'secure'
        ? const ['security', 'authentication', 'secure', 'default']
        : [aspect];
    for (final name in names) {
      for (final word in asked) {
        final fact = NetworkingFactBook.answer('$name $word');
        if (fact != null) return fact;
      }
    }
    final sentences = NetworkingIntellect.aspectSentences(tech, aspect);
    if (sentences != null) return sentences;
    final question = '${tech.name.toLowerCase()} $aspect';
    return NetworkingIntellect.answer(question)?.text ??
        OfflineKnowledge.answerFor(question) ??
        NetworkingIntellect.renderAs(tech, 'what');
  }

  static bool _answersAlone(String aspect) =>
      NetworkingIntellect.answer(aspect) != null ||
      _concept(aspect) != null ||
      OfflineKnowledge.answerFor(aspect) != null;

  /// The same answer in less space: its first paragraph and up to three of
  /// its points. For an answer that did not come from one corpus entry.
  static String _condense(String text) {
    final out = <String>[];
    var points = 0;
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (points >= 3) break;
        continue;
      }
      final point =
          trimmed.startsWith('- ') ||
          trimmed.startsWith('* ') ||
          RegExp(r'^\d+[.)]').hasMatch(trimmed);
      if (point) {
        if (points >= 3) break;
        points++;
      }
      out.add(trimmed);
      if (out.join('\n').length > 520) break;
    }
    final body = out.join('\n').trimRight();
    if (body.isEmpty) return '';
    return '$body\n\nSay "more detail" for the full version.';
  }

  static String _firstLines(String text, int count) {
    final lines = text.trimRight().split('\n');
    return lines.take(count).join('\n');
  }

  /// The continuation chips offered after a follow-up was answered: every
  /// kind but the one just used.
  static List<String> _resumeChips(
    FollowUpKind kind, {
    required bool hasEntry,
  }) {
    if (!hasEntry) {
      return kind == FollowUpKind.shorter || kind == FollowUpKind.simpler
          ? const ['More detail']
          : const [];
    }
    const repeats = {
      FollowUpKind.why: 'Why?',
      FollowUpKind.commands: 'Give me the commands',
      FollowUpKind.example: 'Give me the commands',
      FollowUpKind.verify: 'How do I verify it?',
      FollowUpKind.shorter: 'Simpler',
      FollowUpKind.simpler: 'Simpler',
      FollowUpKind.longer: 'More detail',
    };
    return [
      for (final chip in _followUpChips)
        if (chip != repeats[kind]) chip,
    ];
  }

  static AssistantReply? _englishPingReply(
    String text,
    NetworkIntent? plan,
    String target,
    List<ChatMessage> history,
  ) {
    final names = plan?.nodes.map((node) => node.name) ?? const <String>[];
    final userTurns = history.reversed
        .where((message) => message.isUser)
        .map((m) => m.text);
    final recent = EnglishNetworkingHelp.previousRequest(text, userTurns);
    final retry = EnglishNetworkingHelp.isRetry(text);
    final open = EnglishNetworkingHelp.isVaguePing(text);
    final askingForEndpoints =
        history.reversed
            .where((message) => !message.isUser && !message.isError)
            .firstOrNull
            ?.text
            .contains(EnglishNetworkingHelp.pingQuestion) ==
        true;
    final recentWasPing =
        recent != null && EnglishNetworkingHelp.mentionsPing(recent);
    final previousPair = recent == null
        ? null
        : EnglishNetworkingHelp.previousPingPair(recent, names, userTurns);
    final explicit = EnglishNetworkingHelp.namedPing(
      text,
      names,
      answeringPingQuestion: askingForEndpoints,
    );
    if (explicit == null &&
        !open &&
        !(retry && (recentWasPing || previousPair != null))) {
      return null;
    }

    var pair = explicit ?? previousPair;
    if (pair == null && plan != null && recentWasPing) {
      final previous = ReachabilityQuestion.parse(recent, plan);
      pair = previous == null
          ? EnglishNetworkingHelp.namedPing(recent, names)
          : (source: previous.from, destination: previous.to);
    }
    if (plan == null || pair == null) {
      return AssistantReply(
        EnglishNetworkingHelp.askForPingEndpoints(names),
        questions: [EnglishNetworkingHelp.pingQuestion],
        intent: 'clarify',
      );
    }
    final verdict = TopologyReasoner.explain(
      plan: plan,
      from: pair.source,
      to: pair.destination,
      target: target,
    );
    const followUp =
        'Does the ping time out, or does it say “Destination host unreachable”?';
    return AssistantReply(
      retry ? '${verdict.toText()}\n\n$followUp' : verdict.toText(),
      questions: retry ? const [followUp] : const [],
      quickReplies: verdict.quickReplies,
      intent: 'reachability',
    );
  }

  /// The topics the offline material actually covers, for the near-miss
  /// reply above. The sample question is what gets tapped, so each one is
  /// traced to a real answer: the computed subnet/wildcard/summarization
  /// entries, the concept explainers, the config battery, the advisor and
  /// the planner itself (the .pkt build).
  static const List<({String topic, String sample})> _topicCatalog = [
    (
      topic: 'Subnet math and VLSM',
      sample: 'how many hosts does a /28 subnet support',
    ),
    (topic: 'Wildcard masks', sample: 'what is the wildcard mask for /27'),
    (topic: 'Route summarization', sample: 'how does route summarization work'),
    (topic: 'VLANs', sample: 'how do VLANs work'),
    (topic: 'Inter-VLAN routing', sample: 'what is router-on-a-stick'),
    (
      topic: 'Trunk vs access ports',
      sample: 'what is the difference between a trunk and an access port',
    ),
    (topic: 'Spanning tree (STP)', sample: 'how does spanning tree work'),
    (topic: 'EtherChannel', sample: 'how does EtherChannel work'),
    (topic: 'DHCP', sample: 'how does DHCP work'),
    (topic: 'DNS', sample: 'how do I point the PCs at a DNS server'),
    (
      topic: 'NAT and internet access',
      sample: 'how do I configure PAT overload',
    ),
    (topic: 'ACLs', sample: 'what is an ACL'),
    (topic: 'OSPF', sample: 'how do I verify OSPF neighbors'),
    (topic: 'EIGRP', sample: 'how does EIGRP work'),
    (topic: 'BGP', sample: 'how does BGP work'),
    (topic: 'Static and default routes', sample: 'static route syntax'),
    (topic: 'HSRP', sample: 'how do I configure HSRP'),
    (topic: 'SSH access', sample: 'how do I configure SSH on a switch'),
    (
      topic: 'Port security',
      sample: 'how do I enable port security on a switch',
    ),
    (topic: 'VPN and IPsec', sample: 'how do I configure a site-to-site VPN'),
    (topic: 'Wireless and wifi', sample: 'how to secure wifi with WPA2'),
    (topic: 'MAC addresses', sample: 'what is a MAC address'),
    (topic: 'IP addressing', sample: 'what is an IP address'),
    (topic: 'IPv6', sample: 'how does IPv6 addressing work'),
    (
      topic: 'Ping and traceroute faults',
      sample: 'request timed out when pinging across routers',
    ),
    (
      topic: 'Packet Tracer basics',
      sample: 'how do I add a device in Packet Tracer',
    ),
    (
      topic: 'Design and sizing advice',
      sample: 'which router should I get for a home?',
    ),
    (
      topic: 'Building the .pkt',
      sample: '2 routers, 1 switch and 4 PCs with OSPF',
    ),
  ];

  /// Words that carry no topic meaning on either side of the comparison:
  /// question scaffolding and verbs so generic that matching on them would
  /// suggest topics at random.
  static const Set<String> _topicStopwords = {
    'what',
    'how',
    'why',
    'when',
    'where',
    'which',
    'who',
    'is',
    'are',
    'was',
    'were',
    'am',
    'be',
    'been',
    'do',
    'does',
    'did',
    'i',
    'you',
    'your',
    'me',
    'my',
    'we',
    'us',
    'it',
    'its',
    'this',
    'that',
    'these',
    'those',
    'there',
    'here',
    'a',
    'an',
    'the',
    'to',
    'for',
    'of',
    'in',
    'on',
    'at',
    'by',
    'with',
    'without',
    'from',
    'into',
    'and',
    'or',
    'if',
    'can',
    'could',
    'should',
    'would',
    'will',
    'shall',
    'may',
    'might',
    'must',
    'need',
    'needs',
    'want',
    'use',
    'used',
    'using',
    'work',
    'works',
    'working',
    'set',
    'setup',
    'get',
    'gets',
    'got',
    'make',
    'making',
    'configure',
    'configuring',
    'config',
    'tell',
    'show',
    'see',
    'look',
    'about',
    'up',
    'out',
    'off',
    'many',
    'much',
    'right',
    'best',
    'good',
    'instead',
    'also',
    'just',
  };

  static final RegExp _tokenSeparators = RegExp(r'[^a-z0-9+#]+');

  /// The content words of [t]. Lowercased first: the token pattern only
  /// accepts a-z, so an unlowercased 'VLSM' or 'OSPF' would be shredded
  /// into separator characters and the topic would lose its best word.
  static Set<String> _contentTokens(String t) {
    final out = <String>{};
    for (final w in t.toLowerCase().split(_tokenSeparators)) {
      if (w.length < 2 || _topicStopwords.contains(w)) continue;
      out.add(w);
    }
    return out;
  }

  /// A tolerant stem: plurals and -ing, so 'switches' meets 'switch' and
  /// 'pinging' meets 'ping'. Deliberately crude - it only has to decide
  /// whether two words are about the same thing, not parse English.
  static String _topicStem(String w) {
    for (final suffix in const ['ing', 'ies', 'es', 's']) {
      if (w.length > suffix.length + 2 && w.endsWith(suffix)) {
        return w.substring(0, w.length - suffix.length);
      }
    }
    return w;
  }

  static bool _tokensMeet(String a, String b) {
    final sa = _topicStem(a);
    final sb = _topicStem(b);
    if (sa == sb) return true;
    // Short technical words ('nat', 'stp', 'acl') must match exactly - a
    // prefix rule on three letters would tie unrelated acronyms together.
    // Longer words may share a stem ('switch' / 'switchport').
    if (sa.length >= 4 &&
        sb.length >= 4 &&
        (sa.startsWith(sb) || sb.startsWith(sa))) {
      return true;
    }
    return false;
  }

  /// How near a catalog topic sits to what the user asked: the share of
  /// the SMALLER side's content words the two have in common. At least one
  /// shared word is required, so an unrelated question (an email campaign,
  /// say) matches nothing at all, and the 0.3 floor keeps a single stray
  /// word from dragging a topic in.
  static double _topicScore(Set<String> asked, String topicText) {
    final topicTokens = _contentTokens(topicText);
    if (topicTokens.isEmpty || asked.isEmpty) return 0;
    var shared = 0;
    for (final w in topicTokens) {
      if (asked.any((a) => _tokensMeet(a, w))) shared++;
    }
    if (shared == 0) return 0;
    final smaller = asked.length < topicTokens.length
        ? asked.length
        : topicTokens.length;
    return shared / smaller;
  }

  /// Up to 3 catalog topics nearest to [t], best first; ties keep catalog
  /// order so the offer is stable for the same question.
  static List<({String topic, String sample})> _nearTopics(String t) {
    final asked = _contentTokens(t);
    if (asked.isEmpty) return const [];
    final scored = <(int, double)>[];
    for (var i = 0; i < _topicCatalog.length; i++) {
      final entry = _topicCatalog[i];
      final score = _topicScore(asked, '${entry.topic} ${entry.sample}');
      if (score >= 0.3) scored.add((i, score));
    }
    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
    return [for (final (i, _) in scored.take(3)) _topicCatalog[i]];
  }

  static final RegExp _openWhLead = RegExp(
    r'^(what|why|how|which|where|who)\b',
  );

  static final RegExp _openArabicLead = RegExp(
    r'^(ما|ماذا|كيف|لماذا|هل|أين|من)',
  );

  /// A real question the offline material did not match. Deliberately
  /// narrow: a two-word opener belongs to the vague path, and a stated
  /// device count belongs to the planner.
  ///
  /// The old version also refused when the text named routers, switches,
  /// PCs, servers, a lab or a plan - so a technology question that happened
  /// to name a device met a plan dump or the vague reply instead of an
  /// honest gap. The advisor ([AdvisorService]) is consulted BEFORE this,
  /// so an advice question has already had its expert answer; a question
  /// about the plan itself still gets the plan answer below.
  static bool _openQuestion(String t, int wordCount, {bool hasPlan = false}) {
    if (wordCount < 3) return false;
    final shaped =
        t.endsWith('?') ||
        t.endsWith('؟') ||
        _openWhLead.hasMatch(t) ||
        _openArabicLead.hasMatch(t);
    if (!shaped) return false;
    if (_deviceCount.hasMatch(t)) return false;
    // A NON-help question with a plan on the table is answered by the build
    // reply that describes that plan - the standing behaviour, kept
    // deliberately: it is the only answer that uses the lab's real names.
    // (Help-shaped asks never reach here; the help branch runs first.)
    if (hasPlan) return false;
    return true;
  }

  static const List<String> _vagueQuestions = [
    'How many routers, switches, PCs and servers do you want?',
    'Should routing be static or OSPF?',
    'Do you need security (port security, an ACL, or a VPN)?',
  ];
}
