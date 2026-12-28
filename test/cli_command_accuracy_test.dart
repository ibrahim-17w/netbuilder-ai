import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';

DeviceCliSession _session(String name) {
  final s = DeviceCliSession(
    intent: const NetworkIntent(
      projectName: 'local CLI lab',
      nodes: [
        NetNode(name: 'SW1', type: 'switch', model: '2960-24TT'),
        NetNode(name: 'R1', type: 'router', model: '2911'),
      ],
    ),
    deviceName: name,
  );
  s.handle('enable');
  s.handle('configure terminal');
  return s;
}

void main() {
  test('range shutdown and no shutdown persist all selected switch ports', () {
    final s = _session('SW1');
    expect(s.handle('interface range Fa0/1 - 3, Gi0/1').lines, isEmpty);
    final updated = s.handle('shutdown').updatedIntent;
    expect(updated, isNotNull);
    for (final port in ['Fa0/1', 'Fa0/2', 'Fa0/3', 'Gi0/1']) {
      expect(
        updated!.interfaceConfigFor('SW1', port)?.shutdown,
        isTrue,
        reason: port,
      );
    }
    expect(updated!.interfaceConfigFor('SW1', 'Fa0/4'), isNull);
    final enabled = s.handle('no shutdown').updatedIntent;
    expect(
      enabled!.interfaces.every((config) => config.shutdown == false),
      isTrue,
    );
  });

  test('invalid range leaves mode and interfaces unchanged', () {
    final s = _session('SW1');
    final initial = s.prompt;
    expect(
      s.handle('interface range Fa0/23 - 25').lines.join(' '),
      contains('Invalid or unavailable interface range'),
    );
    expect(s.prompt, initial);
    expect(s.intent.interfaces, isEmpty);
    expect(s.handle('shutdown').updatedIntent, isNull);
  });

  test(
    'router typo leaves configuration mode and does not mutate the plan',
    () {
      final s = _session('R1');
      final initial = s.prompt;
      final reply = s.handle('router osfp 1');
      expect(reply.lines.join(' '), contains('Unsupported routing protocol'));
      expect(reply.updatedIntent, isNull);
      expect(s.prompt, initial);
      expect(s.intent.routingInstances, isEmpty);
    },
  );

  test('one-argument RIP network is complete and stored', () {
    final s = _session('R1');
    expect(s.handle('router rip').lines, isEmpty);
    expect(s.assess('network 10.0.0.0').state, CliTyping.valid);
    final change = s.handle('network 10.0.0.0');
    expect(change.updatedIntent?.routingInstances.single.networks, [
      '10.0.0.0',
    ]);
    expect(s.handle('network 10.0.0.999').updatedIntent, isNull);
  });

  test('multilayer switch can show its VLANs', () {
    final s = DeviceCliSession(
      intent: const NetworkIntent(
        projectName: 'local multilayer lab',
        nodes: [
          NetNode(name: 'MLS1', type: 'multilayer switch', model: '3560-24PS'),
        ],
      ),
      deviceName: 'MLS1',
    );
    s.handle('enable');
    expect(s.handle('show vlan brief').lines.join(' '), contains('VLAN'));
    expect(s.handle('show vlan').lines.join(' '), isNot(contains('solely')));
  });
}
