import 'dart:io';
import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'packet_tracer/hardware_check.dart';

class AddWireOption {
  const AddWireOption(this.link, this.label);
  final NetLink link;
  final String label;
}

class AddWireDraft {
  AddWireDraft(
    NetworkIntent plan,
    String source,
    PtDevice device,
    PtHardwareVariant variant,
  ) {
    final prefix = devicePrefix(device.type);
    final names = plan.nodes.map((n) => n.name.toLowerCase()).toSet();
    var index = 1;
    while (names.contains('$prefix$index'.toLowerCase())) {
      index++;
    }
    node = NetNode(
      name: '$prefix$index',
      type: device.type,
      model: device.model,
      exactModel: true,
      modules: variant.modules,
      variantKey: variant.key,
    );
    final matches = plan.nodes.where((n) => n.name == source);
    if (matches.length != 1) return;
    final installed = matches.single;
    final variants = PtHardwareCheck.variantsForNode(installed);
    final occupied = <String>{
      for (final links in [plan.links, plan.wiredLinks])
        for (final wire in links) ...[
          if (wire.a == source) ptPortName(wire.aIf),
          if (wire.b == source) ptPortName(wire.bIf),
        ],
    };
    for (final act in variants.firstOrNull?.ports ?? const <PtPort>[]) {
      if (act.inferred ||
          occupied.contains(ptPortName(act.name)) ||
          !variants.every(
            (v) => v.ports.any(
              (p) =>
                  !p.inferred &&
                  ptPortName(p.name) == ptPortName(act.name) &&
                  p.medium == act.medium,
            ),
          )) {
        continue;
      }
      for (final dest in variant.ports) {
        if (dest.inferred) continue;
        for (final cable in PacketTracerCatalog.instance.cables) {
          final allowed = const {
            'copper',
            'copper-cross',
            'serial',
            'serial-dce',
            'serial-dte',
            'fiber',
            'fiber-single',
            'fiber-multi',
          };
          if (!allowed.contains(cable.id) || !cable.templateAvailable) continue;
          if (act.medium == 'copper' && dest.medium == 'copper') {
            final cross = NetLink.pairNeedsCrossover(installed.type, node.type);
            if (cable.id != (cross ? 'copper-cross' : 'copper')) continue;
          }
          if (!variants.every(
            (v) =>
                cable.mismatch(
                  act,
                  dest,
                  modulesA: v.modules,
                  modulesB: variant.modules,
                ) ==
                null,
          )) {
            continue;
          }
          options.add(
            AddWireOption(
              NetLink(
                a: source,
                aIf: act.name,
                b: node.name,
                bIf: dest.name,
                cable: cable.id,
                exactPorts: true,
              ),
              cable.label,
            ),
          );
        }
      }
    }
  }
  late final NetNode node;
  final options = <AddWireOption>[];
}

typedef ClashPort = ({InterfaceAddr row, bool ipv6});
typedef AddressClash = ({String address, List<ClashPort> ports});

List<AddressClash> listAddressClashes(NetworkIntent plan) {
  final index = <String, List<ClashPort>>{};
  for (final row in plan.addressing) {
    for (final v6 in [false, true]) {
      final raw = (v6 ? row.ip6Cidr ?? '' : row.ipCidr).split('/').first.trim();
      if (raw.isEmpty) continue;
      final ip = InternetAddress.tryParse(raw);
      if (ip == null || (ip.type == InternetAddressType.IPv6) != v6) continue;
      final key = '${v6 ? "v6" : "v4"}:${ip.rawAddress.join(",")}';
      (index[key] ??= []).add((row: row, ipv6: v6));
    }
  }
  return [
    for (final targets in index.values)
      if (targets
              .map((t) => (t.row.node, ptPortName(t.row.iface)))
              .toSet()
              .length >
          1)
        (
          address:
              (targets.first.ipv6
                      ? targets.first.row.ip6Cidr!
                      : targets.first.row.ipCidr)
                  .split('/')
                  .first,
          ports: targets,
        ),
  ];
}

typedef VlanTarget = ({String device, String port});

class AccessVlanReview {
  const AccessVlanReview(this.plan, this.changes, this.errors);
  final NetworkIntent? plan;
  final List<String> changes;
  final List<String> errors;

  factory AccessVlanReview.inspect(
    NetworkIntent plan,
    Set<VlanTarget> targets,
    int? vlan,
  ) {
    if (vlan == null || !plan.vlans.contains(vlan) || vlan < 1 || vlan > 4094) {
      return const AccessVlanReview(null, [], [
        'Select an existing VLAN in this design.',
      ]);
    }
    final changes = <String>[], errors = <String>[];
    final replacements = <InterfaceConfig, InterfaceConfig>{};
    final seen = <(String, String)>{};
    for (final target in targets) {
      final label = '${target.device} ${target.port}';
      final canonical = ptPortName(target.port);
      if (!seen.add((target.device, canonical))) continue;
      final nodes = plan.nodes.where((n) => n.name == target.device);
      final current = plan.interfaces
          .where(
            (row) =>
                row.device == target.device &&
                ptPortName(row.iface) == canonical,
          )
          .toList();
      if (nodes.length != 1 || current.length != 1) {
        errors.add('$label: requires one explicitly configured access port.');
        continue;
      }
      final row = current.single;
      final knownAddress = plan.addressing.any(
        (a) =>
            a.node == target.device &&
            ptPortName(a.iface.split('.').first) == canonical &&
            (NetworkTools.parseCidr(a.ipCidr) != null ||
                (a.ip6Cidr?.isNotEmpty ?? false)),
      );
      if (nodes.single.type.toLowerCase() != 'switch' ||
          row.mode != 'access' ||
          row.trunkAllowedVlans.isNotEmpty ||
          row.nativeVlan != null ||
          row.channelGroup != null ||
          row.natSide != null ||
          row.standbyGroup != null ||
          knownAddress ||
          canonical.contains('.') ||
          canonical.startsWith('vl') ||
          canonical.startsWith('lo')) {
        errors.add(
          '$label: trunk, routed, aggregate or unconfirmed access port. No changes applied.',
        );
        continue;
      }
      if (row.accessVlan == vlan) continue;
      changes.add(
        '$label: ${row.accessVlan == null ? "unspecified" : "VLAN ${row.accessVlan}"} → VLAN $vlan',
      );
      replacements[row] = row.copyWith(accessVlan: vlan);
    }
    return AccessVlanReview(
      errors.isEmpty && changes.isNotEmpty
          ? plan.copyWith(
              interfaces: [
                for (final row in plan.interfaces) replacements[row] ?? row,
              ],
            )
          : null,
      changes,
      errors,
    );
  }
}
