typedef MacTableReport = ({
  List<String> findings,
  List<String> arabicFindings,
  List<String> nextCommands,
});

abstract final class MacTableReader {
  static final _header = RegExp(
    r'^Vlan\s+Mac Address\s+Type\s+Ports?\b',
    caseSensitive: false,
  );
  static final _row = RegExp(
    r'^(?:\*[ \t]*)?(\d{1,4}|All|---)\s+([a-f0-9]{4}(?:\.[a-f0-9]{4}){2})\s+'
    r'(dynamic|static|self|system|secure|permanent)\s+([A-Za-z0-9_.:/(), -]+)$',
    caseSensitive: false,
  );
  static final _prompt = RegExp(
    r'^(?:\S+[#>][ \t]*)?show[ \t]+mac[ -]address-table(?:[ \t].*)?$',
    caseSensitive: false,
  );

  static MacTableReport? analyze(String text) {
    final lines = text.split('\n').map((line) => line.trim()).toList();
    final headerCount = lines.where(_header.hasMatch).length;
    final commands = lines.where(_prompt.hasMatch).length;
    final matches = lines
        .map(_row.firstMatch)
        .whereType<RegExpMatch>()
        .toList();
    if (headerCount == 0 && matches.isEmpty) return null;
    final en = <String>[];
    final ar = <String>[];
    final next = <String>{};
    void add(String english, String arabic) {
      en.add(english);
      ar.add(arabic);
    }

    MacTableReport report() =>
        (findings: en, arabicFindings: ar, nextCommands: next.toList());
    if (headerCount > 1 || commands > 1) {
      add(
        'This paste combines MAC tables. Compare captures one switch and VLAN at a time.',
        'تجمع المخرجات عدة جداول MAC. قارن لقطات مبدّل واحد وVLAN واحدة في المرة.',
      );
      return report();
    }
    final rows = <(String, String, String, String)>{};
    final paths = <(String, String), Set<String>>{};
    for (final m in matches) {
      final scope = m.group(1)!;
      final address = m.group(2)!.toLowerCase();
      final type = m.group(3)!.toLowerCase();
      final ports = m.group(4)!.trim();
      final vlan = int.tryParse(scope);
      if (vlan != null && (vlan < 1 || vlan > 4094)) continue;
      final normalized = vlan?.toString() ?? scope.toLowerCase();
      rows.add((normalized, address, type, ports));
      if (vlan != null && type == 'dynamic') {
        paths
            .putIfAbsent((normalized, address), () => {})
            .add(ports.toLowerCase());
      }
    }
    if (rows.isEmpty) {
      add(
        'No readable MAC table rows were included. A missing learned entry alone does not prove a device is offline.',
        'لا تظهر صفوف مقروءة لجدول MAC. غياب إدخال متعلَّم وحده لا يثبت أن الجهاز غير متصل.',
      );
    }
    final conflicted = <(String, String)>{};
    var learned = false;
    for (final (scope, address, type, ports) in rows.take(40)) {
      final vlan = int.tryParse(scope);
      final label = vlan == null ? 'All/unlabeled VLANs' : 'VLAN $vlan';
      final key = (scope, address);
      if (type == 'dynamic' && (paths[key]?.length ?? 0) > 1) {
        if (conflicted.add(key)) {
          add(
            '$label: $address appears on different ports in the same VLAN. A pasted table does not prove a loop or identify when a move occurred.',
            '$label: يظهر $address على منافذ مختلفة ضمن VLAN نفسها. اللقطة لا تثبت حلقة ولا تحدد وقت انتقال العنوان.',
          );
          next.add('show mac address-table vlan $vlan');
        }
      } else if (type == 'dynamic') {
        learned = true;
        add(
          '$label: $address learned toward $ports.',
          '$label: تعلّم المبدّل العنوان $address باتجاه $ports.',
        );
      } else {
        add(
          '$label: $address is a static or system entry ($type) toward $ports, not evidence of a recent frame.',
          '$label: ‏$address إدخال ثابت أو خاص بالنظام ($type) باتجاه $ports ولا يثبت استقبال إطار مؤخراً.',
        );
      }
    }
    if (learned) {
      add(
        'A learned direction does not prove direct attachment; an uplink or port channel can lead to another switch.',
        'اتجاه التعلّم لا يثبت أن الجهاز متصل مباشرة؛ فقد تؤدي وصلة صاعدة أو حزمة منافذ إلى مبدّل آخر.',
      );
    }
    if (rows.length > 40) {
      add(
        'Only the first 40 parsed entries are shown.',
        'تم عرض أول 40 إدخالاً مقروءاً فقط.',
      );
    }
    if (next.isEmpty) next.add('show mac address-table');
    return report();
  }
}
