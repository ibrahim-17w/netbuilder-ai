import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Tokenized sequences formatted for ONNX encoder models (`input_ids`,
/// `attention_mask`, `token_type_ids`).
class TokenizedInput {
  final Int64List inputIds;
  final Int64List attentionMask;
  final Int64List tokenTypeIds;
  final int length;

  const TokenizedInput({
    required this.inputIds,
    required this.attentionMask,
    required this.tokenTypeIds,
    required this.length,
  });
}

/// Pure-Dart HuggingFace `tokenizer.json` loader + SentencePiece Unigram
/// Viterbi encoder supporting English, Arabic, and mixed scripts offline.
class SentencePieceTokenizer {
  final Map<String, ({int id, double score})> _vocab;
  final int bosId;
  final int padId;
  final int eosId;
  final int unkId;
  final bool lowercase;
  final int _maxPieceLength;

  SentencePieceTokenizer._({
    required this._vocab,
    required this.bosId,
    required this.padId,
    required this.eosId,
    required this.unkId,
    required this.lowercase,
    required this._maxPieceLength,
  });

  int get vocabSize => _vocab.length;

  factory SentencePieceTokenizer.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      if (decoded is Map) {
        return SentencePieceTokenizer.fromJsonMap(
          Map<String, dynamic>.from(decoded),
        );
      }
      throw const FormatException('tokenizer.json root must be a JSON object.');
    }
    return SentencePieceTokenizer.fromJsonMap(decoded);
  }

  factory SentencePieceTokenizer.fromJsonMap(Map<String, dynamic> root) {
    final model = root['model'];
    if (model is! Map) {
      throw const FormatException('tokenizer.json missing model section.');
    }

    final vocab = <String, ({int id, double score})>{};
    var maxPieceLen = 1;
    final rawVocab = model['vocab'];

    if (rawVocab is List) {
      for (var i = 0; i < rawVocab.length; i++) {
        final item = rawVocab[i];
        if (item is List && item.isNotEmpty) {
          final piece = '${item[0]}';
          final score = item.length > 1 && item[1] is num
              ? (item[1] as num).toDouble()
              : -10.0;
          vocab[piece] = (id: i, score: score);
          if (piece.length > maxPieceLen) maxPieceLen = piece.length;
        }
      }
    } else if (rawVocab is Map) {
      rawVocab.forEach((key, val) {
        final piece = '$key';
        final id = val is num ? val.toInt() : 0;
        vocab[piece] = (id: id, score: -1.0);
        if (piece.length > maxPieceLen) maxPieceLen = piece.length;
      });
    } else {
      throw const FormatException('Unsupported tokenizer.json vocab format.');
    }

    var bosId = vocab['<s>']?.id ?? vocab['[CLS]']?.id ?? 0;
    var padId = vocab['<pad>']?.id ?? vocab['[PAD]']?.id ?? 1;
    var eosId = vocab['</s>']?.id ?? vocab['[SEP]']?.id ?? 2;
    var unkId = vocab['<unk>']?.id ?? vocab['[UNK]']?.id ?? 3;

    final addedTokens = root['added_tokens'];
    if (addedTokens is List) {
      for (final raw in addedTokens) {
        if (raw is! Map) continue;
        final content = '${raw['content'] ?? ''}';
        final id = (raw['id'] as num?)?.toInt();
        if (id == null || content.isEmpty) continue;
        vocab.putIfAbsent(content, () => (id: id, score: 0.0));
        switch (content) {
          case '<s>':
          case '[CLS]':
            bosId = id;
          case '<pad>':
          case '[PAD]':
            padId = id;
          case '</s>':
          case '[SEP]':
            eosId = id;
          case '<unk>':
          case '[UNK]':
            unkId = id;
        }
      }
    }

    var lowercase = false;
    final normalizer = root['normalizer'];
    if (normalizer is Map) {
      if (normalizer['lowercase'] == true) {
        lowercase = true;
      } else if (normalizer['normalizers'] is List) {
        for (final n in normalizer['normalizers'] as List) {
          if (n is Map && n['type'] == 'Lowercase') {
            lowercase = true;
          }
        }
      }
    }

    return SentencePieceTokenizer._(
      vocab: vocab,
      bosId: bosId,
      padId: padId,
      eosId: eosId,
      unkId: unkId,
      lowercase: lowercase,
      maxPieceLength: math.max(1, maxPieceLen),
    );
  }

  /// Encode [text] with BOS/EOS framing, capped at [maxLength] (default 128).
  TokenizedInput encode(
    String text, {
    int maxLength = 128,
    bool padToMaxLength = false,
  }) {
    final clean = _normalizeText(text);
    final pieceIds = <int>[];
    if (clean.isNotEmpty) {
      // Split into whitespace-delimited chunks while prefixing SentencePiece
      // metaspace `\u2581` to each token so piece boundaries align cleanly.
      final words = clean.split(' ');
      for (final word in words) {
        if (word.isEmpty) continue;
        _viterbiEncode('\u2581$word', pieceIds);
        if (pieceIds.length >= maxLength - 2) break;
      }
    }

    final maxContent = math.max(0, maxLength - 2);
    final body = pieceIds.length > maxContent
        ? pieceIds.sublist(0, maxContent)
        : pieceIds;

    final unpaddedLen = body.length + 2;
    final totalLen = padToMaxLength
        ? math.max(maxLength, unpaddedLen)
        : unpaddedLen;

    final inputIds = Int64List(totalLen);
    final attentionMask = Int64List(totalLen);
    final tokenTypeIds = Int64List(totalLen);

    inputIds[0] = bosId;
    attentionMask[0] = 1;
    for (var i = 0; i < body.length; i++) {
      inputIds[i + 1] = body[i];
      attentionMask[i + 1] = 1;
    }
    inputIds[body.length + 1] = eosId;
    attentionMask[body.length + 1] = 1;

    for (var i = unpaddedLen; i < totalLen; i++) {
      inputIds[i] = padId;
      attentionMask[i] = 0;
    }

    return TokenizedInput(
      inputIds: inputIds,
      attentionMask: attentionMask,
      tokenTypeIds: tokenTypeIds,
      length: totalLen,
    );
  }

  static final RegExp _whitespaceRun = RegExp(r'\s+');

  String _normalizeText(String raw) {
    var out = raw.replaceAll(_whitespaceRun, ' ').trim();
    if (lowercase) out = out.toLowerCase();
    return out;
  }

  void _viterbiEncode(String chunk, List<int> out) {
    final n = chunk.length;
    if (n == 0) return;

    final bestScore = List<double>.filled(n + 1, double.negativeInfinity);
    final bestLen = List<int>.filled(n + 1, 1);
    final bestId = List<int>.filled(n + 1, unkId);
    bestScore[0] = 0.0;

    for (var i = 0; i < n; i++) {
      if (bestScore[i].isInfinite) continue;
      final limit = math.min(n, i + _maxPieceLength);
      var matchedAny = false;
      for (var j = i + 1; j <= limit; j++) {
        final sub = chunk.substring(i, j);
        final entry = _vocab[sub];
        if (entry == null) continue;
        matchedAny = true;
        final candidate = bestScore[i] + entry.score;
        if (candidate > bestScore[j]) {
          bestScore[j] = candidate;
          bestLen[j] = j - i;
          bestId[j] = entry.id;
        }
      }
      // Fallback one code-unit (surrogate-pair safe) to <unk> if no subpiece matched.
      if (!matchedAny || bestScore[i + 1].isInfinite) {
        final step = _charStepAt(chunk, i);
        final nextIdx = i + step;
        final penalty = bestScore[i] - 20.0;
        if (penalty > bestScore[nextIdx]) {
          bestScore[nextIdx] = penalty;
          bestLen[nextIdx] = step;
          bestId[nextIdx] = unkId;
        }
      }
    }

    final reversed = <int>[];
    var cursor = n;
    while (cursor > 0) {
      final len = bestLen[cursor];
      final id = bestId[cursor];
      // Collapse consecutive <unk> tokens to mirror SentencePiece behavior.
      if (id != unkId || reversed.isEmpty || reversed.last != unkId) {
        reversed.add(id);
      }
      cursor -= len;
    }
    for (var i = reversed.length - 1; i >= 0; i--) {
      out.add(reversed[i]);
    }
  }

  static int _charStepAt(String s, int i) {
    if (i + 1 < s.length) {
      final code = s.codeUnitAt(i);
      if (code >= 0xD800 && code <= 0xDBFF) return 2;
    }
    return 1;
  }
}
