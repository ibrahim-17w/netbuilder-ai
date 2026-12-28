import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_math.dart';
import 'packet_tracer/catalog.dart';

/// An immutable proposal. Only an explicitly confirmed project fork can use it.
class BlueprintEdit {
  final NetworkIntent? candidate;
  final String detail;
  const BlueprintEdit(this.candidate, this.detail);
}

class BlueprintDesignEdits {
  static final catalog = PacketTracerCatalog.instance;
  static BlueprintEdit swap(
    NetworkIntent p,
    String name,
    PtDevice target,
    PtHardwareVariant variant,
  ) {
    final n = p.nodes.where((n) => n.name == name).singleOrNull;
    if (n == null ||
        target.type.toLowerCase() != n.type.toLowerCase() ||
        !target.variants.contains(variant)) {
      return const BlueprintEdit(
        null,
        'Select one device and a catalog variant of the same role.',
      );
    }
    final used = <String>{
      for (final l in p.links)
        if (l.a == name) l.aIf else if (l.b == name) l.bIf,
      for (final i in p.interfaces)
        if (i.device == name) i.iface,
      for (final a in p.addressing)
        if (a.node == name) a.iface,
    };
    final ports = {
      for (final port in variant.ports.where((p) => !p.inferred))
        ptPortName(port.name): port,
    };
    final missing = <String>{};
    for (final iface in used) {
      final physical = ptPortName(iface.split('.').first);
      if (!ports.containsKey(physical)) missing.add(iface);
    }
    for (final l in p.links.where((l) => l.a == name || l.b == name)) {
      final iface = l.a == name ? l.aIf : l.bIf;
      final port = ports[ptPortName(iface)];
      final cable = catalog.cable(l.cable);
      if (port == null ||
          !(cable?.accepts(port) ??
              (l.cable == null &&
                  port.medium == (l.isSerial ? 'serial' : 'copper')))) {
        missing.add(iface);
      }
    }
    if (missing.isNotEmpty) {
      return BlueprintEdit(
        null,
        'Unsupported or unverified ports: ${missing.join(", ")}. No cables or settings removed.',
      );
    }
    if (!variant.configurable &&
        (p.interfaces.any((i) => i.device == name) ||
            p.routingInstances.any((i) => i.device == name))) {
      return const BlueprintEdit(
        null,
        'This variant has no configurable template.',
      );
    }
    final replacement = NetNode.fromJson({
      ...n.toJson(),
      'model': target.model,
      'exactModel': true,
      'variantKey': variant.key,
      'modules': variant.modules,
    });
    return BlueprintEdit(
      p.copyWith(
        nodes: [
          for (final node in p.nodes) identical(node, n) ? replacement : node,
        ],
      ),
      '$name: ${n.model ?? n.type} → ${target.model}. Preserves ${used.length} referenced ports, all links and plan configuration. Simulator command support is not verified.',
    );
  }

  static BlueprintEdit addDepartment(
    NetworkIntent p,
    String source,
    String label,
    String destination,
    String uplinkPort,
  ) {
    BlueprintEdit stop(String reason) => BlueprintEdit(null, reason);
    final name = label.trim();
    if (name.isEmpty ||
        name.length > 32 ||
        p.nodes.any((n) => n.siteId?.toLowerCase() == name.toLowerCase())) {
      return stop('Enter a distinct department name (up to 32 characters).');
    }
    final members = p.nodes.where((n) => n.siteId == source).toList();
    final access = members.where((n) => n.type == 'switch').singleOrNull;
    if (access == null ||
        members.length < 2 ||
        members.length > 254 ||
        members.any(
          (n) =>
              !['switch', 'pc', 'laptop', 'printer'].contains(n.type) ||
              n.services.isNotEmpty ||
              n.serviceRules.isNotEmpty,
        )) {
      return stop(
        'Select a department with one access switch and 1–253 simple endpoints. Complex service designs are not silently cloned.',
      );
    }
    final names = {for (final n in members) n.name};
    if (p.routingInstances.any((i) => names.contains(i.device)) ||
        p.accessLists.any((i) => names.contains(i.device)) ||
        p.natRules.any((i) => names.contains(i.device)) ||
        p.wirelessProfiles.any((i) => names.contains(i.device))) {
      return stop(
        'Route, policy and wireless configurations on source devices need manual migration.',
      );
    }
    final oldLinks = p.links
        .where((l) => names.contains(l.a) != names.contains(l.b))
        .toList();
    final local = p.links
        .where((l) => names.contains(l.a) && names.contains(l.b))
        .toList();
    if (oldLinks.length != 1 ||
        ![oldLinks.single.a, oldLinks.single.b].contains(access.name) ||
        local.length != members.length - 1 ||
        members
            .where((n) => n != access)
            .any(
              (n) =>
                  local
                      .where(
                        (l) =>
                            (l.a == n.name && l.b == access.name) ||
                            (l.b == n.name && l.a == access.name),
                      )
                      .length !=
                  1,
            )) {
      return stop(
        'A single existing uplink and one access-switch connection per endpoint are required.',
      );
    }
    final localVlans = {
      for (final i in p.interfaces)
        if (names.contains(i.device) && i.accessVlan != null) i.accessVlan!,
    };
    if (localVlans.length > 1 ||
        p.interfaces.any(
          (i) =>
              names.contains(i.device) &&
              (i.nativeVlan != null || i.trunkAllowedVlans.isNotEmpty),
        )) {
      return stop(
        'Departments with multiple VLANs or trunks require a manual migration.',
      );
    }
    final old = oldLinks.single;
    final inside = old.a == access.name ? old.aIf : old.bIf;
    final dst = p.nodes
        .where(
          (n) =>
              n.name == destination &&
              n.type == 'switch' &&
              !names.contains(n.name),
        )
        .singleOrNull;
    final model = catalog.device(dst?.model ?? '');
    final variants = model?.variants
        .where((v) => dst!.variantKey == null || dst.variantKey == v.key)
        .toList();
    final key = ptPortName(uplinkPort);
    if (dst == null ||
        variants == null ||
        variants.isEmpty ||
        !variants.every(
          (v) => v.ports.any(
            (port) =>
                !port.inferred &&
                ptPortName(port.name) == key &&
                port.medium == 'copper',
          ),
        )) {
      return stop(
        'Choose a verified copper port on an external uplink switch; exact hardware must support it.',
      );
    }
    if (p.links.any(
          (l) =>
              (l.a == destination && ptPortName(l.aIf) == key) ||
              (l.b == destination && ptPortName(l.bIf) == key),
        ) ||
        p.interfaces.any(
          (i) => i.device == destination && ptPortName(i.iface) == key,
        ) ||
        p.addressing.any(
          (i) =>
              i.node == destination &&
              ptPortName(i.iface.split(".").first) == key,
        )) {
      return stop('That uplink port is occupied or already configured.');
    }
    if (old.isSerial ||
        (old.cable != null && !old.cable!.startsWith('copper'))) {
      return stop('Only copper access uplinks are supported.');
    }
    if (p.addressing.any((a) => names.contains(a.node) && a.ip6Cidr != null) ||
        p.interfaces.any(
          (i) =>
              names.contains(i.device) &&
              (i.mode == 'trunk' ||
                  i.channelGroup != null ||
                  i.standbyGroup != null ||
                  i.aclIn != null ||
                  i.aclOut != null ||
                  i.natSide != null ||
                  i.shutdown == true),
        )) {
      return stop(
        'Advanced interface or IPv6 settings need a manual migration.',
      );
    }
    final occupied = <String>{
      for (final a in p.addressing) a.ipCidr,
      for (final n in p.nodes)
        if (n.mgmtIp != null)
          n.mgmtIp!.contains('/') ? n.mgmtIp! : '${n.mgmtIp}/32',
    };
    final usedVlans = {
      1,
      ...p.vlans,
      for (final i in p.interfaces) ...[
        if (i.nativeVlan != null) i.nativeVlan!,
        if (i.accessVlan != null) i.accessVlan!,
        ...i.trunkAllowedVlans,
      ],
    };
    final vlan = List.generate(4093, (i) => i + 2)
        .where((v) => !usedVlans.contains(v) && !(v >= 1002 && v <= 1005))
        .firstOrNull;
    String? prefix;
    for (var i = 0; i < 65536; i++) {
      final base = '10.${i ~/ 256}.${i % 256}';
      if (!occupied.any((c) => NetworkMath.overlaps('$base.0/24', c))) {
        prefix = base;
        break;
      }
    }
    if (vlan == null || prefix == null) {
      return stop('No free VLAN or private /24 available.');
    }
    final renamed = {for (final n in members) n.name: '$name-${n.name}'};
    if (p.nodes.any((n) => renamed.containsValue(n.name))) {
      return stop('Device names conflict; choose another name.');
    }
    var ordinal = 1;
    final added = <NetNode>[],
        addr = <InterfaceAddr>[],
        conf = <InterfaceConfig>[];
    for (final n in members) {
      final alias = renamed[n.name]!;
      final json = n.toJson()..remove('mgmtIp');
      if (n != access) {
        final link = local.singleWhere((l) => l.a == n.name || l.b == n.name);
        final ip = '$prefix.${++ordinal}';
        json['mgmtIp'] = ip;
        addr.add(
          InterfaceAddr(
            node: alias,
            iface: link.a == n.name ? link.aIf : link.bIf,
            ipCidr: '$ip/24',
          ),
        );
        conf.add(
          InterfaceConfig(
            device: renamed[access.name]!,
            iface: link.a == access.name ? link.aIf : link.bIf,
            mode: 'access',
            accessVlan: vlan,
          ),
        );
      }
      added.add(NetNode.fromJson({...json, 'name': alias, 'siteId': name}));
    }
    conf.addAll([
      InterfaceConfig(
        device: renamed[access.name]!,
        iface: inside,
        mode: 'access',
        accessVlan: vlan,
      ),
      InterfaceConfig(
        device: destination,
        iface: uplinkPort,
        mode: 'access',
        accessVlan: vlan,
      ),
    ]);
    return BlueprintEdit(
      p.copyWith(
        nodes: [...p.nodes, ...added],
        links: [
          ...p.links,
          ...local.map(
            (l) => NetLink.fromJson({
              ...l.toJson(),
              'a': renamed[l.a],
              'b': renamed[l.b],
            }),
          ),
          NetLink(
            a: renamed[access.name]!,
            aIf: inside,
            b: destination,
            bIf: uplinkPort,
            cable: 'copper-cross',
            exactPorts: true,
          ),
        ],
        vlans: [...p.vlans, vlan],
        addressing: [...p.addressing, ...addr],
        interfaces: [...p.interfaces, ...conf],
      ),
      '$name: ${added.length} devices, $prefix.0/24, VLAN $vlan. Uplink: $destination $uplinkPort. Layer 2 only; no gateway or interdepartment routing added.',
    );
  }
}
