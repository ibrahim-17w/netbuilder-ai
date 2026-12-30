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
      // Packet Tracer saves omit the port name from `<PORT>` elements (0 of
      // them carry one, and injecting a `<NAME>` makes PT reject the file),
      // so an uncabled device - exactly what placeDevice creates - has a
      // recorded Ethernet row with no name at all. A cabled sibling gets its
      // name backfilled from its link; an uncabled one must be named from
      // its hardware layout. Use a catalog layout only when every variant
      // that accounts for every recorded slot agrees on the same names.
      // Installed modules do not disqualify a variant: PC-PT's only Ethernet
      // port arrives on the PT-HOST-NM-1CFE module, and many routers and
      // switches differ only in serial/power modules while keeping one
      // Ethernet layout. Uniqueness is therefore required of the name set,
      // not of the variant.
      final matching = model.variants.where((variant) {
        final modeled = variant.ports
            .where((port) => port.family == family)
            .toList();
        return modeled.length == rows.length &&
            modeled.every((port) => !port.inferred) &&
            observed.keys.every(
              (name) =>
                  modeled.any((port) => canonicalInterface(port.name) == name),
            );
      }).toList();
      if (matching.isEmpty) continue;
      final firstModeled = matching.first.ports
          .where((port) => port.family == family)
          .toList();
      final firstNames = {
        for (final port in firstModeled) canonicalInterface(port.name),
      };
      final unanimous = matching.every((variant) {
        final modeled = variant.ports
            .where((port) => port.family == family)
            .toList();
        final variantNames = {
          for (final port in modeled) canonicalInterface(port.name),
        };
        return variantNames.length == firstNames.length &&
            variantNames.every(firstNames.contains);
      });
      if (!unanimous) continue;
      for (final port in firstModeled) {
        names.putIfAbsent(canonicalInterface(port.name), () => port.name);
      }
    }
    // The file can explicitly identify an Ethernet interface in IOS even
    // where multiple unnamed hardware slots make their XML map ambiguous.
    // That evidence belongs to switches and routers alike, so name a port
    // from the device's own saved config provided its family has a saved
    // hardware row. (Devices with no saved rows at all keep the previous
    // switch behaviour.)
    final familiesWithRows = {
      for (final row in device.ports)
        if (_ethernetFamilies.contains(row['family'])) '${row['family']}',
    };
    for (final iface in device.parsed.interfaces.values) {
      final name = iface.name.trim();
      final family = _ethernetFamilyOf(name);
      if (family == null || name.contains('.')) continue;
      if (device.ports.isNotEmpty && !familiesWithRows.contains(family)) {
        continue;
      }
      names.putIfAbsent(canonicalInterface(name), () => name);
    }
    // Last resort for a host: Packet Tracer's copper host module is the one
    // Ethernet port these end devices ever expose, and the link writer
    // already falls back to FastEthernet0 for a PC/laptop/server with no
    // discovered port. Offer that name only when the device has exactly one
    // Ethernet row and no name could be proved for it any other way.
    if (names.isEmpty && device.isHost) {
      final ethernetRows = [
        for (final row in device.ports)
          if (_ethernetFamilies.contains(row['family'])) row,
      ];
      if (ethernetRows.length == 1) {
        final fallback = switch ('${ethernetRows.single['family']}') {
          'gigabitethernet' => 'GigabitEthernet0',
          'ethernet' => 'Ethernet0',
          _ => 'FastEthernet0',
        };
        names[canonicalInterface(fallback)] = fallback;
      }
    }
    return names;
  }

  static Map<String, dynamic>? _onlyEthernetRow(LabDevice? device) {
    if (device == null) return null;
    final rows = [
      for (final row in device.ports)
        if (_ethernetFamilies.contains(row['family'])) row,
    ];
    return rows.length == 1 ? rows.single : null;
  }

  static String? _ethernetFamilyOf(String name) {
    final normalized = ptPortName(name.trim());
    for (final family in _ethernetFamilies) {
      if (normalized.startsWith(family)) return family;
    }
    return null;
  }

  /// Names a wholly unnamed Ethernet family of [record] from devices in the
  /// same evidence that share its model.
  ///
  /// placeDevice clones an existing device block verbatim, so a donor that
  /// is cabled (and so backfilled with its real port names) proves the
  /// clone's layout too, even for a model the catalog does not know.
  /// Adoption is per family, requires the sibling's proved name count to
  /// account for every recorded row, and only happens when no name is known
  /// yet for that family and every matching sibling agrees on the set.
  static void _adoptSiblingPorts(
    LabEvidence evidence,
    LabDevice record,
    Map<String, String> ports,
  ) {
    if (ptIdentity(record.model).isEmpty) return;
    for (final family in _ethernetFamilies) {
      final rowCount = record.ports
          .where((row) => row['family'] == family)
          .length;
      if (rowCount == 0) continue;
      if (ports.values.any((name) => _ethernetFamilyOf(name) == family)) {
        continue;
      }
      Map<String, String>? agreed;
      var ambiguous = false;
      for (final sibling in evidence.devices) {
        if (sibling.name == record.name || sibling.kind != record.kind) {
          continue;
        }
        if (ptIdentity(sibling.model) != ptIdentity(record.model)) continue;
        final siblingPorts = {
          for (final entry in ethernetPorts(sibling).entries)
            if (_ethernetFamilyOf(entry.value) == family)
              entry.key: entry.value,
        };
        if (siblingPorts.length != rowCount) continue;
        if (agreed == null) {
          agreed = siblingPorts;
        } else if (agreed.length != siblingPorts.length ||
            !siblingPorts.keys.every(agreed.containsKey)) {
          ambiguous = true;
          break;
        }
      }
      if (!ambiguous && agreed != null) ports.addAll(agreed);
    }
  }

  /// Every Ethernet port name known for [record], including names adopted
  /// from a same-model sibling in this evidence.
  static Map<String, String> _knownEthernetPorts(
    LabEvidence evidence,
    LabDevice record,
  ) {
    final ports = ethernetPorts(record);
    _adoptSiblingPorts(evidence, record, ports);
    return ports;
  }

  static List<String> freePorts(
    LabEvidence evidence,
    String device, {
    LabLink? replacing,
  }) {
    final record = evidence.device(device);
    if (record == null) return const [];
    final ports = _knownEthernetPorts(evidence, record);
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
    final editedHost = edited.evidence.device(device);
    // An uncabled host's row is still unnamed after the edit (nothing
    // backfills it), so savedPort by name misses even though the single
    // Ethernet row carries the new settings. Fall back to that row when
    // the device has exactly one Ethernet row.
    final after =
        editedHost?.savedPort(ethernetPorts(host).values.single) ??
        _onlyEthernetRow(editedHost);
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
            'switchport trunk allowed vlan ${_trunkVlans(sorted)}',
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

  /// Narrow trunk-only edit: do not change administrative state, port mode,
  /// VLAN database, or ACLs. The caller verifies the scope on reopened bytes.
  static Future<LabFileInspection> addAllowedTrunkVlan(
    LabFileInspection source,
    String device,
    String port, {
    required Set<int> observed,
    required int vlan,
  }) async {
    final sw = source.evidence.device(device);
    final saved = sw?.parsed.interfaceNamed(port);
    if (sw == null ||
        !sw.isSwitch ||
        !sw.configurationUsable ||
        !ethernetPorts(sw).containsKey(canonicalInterface(port)) ||
        saved == null ||
        !saved.isTrunk ||
        saved.isShutdown ||
        saved.trunkAllowed == null ||
        saved.trunkAllowed!.length != observed.length ||
        !saved.trunkAllowed!.containsAll(observed) ||
        vlan < 1 ||
        vlan > 4094 ||
        observed.contains(vlan) ||
        !sw.definesVlan(vlan)) {
      throw const LabSubmitError(
        'The saved trunk allow-list changed or is not editable.',
      );
    }
    final updated = {...observed, vlan}.toList()..sort();
    return _apply(source, [
      {
        'device': device,
        'fix_cli': [
          'interface $port',
          'switchport trunk allowed vlan ${_trunkVlans(updated)}',
        ],
      },
    ], runningConfigOnly: true);
  }

  /// Internal workspace route trial. Callers must verify the reviewed
  /// change against read-back evidence before publishing any copy.
  static Future<LabFileInspection> replaceReviewedStaticRoute(
    LabFileInspection source,
    String router,
    String before,
    String after,
  ) {
    final route = RegExp(
      r'^ip route (?:\d{1,3}\.){3}\d{1,3} (?:\d{1,3}\.){3}\d{1,3} (?:\d{1,3}\.){3}\d{1,3}$',
    );
    if (!route.hasMatch(before) ||
        !route.hasMatch(after) ||
        before == after ||
        before.substring(0, before.lastIndexOf(' ')) !=
            after.substring(0, after.lastIndexOf(' '))) {
      throw const LabSubmitError(
        'Only an exact IPv4 next-hop replacement is supported.',
      );
    }
    return _apply(source, [
      {
        'device': router,
        'fix_cli': ['no $before', after],
      },
    ], runningConfigOnly: true);
  }

  static String _trunkVlans(List<int> sorted) {
    if (sorted.isEmpty) return 'all';
    final ranges = <String>[];
    var first = sorted.first;
    var last = first;
    void closeRange() => ranges.add(first == last ? '$first' : '$first-$last');
    for (final id in sorted.skip(1)) {
      if (id == last + 1) {
        last = id;
      } else {
        closeRange();
        first = last = id;
      }
    }
    closeRange();
    return ranges.join(',');
  }

  static List<String> expansionPorts(LabFileInspection file, String sw) {
    final device = file.evidence.device(sw);
    if (device == null || !device.isSwitch || !device.configObserved) return [];
    return freePorts(file.evidence, sw).where((p) {
      final iface = device.portFor(p);
      return iface == null ||
          iface.lines.every(
            (line) => ['', '!', 'no shutdown'].contains(line.trim()),
          );
    }).toList();
  }

  // Keep intermediates private so a failed batch never becomes the current revision.
  static Future<LabFileInspection> addWorkstations(
    LabFileInspection source,
    String sw,
    List<String> ports,
    int vlan,
    Offset origin,
  ) async {
    if (ports.isEmpty ||
        ports.toSet().length != ports.length ||
        !expansionPorts(source, sw).toSet().containsAll(ports) ||
        vlan < 1 ||
        vlan > 4094) {
      throw const LabSubmitError('Review the free ports and VLAN again.');
    }
    var file = source;
    for (final (i, port) in ports.indexed) {
      final prior = file.evidence.devices.map((d) => d.name).toSet();
      file = await placeDevice(
        file,
        'pc',
        origin + Offset((i % 5) * 150.0, (i ~/ 5) * 120.0),
      );
      final pc = file.evidence.devices.singleWhere(
        (d) => !prior.contains(d.name),
      );
      final hostPort = freePorts(file.evidence, pc.name).single;
      file = await editHost(file, pc.name, dhcp: true);
      file = await editSwitchPort(
        file,
        sw,
        port,
        enabled: true,
        mode: 'access',
        vlans: {vlan},
      );
      file = await editCable(
        file,
        from: (device: sw, port: port),
        to: (device: pc.name, port: hostPort),
      );
    }
    return file;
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
    final placed = await LabSubmissionService.inspectBytes(bytes, source.name);
    final placedDevice = placed.evidence.device(name);
    if (placedDevice == null) {
      throw const LabSubmitError(
        'The newly placed device could not be confirmed.',
      );
    }
    // A clone carries the donor's unnamed `<PORT>` rows, so placement is
    // only useful if those rows can be named for the cable tool. Refuse a
    // placement whose Ethernet hardware is present but unnameable instead
    // of leaving a device in the lab that can never be connected. (A clone
    // with no Ethernet rows at all, such as a wireless host module, keeps
    // the previous behaviour.)
    final hasEthernetRows = placedDevice.ports.any(
      (row) => _ethernetFamilies.contains(row['family']),
    );
    if (hasEthernetRows && freePorts(placed.evidence, name).isEmpty) {
      throw const LabSubmitError(
        'The newly placed device has Ethernet hardware but no recognizable '
        'port to connect a cable to, so it was not placed.',
      );
    }
    return placed;
  }

  static Future<LabFileInspection> _apply(
    LabFileInspection source,
    List<Map<String, dynamic>> fixes, {
    bool runningConfigOnly = false,
  }) async {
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
        runningConfigOnly: runningConfigOnly,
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
        _knownEthernetPorts(
          evidence,
          device,
        ).containsKey(canonicalInterface(end.port));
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
