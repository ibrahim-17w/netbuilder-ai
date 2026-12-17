import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'sentencepiece_tokenizer.dart';

/// Current lifecycle status of the optional local sentence encoder.
enum SemanticModelStage { notDownloaded, downloading, ready, active, error }

class SemanticModelStatus {
  final SemanticModelStage stage;
  final double progress; // 0..1 while downloading
  final String detail;
  final int installedBytes;

  const SemanticModelStatus({
    required this.stage,
    this.progress = 0,
    this.detail = '',
    this.installedBytes = 0,
  });
}

/// Abstract session interface so ONNX inference can be mocked deterministically
/// in unit tests without native runtime binaries or large model downloads.
abstract class SemanticSessionHandle {
  List<String> get inputNames;
  List<String> get outputNames;

  Future<({Float32List values, List<int> shape})?> run(TokenizedInput input);
  Future<void> close();
}

typedef SemanticSessionFactory =
    Future<SemanticSessionHandle> Function(String modelPath);

class _OrtSessionAdapter implements SemanticSessionHandle {
  final OrtSession _session;
  _OrtSessionAdapter(this._session);

  @override
  List<String> get inputNames => _session.inputNames;

  @override
  List<String> get outputNames => _session.outputNames;

  @override
  Future<({Float32List values, List<int> shape})?> run(
    TokenizedInput input,
  ) async {
    final shape = [1, input.length];
    final inputs = <String, OrtValue>{};
    final created = <OrtValue>[];
    final outputs = <OrtValue>[];
    try {
      final idsVal = await OrtValue.fromList(input.inputIds, shape);
      created.add(idsVal);
      inputs['input_ids'] = idsVal;

      final maskVal = await OrtValue.fromList(input.attentionMask, shape);
      created.add(maskVal);
      inputs['attention_mask'] = maskVal;

      if (_session.inputNames.contains('token_type_ids')) {
        final typeVal = await OrtValue.fromList(input.tokenTypeIds, shape);
        created.add(typeVal);
        inputs['token_type_ids'] = typeVal;
      }

      final result = await _session.run(inputs);
      outputs.addAll(result.values);

      final outTensor =
          result['sentence_embedding'] ??
          result['last_hidden_state'] ??
          (result.values.isEmpty ? null : result.values.first);
      if (outTensor == null) return null;

      final raw = await outTensor.asFlattenedList();
      final floats = Float32List(raw.length);
      for (var i = 0; i < raw.length; i++) {
        floats[i] = (raw[i] as num).toDouble();
      }
      return (values: floats, shape: outTensor.shape);
    } finally {
      for (final v in [...created, ...outputs]) {
        try {
          await v.dispose();
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> close() => _session.close();
}

/// Manages the optional `Xenova/multilingual-e5-small` INT8 ONNX model on
/// disk and provides mean-pooled, L2-normalized 384-d embeddings offline.
class SemanticEncoderService extends ChangeNotifier {
  SemanticEncoderService._internal({
    Future<Directory> Function()? rootDirProvider,
    this._httpClient,
    SemanticSessionFactory? sessionFactory,
    this._idleTimeout = const Duration(minutes: 3),
  }) : _rootDirProvider = rootDirProvider ?? _defaultRootDir,
       _sessionFactory = sessionFactory ?? _defaultSessionFactory;

  /// Isolated instance for deterministic unit tests.
  @visibleForTesting
  factory SemanticEncoderService.forTest({
    required Directory rootDir,
    http.Client? httpClient,
    SemanticSessionFactory? sessionFactory,
    Duration idleTimeout = const Duration(minutes: 3),
  }) => SemanticEncoderService._internal(
    rootDirProvider: () async => rootDir,
    httpClient: httpClient,
    sessionFactory: sessionFactory,
    idleTimeout: idleTimeout,
  );

  static final SemanticEncoderService instance =
      SemanticEncoderService._internal();

  static const String modelId = 'multilingual-e5-small';
  static const int embeddingDim = 384;
  static const String modelUrl =
      'https://huggingface.co/Xenova/multilingual-e5-small/resolve/main/onnx/model_quantized.onnx';
  static const String tokenizerUrl =
      'https://huggingface.co/Xenova/multilingual-e5-small/resolve/main/tokenizer.json';

  final Future<Directory> Function() _rootDirProvider;
  final http.Client? _httpClient;
  final SemanticSessionFactory _sessionFactory;
  final Duration _idleTimeout;

  Directory? _cachedModelDir;
  SentencePieceTokenizer? _tokenizer;
  SemanticSessionHandle? _session;
  Timer? _idleTimer;
  bool _cancelRequested = false;

  SemanticModelStatus _status = const SemanticModelStatus(
    stage: SemanticModelStage.notDownloaded,
    detail: 'Optional (~118 MB download)',
  );

  SemanticModelStatus get status => _status;
  bool get isInstalled =>
      _status.stage == SemanticModelStage.ready ||
      _status.stage == SemanticModelStage.active;
  bool get isLoaded => _session != null;

  static Future<Directory> _defaultRootDir() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'semantic_models', modelId));
  }

  static Future<SemanticSessionHandle> _defaultSessionFactory(
    String modelPath,
  ) async {
    final ort = OnnxRuntime();
    final session = await ort.createSession(
      modelPath,
      options: OrtSessionOptions(intraOpNumThreads: 2),
    );
    return _OrtSessionAdapter(session);
  }

  Future<Directory> modelDirectory() async {
    if (_cachedModelDir != null) return _cachedModelDir!;
    final dir = await _rootDirProvider();
    _cachedModelDir = dir;
    return dir;
  }

  File _modelFile(Directory dir) =>
      File(p.join(dir.path, 'model_quantized.onnx'));
  File _tokenizerFile(Directory dir) =>
      File(p.join(dir.path, 'tokenizer.json'));

  /// Inspect disk state and refresh [status].
  Future<void> refreshStatus() async {
    final dir = await modelDirectory();
    final mf = _modelFile(dir);
    final tf = _tokenizerFile(dir);
    if (mf.existsSync() && tf.existsSync()) {
      final bytes = mf.lengthSync() + tf.lengthSync();
      if (bytes > 0) {
        _setStatus(
          SemanticModelStatus(
            stage: _session != null
                ? SemanticModelStage.active
                : SemanticModelStage.ready,
            installedBytes: bytes,
            detail: _session != null
                ? 'Active in memory (auto-unloads after 3 min idle)'
                : 'Ready on device (${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB)',
          ),
        );
        return;
      }
    }
    _setStatus(
      const SemanticModelStatus(
        stage: SemanticModelStage.notDownloaded,
        detail: 'Not downloaded (~118 MB). Runs 100% offline once installed.',
      ),
    );
  }

  /// Download model + tokenizer into [modelDirectory] atomically via `.tmp`.
  Future<bool> downloadModel({
    String? customModelUrl,
    String? customTokenizerUrl,
  }) async {
    if (_status.stage == SemanticModelStage.downloading) return false;
    _cancelRequested = false;
    final dir = await modelDirectory();
    await dir.create(recursive: true);

    final client = _httpClient ?? http.Client();
    final closeClient = _httpClient == null;
    try {
      _setStatus(
        const SemanticModelStatus(
          stage: SemanticModelStage.downloading,
          progress: 0.0,
          detail: 'Downloading tokenizer...',
        ),
      );
      final okTok = await _streamToFile(
        client,
        Uri.parse(customTokenizerUrl ?? tokenizerUrl),
        _tokenizerFile(dir),
        weightOffset: 0.0,
        weightSpan: 0.05,
        label: 'Downloading tokenizer',
      );
      if (!okTok || _cancelRequested) {
        await refreshStatus();
        return false;
      }

      final okModel = await _streamToFile(
        client,
        Uri.parse(customModelUrl ?? modelUrl),
        _modelFile(dir),
        weightOffset: 0.05,
        weightSpan: 0.95,
        label: 'Downloading encoder model',
      );
      if (!okModel || _cancelRequested) {
        await refreshStatus();
        return false;
      }

      await refreshStatus();
      return isInstalled;
    } catch (e) {
      _setStatus(
        SemanticModelStatus(
          stage: SemanticModelStage.error,
          detail: 'Download failed: $e',
        ),
      );
      return false;
    } finally {
      if (closeClient) client.close();
    }
  }

  void cancelDownload() {
    _cancelRequested = true;
  }

  Future<bool> _streamToFile(
    http.Client client,
    Uri uri,
    File target, {
    required double weightOffset,
    required double weightSpan,
    required String label,
  }) async {
    final tmp = File('${target.path}.tmp');
    IOSink? sink;
    try {
      final req = http.Request('GET', uri);
      final resp = await client.send(req);
      if (resp.statusCode != 200) return false;
      final total = resp.contentLength ?? 0;
      var received = 0;
      // Throttle progress notifications: chunks can arrive dozens of times a
      // second, and each _setStatus rebuilds every listener. Notify at most
      // every 200 ms or per 512 KB received; the final notify below always
      // fires so listeners end on the true progress value.
      const notifyMinBytes = 512 * 1024;
      const notifyMinIntervalMs = 200;
      var lastNotifiedBytes = 0;
      var lastNotifiedAtMs = 0;
      final notifyWatch = Stopwatch()..start();
      void notifyProgress(int bytes, double frac) {
        _setStatus(
          SemanticModelStatus(
            stage: SemanticModelStage.downloading,
            progress: (weightOffset + weightSpan * frac).clamp(0.0, 1.0),
            detail: total > 0
                ? '$label (${(frac * 100).round()}%)'
                : '$label (${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB)',
          ),
        );
      }

      final outSink = tmp.openWrite();
      sink = outSink;
      await for (final chunk in resp.stream) {
        if (_cancelRequested) {
          await outSink.close();
          sink = null;
          if (tmp.existsSync()) await tmp.delete();
          return false;
        }
        outSink.add(chunk);
        received += chunk.length;
        final nowMs = notifyWatch.elapsedMilliseconds;
        if (received - lastNotifiedBytes >= notifyMinBytes ||
            nowMs - lastNotifiedAtMs >= notifyMinIntervalMs) {
          lastNotifiedBytes = received;
          lastNotifiedAtMs = nowMs;
          final frac = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.5;
          notifyProgress(received, frac);
        }
      }
      // Final notify always (see throttle note above).
      notifyProgress(
        received,
        total > 0 ? (received / total).clamp(0.0, 1.0) : 0.5,
      );
      await outSink.flush();
      await outSink.close();
      sink = null;
      if (tmp.lengthSync() <= 0) {
        await tmp.delete();
        return false;
      }
      if (target.existsSync()) await target.delete();
      await tmp.rename(target.path);
      return true;
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (tmp.existsSync()) await tmp.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Release ONNX runtime memory cleanly.
  Future<void> unloadSession() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final sess = _session;
    _session = null;
    if (sess != null) {
      try {
        await sess.close();
      } catch (_) {}
    }
    if (isInstalled) {
      await refreshStatus();
    }
  }

  /// Unload session and remove downloaded files from disk.
  Future<void> deleteModel() async {
    _cancelRequested = true;
    await unloadSession();
    _tokenizer = null;
    final dir = await modelDirectory();
    if (dir.existsSync()) {
      for (final name in const [
        'model_quantized.onnx',
        'model_quantized.onnx.tmp',
        'tokenizer.json',
        'tokenizer.json.tmp',
      ]) {
        final f = File(p.join(dir.path, name));
        if (f.existsSync()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
    await refreshStatus();
  }

  /// Compute an L2-normalized 384-d embedding for [text], prepending E5
  /// `query: ` or `passage: ` prefix cleanly. Returns `null` if unavailable.
  Future<Float32List?> encode(String text, {required bool isQuery}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final prefixed = isQuery ? 'query: $trimmed' : 'passage: $trimmed';

    try {
      final ready = await _ensureLoaded();
      if (!ready) return null;
      _touchIdleTimer();

      final tokens = _tokenizer!.encode(prefixed, maxLength: 128);
      final out = await _session!.run(tokens);
      if (out == null || out.values.isEmpty) return null;

      return _poolAndNormalize(out.values, out.shape, tokens.attentionMask);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _ensureLoaded() async {
    if (_session != null && _tokenizer != null) return true;
    final dir = await modelDirectory();
    final mf = _modelFile(dir);
    final tf = _tokenizerFile(dir);
    if (!mf.existsSync() || !tf.existsSync()) return false;

    if (_tokenizer == null) {
      // Parse the ~17 MB tokenizer.json off the UI isolate: jsonDecode of the
      // full vocab blocked every frame while the encoder first loaded. The
      // tokenizer's fields are plain data (a String->record vocab map, ints
      // and a bool), so the instance itself is sendable back from the isolate.
      final bytes = await tf.readAsBytes();
      _tokenizer = await Isolate.run(
        () => SentencePieceTokenizer.fromJsonString(utf8.decode(bytes)),
      );
    }
    _session ??= await _sessionFactory(mf.path);
    await refreshStatus();
    return true;
  }

  void _touchIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () {
      unawaited(unloadSession());
    });
  }

  static Float32List _poolAndNormalize(
    Float32List flat,
    List<int> shape,
    Int64List mask,
  ) {
    Float32List vec;
    if (shape.length == 2 && shape[1] > 0) {
      final dim = shape[1];
      vec = Float32List(dim);
      for (var d = 0; d < dim && d < flat.length; d++) {
        vec[d] = flat[d];
      }
    } else if (shape.length == 3 && shape[1] > 0 && shape[2] > 0) {
      final seqLen = shape[1];
      final dim = shape[2];
      vec = Float32List(dim);
      var count = 0.0;
      for (var t = 0; t < seqLen && t < mask.length; t++) {
        if (mask[t] == 0) continue;
        count += 1.0;
        final base = t * dim;
        for (var d = 0; d < dim && base + d < flat.length; d++) {
          vec[d] += flat[base + d];
        }
      }
      if (count > 0) {
        for (var d = 0; d < dim; d++) {
          vec[d] /= count;
        }
      }
    } else {
      vec = Float32List.fromList(flat);
    }

    var normSq = 0.0;
    for (var i = 0; i < vec.length; i++) {
      normSq += vec[i] * vec[i];
    }
    final norm = math.sqrt(normSq);
    if (norm > 1e-12) {
      for (var i = 0; i < vec.length; i++) {
        vec[i] = vec[i] / norm;
      }
    }
    return vec;
  }

  void _setStatus(SemanticModelStatus next) {
    _status = next;
    notifyListeners();
  }
}
