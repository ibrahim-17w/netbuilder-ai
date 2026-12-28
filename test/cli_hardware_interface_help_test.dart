import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'package:net_builder/services/packet_tracer/catalog.dart';

DeviceCliSession session(
  String model, {
  List<String> modules = const [],
  String? pin,
  bool link = false,
}) => DeviceCliSession(
  intent: NetworkIntent(
    projectName: 'ports',
    nodes: [
      NetNode(
        name: 'R1',
        type: 'router',
        model: model,
        modules: modules,
        variantKey: pin,
      ),
      const NetNode(name: 'Peer', type: 'router', model: '1841'),
    ],
    links: link
        ? const [
            NetLink(a: 'R1', aIf: 'Serial0/2/0', b: 'Peer', bIf: 'Serial0/1/0'),
          ]
        : const [],
    addressing: const [],
    routing: 'none',
  ),
  deviceName: 'R1',
);

void config(DeviceCliSession s) {
  s.handle('enable');
  s.handle('configure terminal');
}

void main() {
  test(
    'config-mode help and Tab expose the selected chassis, not every variant',
    () {
      final s = session('1841');
      expect(s.draftCompletions('interface fa'), isEmpty);
      config(s);
      expect(s.draftCompletions('int fa'), [
        'FastEthernet0/0',
        'FastEthernet0/1',
      ]);
      expect(s.draftCompletions('int se'), isEmpty);
      expect(
        s.handle('int range Serial0/0/0 - 1').lines.join(' '),
        contains('Invalid or unavailable interface range'),
      );
      expect(
        s.handle('interface Fa?').lines.join(' '),
        contains('FastEthernet0/1'),
      );
      expect(
        s.handle('interface ?').lines.join(' '),
        isNot(contains('Serial')),
      );
      expect(s.assess('int Fa0/1').state, CliTyping.valid);
      expect(s.handle('int FastEthernet 0/1').lines, isEmpty);
      expect(s.prompt, contains('config-if'));
    },
  );
  test(
    'unavailable selected port is rejected without a mode or intent change',
    () {
      final s = session('1941');
      config(s);
      final before = s.intent;
      final reply = s.handle('interface Fa0/99');
      expect(reply.lines.join(' '), contains("1941"));
      expect(reply.updatedIntent, isNull);
      expect(s.intent, same(before));
      expect(s.prompt, endsWith('(config)#'));
      expect(s.assess('interface Fa0/99').state, CliTyping.invalid);
      expect(s.handle('interface Gi0/0.20').lines, isEmpty);
      expect(s.handle('interface Loopback2').lines, isEmpty);
    },
  );
  test(
    'serial module or an explicit plan connection supplies separate evidence',
    () {
      final s = session('1841', modules: ['HWIC-2T']);
      config(s);
      expect(s.draftCompletions('int s0/0'), ['Serial0/0/0', 'Serial0/0/1']);
      expect(s.handle('int Serial0/0/1').lines, isEmpty);
      final pin = PacketTracerCatalog.instance
          .device('1841')!
          .variants
          .firstWhere(
            (v) => v.modules.length == 1 && v.modules.single == 'WIC-2T',
          )
          .key;
      final pinned = session('1841', pin: pin);
      config(pinned);
      expect(pinned.draftCompletions('int se'), ['Serial0/1/0', 'Serial0/1/1']);
      final unlisted = session('custom-router', link: true);
      config(unlisted);
      expect(unlisted.draftCompletions('int se'), ['Serial0/2/0']);
      expect(unlisted.handle('int Serial0/2/0').lines, isEmpty);
      expect(
        unlisted.handle('int Serial0/2/1').lines.join(' '),
        contains('not recorded'),
      );
    },
  );
}
