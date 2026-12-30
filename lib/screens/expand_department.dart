import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/department_expansion.dart';
import '../services/local_campus_extension.dart';
import '../services/adapters/cisco_adapter.dart';

String digits(String value) => value.replaceAllMapped(
  RegExp('[٠-٩۰-۹]'),
  (m) => '${m[0]!.codeUnitAt(0) % 16}',
);

typedef ExpansionInput = ({
  String site,
  String count,
  String printers,
  String ssid,
  String vlan,
  String network,
  bool dhcp,
});
ExpansionInput? readExpansion(String raw) {
  final s = digits(raw.trim()).replaceAll(RegExp(r'\s+'), ' ');
  if (!RegExp(
        r'^(?:add|create|expand|أضف|اضف|زيد|ضيف|وسّع|وسع)\s',
        caseSensitive: false,
      ).hasMatch(s) ||
      !RegExp(r'\bdepartment\b|قسم', caseSensitive: false).hasMatch(s) ||
      RegExp(
        r"\b(?:don't|not|without|remove|delete|instead|avoid|except)\b|بدون|لا تضيف|احذف|ما تضيف|[?؟]",
        caseSensitive: false,
      ).hasMatch(s)) {
    return null;
  }
  String? read(String pattern) =>
      RegExp(pattern, caseSensitive: false, unicode: true).firstMatch(s)?[1];
  final count = read(
    r'(\d+)\s*(?:pcs?\b|computers?\b|حواسيب|حاسوب|كمبيوتر|أجهزة|اجهزة)',
  );
  if (count == null) return null;
  final site =
      read(
        r'(?:department|قسم)\s+(?:(?:called|named|اسمه)\s+)?([\p{L}\d_-]+?)(?=\s+(?:with|فيه|في|يضم|مع|بـ? ?\d|\d)|[,،.])',
      ) ??
      read(r'([\p{L}\d_-]+)\s+department\b') ??
      '';
  return (
    site:
        RegExp(
          r'^(?:a|new|another|fourth|جديد)$',
          caseSensitive: false,
        ).hasMatch(site)
        ? ''
        : site,
    count: count,
    printers:
        read(r'(\d+)\s*(?:printers?|طابع)') ??
        (RegExp('two printers|طابعتين', caseSensitive: false).hasMatch(s)
            ? '2'
            : '0'),
    ssid:
        read(r'\bssid\s+([\p{L}\d_.-]+)') ??
        (RegExp('wi-?fi|واي فاي|لاسلكي', caseSensitive: false).hasMatch(s)
            ? 'Office'
            : ''),
    vlan: read(r'\bvlan\s*(\d+)') ?? '',
    network: read(r'(\d+\.\d+\.\d+\.\d+/\d+)') ?? '',
    dhcp: !RegExp(
      'static (?:ip|address)|عناوين ثابتة',
      caseSensitive: false,
    ).hasMatch(s),
  );
}

Future<NetworkIntent?> expandDepartment(
  BuildContext context,
  NetworkIntent plan, {
  String name = '',
  String count = '',
  String printers = '0',
  String ssid = '',
  String vlan = '',
  String network = '',
  bool dhcp = true,
  String? requestText,
}) async {
  final ar = Localizations.localeOf(context).languageCode == 'ar';
  String t(String en, String arabic) => ar ? arabic : en;
  var area = '';
  String? router, sw, error;
  DepartmentDraft? draft;
  var diff = '';
  return showDialog<NetworkIntent>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        void reset() {
          refresh(() {
            draft = null;
            error = null;
          });
        }

        Widget field(
          String label,
          String initial,
          ValueChanged<String> change, {
          bool number = false,
        }) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextFormField(
            initialValue: initial,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
            keyboardType: number ? TextInputType.number : null,
            onChanged: (v) {
              change(number ? digits(v.trim()) : v.trim());
              reset();
            },
          ),
        );
        Widget select(
          String kind,
          String label,
          String? current,
          ValueChanged<String?> change,
        ) => DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: current ?? '',
          decoration: InputDecoration(labelText: label),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text(
                kind == 'router'
                    ? t('Automatic', 'تلقائي')
                    : t('New switch', 'مبدّل جديد'),
              ),
            ),
            for (final n in plan.nodes.where((n) => n.type == kind))
              DropdownMenuItem(
                value: n.name,
                child: Text(
                  '${n.name} · ${DepartmentExpansion.free(plan, n).length} ${t("free", "متاح")}',
                ),
              ),
          ],
          onChanged: (v) {
            change(v == '' ? null : v);
            reset();
          },
        );
        void preview() {
          try {
            final request = ExpansionProposal.prepare(plan, name, count);
            if (request == null) {
              throw FormatException(
                t(
                  'Use a new name and 1–500 PCs.',
                  'أدخل اسماً جديداً وعدد حواسيب بين ١ و٥٠٠.',
                ),
              );
            }
            final d = DepartmentExpansion.build(
              request,
              printers: int.parse(printers.isEmpty ? '0' : printers),
              ssid: ssid,
              router: router,
              switchName: sw,
              dhcp: dhcp,
              vlanId: vlan.isEmpty ? null : int.parse(vlan),
              network: network.isEmpty ? null : digits(network),
              area: area.isEmpty ? null : int.parse(area),
            );
            final before = CiscoAdapter.render(plan),
                after = CiscoAdapter.render(d.plan);
            diff = NetworkIntent.redactSecrets(
              [
                for (final e in after.entries)
                  if (e.value != before[e.key]) ...[
                    e.key,
                    for (final l in (before[e.key] ?? '').split('\n'))
                      if (l.isNotEmpty && !e.value.split('\n').contains(l))
                        '- $l',
                    for (final l in e.value.split('\n'))
                      if (!(before[e.key] ?? '').split('\n').contains(l))
                        '+ $l',
                  ],
              ].join('\n'),
            );
            refresh(() {
              draft = d;
              error = null;
            });
          } on FormatException catch (e) {
            refresh(() {
              error = ar
                  ? switch (e.message) {
                      'Check printer count (0–100), OSPF area and SSID (up to 32 bytes).' =>
                        'راجع عدد الطابعات ومنطقة OSPF واسم الشبكة بحد أقصى ٣٢ بايت.',
                      'Resolve duplicate device names first.' =>
                        'صحح أسماء الأجهزة المكررة أولاً.',
                      'Choose a router with a known model and a free routed copper port.' =>
                        'اختر موجّهاً معروف الطراز فيه منفذ نحاسي متاح للتوجيه.',
                      'Choose an unused, unreserved VLAN.' =>
                        'اختر رقم VLAN غير مستخدم وغير محجوز.',
                      'Choose an aligned subnet with enough free addresses outside existing networks and reservations.' =>
                        'اختر عنوان شبكة صالحاً يتّسع للأجهزة ولا يتداخل مع النطاقات المحجوزة.',
                      'Router already has another DHCP role. Select static addressing.' =>
                        'للموجّه دور DHCP آخر. اختر عناوين ثابتة.',
                      'The selected switch needs at least two free ports.' =>
                        'يحتاج المبدّل المحدد إلى منفذين متاحين على الأقل.',
                      'Choose a switch with more free ports or create a new switch.' =>
                        'اختر مبدّلاً فيه منافذ متاحة أكثر أو أنشئ مبدّلاً جديداً.',
                      'Choose the OSPF area for the new interface.' =>
                        'اختر منطقة OSPF للمنفذ الجديد.',
                      'Set explicit OSPF interface areas before changing the default area.' =>
                        'حدّد مناطق OSPF للمنافذ قبل تغيير المنطقة الافتراضية.',
                      'Invalid radix-10 number' => 'أدخل عدداً صحيحاً.',
                      _ => e.message,
                    }
                  : e.message;
              draft = null;
            });
          }
        }

        return AlertDialog(
          title: Text(t('Expand network', 'توسيع الشبكة')),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (requestText != null)
                    Text(
                      '$requestText\n${t("Review the extracted fields. Only the settings shown here will be applied.", "راجع الحقول المستخرجة. سيُطبق فقط ما يظهر هنا.")}',
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                  if (draft case final d?) ...[
                    Text(
                      'VLAN ${d.vlan}  ·  ${d.subnet}',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    Text(
                      '${d.gateway}  ·  ${d.port}\n${d.switches} ${t("new switches", "مبدّلات جديدة")} · ${d.reused} ${t("ports reused", "منافذ مستخدمة")}\n${dhcp ? "DHCP" : t("Static", "ثابت")} · $name · $count ${t("PC", "حاسوب")} · $printers ${t("printers", "طابعات")}',
                    ),
                    for (final line in d.review)
                      Text(
                        ar
                            ? line
                                  .replaceAll(
                                    'complete pairing in Packet Tracer',
                                    'أكمل الاقتران في Packet Tracer',
                                  )
                                  .replaceAll(
                                    'review derived return routes',
                                    'راجع مسارات العودة المستنتجة',
                                  )
                                  .replaceAll(
                                    'review route advertisements',
                                    'راجع إعلانات المسارات',
                                  )
                                  .replaceAll(' • area ', ' • المنطقة ')
                                  .replaceAll(' via ', ' عبر ')
                            : line,
                      ),
                    ExpansionTile(
                      title: Text(t('New cables', 'الكابلات الجديدة')),
                      children: [
                        for (final l in d.plan.links.skip(plan.links.length))
                          Text('${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}'),
                      ],
                    ),
                    ExpansionTile(
                      title: Text(t('IOS line changes', 'تغييرات أوامر IOS')),
                      children: [
                        SelectableText(diff, textDirection: TextDirection.ltr),
                      ],
                    ),
                  ] else ...[
                    field(t('Department', 'القسم'), name, (s) => name = s),
                    field(
                      t('Wired PCs', 'الحواسيب السلكية'),
                      count,
                      (s) => count = s,
                      number: true,
                    ),
                    field(
                      t('Printers', 'الطابعات'),
                      printers,
                      (s) => printers = s,
                      number: true,
                    ),
                    field(
                      t(
                        'Optional Wi-Fi SSID',
                        'اسم الشبكة اللاسلكية الاختياري',
                      ),
                      ssid,
                      (s) => ssid = s,
                    ),
                    select(
                      'router',
                      t('Gateway', 'البوابة'),
                      router,
                      (s) => router = s,
                    ),
                    select(
                      'switch',
                      t('Access switch', 'مبدّل الوصول'),
                      sw,
                      (s) => sw = s,
                    ),
                    SwitchListTile(
                      title: const Text('DHCP'),
                      value: dhcp,
                      onChanged: (v) {
                        dhcp = v;
                        reset();
                      },
                    ),
                    field(
                      'VLAN · ${t("optional", "اختياري")}',
                      vlan,
                      (s) => vlan = s,
                      number: true,
                    ),
                    field(
                      'IPv4 CIDR · ${t("optional", "اختياري")}',
                      network,
                      (s) => network = s,
                    ),
                    field(
                      'OSPF area · ${t("optional", "اختياري")}',
                      area,
                      (s) => area = s,
                      number: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Cancel', 'إلغاء')),
            ),
            if (draft != null)
              TextButton(onPressed: reset, child: Text(t('Edit', 'تعديل'))),
            FilledButton(
              onPressed: draft == null
                  ? preview
                  : () => Navigator.pop(ctx, draft!.plan),
              child: Text(
                draft == null
                    ? t('Preview', 'معاينة')
                    : t('Use expansion', 'اعتماد التوسعة'),
              ),
            ),
          ],
        );
      },
    ),
  );
}
