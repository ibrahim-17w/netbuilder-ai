import 'package:sqflite/sqflite.dart';

import '../models/network_intent.dart';
import 'diagnosis_case.dart';
import 'unified_knowledge_store.dart';

/// Result returned by [LocalRagService.buildGrounding]: redacted prompt context
/// plus the underlying knowledge hits used to ground a cloud or local model.
class RagBundle {
  final String promptBlock;
  final List<UnifiedKnowledgeHit> hits;

  const RagBundle({required this.promptBlock, required this.hits});
}

/// Builds concise, verified local networking context for LLM prompts from
/// [UnifiedKnowledgeStore] (SQLite FTS5 / BM25), optional semantic hits, active
/// [DiagnosisCase] evidence, and the open `.pkt` / plan state.
class LocalRagService {
  const LocalRagService._();

  static Future<RagBundle> buildGrounding({
    required String query,
    DatabaseExecutor? db,
    DiagnosisCase? diagnosisCase,
    Map<String, dynamic>? pktAnalysis,
    NetworkIntent? plan,
    List<UnifiedKnowledgeHit> semanticHits = const [],
    int maxChars = 2400,
  }) async {
    final cleanQuery = NetworkIntent.redactSecrets(query).trim();
    final ftsHits = cleanQuery.isEmpty
        ? const <UnifiedKnowledgeHit>[]
        : await UnifiedKnowledgeStore.searchFts(
            db,
            cleanQuery,
            limit: 4,
            kinds: UnifiedKnowledgeIndex.curatedKinds,
          );

    final curatedSemantic = semanticHits
        .where((hit) => UnifiedKnowledgeIndex.curatedKinds.contains(hit.kind))
        .toList();
    final merged = _mergeRrf(ftsHits, curatedSemantic).take(3).toList();
    final sb = StringBuffer();

    if (merged.isNotEmpty) {
      sb.writeln('VERIFIED LOCAL KNOWLEDGE (prefer over guessing CLI syntax):');
      for (final hit in merged) {
        final safeBody = _excerpt(NetworkIntent.redactSecrets(hit.body), 420);
        final sourceTag = hit.source.isNotEmpty ? hit.source : 'built-in';
        sb.writeln('- [${hit.kind} · $sourceTag] **${hit.title}**: $safeBody');
      }
    }

    if (diagnosisCase != null && !diagnosisCase.isEmpty) {
      final correlations = diagnosisCase.correlate();
      sb.writeln();
      sb.writeln(
        'ACTIVE TROUBLESHOOTING CASE (${diagnosisCase.checks.length} checks):',
      );
      for (final check in diagnosisCase.checks.reversed.take(3)) {
        final summary = NetworkIntent.redactSecrets(
          check.findings.take(2).join('; '),
        );
        sb.writeln('- `${check.command}`: $summary');
      }
      for (final c in correlations.take(2)) {
        sb.writeln(
          '- Hypothesis, not a confirmed cause [${c.title}]: ${c.explanation}',
        );
      }
    }

    if (pktAnalysis != null && pktAnalysis.isNotEmpty) {
      final devices = (pktAnalysis['devices'] as List?) ?? const [];
      final findings = (pktAnalysis['findings'] as List?) ?? const [];
      final name = '${pktAnalysis['name'] ?? ''}'.trim();
      sb.writeln();
      sb.writeln(
        'ACTIVE CAPTURE (${name.isEmpty ? 'open .pkt' : name}): '
        '${devices.length} devices, ${findings.length} open findings.',
      );
      for (final f in findings.take(4)) {
        if (f is Map) {
          final dev = '${f['device'] ?? ''}'.trim();
          final msg = NetworkIntent.redactSecrets(
            '${f['summary'] ?? f['message'] ?? f['id'] ?? ''}'.trim(),
          );
          if (msg.isNotEmpty) {
            sb.writeln('- ${dev.isEmpty ? '' : '$dev: '}$msg');
          }
        }
      }
    } else if (plan != null && plan.nodes.isNotEmpty) {
      sb.writeln();
      sb.writeln(
        'ACTIVE PLAN (${plan.projectName}): '
        '${plan.nodes.length} devices, ${plan.links.length} links.',
      );
    }

    var block = NetworkIntent.redactSecrets(sb.toString()).trim();
    if (block.length > maxChars) {
      block = '${block.substring(0, maxChars - 3).trimRight()}...';
    }
    return RagBundle(promptBlock: block, hits: merged);
  }

  static List<UnifiedKnowledgeHit> _mergeRrf(
    List<UnifiedKnowledgeHit> ftsHits,
    List<UnifiedKnowledgeHit> semanticHits,
  ) {
    if (semanticHits.isEmpty) return ftsHits;
    const k = 60.0;
    final scores = <String, double>{};
    final byId = <String, UnifiedKnowledgeHit>{};

    for (var i = 0; i < ftsHits.length; i++) {
      final h = ftsHits[i];
      byId[h.docId] = h;
      scores[h.docId] = (scores[h.docId] ?? 0) + 1.0 / (k + i + 1);
    }
    for (var i = 0; i < semanticHits.length; i++) {
      final h = semanticHits[i];
      byId.putIfAbsent(h.docId, () => h);
      scores[h.docId] = (scores[h.docId] ?? 0) + 1.0 / (k + i + 1);
    }

    final ranked = byId.values.toList()
      ..sort((a, b) => (scores[b.docId] ?? 0).compareTo(scores[a.docId] ?? 0));
    return ranked;
  }

  static String _excerpt(String text, int maxLen) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= maxLen) return compact;
    return '${compact.substring(0, maxLen - 3).trimRight()}...';
  }
}
