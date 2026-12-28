import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/device_cli_simulator.dart';
import 'device_cli_parity_expansion_test.dart' show buildIntent;

void main() {
  for (final peer in ['R1', 'R2']) {
    for (final scenario in [
      'passive-interface Gi0/1',
      'passive-interface default',
      'shutdown',
    ]) {
      test('$peer $scenario suppresses neighbors after save and reload', () {
        final s = DeviceCliSession(
          intent: buildIntent(routing: 'ospf'),
          deviceName: peer,
        );
        for (final c in [
          'enable',
          'conf t',
          scenario == 'shutdown' ? 'interface Gi0/1' : 'router ospf 1',
        ]) {
          s.handle(c);
        }
        final updated = s.handle(scenario).updatedIntent!;
        final plan = NetworkIntent.fromJson(updated.toJson());
        final observer = DeviceCliSession(intent: plan, deviceName: 'R1')
          ..handle('enable');
        final neighbors = observer
            .handle('show ip ospf neighbor')
            .lines
            .join(' ');
        expect(neighbors, isNot(contains('FULL/')));
        expect(
          neighbors,
          contains(
            scenario == 'shutdown' ? 'administratively down' : 'passive',
          ),
        );
        final restored = s
            .handle(
              scenario == 'shutdown'
                  ? 'no shutdown'
                  : 'no passive-interface Gi0/1',
            )
            .updatedIntent!;
        final other = DeviceCliSession(intent: restored, deviceName: 'R1')
          ..handle('enable');
        expect(
          other.handle('show ip ospf neighbor').lines.join(' '),
          contains('FULL/'),
        );
      });
    }
  }
}
