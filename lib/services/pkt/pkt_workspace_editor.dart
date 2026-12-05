import 'dart:io';
import 'dart:ui' show Offset;

import '../labs/lab_evidence.dart';
import '../labs/lab_submission_service.dart';
import '../network_math.dart';
import '../network_tools.dart';
import '../packet_tracer/catalog.dart';
import 'on_device_pkt_fixer.dart';
import 'pkt_layout_editor.dart';

typedef PktCableEnd = ({String device, String port});
typedef _LinkKey = (String, String, String, String);

/// Applies viewer edits to a disposable copy of one inspected revision.
class PktWorkspaceEditor {
  const PktWorkspaceEditor._();

  static bool supportsTopologyEdits(LabEvidence evidence) =>
      evidence.inventoryComplete &&
      evidence.devices.every((device) => device.name.trim().isNotEmpty) &&
      evidence.devices.map((d) => d.name.toLowerCase()).toSet().length ==
          evidence.devices.length;

  static const _ethernetFamilies = {
    'ethernet',
    'fastethernet',
    'gigabitethernet',
  };

  static Map<String, String> ethernetPorts(LabDevice device) {
    final names = <String, String>{};
    final model = PacketTracerCatalog.instance.device(device.model);
    for (final family in _ethernetFamilies) {
      final rows = device.ports
          .where((row) => row['family'] == family)
          .toList();
      if (rows.isEmpty) continue;
      final observed = <String, String>{
        for (final row in rows)
          if ('${row['name'] ?? ''}'.trim().isNotEmpty &&
              !'${row['name']}'.contains('.'))
            canonicalInterface('${row['name']}'): '${row['name']}',
      };
      names.addAll(observed);
      if (observed.length == rows.length || model == null) continue;
      // Some switch saves omit PORT names. Use a catalog layout only when a
      // single fixed hardware layout accounts for every recorded slot.
      final matching = model.variants.where((variant) {
        final modeled = variant.ports
            .where((port) => port.family == family)
            .toList();
        return variant.modules.isEmpty &&
            modeled.length == rows.length &&
            modeled.every((port) => !port.inferred) &&
            observed.keys.every(
              (name) =>
                  modeled.any((port) => canonicalInterface(port.name) == name),
            );
      }).toList();
      if (matching.length == 1) {
        for (final port in matching.single.ports.where(
          (port) => port.family == family,
        )) {
          names.putIfAbsent(canonicalInterface(port.name), () => port.name);
        }
      }
    }
    if (device.isSwitch) {
      // The file can explicitly identify an Ethernet interface in IOS even
      // where multiple unnamed hardware slots make their XML map ambiguous.
      for (final iface in device.parsed.interfaces.values) {
        final name = iface.name.toLowerCase();
        if (!name.contains('.') && _ethernetFamilies.any(name.startsWith)) {
          names.putIfAbsent(canonicalInterface(iface.name), () => iface.name);
        }
      }
    }
    return names;
  }

  static List<String> freePorts(
    LabEvidence evidence,
    String device, {
    LabLink? replacing,
  }) {
    final record = evidence.device(device);
    if (record == null) return const [];
    final ports = ethernetPorts(record);
    for (final link in evidence.links) {
      if (identical(link, replacing)) continue;
      if (link.a == device) ports.remove(canonicalInterface(link.aIf));
      if (link.b == device) ports.remove(canonicalInterface(link.bIf));
    }
    return ports.values.toList();
  }

  static bool canEditCable(LabEvidence evidence, LabLink link) =>
      supportsTopologyEdits(evidence) &&
      _isEthernetEnd(evidence, (device: link.a, port: link.aIf)) &&
      _isEthernetEnd(evidence, (device: link.b, port: link.bIf)) &&
      evidence.links.where((item) => _linkKey(item) == _linkKey(link)).length ==
          1;

  static Future<LabFileInspection> editCable(
    LabFileInspection source, {
    LabLink? replacing,
    PktCableEnd? from,
    PktCableEnd? to,
  }) async {
    final evidence = source.evidence;
    if (!supportsTopologyEdits(evidence) ||
        (replacing == null && from == null) ||
        ((from == null) != (to == null))) {
      throw const LabSubmitError(
        'This cable edit needs a complete saved topology.',
      );
    }
    if (replacing != null && !canEditCable(evidence, replacing)) {
      throw const LabSubmitError(
        'The original cable could not be identified exactly.',
      );
    }
    if (from != null && to != null) {
      for (final end in [from, to]) {
        if (!freePorts(evidence, end.device, replacing: replacing).any(
          (port) => canonicalInterface(port) == canonicalInterface(end.port),
        )) {
          throw LabSubmitError('${end.device} ${end.port} is unavailable.');
        }
      }
      if (from.device == to.device) {
        throw const LabSubmitError('Choose two different devices.');
      }
    }
    final expected = evidence.links.map(_linkKey).toList();
    if (replacing != null) expected.remove(_linkKey(replacing));
    if (from != null && to != null) expected.add(_endsKey(from, to));
    final edited = await _apply(source, [
      if (replacing != null)
        _cableOp(
          'remove_link',
          (device: replacing.a, port: replacing.aIf),
          (device: replacing.b, port: replacing.bIf),
        ),
      if (from != null && to != null) _cableOp('add_link', from, to),
    ]);
    if (!_sameLinks(expected, edited.evidence.links)) {
      throw const LabSubmitError(
        'The edited file did not read back with the selected cable endpoints.',
      );
    }
    return edited;
  }

  static Future<LabFileInspection> editHost(
    LabFileInspection source,
    String device, {
    required bool dhcp,
    String ip = '',
    String mask = '',
    String gateway = '',
  }) async {
    final host = source.evidence.device(device);
    if (host == null || host.kind != 'pc' || ethernetPorts(host).length != 1) {
      throw const LabSubmitError(
        'IPv4 editing requires a PC with one recognized Ethernet port.',
      );
    }
    if (!dhcp &&
        (NetworkTools.ipToInt(ip) == null ||
            NetworkTools.ipToInt(ip) == 0 ||
            NetworkMath.prefixFromMask(mask) == null ||
            (gateway.isNotEmpty && NetworkTools.ipToInt(gateway) == null))) {
      throw const LabSubmitError(
        'Enter a valid IPv4 address, subnet mask and optional gateway.',
      );
    }
    final edited = await _apply(source, [
      {
        'device': device,
        'host_port': {
          'mode': dhcp ? 'dhcp' : 'static',
          if (!dhcp) ...{
            'ip': ip,
            'mask': mask,
            'gateway': gateway.isEmpty ? '0.0.0.0' : gateway,
          },
        },
      },
    ]);
    final after = edited.evidence
        .device(device)
        ?.savedPort(ethernetPorts(host).values.single);
    if (after == null ||
        after['dhcp'] != dhcp ||
        (!dhcp &&
            (after['ip'] != ip ||
                after['mask'] != mask ||
                (gateway.isNotEmpty && after['gateway'] != gateway) ||
                (gateway.isEmpty &&
                    ![null, '', '0.0.0.0'].contains(after['gateway']))))) {
      throw const LabSubmitError(
        'The selected IPv4 settings could not be confirmed in the edited file.',
      );
    }
    return edited;
  }

  static Future<LabFileInspection> editSwitchPort(
    LabFileInspection source,
    String device,
    String port, {
    required bool enabled,
    required String mode,
    required Set<int> vlans,
  }) async {
    final record = source.evidence.device(device);
    if (record == null ||
        !record.isSwitch ||
        !ethernetPorts(record).containsKey(canonicalInterface(port)) ||
        !const {'', 'access', 'trunk'}.contains(mode) ||
        (mode == 'access' && vlans.length != 1) ||
        vlans.any((id) => id < 1 || id > 4094)) {
      throw const LabSubmitError(
        'Choose a saved Ethernet switchport and valid VLANs (1–4094).',
      );
    }
    final sorted = vlans.toList()..sort();
    final edited = await _apply(source, [
      {
        'device': device,
        'fix_cli': [
          if (mode == 'access' &&
              sorted.single != 1 &&
              !record.definesVlan(sorted.single)) ...[
            'vlan ${sorted.single}',
            'exit',
          ],
          'interface $port',
          if (mode.isNotEmpty) 'switchport mode $mode',
          if (mode == 'access') 'switchport access vlan ${sorted.single}',
          if (mode == 'trunk') 'no switchport trunk allowed vlan',
          if (mode == 'trunk')
            'switchport trunk allowed vlan ${sorted.isEmpty ? 'all' : sorted.join(',')}',
          enabled ? 'no shutdown' : 'shutdown',
        ],
      },
    ]);
    final after = edited.evidence.device(device)?.portFor(port);
    final allowed = after?.trunkAllowed;
    if (after == null ||
        after.isShutdown == enabled ||
        (mode == 'access' &&
            (!after.isAccessMode || after.accessVlan != vlans.single)) ||
        (mode == 'trunk' &&
            (!after.isTrunk ||
                (vlans.isEmpty
                    ? allowed != null
                    : allowed == null ||
                          allowed.length != vlans.length ||
                          !allowed.containsAll(vlans))))) {
      throw const LabSubmitError(
        'The selected switchport settings could not be confirmed in the edited file.',
      );
    }
    return edited;
  }

  static Future<LabFileInspection> placeDevice(
    LabFileInspection source,
    String role,
    Offset position,
  ) async {
    final existing = source.evidence.devices;
    if (!supportsTopologyEdits(source.evidence) ||
        !const {'pc', 'switch', 'router'}.contains(role) ||
        !existing.any((device) => device.kind == role)) {
      throw const LabSubmitError(
        'This save needs a matching device model to place that device.',
      );
    }
    final names = existing.map((device) => device.name.toLowerCase()).toSet();
    final prefix = switch (role) {
      'pc' => 'PC',
      'switch' => 'Switch',
      _ => 'Router',
    };
    var index = 1;
    while (names.contains('$prefix$index'.toLowerCase())) {
      index++;
    }
    final name = '$prefix$index';
    final edited = await _apply(source, [
      {
        'structural': {
          'action': 'add_device',
          'role': role,
          'name': name,
          'blankConfig': true,
        },
      },
    ]);
    if (edited.evidence.devices.length != existing.length + 1 ||
        edited.evidence.device(name)?.kind != role) {
      throw const LabSubmitError(
        'The newly placed device could not be confirmed.',
      );
    }
    final bytes = await PktLayoutEditor.moveDevices(edited.bytes, {
      name: position,
    });
    return LabSubmissionService.inspectBytes(bytes, source.name);
  }

  static Future<LabFileInspection> _apply(
    LabFileInspection source,
    List<Map<String, dynamic>> fixes,
  ) async {
    if (!supportsTopologyEdits(source.evidence)) {
      throw const LabSubmitError(
        'This file has incomplete or ambiguous saved device records.',
      );
    }
    final work = await Directory.systemTemp.createTemp('netbuilder-worksheet-');
    try {
      final input = await File(
        '${work.path}/original.pkt',
      ).writeAsBytes(source.bytes);
      final result = await OnDevicePktFixer.applyFixesInBackground(
        sourcePath: input.path,
        fixes: fixes,
        outDir: work,
      );
      final bytes = await File(result['path'] as String).readAsBytes();
      final inspected = await LabSubmissionService.inspectBytes(
        bytes,
        source.name,
      );
      if (!supportsTopologyEdits(inspected.evidence)) {
        throw const LabSubmitError(
          'The edited copy did not pass the inventory check.',
        );
      }
      return inspected;
    } finally {
      await work.delete(recursive: true);
    }
  }

  static bool _isEthernetEnd(LabEvidence evidence, PktCableEnd end) {
    final device = evidence.device(end.device);
    return device != null &&
        ethernetPorts(device).containsKey(canonicalInterface(end.port));
  }

  static Map<String, dynamic> _cableOp(
    String action,
    PktCableEnd from,
    PktCableEnd to,
  ) => {
    'structural': {
      'action': action,
      'from': from.device,
      'fromPort': from.port,
      'to': to.device,
      'toPort': to.port,
      'cable': 'ethernet',
    },
  };

  static _LinkKey _endsKey(PktCableEnd a, PktCableEnd b) {
    final portA = canonicalInterface(a.port);
    final portB = canonicalInterface(b.port);
    return a.device.compareTo(b.device) <= 0
        ? (a.device, portA, b.device, portB)
        : (b.device, portB, a.device, portA);
  }

  static _LinkKey _linkKey(LabLink link) => _endsKey(
    (device: link.a, port: link.aIf),
    (device: link.b, port: link.bIf),
  );

  static bool _sameLinks(List<_LinkKey> expected, List<LabLink> actual) {
    if (expected.length != actual.length) return false;
    final counts = <_LinkKey, int>{};
    for (final link in expected) {
      counts.update(link, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final link in actual) {
      final key = _linkKey(link);
      final count = counts[key] ?? 0;
      if (count == 0) return false;
      counts[key] = count - 1;
    }
    return true;
  }
}
