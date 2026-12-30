import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/network_intent.dart';
import '../services/human_language.dart';
import '../services/pkt/pkt_config_diff.dart';
import '../services/validator_service.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// Approve-gated action card shown beneath assistant messages in chat.
class ChatActionCard extends StatelessWidget {
  final ChatAction action;
  final bool done;
  final bool busy;
  final String target;
  final NetworkIntent? currentPlan;
  final bool? ptInstalled;
  final String? blockReason;
  final bool expiredBuildCard;
  final bool chooseDesignFirst;
  final bool repairWouldHelp;
  final List<ValidationIssue> blockingFindings;
  final VoidCallback onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onModify;
  final VoidCallback onChooseDesign;
  final VoidCallback onFixPlan;
  final VoidCallback onShowBlockers;
  final ValueChanged<String> onApplyFindingFix;

  const ChatActionCard({
    super.key,
    required this.action,
    required this.done,
    required this.busy,
    required this.target,
    required this.currentPlan,
    required this.ptInstalled,
    required this.blockReason,
    required this.expiredBuildCard,
    required this.chooseDesignFirst,
    required this.repairWouldHelp,
    required this.blockingFindings,
    required this.onApprove,
    this.onReject,
    this.onModify,
    required this.onChooseDesign,
    required this.onFixPlan,
    required this.onShowBlockers,
    required this.onApplyFindingFix,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = action.touchesPacketTracer
        ? AppPalette.warning(scheme)
        : scheme.primary;
    final actionRevision = (action.payload['revision'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border(left: BorderSide(color: accent, width: 3)),
        boxShadow: [
          BoxShadow(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
            blurRadius: 0,
            spreadRadius: 0.8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                action.touchesPacketTracer
                    ? Icons.warning_amber_rounded
                    : Icons.bolt_outlined,
                size: 18,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  expiredBuildCard
                      ? 'Expired build card'
                      : chooseDesignFirst
                      ? 'Choose network design'
                      : action.label,
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
              ),
            ],
          ),
          if (expiredBuildCard)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: Text(
                actionRevision == currentPlan?.revision
                    ? 'This card was written for plan rev $actionRevision, '
                          'but the drawing has changed since. Ask me to build '
                          'the current plan for a fresh card.'
                    : 'This card was written for plan rev '
                          '${actionRevision.isEmpty ? 'unknown' : actionRevision}'
                          '; the plan is now rev '
                          '${currentPlan?.revision ?? 'unknown'}. Ask me to '
                          'build the current plan for a fresh card.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (chooseDesignFirst)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: LocalizedLabel(
                'Preview the drawings and choose one for this network.',
                'عاين الرسومات واختر أحدها لهذه الشبكة.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (action.kind == 'pkt_fix')
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: LocalizedLabel(
                'Creates a separate encrypted .pkt copy offline. Your original file is unchanged, and Packet Tracer is not opened.',
                'ينشئ نسخة ‎.pkt مشفرة مستقلة محليًا دون تغيير الملف الأصلي أو فتح Packet Tracer.',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            )
          else if (action.touchesPacketTracer)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 26),
              child: LocalizedLabel(
                'Approving this types into Packet Tracer and is verified on screen afterwards.',
                'عند الموافقة ستُدخل الأوامر في Packet Tracer ثم يجري التحقق منها على الشاشة.',
                style: TextStyle(
                  fontSize: 11,
                  color: AppPalette.warning(scheme),
                ),
              ),
            ),
          if (!chooseDesignFirst) _actionPayload(context),
          if (!chooseDesignFirst && action.kind == 'pkt_fix')
            _pktDiffPreview(context),
          if (action.kind == 'pkt_generate' &&
              blockReason != null &&
              !chooseDesignFirst)
            _findingFixRows(),
          if (blockReason != null && !chooseDesignFirst)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 26),
              child: Text(
                blockReason!,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: AppPalette.danger(scheme),
                ),
              ),
            ),
          const SizedBox(height: 6),
          done
              ? Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: AppPalette.success(scheme),
                    ),
                    const SizedBox(width: 4),
                    LocalizedLabel(
                      'Done',
                      'تم',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.success(scheme),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (action.kind == 'pkt_fix') ...[
                      TextButton(
                        onPressed: busy ? null : onReject,
                        child: const LocalizedLabel('Reject', 'رفض'),
                      ),
                      TextButton(
                        onPressed: busy ? null : onModify,
                        child: const LocalizedLabel('Modify', 'تعديل'),
                      ),
                    ],
                    const Spacer(),
                    if (expiredBuildCard)
                      Row(
                        children: [
                          Icon(
                            Icons.block_outlined,
                            size: 18,
                            color: AppPalette.danger(scheme),
                          ),
                          const SizedBox(width: 4),
                          LocalizedLabel(
                            'Expired',
                            'انتهت الصلاحية',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppPalette.danger(scheme),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (chooseDesignFirst)
                      FilledButton.icon(
                        onPressed: busy ? null : onChooseDesign,
                        icon: const Icon(
                          Icons.dashboard_customize_outlined,
                          size: 18,
                        ),
                        label: const LocalizedLabel(
                          'Choose network design',
                          'اختيار تصميم الشبكة',
                        ),
                      )
                    else if (action.kind == 'pkt_generate' &&
                        blockReason != null &&
                        !expiredBuildCard &&
                        repairWouldHelp)
                      FilledButton.tonal(
                        onPressed: busy ? null : onFixPlan,
                        child: const LocalizedLabel(
                          'Fix the plan',
                          'إصلاح المخطط',
                        ),
                      )
                    else if (action.kind == 'pkt_generate' &&
                        blockReason != null &&
                        !expiredBuildCard)
                      FilledButton.tonal(
                        onPressed: busy ? null : onShowBlockers,
                        child: const LocalizedLabel(
                          'Show what blocks it',
                          'عرض العوائق',
                        ),
                      )
                    else
                      FilledButton(
                        onPressed: busy ? null : onApprove,
                        child: Text(
                          action.kind == 'pkt_generate'
                              ? 'Build .pkt'
                              : action.kind == 'pkt_fix'
                              ? 'Create fixed copy'
                              : 'Approve',
                        ),
                      ),
                  ],
                ),
        ],
      ),
    );
  }

  Widget _findingFixRows() {
    final findings = (action.payload['findings'] as List?) ?? const [];
    final entries = <MapEntry<String, String>>[];
    final seen = <String>{};
    for (final entry in findings) {
      if (entry is! Map) continue;
      final message = (entry['message'] ?? '').toString();
      final fixKind = (entry['fixKind'] ?? '').toString();
      if (message.isEmpty || !seen.add(message)) continue;
      entries.add(MapEntry(message, fixKind));
    }
    if (entries.isEmpty) return const SizedBox.shrink();
    return ChatFindingFixRows(
      entries: entries,
      busy: busy,
      onFix: busy ? null : onApplyFindingFix,
    );
  }

  Widget _actionPayload(BuildContext context) {
    final lines = <String>[];
    switch (action.kind) {
      case 'paste_cli':
        final configs = (action.payload['configs'] as Map?) ?? const {};
        configs.forEach((device, body) {
          lines.add('$device:');
          for (final line in body.toString().split('\n')) {
            if (line.trim().isEmpty) continue;
            lines.add('    ${line.trim()}');
          }
        });
        break;
      case 'config_pcs':
        final pcs = (action.payload['pcs'] as Map?) ?? const {};
        pcs.forEach((device, value) {
          if (value is! Map) return;
          final mask = (value['mask'] ?? '').toString().trim();
          final gateway = (value['gw'] ?? '').toString().trim();
          lines.add(
            '$device: ip ${value['ip']}'
            '${mask.isEmpty ? '' : ' / $mask'}'
            '${gateway.isEmpty ? '' : '  gateway $gateway'}',
          );
        });
        break;
      case 'save_rule':
        lines.add((action.payload['rule'] ?? '').toString().trim());
        break;
      case 'save_preference':
        lines.add('${action.payload['key']} = ${action.payload['value']}');
        break;
      case 'run_control':
        lines.add((action.payload['command'] ?? '').toString());
        break;
      case 'open_project':
        lines.add((action.payload['project'] ?? '').toString());
        break;
      case 'pkt_fix':
        final fixes = (action.payload['fixes'] as List?)
            ?.whereType<Map>()
            .toList();
        if (fixes != null && fixes.isNotEmpty) {
          for (final raw in fixes) {
            final fix = Map<String, dynamic>.from(raw);
            lines.add('${fix['device'] ?? 'Device'}:');
            for (final command in (fix['fix_cli'] as List?) ?? const []) {
              final c = command.toString().trim();
              if (c.isNotEmpty) lines.add('  $c');
            }
          }
        } else {
          final device = (action.payload['device'] ?? '').toString().trim();
          if (device.isNotEmpty) lines.add('$device:');
          for (final command
              in (action.payload['fix_cli'] as List?) ?? const []) {
            final c = command.toString().trim();
            if (c.isNotEmpty) lines.add('  $c');
          }
        }
        break;
      case 'pkt_undo':
        final entry = (action.payload['entry'] ?? action.payload['id'] ?? '')
            .toString()
            .trim();
        lines.add(
          entry.isEmpty ? 'Undo the last repair' : 'repair entry $entry',
        );
        break;
      case 'pkt_scan':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('read-only scan of $path');
        final name = (action.payload['name'] ?? '').toString().trim();
        if (name.isNotEmpty) lines.add('file: $name');
        break;
      case 'pkt_open':
        lines.add(
          ptInstalled == false
              ? 'show the network in the built-in viewer '
                    '(Packet Tracer was not found)'
              : 'open the file in Packet Tracer via the operating system',
        );
        final exportStatus = '${action.payload['exportStatus'] ?? ''}'.trim();
        if (exportStatus.isNotEmpty) {
          final devs = action.payload['deviceCount'];
          final plannedDevs = action.payload['plannedDevices'];
          final links = action.payload['linkCount'];
          final plannedLinks = action.payload['plannedLinks'];
          final counts = devs != null && plannedDevs != null
              ? ' ($devs/$plannedDevs devices, ${links ?? '?'}/${plannedLinks ?? '?'} cables)'
              : '';
          lines.add('export status: $exportStatus$counts');
        }
        final missingDevices =
            (action.payload['missingDevices'] as List?) ?? const [];
        if (missingDevices.isNotEmpty) {
          final names = missingDevices
              .map((e) => e is Map ? '${e['name'] ?? '?'}' : '$e')
              .join(', ');
          lines.add('missing devices: $names');
        }
        final missingLinks =
            (action.payload['missingLinks'] as List?) ?? const [];
        if (missingLinks.isNotEmpty) {
          final pairs = missingLinks
              .map((e) => e is Map ? '${e['a'] ?? '?'}-${e['b'] ?? '?'}' : '$e')
              .join(', ');
          lines.add('missing cables: $pairs');
        }
        final verification = action.payload['verification'];
        if (verification is Map && verification.isNotEmpty) {
          final ok = verification['ok'] == true ? 'PASSED' : 'FAILED';
          lines.add(
            'disk verification: $ok (${verification['deviceCountOnDisk'] ?? '?'} devices, '
            '${verification['linkCountOnDisk'] ?? '?'} cables)',
          );
        }
        break;
      case 'pkt_export':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('save a copy of $path');
        break;
      case 'layout_preview':
        final style = (action.payload['style'] ?? '').toString().trim();
        lines.add(
          style.isEmpty
              ? 'preview of the drawing this plan would be built with'
              : 'preview of the $style drawing',
        );
        break;
      case 'pkt_generate':
        final plan = currentPlan;
        final stamped = (action.payload['revision'] ?? '').toString();
        final stampedBuildRevision = (action.payload['buildRevision'] ?? '')
            .toString();
        final name = (action.payload['project'] ?? '').toString().trim();
        final devices = (action.payload['devices'] as num?)?.toInt();
        final links = (action.payload['links'] as num?)?.toInt();
        final stale =
            plan != null &&
            ((stamped.isNotEmpty && stamped != plan.revision) ||
                stampedBuildRevision.isEmpty ||
                stampedBuildRevision != plan.buildRevision);
        final described = devices != null && links != null;
        if (!described) {
          lines.add(
            'This build card never recorded which plan it was written for, so '
            'it is not buildable and no device or link count is claimed. '
            'Ask me to build the current plan'
            '${plan == null ? '' : ' (${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}, rev ${plan.revision})'}.',
          );
          break;
        }
        final shownName = name.isNotEmpty
            ? name
            : (plan?.projectName.trim() ?? '');
        lines.add(
          'Build "$shownName" from the plan this card was written for: '
          '${HumanLanguage.list([HumanLanguage.count(devices, 'device'), HumanLanguage.count(links, 'link')])}, target $target'
          '${stamped.isEmpty ? '' : ', rev $stamped'}. '
          'The file this writes is a Packet Tracer .pkt; the target is the '
          'compatibility reference the build checks against.',
        );
        if ((action.payload['mode'] ?? '') == 'new') {
          lines.add('A new file is written; the one already on disk is kept.');
        }
        if (stale) {
          if (stamped.isNotEmpty && stamped == plan.revision) {
            lines.add(
              'The drawing or device positions have since changed. Build '
              'the current plan instead of this card.',
            );
          } else {
            lines.add(
              'The plan has since changed (now rev ${plan.revision}: '
              '${HumanLanguage.list([HumanLanguage.count(plan.nodes.length, 'device'), HumanLanguage.count(plan.links.length, 'link')])}). Build the current plan instead of this card.',
            );
          }
          break;
        }
        if (blockingFindings.isNotEmpty) {
          lines.add(
            'Not buildable yet - ${HumanLanguage.count(blockingFindings.length, 'finding')}:',
          );
          for (final issue in blockingFindings.take(6)) {
            lines.add(
              '  ${HumanLanguage.finding(issue.severity, issue.message)}',
            );
          }
          if (blockingFindings.length > 6) {
            lines.add('  ...and ${blockingFindings.length - 6} more.');
          }
        }
        break;
      case 'pkt_edit':
        final path = (action.payload['path'] ?? '').toString().trim();
        if (path.isNotEmpty) lines.add('Rewrite $path');
        lines.add(
          'The build already on disk is kept as a timestamped backup first.',
        );
        break;
      case 'ledger':
        lines.add('Show the read-only repair ledger.');
        break;
      case 'check_plan':
        final checkName = currentPlan?.projectName.trim() ?? '';
        lines.add(
          checkName.isEmpty
              ? 'Run the local validator on the current plan (read-only).'
              : 'Run the local validator on "$checkName" (read-only) and '
                    'show the findings.',
        );
        break;
    }
    if (lines.isEmpty) {
      lines.addAll(_genericPayloadLines(action));
    }
    final body = lines.where((line) => line.trim().isNotEmpty).join('\n');
    if (body.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8, left: 26),
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: AppPalette.infoFill(scheme),
        borderRadius: BorderRadius.circular(6),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          body,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _pktDiffPreview(BuildContext context) {
    final rawFixes = (action.payload['fixes'] as List?)
        ?.whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    if (rawFixes == null || rawFixes.isEmpty) return const SizedBox.shrink();
    final diffs = PktConfigDiff.preview(rawFixes);
    if (diffs.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 26),
      child: Material(
        color: Colors.transparent,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            dense: true,
            visualDensity: VisualDensity.compact,
            title: LocalizedLabel.message(
              'Preview CLI diff ({0} {1})',
              'معاينة اختلافات الأوامر ({0} {1})',
              [
                '${diffs.length}',
                '${diffs.length == 1 ? 'device' : 'devices'}',
              ],
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final d in diffs) ...[
                      Text(
                        d.device,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final rem in d.removals)
                        Text(
                          '- $rem',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: AppPalette.danger(scheme),
                          ),
                        ),
                      for (final add in d.additions)
                        Text(
                          '+ $add',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: AppPalette.success(scheme),
                          ),
                        ),
                      for (final note in d.notes)
                        Text(
                          '  $note',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 4),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Every field of an action nobody has written a renderer for yet, so an
  /// unknown-but-allowlisted action is still readable before it is approved.
  /// Secret-looking keys are named but never printed.
  static List<String> _genericPayloadLines(ChatAction action) {
    final secretish = RegExp(
      r'(password|secret|psk|token|key)$',
      caseSensitive: false,
    );
    final out = <String>[];
    for (final entry in action.payload.entries) {
      final key = entry.key;
      if (secretish.hasMatch(key)) {
        out.add('$key: (hidden)');
        continue;
      }
      final value = entry.value;
      if (value is Map) {
        out.add('$key:');
        for (final nested in value.entries) {
          out.add('    ${nested.key} = ${nested.value}');
        }
      } else if (value is List) {
        out.add('$key:');
        for (final item in value) {
          out.add('    $item');
        }
      } else {
        out.add('$key = $value');
      }
    }
    return out;
  }
}

/// The blocked build card's finding rows, collapsed: three deduplicated
/// findings with the "Alternatives:" tail hidden, the rest behind a toggle.
class ChatFindingFixRows extends StatefulWidget {
  final List<MapEntry<String, String>> entries;
  final bool busy;
  final ValueChanged<String>? onFix;

  const ChatFindingFixRows({
    super.key,
    required this.entries,
    required this.busy,
    required this.onFix,
  });

  @override
  State<ChatFindingFixRows> createState() => _ChatFindingFixRowsState();
}

class _ChatFindingFixRowsState extends State<ChatFindingFixRows> {
  static const _visibleWhenCollapsed = 3;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _expanded
        ? widget.entries
        : widget.entries.take(_visibleWhenCollapsed);
    final hidden = widget.entries.length - visible.length;
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in visible) _row(theme, entry.key, entry.value),
          if (widget.entries.length > _visibleWhenCollapsed)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded
                    ? 'Show less'
                    : 'Show $hidden more finding${hidden == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(ThemeData theme, String message, String fixKind) {
    final head = message.split(' Alternatives:').first.trim();
    final hasTail = message.contains(' Alternatives:');
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppPalette.hairline(theme.colorScheme)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              _expanded || !hasTail ? message : '$head…',
              style: const TextStyle(fontSize: 11, height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          if (fixKind.isNotEmpty)
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: widget.busy ? null : () => widget.onFix!(fixKind),
              icon: const Icon(Icons.build_circle_outlined, size: 15),
              label: const LocalizedLabel(
                'Apply this fix',
                'تطبيق الإصلاح',
                style: TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
