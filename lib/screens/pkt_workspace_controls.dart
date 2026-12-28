import 'package:flutter/material.dart';

import '../services/labs/lab_evidence.dart';
import '../services/network_tools.dart';
import '../services/network_math.dart';

typedef PktHostSettings = ({bool dhcp, String ip, String mask, String gateway});
typedef PktSwitchportSettings = ({bool enabled, String mode, Set<int> vlans});

Future<String?> showPktPortPicker(
  BuildContext context,
  String device,
  List<String> ports,
) {
  // Port lists reaching this sheet come from evidence that spells the same
  // port several ways (FastEthernet0/1 in a link, Fa0/1 in a config), so
  // collapse canonical duplicates before offering anything.
  final uniquePorts = <String>[];
  final seen = <String>{};
  for (final port in ports) {
    final trimmed = port.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(canonicalInterface(trimmed))) uniquePorts.add(trimmed);
  }
  var query = '';
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: FractionallySizedBox(
          heightFactor: 0.72,
          child: StatefulBuilder(
            builder: (context, update) {
              final matches = uniquePorts.where((port) {
                if (query.isEmpty) return true;
                // Match the typed text and its canonical form, so an
                // abbreviated query such as fa0/1 still finds
                // FastEthernet0/1 (and gig0/0 finds GigabitEthernet0/0).
                return port.toLowerCase().contains(query) ||
                    canonicalInterface(
                      port,
                    ).contains(canonicalInterface(query));
              }).toList();
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: ListTile(
                      title: Text('Choose a port on $device'),
                      trailing: CloseButton(
                        onPressed: () => Navigator.pop(sheet),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'Find an Ethernet port',
                        ),
                        autocorrect: false,
                        onChanged: (value) =>
                            update(() => query = value.trim().toLowerCase()),
                      ),
                    ),
                  ),
                  if (matches.isEmpty)
                    const SliverToBoxAdapter(
                      child: ListTile(title: Text('No matching ports')),
                    )
                  else
                    SliverList.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) => ListTile(
                        leading: const Icon(Icons.settings_ethernet),
                        title: Text(matches[index]),
                        onTap: () => Navigator.pop(sheet, matches[index]),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

Future<PktHostSettings?> showPktHostSettings(
  BuildContext context,
  LabDevice host,
  String port,
) {
  final saved = host.savedPort(port);
  var dhcp = saved?['dhcp'] == true;
  var ip = '${saved?['ip'] ?? ''}'.trim();
  var mask = '${saved?['mask'] ?? ''}'.trim();
  var gateway = '${saved?['gateway'] ?? ''}'.trim();
  final form = GlobalKey<FormState>();
  return showDialog<PktHostSettings>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text('${host.name} IPv4 settings'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Obtain address using DHCP'),
                value: dhcp,
                onChanged: (value) => update(() => dhcp = value),
              ),
              if (!dhcp) ...[
                _ipv4Field(
                  'IP address',
                  ip,
                  (value) => ip = value,
                  (value) =>
                      NetworkTools.ipToInt(value) != null &&
                      NetworkTools.ipToInt(value) != 0,
                ),
                _ipv4Field(
                  'Subnet mask',
                  mask,
                  (value) => mask = value,
                  (value) => NetworkMath.prefixFromMask(value) != null,
                ),
                _ipv4Field(
                  'Default gateway',
                  gateway,
                  (value) => gateway = value,
                  (value) =>
                      value.isEmpty || NetworkTools.ipToInt(value) != null,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialog, (
                dhcp: dhcp,
                ip: ip,
                mask: mask,
                gateway: gateway,
              ));
            },
            child: const Text('Apply IPv4 settings'),
          ),
        ],
      ),
    ),
  );
}

Widget _ipv4Field(
  String label,
  String initial,
  ValueChanged<String> onChanged,
  bool Function(String) valid,
) => TextFormField(
  key: ValueKey(label),
  initialValue: initial,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  textDirection: TextDirection.ltr,
  decoration: InputDecoration(labelText: label),
  onChanged: (value) => onChanged(value.trim()),
  validator: (value) =>
      valid(value?.trim() ?? '') ? null : 'Enter a valid $label.',
);

Future<PktSwitchportSettings?> showPktSwitchportSettings(
  BuildContext context,
  LabDevice device,
  LabInterface port,
) {
  var enabled = !port.isShutdown;
  var mode = port.isTrunk
      ? 'trunk'
      : port.isAccessMode
      ? 'access'
      : '';
  var access = '${port.accessVlan ?? 1}';
  final allowed = port.trunkAllowed?.toList()?..sort();
  var trunk = allowed?.join(', ') ?? '';
  final form = GlobalKey<FormState>();
  String describe(String selection, bool up, int? vlan, Iterable<int>? list) {
    final ids = list?.toList()?..sort();
    final state = up ? 'enabled' : 'shutdown';
    if (selection == 'access') return '$state · access VLAN ${vlan ?? 1}';
    if (selection == 'trunk') {
      return '$state · trunk · ${ids == null || ids.isEmpty ? 'all VLANs' : ids.join(', ')}';
    }
    return '$state · mode unchanged';
  }

  final before = describe(mode, enabled, port.accessVlan, allowed);

  String preview() {
    final current = switch (mode) {
      'access' => _parseVlans(access, blankOkay: false),
      'trunk' => _parseVlans(trunk, blankOkay: true, allowRanges: true),
      _ => <int>{},
    };
    if (current == null || (mode == 'access' && current.length != 1)) {
      return 'Enter valid VLAN IDs before applying.';
    }
    return describe(mode, enabled, current.firstOrNull, current);
  }

  return showDialog<PktSwitchportSettings>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text('${device.name} ${port.name}'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Interface enabled'),
                value: enabled,
                onChanged: (value) => update(() => enabled = value),
              ),
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: 'Switchport mode'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('Keep current mode')),
                  DropdownMenuItem(value: 'access', child: Text('Access')),
                  DropdownMenuItem(value: 'trunk', child: Text('Trunk')),
                ],
                onChanged: (value) => update(() => mode = value ?? ''),
              ),
              if (mode.isNotEmpty)
                TextFormField(
                  key: ValueKey(mode),
                  initialValue: mode == 'access' ? access : trunk,
                  keyboardType: mode == 'access'
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: mode == 'access'
                        ? 'Access VLAN'
                        : 'Allowed VLANs',
                    helperText: mode == 'trunk'
                        ? 'Use numbers or ranges (e.g. 10, 20-23). Blank allows all.'
                        : null,
                  ),
                  onChanged: (value) {
                    if (mode == 'access') {
                      access = value;
                    } else {
                      trunk = value;
                    }
                  },
                  validator: (value) =>
                      _parseVlans(
                            value ?? '',
                            blankOkay: mode == 'trunk',
                            allowRanges: mode == 'trunk',
                          ) ==
                          null
                      ? 'Use VLAN numbers from 1 to 4094.'
                      : null,
                ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exact change to this port'),
                subtitle: Text('Saved: $before\nStaged: ${preview()}'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final vlans = switch (mode) {
                'access' => _parseVlans(access, blankOkay: false),
                'trunk' => _parseVlans(
                  trunk,
                  blankOkay: true,
                  allowRanges: true,
                ),
                _ => <int>{},
              };
              if (vlans == null || (mode == 'access' && vlans.length != 1)) {
                return;
              }
              Navigator.pop(dialog, (
                enabled: enabled,
                mode: mode,
                vlans: vlans,
              ));
            },
            child: const Text('Apply port settings'),
          ),
        ],
      ),
    ),
  );
}

Set<int>? _parseVlans(
  String text, {
  required bool blankOkay,
  bool allowRanges = false,
}) {
  if (text.trim().isEmpty) return blankOkay ? <int>{} : null;
  final vlans = <int>{};
  for (final word in text.split(',')) {
    final parts = word.trim().split('-');
    if (parts.length > (allowRanges ? 2 : 1)) return null;
    final start = int.tryParse(parts.first.trim());
    final end = int.tryParse(parts.last.trim());
    if (start == null ||
        end == null ||
        start < 1 ||
        end > 4094 ||
        end < start) {
      return null;
    }
    for (var id = start; id <= end; id++) {
      vlans.add(id);
    }
  }
  return vlans;
}
