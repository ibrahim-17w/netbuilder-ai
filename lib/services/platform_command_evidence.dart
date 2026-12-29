import 'device_cli_pt_help.dart';

/// Reports only commands evidenced by versioned, bundled simulator captures.
abstract final class PlatformCommandEvidence {
  static String? reply(String raw, {required bool arabic}) {
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .trim()
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (lines.isEmpty ||
        lines.first.toLowerCase() != 'platform command check:') {
      return null;
    }
    final guide = say(
      'Provide Platform: packet-tracer, Version:, Model:, and Command: show ... (one read-only command).',
      'أدخل Platform: packet-tracer وVersion: وModel: وCommand: show ... لأمر قراءة واحد.',
    );
    final fields = <String, String>{};
    for (final line in lines.skip(1)) {
      final m = RegExp(
        r'^(Platform|Version|Model|Command):\s*([\w.() /-]{1,85})$',
        caseSensitive: false,
      ).firstMatch(line);
      if (m == null || fields.containsKey(m[1]!.toLowerCase())) return guide;
      fields[m[1]!.toLowerCase()] = m[2]!.toLowerCase().replaceAll(
        RegExp(r'\s+'),
        ' ',
      );
    }
    final command = fields['command'];
    if (fields.length != 4 || command == null || !command.startsWith('show ')) {
      return guide;
    }
    final model = fields['model'];
    final supportedProfile =
        fields['platform'] == 'packet-tracer' &&
        fields['version'] == '9.0.0' &&
        (model == '2811' || model == '2960-24tt');
    if (!supportedProfile) {
      return say(
        'No matching offline reference for this platform, version and model. I cannot verify this command there. Use that device’s own privileged-mode help.',
        'لا يوجد مرجع محلي مطابق للمنصة والإصدار والطراز. لا يمكنني تأكيد دعم الأمر؛ راجع مساعدة الجهاز في الوضع المميّز.',
      );
    }
    final rows = ptCapturedHelp(
      isSwitch: model == '2960-24tt',
      mode: 'privileged',
      head: command,
      attached: false,
    );
    final entry = rows?.where((line) => line.trim() == '<cr>').firstOrNull;
    if (entry != null) {
      return say(
        'The recorded Packet Tracer 9.0.0 help for $model lists <cr> for `$command` in privileged mode. This verifies the documented simulator syntax in that capture, not execution or support on physical hardware.',
        'تعرض مساعدة Packet Tracer 9.0.0 المسجلة للطراز $model الخيار <cr> للأمر `$command` في الوضع المميّز. هذا يثبت صياغة المحاكي في المرجع، لا التنفيذ أو دعم العتاد الفعلي.',
      );
    }
    return say(
      'The matching Packet Tracer reference does not confirm that exact complete command. This is unverified, not proof of non-support.',
      'لا يؤكد مرجع Packet Tracer المطابق هذا الأمر الكامل تحديداً. الدعم غير متحقق، وهذا لا يثبت غيابه.',
    );
  }
}
