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
          title: const Text('Create isolated LAN repro'),
          content: DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'Device to retain'),
            items: [
              for (final name in widget.plan.nodes.map((n) => n.name).toSet())
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (v) => set(() => chosen = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: chosen == null ? null : () => Navigator.pop(c, chosen),
              child: const Text('Preview copy'),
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
        title: const Text('Isolated LAN copy preview'),
        content: Text(
          'Retains ${repro.nodes.length} of ${widget.plan.nodes.length} devices, their saved addresses, links and positions. The open plan stays unchanged. No simulator result is implied.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep original'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Copy isolated recipe'),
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
          title: const Text('Recipe migration preview'),
          content: Text(
            'Original recipe and open plan stay unchanged. Copying creates migration output only.\nChanged fields: ${differences.isEmpty ? "none" : differences.join(", ")}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep original'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Copy migrated recipe'),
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
      appBar: AppBar(title: const Text('Find and inspect plan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Select a match to focus its device. Sources describe fields in the saved plan, not whether a user, template, or rule originally entered them. That earlier origin is not recorded here.',
          ),
          TextField(
            controller: search,
            decoration: const InputDecoration(
              labelText: 'Device, port, VLAN, or prefix',
            ),
            onChanged: (_) => setState(() {}),
          ),
          DropdownButtonFormField<String>(
            initialValue: 'All',
            decoration: const InputDecoration(labelText: 'Category'),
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
            const Text('No saved fields match.'),
          if (shown.length == 100)
            const Text(
              'Showing up to 100 distinct matches. Narrow the search to see others.',
            ),
          const Divider(),
          Text(
            'Build recipe · ${recipe.generation}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SelectableText(recipe.id),
          const Text(
            'Copies the redacted normalized input, not exported .pkt bytes. The simulator may produce different bytes or behavior.',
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
                  const SnackBar(content: Text('Redacted recipe copied')),
                );
              }
            },
            child: const Text('Copy build recipe'),
          ),
          TextField(
            controller: baseline,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Paste earlier recipe for comparison',
            ),
          ),
          OutlinedButton(
            onPressed: compare,
            child: const Text('Compare recipes'),
          ),
          OutlinedButton(
            onPressed: previewRecipeMigration,
            child: const Text('Preview recipe migration'),
          ),
          OutlinedButton(
            onPressed: previewRepro,
            child: const Text('Create isolated LAN repro'),
          ),
          if (comparison != null) Text(comparison!),
        ],
      ),
    );
  }
}
