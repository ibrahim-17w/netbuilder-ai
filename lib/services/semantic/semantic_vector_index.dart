import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../unified_knowledge_store.dart';
import 'semantic_encoder_service.dart';

class _QuantizedEntry {
  final double scale;
  final Int8List qVec;
  const _QuantizedEntry(this.scale, this.qVec);
}

/// Compact INT8-quantized on-device vector index over [UnifiedKnowledgeDoc]s,
/// paired with Reciprocal Rank Fusion ([fuseRrf]) alongside SQLite FTS5.
class SemanticVectorIndex {
  SemanticVectorIndex._internal({Future<File> Function()? cacheFileProvider})
    : _cacheFileProvider = cacheFileProvider ?? _defaultCacheFile;

  /// Creates a cache-scoped index backed by [cacheFile].
  factory SemanticVectorIndex.withCacheFile(File cacheFile) =>
      SemanticVectorIndex._internal(cacheFileProvider: () async => cacheFile);

  @visibleForTesting
  factory SemanticVectorIndex.forTest({required File cacheFile}) =>
      SemanticVectorIndex.withCacheFile(cacheFile);

  static final SemanticVectorIndex instance = SemanticVectorIndex._internal();

  static const List<int> _magic = [
    0x4E,
    0x42,
    0x56,
    0x45,
    0x43,
    0x31,
  ]; // NBVEC1
  static const int _defaultDim = SemanticEncoderService.embeddingDim;
  static const String defaultPrecomputedVectorsUrl = '';

  final Future<File> Function() _cacheFileProvider;
  final Map<String, _QuantizedEntry> _entries = {};
  final Map<String, String> _dynamicFingerprints = {};
  int _dim = _defaultDim;
  String _corpusHash = '';
  bool _loaded = false;
  bool _building = false;

  int get length => _entries.length;
  String get corpusHash => _corpusHash;
  bool get isBuilding => _building;

  static Future<File> _defaultCacheFile() async {
    final support = await getApplicationSupportDirectory();
    return File(p.join(support.path, 'semantic_models', 'vectors.bin'));
  }

  /// Clear in-memory vectors (used in tests or when deleting model).
  Future<void> clear({bool deleteFile = true}) async {
    _entries.clear();
    _dynamicFingerprints.clear();
    _corpusHash = '';
    _loaded = false;
    if (deleteFile) {
      try {
        final f = await _cacheFileProvider();
        if (f.existsSync()) await f.delete();
      } catch (_) {}
    }
  }

  /// Quantize an L2-normalized vector into signed 8-bit integers (`-127..127`).
  static ({double scale, Int8List qVec}) quantize(Float32List vec) {
    var maxAbs = 0.0;
    for (final v in vec) {
      final a = v.abs();
      if (a > maxAbs) maxAbs = a;
    }
    final scale = maxAbs < 1e-8 ? 1e-8 : maxAbs / 127.0;
    final out = Int8List(vec.length);
    for (var i = 0; i < vec.length; i++) {
      out[i] = (vec[i] / scale).round().clamp(-127, 127);
    }
    return (scale: scale, qVec: out);
  }

  /// Dequantized cosine similarity between [queryVec] and a stored entry.
  static double cosineWithQuantized(
    Float32List queryVec,
    Int8List qVec,
    double scale,
  ) {
    final n = math.min(queryVec.length, qVec.length);
    var dot = 0.0;
    var qNormSq = 0.0;
    for (var i = 0; i < n; i++) {
      final q = queryVec[i];
      dot += q * qVec[i];
      qNormSq += q * q;
    }
    if (qNormSq <= 1e-12) return 0.0;
    return (dot * scale) / math.sqrt(qNormSq);
  }

  ({int dim, String hash, Map<String, _QuantizedEntry> entries})? _parseBinary(
    Uint8List bytes,
  ) {
    if (bytes.length < 16) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return null;
    }
    final bd = ByteData.sublistView(bytes);
    var offset = _magic.length;
    final dim = bd.getUint16(offset, Endian.little);
    offset += 2;
    if (dim <= 0 || dim > 4096) return null;

    final hashLen = bd.getUint32(offset, Endian.little);
    offset += 4;
    if (offset + hashLen + 4 > bytes.length) return null;
    final hash = utf8.decode(bytes.sublist(offset, offset + hashLen));
    offset += hashLen;

    final count = bd.getUint32(offset, Endian.little);
    offset += 4;

    final parsed = <String, _QuantizedEntry>{};
    for (var i = 0; i < count; i++) {
      if (offset + 4 > bytes.length) return null;
      final idLen = bd.getUint32(offset, Endian.little);
      offset += 4;
      if (offset + idLen + 4 + dim > bytes.length) return null;
      final docId = utf8.decode(bytes.sublist(offset, offset + idLen));
      offset += idLen;
      final scale = bd.getFloat32(offset, Endian.little);
      offset += 4;
      final qVec = Int8List(dim);
      for (var j = 0; j < dim; j++) {
        qVec[j] = bd.getInt8(offset + j);
      }
      offset += dim;
      parsed[docId] = _QuantizedEntry(scale, qVec);
    }
    return (dim: dim, hash: hash, entries: parsed);
  }

  /// Serializes current INT8 vectors in compact `NBVEC1` binary format.
  Uint8List exportBinaryBytes() {
    final builder = BytesBuilder(copy: false)..add(_magic);

    final hashBytes = utf8.encode(_corpusHash);
    final header = ByteData(2 + 4 + hashBytes.length + 4);
    header.setUint16(0, _dim, Endian.little);
    header.setUint32(2, hashBytes.length, Endian.little);
    for (var i = 0; i < hashBytes.length; i++) {
      header.setUint8(6 + i, hashBytes[i]);
    }
    header.setUint32(6 + hashBytes.length, _entries.length, Endian.little);
    builder.add(header.buffer.asUint8List());

    for (final entry in _entries.entries) {
      final idBytes = utf8.encode(entry.key);
      final recHeader = ByteData(4 + idBytes.length + 4);
      recHeader.setUint32(0, idBytes.length, Endian.little);
      for (var i = 0; i < idBytes.length; i++) {
        recHeader.setUint8(4 + i, idBytes[i]);
      }
      recHeader.setFloat32(
        4 + idBytes.length,
        entry.value.scale,
        Endian.little,
      );
      builder.add(recHeader.buffer.asUint8List());
      builder.add(
        entry.value.qVec.buffer.asUint8List(
          entry.value.qVec.offsetInBytes,
          entry.value.qVec.lengthInBytes,
        ),
      );
    }
    return builder.takeBytes();
  }

  Future<bool> load() async {
    try {
      final file = await _cacheFileProvider();
      if (!file.existsSync()) {
        _loaded = true;
        return false;
      }
      final bytes = await file.readAsBytes();
      final decoded = _parseBinary(bytes);
      if (decoded == null) return false;

      _entries
        ..clear()
        ..addAll(decoded.entries);
      _dim = decoded.dim;
      _corpusHash = decoded.hash;
      _loaded = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> save() async {
    final file = await _cacheFileProvider();
    await file.parent.create(recursive: true);
    final bytes = exportBinaryBytes();

    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (file.existsSync()) await file.delete();
    await tmp.rename(file.path);
  }

  /// Validates and imports a precomputed `NBVEC1` pack for [expectedCorpusHash].
  /// Returns `false` on any validation error without clobbering existing data.
  Future<bool> importPrecomputedBytes(
    Uint8List bytes, {
    required String expectedCorpusHash,
  }) async {
    try {
      final decoded = _parseBinary(bytes);
      if (decoded == null) return false;
      if (decoded.dim != _defaultDim ||
          decoded.hash != expectedCorpusHash ||
          decoded.entries.isEmpty) {
        return false;
      }
      // Preserve any dynamic learned/concept entries already indexed on disk.
      final dynamicBackup = <String, _QuantizedEntry>{
        for (final e in _entries.entries)
          if (e.key.startsWith('learned:') || e.key.startsWith('concept:'))
            e.key: e.value,
      };
      _entries
        ..clear()
        ..addAll(decoded.entries)
        ..addAll(dynamicBackup);
      _dim = decoded.dim;
      _corpusHash = expectedCorpusHash;
      _loaded = true;
      await save();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Fetches a precomputed static vector pack if configured/provided.
  /// Always fails closed (`false`) so callers cleanly fall back to on-device
  /// incremental indexing.
  Future<bool> downloadPrecomputedStatic({
    required String expectedCorpusHash,
    String? url,
    http.Client? client,
  }) async {
    final target = (url ?? defaultPrecomputedVectorsUrl).trim();
    if (target.isEmpty) return false;
    final uri = Uri.tryParse(target);
    if (uri == null || !uri.isAbsolute) return false;
    final activeClient = client ?? http.Client();
    final closeClient = client == null;
    try {
      final resp = await activeClient
          .get(uri)
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return false;
      final bytes = resp.bodyBytes;
      if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) return false;
      return await importPrecomputedBytes(
        bytes,
        expectedCorpusHash: expectedCorpusHash,
      );
    } catch (_) {
      return false;
    } finally {
      if (closeClient) activeClient.close();
    }
  }

  static String _docSnippet(UnifiedKnowledgeDoc doc) {
    final raw = '${doc.title}. ${doc.aliases} ${doc.body}'.trim();
    return raw.length > 600 ? raw.substring(0, 600) : raw;
  }

  static String _docSignature(UnifiedKnowledgeDoc doc) =>
      sha256.convert(utf8.encode(_docSnippet(doc))).toString().substring(0, 16);

  /// Encodes and stores/updates a single dynamic document without re-embedding
  /// the static corpus.
  Future<bool> upsertSingleDoc(
    UnifiedKnowledgeDoc doc,
    SemanticEncoderService encoder,
  ) async {
    final vec = await encoder.encode(_docSnippet(doc), isQuery: false);
    if (vec == null || vec.isEmpty) return false;
    _dim = vec.length;
    final q = quantize(vec);
    _entries[doc.docId] = _QuantizedEntry(q.scale, q.qVec);
    _dynamicFingerprints[doc.docId] = _docSignature(doc);
    _loaded = true;
    await save();
    return true;
  }

  /// Removes [docId] from the vector cache if present.
  Future<void> removeDoc(String docId) async {
    final removedEntry = _entries.remove(docId) != null;
    _dynamicFingerprints.remove(docId);
    if (removedEntry) {
      await save();
    }
  }

  /// Incrementally embeds only newly added or modified `learned:` / `concept:`
  /// entries and prunes deleted ones, leaving static entries untouched.
  Future<int> syncDynamicDocs(
    List<UnifiedKnowledgeDoc> dynamicDocs,
    SemanticEncoderService encoder,
  ) async {
    if (_building) return 0;
    if (!_loaded) await load();

    final targetMap = <String, UnifiedKnowledgeDoc>{
      for (final d in dynamicDocs) d.docId: d,
    };

    var changed = false;
    final toRemove = <String>[
      for (final k in _entries.keys)
        if ((k.startsWith('learned:') || k.startsWith('concept:')) &&
            !targetMap.containsKey(k))
          k,
    ];
    for (final k in toRemove) {
      _entries.remove(k);
      _dynamicFingerprints.remove(k);
      changed = true;
    }

    var encodedCount = 0;
    for (final d in dynamicDocs) {
      final sig = _docSignature(d);
      final hasEntry = _entries.containsKey(d.docId);
      final prevSig = _dynamicFingerprints[d.docId];
      if (hasEntry && (prevSig == null || prevSig == sig)) {
        _dynamicFingerprints[d.docId] = sig;
        continue;
      }
      final vec = await encoder.encode(_docSnippet(d), isQuery: false);
      if (vec != null && vec.isNotEmpty) {
        _dim = vec.length;
        final q = quantize(vec);
        _entries[d.docId] = _QuantizedEntry(q.scale, q.qVec);
        _dynamicFingerprints[d.docId] = sig;
        encodedCount++;
        changed = true;
      }
    }

    if (changed) {
      await save();
    }
    return encodedCount;
  }

  /// Background-safe hook called by `MemoryService` whenever dynamic learned
  /// or concept entries change. Fails closed and skips if the encoder is not
  /// yet installed or the initial static index has not been built.
  Future<void> syncDynamicIfReady(List<UnifiedKnowledgeDoc> dynamicDocs) async {
    final encoder = SemanticEncoderService.instance;
    if (!encoder.isInstalled || _building) return;
    try {
      if (!_loaded) await load();
      if (_entries.isEmpty) return;
      await syncDynamicDocs(dynamicDocs, encoder);
    } catch (_) {}
  }

  /// Incrementally embed any missing [docs], yielding between small batches so
  /// the UI stays responsive on low-end CPUs.
  Future<void> buildOrUpdate({
    required List<UnifiedKnowledgeDoc> docs,
    required String corpusHash,
    required SemanticEncoderService encoder,
    int batchSize = 16,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (_building) return;
    _building = true;
    try {
      if (!_loaded) await load();
      if (_corpusHash.isNotEmpty && _corpusHash != corpusHash) {
        _entries.removeWhere(
          (docId, _) =>
              !docId.startsWith('learned:') && !docId.startsWith('concept:'),
        );
      }
      _corpusHash = corpusHash;

      final validIds = {for (final d in docs) d.docId};
      _entries.removeWhere((id, _) => !validIds.contains(id));

      final missing = [
        for (final d in docs)
          if (!_entries.containsKey(d.docId)) d,
      ];
      if (missing.isEmpty) {
        onProgress?.call(docs.length, docs.length);
        return;
      }

      var done = docs.length - missing.length;
      for (var i = 0; i < missing.length; i += batchSize) {
        if (isCancelled?.call() == true) break;
        final end = math.min(missing.length, i + batchSize);
        for (var j = i; j < end; j++) {
          final doc = missing[j];
          final snippet = '${doc.title}. ${doc.aliases} ${doc.body}'.trim();
          final clipped = snippet.length > 600
              ? snippet.substring(0, 600)
              : snippet;
          final vec = await encoder.encode(clipped, isQuery: false);
          if (vec != null && vec.isNotEmpty) {
            _dim = vec.length;
            final q = quantize(vec);
            _entries[doc.docId] = _QuantizedEntry(q.scale, q.qVec);
          }
          done++;
        }
        onProgress?.call(done, docs.length);
        // Yield to UI frames between chunks.
        await Future<void>.delayed(Duration.zero);
      }

      await save();
    } finally {
      _building = false;
    }
  }

  /// Cosine-similarity top-K lookup against stored INT8 vectors.
  List<UnifiedKnowledgeHit> search(
    Float32List queryVec, {
    int limit = 6,
    double minSimilarity = 0.25,
    Map<String, UnifiedKnowledgeDoc>? docLookup,
  }) {
    if (_entries.isEmpty || queryVec.isEmpty || limit < 1) return const [];
    final docsMap =
        docLookup ??
        {for (final d in UnifiedKnowledgeIndex.allDocs()) d.docId: d};

    final hits = <UnifiedKnowledgeHit>[];
    for (final entry in _entries.entries) {
      final doc = docsMap[entry.key];
      if (doc == null) continue;
      final sim = cosineWithQuantized(
        queryVec,
        entry.value.qVec,
        entry.value.scale,
      );
      if (sim < minSimilarity) continue;
      hits.add(
        UnifiedKnowledgeHit(
          docId: doc.docId,
          kind: doc.kind,
          title: doc.title,
          body: doc.body,
          source: doc.source.isEmpty ? 'semantic' : '${doc.source} · semantic',
          score: sim,
          verified: doc.verified,
          named: false,
        ),
      );
    }

    hits.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      return cmp != 0 ? cmp : a.docId.compareTo(b.docId);
    });
    return hits.take(limit).toList();
  }

  /// Reciprocal Rank Fusion (RRF) merging lexical FTS5/BM25 and dense cosine
  /// hits without fragile raw-score scaling.
  static List<UnifiedKnowledgeHit> fuseRrf(
    List<UnifiedKnowledgeHit> fts,
    List<UnifiedKnowledgeHit> semantic, {
    int k = 60,
    int limit = 6,
  }) {
    if (semantic.isEmpty) return fts.take(limit).toList();
    if (fts.isEmpty) return semantic.take(limit).toList();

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
    return ranked.take(limit).toList();
  }
}
