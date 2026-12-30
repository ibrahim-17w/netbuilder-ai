import '../l10n/ui_copy.dart';
import '../l10n/localized_label.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/adapters/cisco_adapter.dart';
import '../services/adapters/gns3_adapter.dart';
import '../services/adapters/packet_tracer_adapter.dart';
import '../services/adapters/terraform_adapter.dart';
import '../services/address_table.dart';
import '../services/config_auditor_service.dart';
import '../services/diagnostics_service.dart';
import '../services/engineering_doc_export_service.dart';
import '../services/human_language.dart';
import '../services/ipv6_tools.dart';
import '../services/network_math.dart';
import '../services/department_address_plan.dart';
import '../services/network_tools.dart';
import '../services/validator_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/app_dialogs.dart';

/// The sections of the toolkit. Named rather than numbered because the
/// capability registry opens the toolkit *at a section* - "Subnet
/// calculator" has to land on the calculator, not on whatever happens to be
/// first.
enum ToolkitSection {
  subnet,
  ipv6,
  vlsm,
  summarize,
  addressing,
  acl,
  diagnostics,
  local,
  auditor,
  exporters;

  String get title => switch (this) {
    ToolkitSection.subnet => 'Subnet calculator',
    ToolkitSection.ipv6 => 'IPv6 inspector',
    ToolkitSection.vlsm => 'VLSM and splitting',
    ToolkitSection.summarize => 'Summarization and ranges',
    ToolkitSection.addressing => 'Address plan checks',
    ToolkitSection.acl => 'ACL and masks',
    ToolkitSection.diagnostics => 'Live diagnostics',
    ToolkitSection.local => 'This machine',
    ToolkitSection.auditor => 'Config auditor',
    ToolkitSection.exporters => 'Config and IaC exports',
  };

  String get blurb => switch (this) {
    ToolkitSection.subnet =>
      'Network, mask, wildcard, host range, scope and the binary view.',
    ToolkitSection.ipv6 =>
      'Canonical form, address type, EUI-64 from a MAC, solicited-node '
          'multicast and prefix sizes.',
    ToolkitSection.vlsm =>
      'Allocate a block by host counts, or carve it into equal subnets.',
    ToolkitSection.summarize =>
      'Aggregate prefixes into summary routes, or turn an address range into CIDRs.',
    ToolkitSection.addressing =>
      'Duplicate addresses, overlapping subnets and reserved-address misuse.',
    ToolkitSection.acl =>
      'Inverse masks, mask-to-prefix, reverse DNS and ready ACL lines.',
    ToolkitSection.diagnostics =>
      'DNS, TCP ports, HTTP and ICMP - run from this machine to your target.',
    ToolkitSection.local =>
      'Interfaces, ARP table, route table and open connections.',
    ToolkitSection.auditor =>
      'Audit Cisco IOS, MikroTik, FortiGate and Junos configs for security and cross-device issues.',
    ToolkitSection.exporters =>
      'Cisco IOS, Packet Tracer CLI, GNS3 project and Terraform from the current plan.',
  };

  IconData get icon => switch (this) {
    ToolkitSection.subnet => Icons.calculate_outlined,
    ToolkitSection.ipv6 => Icons.looks_6_outlined,
    ToolkitSection.vlsm => Icons.call_split,
    ToolkitSection.summarize => Icons.compress,
    ToolkitSection.addressing => Icons.rule_folder_outlined,
    ToolkitSection.acl => Icons.shield_outlined,
    ToolkitSection.diagnostics => Icons.network_ping,
    ToolkitSection.local => Icons.computer_outlined,
    ToolkitSection.auditor => Icons.security_outlined,
    ToolkitSection.exporters => Icons.ios_share,
  };
}

/// The networking console: the arithmetic and the live checks a network
/// engineer needs, each one a button or a field.
///
/// Everything the app already knew how to do but only used internally lives
/// here with an interface on it - the subnet maths the validator used, the
/// adapters that only ran during a build, the diagnostics the sidecar never
/// exposed. It is deliberately separate from the chat: a calculator is a tool,
/// not a conversation, and making someone ask a language model for a broadcast
/// address would be worse engineering than a field and an answer.
class NetworkToolkitScreen extends StatefulWidget {
  final ToolkitSection initialSection;
  final NetworkIntent? intent;

  /// The existing plan-save path, when the host can version an edit. The
  /// address table's edits go through it, so a table change is a versioned
  /// plan edit like any other - never a side channel around history.
  final FutureOr<void> Function(NetworkIntent)? onSavePlan;

  const NetworkToolkitScreen({
    super.key,
    this.initialSection = ToolkitSection.subnet,
    this.intent,
    this.onSavePlan,
  });

  @override
  State<NetworkToolkitScreen> createState() => _NetworkToolkitScreenState();
}

class _NetworkToolkitScreenState extends State<NetworkToolkitScreen> {
  late ToolkitSection _section = widget.initialSection;
  late NetworkIntent? _intent = widget.intent;

  /// The toolkit is opened *at* a section by the hub, so being handed a
  /// different one has to actually move it - a screen that ignores its own
  /// argument would silently show the calculator for "open the ACL helper".
  @override
  void didUpdateWidget(covariant NetworkToolkitScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.intent != widget.intent) _intent = widget.intent;
    if (oldWidget.initialSection != widget.initialSection) {
      setState(() => _section = widget.initialSection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedLabel('Network toolkit', 'أدوات الشبكة'),
        actions: [
          IconButton(
            tooltip: localizedCopy(
              context,
              'Explain this section',
              'شرح هذا القسم',
            ),
            icon: const Icon(Icons.info_outline),
            onPressed: () => showLinesDialog(
              context,
              title: _section.title,
              subtitle: _section.blurb,
              icon: _section.icon,
              lines: const [
                'Every result here is computed locally: no request leaves '
                    'this machine except the diagnostics you start yourself.',
                'The arithmetic is the same code the plan validator uses, so '
                    'the toolkit and a build can never disagree.',
              ],
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // A rail on a desktop, chips on a phone. Same sections either way.
          final wide = constraints.maxWidth >= 900;
          final body = _sectionBody();
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(
                      horizontal: AppTheme.gutter(context),
                      vertical: AppTheme.s6,
                    ),
                    children: [
                      for (final section in ToolkitSection.values)
                        Padding(
                          padding: const EdgeInsets.only(right: AppTheme.s6),
                          child: ChoiceChip(
                            selected: section == _section,
                            avatar: Icon(section.icon, size: 16),
                            label: Text(uiCopy(context, section.title)),
                            onSelected: (_) =>
                                setState(() => _section = section),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(child: body),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The tool list, with what each tool is for under its name: a
              // rail of bare labels made the blurb (and so the tool) invisible
              // until it had already been opened.
              Container(
                width: 260,
                decoration: BoxDecoration(
                  color: AppPalette.panel(theme.colorScheme),
                  border: Border(
                    right: BorderSide(
                      color: AppPalette.hairline(theme.colorScheme),
                    ),
                  ),
                ),
                child: ListView(
                  padding: const EdgeInsets.all(AppTheme.s10),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.s8,
                        AppTheme.s4,
                        AppTheme.s8,
                        AppTheme.s8,
                      ),
                      child: LocalizedLabel(
                        'TOOLS',
                        'الأدوات',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    for (final section in ToolkitSection.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (section == ToolkitSection.subnet ||
                                section == ToolkitSection.addressing ||
                                section == ToolkitSection.exporters)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppTheme.s8,
                                  AppTheme.s10,
                                  AppTheme.s8,
                                  AppTheme.s4,
                                ),
                                child: Text(
                                  section == ToolkitSection.subnet
                                      ? 'CALCULATE'
                                      : section == ToolkitSection.addressing
                                      ? 'CHECK'
                                      : 'EXPORT',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                              ),
                            AppRowTile(
                              icon: section.icon,
                              title: section.title,
                              subtitle: section.blurb,
                              dense: true,
                              selected: section == _section,
                              onTap: () => setState(() => _section = section),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: body,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionBody() {
    final intent = _intent;
    return switch (_section) {
      ToolkitSection.subnet => const _SubnetTool(),
      ToolkitSection.ipv6 => const _Ipv6Tool(),
      ToolkitSection.vlsm => const _VlsmTool(),
      ToolkitSection.summarize => const _SummarizeTool(),
      ToolkitSection.addressing => _AddressingTool(
        intent: intent,
        onSavePlan: widget.onSavePlan == null
            ? null
            : (updated) async {
                await widget.onSavePlan!(updated);
                if (mounted) setState(() => _intent = updated);
              },
      ),
      ToolkitSection.acl => const _AclTool(),
      ToolkitSection.diagnostics => const _DiagnosticsTool(),
      ToolkitSection.local => const _LocalTool(),
      ToolkitSection.auditor => const _AuditorTool(),
      ToolkitSection.exporters => _ExporterTool(intent: intent),
    };
  }
}

// --- shared scaffolding ----------------------------------------------------

/// A padded, width-limited column so every section reads the same on a phone
/// and on a 4K monitor.
class _Section extends StatelessWidget {
  final String title;
  final String blurb;
  final List<Widget> children;

  const _Section({
    required this.title,
    required this.blurb,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return AppPage(
      maxWidth: AppTheme.wideMeasure,
      header: AppPageHeader(title: title, description: blurb),
      children: children,
    );
  }
}

/// A labelled field, so a whole section of inputs lines up.
class _Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final String helper;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  const _Field({
    required this.label,
    required this.controller,
    this.hint = '',
    this.helper = '',
    this.maxLines = 1,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        onChanged: onChanged,
        style: maxLines > 1
            ? const TextStyle(fontFamily: 'monospace', fontSize: 13)
            : null,
        decoration: InputDecoration(
          labelText: uiCopy(context, label),
          hintText: hint.isEmpty ? null : uiCopy(context, hint),
          helperText: helper.isEmpty ? null : uiCopy(context, helper),
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

/// A result block: title, optional copy button, monospaced body.
class _Result extends StatelessWidget {
  final String title;
  final String body;
  final bool error;

  const _Result({required this.title, required this.body, this.error = false});

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      tone: error ? AppTone.danger : AppTone.neutral,
      filled: error,
      icon: error ? Icons.error_outline : Icons.check_circle_outline,
      title: title,
      actions: [
        IconButton(
          tooltip: localizedCopy(context, 'Copy', 'نسخ'),
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: const Icon(Icons.copy_all_outlined),
          onPressed: () => copyText(context, body, message: 'Copied $title'),
        ),
      ],
      child: body.trim().isEmpty
          ? LocalizedLabel(
              'Nothing to show.',
              'لا توجد بيانات للعرض.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          : AppCodeBlock(
              text: body,
              maxHeight: 320,
              copyable: false,
              compact: true,
            ),
    );
  }
}

/// A log of probe results: newest first, each with its own copy button and a
/// single "copy everything" for a bug report.
class _ProbeLog extends StatelessWidget {
  final List<({String title, String body, bool error})> entries;
  final VoidCallback onClear;

  const _ProbeLog({required this.entries, required this.onClear});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const AppPanel(
        icon: Icons.checklist_rtl,
        title: 'Results',
        subtitle: 'No results yet - run a check above.',
      );
    }
    final all = entries
        .map((e) => '--- ${e.title} ---\n${e.body}')
        .join('\n\n');
    return AppPanel(
      icon: Icons.checklist_rtl,
      title: 'Results',
      subtitle:
          '${HumanLanguage.count(entries.length, 'probe')} · newest first',
      actions: [
        TextButton.icon(
          onPressed: () =>
              copyText(context, all, message: 'Copied every result'),
          icon: const Icon(Icons.copy_all_outlined, size: 18),
          label: const LocalizedLabel('Copy all', 'نسخ الكل'),
        ),
        TextButton(
          onPressed: onClear,
          child: const LocalizedLabel('Clear', 'مسح'),
        ),
      ],
      children: [
        for (final entry in entries)
          _Result(title: entry.title, body: entry.body, error: entry.error),
      ],
    );
  }
}

// --- subnet calculator -----------------------------------------------------

class _SubnetTool extends StatefulWidget {
  const _SubnetTool();

  @override
  State<_SubnetTool> createState() => _SubnetToolState();
}

class _SubnetToolState extends State<_SubnetTool> {
  final _cidr = TextEditingController(text: '192.168.1.0/24');
  var _facts = NetworkMath.facts('192.168.1.0/24');

  void _compute(String value) {
    setState(() => _facts = NetworkMath.facts(value.trim()));
  }

  /// A caret line that lines up under the network part of the binary view:
  /// the split between network bits and host bits is the thing a student is
  /// being asked to see, and a picture of it beats a sentence about it.
  static String _networkMarker(int prefix) {
    const width = 35; // 4 octets of 8 bits plus 3 dots
    final dots = prefix == 0 ? 0 : (prefix - 1) ~/ 8;
    final networkWidth = (prefix + dots).clamp(0, width - 1);
    return '${'<' * networkWidth}|${'>' * (width - networkWidth - 1)}  ';
  }

  @override
  void dispose() {
    _cidr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _facts['ok'] == true;
    return _Section(
      title: ToolkitSection.subnet.title,
      blurb: ToolkitSection.subnet.blurb,
      children: [
        _Field(
          label: 'Address or network (CIDR)',
          controller: _cidr,
          hint: '10.20.30.40/26',
          helper: 'An address in the block is fine - the network is derived.',
          onChanged: _compute,
        ),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            for (final preset in const [
              '10.0.0.0/8',
              '172.16.0.0/12',
              '192.168.1.0/24',
              '10.10.10.0/30',
              '192.168.5.130/26',
              '100.64.1.1/10',
            ])
              ActionChip(
                label: Text(preset),
                onPressed: () {
                  _cidr.text = preset;
                  _compute(preset);
                },
              ),
          ],
        ),
        const SizedBox(height: AppTheme.s16),
        if (!ok)
          _Result(
            title: 'Not a valid IPv4 network',
            body:
                '"${_cidr.text}" did not parse. Expected something like '
                '192.168.1.0/24.',
            error: true,
          )
        else ...[
          AppPanel(
            icon: Icons.lan_outlined,
            title: NetworkMath.describe(_cidr.text.trim()),
            children: [
              Text(
                NetworkMath.describe(_cidr.text.trim()),
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Divider(height: AppTheme.s20),
              AppKeyValue(label: 'Network', value: '${_facts['network']}'),
              AppKeyValue(label: 'Prefix', value: '/${_facts['prefix']}'),
              AppKeyValue(label: 'Subnet mask', value: '${_facts['mask']}'),
              AppKeyValue(
                label: 'Wildcard (ACL)',
                value: '${_facts['wildcard']}',
              ),
              AppKeyValue(label: 'Broadcast', value: '${_facts['broadcast']}'),
              AppKeyValue(
                label: 'Host range',
                value: '${_facts['firstHost']} - ${_facts['lastHost']}',
              ),
              AppKeyValue(
                label: 'Addresses',
                value:
                    '${_facts['totalAddresses']} total, '
                    '${_facts['usableHosts']} usable',
              ),
              AppKeyValue(label: 'Scope', value: '${_facts['scope']}'),
              AppKeyValue(
                label: 'Classful',
                value:
                    'class ${_facts['classfulClass']}'
                    '${(_facts['classfulMask'] as String).isEmpty ? '' : ' (default mask ${_facts['classfulMask']})'}',
              ),
              AppKeyValue(
                label: 'Reverse DNS',
                value: '${_facts['reverseDns']}',
              ),
              AppKeyValue(
                label: 'Reverse zone',
                value: '${_facts['reverseZone']}',
              ),
              AppKeyValue(
                label: 'Previous block',
                value:
                    '${(_facts['previous'] as String).isEmpty ? 'none' : _facts['previous']}',
              ),
              AppKeyValue(
                label: 'Next block',
                value:
                    '${(_facts['next'] as String).isEmpty ? 'none' : _facts['next']}',
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: 'Binary',
            body:
                'address  ${_facts['binary']}\n'
                'mask     ${_facts['binaryMask']}\n'
                '         ${_networkMarker(_facts['prefix'] as int)}'
                'network part | host part',
          ),
          const SizedBox(height: AppTheme.s12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LocalizedLabel(
                    'Split it',
                    'تقسيم',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppTheme.s4),
                  Text(
                    'Equal subnets inside ${_facts['network']}/${_facts['prefix']}. '
                    'Tap one to copy it.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppTheme.s8),
                  Wrap(
                    spacing: AppTheme.s6,
                    runSpacing: AppTheme.s6,
                    children: [
                      for (
                        var prefix = (_facts['prefix'] as int) + 1;
                        prefix <= 32 && prefix <= (_facts['prefix'] as int) + 6;
                        prefix++
                      )
                        ActionChip(
                          label: Text(
                            '/$prefix  x${NetworkMath.splitCount(_cidr.text.trim(), prefix)}',
                          ),
                          onPressed: () {
                            final parts = NetworkMath.split(
                              _cidr.text.trim(),
                              prefix,
                            );
                            if (parts.isEmpty) {
                              showLinesDialog(
                                context,
                                title: 'That split is too large',
                                lines: [
                                  'Splitting ${_cidr.text.trim()} into /$prefix '
                                      'would produce '
                                      '${NetworkMath.splitCount(_cidr.text.trim(), prefix)} '
                                      'subnets, which is more than this tool '
                                      'will list. Split it in stages.',
                                ],
                                icon: Icons.warning_amber_rounded,
                                warn: true,
                              );
                              return;
                            }
                            showArtifactDialog(
                              context,
                              title:
                                  '${NetworkMath.splitCount(_cidr.text.trim(), prefix)} subnets '
                                  'of /$prefix',
                              subtitle: 'From ${_cidr.text.trim()}',
                              text: parts.join('\n'),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// --- VLSM ------------------------------------------------------------------

/// The IPv6 inspector: what an address is, what it is called in its shortest
/// form, what a host with this MAC gets on this prefix, and how big a prefix
/// is. Everything is arithmetic ([Ipv6Tools]); nothing here reaches the net.
class _Ipv6Tool extends StatefulWidget {
  const _Ipv6Tool();

  @override
  State<_Ipv6Tool> createState() => _Ipv6ToolState();
}

class _Ipv6ToolState extends State<_Ipv6Tool> {
  final _address = TextEditingController(text: '2001:db8:1:2::1');
  final _mac = TextEditingController();
  final _prefix = TextEditingController();

  @override
  void initState() {
    super.initState();
    _address.addListener(_recompute);
    _mac.addListener(_recompute);
    _prefix.addListener(_recompute);
  }

  @override
  void dispose() {
    _address.dispose();
    _mac.dispose();
    _prefix.dispose();
    super.dispose();
  }

  void _recompute() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final address = _address.text.trim();
    final bytes = Ipv6Tools.parse(address);
    final canonical = bytes == null ? null : Ipv6Tools.compress(address);
    final kind = bytes == null ? null : Ipv6Tools.classify(address);
    final mac = _mac.text.trim();
    final hasMac = mac.isNotEmpty;
    final eui64 = hasMac ? Ipv6Tools.eui64Address(mac, 'fe80::/64') : null;
    final linkLocal = hasMac ? Ipv6Tools.linkLocalFromMac(mac) : null;
    final onPrefix = hasMac && _prefix.text.trim().isNotEmpty
        ? Ipv6Tools.eui64Address(mac, _prefix.text.trim())
        : null;
    final solicited = bytes == null ? null : Ipv6Tools.solicitedNode(address);
    final prefixInfo = _prefix.text.trim().isEmpty
        ? null
        : Ipv6Tools.prefixInfo(_prefix.text.trim());
    final prefixChildren = _prefix.text.trim().isEmpty
        ? null
        : Ipv6Tools.split(
            _prefix.text.trim(),
            (int.tryParse(_prefix.text.trim().split('/').last) ?? 0) + 16,
            count: 4,
          );

    return _Section(
      title: ToolkitSection.ipv6.title,
      blurb: ToolkitSection.ipv6.blurb,
      children: [
        _Field(
          label: 'IPv6 address',
          controller: _address,
          hint: '2001:db8::1 or fe80::1%12',
          helper: 'Compressed, full, embedded IPv4 and zone forms all read.',
          onChanged: (value) => _recompute(),
        ),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            for (final preset in const [
              '2001:db8::1',
              'fe80::1',
              '::1',
              '::ffff:192.168.1.1',
              'fd00:ab:cd::7',
              'ff02::1',
            ])
              ActionChip(
                label: Text(preset),
                onPressed: () {
                  _address.text = preset;
                  _recompute();
                },
              ),
          ],
        ),
        const SizedBox(height: AppTheme.s8),
        if (canonical == null)
          _Result(
            title: 'Not a valid IPv6 address',
            body:
                '"$address" did not parse. Expected something like '
                '2001:db8::1.',
            error: true,
          )
        else ...[
          AppPanel(
            icon: Icons.looks_6_outlined,
            title: 'Address facts',
            children: [
              AppKeyValue(label: 'Canonical (RFC 5952)', value: canonical),
              AppKeyValue(
                label: 'Fully expanded',
                value: Ipv6Tools.expand(address)!,
              ),
              AppKeyValue(label: 'Type', value: kind!),
              AppKeyValue(label: 'Solicited-node multicast', value: solicited!),
            ],
          ),
          AppPanel(
            icon: Icons.settings_ethernet_outlined,
            title: 'Prefix facts',
            subtitle: 'Leave the prefix empty when only the address matters.',
            children: [
              _Field(
                label: 'Prefix (CIDR)',
                controller: _prefix,
                hint: '2001:db8:1::/48',
                helper: 'Size, first address and the first /64 children.',
                onChanged: (value) => _recompute(),
              ),
              if (prefixInfo == null)
                Text(
                  _prefix.text.trim().isEmpty
                      ? ''
                      : '"${_prefix.text.trim()}" is not an IPv6 prefix.',
                  style: TextStyle(
                    color: AppPalette.danger(Theme.of(context).colorScheme),
                  ),
                )
              else ...[
                AppKeyValue(label: 'Network', value: prefixInfo['network']!),
                AppKeyValue(label: 'Prefix', value: prefixInfo['prefix']!),
                AppKeyValue(
                  label: 'Host bits',
                  value: prefixInfo['host bits']!,
                ),
                AppKeyValue(
                  label: 'Total addresses',
                  value: prefixInfo['total addresses']!,
                ),
                AppKeyValue(
                  label: '/64 subnets inside',
                  value: prefixInfo['/64 subnets']!,
                ),
                if (prefixChildren != null)
                  AppKeyValue(
                    label: 'First /64 children',
                    value: prefixChildren.join('\n'),
                  ),
              ],
            ],
          ),
          AppPanel(
            icon: Icons.settings_input_antenna_outlined,
            title: 'SLAAC from a MAC (EUI-64)',
            subtitle:
                'What a host self-assigns: the MAC spliced with ff:fe and the '
                'universal bit flipped.',
            children: [
              _Field(
                label: 'MAC address',
                controller: _mac,
                hint: '00:1a:2b:3c:4d:5e',
                helper:
                    'Shows the link-local, the solicited-node group and the '
                    'address inside your prefix when it is a /64.',
                onChanged: (value) => _recompute(),
              ),
              if (hasMac && eui64 == null)
                LocalizedLabel.message(
                  '"{0}" is not a 48-bit MAC.',
                  '«{0}» ليس عنوان MAC بطول 48 بت.',
                  ['$mac'],
                  style: TextStyle(
                    color: AppPalette.danger(Theme.of(context).colorScheme),
                  ),
                )
              else if (hasMac) ...[
                AppKeyValue(label: 'Link-local (fe80::/64)', value: linkLocal!),
                AppKeyValue(
                  label: 'Solicited-node of the link-local',
                  value: Ipv6Tools.solicitedNode(linkLocal)!,
                ),
                if (_prefix.text.trim().isNotEmpty)
                  AppKeyValue(
                    label: 'Inside ${_prefix.text.trim()}',
                    value:
                        onPrefix ??
                        'the prefix is not a /64, so EUI-64 does not apply',
                  ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _VlsmTool extends StatefulWidget {
  const _VlsmTool();

  @override
  State<_VlsmTool> createState() => _VlsmToolState();
}

class _VlsmToolState extends State<_VlsmTool> {
  final _base = TextEditingController(text: '192.168.0.0/22');
  final _rows =
      <
        ({
          TextEditingController name,
          TextEditingController hosts,
          TextEditingController growth,
        })
      >[
        (
          name: TextEditingController(text: 'Head office'),
          hosts: TextEditingController(text: '200'),
          growth: TextEditingController(text: '0'),
        ),
        (
          name: TextEditingController(text: 'Branch'),
          hosts: TextEditingController(text: '60'),
          growth: TextEditingController(text: '0'),
        ),
        (
          name: TextEditingController(text: 'Point-to-point'),
          hosts: TextEditingController(text: '2'),
          growth: TextEditingController(text: '0'),
        ),
        (
          name: TextEditingController(text: 'Wi-Fi guest'),
          hosts: TextEditingController(text: '100'),
          growth: TextEditingController(text: '0'),
        ),
      ];
  List<VlsmAllocation> _plan = const [];
  String? _planError;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void dispose() {
    _base.dispose();
    for (final row in _rows) {
      row.name.dispose();
      row.hosts.dispose();
      row.growth.dispose();
    }
    super.dispose();
  }

  void _compute() {
    final result = planDepartments(_base.text.trim(), [
      for (final row in _rows)
        (
          name: row.name.text,
          hosts: row.hosts.text.trim(),
          growth: row.growth.text.trim(),
        ),
    ]);
    setState(() {
      _plan = result.allocations;
      _planError = result.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final baseFacts = NetworkMath.facts(_base.text.trim());
    final used = _plan.where((a) => a.network.isNotEmpty).toList();
    final wasted = used.isEmpty
        ? 0
        : (baseFacts['ok'] == true ? baseFacts['totalAddresses'] as int : 0) -
              used.fold<int>(0, (sum, a) => sum + (1 << (32 - a.prefix)));
    return _Section(
      title: ToolkitSection.vlsm.title,
      blurb: ToolkitSection.vlsm.blurb,
      children: [
        _Field(
          label: 'Block to allocate from',
          controller: _base,
          hint: '192.168.0.0/22',
          helper: baseFacts['ok'] == true
              ? '${baseFacts['totalAddresses']} addresses to hand out'
              : 'Not a valid block yet.',
          onChanged: (_) => _compute(),
        ),
        AppPanel(
          icon: Icons.list_alt_outlined,
          title: 'Requirements',
          subtitle: 'One row per site or department.',
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _rows.add((
                    name: TextEditingController(),
                    hosts: TextEditingController(text: '24'),
                    growth: TextEditingController(text: '0'),
                  ));
                });
                _compute();
              },
              icon: const Icon(Icons.add, size: 18),
              label: const LocalizedLabel('Add site', 'إضافة موقع'),
            ),
          ],
          children: [
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: AppTheme.s8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _rows[i].name,
                        onChanged: (_) => _compute(),
                        decoration: const InputDecoration(
                          label: LocalizedLabel('Department', 'القسم'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTheme.s8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _rows[i].hosts,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _compute(),
                        decoration: const InputDecoration(
                          label: LocalizedLabel(
                            'Current hosts',
                            'المضيفون الحاليون',
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTheme.s8),
                    Expanded(
                      child: TextField(
                        controller: _rows[i].growth,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _compute(),
                        decoration: const InputDecoration(
                          label: LocalizedLabel(
                            'Growth reserve',
                            'احتياطي التوسعة',
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: localizedCopy(context, 'Remove', 'إزالة'),
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () {
                        final row = _rows.removeAt(i);
                        row.name.dispose();
                        row.hosts.dispose();
                        row.growth.dispose();
                        _compute();
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTheme.s12),
        if (_planError != null)
          _Result(title: 'No allocation', body: _planError!, error: true)
        else ...[
          _Result(
            title: 'Allocation (largest first)',
            body: [
              for (final row in _plan)
                row.network.isEmpty
                    ? '${row.name.padRight(22)}  ${row.note}'
                    : '${row.name.padRight(22)}  ${row.network.padRight(20)}  '
                          'mask ${row.mask.padRight(16)}  '
                          '${row.firstHost} - ${row.lastHost}  '
                          '(${row.usableHosts} usable / ${1 << (32 - row.prefix)})'
                          '${row.note.isEmpty ? ' ·  spare after growth' : '  <-- ${row.note}'}',
            ].join('\n'),
          ),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: 'Fits or not',
            body: used.length == _plan.length
                ? 'All ${used.length} sites fit in ${baseFacts['network']}/${baseFacts['prefix']}.\n'
                      'Unallocated space left: ${1 << (32 - (baseFacts['prefix'] as int))} - '
                      '${used.fold<int>(0, (sum, a) => sum + (1 << (32 - a.prefix)))} addresses.'
                : '${HumanLanguage.count(_plan.length - used.length, 'site')} do not fit. '
                      'Use a bigger block, or split a requirement.',
            error: used.length != _plan.length,
          ),
          if (wasted > 0 && used.length == _plan.length)
            Padding(
              padding: const EdgeInsets.only(top: AppTheme.s12),
              child: Text(
                '${HumanLanguage.count(wasted, 'address')} of '
                '${baseFacts['totalAddresses']} stay '
                'unused with this allocation order.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ],
    );
  }
}

// --- summarize / ranges ----------------------------------------------------

class _SummarizeTool extends StatefulWidget {
  const _SummarizeTool();

  @override
  State<_SummarizeTool> createState() => _SummarizeToolState();
}

class _SummarizeToolState extends State<_SummarizeTool> {
  final _list = TextEditingController(
    text: '10.0.0.0/25\n10.0.0.128/25\n10.0.1.0/25',
  );
  final _start = TextEditingController(text: '10.0.0.5');
  final _end = TextEditingController(text: '10.0.0.90');

  @override
  void dispose() {
    _list.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cidrs = [
      for (final line in _list.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final invalid = [
      for (final cidr in cidrs)
        if (NetworkTools.parseCidr(cidr) == null) cidr,
    ];
    final summary = NetworkMath.summarize(cidrs);
    final range = NetworkMath.rangeToCidrs(
      _start.text.trim(),
      _end.text.trim(),
    );
    return _Section(
      title: ToolkitSection.summarize.title,
      blurb: ToolkitSection.summarize.blurb,
      children: [
        _Field(
          label: 'Prefixes, one per line',
          controller: _list,
          maxLines: 6,
          hint: '10.0.0.0/25',
          helper: 'Adjacent blocks merge into the shortest covering list.',
          onChanged: (_) => setState(() {}),
        ),
        _Result(
          title: summary.isEmpty
              ? 'Summary'
              : 'Summary: ${cidrs.length} prefixes -> ${summary.length}',
          body: summary.join('\n'),
          error: invalid.isNotEmpty,
        ),
        if (invalid.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s12),
          _Result(title: 'Not valid', body: invalid.join('\n'), error: true),
        ],
        const Divider(height: AppTheme.s32),
        LocalizedLabel(
          'Address range to prefixes',
          'تحويل نطاق العناوين إلى بادئات',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppTheme.s8),
        Row(
          children: [
            Expanded(
              child: _Field(
                label: 'First address',
                controller: _start,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AppTheme.s8),
            Expanded(
              child: _Field(
                label: 'Last address',
                controller: _end,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        _Result(
          title: range.isEmpty
              ? 'CIDRs'
              : '${HumanLanguage.count(range.length, 'prefix')} cover the range',
          body: range.join('\n'),
          error: range.isEmpty,
        ),
        const SizedBox(height: AppTheme.s12),
        AppPanel(
          icon: Icons.compare_arrows,
          title: 'Do these two overlap?',
          subtitle:
              'Compared against every pair above, plus the two range endpoints.',
          children: [
            Text(
              NetworkMath.overlaps(_start.text.trim(), _end.text.trim())
                  ? '${_start.text.trim()} and ${_end.text.trim()} '
                        'share addresses (${NetworkMath.coveringPrefix(_start.text.trim(), _end.text.trim()) ?? '?'}).'
                  : 'They do not overlap.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ],
    );
  }
}

// --- address plan checks ---------------------------------------------------

/// Per-switch port utilization of the open plan: cables against the ports
/// the switch model really has, so an overfilled design is visible in the
/// same breath as the address checks.
class _PortBudgetPanel extends StatelessWidget {
  final NetworkIntent intent;

  const _PortBudgetPanel({required this.intent});

  @override
  Widget build(BuildContext context) {
    final rows = NetworkTools.portBudget(intent);
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    final over = rows.where((r) => r['overCapacity'] == true).toList();
    return AppPanel(
      icon: Icons.settings_ethernet_outlined,
      title: 'Port budget',
      tone: over.isEmpty ? AppTone.success : AppTone.warning,
      filled: over.isNotEmpty,
      subtitle: over.isEmpty
          ? 'Every switch is within the ports its model has.'
          : '${over.length} switch(es) carry more cables than their model '
                'has ports - the build would skip the extras.',
      children: [
        for (final r in rows)
          AppKeyValue(
            label:
                '${r['name']} (${r['model']}${r['known'] == true ? '' : ', '
                          'unknown model'})',
            value: "${r['used']} of ${r['total']} ports used",
          ),
      ],
    );
  }
}

class _AddressingTool extends StatefulWidget {
  final NetworkIntent? intent;
  final FutureOr<void> Function(NetworkIntent)? onSavePlan;

  const _AddressingTool({this.intent, this.onSavePlan});

  @override
  State<_AddressingTool> createState() => _AddressingToolState();
}

class _AddressingToolState extends State<_AddressingTool> {
  final _manual = TextEditingController(
    text: '10.0.0.0/24\n10.0.0.0/25\n192.168.1.0/24',
  );

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final intent = widget.intent;
    final interfaces = <Map<String, dynamic>>[
      if (intent != null)
        for (final a in intent.addressing)
          {'node': a.node, 'iface': a.iface, 'ipCidr': a.ipCidr},
    ];
    final duplicates = NetworkTools.duplicateAddresses(interfaces);
    final subnets = [
      for (final a in interfaces)
        if (a['ipCidr'] != null && (a['ipCidr'] as String).contains('/'))
          a['ipCidr'] as String,
    ];
    final overlaps = NetworkMath.overlappingPairs(subnets.toSet().toList());
    final reserved = [
      for (final entry in interfaces)
        if (NetworkMath.isReservedAddress(
          (entry['ipCidr'] ?? '').toString(),
          (entry['ipCidr'] ?? '').toString().split('/').first,
        ))
          '${entry['node']} ${entry['iface']} is on '
              '${(entry['ipCidr'] ?? '').toString().split('/').first}, which is '
              'the network or broadcast address of that subnet',
    ];
    final issues = intent == null
        ? const []
        : ValidatorService.validate(intent);
    final manualList = [
      for (final line in _manual.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final manualOverlaps = NetworkMath.overlappingPairs(manualList);

    return _Section(
      title: ToolkitSection.addressing.title,
      blurb: ToolkitSection.addressing.blurb,
      children: [
        if (intent == null)
          const _Result(
            title: 'No plan is open',
            body:
                'Open the make/build screen to plan a network, or use the '
                'manual check below. Every check here also runs on the '
                'current plan automatically.',
          )
        else ...[
          _Result(
            title: 'Plan under check',
            body:
                '${intent.projectName}: ${intent.nodes.length} devices, '
                '${intent.links.length} links, '
                '${intent.addressing.length} addressed interfaces, '
                'routing ${intent.routing}.',
          ),
          const SizedBox(height: AppTheme.s12),
          _PortBudgetPanel(intent: intent),
          const SizedBox(height: AppTheme.s12),
          _AddressTablePanel(intent: intent, onSavePlan: widget.onSavePlan),
          const SizedBox(height: AppTheme.s12),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: duplicates.isEmpty
                ? 'Duplicate addresses: none'
                : 'Duplicate addresses: ${duplicates.length}',
            body: duplicates.isEmpty
                ? ''
                : [
                    for (final d in duplicates)
                      '${d['address']} used by '
                          '${(d['usedBy'] as List).join(', ')}',
                  ].join('\n'),
            error: duplicates.isNotEmpty,
          ),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: overlaps.isEmpty
                ? 'Overlapping subnets: none'
                : 'Overlapping subnets: ${overlaps.length}',
            body: overlaps.isEmpty
                ? ''
                : [
                    for (final pair in overlaps) '${pair.$1}  <->  ${pair.$2}',
                  ].join('\n'),
            error: overlaps.isNotEmpty,
          ),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: reserved.isEmpty
                ? 'Reserved addresses: none misused'
                : 'Reserved addresses: ${reserved.length}',
            body: reserved.join('\n'),
            error: reserved.isNotEmpty,
          ),
          const SizedBox(height: AppTheme.s12),
          _Result(
            title: issues.isEmpty
                ? 'No issues found'
                : '${HumanLanguage.count(issues.length, 'issue')} found',
            body: [
              for (final issue in issues)
                HumanLanguage.finding(issue.severity, issue.message),
            ].join('\n'),
            error: issues.any((i) => i.severity == 'error'),
          ),
          const Divider(height: AppTheme.s32),
        ],
        LocalizedLabel(
          'Manual check',
          'فحص يدوي',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppTheme.s8),
        _Field(
          label: 'Subnets, one per line',
          controller: _manual,
          maxLines: 5,
          hint: '10.0.0.0/24',
          helper: 'Finishes with the pairs that share addresses.',
          onChanged: (_) => setState(() {}),
        ),
        _Result(
          title: manualOverlaps.isEmpty
              ? 'No overlaps in this list'
              : '${HumanLanguage.count(manualOverlaps.length, 'overlap')} found',
          body: manualOverlaps.isEmpty
              ? ''
              : [
                  for (final pair in manualOverlaps)
                    '${pair.$1} and ${pair.$2} share addresses '
                        '(${NetworkMath.coveringPrefix(pair.$1, pair.$2) ?? '?'})',
                ].join('\n'),
          error: manualOverlaps.isNotEmpty,
        ),
      ],
    );
  }
}

// --- ACL and masks ---------------------------------------------------------

class _AclTool extends StatefulWidget {
  const _AclTool();

  @override
  State<_AclTool> createState() => _AclToolState();
}

class _AclToolState extends State<_AclTool> {
  final _input = TextEditingController(text: '192.168.10.0/24');
  final _aclNumber = TextEditingController(text: '100');
  String _action = 'permit';
  String _protocol = 'tcp';
  final _port = TextEditingController(text: '80');

  @override
  void dispose() {
    _input.dispose();
    _aclNumber.dispose();
    _port.dispose();
    super.dispose();
  }

  /// Either a CIDR or a bare mask - the two things people paste.
  Map<String, String> _resolve(String raw) {
    final value = raw.trim();
    if (value.contains('/')) {
      final info = NetworkTools.subnet(value);
      if (info == null) return const {};
      return {
        'network': info.network,
        'wildcard': NetworkMath.wildcardFromPrefix(info.prefix),
        'mask': info.mask,
        'prefix': '/${info.prefix}',
        'binary': NetworkMath.binary(info.network),
      };
    }
    final prefix = NetworkMath.prefixFromMask(value);
    if (prefix == null) return const {};
    return {
      'network': '0.0.0.0',
      'wildcard': NetworkMath.wildcardFromMask(value),
      'mask': value,
      'prefix': '/$prefix',
      'binary': NetworkMath.binaryMask(prefix),
    };
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolve(_input.text);
    final port = _port.text.trim();
    final aclLine = resolved.isEmpty
        ? ''
        : 'access-list ${_aclNumber.text.trim().isEmpty ? '100' : _aclNumber.text.trim()} '
              '$_action $_protocol ${resolved['network']} ${resolved['wildcard']} '
              'any${port.isEmpty ? '' : ' eq $port'}';
    final reverseDns = NetworkMath.reverseDnsName(
      _input.text.contains('/') ? _input.text.split('/').first : _input.text,
    );
    return _Section(
      title: ToolkitSection.acl.title,
      blurb: ToolkitSection.acl.blurb,
      children: [
        _Field(
          label: 'Network (CIDR) or subnet mask',
          controller: _input,
          hint: '192.168.10.0/24  or  255.255.255.0',
          helper: 'A wildcard mask is derived either way.',
          onChanged: (_) => setState(() {}),
        ),
        if (resolved.isEmpty)
          _Result(
            title: 'Could not read that',
            body:
                'Expected 192.168.10.0/24 or a contiguous mask like '
                '255.255.255.0.',
            error: true,
          )
        else
          _Result(
            title: 'Masks',
            body:
                'network     ${resolved['network']}${resolved['prefix']}\n'
                'mask        ${resolved['mask']}\n'
                'wildcard    ${resolved['wildcard']}\n'
                'binary      ${resolved['binary']}\n'
                'reverse     $reverseDns',
          ),
        const SizedBox(height: AppTheme.s12),
        AppPanel(
          icon: Icons.shield_outlined,
          title: 'Build an ACL line',
          subtitle: 'A ready-to-paste standard ACL entry.',
          children: [
            const SizedBox(height: AppTheme.s8),
            Row(
              children: [
                Expanded(
                  child: _Field(
                    label: 'ACL number',
                    controller: _aclNumber,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _action,
                    decoration: const InputDecoration(
                      label: LocalizedLabel('Action', 'الإجراء'),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'permit',
                        child: LocalizedLabel('permit', 'سماح'),
                      ),
                      DropdownMenuItem(
                        value: 'deny',
                        child: LocalizedLabel('deny', 'منع'),
                      ),
                    ],
                    onChanged: (v) => setState(() => _action = v ?? 'permit'),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _protocol,
                    decoration: const InputDecoration(
                      label: LocalizedLabel('Protocol', 'البروتوكول'),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'ip', child: Text('ip')),
                      DropdownMenuItem(value: 'tcp', child: Text('tcp')),
                      DropdownMenuItem(value: 'udp', child: Text('udp')),
                      DropdownMenuItem(value: 'icmp', child: Text('icmp')),
                    ],
                    onChanged: (v) => setState(() => _protocol = v ?? 'ip'),
                  ),
                ),
                const SizedBox(width: AppTheme.s8),
                Expanded(
                  child: _Field(
                    label: 'Port (optional)',
                    controller: _port,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            if (aclLine.isNotEmpty)
              _Result(title: 'Standard/extended ACL entry', body: aclLine),
          ],
        ),
      ],
    );
  }
}

// --- live diagnostics ------------------------------------------------------

class _DiagnosticsTool extends StatefulWidget {
  const _DiagnosticsTool();

  @override
  State<_DiagnosticsTool> createState() => _DiagnosticsToolState();
}

class _DiagnosticsToolState extends State<_DiagnosticsTool> {
  final _host = TextEditingController(text: '1.1.1.1');
  final _url = TextEditingController(text: 'https://example.com');
  final _port = TextEditingController(text: '443');
  final _service = const DiagnosticsService();
  final _log = <({String title, String body, bool error})>[];
  bool _busy = false;

  @override
  void dispose() {
    _host.dispose();
    _url.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _run(String title, Future<String> Function() probe) async {
    setState(() => _busy = true);
    String body;
    var error = false;
    try {
      body = await probe();
    } catch (e) {
      body = e.toString();
      error = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _log.insert(0, (title: title, body: body, error: error));
    });
  }

  @override
  Widget build(BuildContext context) {
    final host = _host.text.trim();
    return _Section(
      title: ToolkitSection.diagnostics.title,
      blurb: ToolkitSection.diagnostics.blurb,
      children: [
        _Field(
          label: 'Host or address to probe',
          controller: _host,
          hint: '192.168.1.1',
          helper: 'Used by DNS, ports, ICMP and the route path.',
        ),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('DNS lookup: $host', () async {
                      final r = await _service.lookup(host);
                      return r.summary;
                    }),
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: const LocalizedLabel('DNS lookup', 'استعلام DNS'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Reverse DNS: $host', () async {
                      final r = await _service.reverseLookup(host);
                      return r.summary;
                    }),
              icon: const Icon(Icons.abc, size: 18),
              label: const LocalizedLabel('Reverse DNS', 'استعلام DNS عكسي'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Ping $host', () async {
                      final r = await _service.ping(host);
                      return '${r.summary}\n\n'
                          'Interpretation: ${r.ok
                              ? 'the address answered ICMP.'
                              : r.transmitted == 0
                              ? 'no reply was received - the host is down, filtering ICMP, or the name did not resolve.'
                              : 'the host answered but lost packets, which points at the link rather than the device.'}';
                    }),
              icon: const Icon(Icons.network_ping, size: 18),
              label: const LocalizedLabel(
                'Ping (desktop)',
                'اختبار الاتصال على الحاسوب',
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Path to $host', () async {
                      final r = await _service.traceroute(host);
                      return r.summary;
                    }),
              icon: const Icon(Icons.route_outlined, size: 18),
              label: const LocalizedLabel(
                'Traceroute (desktop)',
                'تتبّع المسار على الحاسوب',
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Common ports on $host', () async {
                      final results = await _service.scanCommonPorts(host);
                      final open = results.where((r) => r.open).toList();
                      return 'Open: ${open.isEmpty ? 'none' : open.map((r) => r.label).join(', ')}\n\n'
                          '${results.map((r) => r.summary).join('\n')}';
                    }),
              icon: const Icon(Icons.lan_outlined, size: 18),
              label: const LocalizedLabel(
                'Scan common ports',
                'فحص المنافذ الشائعة',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s16),
        Row(
          children: [
            Expanded(
              child: _Field(
                label: 'Single port',
                controller: _port,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AppTheme.s8),
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.s12),
              child: FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run('TCP $host:${_port.text.trim()}', () async {
                        final r = await _service.checkPort(
                          host,
                          int.tryParse(_port.text.trim()) ?? 0,
                        );
                        return r.summary;
                      }),
                child: const LocalizedLabel('Check port', 'فحص المنفذ'),
              ),
            ),
          ],
        ),
        _Field(
          label: 'Web address',
          controller: _url,
          hint: 'https://example.com',
          onChanged: (_) => setState(() {}),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.s16),
          child: OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _run('HTTP ${_url.text.trim()}', () async {
                    final r = await _service.checkHttp(_url.text.trim());
                    return r.summary;
                  }),
            icon: const Icon(Icons.public, size: 18),
            label: const LocalizedLabel('HTTP check', 'فحص HTTP'),
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        _ProbeLog(entries: _log, onClear: () => setState(_log.clear)),
        const SizedBox(height: AppTheme.s12),
        LocalizedLabel(
          'Every probe runs from this machine to the address you typed. Nothing is sent to a third party, and nothing is stored.',
          'تعمل الفحوص من هذا الجهاز إلى العنوان المدخل. لا تُرسل بيانات إلى طرف ثالث ولا تُخزّن.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// --- this machine ----------------------------------------------------------

class _LocalTool extends StatefulWidget {
  const _LocalTool();

  @override
  State<_LocalTool> createState() => _LocalToolState();
}

class _LocalToolState extends State<_LocalTool> {
  final _service = const DiagnosticsService();
  final _log = <({String title, String body, bool error})>[];
  bool _busy = false;

  Future<void> _run(String title, Future<String> Function() probe) async {
    setState(() => _busy = true);
    String body;
    var error = false;
    try {
      body = await probe();
    } catch (e) {
      body = e.toString();
      error = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _log.insert(0, (title: title, body: body, error: error));
    });
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: ToolkitSection.local.title,
      blurb: ToolkitSection.local.blurb,
      children: [
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Interfaces on this machine', () async {
                      final list = await _service.localInterfaces();
                      if (list.isEmpty) return 'No interfaces were readable.';
                      return list.map((i) => i.summary).join('\n\n');
                    }),
              icon: const Icon(Icons.settings_ethernet, size: 18),
              label: const LocalizedLabel('My interfaces', 'واجهاتي'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('ARP table', () async {
                      final entries = await _service.arpTable();
                      if (entries.isEmpty) {
                        return 'Nothing in the ARP table (or it is not '
                            'readable on this platform).';
                      }
                      return entries
                          .map(
                            (e) =>
                                '${e.address.padRight(16)} '
                                '${e.mac.padRight(20)} ${e.dynamic_ ? 'dynamic' : 'static'}'
                                '${e.iface.isEmpty ? '' : '  ${e.iface}'}',
                          )
                          .join('\n');
                    }),
              icon: const Icon(Icons.table_rows_outlined, size: 18),
              label: const LocalizedLabel('ARP table', 'جدول ARP'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Route table', () async {
                      final r = await _service.routeTable();
                      return r.summary;
                    }),
              icon: const Icon(Icons.alt_route, size: 18),
              label: const LocalizedLabel('Route table', 'جدول التوجيه'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run('Open connections', () async {
                      final r = await _service.activeConnections();
                      return r.summary;
                    }),
              icon: const Icon(Icons.cable_outlined, size: 18),
              label: const LocalizedLabel(
                'Open connections',
                'الاتصالات المفتوحة',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.s16),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        _ProbeLog(entries: _log, onClear: () => setState(_log.clear)),
      ],
    );
  }
}

// --- multi-vendor running-config auditor -----------------------------------

class _AuditorTool extends StatefulWidget {
  const _AuditorTool();

  @override
  State<_AuditorTool> createState() => _AuditorToolState();
}

class _AuditorToolState extends State<_AuditorTool> {
  final TextEditingController _input = TextEditingController();
  ConfigAuditReport? _report;
  AuditSeverity? _filter;
  String _error = '';

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final file = await FileDialogs.instance.pickFile(
        type: FileType.any,
        dialogTitle: 'Open configuration file (.cfg, .txt)',
      );
      if (file == null) return;
      String text;
      try {
        text = utf8.decode(await file.readBytes(), allowMalformed: true);
      } on Object {
        text = file.path != null && file.path!.isNotEmpty
            ? await File(file.path!).readAsString()
            : '';
      }
      if (!mounted) return;
      if (text.trim().isEmpty) {
        setState(() => _error = 'Selected file is empty.');
        return;
      }
      _input.text = text;
      _runAudit();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read config file: $e');
    }
  }

  void _loadSample() {
    _input.text = '''hostname Core-SW1
enable password cisco
ip http server
snmp-server community public RO
snmp-server community private RW
interface FastEthernet0/1
 switchport mode access
interface GigabitEthernet0/1
 switchport mode trunk
 switchport trunk native vlan 10
line vty 0 4
 transport input telnet
!
hostname Dist-SW2
interface GigabitEthernet0/1
 switchport mode trunk
 switchport trunk native vlan 99''';
    _runAudit();
  }

  void _runAudit() {
    final text = _input.text.trim();
    if (text.isEmpty) {
      setState(() {
        _error =
            'Paste a running configuration or load a .cfg/.txt file first.';
        _report = null;
      });
      return;
    }
    setState(() {
      _error = '';
      _filter = null;
      _report = ConfigAuditorService.audit(text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final visible = report == null
        ? const <ConfigAuditFinding>[]
        : _filter == null
        ? report.findings
        : report.findings.where((f) => f.severity == _filter).toList();
    final scheme = Theme.of(context).colorScheme;

    return _Section(
      title: ToolkitSection.auditor.title,
      blurb: ToolkitSection.auditor.blurb,
      children: [
        TextField(
          controller: _input,
          minLines: 6,
          maxLines: 12,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
          decoration: const InputDecoration(
            label: LocalizedLabel(
              'Paste one or more device running-configs',
              'الصق الإعدادات الجارية لجهاز أو أكثر',
            ),
            hint: LocalizedLabel(
              'Cisco IOS (`hostname R1`), MikroTik (`/ip service`), FortiGate (`config system`), or Junos (`set system`)',
              'Cisco IOS ‏(hostname R1) أو MikroTik ‏(/ip service) أو FortiGate ‏(config system) أو Junos ‏(set system)',
            ),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: AppTheme.s10),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            FilledButton.icon(
              onPressed: _runAudit,
              icon: const Icon(Icons.security_outlined, size: 18),
              label: const LocalizedLabel('Run audit', 'بدء التدقيق'),
            ),
            OutlinedButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: const LocalizedLabel(
                'Load .cfg / .txt',
                'تحميل ملف ‎.cfg أو ‎.txt',
              ),
            ),
            TextButton.icon(
              onPressed: _loadSample,
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const LocalizedLabel('Load sample', 'تحميل مثال'),
            ),
          ],
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: AppTheme.s10),
          Text(_error, style: TextStyle(color: AppPalette.danger(scheme))),
        ],
        if (report != null) ...[
          const SizedBox(height: AppTheme.s16),
          AppPanel(
            icon: Icons.verified_user_outlined,
            title:
                'Audit score: ${report.score}/100 (${report.devicesAudited.length} device(s))',
            subtitle: report.devicesAudited.join(', '),
            trailing: AppTag(
              label: report.score >= 85
                  ? 'good'
                  : report.score >= 60
                  ? 'fair'
                  : 'at risk',
              tone: report.score >= 85
                  ? AppTone.success
                  : report.score >= 60
                  ? AppTone.warning
                  : AppTone.danger,
            ),
            children: [
              Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s6,
                children: [
                  ChoiceChip(
                    label: LocalizedLabel.message('All ({0})', 'الكل ({0})', [
                      '${report.findings.length}',
                    ]),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  for (final sev in AuditSeverity.values)
                    ChoiceChip(
                      label: Text(
                        '${sev.name.toUpperCase()} (${report.countBySeverity(sev)})',
                      ),
                      selected: _filter == sev,
                      onSelected: (_) =>
                          setState(() => _filter = _filter == sev ? null : sev),
                    ),
                ],
              ),
              if (report.remediationScript.isNotEmpty) ...[
                const SizedBox(height: AppTheme.s10),
                OutlinedButton.icon(
                  onPressed: () => copyText(
                    context,
                    report.remediationScript,
                    message: 'Copied remediation CLI script',
                  ),
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  label: const LocalizedLabel(
                    'Copy fix script',
                    'نسخ أوامر الإصلاح',
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppTheme.s10),
          if (visible.isEmpty)
            const _Result(
              title: 'No findings in this view',
              body: 'Nothing flagged for the selected severity filter.',
            )
          else
            for (final f in visible) ...[
              Card(
                margin: const EdgeInsets.only(bottom: AppTheme.s8),
                color: AppPalette.panel(scheme),
                child: Padding(
                  padding: const EdgeInsets.all(AppTheme.s12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppTag(
                            label: f.severity.name.toUpperCase(),
                            tone:
                                f.severity == AuditSeverity.critical ||
                                    f.severity == AuditSeverity.high
                                ? AppTone.danger
                                : f.severity == AuditSeverity.medium
                                ? AppTone.warning
                                : AppTone.info,
                          ),
                          const SizedBox(width: AppTheme.s8),
                          Expanded(
                            child: Text(
                              '${f.device}: ${f.title}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.s6),
                      Text(f.explanation),
                      if (f.evidence.isNotEmpty) ...[
                        const SizedBox(height: AppTheme.s6),
                        LocalizedLabel.message(
                          'Evidence: {0}',
                          'الدليل — {0}',
                          ['${f.evidence}'],
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: AppPalette.mutedText(scheme),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
        ],
      ],
    );
  }
}

// --- exporters -------------------------------------------------------------

class _ExporterTool extends StatelessWidget {
  final NetworkIntent? intent;

  const _ExporterTool({this.intent});

  @override
  Widget build(BuildContext context) {
    final plan = intent;
    return _Section(
      title: ToolkitSection.exporters.title,
      blurb: ToolkitSection.exporters.blurb,
      children: [
        if (plan == null)
          const _Result(
            title: 'No plan is open',
            body:
                'Plan a network first - the exporters render the plan that '
                'is currently open, so what you copy is what was reviewed.',
          )
        else
          AppPanel(
            icon: Icons.account_tree_outlined,
            title: 'Current plan: ${plan.projectName}',
            subtitle:
                '${plan.nodes.length} devices, '
                '${plan.links.length} links, '
                '${plan.addressing.length} interfaces, routing ${plan.routing}',
          ),
        if (plan != null) ...[
          const SizedBox(height: AppTheme.s12),
          _ExportTile(
            title: 'Cisco IOS configuration',
            description:
                'Hostname, interfaces, routing, security and lines '
                'for every device.',
            icon: Icons.terminal,
            render: () {
              final rendered = CiscoAdapter.render(plan);
              return rendered.entries
                  .map((e) => '! ===== ${e.key} =====\n${e.value}')
                  .join('\n\n');
            },
          ),
          _ExportTile(
            title: 'Packet Tracer CLI',
            description: 'The same plan shaped for Packet Tracer devices.',
            icon: Icons.router_outlined,
            render: () {
              final rendered = PacketTracerAdapter.deviceConfigs(plan);
              return rendered.entries
                  .map((e) => '! ===== ${e.key} =====\n${e.value}')
                  .join('\n\n');
            },
          ),
          _ExportTile(
            title: 'GNS3 project JSON',
            description: 'Nodes, templates and links, ready to import.',
            icon: Icons.hub_outlined,
            render: () => Gns3Adapter.exportJson(plan),
          ),
          _ExportTile(
            title: 'Terraform (AWS VPC)',
            description:
                'A minimal AWS VPC example; device topology and network policies require additional cloud resources.',
            icon: Icons.cloud_outlined,
            render: () => TerraformAdapter.renderAwsVpc(plan),
          ),
          _ExportTile(
            title: 'Plan JSON',
            description:
                'The whole intent, for a ticket, an archive or a diff.',
            icon: Icons.data_object,
            // includeSecrets is off: this text is meant to be pasted into a
            // ticket, and a ticket is not a place for credentials.
            render: () => const JsonEncoder.withIndent(
              '  ',
            ).convert(plan.toJson(includeSecrets: false)),
          ),
          _ExportTile(
            title: 'Engineering HLD / LLD (Markdown)',
            description:
                'Architecture summary, device inventory, IPAM table, cabling schedule, and Mermaid diagram.',
            icon: Icons.article_outlined,
            render: () =>
                EngineeringDocExportService.fromPlan(plan).hldLldMarkdown,
          ),
          _ExportTile(
            title: 'IPAM & VLAN table (CSV)',
            description:
                'Spreadsheet-ready device interface addressing and masks.',
            icon: Icons.table_chart_outlined,
            render: () => EngineeringDocExportService.fromPlan(plan).ipamCsv,
          ),
          _ExportTile(
            title: 'Cabling schedule (CSV)',
            description: 'Port-to-port link matrix with cable media types.',
            icon: Icons.cable_outlined,
            render: () => EngineeringDocExportService.fromPlan(plan).cablingCsv,
          ),
          _ExportTile(
            title: 'Topology diagram (SVG)',
            description:
                'Standalone labeled vector topology diagram for reports.',
            icon: Icons.account_tree_outlined,
            render: () => EngineeringDocExportService.fromPlan(plan).svgDiagram,
          ),
          _ExportTile(
            title: 'Engineering report (HTML)',
            description:
                'One printable file: topology, inventory, IPAM and cabling tables. Opens in any browser, works offline.',
            icon: Icons.print_outlined,
            render: () => EngineeringDocExportService.fromPlan(plan).htmlReport,
          ),
        ],
      ],
    );
  }
}

class _ExportTile extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final String Function() render;

  const _ExportTile({
    required this.title,
    required this.description,
    required this.icon,
    required this.render,
  });

  @override
  Widget build(BuildContext context) {
    // A Card, not a bare row: the exporters are a list of peer panels, and
    // AppRowTile alone read as loose text. The card keeps them looking like
    // one family of things you can pick from.
    return Card(
      color: AppPalette.panel(Theme.of(context).colorScheme),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.rLg),
        side: BorderSide(
          color: AppPalette.hairline(Theme.of(context).colorScheme),
        ),
      ),
      margin: const EdgeInsets.only(bottom: AppTheme.s10),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.s12,
          vertical: AppTheme.s8,
        ),
        child: Row(
          children: [
            AppIconBubble(icon: icon, size: 32),
            const SizedBox(width: AppTheme.s10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    uiCopy(context, title),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    uiCopy(context, description),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.s10),
            FilledButton.icon(
              onPressed: () {
                String text;
                try {
                  text = render();
                } catch (e) {
                  text = 'Could not render this export: $e';
                }
                showArtifactDialog(
                  context,
                  title: title,
                  subtitle: description,
                  text: text,
                );
              },
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const LocalizedLabel('Generate', 'إنشاء'),
            ),
          ],
        ),
      ),
    );
  }
}

// --- project address table --------------------------------------------------

/// The plan's addresses in one editable table: device, interface, IPv4,
/// IPv6 and the VLAN a dot1Q sub-interface carries. Filter as you type,
/// export the filtered rows as CSV, and edit an address in place - the edit
/// goes through the host's plan-save path when one is wired, so history
/// sees a versioned plan change and the validator re-runs on it.
class _AddressTablePanel extends StatefulWidget {
  final NetworkIntent intent;
  final FutureOr<void> Function(NetworkIntent)? onSavePlan;

  const _AddressTablePanel({required this.intent, this.onSavePlan});

  @override
  State<_AddressTablePanel> createState() => _AddressTablePanelState();
}

class _AddressTablePanelState extends State<_AddressTablePanel> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = AddressTable.rows(widget.intent);
    final rows = AddressTable.filter(all, _query);
    return Container(
      padding: const EdgeInsets.all(AppTheme.s12),
      decoration: BoxDecoration(
        color: AppPalette.panelAlt(theme.colorScheme),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hint: LocalizedLabel(
                      'Filter: device, interface, address, VLAN',
                      'تصفية حسب الجهاز أو الواجهة أو العنوان أو VLAN',
                    ),
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: AppTheme.s8),
              OutlinedButton.icon(
                onPressed: rows.isEmpty
                    ? null
                    : () async {
                        final csv = AddressTable.toCsv(rows);
                        await Clipboard.setData(ClipboardData(text: csv));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${HumanLanguage.count(rows.length, 'row')} copied as CSV - paste '
                              'into any spreadsheet.',
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.table_view, size: 17),
                label: const LocalizedLabel('Copy CSV', 'نسخ CSV'),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.s8),
          if (all.isEmpty)
            LocalizedLabel(
              'No addresses in this plan yet. Address the devices in the brief ("PCs in 192.168.1.0/24 with gateway .1") and the table fills.',
              'لا توجد عناوين في المخطط بعد. اذكر في الوصف مثلًا «أجهزة ضمن ‎192.168.1.0/24 والبوابة ‎.1» لتعبئة الجدول.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else if (rows.isEmpty)
            LocalizedLabel.message(
              'Nothing matches "{0}".',
              'لا توجد نتائج مطابقة لـ«{0}».',
              ['$_query'],
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: AppTheme.s16,
                headingRowHeight: 34,
                dataRowMinHeight: 34,
                dataRowMaxHeight: 40,
                columns: const [
                  DataColumn(label: LocalizedLabel('Device', 'الجهاز')),
                  DataColumn(label: LocalizedLabel('Interface', 'الواجهة')),
                  DataColumn(label: Text('IPv4')),
                  DataColumn(label: Text('IPv6')),
                  DataColumn(label: Text('VLAN')),
                ],
                rows: [
                  for (final row in rows)
                    DataRow(
                      onSelectChanged: widget.onSavePlan == null
                          ? null
                          : (_) => _edit(row),
                      cells: [
                        DataCell(Text(row.device)),
                        DataCell(Text(row.iface)),
                        DataCell(Text(row.ipv4)),
                        DataCell(
                          Text(
                            row.ipv6.isEmpty ? '-' : row.ipv6,
                            style: TextStyle(
                              color: row.ipv6.isEmpty
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            row.vlan.isEmpty ? '-' : row.vlan,
                            style: TextStyle(
                              color: row.vlan.isEmpty
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          if (all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppTheme.s8),
              child: Text(
                widget.onSavePlan == null
                    ? 'Open the toolkit from a project to save address edits.'
                    : 'Tap a row to edit its addresses - the change is saved '
                          'as a new plan version and re-validated.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(AddressRow row) async {
    final v4 = TextEditingController(text: row.ipv4);
    final v6 = TextEditingController(text: row.ipv6);
    String? v4Error;
    String? v6Error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('${row.device} ${row.iface}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: v4,
                decoration: InputDecoration(
                  label: LocalizedLabel(
                    'IPv4 address/prefix',
                    'عنوان IPv4 والبادئة',
                  ),
                  errorText: v4Error,
                  hintText: '192.168.1.10/24',
                ),
                onChanged: (_) => setDialogState(() => v4Error = null),
              ),
              const SizedBox(height: AppTheme.s8),
              TextField(
                controller: v6,
                decoration: InputDecoration(
                  label: LocalizedLabel(
                    'IPv6 address/prefix (optional)',
                    'عنوان IPv6 والبادئة (اختياري)',
                  ),
                  errorText: v6Error,
                  hintText: '2001:db8:1::10/64',
                ),
                onChanged: (_) => setDialogState(() => v6Error = null),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const LocalizedLabel('Cancel', 'إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final v4Bad = AddressTable.validateAddress(
                  v4.text,
                  isV6: false,
                );
                final v6Bad = AddressTable.validateAddress(v6.text, isV6: true);
                setDialogState(() {
                  v4Error = v4Bad;
                  v6Error = v6Bad;
                });
                if (v4Bad != null || v6Bad != null) return;
                Navigator.of(dialogContext).pop(true);
              },
              child: const LocalizedLabel('Apply', 'تطبيق'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final updated = AddressTable.applyEdit(
      widget.intent,
      row.device,
      row.iface,
      ipv4: v4.text,
      ipv6: v6.text,
    );
    if (updated == null) return;
    // The host must persist the edit before the displayed plan changes, so
    // history, validation and the build gate all see the same saved plan.
    try {
      await widget.onSavePlan?.call(updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'The address change could not be saved.',
              'تعذر حفظ تغيير العنوان.',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.onSavePlan == null
              ? '${row.device} ${row.iface} updated on the open plan.'
              : '${row.device} ${row.iface} updated and saved as a new plan '
                    'version.',
        ),
      ),
    );
  }
}
