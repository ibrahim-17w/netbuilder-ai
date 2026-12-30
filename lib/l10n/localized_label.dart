import 'package:flutter/material.dart';

String localizedCopy(BuildContext context, String english, String arabic) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ar'
    ? arabic
    : english;

/// Follows locale changes even inside const menus, decorations and dialogs.
class LocalizedLabel extends StatelessWidget {
  const LocalizedLabel(
    this.english,
    this.arabic, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textDirection,
  });

  /// Evaluate each interpolated value once. Translators may reorder slots.
  factory LocalizedLabel.message(
    String english,
    String arabic,
    List<String> values, {
    Key? key,
    TextStyle? style,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,
    bool? softWrap,
    TextDirection? textDirection,
  }) {
    String fill(String template, bool isolate) =>
        template.replaceAllMapped(RegExp(r'\{(\d+)\}'), (match) {
          final value = values[int.parse(match[1]!)];
          return isolate ? '\u2068$value\u2069' : value;
        });
    return LocalizedLabel(
      fill(english, false),
      fill(arabic, true),
      key: key,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
      textDirection: textDirection,
    );
  }

  final String english;
  final String arabic;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) => Text(
    localizedCopy(context, english, arabic),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
    textDirection: textDirection,
  );
}
