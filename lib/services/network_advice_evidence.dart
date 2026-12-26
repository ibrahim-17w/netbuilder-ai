import 'network_study_entry.dart';

/// Labels for provenance, not verdicts. None of these limits the simulator,
/// executes a diagnostic, or promotes a modeled/saved value to runtime proof.
abstract final class NetworkAdviceEvidence {
  static final _normative = RegExp(
    r'^(?:RFC\s+\d+|IEEE\s+\d|W3C\s|ITU(?:-T)?\s|ISO(?:/IEC)?\s+\d)',
    caseSensitive: false,
  );
  static final _platform = RegExp(
    r'\b(Packet\s+Tracer|GNS3|Cisco\s+IOS(?:\s+XE)?|IOS(?:\s+XE)?|EVE-NG)\b(?:\s*(?:(?:version|release|v)\s*)?(\d+(?:\.\d+){1,3}(?:[a-z][a-z0-9]*)?))?',
    caseSensitive: false,
  );
  static final _compatibility = RegExp(
    r'\b(supports?|supported|compatib\w*|available)\b|يدعم|تدعم|مدعوم|متوافق|متاح',
    caseSensitive: false,
  );
  static final _operation = RegExp(
    r'\b(build|generate|deploy|export|install|execute|run|apply)\b|ابنِ|أنشئ|صدّر|شغّل',
    caseSensitive: false,
  );

  static String study(NetworkStudyEntry note, {required bool arabic}) {
    final body = arabic ? note.arabic : note.english;
    final references = (note.sourceLabel ?? '')
        .split(';')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (references.isEmpty) return body;
    final standards = references.where(_normative.hasMatch).toList();
    final guides = references.where((s) => !_normative.hasMatch(s)).toList();
    return [
      body,
      if (standards.isNotEmpty)
        '${arabic ? 'المعايير أو المواصفات المرجعية' : 'Standards and specification references'}: ${standards.join('; ')}.',
      if (guides.isNotEmpty)
        '${arabic ? 'مراجع التوثيق' : 'Documentation references'}: ${guides.join('; ')}.',
      arabic
          ? 'هذه مراجع للشرح، وليست نتيجة اختبار لإصدار المحاكي أو الجهاز.'
          : 'These are explanation references, not tests of a simulator release or device.',
    ].join('\n\n');
  }

  /// A version in user input identifies a requested check, not a result.
  /// A generated command or installed application is not such a result.
  static String? unknownVersionSupport(String raw, {required bool arabic}) {
    final text = raw.trim();
    if (text.isEmpty ||
        text.length > 320 ||
        text.contains('\n') ||
        !_compatibility.hasMatch(text) ||
        _operation.hasMatch(text)) {
      return null;
    }
    final match = _platform.firstMatch(text);
    if (match == null) return null;
    final platform = match.group(1)!;
    final version = match.group(2);
    final selected = version == null ? platform : '$platform $version';
    return arabic
        ? 'التوافق مع `$selected` غير متحقّق منه هنا. ${version == null ? 'اذكر الإصدار الدقيق والطراز. ' : ''}'
              'المواصفة العامة أو سطر الإعداد المولّد لا يثبت أن هذه الميزة تعمل في ذلك الإصدار. '
              'ارجع إلى ملاحظات الإصدار أو تحقّق منها في الجهاز أو المحاكي نفسه.'
        : 'Compatibility with `$selected` has not been verified here. ${version == null ? 'Specify the exact release and device model. ' : ''}'
              'A standard or generated command does not show that the feature works in that release. '
              'Check the release documentation or confirm it in that device or simulator.';
  }

  static String savedResult(bool savedSettingsMatch, {required bool arabic}) =>
      savedSettingsMatch
      ? (arabic
            ? '**فحص إعدادات الملف المحفوظ:** تطابقت الإعدادات المفحوصة مع الخطة. لم يُختبر التشغيل في المحاكي أو الجهاز.'
            : '**Saved-file settings checked:** inspected settings matched the plan. Simulator or device runtime was not tested.')
      : (arabic
            ? '**لم يُتحقَّق من الملف المحفوظ:** راجع نتائج الفحص المتوفرة قبل اختبار التشغيل.'
            : '**Saved file not verified:** review the available file checks before testing runtime.');
}
