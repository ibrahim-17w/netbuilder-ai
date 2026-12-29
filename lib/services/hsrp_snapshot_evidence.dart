import 'network_tools.dart';

/// Reads a user-labeled, same-time HSRP summary; never runs commands.
abstract final class HsrpSnapshotEvidence {
  static final _starts = RegExp(r'^hsrp snapshot\b', caseSensitive: false);
  static final _header = RegExp(
    r'^hsrp snapshot group=(\d{1,4}) vlan=(\d{1,4}) vip=(\d{1,3}(?:\.\d{1,3}){3})$',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^([\w.-]{1,48}) role=(active|standby) base=(\d{1,3}) '
    r'effective=(\d{1,3}) preempt=(on|off|unknown) track=(up|down) decrement=(\d{1,3})$',
    caseSensitive: false,
  );

  static String? reply(String raw, {required bool arabic}) {
    if (raw.length > 8192 || !raw.toLowerCase().contains('hsrp snapshot')) {
      return null;
    }
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && !s.startsWith('\u0060\u0060\u0060'))
        .toList();
    final index = lines.indexWhere(_starts.hasMatch);
    if (index < 0) return null;
    final hint = say(
      'Use one HSRP snapshot for the same group and time. Header: '
          'HSRP snapshot group=<id> vlan=<id> vip=<IPv4>. Add one line for each router: '
          '<name> role=active|standby base=<configured priority> '
          'effective=<observed priority> preempt=on|off|unknown '
          'track=up|down decrement=<value>. Include one confirmed tracking item per router.',
      'أرسل ملخص HSRP من المجموعة نفسها وفي الوقت نفسه. ابدأ بـ '
          'HSRP snapshot group=<id> vlan=<id> vip=<IPv4> ثم سطراً لكل موجّه: '
          '<name> role=active|standby base=<priority> effective=<priority> '
          'preempt=on|off|unknown track=up|down decrement=<value>. '
          'استخدم عنصراً واحداً مؤكَّداً للتتبّع لكل موجّه.',
    );
    final header = _header.firstMatch(lines[index]);
    final hasBriefQuestion =
        index == 1 &&
        lines.first.length <= 150 &&
        (lines.first.endsWith('?') || lines.first.endsWith('\u061f'));
    if ((index != 0 && !hasBriefQuestion) || lines.length - index > 3) {
      return say(
            'Paste the HSRP snapshot separately from other output. ',
            '\u0623\u0631\u0633\u0644 \u0645\u0644\u062e\u0635 HSRP \u0645\u0646\u0641\u0635\u0644\u0627\u064b \u0639\u0646 \u0627\u0644\u0645\u062e\u0631\u062c\u0627\u062a \u0627\u0644\u0623\u062e\u0631\u0649. ',
          ) +
          hint;
    }
    if (header == null || lines.length - index != 3) return hint;
    final group = int.parse(header[1]!);
    final vlan = int.parse(header[2]!);
    final ip = NetworkTools.ipToInt(header[3]!);
    if (group > 4095 ||
        vlan < 1 ||
        vlan > 4094 ||
        ip == null ||
        ip >> 24 == 0 ||
        ip >> 24 == 127 ||
        ip >> 24 >= 224) {
      return hint;
    }
    final a = _parse(lines[index + 1]);
    final b = _parse(lines[index + 2]);
    if (a == null ||
        b == null ||
        a.active == b.active ||
        a.name.toLowerCase() == b.name.toLowerCase()) {
      return hint;
    }
    final active = a.active ? a : b;
    final standby = a.active ? b : a;
    final details = <String>[];
    for (final row in [active, standby]) {
      final drop = row.down ? row.decrement : 0;
      final expected = row.base - drop;
      if (expected < 0 || expected != row.effective) {
        return say(
          'The observed priority on ${row.name} (${row.effective}) does not agree '
              'with ${row.base} - $drop for the one reported track. Compare show standby '
              'and show track from the same moment and include other tracking items '
              'if any. There is not enough evidence to recommend a priority change.',
          'الأولوية المرصودة على ${row.name} (${row.effective}) لا تطابق '
              '${row.base} - $drop بعد احتساب عنصر التتبّع المذكور. قارن show standby '
              'وshow track من اللحظة نفسها وتحقّق من عناصر التتبّع الأخرى قبل اقتراح تغيير.',
        );
      }
      details.add('${row.name}: ${row.base} - $drop = ${row.effective}');
    }
    final current = active.name, backup = standby.name;
    final minimum = active.base - standby.effective + 1;
    final context = say(
      'HSRP group $group, VLAN $vlan, virtual IP ${header[3]}: ${details.join('; ')}.',
      'مجموعة HSRP $group، شبكة VLAN $vlan، العنوان الافتراضي ${header[3]}: ${details.join('; ')}.',
    );
    final conclusion = <String>[];
    if (active.effective > standby.effective) {
      conclusion.add(
        say(
          '$current still has the higher effective priority; $backup cannot preempt it on the reported priorities.',
          'لا يزال $current صاحب الأولوية الفعلية الأعلى؛ لذلك لا يستطيع $backup استباقه وفق القيم المرصودة.',
        ),
      );
      if (active.down && standby.preempt == 'on' && minimum <= active.base) {
        conclusion.add(
          say(
            'If the design calls for $backup to take over on this failure, this one '
                'track would need a decrement of at least $minimum to put $current strictly '
                'below it. Verify the standby path and recovery behavior in an isolated lab '
                'before changing the configured value.',
            'إذا كان التصميم يتطلّب انتقال الدور إلى $backup عند هذا العطل، فيلزم '
                'خصم $minimum على الأقل لجعل أولوية $current أقلّ من أولوية البديل. '
                'تحقّق من مسار البديل ومن سلوك الاستعادة في مختبر قبل تغيير القيمة.',
          ),
        );
      }
    } else if (active.effective == standby.effective) {
      conclusion.add(
        say(
          'The routers have equal effective priority. Do not count on this tie to replace the current active router.',
          'للموجّهين الأولوية الفعلية نفسها. لا تعتمد على هذا التعادل لاستبدال الموجّه النشط.',
        ),
      );
    } else if (standby.preempt == 'off') {
      conclusion.add(
        say(
          '$backup has higher effective priority, but preemption is off on $backup. '
              'Higher priority alone does not displace the current active router.',
          'لدى $backup أولوية فعلية أعلى لكن الاستباق معطّل عليه. الأولوية الأعلى وحدها لا تستبدل الموجّه النشط.',
        ),
      );
    } else if (standby.preempt == 'unknown') {
      conclusion.add(
        say(
          '$backup has higher effective priority, but preemption is not confirmed on $backup. '
              'Check its configured preempt state and delay before attributing the failure.',
          'لدى $backup أولوية فعلية أعلى لكن حالة الاستباق عليه غير مؤكَّدة. تحقّق من إعداد الاستباق ومهلته قبل تشخيص السبب.',
        ),
      );
    } else {
      conclusion.add(
        say(
          '$backup has higher effective priority and preemption is enabled. '
              'This snapshot does not explain why the role has not moved. Compare HSRP peer state '
              'and configured preempt delay using fresh, time-aligned observations.',
          'لدى $backup أولوية فعلية أعلى والاستباق مفعّل. الملخص لا يفسّر بقاء الدور كما هو. '
              'قارن حالة النظير ومهلة الاستباق ببيانات حديثة ومتزامنة.',
        ),
      );
    }
    return [
      context,
      ...conclusion,
      say(
        'This explains the reported election only. It does not prove traffic delivery '
            'through the virtual gateway; test the affected client path and return path.',
        'يصف هذا ما تدلّ عليه بيانات اختيار الموجّه النشط، ولا يثبت مرور حركة '
            'البيانات عبر البوابة الافتراضية. اختبر مسار العميل ومسار العودة.',
      ),
    ].join('\n');
  }

  static _Router? _parse(String line) {
    final m = _row.firstMatch(line);
    if (m == null) return null;
    final base = int.parse(m[3]!);
    final effective = int.parse(m[4]!);
    final decrement = int.parse(m[7]!);
    if (base > 255 || effective > 255 || decrement > 255) return null;
    return (
      name: m[1]!,
      active: m[2]!.toLowerCase() == 'active',
      base: base,
      effective: effective,
      preempt: m[5]!.toLowerCase(),
      down: m[6]!.toLowerCase() == 'down',
      decrement: decrement,
    );
  }
}

typedef _Router = ({
  String name,
  bool active,
  int base,
  int effective,
  String preempt,
  bool down,
  int decrement,
});
