import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/network_intent.dart';
import 'engineering_doc_export_service.dart';
import 'adapters/cisco_adapter.dart';

abstract final class NetworkReport {
  static Future<Uint8List> render(
    NetworkIntent p, {
    bool arabic = false,
    Map<String, double> costs = const {},
    List<String> history = const [],
  }) async {
    final doc = pw.Document();
    final fonts = [
      if (Platform.isWindows)
        '${Platform.environment["WINDIR"] ?? "C:/Windows"}/Fonts/arial.ttf',
      '/system/fonts/NotoNaskhArabic-Regular.ttf',
      '/system/fonts/NotoSansArabic-Regular.ttf',
      '/system/fonts/Roboto-Regular.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    ];
    final available = <pw.Font>[];
    for (final path in fonts) {
      final file = File(path);
      if (await file.exists()) {
        available.add(
          pw.Font.ttf(ByteData.sublistView(await file.readAsBytes())),
        );
      }
    }
    final base = available.lastOrNull ?? pw.Font.helvetica();
    final theme = pw.ThemeData.withFont(
      base: base,
      bold: base,
      italic: base,
      boldItalic: base,
      fontFallback: available,
    );
    String t(String e, String a) => arabic ? '$a  /  $e' : e;
    String clean(String s) => NetworkIntent.redactSecrets(s);
    final ink = PdfColor.fromHex('#134763');
    pw.Widget heading(String s) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(s, style: pw.TextStyle(fontSize: 15, color: ink)),
    );
    pw.Widget table(List<String> titles, List<List<String>> rows) =>
        pw.TableHelper.fromTextArray(
          headers: titles,
          data: [for (final row in rows) row.map(clean).toList()],
          border: null,
          headerDecoration: pw.BoxDecoration(color: ink),
          headerStyle: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey50),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellPadding: const pw.EdgeInsets.all(5),
        );
    final quantities = <String, int>{};
    for (final n in p.nodes) {
      quantities.update(n.model ?? n.type, (v) => v + 1, ifAbsent: () => 1);
    }
    final configs = CiscoAdapter.render(p);
    final bundle = EngineeringDocExportService.fromPlan(p);
    doc.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        maxPages: 1000,
        margin: const pw.EdgeInsets.all(34),
        header: (c) => pw.Text(
          'NETBUILDER    /    ${clean(p.projectName)}',
          style: pw.TextStyle(fontSize: 11, color: ink),
        ),
        footer: (c) => pw.Text(
          '${p.revision}     ·     ${c.pageNumber} / ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
        build: (c) => [
          heading(t('Network design', 'تصميم الشبكة')),
          pw.Text(
            '${p.nodes.length} ${t("devices", "أجهزة")}   ·   ${p.links.length} ${t("links", "وصلات")}   ·   ${p.routing}   ·   VLAN ${p.vlans.join(", ")}',
          ),
          pw.SizedBox(height: 12),
          pw.SizedBox(
            width: 520,
            height: 255,
            child: pw.SvgImage(svg: bundle.svgDiagram, fit: pw.BoxFit.contain),
          ),
          heading(t('Equipment and estimates', 'المعدات والتكاليف التقديرية')),
          table(
            ['Model', 'Qty', 'Unit', 'Subtotal'],
            [
              for (final e in quantities.entries)
                [
                  e.key,
                  '${e.value}',
                  costs[e.key]?.toStringAsFixed(2) ?? '—',
                  costs.containsKey(e.key)
                      ? (costs[e.key]! * e.value).toStringAsFixed(2)
                      : '—',
                ],
            ],
          ),
          if (costs.isNotEmpty)
            pw.Text(
              '${t("Priced items", "العناصر المسعّرة")} · ${quantities.entries.fold<double>(0, (s, e) => s + e.value * (costs[e.key] ?? 0)).toStringAsFixed(2)}',
            ),
          heading(t('Inventory and services', 'الأجهزة والخدمات')),
          table(
            ['Device', 'Model', 'Site', 'Services'],
            [
              for (final n in p.nodes)
                [
                  n.name,
                  n.model ?? n.type,
                  n.siteId ?? '',
                  n.services.join(', '),
                ],
            ],
          ),
          heading(t('Addresses', 'العناوين')),
          table(
            ['Device', 'Port', 'IPv4', 'IPv6'],
            [
              for (final a in p.addressing)
                [a.node, a.iface, a.ipCidr, a.ip6Cidr ?? ''],
            ],
          ),
          heading(t('Cabling', 'الكابلات')),
          table(
            ['From', 'Port', 'To', 'Port', 'Cable'],
            [
              for (final l in p.links)
                [l.a, l.aIf, l.b, l.bIf, l.cable ?? 'copper'],
            ],
          ),
          if (p.interfaces.isNotEmpty) ...[
            heading(t('Interface assignments', 'إعدادات المنافذ')),
            table(
              [
                t('Device', 'الجهاز'),
                t('Port', 'المنفذ'),
                'VLAN',
                t('Policy', 'السياسة'),
              ],
              [
                for (final i in p.interfaces)
                  [
                    i.device,
                    i.iface,
                    i.accessVlan?.toString() ?? i.trunkAllowedVlans.join(', '),
                    [?i.aclIn, ?i.aclOut].join(' / '),
                  ],
              ],
            ),
          ],
          if (p.wirelessProfiles.isNotEmpty) ...[
            heading(t('Wireless profiles', 'الشبكات اللاسلكية')),
            table(
              [
                t('Device', 'الجهاز'),
                'SSID',
                'VLAN',
                t('Authentication', 'المصادقة'),
              ],
              [
                for (final w in p.wirelessProfiles)
                  [w.device, w.ssid, w.vlan?.toString() ?? '—', w.security],
              ],
            ),
          ],
          heading(t('Decisions and limitations', 'القرارات والقيود')),
          pw.Text(
            t(
              'Generated from the plan. Confirm actual service operation and wireless authentication separately.',
              'هذه الوثيقة مبنية على المخطط. تأكد من تشغيل الخدمات والمصادقة اللاسلكية بشكل مستقل.',
            ),
          ),
          for (final line in [...p.assumptions, ...p.questions])
            pw.Text(clean(line)),
          heading(t('Revision history', 'سجل التعديلات')),
          for (final line in {...history, p.revision}) pw.Text(clean(line)),
          for (final e in configs.entries) ...[
            heading(clean(e.key)),
            for (final line in clean(e.value).split('\n'))
              if (line.trim().isNotEmpty)
                pw.Text(line, style: const pw.TextStyle(fontSize: 9)),
          ],
        ],
      ),
    );
    return doc.save();
  }
}
