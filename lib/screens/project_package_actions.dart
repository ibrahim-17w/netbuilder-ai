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
        title: const Text('Export project package'),
        content: const Text(
          'Includes the design, saved checks, configuration and report. Credentials are omitted. You can also rebuild a portable .pkt from this sanitized design; review its credentials before use.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Design and reports'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Include rebuilt .pkt'),
          ),
        ],
      ),
    );
    if (includePkt == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Preparing project package…')),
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
        SnackBar(content: Text('Project package saved to $path')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not export project: $e')),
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
          title: Text('Import ${preview.plan.projectName}?'),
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
                  Text(
                    '${preview.plan.nodes.length} devices · ${preview.plan.links.length} cables',
                  ),
                  Text(
                    '${preview.checks.length} saved checks (unverified after import)',
                  ),
                  if (preview.duplicateAddresses > 0)
                    Text(
                      'Warning: ${preview.duplicateAddresses} duplicate addresses across devices. Review before using this design.',
                    ),
                  if (preview.danglingCables > 0)
                    Text(
                      'Warning: ${preview.danglingCables} cables have missing endpoints.',
                    ),
                  if (preview.detachedAddressRows > 0)
                    Text(
                      'Warning: ${preview.detachedAddressRows} address rows refer to devices that are missing.',
                    ),
                  const SizedBox(height: 8),
                  if (preview.artifacts.isEmpty)
                    const Text('No attachments.')
                  else ...[
                    const Text('Attachments (not opened or run):'),
                    for (final entry in preview.artifacts.entries)
                      Text('${entry.key} · ${entry.value.length} bytes'),
                    if (preview.artifacts.keys.any(
                      (name) => name.endsWith('.pkt'),
                    ))
                      const Text(
                        'A bundled .pkt is a separate, unverified file. Review it before opening.',
                      ),
                  ],
                  const SizedBox(height: 8),
                  const Text(
                    'Import creates a separate local project. Credentials must be supplied again. Cancel saves nothing.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Import as new project'),
            ),
          ],
        ),
      );
      if (accepted != true || !context.mounted) return null;
      return await ProjectPackage.import(bytes, memory);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not import project: $e')),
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
            content: Text('This project has no imported attachments.'),
          ),
        );
        return;
      }
      final name = await showDialog<String>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Save an imported attachment'),
          children: [
            for (final e in entries.entries)
              ListTile(
                title: Text(e.key),
                subtitle: Text('${e.value.length} bytes'),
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
      messenger.showSnackBar(SnackBar(content: Text('Saved $name')));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save attachment: $e')),
      );
    }
  }
}
