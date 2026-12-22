import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/saved_plan_fields.dart';

NetworkIntent plan({
  required String cable,
  required int vlan,
  required bool down,
  required String psk,
  required String description,
  required int nextHop,
  required int x,
  bool reverse = false,
}) => NetworkIntent.fromJson({
  'projectName': 'Field review',
  'nodes': [
    {'name': 'R1', 'type': 'router'},
    {'name': 'SW1', 'type': 'switch'},
  ],
  'links': [
    {
      'a': reverse ? 'SW1' : 'R1',
      'aIf': reverse ? 'Gi0/2' : 'Gi0/1',
      'b': reverse ? 'R1' : 'SW1',
      'bIf': reverse ? 'Gi0/1' : 'Gi0/2',
      'cable': cable,
    },
  ],
  'vlans': [10, 20],
  'layout': {
    'R1': {'x': x, 'y': 120},
  },
  'notes': [description],
  'interfaces': [
    {
      'device': 'SW1',
      'iface': 'Gi0/2',
      'mode': 'trunk',
      'nativeVlan': vlan,
      'shutdown': down,
      'description': description,
    },
  ],
  'routingInstances': [
    {
      'device': 'R1',
      'protocol': 'static',
      'staticRoutes': [
        {
          'prefix': '203.0.113.0',
          'prefixLength': 24,
          'nextHop': '192.0.2.$nextHop',
        },
      ],
    },
  ],
  'wirelessProfiles': [
    {'device': 'AP1', 'ssid': 'Study', 'security': 'wpa2', 'psk': psk},
  ],
});

void main() {
  test(
    'exact saved fields compare safely instead of a topology count only',
    () {
      final first = plan(
        cable: 'straight',
        vlan: 10,
        down: false,
        psk: 'never-log-this-A',
        description: 'private-description-A',
        nextHop: 1,
        x: 100,
      );
      final second = plan(
        cable: 'crossover',
        vlan: 20,
        down: true,
        psk: 'never-log-this-B',
        description: 'private-description-B',
        nextHop: 2,
        x: 150,
        reverse: true,
      );
      final changes = compareSavedPlanFields(first, second);
      expect(changes, hasLength(5));
      expect(
        changes,
        contains((
          label: 'Cable › R1 Gi0/1 ↔ SW1 Gi0/2 › cable',
          before: 'straight',
          after: 'crossover',
        )),
      );
      expect(
        changes,
        contains((
          label: 'Interface › SW1 / Gi0/2 › nativeVlan',
          before: '10',
          after: '20',
        )),
      );
      expect(
        changes,
        contains((
          label: 'Interface › SW1 / Gi0/2 › shutdown',
          before: 'false',
          after: 'true',
        )),
      );
      expect(
        changes.any(
          (row) => row.label.endsWith('nextHop') && row.after == '192.0.2.2',
        ),
        isTrue,
      );
      expect(
        changes.any(
          (row) => row.label.endsWith('R1 › x') && row.after == '150.0',
        ),
        isTrue,
      );
      expect(changes.toString(), isNot(contains('never-log')));
      expect(changes.toString(), isNot(contains('private-description')));
      expect(compareSavedPlanFields(first, first), isEmpty);
    },
  );
}
