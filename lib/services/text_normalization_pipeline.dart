import 'dart:async';

import 'app_diagnostics.dart';
import 'arabic_networking_bridge.dart';
import 'arabizi_bridge.dart';
import 'casual_english.dart';
import 'fuzzy_match.dart';
import 'knowledge_index.dart';
import 'networking_language.dart';
import 'semantic_intent_normalizer.dart';

enum NormalizationMode { qa, planning, pktEdit }

/// Deterministic multi-stage text normalization shared across offline Q&A,
/// corpus retrieval, planning, and `.pkt` analysis/editing.
class NormalizedTurn {
  final String raw;
  final bool isArabic;
  final String canonical;
  final String understood;
  final String evidence;

  /// Bounded-fuzzy spelling corrections applied this turn, as
  /// (typed, corrected) pairs. Empty unless the fuzzy pass fired; the
  /// pipeline also mirrors them into the local diagnostics log so the
  /// vocabulary tables can learn from real typos over time.
  final List<(String, String)> fuzzyCorrections;

  const NormalizedTurn({
    required this.raw,
    required this.isArabic,
    required this.canonical,
    required this.understood,
    required this.evidence,
    this.fuzzyCorrections = const [],
  });
}

class TextNormalizationPipeline {
  const TextNormalizationPipeline._();

  static NormalizedTurn run(
    String rawText, {
    NormalizationMode mode = NormalizationMode.qa,
    bool keepQuestionMark = true,
  }) {
    final raw = rawText.trim();
    if (raw.isEmpty) {
      return const NormalizedTurn(
        raw: '',
        isArabic: false,
        canonical: '',
        understood: '',
        evidence: '',
      );
    }

    // Arabizi (Latin-script Arabic) transliterates to Arabic script first,
    // so the same bridge below understands it. The turn's raw text stays
    // exactly what the user typed.
    final effectiveRaw =
        !ArabicNetworkingBridge.hasArabic(raw) && ArabiziBridge.hasArabizi(raw)
        ? ArabiziBridge.toArabic(raw)
        : raw;
    final isArabic = ArabicNetworkingBridge.hasArabic(effectiveRaw);
    // Replace-in-place bridging: measured at parity with append-bridging
    // across the golden Arabic categories and the fault matrix
    // (test/arabic_bridge_shadow_test.dart), while keeping canonical
    // phrases contiguous in the sentence's own word order. The raw text
    // above remains the Arabic source of truth for Arabic-aware readers.
    final bridged = isArabic
        ? ArabicNetworkingBridge.bridgeReplace(effectiveRaw)
        : effectiveRaw;

    // One synchronous run: collect fuzzy hits across every stage below.
    // The sinks are cleared in finally so no later unrelated call inherits
    // them. The fuzzy stages are SemanticIntentNormalizer (len >= 7) and
    // KnowledgeIndex - the single guarded implementations; CasualEnglish
    // itself stays tables-only.
    final fuzzyHits = <(String, String)>[];
    SemanticIntentNormalizer.fuzzyCorrectionSink = fuzzyHits;
    KnowledgeIndex.fuzzyCorrectionSink = fuzzyHits;
    FuzzyMatch.correctionSink = fuzzyHits;
    final String canonical;
    final String understood;
    final String lower;
    final String canonQa;
    try {
      // Preserve device/interface/IP tokens while normalizing typos and shorthand.
      final semantic = SemanticIntentNormalizer.normalize(
        bridged,
        keepQuestionMark: keepQuestionMark,
      );
      canonical = semantic.isEmpty
          ? CasualEnglish.normalize(bridged)
          : semantic;

      lower = canonical.trim().toLowerCase();
      canonQa = mode == NormalizationMode.qa
          ? CasualEnglish.canonical(lower)
          : lower;
      understood = mode == NormalizationMode.pktEdit
          ? lower
          : KnowledgeIndex.correctTypos(NetworkingLanguage.understand(canonQa));
    } finally {
      SemanticIntentNormalizer.fuzzyCorrectionSink = null;
      KnowledgeIndex.fuzzyCorrectionSink = null;
      FuzzyMatch.correctionSink = null;
    }
    if (fuzzyHits.isNotEmpty && AppDiagnostics.instance.installed) {
      // Fire-and-forget into the always-local redacted log: the typo tables
      // learn from what people actually type, and nothing else changes.
      unawaited(
        AppDiagnostics.instance.record(
          'fuzzy-token',
          fuzzyHits.map((hit) => '${hit.$1}->${hit.$2}').join(', '),
        ),
      );
    }

    final rawLower = raw.toLowerCase();
    final parts = <String>{
      rawLower,
      if (lower.isNotEmpty) lower,
      if (canonQa.isNotEmpty) canonQa,
      if (understood.isNotEmpty) understood,
    };

    return NormalizedTurn(
      raw: raw,
      isArabic: isArabic,
      canonical: canonical,
      understood: understood,
      evidence: parts.join('\n'),
      fuzzyCorrections: List.unmodifiable(fuzzyHits),
    );
  }
}
