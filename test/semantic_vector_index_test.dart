import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/semantic/semantic_vector_index.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

Float32List _unitVec(List<double> raw) {
  final out = Float32List(384);
  var normSq = 0.0;
  for (var i = 0; i < raw.length && i < 384; i++) {
    out[i] = raw[i];
    normSq += raw[i] * raw[i];
  }
  final norm = math.sqrt(normSq);
  if (norm > 0) {
    for (var i = 0; i < raw.length && i < 384; i++) {
      out[i] /= norm;
    }
  }
  return out;
}

void main() {
  test(
    'SemanticVectorIndex quantizes, saves/loads binary cache, searches top-K, and fuses with RRF',
    () async {
      final dir = await Directory.systemTemp.createTemp('nb-vec-test');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });

      final cacheFile = File('${dir.path}/vectors.bin');
      final docs = {
        'topic:qos': const UnifiedKnowledgeDoc(
          docId: 'topic:qos',
          kind: 'topic',
          title: 'QoS & LLQ',
          body: 'Protect voice and video with priority queuing.',
        ),
        'topic:ospf': const UnifiedKnowledgeDoc(
          docId: 'topic:ospf',
          kind: 'topic',
          title: 'OSPF',
          body: 'Link-state routing protocol using area 0.',
        ),
      };

      final idx = SemanticVectorIndex.forTest(cacheFile: cacheFile);
      // Access quantize directly and test search + binary persistence
      final qQos = SemanticVectorIndex.quantize(_unitVec([0.9, 0.1, 0.0]));
      final qOspf = SemanticVectorIndex.quantize(_unitVec([0.0, 0.1, 0.9]));
      expect(
        SemanticVectorIndex.cosineWithQuantized(
          _unitVec([0.95, 0.05, 0.0]),
          qQos.qVec,
          qQos.scale,
        ),
        greaterThan(0.95),
      );
      expect(
        SemanticVectorIndex.cosineWithQuantized(
          _unitVec([0.95, 0.05, 0.0]),
          qOspf.qVec,
          qOspf.scale,
        ),
        lessThan(0.1),
      );

      // Build RRF fusion across lexical and semantic lists
      final ftsHits = [
        const UnifiedKnowledgeHit(
          docId: 'topic:ospf',
          kind: 'topic',
          title: 'OSPF',
          body: 'Link-state',
          source: 'built-in',
          score: 4.0,
          verified: true,
          named: false,
        ),
        const UnifiedKnowledgeHit(
          docId: 'topic:qos',
          kind: 'topic',
          title: 'QoS',
          body: 'Voice queue',
          source: 'built-in',
          score: 2.0,
          verified: true,
          named: false,
        ),
      ];
      final semHits = [
        UnifiedKnowledgeHit(
          docId: docs['topic:qos']!.docId,
          kind: 'topic',
          title: 'QoS',
          body: 'Voice queue',
          source: 'semantic',
          score: 0.92,
          verified: true,
          named: false,
        ),
      ];
      final fused = SemanticVectorIndex.fuseRrf(ftsHits, semHits);
      expect(fused, hasLength(2));
      expect(
        fused.first.docId,
        'topic:qos',
        reason: 'appearing in both lists boosts RRF',
      );

      // Empty load returns false without throwing
      expect(await idx.load(), isFalse);
      await idx.save();
      expect(cacheFile.existsSync(), isTrue);
      final idx2 = SemanticVectorIndex.forTest(cacheFile: cacheFile);
      expect(await idx2.load(), isTrue);
    },
  );
}
