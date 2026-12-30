import '../l10n/localized_label.dart';
import 'package:file_picker/file_picker.dart';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/build_record.dart';
import '../services/memory_service.dart';
import '../services/plan_version_service.dart';
import '../services/project_package.dart';

class ProjectPackageActions {
  static Future<void> export(BuildContext context, BuildRecord record) async {
    final memory = context.read<MemoryService>();
    final includePkt = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel(
          'Export project package',
          'تصدير حزمة المشروع',
        ),
        content: const LocalizedLabel(
          'Includes the design, saved checks, configuration and report. Credentials are omitted. You can also rebuild a portable .pkt from this sanitized design; review its credentials before use.',
          'تتضمن الحزمة التصميم والفحوص المحفوظة والإعدادات والتقرير دون بيانات الاعتماد. يمكنك إعادة بناء ملف ‎.pkt محمول من التصميم المنقّح. راجع بيانات اعتماده قبل الاستخدام.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel(
              'Design and reports',
              'التصميم والتقارير',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const LocalizedLabel(
              'Include rebuilt .pkt',
              'تضمين ملف ‎.pkt المعاد بناؤه',
            ),
          ),
        ],
      ),
    );
    if (includePkt == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: LocalizedLabel(
          'Preparing project package…',
          'جارٍ تجهيز حزمة المشروع…',
        ),
      ),
    );
    try {
      final bytes = await ProjectPackage.export(
        record,
        memory,
        includePkt: includePkt,
      );
      final uri = await FileDialogs.instance.saveFile(
        dialogTitle: 'Save project package',
        fileName: 'network.nbproject',
        bytes: bytes,
      );
      final path = fileDialogPath(uri);
      if (path == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Project package saved to {0}',
            'حُفظت حزمة المشروع في {0}',
            ['$path'],
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not export project: {0}',
            'تعذّر تصدير المشروع — {0}',
            ['$e'],
          ),
        ),
      );
    }
  }

  static Future<BuildRecord?> import(BuildContext context) async {
    final memory = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await FileDialogs.instance.pickFile(
        dialogTitle: 'Open .nbproject or project ZIP',
        type: FileType.any,
      );
      if (file == null || !context.mounted) {
        return null;
      }
      final size = await file.length();
      if (size == null || size > ProjectPackage.maxBytes) {
        throw const FormatException(
          'Choose a saved project package of known size, 20 MB or smaller.',
        );
      }
      final bytes = await file.readBytes();
      final preview = ProjectPackage.inspect(bytes);
      if (!context.mounted) return null;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: LocalizedLabel.message('Import {0}?', 'استيراد {0}؟', [
            '${preview.plan.projectName}',
          ]),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preview.zipWrapped
                        ? 'ZIP project preview'
                        : 'Project package preview',
                  ),
                  LocalizedLabel.message(
                    '{0} devices · {1} cables',
                    '{0} أجهزة · {1} كابلات',
                    [
                      '${preview.plan.nodes.length}',
                      '${preview.plan.links.length}',
                    ],
                  ),
                  LocalizedLabel.message(
                    '{0} saved checks (unverified after import)',
                    '{0} فحوص محفوظة لم تُتحقق بعد الاستيراد',
                    ['${preview.checks.length}'],
                  ),
                  if (preview.duplicateAddresses > 0)
                    LocalizedLabel.message(
                      'Warning: {0} duplicate addresses across devices. Review before using this design.',
                      'تنبيه، توجد {0} عناوين مكررة بين الأجهزة. راجعها قبل استخدام التصميم.',
                      ['${preview.duplicateAddresses}'],
                    ),
                  if (preview.danglingCables > 0)
                    LocalizedLabel.message(
                      'Warning: {0} cables have missing endpoints.',
                      'تنبيه، توجد {0} كابلات بأطراف مفقودة.',
                      ['${preview.danglingCables}'],
                    ),
                  if (preview.detachedAddressRows > 0)
                    LocalizedLabel.message(
                      'Warning: {0} address rows refer to devices that are missing.',
                      'تنبيه، تشير {0} صفوف عناوين إلى أجهزة مفقودة.',
                      ['${preview.detachedAddressRows}'],
                    ),
                  const SizedBox(height: 8),
                  if (preview.artifacts.isEmpty)
                    const LocalizedLabel('No attachments.', 'لا توجد مرفقات.')
                  else ...[
                    const LocalizedLabel(
                      'Attachments (not opened or run):',
                      'المرفقات التي لم تُفتح أو تُشغّل',
                    ),
                    for (final entry in preview.artifacts.entries)
                      LocalizedLabel.message(
                        '{0} · {1} bytes',
                        '{0} · {1} بايت',
                        ['${entry.key}', '${entry.value.length}'],
                      ),
                    if (preview.artifacts.keys.any(
                      (name) => name.endsWith('.pkt'),
                    ))
                      const LocalizedLabel(
                        'A bundled .pkt is a separate, unverified file. Review it before opening.',
                        'ملف ‎.pkt المرفق مستقل ولم يُتحقق منه. راجعه قبل فتحه.',
                      ),
                  ],
                  const SizedBox(height: 8),
                  const LocalizedLabel(
                    'Import creates a separate local project. Credentials must be supplied again. Cancel saves nothing.',
                    'ينشئ الاستيراد مشروعًا محليًا مستقلًا. يجب إدخال بيانات الاعتماد مجددًا. لا يحفظ الإلغاء شيئًا.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const LocalizedLabel(
                'Import as new project',
                'استيراد كمشروع جديد',
              ),
            ),
          ],
        ),
      );
      if (accepted != true || !context.mounted) return null;
      return await ProjectPackage.import(bytes, memory);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not import project: {0}',
            'تعذّر استيراد المشروع — {0}',
            ['$e'],
          ),
        ),
      );
      return null;
    }
  }

  static Future<void> attachments(
    BuildContext context,
    BuildRecord record,
  ) async {
    final memory = context.read<MemoryService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final entries = await ProjectPackage.savedArtifacts(
        memory,
        PlanVersionService.projectKeyOf(record),
      );
      if (!context.mounted) return;
      if (entries.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'This project has no imported attachments.',
              'لا توجد مرفقات مستوردة لهذا المشروع.',
            ),
          ),
        );
        return;
      }
      final name = await showDialog<String>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const LocalizedLabel(
            'Save an imported attachment',
            'حفظ مرفق مستورد',
          ),
          children: [
            for (final e in entries.entries)
              ListTile(
                title: Text(e.key),
                subtitle: LocalizedLabel.message('{0} bytes', '{0} بايت', [
                  '${e.value.length}',
                ]),
                onTap: () => Navigator.pop(c, e.key),
              ),
          ],
        ),
      );
      if (name == null) return;
      final uri = await FileDialogs.instance.saveFile(
        fileName: name,
        bytes: entries[name]!,
      );
      final path = fileDialogPath(uri);
      if (path == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message('Saved {0}', 'حُفظ {0}', ['$name']),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not save attachment: {0}',
            'تعذّر حفظ المرفق — {0}',
            ['$e'],
          ),
        ),
      );
    }
  }
}
