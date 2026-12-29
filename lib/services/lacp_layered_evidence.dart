/// Correlates two user-identified ends of the same LACP trunk.
abstract final class LacpLayeredEvidence {
  static final _tag = RegExp(r'^lacp snapshot\b', caseSensitive: false);
  static final _head = RegExp(
    r'^lacp snapshot vlan=(\d{1,4})$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^([\w.-]{1,48}) port=(Po\d{1,5}) state=(up|down) bundled=(\d{1,2}) '
    r'min-links=(\d{1,2}) allowed=(all|none|\d{1,4}(?:-\d{1,4})?(?:,\d{1,4}(?:-\d{1,4})?)*)$',
    caseSensitive: false,
  );

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 8192 || !raw.toLowerCase().contains('lacp snapshot')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !s.startsWith('\u0060\u0060\u0060'))
        .toList();
    final i = lines.indexWhere(_tag.hasMatch);
    if (i < 0) return null;
    final hint = say(
      'Paste a separate same-time summary for both ends of one LACP trunk: '
          'LACP snapshot vlan=<id>, then one line per switch: '
          '<name> port=Po<id> state=up|down bundled=<count> min-links=<count> '
          'allowed=<VLAN IDs or ranges, all, or none>. Use the complete configured '
          'allow-list, not the forwarding list.',
      'أرسل ملخصاً مستقلاً ومتزامناً لطرفَي وصلة LACP واحدة: '
          'LACP snapshot vlan=<id> ثم سطراً لكل مبدّل: '
          '<name> port=Po<id> state=up|down bundled=<count> min-links=<count> '
          'allowed=<VLAN IDs or ranges, all, or none>. '
          'استخدم قائمة السماح المهيّأة كاملةً، لا قائمة التمرير.',
    );
    final intro =
        i == 1 &&
        lines.first.length <= 150 &&
        (lines.first.endsWith('?') || lines.first.endsWith('\u061f'));
    final h = _head.firstMatch(lines[i]);
    if (h == null || (i != 0 && !intro) || lines.length - i != 3) return hint;
    final vlan = int.parse(h[1]!);
    if (vlan < 1 || vlan > 4094) return hint;
    final a = _read(lines[i + 1], vlan);
    final b = _read(lines[i + 2], vlan);
    if (a == null ||
        b == null ||
        a.name.toLowerCase() == b.name.toLowerCase()) {
      return hint;
    }
    final ends = [a, b];
    if (ends.any((e) => e.up && e.bundled < e.minimum)) {
      return say(
        'The observations disagree: an up bundle is listed with fewer bundled '
            'members than its configured minimum. Recheck the two port-channels, '
            'their min-links values, and member status at the same time before inferring a fault.',
        'المشاهدات متعارضة: تظهر حزمة بحالة up رغم أن أعضاءها المجمَّعين أقل من الحد الأدنى. '
            'أعد التحقق من الحزمتين وإعداد min-links وحالة الأعضاء في اللحظة نفسها قبل التشخيص.',
      );
    }
    final out = <String>[];
    final down = ends.any((e) => !e.up);
    for (final e in ends.where((e) => !e.up)) {
      final where = '${e.name} ${e.port}';
      out.add(
        e.bundled < e.minimum
            ? say(
                '$where is down: ${e.bundled} bundled below the minimum of ${e.minimum}.',
                '$where متوقف: ${e.bundled} من الأعضاء المجمَّعين، وهذا أقل من الحد الأدنى ${e.minimum}.',
              )
            : say(
                '$where is down even though it meets min-links; the minimum alone does not explain the outage.',
                '$where متوقف رغم استيفاء min-links؛ الحد الأدنى وحده لا يفسّر الانقطاع.',
              ),
      );
    }
    if (ends.any((e) => !e.up && e.bundled < e.minimum)) {
      out.add(
        say(
          'The member count does not show why a member is not bundled. Compare '
              'physical member state and LACP partner/member details on both switches. '
              'Preserve the intended minimum while verifying the link.',
          'عدد الأعضاء لا يوضّح سبب عدم انضمام أحدهم. قارن الحالة الفيزيائية '
              'وتفاصيل أعضاء LACP والنظير على الطرفين، وحافظ على الحد الأدنى المعتمَد أثناء التحقّق.',
        ),
      );
    }
    final blocked = ends.where((e) => !e.allowed).toList();
    for (final e in blocked) {
      final where = '${e.name} ${e.port}';
      out.add(
        say(
          'VLAN $vlan is not allowed on $where'
              '${down ? ' and would remain blocked there even after the bundle recovers' : ''}.',
          'شبكة VLAN $vlan غير مسموح بها على $where'
              '${down ? ' وسيبقى المنع حتى بعد عودة الحزمة' : ''}.',
        ),
      );
    }
    out.add(
      say(
        'This summary does not prove VLAN forwarding. Confirm whether VLAN '
            '$vlan is intended on this trunk, then verify the effective active and '
            'forwarding lists on both ends; leave unrelated VLAN permissions unchanged.',
        'لا يثبت الملخص تمرير VLAN. تحقّق من أن VLAN $vlan مطلوبة على الوصلة، '
            'ثم افحص قوائم الشبكات النشطة والممرَّرة على الطرفين واترك أذونات الشبكات الأخرى دون تغيير.',
      ),
    );
    return out.join('\n');
  }

  static _End? _read(String line, int vlan) {
    final m = _row.firstMatch(line);
    if (m == null) return null;
    final count = int.parse(m[4]!);
    final min = int.parse(m[5]!);
    if (min < 1) return null;
    final list = m[6]!.toLowerCase();
    var allowed = list == 'all';
    if (list != 'all' && list != 'none') {
      for (final value in list.split(',')) {
        final parts = value.split('-');
        final low = int.parse(parts.first);
        final high = int.parse(parts.last);
        if (low < 1 || high > 4094 || low > high) return null;
        if (vlan >= low && vlan <= high) allowed = true;
      }
    }
    return (
      name: m[1]!,
      port: m[2]!,
      up: m[3]!.toLowerCase() == 'up',
      bundled: count,
      minimum: min,
      allowed: allowed,
    );
  }
}

typedef _End = ({
  String name,
  String port,
  bool up,
  int bundled,
  int minimum,
  bool allowed,
});
