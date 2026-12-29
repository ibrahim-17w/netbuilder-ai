import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'advisor_service.dart';
import 'net_design_knowledge.dart';
import 'net_design_registry.dart';
import 'concept_knowledge.dart';
import 'diagnostic_playbooks.dart';
import 'networking_catalog.dart';
import 'networking_facts.dart';
import 'offline_knowledge.dart';
import 'wired_failure_knowledge.dart';

/// A single unified knowledge document stored in both FTS5 and the in-memory
/// BM25 mirror.
class UnifiedKnowledgeDoc {
  final String docId;
  final String
  kind; // topic | playbook | fact | offline_kb | advisor | learned | concept
  final String title;
  final String aliases;
  final String body;
  final String source;
  final bool verified;

  const UnifiedKnowledgeDoc({
    required this.docId,
    required this.kind,
    required this.title,
    this.aliases = '',
    required this.body,
    this.source = 'built-in',
    this.verified = true,
  });
}

/// Ranked hit returned from either [UnifiedKnowledgeStore.searchFts] or
/// [UnifiedKnowledgeIndex.search].
class UnifiedKnowledgeHit {
  final String docId;
  final String kind;
  final String title;
  final String body;
  final String source;
  final double score;
  final bool verified;
  final bool named;

  const UnifiedKnowledgeHit({
    required this.docId,
    required this.kind,
    required this.title,
    required this.body,
    required this.source,
    required this.score,
    required this.verified,
    required this.named,
  });
}

/// One doc with its tokenisation done once: [tokens]/[tf] for BM25 scoring
/// and [titleTokens] for the title boost, plus [tokenSet] for df counting.
/// Caching this per doc is what keeps a search from re-tokenising the whole
/// corpus on every query.
class _IndexedDoc {
  final UnifiedKnowledgeDoc doc;
  final List<String> tokens;
  final Map<String, int> tf;
  final Set<String> tokenSet;
  final Set<String> titleTokens;

  const _IndexedDoc({
    required this.doc,
    required this.tokens,
    required this.tf,
    required this.tokenSet,
    required this.titleTokens,
  });
}

/// Synchronous in-memory mirror over built-in corpora plus dynamic learned and
/// web-looked-up entries hydrated by `MemoryService`.
class UnifiedKnowledgeIndex {
  static const curatedKinds = {
    'topic',
    'playbook',
    'fact',
    'offline_kb',
    'advisor',
    'design_lesson',
    'assigned_number',
  };

  const UnifiedKnowledgeIndex._();

  static final List<UnifiedKnowledgeDoc> _staticDocs = _buildStaticDocs();
  static final String staticCorpusHash = _computeCorpusHash(_staticDocs);
  static List<UnifiedKnowledgeDoc> _dynamicDocs = const [];

  // Lazily built inverted-index caches. The static corpus never changes in a
  // process, so it is tokenised once. Dynamic docs are replaced wholesale by
  // every mutator below (a fresh list each time), so the dynamic/combined
  // caches key on the identity of [_dynamicDocs]: any upsert/remove/clear
  // assigns a new list and invalidates them, no explicit busting needed.
  static List<_IndexedDoc>? _staticIndexed;
  static List<UnifiedKnowledgeDoc>? _dynamicIndexSource;
  static List<_IndexedDoc>? _dynamicIndexed;
  static List<UnifiedKnowledgeDoc>? _combinedSource;
  static List<_IndexedDoc>? _combinedIndexed;
  static Map<String, int>? _combinedDf;
  static int _combinedTotalLen = 0;

  static List<UnifiedKnowledgeDoc> get staticDocs => _staticDocs;

  static List<_IndexedDoc> get _staticIndex =>
      _staticIndexed ??= [for (final d in _staticDocs) _indexDoc(d)];

  static List<_IndexedDoc> get _dynamicIndex {
    final source = _dynamicDocs;
    final cached = _dynamicIndexed;
    if (cached != null && identical(_dynamicIndexSource, source)) {
      return cached;
    }
    final built = [for (final d in source) _indexDoc(d)];
    _dynamicIndexSource = source;
    _dynamicIndexed = built;
    return built;
  }

  static _IndexedDoc _indexDoc(UnifiedKnowledgeDoc doc) {
    final tokens = tokenize('${doc.title} ${doc.aliases} ${doc.body}');
    final tf = <String, int>{};
    for (final t in tokens) {
      tf[t] = (tf[t] ?? 0) + 1;
    }
    return _IndexedDoc(
      doc: doc,
      tokens: tokens,
      tf: tf,
      tokenSet: tf.keys.toSet(),
      titleTokens: tokenize('${doc.title} ${doc.aliases}').toSet(),
    );
  }

  /// The indexed docs (and corpus-wide df / total length over exactly those
  /// docs) for a search. Unfiltered searches reuse the combined cache; a
  /// kind-filtered search still reuses every per-doc tokenisation and only
  /// recounts df over its subset, which is what the scoring there always did.
  static ({List<_IndexedDoc> docs, Map<String, int> df, int totalLen})
  _indexFor({Set<String>? kinds}) {
    if (kinds == null) {
      final source = _dynamicDocs;
      final cachedDocs = _combinedIndexed;
      final cachedDf = _combinedDf;
      if (cachedDocs != null &&
          cachedDf != null &&
          identical(_combinedSource, source)) {
        return (docs: cachedDocs, df: cachedDf, totalLen: _combinedTotalLen);
      }
      final docs = [..._staticIndex, ..._dynamicIndex];
      final df = <String, int>{};
      var totalLen = 0;
      for (final d in docs) {
        totalLen += d.tokens.length;
        for (final t in d.tokenSet) {
          df[t] = (df[t] ?? 0) + 1;
        }
      }
      _combinedSource = source;
      _combinedIndexed = docs;
      _combinedDf = df;
      _combinedTotalLen = totalLen;
      return (docs: docs, df: df, totalLen: totalLen);
    }
    final docs = <_IndexedDoc>[
      for (final d in _staticIndex)
        if (kinds.contains(d.doc.kind)) d,
      for (final d in _dynamicIndex)
        if (kinds.contains(d.doc.kind)) d,
    ];
    final df = <String, int>{};
    var totalLen = 0;
    for (final d in docs) {
      totalLen += d.tokens.length;
      for (final t in d.tokenSet) {
        df[t] = (df[t] ?? 0) + 1;
      }
    }
    return (docs: docs, df: df, totalLen: totalLen);
  }

  static void setDynamicDocs(Iterable<UnifiedKnowledgeDoc> docs) {
    _dynamicDocs = List<UnifiedKnowledgeDoc>.unmodifiable(docs);
  }

  static void upsertDynamicDoc(UnifiedKnowledgeDoc doc) {
    final next = [
      for (final d in _dynamicDocs)
        if (d.docId != doc.docId) d,
      doc,
    ];
    _dynamicDocs = List<UnifiedKnowledgeDoc>.unmodifiable(next);
  }

  static void removeDynamicDoc(String docId) {
    _dynamicDocs = List<UnifiedKnowledgeDoc>.unmodifiable([
      for (final d in _dynamicDocs)
        if (d.docId != docId) d,
    ]);
  }

  static void clearDynamicByKind(String kind) {
    _dynamicDocs = List<UnifiedKnowledgeDoc>.unmodifiable([
      for (final d in _dynamicDocs)
        if (d.kind != kind) d,
    ]);
  }

  static void clearDynamic() => _dynamicDocs = const [];

  static List<UnifiedKnowledgeDoc> allDocs({Set<String>? kinds}) {
    final out = <UnifiedKnowledgeDoc>[];
    for (final d in _staticDocs) {
      if (kinds == null || kinds.contains(d.kind)) out.add(d);
    }
    for (final d in _dynamicDocs) {
      if (kinds == null || kinds.contains(d.kind)) out.add(d);
    }
    return out;
  }

  static const Set<String> _stop = {
    'the',
    'and',
    'for',
    'with',
    'from',
    'that',
    'this',
    'what',
    'which',
    'when',
    'where',
    'why',
    'how',
    'does',
    'into',
    'are',
    'you',
    'your',
    'can',
    'could',
    'should',
    'would',
    'about',
    'have',
    'has',
    'had',
    'not',
    'use',
    'using',
    'used',
    'configure',
    'setup',
    'explain',
    'tell',
  };

  static final RegExp _tokenRe = RegExp(r'[a-z0-9]{2,}|[\u0621-\u064a]{2,}');

  static List<String> tokenize(String text) {
    final out = <String>[];
    for (final m in _tokenRe.allMatches(text.toLowerCase())) {
      final w = m.group(0)!;
      if (_stop.contains(w)) continue;
      out.add(w);
    }
    return out;
  }

  /// Synchronous BM25-style search across static and dynamic docs.
  static List<UnifiedKnowledgeHit> search(
    String query, {
    int limit = 6,
    Set<String>? kinds,
  }) {
    final qTokens = tokenize(query).toSet();
    if (qTokens.isEmpty || limit < 1) return const [];
    // Per-doc tokenisation/tf come from the lazily built cache (see
    // [_indexFor]); only the query is tokenised here.
    final (docs: indexed, df: df, totalLen: totalLen) = _indexFor(kinds: kinds);
    if (indexed.isEmpty) return const [];

    final avgDl = math.max(1.0, totalLen / indexed.length);
    const k1 = 1.2;
    const b = 0.75;

    final hits = <UnifiedKnowledgeHit>[];
    final lowerQ = query.toLowerCase();
    for (var i = 0; i < indexed.length; i++) {
      final entry = indexed[i];
      final doc = entry.doc;
      final tokens = entry.tokens;
      if (tokens.isEmpty) continue;
      final titleTokens = entry.titleTokens;
      final tf = entry.tf;
      var score = 0.0;
      var matched = 0;
      final effectiveN = math.max(indexed.length, 20);
      for (final qt in qTokens) {
        final freq = tf[qt] ?? 0;
        if (freq == 0) continue;
        matched++;
        final docFreq = df[qt] ?? 1;
        final idf = math.log(
          1 + (effectiveN - docFreq + 0.5) / (docFreq + 0.5),
        );
        final tfNorm =
            (freq * (k1 + 1)) /
            (freq + k1 * (1 - b + b * (tokens.length / avgDl)));
        final boost = titleTokens.contains(qt) ? 2.2 : 1.0;
        score += idf * tfNorm * boost;
      }
      if (matched == 0) continue;
      final named =
          doc.title.trim().length >= 3 &&
          lowerQ.contains(doc.title.trim().toLowerCase());
      if (named) score += 2.5;
      hits.add(
        UnifiedKnowledgeHit(
          docId: doc.docId,
          kind: doc.kind,
          title: doc.title,
          body: doc.body,
          source: doc.source,
          score: score,
          verified: doc.verified,
          named: named,
        ),
      );
    }
    hits.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      return cmp != 0 ? cmp : a.docId.compareTo(b.docId);
    });
    return hits.take(limit).toList();
  }

  static List<UnifiedKnowledgeDoc> _buildStaticDocs() {
    final docs = <UnifiedKnowledgeDoc>[];
    for (final l in NetDesignKnowledge.lessons) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'design:${l.id}',
          kind: 'design_lesson',
          title: l.title,
          aliases: '${l.titleAr} ${l.aliases}',
          body: '${l.advice}\n${l.adviceAr}',
          source: l.source,
        ),
      );
    }
    for (final r in NetDesignRegistry.entries) {
      final family = NetDesignRegistry.families[r.family]!;
      docs.add(
        UnifiedKnowledgeDoc(
          docId: r.id,
          kind: 'assigned_number',
          title: r.title,
          aliases: '${family.$2} ${r.code}',
          body: '${r.meaning} ${family.$4} ${family.$5}',
          source: r.source,
        ),
      );
    }
    for (final tech in networkCatalog) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'topic:${tech.id}',
          kind: 'topic',
          title: tech.name,
          aliases: [...tech.aliases, ...tech.aspects].join(' '),
          body: [
            tech.summary,
            tech.mechanism,
            tech.whenToUse,
            tech.commands,
            tech.verify,
            tech.pitfalls,
          ].where((s) => s.trim().isNotEmpty).join('\n'),
        ),
      );
    }
    for (final p in diagnosticPlaybooks) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'playbook:${p.id}',
          kind: 'playbook',
          title: p.title,
          aliases: [...p.subjects, ...p.signals].join(' '),
          body: [
            p.meaning,
            ...p.causes,
            for (final c in p.checks) '${c.command}: ${c.proves}',
          ].where((s) => s.trim().isNotEmpty).join('\n'),
        ),
      );
    }
    for (final f in networkingFacts) {
      final title = f.title.isNotEmpty
          ? f.title
          : (f.sample.isNotEmpty ? f.sample : f.id);
      final aliasParts = <String>[
        for (final group in f.requires) ...group,
        if (f.sample.isNotEmpty) f.sample,
      ];
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'fact:${f.id}',
          kind: 'fact',
          title: title,
          aliases: aliasParts.join(' '),
          body: f.answer,
        ),
      );
    }
    for (final ok in OfflineKnowledge.corpusDocs) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'offline_kb:${ok.id}',
          kind: 'offline_kb',
          title: ok.title,
          aliases: ok.aliases,
          body: ok.body,
        ),
      );
    }
    for (final item in WiredFailureKnowledge.cases) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'offline_kb:${item.id}',
          kind: 'offline_kb',
          title: item.indexTitle,
          aliases: item.signals.join(' '),
          body: item.indexBody,
          source: item.source,
        ),
      );
    }
    for (final adv in AdvisorService.corpusDocs) {
      docs.add(
        UnifiedKnowledgeDoc(
          docId: 'advisor:${adv.id}',
          kind: 'advisor',
          title: adv.title,
          aliases: adv.aliases,
          body: adv.body,
        ),
      );
    }
    return List.unmodifiable(docs);
  }

  static String _computeCorpusHash(List<UnifiedKnowledgeDoc> docs) {
    // Equal-length edits to advice, translations, names or aliases must
    // invalidate the persistent FTS snapshot just as additions do.
    final sb = StringBuffer();
    for (final d in docs) {
      sb.writeln(
        jsonEncode([d.docId, d.kind, d.title, d.aliases, d.body, d.source]),
      );
    }
    return sha256
        .convert(utf8.encode(sb.toString()))
        .toString()
        .substring(0, 16);
  }
}

/// SQLite FTS5 store backing [UnifiedKnowledgeIndex], with graceful fallback
/// when an environment's SQLite build omits FTS5.
class UnifiedKnowledgeStore {
  const UnifiedKnowledgeStore._();

  static bool _fts5Available = true;
  static bool get fts5Available => _fts5Available;
  static final Expando<String> _syncedHashCache = Expando<String>(
    'fts_synced_hash',
  );

  /// Synchronous cached check for whether [db] has already verified or
  /// synced [UnifiedKnowledgeIndex.staticCorpusHash] in this process.
  static bool isStaticCorpusCached(DatabaseExecutor? db) =>
      db != null &&
      _syncedHashCache[db] == UnifiedKnowledgeIndex.staticCorpusHash;

  /// Fast-path check for whether [db] already holds the current
  /// [UnifiedKnowledgeIndex.staticCorpusHash].
  static Future<bool> isStaticCorpusCurrent(DatabaseExecutor db) async {
    final currentHash = UnifiedKnowledgeIndex.staticCorpusHash;
    if (_syncedHashCache[db] == currentHash) return true;
    try {
      final rows = await db.query(
        'knowledge_fts_meta',
        where: 'key = ?',
        whereArgs: ['corpus_hash'],
        limit: 1,
      );
      final match = rows.isNotEmpty && '${rows.first['value']}' == currentHash;
      if (match) _syncedHashCache[db] = currentHash;
      return match;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> ensureFts5(DatabaseExecutor db) async {
    try {
      await db.execute('''
CREATE VIRTUAL TABLE IF NOT EXISTS knowledge_fts USING fts5(
 doc_id UNINDEXED,
 kind UNINDEXED,
 title,
 aliases,
 body,
 source UNINDEXED,
 tokenize='unicode61 remove_diacritics 2'
)''');
      await db.execute('''
CREATE TABLE IF NOT EXISTS knowledge_fts_meta(
 key TEXT PRIMARY KEY,
 value TEXT NOT NULL
)''');
      _fts5Available = true;
      return true;
    } catch (_) {
      _fts5Available = false;
      return false;
    }
  }

  static final _corpusSyncs = Expando<Future<void>>('fts_static_in_flight');

  static Future<void> syncStaticCorpus(DatabaseExecutor db) {
    final existing = _corpusSyncs[db];
    if (existing != null) return existing;
    final pending = _syncStaticCorpus(db).whenComplete(() {
      _corpusSyncs[db] = null;
    });
    _corpusSyncs[db] = pending;
    return pending;
  }

  static Future<void> _syncStaticCorpus(DatabaseExecutor db) async {
    final currentHash = UnifiedKnowledgeIndex.staticCorpusHash;
    if (_syncedHashCache[db] == currentHash) return;
    if (!await ensureFts5(db)) return;
    try {
      final rows = await db.query(
        'knowledge_fts_meta',
        where: 'key = ?',
        whereArgs: ['corpus_hash'],
        limit: 1,
      );
      if (rows.isNotEmpty && '${rows.first['value']}' == currentHash) {
        _syncedHashCache[db] = currentHash;
        return;
      }
      final batch = db.batch();
      batch.delete(
        'knowledge_fts',
        where:
            "kind IN ('topic','playbook','fact','offline_kb','advisor','design_lesson','assigned_number')",
      );
      for (final d in UnifiedKnowledgeIndex.staticDocs) {
        batch.insert('knowledge_fts', {
          'doc_id': d.docId,
          'kind': d.kind,
          'title': d.title,
          'aliases': d.aliases,
          'body': d.body,
          'source': d.source,
        });
      }
      batch.insert('knowledge_fts_meta', {
        'key': 'corpus_hash',
        'value': currentHash,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
      _syncedHashCache[db] = currentHash;
    } catch (_) {
      _fts5Available = false;
    }
  }

  /// The FTS/mirror doc for one `learned_answer` row. [syncAllDynamic] and
  /// the incremental single-row paths in MemoryService build every learned
  /// doc through here, so a row can never be indexed two different ways
  /// depending on which path wrote it.
  static UnifiedKnowledgeDoc learnedDocFromRow(Map<String, Object?> r) =>
      UnifiedKnowledgeDoc(
        docId: 'learned:${r['id']}',
        kind: 'learned',
        title: '${r['question'] ?? ''}',
        aliases: '${r['qkey'] ?? ''}',
        body: '${r['answer'] ?? ''}',
        source: '${r['source'] ?? 'learned'}',
        verified: (r['confirmed'] as num?)?.toInt() == 1,
      );

  /// The FTS/mirror doc for one concept row; see [learnedDocFromRow].
  static UnifiedKnowledgeDoc conceptDoc(KnowledgeConcept c) =>
      UnifiedKnowledgeDoc(
        docId: 'concept:${c.id}',
        kind: 'concept',
        title: c.displayName,
        aliases: [c.concept, c.label, c.category].join(' '),
        body: [
          c.answer,
          c.summary,
          c.beginner,
          c.example,
        ].where((s) => s.trim().isNotEmpty).join('\n'),
        source: c.source.isEmpty ? c.origin : c.source,
        verified: c.verified,
      );

  static Future<void> syncAllDynamic(
    DatabaseExecutor db, {
    required List<Map<String, Object?>> learnedRows,
    required List<KnowledgeConcept> conceptRows,
  }) async {
    final dynamicDocs = <UnifiedKnowledgeDoc>[
      for (final r in learnedRows) learnedDocFromRow(r),
      for (final c in conceptRows) conceptDoc(c),
    ];
    UnifiedKnowledgeIndex.setDynamicDocs(dynamicDocs);
    if (!await ensureFts5(db)) return;
    try {
      await db.execute(
        "DELETE FROM knowledge_fts WHERE kind IN ('learned','concept')",
      );
      if (dynamicDocs.isEmpty) return;
      final batch = db.batch();
      for (final d in dynamicDocs) {
        batch.insert('knowledge_fts', {
          'doc_id': d.docId,
          'kind': d.kind,
          'title': d.title,
          'aliases': d.aliases,
          'body': d.body,
          'source': d.source,
        });
      }
      await batch.commit(noResult: true);
    } catch (_) {
      _fts5Available = false;
    }
  }

  static Future<void> upsertDoc(
    DatabaseExecutor db,
    UnifiedKnowledgeDoc doc,
  ) async {
    UnifiedKnowledgeIndex.upsertDynamicDoc(doc);
    if (!_fts5Available) return;
    try {
      await db.delete(
        'knowledge_fts',
        where: 'doc_id = ?',
        whereArgs: [doc.docId],
      );
      await db.insert('knowledge_fts', {
        'doc_id': doc.docId,
        'kind': doc.kind,
        'title': doc.title,
        'aliases': doc.aliases,
        'body': doc.body,
        'source': doc.source,
      });
    } catch (_) {}
  }

  static Future<void> deleteDoc(DatabaseExecutor db, String docId) async {
    UnifiedKnowledgeIndex.removeDynamicDoc(docId);
    if (!_fts5Available) return;
    try {
      await db.delete('knowledge_fts', where: 'doc_id = ?', whereArgs: [docId]);
    } catch (_) {}
  }

  static String buildFtsQuery(String raw) {
    final tokens = UnifiedKnowledgeIndex.tokenize(raw).toSet();
    if (tokens.isEmpty) return '';
    final terms = <String>[];
    for (final t in tokens.take(10)) {
      final clean = t.replaceAll('"', '');
      if (clean.isEmpty) continue;
      final isAscii = RegExp(r'^[a-z0-9]+$').hasMatch(clean);
      terms.add(isAscii && clean.length >= 4 ? '$clean*' : '"$clean"');
    }
    return terms.join(' OR ');
  }

  static Future<List<UnifiedKnowledgeHit>> searchFts(
    DatabaseExecutor? db,
    String query, {
    int limit = 6,
    Set<String>? kinds,
  }) async {
    if (db == null || !_fts5Available) {
      return UnifiedKnowledgeIndex.search(query, limit: limit, kinds: kinds);
    }
    if (_syncedHashCache[db] != UnifiedKnowledgeIndex.staticCorpusHash) {
      await syncStaticCorpus(db);
      if (!_fts5Available) {
        return UnifiedKnowledgeIndex.search(query, limit: limit, kinds: kinds);
      }
    }
    final matchExpr = buildFtsQuery(query);
    if (matchExpr.isEmpty) return const [];
    try {
      final whereKinds = (kinds != null && kinds.isNotEmpty)
          ? 'AND kind IN (${List.filled(kinds.length, '?').join(',')})'
          : '';
      final rows = await db.rawQuery(
        'SELECT doc_id, kind, title, body, source, '
        '-bm25(knowledge_fts, 0.0, 0.0, 3.0, 2.5, 1.0, 0.0) AS rank_score '
        'FROM knowledge_fts '
        'WHERE knowledge_fts MATCH ? $whereKinds '
        'ORDER BY rank_score DESC LIMIT ?',
        [matchExpr, ...?kinds, limit],
      );
      final lowerQ = query.toLowerCase();
      return [
        for (final r in rows)
          UnifiedKnowledgeHit(
            docId: '${r['doc_id'] ?? ''}',
            kind: '${r['kind'] ?? ''}',
            title: '${r['title'] ?? ''}',
            body: '${r['body'] ?? ''}',
            source: '${r['source'] ?? ''}',
            score: (r['rank_score'] as num?)?.toDouble() ?? 0.0,
            verified:
                '${r['kind'] ?? ''}' != 'learned' &&
                '${r['kind'] ?? ''}' != 'concept',
            named: lowerQ.contains('${r['title'] ?? ''}'.trim().toLowerCase()),
          ),
      ];
    } catch (_) {
      return UnifiedKnowledgeIndex.search(query, limit: limit, kinds: kinds);
    }
  }
}
