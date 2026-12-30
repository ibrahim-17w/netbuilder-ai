import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/build_record.dart';
import '../models/network_intent.dart';
import '../services/memory_service.dart';
import '../services/user_blueprints.dart';
import '../widgets/blueprint_fork_sheet.dart';

class BlueprintsScreen extends StatefulWidget {
  final ValueChanged<BuildRecord> onOpen;
  const BlueprintsScreen({super.key, required this.onOpen});
  @override
  State<BlueprintsScreen> createState() => _BlueprintsScreenState();

  static Future<void> savePlan(
    BuildContext context,
    NetworkIntent plan, {
    Map<String, dynamic>? existing,
  }) async {
    final service = UserBlueprints(context.read<MemoryService>());
    final name = TextEditingController(
      text: existing?['name'] ?? plan.projectName,
    );
    final description = TextEditingController(
      text: existing?['description'] ?? '',
    );
    final tags = TextEditingController(text: existing?['tags'] ?? '');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LocalizedLabel('Save blueprint', 'حفظ المخطط'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Name', 'الاسم'),
                ),
              ),
              TextField(
                controller: description,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Description', 'الوصف'),
                ),
              ),
              TextField(
                controller: tags,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Tags', 'الوسوم'),
                ),
              ),
              const LocalizedLabel(
                'Credentials and build results are omitted. Each use creates a new project.',
                'تُستبعد بيانات الاعتماد ونتائج البناء. ينشئ كل استخدام مشروعًا جديدًا.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const LocalizedLabel('Cancel', 'إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isNotEmpty) Navigator.pop(c, true);
            },
            child: const LocalizedLabel('Save', 'حفظ'),
          ),
        ],
      ),
    );
    try {
      if (accepted == true) {
        await service.save(
          plan,
          name: name.text,
          description: description.text,
          tags: tags.text,
          id: existing?['id'],
        );
      }
    } finally {
      name.dispose();
      description.dispose();
      tags.dispose();
    }
  }
}

class _BlueprintsScreenState extends State<BlueprintsScreen> {
  List<Map<String, dynamic>> rows = [];
  String query = '';
  String? error;
  bool busy = false;
  UserBlueprints get service => UserBlueprints(context.read<MemoryService>());
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final loaded = await service.all();
      if (mounted) {
        setState(() {
          rows = loaded;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _action(Map<String, dynamic> row, String action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (action == 'edit') {
        await BlueprintsScreen.savePlan(
          context,
          NetworkIntent.fromJson(Map<String, dynamic>.from(row['plan'])),
          existing: row,
        );
      } else if (action == 'delete') {
        await service.remove(row['id']);
      } else {
        var fork = row;
        if (action == 'swap' || action == 'department') {
          final plan = await previewBlueprintFork(
            context,
            NetworkIntent.fromJson(Map<String, dynamic>.from(row['plan'])),
            department: action == 'department',
          );
          if (plan == null || !mounted) return;
          fork = {...row, 'plan': plan.toPlannerJson()};
        }
        final name = TextEditingController(text: row['name']);
        final accepted = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const LocalizedLabel(
              'New project from blueprint',
              'مشروع جديد من مخطط',
            ),
            content: TextField(
              controller: name,
              decoration: const InputDecoration(
                label: LocalizedLabel('Project name', 'اسم المشروع'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const LocalizedLabel('Cancel', 'إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().isNotEmpty) Navigator.pop(c, true);
                },
                child: const LocalizedLabel('Create project', 'إنشاء مشروع'),
              ),
            ],
          ),
        );
        final text = name.text;
        name.dispose();
        if (accepted != true || !mounted) return;
        final record = await service.instantiate(fork, text);
        if (!mounted) return;
        Navigator.pop(context);
        widget.onOpen(record);
        return;
      }
      await _load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const LocalizedLabel('Your blueprints', 'مخططاتك')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const LocalizedLabel(
          'Save any project as a blueprint from its history menu.',
          'احفظ أي مشروع كمخطط من قائمة السجل.',
        ),
        TextField(
          decoration: const InputDecoration(
            label: LocalizedLabel(
              'Search name, description or tags',
              'ابحث بالاسم أو الوصف أو الوسوم',
            ),
          ),
          onChanged: (v) => setState(() => query = v.toLowerCase()),
        ),
        if (error != null) Text(error!),
        if (rows.isEmpty)
          const LocalizedLabel(
            'No saved blueprints yet.',
            'لا توجد مخططات محفوظة بعد.',
          ),
        for (final row in rows.where(
          (r) => '${r['name']} ${r['description']} ${r['tags']}'
              .toLowerCase()
              .contains(query),
        ))
          Card(
            child: ListTile(
              title: Text(row['name']),
              subtitle: Text('${row['description']}\n${row['tags']}'),
              isThreeLine: true,
              onTap: busy ? null : () => _action(row, 'use'),
              trailing: PopupMenuButton<String>(
                enabled: !busy,
                onSelected: (v) => _action(row, v),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'use',
                    child: LocalizedLabel('Create project', 'إنشاء مشروع'),
                  ),
                  PopupMenuItem(
                    value: 'swap',
                    child: LocalizedLabel(
                      'Replace device in new project',
                      'استبدال جهاز في مشروع جديد',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'department',
                    child: LocalizedLabel(
                      'Reuse department in new project',
                      'إعادة استخدام قسم في مشروع جديد',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: LocalizedLabel('Edit blueprint', 'تعديل المخطط'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: LocalizedLabel('Delete blueprint', 'حذف المخطط'),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
