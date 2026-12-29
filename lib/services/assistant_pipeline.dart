import 'package:sqflite/sqflite.dart';

import '../models/chat_message.dart';
import '../models/environment_profile.dart';
import '../models/network_intent.dart';
import 'clarification_service.dart';
import 'concept_knowledge.dart';
import 'diagnosis_case.dart';
import 'learned_answers_service.dart';
import 'networking_lookup_service.dart';
import 'offline_assistant_service.dart';
import 'phrasing_memory_service.dart';
import 'text_normalization_pipeline.dart';
import 'cross_device_evidence.dart';
import 'trunk_output_diagnosis.dart';
import 'dns_output_diagnosis.dart';
import 'unified_cli_analyzer.dart';
import 'unified_knowledge_store.dart';

/// Pure-Dart decision returned by [AssistantPipeline.evaluate] so the chat UI
/// stays thin and orchestration can be tested directly without widgets.
class PipelineDecision {
  final String rawText;
  final String rewrittenQuery;
  final String normalizedQuery;
  final UnifiedCliReport? cliReport;
  final AssistantReply? offlineReply;
  final List<UnifiedKnowledgeHit> ragHits;
  final bool shouldOfferLookupChip;
  final bool shouldAutoLookup;

  const PipelineDecision({
    required this.rawText,
    required this.rewrittenQuery,
    required this.normalizedQuery,
    this.cliReport,
    this.offlineReply,
    this.ragHits = const [],
    this.shouldOfferLookupChip = false,
    this.shouldAutoLookup = false,
  });
}

/// Coordinates phrasing rewrite, text normalization, CLI output detection,
/// hybrid retrieval (FTS5 + optional semantic hits), offline reply composition,
/// and lookup eligibility.
class AssistantPipeline {
  const AssistantPipeline._();

  static Future<PipelineDecision> evaluate({
    required String rawText,
    required String target,
    NetworkIntent? plan,
    NetworkIntent? previousPlan,
    List<String> suggestions = const [],
    String modelError = '',
    List<ChatMessage> history = const [],
    bool privateMode = false,
    bool allowsCloud = false,
    bool autoOnlineLookup = false,
    Map<String, dynamic>? pktAnalysis,
    List<({String name, String note})> knownArtifacts = const [],
    Map<String, dynamic>? activeFlow,
    LearnedAnswer? learnedAnswer,
    ConceptRetrieval? conceptKnowledge,
    EnvironmentProfile? environmentProfile,
    List<ClarificationQuestion> clarifyingQuestions = const [],
    int? briefScale,
    DiagnosisCase? diagnosisCase,
    String styleTone = '',
    String styleLength = '',
    DatabaseExecutor? db,
    Future<List<UnifiedKnowledgeHit>> Function(String query)? semanticSearch,
    bool detectCli = true,
  }) async {
    final pairedEvidence = detectCli && clarifyingQuestions.isEmpty
        ? CrossDeviceEvidence.review(
            rawText,
            arabic: RegExp(r'[\u0621-\u064a]').hasMatch(rawText),
          )
        : null;
    final trunkEvidence =
        detectCli && clarifyingQuestions.isEmpty && pairedEvidence == null
        ? TrunkOutputDiagnosis.maybeAnswer(
            rawText,
            arabic: RegExp(r'[\u0621-\u064a]').hasMatch(rawText),
          )
        : null;
    final dnsEvidence =
        detectCli &&
            clarifyingQuestions.isEmpty &&
            pairedEvidence == null &&
            trunkEvidence == null
        ? DnsOutputDiagnosis.maybeAnswer(
            rawText,
            arabic: RegExp(r'[\u0621-\u064a]').hasMatch(rawText),
          )
        : null;
    final observed = pairedEvidence?.text ?? trunkEvidence?.text ?? dnsEvidence;
    if (observed != null) {
      return PipelineDecision(
        rawText: rawText,
        rewrittenQuery: rawText,
        normalizedQuery: rawText,
        offlineReply: AssistantReply(
          observed,
          intent: 'howto',
          readOnlyDiagnostics: true,
        ),
      );
    }
    final cli = detectCli
        ? UnifiedCliAnalyzer.analyze(rawText, analysis: pktAnalysis)
        : null;
    if (cli != null) {
      return PipelineDecision(
        rawText: rawText,
        rewrittenQuery: rawText,
        normalizedQuery: rawText,
        cliReport: cli,
      );
    }

    final rewritten = PhrasingMemoryService.lookup(rawText) ?? rawText;
    final normResult = TextNormalizationPipeline.run(rewritten);
    final queryForRag = normResult.understood;

    // Automatic recall uses curated entries only. Saved notes and generated
    // drafts are not an independent factual source.
    const curated = UnifiedKnowledgeIndex.curatedKinds;
    final ftsHits = queryForRag.isEmpty
        ? const <UnifiedKnowledgeHit>[]
        : UnifiedKnowledgeStore.isStaticCorpusCached(db)
        ? await UnifiedKnowledgeStore.searchFts(
            db,
            queryForRag,
            limit: 4,
            kinds: curated,
          )
        : UnifiedKnowledgeIndex.search(queryForRag, limit: 4, kinds: curated);

    var semanticHits = const <UnifiedKnowledgeHit>[];
    if (semanticSearch != null) {
      try {
        semanticHits = (await semanticSearch(
          rawText,
        )).where((hit) => curated.contains(hit.kind)).toList();
      } catch (_) {}
    }

    final mergedHits = _mergeRrf(ftsHits, semanticHits);

    final reply = OfflineAssistantService.reply(
      rawText: rewritten,
      normalized: normResult.canonical,
      target: target,
      plan: plan,
      previousPlan: previousPlan,
      suggestions: suggestions,
      modelError: modelError,
      history: history,
      privateMode: privateMode,
      knownArtifacts: knownArtifacts,
      activeFlow: activeFlow,
      learnedAnswer: learnedAnswer,
      conceptKnowledge: conceptKnowledge,
      environmentProfile: environmentProfile,
      clarifyingQuestions: clarifyingQuestions,
      briefScale: briefScale,
      diagnosisCase: diagnosisCase,
      styleTone: styleTone,
      styleLength: styleLength,
      semanticHits: mergedHits,
    );

    final lookupEligible =
        reply.intent == 'missing' &&
        allowsCloud &&
        NetworkingLookupService.canLookUp(rawText);

    return PipelineDecision(
      rawText: rawText,
      rewrittenQuery: rewritten,
      normalizedQuery: normResult.canonical,
      offlineReply: reply,
      ragHits: mergedHits,
      shouldOfferLookupChip: lookupEligible && !autoOnlineLookup,
      shouldAutoLookup: lookupEligible && autoOnlineLookup,
    );
  }

  static List<UnifiedKnowledgeHit> _mergeRrf(
    List<UnifiedKnowledgeHit> fts,
    List<UnifiedKnowledgeHit> semantic,
  ) {
    if (semantic.isEmpty) return fts;
    const k = 60.0;
    final scores = <String, double>{};
    final byId = <String, UnifiedKnowledgeHit>{};
    for (var i = 0; i < fts.length; i++) {
      final h = fts[i];
      byId[h.docId] = h;
      scores[h.docId] = (scores[h.docId] ?? 0) + 1.0 / (k + i + 1);
    }
    for (var i = 0; i < semantic.length; i++) {
      final h = semantic[i];
      byId.putIfAbsent(h.docId, () => h);
      scores[h.docId] = (scores[h.docId] ?? 0) + 1.0 / (k + i + 1);
    }
    final ranked = byId.values.toList()
      ..sort((a, b) => (scores[b.docId] ?? 0).compareTo(scores[a.docId] ?? 0));
    return ranked;
  }
}
