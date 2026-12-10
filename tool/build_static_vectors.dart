// Desktop helper utility to precompute an INT8 `vectors.bin` (`NBVEC1`) pack
// for `UnifiedKnowledgeIndex.staticDocs` once a local `multilingual-e5-small`
// ONNX model is installed on this machine. Not bundled into app binaries.
//
// Usage (from project root via Flutter/Dart test or Flutter desktop runner):
//   dart run tool/build_static_vectors.dart [output_path]
import 'dart:io';

import 'package:net_builder/services/semantic/semantic_encoder_service.dart';
import 'package:net_builder/services/semantic/semantic_vector_index.dart';
import 'package:net_builder/services/unified_knowledge_store.dart';

Future<void> main(List<String> args) async {
  final outPath = args.isNotEmpty
      ? args.first
      : 'build/semantic_precomputed/vectors.bin';
  final encoder = SemanticEncoderService.instance;
  await encoder.refreshStatus();
  if (!encoder.isInstalled) {
    stderr.writeln(
      'Semantic model not installed yet at ${(await encoder.modelDirectory()).path}.\n'
      'Download multilingual-e5-small from NetBuilder Settings first.',
    );
    exitCode = 1;
    return;
  }

  final outFile = File(outPath);
  final index = SemanticVectorIndex.withCacheFile(outFile);
  final docs = UnifiedKnowledgeIndex.staticDocs;
  stdout.writeln(
    'Encoding ${docs.length} static corpus entries '
    '(hash=${UnifiedKnowledgeIndex.staticCorpusHash})...',
  );
  await index.buildOrUpdate(
    docs: docs,
    corpusHash: UnifiedKnowledgeIndex.staticCorpusHash,
    encoder: encoder,
    onProgress: (done, total) {
      if (done % 50 == 0 || done == total) {
        stdout.writeln('  $done/$total encoded');
      }
    },
  );
  final bytes = index.exportBinaryBytes();
  await outFile.parent.create(recursive: true);
  await outFile.writeAsBytes(bytes, flush: true);
  stdout.writeln(
    'Wrote ${outFile.path} (${(bytes.length / 1024).toStringAsFixed(1)} KB, '
    '${index.length} vectors).',
  );
}
