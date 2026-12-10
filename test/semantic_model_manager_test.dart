import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:net_builder/services/semantic/semantic_encoder_service.dart';
import 'package:net_builder/services/semantic/semantic_vector_index.dart';
import 'package:net_builder/services/semantic/sentencepiece_tokenizer.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

class _FakeHttpClient extends http.BaseClient {
  final Map<String, List<int>> payloads;
  _FakeHttpClient(this.payloads);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = payloads['${request.url}'];
    if (bytes == null) {
      return http.StreamedResponse(const Stream.empty(), 404);
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      200,
      contentLength: bytes.length,
    );
  }
}

class _FakeSession implements SemanticSessionHandle {
  bool closed = false;
  TokenizedInput? lastInput;

  @override
  List<String> get inputNames => [
    'input_ids',
    'attention_mask',
    'token_type_ids',
  ];

  @override
  List<String> get outputNames => ['last_hidden_state'];

  @override
  Future<({Float32List values, List<int> shape})?> run(
    TokenizedInput input,
  ) async {
    lastInput = input;
    // Emit [1, seqLen, 4] synthetic hidden states; if query mentions 'qos'
    // token id 4, put strong signal along dimension 0, else dimension 1.
    final seqLen = input.length;
    const dim = 4;
    final out = Float32List(seqLen * dim);
    final isQos = input.inputIds.contains(4);
    for (var t = 0; t < seqLen; t++) {
      out[t * dim + (isQos ? 0 : 1)] = 2.0;
    }
    return (values: out, shape: [1, seqLen, dim]);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

void main() {
  final fakeTokJson = jsonEncode({
    'model': {
      'vocab': [
        ['<s>', 0.0],
        ['<pad>', 0.0],
        ['</s>', 0.0],
        ['<unk>', 0.0],
        ['\u2581qos', -1.0],
        ['\u2581bgp', -1.0],
        ['\u2581query:', -1.0],
        ['\u2581passage:', -1.0],
      ],
    },
  });

  test(
    'SemanticEncoderService downloads atomically, encodes with E5 prefix & pooling, builds vector index, auto-unloads, and deletes cleanly',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-sem-mgr');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });

      final fakeClient = _FakeHttpClient({
        SemanticEncoderService.tokenizerUrl: utf8.encode(fakeTokJson),
        SemanticEncoderService.modelUrl: [1, 2, 3, 4, 5, 6],
      });

      late _FakeSession createdSession;
      final encoder = SemanticEncoderService.forTest(
        rootDir: dir,
        httpClient: fakeClient,
        idleTimeout: const Duration(milliseconds: 60),
        sessionFactory: (path) async {
          createdSession = _FakeSession();
          return createdSession;
        },
      );

      await encoder.refreshStatus();
      expect(encoder.isInstalled, isFalse);

      final ok = await encoder.downloadModel();
      expect(ok, isTrue);
      expect(encoder.isInstalled, isTrue);

      final qVec = await encoder.encode('qos freeze', isQuery: true);
      expect(qVec, isNotNull);
      expect(qVec!.length, 4);
      expect(
        qVec[0],
        closeTo(1.0, 1e-5),
        reason: 'L2 normalized mean pooled dim 0',
      );
      expect(
        createdSession.lastInput!.inputIds,
        contains(6),
        reason: 'query: prefix encoded',
      );
      expect(encoder.isLoaded, isTrue);

      // Build vector cache + search end-to-end
      final vecIdx = SemanticVectorIndex.forTest(
        cacheFile: File('${dir.path}/vectors.bin'),
      );
      const docs = [
        UnifiedKnowledgeDoc(
          docId: 'topic:qos',
          kind: 'topic',
          title: 'qos',
          body: 'qos voice priority',
        ),
        UnifiedKnowledgeDoc(
          docId: 'topic:bgp',
          kind: 'topic',
          title: 'bgp',
          body: 'bgp autonomous system',
        ),
      ];
      await vecIdx.buildOrUpdate(
        docs: docs,
        corpusHash: 'test-hash',
        encoder: encoder,
        batchSize: 1,
      );
      expect(vecIdx.length, 2);

      final hits = vecIdx.search(
        qVec,
        limit: 2,
        docLookup: {for (final d in docs) d.docId: d},
      );
      expect(hits, isNotEmpty);
      expect(hits.first.docId, 'topic:qos');

      // Idle timer automatically closes session to free RAM
      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(createdSession.closed, isTrue);
      expect(encoder.isLoaded, isFalse);

      // Delete removes files and updates status
      await encoder.deleteModel();
      expect(encoder.isInstalled, isFalse);
    },
  );
}
