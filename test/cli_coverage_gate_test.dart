import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

/// Measures how much of Packet Tracer's own command vocabulary the device
/// CLI answers, using the checked-in PT 9.0.0 command reference.
///
/// The unit is a command's first keyword per PT mode, not its full syntax:
/// `ip`, `show`, `snmp-server`. A keyword counts as covered when the
/// session's typing assist knows it (partial or valid), so a whole family
/// can be missing (for example `aaa`) and show up on its own line in the
/// report instead of hiding behind the commands that are implemented.
///
/// The report lands in build/cli-coverage.txt. The floor pins today's
/// coverage; adding commands raises the number, never lowers the gate.
NetworkIntent buildIntent() => NetworkIntent(
  projectName: 'cli-coverage',
  nodes: const [
    NetNode(name: 'R1', type: 'router', model: '2911'),
    NetNode(name: 'SW1', type: 'switch', model: '2960'),
    NetNode(name: 'PC1', type: 'pc', model: 'PC-PT'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'Gi0/0', b: 'SW1', bIf: 'Fa0/1'),
    NetLink(a: 'SW1', aIf: 'Fa0/2', b: 'PC1', bIf: 'f0'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'Gi0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
  ],
  routing: 'none',
);

DeviceCliSession sessionIn(String group) {
  final s = DeviceCliSession(intent: buildIntent(), deviceName: 'R1');
  switch (group) {
    case 'privileged':
      s.handle('enable');
    case 'config':
      s.handle('enable');
      s.handle('configure terminal');
    case 'interface':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('interface Gi0/0');
    case 'vlan':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('vlan 10');
    case 'router':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('router ospf 1');
    case 'line':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('line con 0');
    case 'dhcp':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip dhcp pool LAB');
    case 'acl':
      s.handle('enable');
      s.handle('configure terminal');
      s.handle('ip access-list extended LAB');
  }
  return s;
}

/// The PT modes this simulator serves, mapped onto the session mode that
/// answers their commands.
const modeGroups = {
  'User EXEC Mode': 'user',
  'Privileged EXEC Mode': 'privileged',
  'Global Configuration Mode': 'config',
  'Ethernet Interface Mode': 'interface',
  'Serial Interface Mode': 'interface',
  'Loopback Interface Mode': 'interface',
  'Port Channel Interface Mode': 'interface',
  'VLAN Configuration Mode': 'vlan',
  'OSPF Routing Protocol Mode': 'router',
  'RIP Routing Protocol Mode': 'router',
  'EIGRP Routing Protocol Mode': 'router',
  'BGP Routing Protocol Mode': 'router',
  'Console Terminal Line Mode': 'line',
  'Standard Asynchronous Line Mode': 'line',
  'Virtual Terminal Line Mode': 'line',
  'DHCP Pool Configuration Mode': 'dhcp',
  'Access-List Mode': 'acl',
};

String? keywordOf(String command) {
  final text = command.trim();
  if (text.isEmpty) return null;
  final first = text.split(RegExp(r'\s+')).first;
  if (first.startsWith('<') || first.startsWith('{') || first.contains('|')) {
    return null;
  }
  final lower = first.toLowerCase();
  if (!RegExp(r'^[a-z][a-z0-9:.\-]*$').hasMatch(lower)) return null;
  // The reference writes placeholder words in capitals (WORD, LINE, NAME).
  if (first == first.toUpperCase()) return null;
  return lower;
}

void main() {
  test('PT command keyword coverage is measured and gated', () {
    final raw = File(
      'test/fixtures/pt_reference/inventory/commands.json',
    ).readAsStringSync();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final commands = (data['commands'] as List).cast<String>();
    final reference =
        (data['references'] as List).first as Map<String, dynamic>;
    final modes = {
      for (final entry in reference['modes'] as List)
        (entry as Map)['name'] as String: (entry['commands'] as List)
            .cast<int>(),
    };

    final byGroup = <String, Set<String>>{};
    for (final mode in modeGroups.entries) {
      final indexes = modes[mode.key];
      if (indexes == null) continue;
      final words = byGroup.putIfAbsent(mode.value, () => <String>{});
      for (final index in indexes) {
        final word = keywordOf(commands[index]);
        if (word != null) words.add(word);
      }
    }

    final report = StringBuffer()
      ..writeln('CLI keyword coverage against Packet Tracer 9.0.0')
      ..writeln('source: ${data['source']}')
      ..writeln('unit: the first keyword of each command, per mode')
      ..writeln('');

    // Measured on this tree. Each floor only rises: a removed command
    // family fails the gate instead of quietly shrinking coverage.
    const floors = <String, int>{
      'acl': 6,
      'config': 49,
      'dhcp': 7,
      'interface': 33,
      'line': 20,
      'privileged': 34,
      'router': 21,
      'user': 13,
      'vlan': 4,
    };
    var total = 0;
    var covered = 0;
    for (final group in byGroup.keys.toList()..sort()) {
      final words = byGroup[group]!.toList()..sort();
      final session = sessionIn(group);
      final missing = <String>[];
      var hit = 0;
      for (final word in words) {
        if (session.assess(word).state == CliTyping.invalid) {
          missing.add(word);
        } else {
          hit++;
        }
      }
      total += words.length;
      covered += hit;
      expect(
        hit,
        greaterThanOrEqualTo(floors[group] ?? 0),
        reason: 'keyword coverage dropped in $group',
      );
      final percent = words.isEmpty ? 0 : hit * 100 ~/ words.length;
      report.writeln('${group.padRight(12)} $hit/${words.length}  $percent%');
      if (missing.isNotEmpty) {
        report.writeln('  missing: ${missing.join(', ')}');
      }
    }
    report
      ..writeln('')
      ..writeln('Overall      $covered/$total');
    final percent = total == 0 ? 0 : covered * 100 ~/ total;
    report.writeln('Overall      $percent%');

    Directory('build').createSync(recursive: true);
    File('build/cli-coverage.txt').writeAsStringSync(report.toString());

    // The floor pins today's measured reach (187/187 after the user EXEC
    // client commands landed). Raise it when a family lands.
    expect(total, greaterThan(0));
    expect(covered, greaterThanOrEqualTo(187));
    expect(percent, greaterThanOrEqualTo(100));
  });

  test('user EXEC client commands are accepted and answer from the plan', () {
    final user = sessionIn('user');
    expect(user.assess('connect 192.168.1.1').state, CliTyping.valid);
    expect(user.assess('telnet R1').state, CliTyping.valid);
    expect(user.assess('ssh 192.168.1.1').state, CliTyping.valid);
    expect(user.assess('disconnect').state, CliTyping.valid);
    expect(user.assess('resume 1').state, CliTyping.valid);
    expect(user.assess('terminal length 0').state, CliTyping.valid);

    expect(user.handle('terminal length 0').lines, isEmpty);
    expect(user.handle('disconnect').lines.single, contains('No active'));
    expect(user.handle('resume').lines.single, contains('No active'));
    final reach = user.handle('telnet PC1').lines;
    expect(reach.first, startsWith('Trying 192.168.1.10'));
    expect(reach.join('\n'), contains('Open'));
    final unknown = user.handle('ssh nowhere').lines;
    expect(unknown.join('\n'), contains('Unknown command or computer name'));

    // The privileged side of `disconnect` exists too.
    final priv = sessionIn('privileged');
    expect(priv.assess('disconnect').state, CliTyping.valid);
  });

  test('the ACL, DHCP pool and interface-range families are accepted', () {
    final config = sessionIn('config');
    expect(config.assess('access-list 10 permit any').state, CliTyping.valid);
    expect(config.assess('ip access-list extended LAB').state, CliTyping.valid);
    expect(config.assess('interface range Fa0/1 - 5').state, CliTyping.valid);
    expect(config.assess('ip dhcp pool LAB').state, CliTyping.valid);

    final dhcp = sessionIn('dhcp');
    expect(
      dhcp.assess('network 192.168.1.0 255.255.255.0').state,
      CliTyping.valid,
    );
    expect(dhcp.assess('default-router 192.168.1.1').state, CliTyping.valid);
    expect(dhcp.assess('lease 7').state, CliTyping.valid);

    final acl = sessionIn('acl');
    expect(acl.assess('permit any').state, CliTyping.valid);
    expect(acl.assess('deny host 10.0.0.1').state, CliTyping.valid);
  });
}
