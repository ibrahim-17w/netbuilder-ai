import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:net_builder/services/semantic/semantic_encoder_service.dart';
import 'package:net_builder/services/semantic/semantic_vector_index.dart';
import 'package:net_builder/services/semantic/sentencepiece_tokenizer.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

class _PackHttpClient extends http.BaseClient {
  final Map<String, List<int>> responses;
  _PackHttpClient(this.responses);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final data = responses['${request.url}'];
    if (data == null) {
      return http.StreamedResponse(const Stream.empty(), 404);
    }
    return http.StreamedResponse(
      Stream.value(data),
      200,
      contentLength: data.length,
    );
  }
}

class _CountingFakeSession implements SemanticSessionHandle {
  int runCount = 0;

  @override
  List<String> get inputNames => ['input_ids', 'attention_mask'];

  @override
  List<String> get outputNames => ['sentence_embedding'];

  @override
  Future<({Float32List values, List<int> shape})?> run(
    TokenizedInput input,
  ) async {
    runCount++;
    // 384-d unit vector aligned slightly per runCount so cosine scores differ cleanly.
    final vec = Float32List(SemanticEncoderService.embeddingDim);
    vec[0] = 1.0;
    vec[1] = 0.05 * runCount;
    return (values: vec, shape: [1, SemanticEncoderService.embeddingDim]);
  }

  @override
  Future<void> close() async {}
}

void main() {
  final fakeTokJson = jsonEncode({
    'model': {
      'vocab': [
        ['<s>', 0.0],
        ['<pad>', 0.0],
        ['</s>', 0.0],
        ['<unk>', 0.0],
        ['\u2581query:', -1.0],
        ['\u2581passage:', -1.0],
        ['\u2581contoso', -1.0],
      ],
    },
  });

  test(
    'Precomputed NBVEC1 export/import validates corpus hash & incremental dynamic sync encodes only changed docs',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-sem-inc');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });

      final modelDir = Directory('${dir.path}/model');
      final session = _CountingFakeSession();
      final modelClient = _PackHttpClient({
        SemanticEncoderService.tokenizerUrl: utf8.encode(fakeTokJson),
        SemanticEncoderService.modelUrl: [1, 2, 3, 4],
      });
      final encoder = SemanticEncoderService.forTest(
        rootDir: modelDir,
        httpClient: modelClient,
        sessionFactory: (_) async => session,
      );
      await encoder.downloadModel();

      final builderIndex = SemanticVectorIndex.forTest(
        cacheFile: File('${dir.path}/builder.bin'),
      );
      await builderIndex.buildOrUpdate(
        docs: const [
          UnifiedKnowledgeDoc(
            docId: 'topic:ospf',
            kind: 'topic',
            title: 'OSPF',
            body: 'Area 0 link-state routing.',
          ),
        ],
        corpusHash: 'hash-v1',
        encoder: encoder,
      );
      expect(session.runCount, 1);
      final packedBytes = builderIndex.exportBinaryBytes();

      // Precomputed pack download + validation
      final packUrl = 'https://example.invalid/vectors.bin';
      final consumerIndex = SemanticVectorIndex.forTest(
        cacheFile: File('${dir.path}/consumer.bin'),
      );
      final okDownload = await consumerIndex.downloadPrecomputedStatic(
        expectedCorpusHash: 'hash-v1',
        url: packUrl,
        client: _PackHttpClient({packUrl: packedBytes}),
      );
      expect(okDownload, isTrue);
      expect(consumerIndex.length, 1);

      // Mismatched hash and HTTP 404 fail closed without clobbering existing index
      expect(
        await consumerIndex.importPrecomputedBytes(
          packedBytes,
          expectedCorpusHash: 'wrong-hash',
        ),
        isFalse,
      );
      expect(
        await consumerIndex.downloadPrecomputedStatic(
          expectedCorpusHash: 'hash-v1',
          url: 'https://example.invalid/missing.bin',
          client: _PackHttpClient({packUrl: packedBytes}),
        ),
        isFalse,
      );
      expect(consumerIndex.length, 1);

      // Incremental dynamic sync encodes only newly added dynamic entries
      final dyn1 = const UnifiedKnowledgeDoc(
        docId: 'learned:42',
        kind: 'learned',
        title: 'Contoso branch WAN rule',
        body: 'Use BGP AS 65042 on branch edge routers.',
      );
      session.runCount = 0;
      expect(await consumerIndex.syncDynamicDocs([dyn1], encoder), 1);
      expect(session.runCount, 1);
      expect(consumerIndex.length, 2);

      // Identical second sync does zero inference work
      expect(await consumerIndex.syncDynamicDocs([dyn1], encoder), 0);
      expect(session.runCount, 1);

      // Removing dynamic doc prunes only learned:42 and preserves static topic:ospf
      expect(await consumerIndex.syncDynamicDocs(const [], encoder), 0);
      expect(consumerIndex.length, 1);
    },
  );
}
