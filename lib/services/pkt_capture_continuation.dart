import '../models/chat_message.dart';
import '../models/network_intent.dart';
import 'pkt_analysis_chat.dart';

/// A deictic question may refer to the immediately preceding retained audit,
/// not to unreadable screenshot content. Does not call OCR or a provider.
abstract final class PktCaptureContinuation {
  static final _why = RegExp(
    r'^(?:why(?: is this happening| does this happen| did this happen| is that happening| is that| is this)?|لماذا يحدث (?:هذا|ذلك)|ليش (?:هيك|صار هيك|عم يصير هيك))[\s?؟!.]*$',
    caseSensitive: false,
  );
  static final _arabic = RegExp(r'[\u0600-\u06ff]');
  static String? answer({
    required String text,
    required List<ChatImage> attachments,
    required List<ChatMessage> history,
    required String captureJson,
  }) {
    if (!_why.hasMatch(text.trim()) ||
        history.length < 2 ||
        attachments.any((a) => !a.mimeType.startsWith('image/'))) {
      return null;
    }
    final previous = history.last;
    final request = history[history.length - 2];
    if (previous.role != 'model' || !request.isUser) return null;
    final retained = PktAnalysisChat.decode(captureJson);
    if (retained == null) return null;
    final name = retained['name'];
    final path = retained['path'];
    if (name is! String ||
        path is! String ||
        name.isEmpty ||
        path.isEmpty ||
        request.text != 'Analyze this capture offline: $name' ||
        !previous.actions.any(
          (a) =>
              a.kind == 'pkt_import_plan' &&
              a.payload['name'] == name &&
              a.payload['path'] == path,
        )) {
      return null;
    }

    final ar = _arabic.hasMatch(text);
    String note(Object? value) {
      final plain = NetworkIntent.redactSecrets(value?.toString() ?? '')
          .replaceAll(RegExp(r'[\r\n\x00-\x1f\u202a-\u202e\u2066-\u2069]'), ' ')
          .replaceAll(RegExp(r'[^\p{L}\p{N}\s./:_-]', unicode: true), ' ')
          .trim();
      return plain.length <= 145 ? plain : plain.substring(0, 145);
    }

    List<String> design;
    try {
      design = PktAnalysisChat.designChecks(retained);
    } catch (_) {
      design = const [];
    }
    final findings = <String>{
      for (final line in design.take(8))
        if (note(line).isNotEmpty) note(line),
      for (final finding
          in (retained['findings'] is List
                  ? retained['findings'] as List
                  : const [])
              .whereType<Map>())
        if (note(finding['text']).isNotEmpty) note(finding['text']),
    };
    final lead = ar
        ? 'هذا الرد مبني على التحليل المحفوظ لملف Packet Tracer، وليس على تحقق مباشر.'
        : 'I’m referring to the saved Packet Tracer audit, not a live check.';
    final image = attachments.isEmpty
        ? ''
        : (ar
              ? '\nلم أستخدم لقطة الشاشة كدليل، ولم أغيّر المخطط.'
              : '\nI did not use the screenshot as evidence or change the plan.');
    if (findings.isEmpty) {
      return ar
          ? '$lead لم يحتفظ التحليل بنتيجة محددة تفسّر السبب. اذكر الجهاز أو العرض الذي تقصده.$image'
          : '$lead The audit did not retain a specific finding that explains this. Which device or symptom do you mean?$image';
    }
    if (findings.length == 1) {
      return ar
          ? '$lead\nالمشكلة المسجلة: ${findings.single}\nيوضح هذا ما رُصد في الملف فقط، ولا يكفي لتأكيد السبب أثناء التشغيل.$image'
          : '$lead\nThe recorded finding was: ${findings.single}\nThat is what the saved configuration showed; it does not by itself prove the live cause.$image';
    }
    final list = findings
        .take(5)
        .indexed
        .map((e) => '${e.$1 + 1}. ${e.$2}')
        .join('\n');
    return ar
        ? '$lead أي نتيجة تقصد؟ اذكر المشكلة أو اسم الجهاز في سؤالك التالي.\n$list$image'
        : '$lead Which finding do you mean? In your next question, name the issue or device.\n$list$image';
  }
}
