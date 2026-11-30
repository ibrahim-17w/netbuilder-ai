// Authors the graded-lab starter and solution files with the app's own
// offline builder, so every byte is original and reproducible.
//
//   flutter test tool/build_lab_starters.dart
//
// It runs as a one-off test because the template library is an app asset and
// the builder reads it through Flutter's asset bundle.
//
// Outputs:
//   assets/labs/starter-trunk-repair.pkt   (the shipped broken starter)
//   assets/labs/starter-ospf-area.pkt      (the shipped broken starter)
//   test/fixtures/labs/*.pkt               (solutions and wrong-answer cases)
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt/pkt_engine_builder.dart';
import 'package:net_builder/services/pkt/template_library.dart';

class _DiskLibrary extends PktTemplateLibrary {
  _DiskLibrary({
    required super.version,
    required super.skeleton,
    required super.devices,
    required super.links,
    required super.assetRoot,
  });

  @override
  Future<String> blockFor(String relative) async {
    if (relative.isEmpty) return '';
    final file = File('sidecar/pkt_templates/$relative');
    if (!file.existsSync()) {
      throw PktBuildFailure('missing template $relative');
    }
    return xmlSafeText(await file.readAsString());
  }
}

Future<_DiskLibrary> _loadLibrary() async {
  final manifest =
      jsonDecode(
            await File('sidecar/pkt_templates/manifest.json').readAsString(),
          )
          as Map<String, dynamic>;
  return _DiskLibrary(
    version: '${manifest['version'] ?? ''}',
    skeleton: xmlSafeText(
      await File('sidecar/pkt_templates/skeleton.xml').readAsString(),
    ),
    devices: [
      for (final row in manifest['devices'] as List)
        PktTemplateDevice.fromJson(Map<String, dynamic>.from(row)),
    ],
    links: [
      for (final row in manifest['links'] as List)
        PktTemplateLink.fromJson(Map<String, dynamic>.from(row)),
    ],
    assetRoot: 'sidecar/pkt_templates',
  );
}

/// Write the authored VLAN database into every switch block.
///
/// The builder writes the VLANs into the running config, and Packet Tracer
/// replays that config; the `<VLANS>` database is also filled so the file
/// opens with the VLANs visible in `show vlan brief` before any replay.
String _withVlans(String xml, Map<int, String> vlans) {
  final rows = <String>[
    '      <VLAN name="default" number="1" rspan="0"/>',
    '      <VLAN name="fddi-default" number="1002" rspan="0"/>',
    '      <VLAN name="token-ring-default" number="1003" rspan="0"/>',
    '      <VLAN name="fddinet-default" number="1004" rspan="0"/>',
    '      <VLAN name="trnet-default" number="1005" rspan="0"/>',
    for (final entry in vlans.entries)
      '      <VLAN name="${entry.value}" number="${entry.key}" rspan="0"/>',
  ].join('\n');
  return xml.replaceAllMapped(
    RegExp(r'<VLANS>.*?</VLANS>', dotAll: true),
    (_) => '<VLANS>\n$rows\n     </VLANS>',
  );
}

Map<String, dynamic> _switchingPlan({
  required bool repair,
  required bool implicitTrunk,
}) {
  final sw1Trunk = repair && !implicitTrunk
      ? 'switchport mode trunk\n  switchport trunk allowed vlan 10\n  exit'
      : implicitTrunk
      ? 'switchport mode trunk\n  exit'
      : 'switchport mode trunk\n  switchport trunk allowed vlan 10,20\n  exit';
  final sw2Trunk = implicitTrunk
      ? 'switchport mode trunk\n  exit'
      : 'switchport mode trunk\n  switchport trunk allowed vlan 10,20\n  exit';
  String switchConfig(String name, String trunk) =>
      '''
hostname $name
!
vlan 10
 name STAFF
exit
vlan 20
 name GUEST
exit
!
interface FastEthernet0/1
 switchport mode access
 switchport access vlan 10
 exit
interface FastEthernet0/2
 switchport mode access
 switchport access vlan 20
 exit
interface FastEthernet0/24
  $trunk
end''';
  return {
    'project': 'campus-vlans',
    'layout': {
      'style': 'tree',
      'positions': {
        'SW1': [520, 160],
        'SW2': [900, 160],
        'PC-STAFF-1': [360, 380],
        'PC-GUEST-1': [560, 380],
        'PC-STAFF-2': [820, 380],
        'PC-GUEST-2': [1020, 380],
      },
    },
    'steps': [
      {
        'action': 'create_nodes',
        'nodes': [
          {
            'name': 'SW1',
            'type': 'switch',
            'model': '2960-24TT',
            'variantKey': '2960-24TT',
          },
          {
            'name': 'SW2',
            'type': 'switch',
            'model': '2960-24TT',
            'variantKey': '2960-24TT',
          },
          {'name': 'PC-STAFF-1', 'type': 'pc'},
          {'name': 'PC-GUEST-1', 'type': 'pc'},
          {'name': 'PC-STAFF-2', 'type': 'pc'},
          {'name': 'PC-GUEST-2', 'type': 'pc'},
        ],
      },
      {
        'action': 'create_links',
        'links': [
          {
            'a': 'SW1',
            'aIf': 'FastEthernet0/1',
            'b': 'PC-STAFF-1',
            'bIf': 'FastEthernet0',
            'cable': 'copper',
          },
          {
            'a': 'SW1',
            'aIf': 'FastEthernet0/2',
            'b': 'PC-GUEST-1',
            'bIf': 'FastEthernet0',
            'cable': 'copper',
          },
          {
            'a': 'SW2',
            'aIf': 'FastEthernet0/1',
            'b': 'PC-STAFF-2',
            'bIf': 'FastEthernet0',
            'cable': 'copper',
          },
          {
            'a': 'SW2',
            'aIf': 'FastEthernet0/2',
            'b': 'PC-GUEST-2',
            'bIf': 'FastEthernet0',
            'cable': 'copper',
          },
          {
            'a': 'SW1',
            'aIf': 'FastEthernet0/24',
            'b': 'SW2',
            'bIf': 'FastEthernet0/24',
            'cable': 'copper',
          },
        ],
      },
      {
        'action': 'paste_cli',
        'configs': {
          'SW1': switchConfig('SW1', sw1Trunk),
          'SW2': switchConfig('SW2', sw2Trunk),
        },
      },
      {
        'action': 'config_pcs',
        'pcs': {
          'PC-STAFF-1': {
            'ip': '192.168.10.11',
            'mask': '255.255.255.0',
            'gw': '192.168.10.1',
          },
          'PC-STAFF-2': {
            'ip': '192.168.10.12',
            'mask': '255.255.255.0',
            'gw': '192.168.10.1',
          },
          'PC-GUEST-1': {
            'ip': '192.168.20.11',
            'mask': '255.255.255.0',
            'gw': '192.168.20.1',
          },
          'PC-GUEST-2': {
            'ip': '192.168.20.12',
            'mask': '255.255.255.0',
            'gw': '192.168.20.1',
          },
        },
      },
    ],
  };
}

Map<String, dynamic> _ospfPlan() => {
  'project': 'ospf-repair',
  'layout': {
    'style': 'tree',
    'positions': {
      'R1': [420, 100],
      'R2': [820, 100],
      'SW1': [360, 260],
      'SW2': [880, 260],
      'PC1': [300, 420],
      'PC2': [940, 420],
    },
  },
  'steps': [
    {
      'action': 'create_nodes',
      'nodes': [
        {'name': 'R1', 'type': 'router', 'model': '2811', 'variantKey': '2811'},
        {'name': 'R2', 'type': 'router', 'model': '2811', 'variantKey': '2811'},
        {
          'name': 'SW1',
          'type': 'switch',
          'model': '2960-24TT',
          'variantKey': '2960-24TT',
        },
        {
          'name': 'SW2',
          'type': 'switch',
          'model': '2960-24TT',
          'variantKey': '2960-24TT',
        },
        {'name': 'PC1', 'type': 'pc'},
        {'name': 'PC2', 'type': 'pc'},
      ],
    },
    {
      'action': 'create_links',
      'links': [
        {
          'a': 'R1',
          'aIf': 'FastEthernet0/1',
          'b': 'R2',
          'bIf': 'FastEthernet0/1',
          'cable': 'copper',
        },
        {
          'a': 'R1',
          'aIf': 'FastEthernet0/0',
          'b': 'SW1',
          'bIf': 'FastEthernet0/1',
          'cable': 'copper',
        },
        {
          'a': 'SW1',
          'aIf': 'FastEthernet0/2',
          'b': 'PC1',
          'bIf': 'FastEthernet0',
          'cable': 'copper',
        },
        {
          'a': 'R2',
          'aIf': 'FastEthernet0/0',
          'b': 'SW2',
          'bIf': 'FastEthernet0/1',
          'cable': 'copper',
        },
        {
          'a': 'SW2',
          'aIf': 'FastEthernet0/2',
          'b': 'PC2',
          'bIf': 'FastEthernet0',
          'cable': 'copper',
        },
      ],
    },
    {
      'action': 'paste_cli',
      'configs': {
        'R1': '''
hostname R1
!
interface FastEthernet0/1
 ip address 10.0.0.1 255.255.255.252
 no shutdown
 exit
interface FastEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
 exit
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
 network 192.168.10.0 0.0.0.255 area 1
 exit
end''',
        'R2': '''
hostname R2
!
interface FastEthernet0/1
 ip address 10.0.0.2 255.255.255.252
 no shutdown
 exit
interface FastEthernet0/0
 ip address 192.168.20.1 255.255.255.0
 no shutdown
 exit
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
 network 192.168.20.0 0.0.0.255 area 0
 exit
end''',
      },
    },
    {
      'action': 'config_pcs',
      'pcs': {
        'PC1': {
          'ip': '192.168.10.10',
          'mask': '255.255.255.0',
          'gw': '192.168.10.1',
        },
        'PC2': {
          'ip': '192.168.20.10',
          'mask': '255.255.255.0',
          'gw': '192.168.20.1',
        },
      },
    },
  ],
};

Map<String, dynamic> _dhcpPlan({required bool broken}) => {
  'project': 'branch-dhcp',
  'layout': {
    'style': 'tree',
    'positions': {
      'R1': [620, 120],
      'SW1': [620, 300],
      'PC1': [440, 460],
      'PC2': [800, 460],
    },
  },
  'steps': [
    {
      'action': 'create_nodes',
      'nodes': [
        {'name': 'R1', 'type': 'router', 'model': '2811', 'variantKey': '2811'},
        {
          'name': 'SW1',
          'type': 'switch',
          'model': '2960-24TT',
          'variantKey': '2960-24TT',
        },
        {'name': 'PC1', 'type': 'pc'},
        {'name': 'PC2', 'type': 'pc'},
      ],
    },
    {
      'action': 'create_links',
      'links': [
        {
          'a': 'R1',
          'aIf': 'FastEthernet0/0',
          'b': 'SW1',
          'bIf': 'FastEthernet0/1',
          'cable': 'copper',
        },
        {
          'a': 'SW1',
          'aIf': 'FastEthernet0/2',
          'b': 'PC1',
          'bIf': 'FastEthernet0',
          'cable': 'copper',
        },
        {
          'a': 'SW1',
          'aIf': 'FastEthernet0/3',
          'b': 'PC2',
          'bIf': 'FastEthernet0',
          'cable': 'copper',
        },
      ],
    },
    {
      'action': 'paste_cli',
      'configs': {
        'R1':
            '''
hostname R1
!
interface FastEthernet0/0
 ip address 192.168.50.1 255.255.255.0
 no shutdown
 exit
ip dhcp pool BRANCH
 network 192.168.50.0 255.255.255.0
 default-router ${broken ? '192.168.60.1' : '192.168.50.1'}
 dns-server 192.168.50.1
 exit
end''',
      },
    },
    {
      'action': 'config_pcs',
      'pcs': {
        'PC1': {'dhcp': 'true'},
        if (!broken) 'PC2': {'dhcp': 'true'},
        if (broken)
          'PC2': {
            'ip': '192.168.50.77',
            'mask': '255.255.255.0',
            'gw': '192.168.50.1',
          },
      },
    },
  ],
};

Future<Uint8List> _build(
  _DiskLibrary library,
  Map<String, dynamic> plan,
  Map<int, String> vlans,
) async {
  final built = await buildPkt(
    plan: plan,
    library: library,
    project: '${plan['project']}',
  );
  for (final warning in built.warnings) {
    stdout.writeln('  warning: $warning');
  }
  return encryptPkt(_withVlans(built.xml, vlans));
}

void _write(String path, Uint8List bytes) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes);
  stdout.writeln('  $path (${bytes.length} bytes)');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('author the graded-lab starter and solution files', () async {
    final library = await _loadLibrary();
    const vlans = {10: 'STAFF', 20: 'GUEST'};

    stdout.writeln('trunk-repair starter (SW1 trunk omits VLAN 20):');
    _write(
      'assets/labs/starter-trunk-repair.pkt',
      await _build(
        library,
        _switchingPlan(repair: true, implicitTrunk: false),
        vlans,
      ),
    );

    stdout.writeln('trunk correct (explicit allow-list 10,20):');
    _write(
      'test/fixtures/labs/trunk-correct.pkt',
      await _build(
        library,
        _switchingPlan(repair: false, implicitTrunk: false),
        vlans,
      ),
    );

    stdout.writeln('trunk correct (implicit all-VLAN trunk):');
    _write(
      'test/fixtures/labs/trunk-implicit-all.pkt',
      await _build(
        library,
        _switchingPlan(repair: false, implicitTrunk: true),
        vlans,
      ),
    );

    stdout.writeln('ospf starter (R1 LAN advertised in area 1):');
    _write(
      'assets/labs/starter-ospf-area.pkt',
      await _build(library, _ospfPlan(), const {}),
    );

    stdout.writeln('ospf correct (everything in area 0):');
    final fixed = _ospfPlan();
    ((fixed['steps'] as List)[2] as Map)['configs'] = {
      'R1': '''
hostname R1
!
interface FastEthernet0/1
 ip address 10.0.0.1 255.255.255.252
 no shutdown
 exit
interface FastEthernet0/0
 ip address 192.168.10.1 255.255.255.0
 no shutdown
 exit
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
 network 192.168.10.0 0.0.0.255 area 0
 exit
end''',
      'R2': '''
hostname R2
!
interface FastEthernet0/1
 ip address 10.0.0.2 255.255.255.252
 no shutdown
 exit
interface FastEthernet0/0
 ip address 192.168.20.1 255.255.255.0
 no shutdown
 exit
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
 network 192.168.20.0 0.0.0.255 area 0
 exit
end''',
    };
    _write(
      'test/fixtures/labs/ospf-correct.pkt',
      await _build(library, fixed, const {}),
    );

    stdout.writeln('dhcp correct:');
    _write(
      'test/fixtures/labs/dhcp-correct.pkt',
      await _build(library, _dhcpPlan(broken: false), const {}),
    );

    stdout.writeln('dhcp incomplete (wrong gateway, one static PC):');
    _write(
      'test/fixtures/labs/dhcp-incomplete.pkt',
      await _build(library, _dhcpPlan(broken: true), const {}),
    );
  });
}
