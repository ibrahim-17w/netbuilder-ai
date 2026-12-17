// Equivalence gates for [StreamReplyDecoder] against the legacy
// [ChatService.streamPreview] it replaces on the live streaming path.
//
// The chat screen used to call streamPreview(live.toString()) on every
// arriving chunk: a full regex search plus a full decode of everything that
// had arrived so far, i.e. O(N^2) over a reply. StreamReplyDecoder decodes
// only newly arrived characters. That speed-up is only safe if, for every
// prefix of the payload, the decoder's output is exactly what
// streamPreview(returned) for that prefix - including the awkward prefixes
// a chunk boundary can land on: inside a \uXXXX escape, between the two
// halves of a surrogate pair, between a backslash and its escaped quote,
// or right before the closing quote.
//
// These tests feed the same payloads to both decoders at every possible
// split point (and one code unit at a time) and require identical results
// at every intermediate prefix, not just at the end. A decoder that dropped
// a split escape or finished early at an escaped quote would pass a
// final-only check for some payloads and garble the live bubble for the
// chunkings that actually arrive.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/chat_service.dart';

/// Feed [pieces] to a fresh decoder, requiring exact agreement with
/// [ChatService.streamPreview] on the cumulative payload after each piece,
/// and that the decoder's raw text is the cumulative payload.
void expectDecoderMatchesStreamPreview(List<String> pieces) {
  final decoder = StreamReplyDecoder();
  var cumulative = '';
  for (var i = 0; i < pieces.length; i++) {
    cumulative += pieces[i];
    final decoded = decoder.addChunk(pieces[i]);
    expect(
      decoder.rawText,
      cumulative,
      reason: 'rawText diverged after piece $i of ${pieces.length}',
    );
    expect(
      decoded,
      ChatService.streamPreview(cumulative),
      reason:
          'decoder and streamPreview diverged after piece $i '
          '(${pieces[i].length} chars, cumulative ${cumulative.length} chars)',
    );
  }
}

/// One code unit at a time: splits every escape, surrogate pair and quote.
List<String> oneCodeUnitChunks(String raw) => [
  for (var i = 0; i < raw.length; i++) raw.substring(i, i + 1),
];

List<String> fixedSizeChunks(String raw, int size) => [
  for (var i = 0; i < raw.length; i += size)
    raw.substring(i, i + size > raw.length ? raw.length : i + size),
];

/// A payload whose reply value exercises every escape the legacies handle:
/// newline, tab, escaped quote, escaped backslash, a \u00e9 escape, a
/// surrogate-pair escape (the emoji), plus literal non-ASCII text.
const escapedPayload =
    r'{"reply":"Line one\nLine \"two\" \\ C:\\path\ttab café \ud83d\ude00 end","status":"streaming","actions":[]}';

const escapedDecoded = 'Line one\nLine "two" \\ C:\\path\ttab café 😀 end';

void main() {
  group('StreamReplyDecoder equivalence with streamPreview', () {
    test('final decode of escaped payloads matches hand-decoded text', () {
      final decoder = StreamReplyDecoder()..addChunk(escapedPayload);
      expect(decoder.addChunk(''), escapedDecoded);
      expect(ChatService.streamPreview(escapedPayload), escapedDecoded);
      expect(jsonDecode(escapedPayload)['reply'], escapedDecoded);
    });

    test('one-code-unit chunking matches at every prefix', () {
      expectDecoderMatchesStreamPreview(oneCodeUnitChunks(escapedPayload));
    });

    test('every two-chunk split point matches at every prefix', () {
      for (var split = 0; split <= escapedPayload.length; split++) {
        expectDecoderMatchesStreamPreview([
          escapedPayload.substring(0, split),
          escapedPayload.substring(split),
        ]);
      }
    });

    test('fixed-size chunkings (2/3/5/7/16) match at every prefix', () {
      for (final size in [2, 3, 5, 7, 16]) {
        expectDecoderMatchesStreamPreview(
          fixedSizeChunks(escapedPayload, size),
        );
      }
    });

    test('jsonEncode payload with literal emoji/quotes matches', () {
      const reply = 'Café — “quotes” 😀\nsecond line \\ slash "q" \t tab';
      final encoded = jsonEncode({'reply': reply, 'status': 'streaming'});
      expectDecoderMatchesStreamPreview(oneCodeUnitChunks(encoded));
      expectDecoderMatchesStreamPreview(fixedSizeChunks(encoded, 3));
      final decoder = StreamReplyDecoder()..addChunk(encoded);
      expect(decoder.addChunk(''), reply);
    });

    test('split \\uXXXX escape is held back, then resolved whole', () {
      final decoder = StreamReplyDecoder();
      var cumulative = '';
      void feed(String piece, String? expected) {
        cumulative += piece;
        expect(decoder.addChunk(piece), expected);
        expect(decoder.addChunk(''), ChatService.streamPreview(cumulative));
      }

      // Ends inside the escape: the partial \u00 must not appear yet.
      feed(r'{"reply":"caf\u00', 'caf');
      // Completing the hex resolves é; a lone high-surrogate escape is
      // held verbatim (matching streamPreview) until its pair arrives.
      feed(r'e9 \ud83d', 'café \uD83D');
      feed(r'\ude00!"}', 'café 😀!');
    });

    test('split surrogate-pair escape resolves to the emoji', () {
      const raw = r'{"reply":"emoji: \ud83d\ude00"}';
      expectDecoderMatchesStreamPreview(oneCodeUnitChunks(raw));
      final decoder = StreamReplyDecoder();
      expect(decoder.addChunk(raw), 'emoji: 😀');
      expect(ChatService.streamPreview(raw), 'emoji: 😀');
    });

    test('split escaped quote does not finish the reply early', () {
      final decoder = StreamReplyDecoder();
      // Chunk ends on the backslash of \" : dropped for now, not a quote.
      expect(decoder.addChunk(r'{"reply":"say \'), 'say ');
      // The quote arrives as an escaped quote: text, not the terminator.
      expect(decoder.addChunk(r'"hi'), 'say "hi');
      expect(decoder.addChunk(r'"}'), 'say "hi');
    });

    test('closing quote split: trailing scaffolding is ignored', () {
      final decoder = StreamReplyDecoder();
      expect(decoder.addChunk(r'{"reply":"done'), 'done');
      expect(decoder.addChunk('"'), 'done');
      expect(decoder.addChunk(r',"status":"ok"}'), 'done');
      // Anything after the closing quote never changes the result.
      expect(decoder.addChunk('{"reply":"other"}'), 'done');
    });

    test('reply key itself split across chunks stays null until complete', () {
      final decoder = StreamReplyDecoder();
      expect(decoder.addChunk('{"rep'), isNull);
      expect(decoder.addChunk('ly"  :  '), isNull);
      expect(decoder.addChunk('"spaced"}'), 'spaced');
      expectDecoderMatchesStreamPreview(
        oneCodeUnitChunks('{"reply"  :  "spaced"}'),
      );
    });

    test(
      'reply key after other fields is found, as streamPreview finds it',
      () {
        expectDecoderMatchesStreamPreview(
          oneCodeUnitChunks('{"status":"x","reply":"later"}'),
        );
        final decoder = StreamReplyDecoder()
          ..addChunk('{"status":"x","reply":"later"}');
        expect(decoder.addChunk(''), 'later');
      },
    );

    test('empty reply value decodes to empty string, not null', () {
      final decoder = StreamReplyDecoder();
      expect(decoder.addChunk('{"reply":"'), '');
      expect(decoder.addChunk('"}'), '');
      expect(ChatService.streamPreview('{"reply":""}'), '');
    });

    test('invalid \\u hex is skipped exactly as streamPreview skips it', () {
      // \u00ZZ does not parse as hex: legacy writes nothing for the whole
      // escape and resumes after it.
      expectDecoderMatchesStreamPreview(
        oneCodeUnitChunks(r'{"reply":"a\u00ZZb"}'),
      );
      expect(ChatService.streamPreview(r'{"reply":"a\u00ZZb"}'), 'ab');
    });

    test('empty chunks interleaved do not change the decode', () {
      final decoder = StreamReplyDecoder();
      expect(decoder.addChunk(''), isNull);
      expect(decoder.addChunk('{"reply":"ab'), 'ab');
      expect(decoder.addChunk(''), 'ab');
      expect(decoder.addChunk(r'\n'), 'ab\n');
      expect(decoder.addChunk(''), 'ab\n');
      expect(decoder.addChunk(r'"}'), 'ab\n');
      expect(decoder.addChunk(''), 'ab\n');
    });

    test('payloads without a reply key stay null, raw text preserved', () {
      for (final raw in [
        'plain status text, no json at all',
        '{"status":"thinking","step":2}',
        '{"reply":123}',
      ]) {
        expectDecoderMatchesStreamPreview(oneCodeUnitChunks(raw));
        final decoder = StreamReplyDecoder();
        for (final piece in oneCodeUnitChunks(raw)) {
          expect(decoder.addChunk(piece), isNull);
        }
        expect(decoder.rawText, raw);
        expect(ChatService.streamPreview(raw), isNull);
      }
    });
  });
}
