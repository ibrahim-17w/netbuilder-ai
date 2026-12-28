import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/build_record.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/labs/build_recipe_catalog.dart';
import '../services/labs/graded_lab_catalog.dart';
import 'build_workspace_screen.dart';
import 'lab_challenge_screen.dart';
import 'topology_preview_screen.dart';

class BuildRecipesScreen extends StatelessWidget {
  const BuildRecipesScreen({super.key, required this.arabic});

  final bool arabic;

  String _text(String en, String ar) => arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _text('Offline build recipes', 'وصفات بناء الشبكات دون إنترنت'),
          ),
        ),
        body: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: BuildRecipeCatalog.all.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Text(
                _text(
                  'Open a prepared topology and try its check commands. A checked design is not a verified Packet Tracer file.',
                  'افتح مخططاً جاهزاً وجرّب أوامر التحقق. التحقق من التصميم لا يعني التحقق من ملف Packet Tracer.',
                ),
              );
            }
            final recipe = BuildRecipeCatalog.all[index - 1];
            return Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: PageStorageKey(recipe.id),
                title: Text(_text(recipe.title, recipe.titleAr)),
                subtitle: Text(recipe.label(arabic: arabic)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [_RecipeDetails(recipe: recipe, arabic: arabic)],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RecipeDetails extends StatelessWidget {
  const _RecipeDetails({required this.recipe, required this.arabic});
  final BuildRecipe recipe;
  final bool arabic;
  String _text(String en, String ar) => arabic ? ar : en;

  void _openDraft(BuildContext context) {
    if (!recipe.canOpenPktDraft) return;
    final draft = recipe.plan.copyWith();
    final now = DateTime.now();
    final projectKey =
        'recipe-draft:${recipe.id}:${now.microsecondsSinceEpoch}';
    final record = BuildRecord(
      projectName: draft.projectName,
      projectKey: projectKey,
      instruction: _text(recipe.goal, recipe.goalAr),
      intentJson: jsonEncode(draft.toJson(includeSecrets: false)),
      target: 'packet-tracer',
      success: false,
      status: 'planned',
      createdAt: now,
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(_text('Isolated recipe draft', 'مسودة مستقلة للوصفة')),
          ),
          body: BuildWorkspaceScreen(
            record: record,
            intent: draft,
            configText: PacketTracerAdapter.deviceConfigs(
              draft,
            ).values.join('\n'),
            monitorSidecar: false,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final challengeId = recipe.fileLabId;
    final challenge = challengeId == null
        ? null
        : GradedLabCatalog.byId(challengeId);
    final plan = recipe.plan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_text(recipe.goal, recipe.goalAr)),
        const SizedBox(height: 8),
        Text(
          _text(recipe.limit, recipe.limitAr),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.account_tree_outlined),
              label: Text(_text('Open topology', 'افتح المخطط')),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      TopologyPreviewScreen(intent: plan.copyWith()),
                ),
              ),
            ),
            if (recipe.canOpenPktDraft)
              OutlinedButton.icon(
                icon: const Icon(Icons.add_box_outlined),
                label: Text(_text('Use as draft', 'استخدم كمسودة')),
                onPressed: () => _openDraft(context),
              ),
            if (challenge != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.assignment_outlined),
                label: Text(
                  _text('Open related file lab', 'افتح مختبر الملف المرتبط'),
                ),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LabChallengeScreen(lab: challenge, arabic: arabic),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _text('Check commands', 'أوامر التحقق'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          _text(
            'Open the named device’s CLI. Enter enable first on a router or switch.',
            'افتح واجهة الأوامر للجهاز المذكور. اكتب enable أولاً في الموجّه أو المبدّل.',
          ),
        ),
        for (final entry in recipe.commands.entries)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectionArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    for (final line in entry.value)
                      Text(
                        line,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ExpansionTile(
          title: Text(_text('Device and cable list', 'قائمة الأجهزة والوصلات')),
          children: [
            for (final node in plan.nodes)
              Text(
                '${node.name} · ${node.variantKey ?? node.model}',
                textDirection: TextDirection.ltr,
              ),
            for (final link in plan.links)
              Text(
                '${link.a} ${link.aIf} ↔ ${link.b} ${link.bIf}',
                textDirection: TextDirection.ltr,
              ),
          ],
        ),
      ],
    );
  }
}
