/// Compares layer-3 packet sizes and an explicitly correlated ICMPv6 PTB.
abstract final class Ipv6MtuEvidence {
  static String? reply(String raw, {required bool arabic}) {
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw.split('\n').map((s) => s.trim()).toList();
    final start = lines.indexWhere(
      (s) => s.toLowerCase() == 'ipv6 mtu evidence:',
    );
    if (start < 0) return null;
    final intro = lines.take(start).where((s) => s.isNotEmpty).toList();
    if (intro.length > 1 ||
        (intro.isNotEmpty &&
            (intro.single.length > 180 ||
                !RegExp(r'[?؟]$').hasMatch(intro.single) ||
                intro.single.contains(':')))) {
      return null;
    }
    final fields = <String, String>{};
    for (final line in lines.skip(start + 1).where((s) => s.isNotEmpty)) {
      final pair = RegExp(r'^([^:]+):\s*(.+)$').firstMatch(line);
      final key = pair?.group(1)?.trim().toLowerCase();
      if (key == null ||
          fields.containsKey(key) ||
          !const {
            'probe data',
            'extension headers',
            'reported mtu',
            'quoted packet',
            'same probe',
          }.contains(key)) {
        return say(
          'Use one value per field: Probe data, Extension headers, Reported MTU, Quoted packet, Same probe.',
          'أدخل قيمة واحدة لكل حقل: Probe data وExtension headers وReported MTU وQuoted packet وSame probe.',
        );
      }
      fields[key] = pair!.group(2)!.trim().toLowerCase();
    }
    int? size(String key, {int min = 0, int max = 65575}) {
      final value = fields[key];
      if (value == null || !RegExp(r'^\d{1,5}$').hasMatch(value)) return null;
      final n = int.parse(value);
      return n >= min && n <= max ? n : null;
    }

    final data = size('probe data');
    final headers = size('extension headers');
    final mtu = size('reported mtu', min: 1);
    final quote = size('quoted packet', min: 48);
    final same = fields['same probe'];
    if (data == null ||
        headers == null ||
        headers % 8 != 0 ||
        data + headers + 8 > 65535 ||
        (fields.containsKey('reported mtu') && mtu == null) ||
        (fields.containsKey('quoted packet') && quote == null) ||
        (same != null && !const {'yes', 'no', 'unknown'}.contains(same))) {
      return say(
        'For an unfragmented IPv6 Echo probe, give data and total extension-header lengths in bytes; extension headers must total a multiple of eight. Use Same probe: yes only after matching the ICMPv6 quote to the exact probe; Quoted packet is its original IPv6 length, not the captured quote length.',
        'لفحص IPv6 Echo غير مجزّأ أعط طول البيانات ومجموع أطوال الترويسات الإضافية بالبايت؛ يجب أن يكون مجموع الترويسات الإضافية من مضاعفات ثمانية. استخدم Same probe: yes فقط بعد مطابقة رسالة ICMPv6 مع الفحص نفسه؛ Quoted packet هو الطول الأصلي للحزمة لا طول المقتطف.',
      );
    }
    final wire = 40 + headers + 8 + data;
    final result = [
      say(
        'Probe IPv6 length: 40 + $headers + 8 + $data = $wire bytes.',
        'طول حزمة IPv6 للفحص: 40 + $headers + 8 + $data = $wire بايت.',
      ),
    ];
    if (same != 'yes' || quote != wire || mtu == null) {
      result.add(
        say(
          'The Packet Too Big report is not established for this exact probe. A timeout alone does not prove an MTU problem.',
          'لم تثبت مطابقة تقرير Packet Too Big لهذا الفحص تحديداً. انتهاء المهلة وحده لا يثبت وجود مشكلة MTU.',
        ),
      );
    } else if (mtu < 1280 || mtu >= wire) {
      result.add(
        say(
          'The reported MTU ($mtu) does not establish a usable IPv6 path limit for this probe. Recheck the capture and measurement layer.',
          'قيمة MTU المبلّغ عنها ($mtu) لا تثبت حداً صالحاً لهذا الفحص. تحقق من الالتقاط وطبقة القياس.',
        ),
      );
    } else {
      final maxData = mtu - 40 - headers - 8;
      result.add(
        say(
          'The matching report advertises $mtu bytes; this probe exceeds it by ${wire - mtu}. With the same headers, ${maxData < 0 ? 'even an empty Echo probe would exceed that limit' : 'at most $maxData bytes of Echo data fit that reported limit'}. This does not prove a smaller probe will arrive or that no later link has a lower limit.',
          'التقرير المطابق يعلن $mtu بايت؛ يتجاوز الفحص هذا الحد بـ ${wire - mtu} بايت. مع الترويسات نفسها، ${maxData < 0 ? 'حتى فحص Echo دون بيانات يتجاوز الحد' : 'يتسع الحد المعلن لـ $maxData بايت من بيانات Echo كحد أقصى'}. هذا لا يثبت وصول الفحص الأصغر أو عدم وجود حد أقل لاحقاً.',
        ),
      );
    }
    return result.join('\n');
  }
}
