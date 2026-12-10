import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Accessibility lock-in: every icon-only button in the app must carry a
/// `tooltip:` (or an explicit `semanticLabel:`). In Flutter a tooltip is
/// also the screen-reader label, so an icon button without one is a button
/// a screen-reader user hears as nothing - the topology canvas has a full
/// semantics treatment (see topology_canvas_test.dart), and this test keeps
/// the rest of the app from drifting back to icon-only silence.
///
/// The scan is deliberately simple - string/comment stripping plus balanced
/// parens - and knows the one false positive in the tree
/// (`IconButton.styleFrom` is a style helper, not a button).
void main() {
  test('every icon-only button has a tooltip or semantic label', () {
    final lib = Directory('lib');
    expect(
      lib.existsSync(),
      isTrue,
      reason: 'run from the package root so lib/ is reachable',
    );

    final offenders = <String>[];
    final pattern = RegExp(
      r'\b(IconButton|PopupMenuButton|FloatingActionButton)(\.\w+)?\s*\(',
    );

    for (final entity in lib.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = _stripStringsAndComments(entity.readAsStringSync());
      for (final match in pattern.allMatches(text)) {
        final kind = match.group(1)!;
        final named = match.group(2);
        // IconButton.styleFrom builds a style, not a widget.
        if (kind == 'IconButton' && named == '.styleFrom') continue;
        final block = _balancedBlock(text, match.end);
        if (block == null) continue;
        if (!block.contains('tooltip:') && !block.contains('semanticLabel')) {
          final line = text.substring(0, match.start).split('\n').length;
          offenders.add('${entity.path}:$line ($kind)');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'icon-only buttons without a tooltip/semantic label:\n'
          '${offenders.join('\n')}',
    );
  });
}

/// Replace string literals and comments with spaces of the same length so
/// parens and keywords inside them cannot confuse the scan, while offsets
/// (and therefore line numbers) stay aligned with the original source.
String _stripStringsAndComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      final stop = end < 0 ? source.length : end;
      out.write(' ' * (stop - i));
      i = stop;
      continue;
    }
    if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i);
      final stop = end < 0 ? source.length : end + 2;
      out.write(' ' * (stop - i));
      i = stop;
      continue;
    }
    final c = source[i];
    if (c == "'" || c == '"') {
      final raw = i > 0 && source[i - 1] == 'r';
      out.write('  ');
      i++;
      while (i < source.length) {
        final ch = source[i];
        if (!raw && ch == r'\') {
          out.write('  ');
          i += 2;
          continue;
        }
        if (ch == c) {
          out.write(' ');
          i++;
          break;
        }
        if (ch == r'$' && i + 1 < source.length && source[i + 1] == '{') {
          // Keep interpolation bodies: they are code, and a tooltip value
          // built by interpolation still needs its keyword visible. The
          // braces are outside strings for paren counting purposes only
          // when balanced, which interpolation guarantees.
          out.write('  ');
          i += 2;
          var depth = 1;
          while (i < source.length && depth > 0) {
            final inner = source[i];
            out.write(inner);
            if (inner == '{') depth++;
            if (inner == '}') depth--;
            i++;
          }
          continue;
        }
        out.write(ch == '\n' ? '\n' : ' ');
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// The text of the parenthesised block whose opening paren ends just before
/// [from], or null when the parens never balance (should not happen in
/// compilable Dart).
String? _balancedBlock(String text, int from) {
  var depth = 1;
  var i = from;
  while (i < text.length && depth > 0) {
    final c = text[i];
    if (c == '(') depth++;
    if (c == ')') depth--;
    i++;
  }
  return depth == 0 ? text.substring(from, i) : null;
}
