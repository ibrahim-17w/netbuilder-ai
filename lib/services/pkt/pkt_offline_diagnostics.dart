import '../labs/lab_evidence.dart';

/// Deterministic offline fault diagnostics over decrypted Packet Tracer XML.
///
/// Every check here relies strictly on explicitly saved evidence in
/// `<RUNNINGCONFIG>`, `<PORT>`, `<VLANS>`, server panels, and `<LINK>` records.
/// Missing tags or unconfigured blank starter ports never produce speculative
/// failures or unsafe repairs.
class PktOfflineDiagnostics {
  const PktOfflineDiagnostics._();

  static const Set<String> _cliKinds = {
    'router',
    'switch',
    'multilayer switch',
    'layer3switch',
  };

  static const Set<String> _switchKinds = {
    'switch',
    'multilayer switch',
    'layer3switch',
    'bridge',
  };

  static const Set<String> _hostKinds = {'pc', 'laptop', 'server', 'printer'};

  /// Analyzes decoded device summaries, links, configs, and raw device XML
  /// blocks to produce structured findings compatible with `findingRows`.
  static List<Map<String, dynamic>> analyze({
    required List<Map<String, dynamic>> devices,
    required List<Map<String, dynamic>> links,
    required Map<String, String> configsByDevice,
    required Map<String, String> blocksByDevice,
  }) {
    final rows = <Map<String, dynamic>>[];
    final parsedByDevice = <String, _DeviceAnalysis>{};
    final deviceByName = <String, Map<String, dynamic>>{};

    for (final dev in devices) {
      final name = '${dev['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      deviceByName[name] = dev;
      final configText = configsByDevice[name] ?? '';
      final parsed = LabConfig.parse(configText);
      final ospfBlocks = _parseOspfBlocks(configText);
      final aclInfo = _parseAclInfo(configText);
      final natInfo = _parseNatInfo(configText);
      parsedByDevice[name] = _DeviceAnalysis(
        name: name,
        kind: '${dev['type'] ?? ''}'.trim().toLowerCase(),
        configObserved: dev['configObserved'] == true,
        configText: configText,
        config: parsed,
        ospfBlocks: ospfBlocks,
        aclDefinitions: aclInfo.definitions,
        aclReferences: aclInfo.references,
        natInsideIfaces: natInfo.inside,
        natOutsideIfaces: natInfo.outside,
        natAclRefs: natInfo.aclRefs,
      );
    }

    // Packet Tracer stores a device's VLAN database as attribute entries in
    // its `<VLANS>` block: `<VLAN name="STAFF" number="10" rspan="0"/>`. The
    // builder's vlan scan only recognises the synthetic
    // `<VLAN><ID>10</ID></VLAN>` shape and `vlan 10` config lines, so a save
    // whose database carries a VLAN its running-config does not spell out
    // was read as having no such VLAN - and a rubric that accepts a database
    // entry as creation evidence failed it. Fold the database entries into
    // each device row here, where the raw blocks are already in hand. The
    // reserved defaults every template carries (1 and 1002-1005) stay out,
    // matching what the scan reported before.
    const reservedVlans = {1, 1002, 1003, 1004, 1005};
    for (final dev in devices) {
      final name = '${dev['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final container = RegExp(
        r'<VLANS(?:\s[^>]*)?>(.*?)</VLANS>',
        dotAll: true,
      ).firstMatch(blocksByDevice[name] ?? '');
      if (container == null) continue;
      final ids = <int>{
        ...((dev['vlans'] as List?)?.whereType<num>().map((n) => n.toInt()) ??
            const <int>[]),
      };
      var changed = false;
      for (final match in RegExp(
        r'<VLAN\b[^>]*\bnumber="(\d+)"',
      ).allMatches(container.group(1)!)) {
        final id = int.tryParse(match.group(1)!);
        if (id != null &&
            id >= 1 &&
            id <= 4094 &&
            !reservedVlans.contains(id) &&
            ids.add(id)) {
          changed = true;
        }
      }
      if (changed) dev['vlans'] = ids.toList()..sort();
    }

    // 1. Per-device service panel checks (DHCP / DNS enabled with empty data)
    for (final dev in devices) {
      final name = '${dev['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final states = dev['serviceStates'];
      if (states is Map) {
        final dhcpOn = states['dhcp'] == true;
        final pools = (dev['dhcpPools'] as List?) ?? const [];
        if (dhcpOn && pools.isEmpty) {
          rows.add({
            'id': '$name:offline:dhcp_empty_pools',
            'kind': 'dhcp_empty_pools',
            'device': name,
            'severity': 'medium',
            'text':
                '$name has DHCP enabled, but no configured DHCP pool was found. '
                'Clients cannot obtain leases until a pool is added.',
            'fix_cli': const <String>[],
            'evidence': {'device': name, 'service': 'dhcp', 'pools': 0},
          });
        }
        if (states['dns'] == true) {
          final block = blocksByDevice[name] ?? '';
          final dnsMatch = RegExp(
            r'<DNS_SERVER(?:\s[^>]*)?>(.*?)</DNS_SERVER>',
            dotAll: true,
          ).firstMatch(block);
          final dnsBody = dnsMatch?.group(1) ?? '';
          final hasRecordsContainer =
              RegExp(r'<RESOURCE_RECORDS(?:\s[^>]*)?\s*/>').hasMatch(dnsBody) ||
              RegExp(
                r'<RESOURCE_RECORDS(?:\s[^>]*)?>(.*?)</RESOURCE_RECORDS>',
                dotAll: true,
              ).hasMatch(dnsBody);
          final hasRecord = RegExp(r'<RECORD(?:\s[^>]*)?>').hasMatch(dnsBody);
          if (hasRecordsContainer && !hasRecord) {
            rows.add({
              'id': '$name:offline:dns_empty_records',
              'kind': 'dns_empty_records',
              'device': name,
              'severity': 'medium',
              'text':
                  '$name has DNS enabled, but its resource record table is empty. '
                  'Host name lookups will fail until DNS records are added.',
              'fix_cli': const <String>[],
              'evidence': {'device': name, 'service': 'dns', 'records': 0},
            });
          }
        }
      }

      // 2. Host static IP / default gateway subnet mismatch
      final kind = '${dev['type'] ?? ''}'.trim().toLowerCase();
      if (_hostKinds.contains(kind)) {
        final rawIfaces =
            (dev['interfaces'] as List?)?.whereType<Map>().toList() ??
            const <Map>[];
        for (var i = 0; i < rawIfaces.length; i++) {
          final row = rawIfaces[i];
          if (row['dhcp'] == true) continue;
          final ipText = '${row['ip'] ?? ''}'.trim();
          final maskText = '${row['mask'] ?? ''}'.trim();
          final gwText = '${row['gateway'] ?? ''}'.trim();
          if (ipText.isEmpty ||
              maskText.isEmpty ||
              gwText.isEmpty ||
              ipText == '0.0.0.0' ||
              gwText == '0.0.0.0') {
            continue;
          }
          final hostCidr = LabIpv4.cidrOf(ipText, maskText);
          if (hostCidr == null) continue;
          final hostIp = LabIpv4.tryParse(hostCidr);
          final gwIpRaw = LabIpv4.tryParse(gwText);
          if (hostIp == null || gwIpRaw == null) continue;
          final gwWithMask = LabIpv4(gwIpRaw.address, hostIp.prefix);
          if (!LabIpv4.sameSubnet(hostIp, gwWithMask)) {
            final ifLabel = '${row['name'] ?? ''}'.trim();
            final targetLabel = ifLabel.isEmpty ? 'interface #$i' : ifLabel;
            rows.add({
              'id': '$name:offline:gateway_subnet_mismatch:$i',
              'kind': 'gateway_subnet_mismatch',
              'device': name,
              'severity': 'high',
              'text':
                  '$name $targetLabel has IP $hostCidr, but default gateway '
                  '$gwText is outside that subnet.',
              'fix_cli': const <String>[],
              'evidence': {
                'device': name,
                'interface': ifLabel,
                'ip': hostCidr,
                'gateway': gwText,
              },
            });
          }
        }
      }

      // 3. CLI device checks: config-vs-port IP, undefined access VLAN, ACLs, NAT
      final analysis = parsedByDevice[name];
      if (analysis == null || !analysis.configObserved) continue;

      if (_cliKinds.contains(analysis.kind)) {
        final rawIfaces =
            (dev['interfaces'] as List?)?.whereType<Map>().toList() ??
            const <Map>[];
        final ifacesByCanon = <String, Map>{};
        for (final row in rawIfaces) {
          final ifName = '${row['name'] ?? ''}'.trim();
          if (ifName.isNotEmpty) {
            ifacesByCanon[canonicalInterface(ifName)] = row;
          }
        }
        for (final entry in analysis.config.interfaces.entries) {
          final iface = entry.value;
          final configIp = _splitStaticIpv4(iface);
          final matchedRow = ifacesByCanon[canonicalInterface(iface.name)];
          if (configIp != null &&
              matchedRow != null &&
              matchedRow['ipObserved'] == true) {
            final portIp = '${matchedRow['ip'] ?? ''}'.trim();
            if (portIp.isEmpty || portIp == '0.0.0.0') {
              rows.add({
                'id': '$name:offline:config_port_ip_mismatch:${iface.name}',
                'kind': 'config_port_ip_mismatch',
                'device': name,
                'severity': 'high',
                'text':
                    '$name ${iface.name} configures `ip address ${configIp.ip} '
                    '${configIp.mask}`, but the saved port record carries no IP - '
                    'Packet Tracer may reopen it unaddressed.',
                'fix_cli': [
                  'interface ${iface.name}',
                  'ip address ${configIp.ip} ${configIp.mask}',
                ],
                'evidence': {
                  'device': name,
                  'interface': iface.name,
                  'ip': configIp.ip,
                  'mask': configIp.mask,
                },
              });
            }
          }
        }
      }

      if (_switchKinds.contains(analysis.kind)) {
        final defined = <int>{
          1,
          ...((dev['vlans'] as List?)?.whereType<num>().map((n) => n.toInt()) ??
              const <int>[]),
          ...analysis.config.declaredVlans,
        };
        for (final iface in analysis.config.interfaces.values) {
          final accessVlan = iface.accessVlan;
          if (accessVlan != null && !defined.contains(accessVlan)) {
            rows.add({
              'id':
                  '$name:offline:vlan_undefined_access:${iface.name}:$accessVlan',
              'kind': 'vlan_undefined_access',
              'device': name,
              'severity': 'medium',
              'text':
                  '$name ${iface.name} assigns access VLAN $accessVlan, but '
                  'VLAN $accessVlan is not defined in the switch VLAN database '
                  'or config.',
              'fix_cli': ['vlan $accessVlan', 'exit'],
              'evidence': {
                'device': name,
                'interface': iface.name,
                'vlan': accessVlan,
                'definedVlans': (defined.toList()..sort()),
              },
            });
          }
        }
      }

      for (final ref in analysis.aclReferences) {
        if (!analysis.aclDefinitions.contains(ref.acl.toLowerCase())) {
          rows.add({
            'id': '$name:offline:acl_reference_missing:${ref.iface}:${ref.acl}',
            'kind': 'acl_reference_missing',
            'device': name,
            'severity': 'high',
            'text':
                '$name ${ref.iface} applies ACL `${ref.acl}`, but no matching '
                '`access-list ${ref.acl}` definition exists in its config.',
            'fix_cli': const <String>[],
            'evidence': {
              'device': name,
              'interface': ref.iface,
              'acl': ref.acl,
            },
          });
        }
      }
      for (final natAcl in analysis.natAclRefs) {
        if (!analysis.aclDefinitions.contains(natAcl.toLowerCase())) {
          rows.add({
            'id': '$name:offline:acl_reference_missing:nat:$natAcl',
            'kind': 'acl_reference_missing',
            'device': name,
            'severity': 'high',
            'text':
                '$name NAT references ACL `$natAcl`, but no matching '
                '`access-list $natAcl` definition exists in its config.',
            'fix_cli': const <String>[],
            'evidence': {'device': name, 'acl': natAcl, 'context': 'nat'},
          });
        }
      }

      if (analysis.natInsideIfaces.isNotEmpty &&
          analysis.natOutsideIfaces.isEmpty) {
        rows.add({
          'id': '$name:offline:nat_missing_direction:outside',
          'kind': 'nat_missing_direction',
          'device': name,
          'severity': 'medium',
          'text':
              '$name configures `ip nat inside` on '
              '${analysis.natInsideIfaces.join(', ')}, but no interface is '
              'marked `ip nat outside`.',
          'fix_cli': const <String>[],
          'evidence': {
            'device': name,
            'inside': analysis.natInsideIfaces,
            'missing': 'outside',
          },
        });
      } else if (analysis.natOutsideIfaces.isNotEmpty &&
          analysis.natInsideIfaces.isEmpty) {
        rows.add({
          'id': '$name:offline:nat_missing_direction:inside',
          'kind': 'nat_missing_direction',
          'device': name,
          'severity': 'medium',
          'text':
              '$name configures `ip nat outside` on '
              '${analysis.natOutsideIfaces.join(', ')}, but no interface is '
              'marked `ip nat inside`.',
          'fix_cli': const <String>[],
          'evidence': {
            'device': name,
            'outside': analysis.natOutsideIfaces,
            'missing': 'inside',
          },
        });
      }
    }

    // 4. Link-level checks: down endpoints, switch trunks/VLANs, duplex,
    // routed subnet mismatches, and OSPF area mismatches.
    for (var i = 0; i < links.length; i++) {
      final link = links[i];
      final a = '${link['a'] ?? ''}'.trim();
      final b = '${link['b'] ?? ''}'.trim();
      final aIf = '${link['aIf'] ?? ''}'.trim();
      final bIf = '${link['bIf'] ?? ''}'.trim();
      if (a.isEmpty || b.isEmpty || aIf.isEmpty || bIf.isEmpty) continue;

      final devA = parsedByDevice[a];
      final devB = parsedByDevice[b];
      if (devA == null || devB == null) continue;

      final ifaceA = devA.config.interfaceNamed(aIf);
      final ifaceB = devB.config.interfaceNamed(bIf);

      // 4a. Connected cabled interface administratively shut down
      final downNotes = <String>[];
      final downRepairs = <Map<String, dynamic>>[];
      for (final end in [
        (dev: devA, ifName: aIf, iface: ifaceA),
        (dev: devB, ifName: bIf, iface: ifaceB),
      ]) {
        if (!_cliKinds.contains(end.dev.kind) || end.iface == null) continue;
        if (_isEffectiveShutdown(end.iface!)) {
          final exactName = end.iface!.name;
          downNotes.add('${end.dev.name} $exactName is shut down');
          downRepairs.add({
            'id': '$a:offline:link:${i + 1}',
            'device': end.dev.name,
            'severity': 'medium',
            'text': 'Enable cabled interface $exactName on ${end.dev.name}',
            'fix_cli': ['interface $exactName', 'no shutdown'],
          });
        }
      }
      if (downNotes.isNotEmpty) {
        rows.add({
          'id': '$a:offline:link:${i + 1}',
          'kind': 'connected_interface_down',
          'device': '$a <-> $b',
          'severity': 'medium',
          'text':
              'Cabled link $a $aIf <-> $b $bIf has a saved-down endpoint: '
              '${downNotes.join('; ')}. If this link should carry traffic, '
              'enable it with `no shutdown`.',
          'fix_cli': const <String>[],
          'repairs': downRepairs,
          'evidence': {
            'a': a,
            'aIf': aIf,
            'b': b,
            'bIf': bIf,
            'downEndpoints': downNotes,
          },
        });
      }

      // 4b. Duplex mismatch
      final duplexA = _explicitDuplex(ifaceA);
      final duplexB = _explicitDuplex(ifaceB);
      if ((duplexA == 'half' && duplexB == 'full') ||
          (duplexA == 'full' && duplexB == 'half')) {
        final halfDev = duplexA == 'half' ? devA.name : devB.name;
        final halfIf = duplexA == 'half' ? ifaceA!.name : ifaceB!.name;
        rows.add({
          'id': '$a:offline:duplex_mismatch:${i + 1}',
          'kind': 'duplex_mismatch',
          'device': '$a <-> $b',
          'severity': 'medium',
          'text':
              'Link $a $aIf <-> $b $bIf has a duplex mismatch '
              '($a=$duplexA vs $b=$duplexB), which causes late collisions '
              'and drops.',
          'fix_cli': const <String>[],
          'repairs': [
            {
              'id': '$a:offline:duplex_mismatch:${i + 1}',
              'device': halfDev,
              'severity': 'medium',
              'text': 'Set $halfDev $halfIf to `duplex full`',
              'fix_cli': ['interface $halfIf', 'duplex full'],
            },
          ],
          'evidence': {'a': a, 'aDuplex': duplexA, 'b': b, 'bDuplex': duplexB},
        });
      }

      // 4c. Switch-to-switch trunk/VLAN mismatch
      if (_switchKinds.contains(devA.kind) &&
          _switchKinds.contains(devB.kind) &&
          ifaceA != null &&
          ifaceB != null) {
        final trunkFinding = _checkSwitchLink(
          linkIndex: i + 1,
          a: a,
          b: b,
          ifaceA: ifaceA,
          ifaceB: ifaceB,
        );
        if (trunkFinding != null) rows.add(trunkFinding);
      }

      // 4d. Router-to-router subnet mismatch & OSPF area mismatch
      if (devA.kind == 'router' &&
          devB.kind == 'router' &&
          ifaceA != null &&
          ifaceB != null) {
        final ipStrA = ifaceA.ipCidr;
        final ipStrB = ifaceB.ipCidr;
        final ipA = ipStrA == null ? null : LabIpv4.tryParse(ipStrA);
        final ipB = ipStrB == null ? null : LabIpv4.tryParse(ipStrB);
        if (ipA != null && ipB != null && ipA.prefix < 32 && ipB.prefix < 32) {
          if (!LabIpv4.sameSubnet(ipA, ipB)) {
            rows.add({
              'id': '$a:offline:link_subnet_mismatch:${i + 1}',
              'kind': 'link_subnet_mismatch',
              'device': '$a <-> $b',
              'severity': 'high',
              'text':
                  'Link $a ${ifaceA.name} ($ipStrA) <-> $b ${ifaceB.name} '
                  '($ipStrB) endpoints are in different subnets, so they cannot '
                  'communicate directly across this cable.',
              'fix_cli': const <String>[],
              'evidence': {
                'a': a,
                'aIf': ifaceA.name,
                'aIp': ipStrA,
                'b': b,
                'bIf': ifaceB.name,
                'bIp': ipStrB,
              },
            });
          } else {
            final ospfFinding = _checkOspfLinkAreas(
              linkIndex: i + 1,
              devA: devA,
              ifaceA: ifaceA,
              ipA: ipA,
              devB: devB,
              ifaceB: ifaceB,
              ipB: ipB,
            );
            if (ospfFinding != null) rows.add(ospfFinding);
          }
        }
      }
    }

    // 5. Missing DHCP relay when a router/L3-switch LAN gateway has no local
    // pool or `ip helper-address`, and a single remote DHCP server holds an
    // enabled pool for that exact subnet.
    rows.addAll(
      _checkMissingDhcpRelays(devices: devices, parsedByDevice: parsedByDevice),
    );

    return rows;
  }

  static Map<String, dynamic>? _checkSwitchLink({
    required int linkIndex,
    required String a,
    required String b,
    required LabInterface ifaceA,
    required LabInterface ifaceB,
  }) {
    final aTrunk = ifaceA.isTrunk;
    final bTrunk = ifaceB.isTrunk;
    final aAccess = ifaceA.isAccessMode || ifaceA.accessVlan != null;
    final bAccess = ifaceB.isAccessMode || ifaceB.accessVlan != null;
    final id = '$a:offline:vlan_trunk_mismatch:$linkIndex';

    if (aTrunk != bTrunk && (aAccess || bAccess)) {
      final accessSide = aTrunk ? b : a;
      final accessIface = aTrunk ? ifaceB : ifaceA;
      final trunkSide = aTrunk ? a : b;
      final trunkIface = aTrunk ? ifaceA : ifaceB;
      final repairs = <Map<String, dynamic>>[];
      if (accessIface.accessVlan == null) {
        repairs.add({
          'id': id,
          'device': accessSide,
          'severity': 'high',
          'text': 'Set $accessSide ${accessIface.name} to trunk mode',
          'fix_cli': ['interface ${accessIface.name}', 'switchport mode trunk'],
        });
      }
      return {
        'id': id,
        'kind': 'vlan_trunk_mismatch',
        'device': '$a <-> $b',
        'severity': 'high',
        'text':
            'Switch link $a ${ifaceA.name} <-> $b ${ifaceB.name} has a mode '
            'mismatch: $trunkSide ${trunkIface.name} is a trunk while '
            '$accessSide ${accessIface.name} is configured as access.',
        'fix_cli': const <String>[],
        if (repairs.isNotEmpty) 'repairs': repairs,
        'evidence': {'a': a, 'aIf': ifaceA.name, 'b': b, 'bIf': ifaceB.name},
      };
    }

    if (!aTrunk && !bTrunk && aAccess && bAccess) {
      final av = ifaceA.accessVlan;
      final bv = ifaceB.accessVlan;
      if (av != null && bv != null && av != bv) {
        return {
          'id': id,
          'kind': 'vlan_trunk_mismatch',
          'device': '$a <-> $b',
          'severity': 'medium',
          'text':
              'Switch link $a ${ifaceA.name} <-> $b ${ifaceB.name} has '
              'mismatched access VLANs (VLAN $av vs VLAN $bv).',
          'fix_cli': const <String>[],
          'evidence': {'a': a, 'aVlan': av, 'b': b, 'bVlan': bv},
        };
      }
      return null;
    }

    if (aTrunk && bTrunk) {
      final left = ifaceA.trunkAllowed;
      final right = ifaceB.trunkAllowed;
      if (left == null || right == null) return null;
      if (left.length == right.length && left.containsAll(right)) return null;
      final union = {...left, ...right}.toList()..sort();
      final overlap = left.intersection(right);
      final severity = overlap.isEmpty ? 'high' : 'medium';
      final unionCsv = union.join(',');
      final repairs = <Map<String, dynamic>>[];
      if (left.length != union.length && union.isNotEmpty) {
        repairs.add({
          'id': id,
          'device': a,
          'severity': severity,
          'text':
              'Allow VLANs $unionCsv on $a ${ifaceA.name} to match $b ${ifaceB.name}',
          'fix_cli': [
            'interface ${ifaceA.name}',
            'switchport mode trunk',
            'switchport trunk allowed vlan $unionCsv',
          ],
        });
      }
      if (right.length != union.length && union.isNotEmpty) {
        repairs.add({
          'id': id,
          'device': b,
          'severity': severity,
          'text':
              'Allow VLANs $unionCsv on $b ${ifaceB.name} to match $a ${ifaceA.name}',
          'fix_cli': [
            'interface ${ifaceB.name}',
            'switchport mode trunk',
            'switchport trunk allowed vlan $unionCsv',
          ],
        });
      }
      String fmt(Set<int> ids) =>
          ids.isEmpty ? 'none' : (ids.toList()..sort()).join(',');
      return {
        'id': id,
        'kind': 'vlan_trunk_mismatch',
        'device': '$a <-> $b',
        'severity': severity,
        'text':
            'Trunk allow-lists differ on $a ${ifaceA.name} (allowed ${fmt(left)}) '
            '<-> $b ${ifaceB.name} (allowed ${fmt(right)}).',
        'fix_cli': const <String>[],
        if (repairs.isNotEmpty) 'repairs': repairs,
        'evidence': {
          'a': a,
          'aAllowed': left.toList()..sort(),
          'b': b,
          'bAllowed': right.toList()..sort(),
        },
      };
    }

    return null;
  }

  static Map<String, dynamic>? _checkOspfLinkAreas({
    required int linkIndex,
    required _DeviceAnalysis devA,
    required LabInterface ifaceA,
    required LabIpv4 ipA,
    required _DeviceAnalysis devB,
    required LabInterface ifaceB,
    required LabIpv4 ipB,
  }) {
    final matchesA = _matchingOspfStatements(devA.ospfBlocks, ipA.address);
    final matchesB = _matchingOspfStatements(devB.ospfBlocks, ipB.address);
    if (matchesA.isEmpty || matchesB.isEmpty) return null;
    final areasA = {for (final m in matchesA) m.area};
    final areasB = {for (final m in matchesB) m.area};
    if (areasA.intersection(areasB).isNotEmpty) return null;

    final id = '${devA.name}:offline:ospf_area_mismatch:$linkIndex';
    final repairs = <Map<String, dynamic>>[];
    void proposeBackboneAlign(_DeviceAnalysis dev, List<_OspfStatement> stmts) {
      if (stmts.length != 1) return;
      final s = stmts.single;
      if (s.area == 0) return;
      repairs.add({
        'id': id,
        'device': dev.name,
        'severity': 'high',
        'text':
            'Move ${dev.name} OSPF network ${s.network} ${s.wildcard} from area '
            '${s.area} to area 0',
        'fix_cli': [
          'router ospf ${s.pid}',
          'no network ${s.network} ${s.wildcard} area ${s.area}',
          'network ${s.network} ${s.wildcard} area 0',
        ],
      });
    }

    if (areasA.contains(0) && !areasB.contains(0)) {
      proposeBackboneAlign(devB, matchesB);
    } else if (areasB.contains(0) && !areasA.contains(0)) {
      proposeBackboneAlign(devA, matchesA);
    }

    final aList = (areasA.toList()..sort()).join(', ');
    final bList = (areasB.toList()..sort()).join(', ');
    return {
      'id': id,
      'kind': 'ospf_area_mismatch',
      'device': '${devA.name} <-> ${devB.name}',
      'severity': 'high',
      'text':
          'OSPF area mismatch on ${devA.name} ${ifaceA.name} (area $aList) '
          '<-> ${devB.name} ${ifaceB.name} (area $bList); neighbors cannot form '
          'an adjacency in different areas.',
      'fix_cli': const <String>[],
      if (repairs.isNotEmpty) 'repairs': repairs,
      'evidence': {
        'a': devA.name,
        'aAreas': areasA.toList()..sort(),
        'b': devB.name,
        'bAreas': areasB.toList()..sort(),
      },
    };
  }

  static List<Map<String, dynamic>> _checkMissingDhcpRelays({
    required List<Map<String, dynamic>> devices,
    required Map<String, _DeviceAnalysis> parsedByDevice,
  }) {
    final rows = <Map<String, dynamic>>[];
    // Collect server-hosted DHCP pools keyed by subnet CIDR.
    final serverPoolsByCidr = <String, List<({String device, String ip})>>{};
    for (final dev in devices) {
      final devName = '${dev['name'] ?? ''}'.trim();
      if (devName.isEmpty) continue;
      final serverIps = _devicePrimaryIps(dev, parsedByDevice[devName]);
      if (serverIps.isEmpty) continue;
      for (final rawPool in (dev['dhcpPools'] as List?) ?? const []) {
        if (rawPool is! Map) continue;
        if (rawPool['enabled'] == false) continue;
        final net = '${rawPool['network'] ?? ''}'.trim();
        final mask = '${rawPool['mask'] ?? ''}'.trim();
        final start = '${rawPool['startIp'] ?? ''}'.trim();
        String? cidr;
        if (net.isNotEmpty && mask.isNotEmpty) {
          cidr = LabIpv4.cidrOf(net, mask);
        } else if (start.isNotEmpty && mask.isNotEmpty) {
          final startIp = LabIpv4.tryParse(start);
          final prefix = LabIpv4.prefixOfMask(mask);
          if (startIp != null && prefix != null && prefix > 0) {
            cidr = '${LabIpv4.text(startIp.network)}/$prefix';
          }
        }
        if (cidr == null) continue;
        for (final ip in serverIps) {
          serverPoolsByCidr.putIfAbsent(cidr, () => []).add((
            device: devName,
            ip: ip,
          ));
        }
      }
    }
    if (serverPoolsByCidr.isEmpty) return rows;

    for (final dev in devices) {
      final devName = '${dev['name'] ?? ''}'.trim();
      final analysis = parsedByDevice[devName];
      if (analysis == null || !analysis.configObserved) continue;
      if (analysis.kind != 'router' &&
          analysis.kind != 'multilayer switch' &&
          analysis.kind != 'layer3switch') {
        continue;
      }
      final localPoolCidrs = <String>{};
      for (final rawPool in (dev['dhcpPools'] as List?) ?? const []) {
        if (rawPool is! Map) continue;
        final net = '${rawPool['network'] ?? ''}'.trim();
        final mask = '${rawPool['mask'] ?? ''}'.trim();
        final cidr = net.isNotEmpty && mask.isNotEmpty
            ? LabIpv4.cidrOf(net, mask)
            : null;
        if (cidr != null) localPoolCidrs.add(cidr);
      }

      for (final iface in analysis.config.interfaces.values) {
        if (_isEffectiveShutdown(iface)) continue;
        final cidr = iface.ipCidr;
        if (cidr == null) continue;
        final gwIp = LabIpv4.tryParse(cidr);
        if (gwIp == null || gwIp.prefix >= 30) continue;
        final subnetCidr = '${LabIpv4.text(gwIp.network)}/${gwIp.prefix}';
        if (localPoolCidrs.contains(subnetCidr)) continue;
        final hasHelper = iface.lines.any(
          (l) => RegExp(
            r'^ip\s+helper-address\s+\S+',
            caseSensitive: false,
          ).hasMatch(l.trim()),
        );
        if (hasHelper) continue;
        final remoteCandidates = (serverPoolsByCidr[subnetCidr] ?? const [])
            .where((s) => s.device != devName)
            .where((s) {
              final sip = LabIpv4.tryParse(s.ip);
              return sip != null &&
                  !LabIpv4.sameSubnet(gwIp, LabIpv4(sip.address, gwIp.prefix));
            })
            .toList();
        if (remoteCandidates.length != 1) continue;
        final server = remoteCandidates.single;
        rows.add({
          'id': '$devName:offline:dhcp_relay_missing:${iface.name}',
          'kind': 'dhcp_relay_missing',
          'device': devName,
          'severity': 'high',
          'text':
              '$devName ${iface.name} ($cidr) serves clients matching '
              '${server.device}\'s DHCP pool $subnetCidr, but has no '
              '`ip helper-address ${server.ip}` relay configured.',
          'fix_cli': [
            'interface ${iface.name}',
            'ip helper-address ${server.ip}',
          ],
          'evidence': {
            'device': devName,
            'interface': iface.name,
            'subnet': subnetCidr,
            'server': server.device,
            'serverIp': server.ip,
          },
        });
      }
    }
    return rows;
  }

  static List<String> _devicePrimaryIps(
    Map<String, dynamic> dev,
    _DeviceAnalysis? analysis,
  ) {
    final ips = <String>{};
    for (final rawIf in (dev['interfaces'] as List?) ?? const []) {
      if (rawIf is! Map) continue;
      final ip = '${rawIf['ip'] ?? ''}'.trim();
      if (ip.isNotEmpty && ip != '0.0.0.0' && LabIpv4.tryParse(ip) != null) {
        ips.add(ip);
      }
    }
    if (analysis != null) {
      for (final iface in analysis.config.interfaces.values) {
        final cidr = iface.ipCidr;
        if (cidr != null) ips.add(cidr.split('/').first);
      }
    }
    return ips.toList();
  }

  static bool _isEffectiveShutdown(LabInterface iface) {
    var shut = false;
    for (final raw in iface.lines) {
      final low = raw.trim().toLowerCase();
      if (low == 'shutdown') shut = true;
      if (low == 'no shutdown') shut = false;
    }
    return shut;
  }

  static String? _explicitStaticIpv4(LabInterface iface) {
    for (final raw in iface.lines) {
      final m = RegExp(
        r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})$',
        caseSensitive: false,
      ).firstMatch(raw.trim());
      if (m != null) {
        final ip = m.group(1)!;
        final mask = m.group(2)!;
        if (ip != '0.0.0.0' && LabIpv4.prefixOfMask(mask) != null) {
          return '$ip $mask';
        }
      }
    }
    return null;
  }

  static ({String ip, String mask})? _splitStaticIpv4(LabInterface iface) {
    final s = _explicitStaticIpv4(iface);
    if (s == null) return null;
    final parts = s.split(' ');
    return (ip: parts[0], mask: parts[1]);
  }

  static String _explicitDuplex(LabInterface? iface) {
    if (iface == null) return '';
    var duplex = '';
    for (final raw in iface.lines) {
      final low = raw.trim().toLowerCase();
      if (low == 'duplex full') duplex = 'full';
      if (low == 'duplex half') duplex = 'half';
      if (low == 'duplex auto') duplex = 'auto';
    }
    return duplex;
  }

  static List<_OspfStatement> _matchingOspfStatements(
    List<_OspfBlock> blocks,
    int address,
  ) {
    final out = <_OspfStatement>[];
    for (final block in blocks) {
      for (final stmt in block.statements) {
        if (LabIpv4.covers(stmt.network, stmt.wildcard, address)) {
          out.add(stmt);
        }
      }
    }
    return out;
  }

  static List<_OspfBlock> _parseOspfBlocks(String configText) {
    final blocks = <_OspfBlock>[];
    _OspfBlock? current;
    final headerRe = RegExp(r'^router\s+ospf\s+(\d+)\b', caseSensitive: false);
    final netRe = RegExp(
      r'^network\s+(\d{1,3}(?:\.\d{1,3}){3})\s+'
      r'(\d{1,3}(?:\.\d{1,3}){3})\s+area\s+(\d+)\b',
      caseSensitive: false,
    );
    for (final raw in configText.split('\n')) {
      final line = raw.trim();
      final low = line.toLowerCase();
      if (line.isEmpty) continue;
      final header = headerRe.firstMatch(line);
      if (header != null) {
        current = _OspfBlock(int.parse(header.group(1)!), <_OspfStatement>[]);
        blocks.add(current);
        continue;
      }
      if (current != null) {
        if (low == '!' ||
            low == 'exit' ||
            low == 'end' ||
            low.startsWith('interface ') ||
            low.startsWith('router ') ||
            low.startsWith('line ')) {
          current = null;
          continue;
        }
        final net = netRe.firstMatch(line);
        if (net != null) {
          current.statements.add(
            _OspfStatement(
              pid: current.pid,
              network: net.group(1)!,
              wildcard: net.group(2)!,
              area: int.parse(net.group(3)!),
            ),
          );
        }
      }
    }
    return blocks;
  }

  static ({
    Set<String> definitions,
    List<({String acl, String iface})> references,
  })
  _parseAclInfo(String configText) {
    final definitions = <String>{};
    final references = <({String acl, String iface})>[];
    var currentIf = '';
    for (final raw in configText.split('\n')) {
      final line = raw.trim();
      final low = line.toLowerCase();
      if (low.startsWith('interface ')) {
        currentIf = line.substring('interface '.length).trim();
        continue;
      }
      if (low == '!' ||
          low == 'exit' ||
          low == 'end' ||
          low.startsWith('router ') ||
          low.startsWith('line ')) {
        currentIf = '';
        continue;
      }
      final numAcl = RegExp(
        r'^access-list\s+(\S+)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (numAcl != null) {
        definitions.add(numAcl.group(1)!.toLowerCase());
        continue;
      }
      final namedAcl = RegExp(
        r'^ip\s+access-list\s+(?:standard|extended)\s+(\S+)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (namedAcl != null) {
        definitions.add(namedAcl.group(1)!.toLowerCase());
        continue;
      }
      final app = RegExp(
        r'^ip\s+access-group\s+(\S+)\s+(?:in|out)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (app != null && currentIf.isNotEmpty) {
        references.add((acl: app.group(1)!, iface: currentIf));
      }
    }
    return (definitions: definitions, references: references);
  }

  static ({List<String> inside, List<String> outside, List<String> aclRefs})
  _parseNatInfo(String configText) {
    final inside = <String>[];
    final outside = <String>[];
    final aclRefs = <String>[];
    var currentIf = '';
    for (final raw in configText.split('\n')) {
      final line = raw.trim();
      final low = line.toLowerCase();
      if (low.startsWith('interface ')) {
        currentIf = line.substring('interface '.length).trim();
        continue;
      }
      if (low == '!' ||
          low == 'exit' ||
          low == 'end' ||
          low.startsWith('router ') ||
          low.startsWith('line ')) {
        currentIf = '';
        continue;
      }
      if (currentIf.isNotEmpty) {
        if (low == 'ip nat inside') inside.add(currentIf);
        if (low == 'ip nat outside') outside.add(currentIf);
      }
      final natAcl = RegExp(
        r'^ip\s+nat\s+inside\s+source\s+list\s+(\S+)\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (natAcl != null) {
        aclRefs.add(natAcl.group(1)!);
      }
    }
    return (inside: inside, outside: outside, aclRefs: aclRefs);
  }
}

class _OspfStatement {
  final int pid;
  final String network;
  final String wildcard;
  final int area;

  const _OspfStatement({
    required this.pid,
    required this.network,
    required this.wildcard,
    required this.area,
  });
}

class _OspfBlock {
  final int pid;
  final List<_OspfStatement> statements;

  const _OspfBlock(this.pid, this.statements);
}

class _DeviceAnalysis {
  final String name;
  final String kind;
  final bool configObserved;
  final String configText;
  final LabConfig config;
  final List<_OspfBlock> ospfBlocks;
  final Set<String> aclDefinitions;
  final List<({String acl, String iface})> aclReferences;
  final List<String> natInsideIfaces;
  final List<String> natOutsideIfaces;
  final List<String> natAclRefs;

  const _DeviceAnalysis({
    required this.name,
    required this.kind,
    required this.configObserved,
    required this.configText,
    required this.config,
    required this.ospfBlocks,
    required this.aclDefinitions,
    required this.aclReferences,
    required this.natInsideIfaces,
    required this.natOutsideIfaces,
    required this.natAclRefs,
  });
}
