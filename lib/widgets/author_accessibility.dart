import 'package:flutter/material.dart';

enum AuthorAccessIssue { color, diagram }

/// Local advisory. Heuristics are intentionally narrow; this is not an
/// accessibility certification and never enters rubric generation/grading.
class AuthorAccessibility extends StatelessWidget {
  const AuthorAccessibility({
    super.key,
    required this.text,
    required this.arabic,
  });

  final String text;
  final bool arabic;

  static List<AuthorAccessIssue> inspect(String value) {
    if (value.trim().isEmpty) return const [];
    final plain = value.toLowerCase().replaceAll(
      RegExp(r'[\u064B-\u065F]'),
      '',
    );
    final hue = RegExp(
      r'\b(?:red|green|blue|orange|yellow|purple|colour|color)\b'
      r'|(?:الأحمر|الأخضر|الأزرق|الأصفر|اللون|البرتقالي|البنفسجي)',
      unicode: true,
    );
    final cableOrOnly = RegExp(
      r'\b(?:only|cable|link|port|arrow|node|mark|highlighted)\b'
      r'|(?:فقط|الرابط|الكابل|المنفذ|السهم|العقدة)',
      unicode: true,
    );
    final nonColorId = RegExp(
      r'\b(?:vlan\s*[0-9]+|(?:port|link|label|device)\s+[a-z]{0,6}[0-9]+(?:/[0-9]+)*|'
      r'(?:fa|gi|eth|g|se)[0-9]+/[0-9]+|dotted|dashed|labelled|labeled)\b'
      r'|(?:المخطط المنقط|المخطط المتقطع|الرابط المتقطع|علامة نصية|تسمية نصية)',
      unicode: true,
    );
    final segments = plain.split(RegExp(r'[.!?؟\n]+'));
    final color = segments.any(
      (segment) =>
          hue.hasMatch(segment) &&
          cableOrOnly.hasMatch(segment) &&
          !nonColorId.hasMatch(segment),
    );
    final diagram = RegExp(
      r'\b(?:see|use|refer to|shown in|matches?)\s+(?:the |this |above |below |attached )?(?:diagram|image|picture|illustration|figure)\b'
      r'|(?:انظر إلى (?:الرسم|المخطط|الصورة)|راجع (?:الرسم|المخطط|الصورة)|حسب (?:الرسم|المخطط|الصورة)|كما (?:يظهر|هو) في (?:الرسم|المخطط|الصورة))',
      unicode: true,
    ).hasMatch(plain);
    final description = RegExp(
      r'(?:diagram description|text alternative|alt text|وصف الرسم|وصف المخطط|وصف الصورة|بديل نصي)\s*[:：]\s*[^\n]{10,}',
      unicode: true,
    ).hasMatch(plain);
    return [
      if (color) AuthorAccessIssue.color,
      if (diagram && !description) AuthorAccessIssue.diagram,
    ];
  }

  String _t(String en, String ar) => arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final issues = inspect(text);
    if (issues.isEmpty) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Card(
        key: const ValueKey('lab-author-accessibility-advisory'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t('Accessibility advice (optional)', 'إرشادات إتاحة اختيارية'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (issues.contains(AuthorAccessIssue.color))
                Text(
                  _t(
                    'This may rely on color. Also name the device, port, link label or line pattern.',
                    'قد تعتمد التعليمات على اللون. اذكر أيضاً اسم الجهاز أو المنفذ أو تسمية الرابط أو نمط الخط.',
                  ),
                ),
              if (issues.contains(AuthorAccessIssue.diagram))
                Text(
                  _t(
                    'Add a plain-text description so learners can complete this without seeing the diagram. Start with “Diagram description:”.',
                    'أضف وصفاً نصياً حتى يتمكّن المتعلّم من الحل دون رؤية الرسم. ابدأ بعبارة «وصف المخطط:».',
                  ),
                ),
              Text(
                _t(
                  'This does not change scoring or block saving.',
                  'لا يغيّر هذا الدرجات ولا يمنع الحفظ.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
