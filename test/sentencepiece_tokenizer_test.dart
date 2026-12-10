import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/semantic/sentencepiece_tokenizer.dart';

void main() {
  final syntheticTokenizerJson = jsonEncode({
    'model': {
      'type': 'Unigram',
      'vocab': [
        ['<s>', 0.0],
        ['<pad>', 0.0],
        ['</s>', 0.0],
        ['<unk>', 0.0],
        ['\u2581ospf', -1.2],
        ['\u2581neighbor', -1.4],
        ['\u2581hello', -1.1],
        ['\u2581ش', -2.5],
        ['بكة', -2.0],
        ['\u2581شبكة', -1.0],
        ['\u2581بطيئة', -1.1],
        ['\u2581bgp', -1.3],
        ['s', -3.0],
      ],
    },
    'added_tokens': [
      {'id': 0, 'content': '<s>'},
      {'id': 1, 'content': '<pad>'},
      {'id': 2, 'content': '</s>'},
      {'id': 3, 'content': '<unk>'},
    ],
  });

  test(
    'SentencePieceTokenizer encodes English, Arabic, mixed tokens, truncation, and padding',
    () {
      final tok = SentencePieceTokenizer.fromJsonString(syntheticTokenizerJson);
      expect(tok.bosId, 0);
      expect(tok.padId, 1);
      expect(tok.eosId, 2);
      expect(tok.unkId, 3);

      // Mixed English + Arabic sentence picks whole SentencePiece tokens cleanly
      final mixed = tok.encode('ospf شبكة بطيئة', padToMaxLength: false);
      expect(mixed.inputIds.first, 0);
      expect(mixed.inputIds.last, 2);
      expect(mixed.inputIds, containsAll([4, 9, 10]));
      expect(mixed.attentionMask.every((v) => v == 1), isTrue);

      // Unknown pieces gracefully emit <unk> without throwing and pad to maxLength
      final padded = tok.encode(
        'ospf zzzzz',
        maxLength: 8,
        padToMaxLength: true,
      );
      expect(padded.length, 8);
      expect(padded.inputIds.length, 8);
      expect(padded.inputIds.sublist(0, 4), [0, 4, 3, 2]);
      expect(padded.attentionMask, [1, 1, 1, 1, 0, 0, 0, 0]);
      expect(padded.inputIds.sublist(4), [1, 1, 1, 1]);

      // Truncation respects maxLength including BOS and EOS
      final truncated = tok.encode(
        'ospf neighbor bgp hello شبكة بطيئة',
        maxLength: 5,
      );
      expect(truncated.length, 5);
      expect(truncated.inputIds.first, 0);
      expect(truncated.inputIds.last, 2);
    },
  );
}
