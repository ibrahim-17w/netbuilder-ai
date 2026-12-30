import '../l10n/localized_label.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/local_plan_tools.dart';
import '../services/app_version.dart';

class LocalPlanToolsScreen extends StatefulWidget {
  const LocalPlanToolsScreen({
    super.key,
    required this.plan,
    this.target = 'packet-tracer',
  });
  final NetworkIntent plan;
  final String target;
  @override
  State<LocalPlanToolsScreen> createState() => _State();
}

class _State extends State<LocalPlanToolsScreen> {
  final search = TextEditingController();
  final baseline = TextEditingController();
  late final index = LocalPlanSearch(widget.plan);
  late final recipe = LocalBuildRecipe.fromPlan(
    widget.plan,
    target: widget.target,
    applicationVersion: AppVersion.full,
  );
  String? category;
  String? comparison;
  @override
  void dispose() {
    search.dispose();
    baseline.dispose();
    super.dispose();
  }

  void compare() {
    try {
      final input = jsonDecode(baseline.text);
      final diff = recipe.compareJson(input);
      setState(
        () => comparison = diff.isEmpty
            ? 'Same normalized recipe.'
            : 'Changed: ${diff.join(', ')}',
      );
    } catch (_) {
      setState(
        () => comparison =
            'Paste a valid exported recipe (schema ${LocalBuildRecipe.schema}).',
      );
    }
  }

  Future<void> previewRepro() async {
    String? chosen;
    final seed = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const LocalizedLabel(
            'Create isolated LAN repro',
            'إنشاء شبكة محلية معزولة لإعادة إنتاج المشكلة',
          ),
          content: DropdownButtonFormField<String>(
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'Device to retain',
                'الجهاز المراد الاحتفاظ به',
              ),
            ),
            items: [
              for (final name in widget.plan.nodes.map((n) => n.name).toSet())
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (v) => set(() => chosen = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: chosen == null ? null : () => Navigator.pop(c, chosen),
              child: const LocalizedLabel('Preview copy', 'معاينة النسخة'),
            ),
          ],
        ),
      ),
    );
    if (seed == null || !mounted) return;
    final repro = localComponentRepro(widget.plan, seed);
    if (repro == null) {
      setState(
        () => comparison =
            'No safe reduction for this plan. Only independent, simple wired LANs can be reduced. Nothing changed.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel(
          'Isolated LAN copy preview',
          'معاينة نسخة الشبكة المحلية المعزولة',
        ),
        content: LocalizedLabel.message(
          'Retains {0} of {1} devices, their saved addresses, links and positions. The open plan stays unchanged. No simulator result is implied.',
          'تحتفظ النسخة بـ{0} من أصل {1} جهازًا وعناوينها وتوصيلاتها ومواضعها المحفوظة. لا يتغير المخطط المفتوح ولا تُستنتج نتيجة للمحاكي.',
          ['${repro.nodes.length}', '${widget.plan.nodes.length}'],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Keep original', 'الاحتفاظ بالأصل'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel(
              'Copy isolated recipe',
              'نسخ وصفة البناء المعزولة',
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await Clipboard.setData(
        ClipboardData(
          text: jsonEncode(
            LocalBuildRecipe.fromPlan(
              repro,
              target: widget.target,
              applicationVersion: AppVersion.full,
            ).toJson(),
          ),
        ),
      );
    }
  }

  Future<void> previewRecipeMigration() async {
    try {
      if (baseline.text.length > 1000000) throw const FormatException();
      final raw = jsonDecode(baseline.text);
      recipe.compareJson(raw);
      if (raw['target'] != recipe.target) throw const FormatException();
      final input = Map<String, dynamic>.from(raw['plan'] as Map);
      final converted = LocalBuildRecipe.fromPlan(
        NetworkIntent.fromJson(input),
        target: recipe.target,
        applicationVersion: AppVersion.full,
      );
      final differences = converted.compareJson(raw);
      final approved = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const LocalizedLabel(
            'Recipe migration preview',
            'معاينة ترحيل وصفة البناء',
          ),
          content: LocalizedLabel.message(
            'Original recipe and open plan stay unchanged. Copying creates migration output only.\nChanged fields: {0}.',
            'تبقى الوصفة الأصلية والمخطط المفتوح كما هما. ينشئ النسخ مخرجات الترحيل فقط.\nالحقول المتغيرة — {0}.',
            ['${differences.isEmpty ? "none" : differences.join(", ")}'],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const LocalizedLabel('Keep original', 'الاحتفاظ بالأصل'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const LocalizedLabel(
                'Copy migrated recipe',
                'نسخ الوصفة المرحّلة',
              ),
            ),
          ],
        ),
      );
      if (approved == true) {
        await Clipboard.setData(
          ClipboardData(
            text: const JsonEncoder.withIndent(
              '  ',
            ).convert(converted.toJson()),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => comparison =
              'Migration unavailable. Paste a supported recipe for this target. Original and open plan are unchanged.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hits = index.find(search.text, category: category);
    final shown = hits.toSet().take(100).toList();
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel(
          'Find and inspect plan',
          'البحث عن مخطط وفحصه',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const LocalizedLabel(
            'Select a match to focus its device. Sources describe fields in the saved plan, not whether a user, template, or rule originally entered them. That earlier origin is not recorded here.',
            'اختر نتيجة للتركيز على جهازها. تشير المصادر إلى حقول المخطط المحفوظ. لا تتوفر معلومات عمن أدخلها أو القالب أو القاعدة التي أنشأتها.',
          ),
          TextField(
            controller: search,
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'Device, port, VLAN, or prefix',
                'جهاز أو منفذ أو VLAN أو بادئة',
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<String>(
            initialValue: 'All',
            decoration: const InputDecoration(
              label: LocalizedLabel('Category', 'الفئة'),
            ),
            items: [
              for (final s in [
                'All',
                'Device',
                'Model',
                'Port',
                'VLAN',
                'Prefix/address',
              ])
                DropdownMenuItem(value: s, child: Text(s)),
            ],
            onChanged: (v) => setState(() => category = v == 'All' ? null : v),
          ),
          for (final h in shown)
            ListTile(
              title: Text('${h.device} · ${h.value}'),
              subtitle: Text('${h.category} — ${h.source}'),
              onTap: () => Navigator.pop(context, h.device),
            ),
          if (search.text.trim().isNotEmpty && shown.isEmpty)
            const LocalizedLabel(
              'No saved fields match.',
              'لا توجد حقول محفوظة مطابقة.',
            ),
          if (shown.length == 100)
            const LocalizedLabel(
              'Showing up to 100 distinct matches. Narrow the search to see others.',
              'يظهر حتى 100 تطابق مختلف. ضيّق البحث لرؤية المزيد.',
            ),
          const Divider(),
          LocalizedLabel.message(
            'Build recipe · {0}',
            'وصفة البناء · {0}',
            ['${recipe.generation}'],
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SelectableText(recipe.id),
          const LocalizedLabel(
            'Copies the redacted normalized input, not exported .pkt bytes. The simulator may produce different bytes or behavior.',
            'ينسخ المدخلات الموحدة بعد إخفاء البيانات الحساسة. قد تختلف بيانات ملف ‎.pkt وسلوك المحاكي.',
          ),
          OutlinedButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: const JsonEncoder.withIndent(
                    '  ',
                  ).convert(recipe.toJson()),
                ),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: LocalizedLabel(
                      'Redacted recipe copied',
                      'نُسخت الوصفة بعد إخفاء البيانات الحساسة',
                    ),
                  ),
                );
              }
            },
            child: const LocalizedLabel('Copy build recipe', 'نسخ وصفة البناء'),
          ),
          TextField(
            controller: baseline,
            maxLines: 3,
            decoration: const InputDecoration(
              label: LocalizedLabel(
                'Paste earlier recipe for comparison',
                'الصق وصفة سابقة للمقارنة',
              ),
            ),
          ),
          OutlinedButton(
            onPressed: compare,
            child: const LocalizedLabel('Compare recipes', 'مقارنة الوصفات'),
          ),
          OutlinedButton(
            onPressed: previewRecipeMigration,
            child: const LocalizedLabel(
              'Preview recipe migration',
              'معاينة ترحيل الوصفة',
            ),
          ),
          OutlinedButton(
            onPressed: previewRepro,
            child: const LocalizedLabel(
              'Create isolated LAN repro',
              'إنشاء شبكة محلية معزولة لإعادة إنتاج المشكلة',
            ),
          ),
          if (comparison != null) Text(comparison!),
        ],
      ),
    );
  }
}
