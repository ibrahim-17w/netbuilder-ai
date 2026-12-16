// A small but complete Packet Tracer reference tree, written to a
// temporary directory, for the tests that exercise the readers, the ratchet
// and the replay without the real captures.
//
// It follows the contract: a manifest that lists every capture, a topology
// save, a UI capture with its shot and its raw source, a CLI capture plan,
// raw transcripts, device captures with help, show, exec and config entries,
// and the two inventories. The device captures are shaped like real ones; the
// lines are illustrative, not recorded from Packet Tracer.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Writes the sample Packet Tracer reference tree.
class PtSampleTree {
  PtSampleTree._();

  static const topologyId = 'ospf-correct';

  /// A real save already in the repository, copied in as the sample topology.
  /// It holds R1, R2 (2811), SW1, SW2 (2960-24TT) and PC1, PC2.
  static const labSource = 'test/fixtures/labs/ospf-correct.pkt';

  /// A `--dart-define` that makes the replay test leave its sample tree on
  /// disk at [keepRoot], for running the real gate files and the baseline
  /// tool against it:
  ///
  ///   flutter test test/pt_reference_replay_test.dart \
  ///     --dart-define=PT_REFERENCE_KEEP_SAMPLE=true
  static const keepDefine = 'PT_REFERENCE_KEEP_SAMPLE';

  /// The devices with a sample CLI capture.
  static const devices = ['PC1', 'R1', 'SW1'];

  static Directory keepRoot() => Directory(
    p.join(Directory.systemTemp.path, 'netbuilder_pt_reference_sample'),
  );

  /// Writes the whole tree under [root], replacing an earlier sample there.
  /// Refuses to touch a directory that holds any other fixture tree.
  static Directory write(Directory root) {
    final save = File(labSource);
    if (!save.existsSync()) {
      throw StateError(
        '$labSource is not there; the tests read it from the project root.',
      );
    }
    final existing = File(p.join(root.path, 'manifest.json'));
    if (existing.existsSync() &&
        !existing.readAsStringSync().contains(_sampleMarker)) {
      throw StateError(
        '${root.path} already holds a fixture tree that is not the sample; '
        'refusing to replace it.',
      );
    }
    if (root.existsSync()) root.deleteSync(recursive: true);
    _json(root, 'manifest.json', manifest);
    _copy(save, root, 'topologies/$topologyId.pkt');
    _json(root, 'cli/capture-plan.json', capturePlan);
    for (final device in devices) {
      _json(root, 'cli/$topologyId/$device.json', captureOf(device));
    }
    _text(root, 'cli/raw/$topologyId-R1.txt', _rawTranscript);
    _json(root, 'ui/main-window.json', mainWindow);
    _bytes(root, 'ui/shots/main-window.png', _stubPng);
    _text(root, 'ui/raw/main-window.txt', _rawAccessibilityDump);
    _json(root, 'inventory/commands.json', commandInventory);
    _json(root, 'inventory/features.json', featureInventory);
    _json(root, 'simulation/ping-pc1-pc2.json', pingSimulation);
    return root;
  }

  static Map<String, Object?> captureOf(String device) => switch (device) {
    'R1' => routerCapture,
    'SW1' => switchCapture,
    'PC1' => pcCapture,
    _ => throw ArgumentError('no sample capture for $device'),
  };

  /// Every kind of capture the manifest lists, once each.
  static Map<String, Object?> get manifest => {
    'schema': 1,
    'capturedAt': '2026-12-13',
    'purpose': _sampleMarker,
    'topologies': [
      {
        'id': topologyId,
        'file': 'topologies/$topologyId.pkt',
        'devices': ['R1', 'R2', 'SW1', 'SW2', 'PC1', 'PC2'],
      },
    ],
    'captures': {
      'inventory': [
        {'file': 'inventory/commands.json'},
        {'file': 'inventory/features.json'},
      ],
      'ui': [
        {'file': 'ui/main-window.json'},
      ],
      'cli': [
        {'file': 'cli/capture-plan.json'},
        for (final device in devices) {'file': 'cli/$topologyId/$device.json'},
      ],
      'simulation': [
        {'file': 'simulation/ping-pc1-pc2.json'},
      ],
    },
  };

  /// The command plan the captures were made from. It is listed like a
  /// capture but is not one, so nothing checks its shape.
  static Map<String, Object?> get capturePlan => {
    'schema': 1,
    'topology': topologyId,
    'commands': [
      {
        'device': 'R1',
        'mode': 'privileged',
        'commands': ['show ip interface brief'],
      },
    ],
  };

  static Map<String, Object?> get routerCapture => {
    'schema': 1,
    'topology': topologyId,
    'device': 'R1',
    'deviceClass': 'Router',
    'model': '2811',
    'image': '15.1(4)M4',
    'entries': [
      // Packet Tracer's help list; the app's help is laid out its own way.
      {
        'kind': 'help',
        'at': <String>[],
        'mode': 'user',
        'command': '?',
        'lines': [
          'Exec commands:',
          '  connect         Open a terminal connection',
          '  disable         Turn off privileged commands',
          '  enable          Turn on privileged commands',
        ],
      },
      // `enable` prints nothing in Packet Tracer and nothing in the app.
      {
        'kind': 'exec',
        'at': <String>[],
        'mode': 'user',
        'command': 'enable',
        'lines': <String>[],
      },
      // The real table lists the model's ports and ends with a blank line.
      {
        'kind': 'show',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'show ip interface brief',
        'lines': [
          'Interface              IP-Address      OK? Method Status                Protocol',
          'FastEthernet0/0        192.168.10.1    YES manual up                    up',
          'FastEthernet0/1        10.0.0.1        YES manual up                    up',
          '',
        ],
      },
      // IOS announces config mode; the app prints nothing.
      {
        'kind': 'exec',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'configure terminal',
        'lines': [
          'Enter configuration commands, one per line.  End with CNTL/Z.',
        ],
      },
      // Config entries are read but not replayed in v1.
      {
        'kind': 'config',
        'at': ['enable', 'configure terminal'],
        'mode': 'config',
        'command': 'hostname R1-Core',
        'lines': <String>[],
      },
      {
        'kind': 'config',
        'at': ['enable', 'configure terminal', 'interface FastEthernet0/0'],
        'mode': 'config-if',
        'command': 'ip address 192.168.10.1 255.255.255.0',
        'lines': <String>[],
      },
      // `end` prints nothing on both sides.
      {
        'kind': 'exec',
        'at': ['enable', 'configure terminal'],
        'mode': 'config',
        'command': 'end',
        'lines': <String>[],
      },
      // Captured with the terminal's blank line under the command. Trailing
      // whitespace and trailing blank lines are ignored, so this matches;
      // strictly it does not.
      {
        'kind': 'exec',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'exit',
        'lines': ['  '],
      },
      // The last line is one the app can never print, so the sample always
      // has a miss for the gate to report.
      {
        'kind': 'show',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'show ip route ospf',
        'lines': [
          'Codes: L - local, C - connected, S - static, R - RIP, M - mobile, B - BGP',
          'PT-REFERENCE-SAMPLE: a line the app does not print',
        ],
      },
    ],
  };

  static Map<String, Object?> get switchCapture => {
    'schema': 1,
    'topology': topologyId,
    'device': 'SW1',
    'deviceClass': 'Switch',
    'model': '2960-24TT',
    'image': '15.0(2)SE4',
    'entries': [
      {
        'kind': 'help',
        'at': ['enable'],
        'mode': 'privileged',
        'command': '?',
        'lines': [
          'Privileged Exec commands:',
          '  show      Show running system information',
        ],
      },
      {
        'kind': 'exec',
        'at': <String>[],
        'mode': 'user',
        'command': 'enable',
        'lines': <String>[],
      },
      {
        'kind': 'show',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'show vlan brief',
        'lines': [
          'VLAN Name                             Status    Ports',
          '---- -------------------------------- --------- -------------------------------',
          '1    default                          active    Fa0/1, Fa0/2',
          '10   STAFF                            active    ',
          '20   GUEST                            active    ',
        ],
      },
      {
        'kind': 'show',
        'at': ['enable'],
        'mode': 'privileged',
        'command': 'show interfaces trunk',
        'lines': [
          'Port        Mode         Encapsulation  Status        Native vlan',
          'Fa0/24      on           802.1q         trunking      1',
        ],
      },
    ],
  };

  static Map<String, Object?> get pcCapture => {
    'schema': 1,
    'topology': topologyId,
    'device': 'PC1',
    'deviceClass': 'Pc',
    'model': 'PC-PT',
    'image': null,
    'entries': [
      {
        'kind': 'exec',
        'at': <String>[],
        'mode': 'command-prompt',
        'command': 'ipconfig',
        'lines': [
          'FastEthernet0 Connection:(default port)',
          '',
          '   Connection-specific DNS Suffix..: ',
          '   Link-local IPv6 Address.........: FE80::290:CFF:FE45:B201',
          '   IPv6 Address....................: 2001:DB8:ACAD:1::3',
          '   IPv4 Address....................: 192.168.10.10',
          '   Subnet Mask.....................: 255.255.255.0',
          '   Default Gateway.................: 192.168.10.1',
        ],
      },
      {
        'kind': 'exec',
        'at': <String>[],
        'mode': 'command-prompt',
        'command': 'ping 192.168.20.10',
        'lines': [
          'Pinging 192.168.20.10 with 32 bytes of data:',
          'Request timed out.',
          'Reply from 192.168.20.10: bytes=32 time=2ms TTL=126',
          'Reply from 192.168.20.10: bytes=32 time=1ms TTL=126',
          'Ping statistics for 192.168.20.10:',
          '    Packets: Sent = 3, Received = 2, Lost = 1 (33% loss),',
        ],
      },
      {
        'kind': 'help',
        'at': <String>[],
        'mode': 'command-prompt',
        'command': '?',
        'lines': [
          "'?' is not recognized as an internal or external command,",
          'operable program or batch file.',
        ],
      },
      {
        'kind': 'exec',
        'at': <String>[],
        'mode': 'command-prompt',
        'command': 'arp -a',
        'lines': [
          'Interface: 192.168.10.10 --- 0x2',
          '  Internet Address      Physical Address      Type',
          '  192.168.10.1          0001.6458.c501        dynamic',
        ],
      },
    ],
  };

  static Map<String, Object?> get mainWindow => {
    'schema': 1,
    'id': 'main-window',
    'title': 'Cisco Packet Tracer',
    'reach': 'Started from the desktop shortcut; no file open.',
    'shot': 'shots/main-window.png',
    'elements': [
      {'kind': 'menu', 'title': 'File', 'value': ''},
      {'kind': 'toolbar_button', 'title': null, 'value': 'Select'},
      {'kind': 'workspace', 'title': 'Logical Workspace', 'value': ''},
    ],
  };

  static Map<String, Object?> get commandInventory => {
    'schema': 1,
    'source': 'Packet Tracer 9.0.0 bundled local help',
    'references': [
      {
        'command': 'show ip interface brief',
        'modes': ['privileged'],
      },
    ],
    'modeNames': ['user', 'privileged', 'global config'],
    'totalCommands': 1,
    'uniqueCommands': 1,
  };

  static Map<String, Object?> get featureInventory => {
    'schema': 1,
    'source': 'Packet Tracer 9.0.0 bundled local help',
    'pages': [
      {
        'title': 'Logical Workspace',
        'sections': ['Workspace', 'Devices'],
      },
    ],
    'shortcuts': [
      {'keys': 'Ctrl+S', 'action': 'Save'},
    ],
    'tables': <Object?>[],
    'areas': <Object?>[],
    'totals': {'pages': 1, 'shortcuts': 1},
  };

  static Map<String, Object?> get pingSimulation => {
    'schema': 1,
    'title': 'PC1 pings PC2 across the OSPF network',
    'source': 'PC1',
    'target': 'PC2',
    'pduMode': 'ping',
    'result': 'successful',
  };

  /// What the sample's manifest says about itself, so no other tree is ever
  /// mistaken for it.
  static const _sampleMarker = 'Sample tree for the parity harness tests';

  static const _rawTranscript = '''
R1>enable
R1#show ip interface brief
Interface              IP-Address      OK? Method Status                Protocol
''';

  static const _rawAccessibilityDump = '''
window "Cisco Packet Tracer"
  menu "File"
  toolbar_button ""
  workspace "Logical Workspace"
''';

  /// The PNG signature and little else: only the file's existence matters.
  static final Uint8List _stubPng = Uint8List.fromList([
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ]);

  static void _json(
    Directory root,
    String relative,
    Map<String, Object?> document,
  ) {
    final file = _create(root, relative);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(document)}\n',
    );
  }

  static void _text(Directory root, String relative, String text) {
    _create(root, relative).writeAsStringSync(text);
  }

  static void _bytes(Directory root, String relative, List<int> bytes) {
    _create(root, relative).writeAsBytesSync(bytes);
  }

  static void _copy(File source, Directory root, String relative) {
    source.copySync(_create(root, relative).path);
  }

  static File _create(Directory root, String relative) {
    final file = File(p.joinAll([root.path, ...relative.split('/')]));
    file.parent.createSync(recursive: true);
    return file;
  }
}
