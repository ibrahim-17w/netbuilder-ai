import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';
import 'package:net_builder/services/saved_lab_inventory_wording.dart';

void main() {
  test(
    'read-only wordings never swallow edits, unrelated definitions, or unknown targets',
    () {
      for (final s in [
        'add two computers then list the boxes',
        'remove a cable then list devices',
        'set PC1 to automatic',
        'غيرلي عنوان PC1 وفرجيني عناوين الأجهزة',
        'list the cables on SW99',
        'what is a trunk',
        'how do I change the server services?',
        'show PC1 and PC2 settings',
      ]) {
        expect(
          SavedLabInventoryWording.resolve(s, ['PC1', 'PC2', 'SW0']),
          isNull,
          reason: s,
        );
      }
    },
  );
  test('retained slice never claims to be the entire device inventory', () {
    final scan = PktAnalysisChat.snapshot(
      {
        'devices': [
          for (int i = 1; i <= 92; i++) {'name': 'Desk$i', 'type': 'PC'},
        ],
      },
      path: 'large.pkt',
      name: 'large.pkt',
    );
    expect((scan['devices'] as List).length, 80);
    final text = PktAnalysisChat.answer('list devices', scan)!.text;
    expect(text, contains('92 total'));
    expect(text, contains('80'));
    expect(text, isNot(contains('80 total')));
  });
  test(
    'device-scoped services and VLANs do not include evidence from other equipment',
    () {
      final scan = PktAnalysisChat.snapshot(
        {
          'devices': [
            {
              'name': 'SW0',
              'type': 'Switch',
              'vlans': [10],
            },
            {
              'name': 'SW1',
              'type': 'Switch',
              'vlans': [30],
            },
            {
              'name': 'SRV1',
              'type': 'Server',
              'services': ['DNS'],
            },
            {
              'name': 'SRV2',
              'type': 'Server',
              'services': ['HTTP'],
            },
          ],
        },
        path: 'office.pkt',
        name: 'office.pkt',
      );
      final vlans = PktAnalysisChat.answer('show vlans on SW1', scan)!.text;
      expect(vlans, contains('SW1'));
      expect(vlans, isNot(contains('SW0')));
      final services = PktAnalysisChat.answer(
        'show services on SRV2',
        scan,
      )!.text;
      expect(services, contains('HTTP'));
      expect(services, isNot(contains('DNS')));
    },
  );
}
