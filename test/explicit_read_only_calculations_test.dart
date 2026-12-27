import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/explicit_equipment_capacity.dart';
import 'package:net_builder/services/explicit_network_observations.dart';
import 'package:net_builder/services/explicit_transfer_measurements.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

AssistantReply reply(String text) => OfflineAssistantService.reply(
  rawText: text,
  normalized: CasualEnglish.normalize(text),
  target: 'packet-tracer',
);

void main() {
  test('uses measured throughput without adding an assumed slowdown', () {
    final answer = reply(
      'Measured payload goodput is 40 Mbps. '
      'How long to transfer a 250 MB file?',
    );
    expect(answer.text, contains('50'));
    expect(answer.repairedPlan, isNull);
  });

  test('reports invalid counters rather than a negative loss percentage', () {
    final answer = ExplicitNetworkObservations.answer(
      'Ping sent 15 requests and received 18 replies. What is the loss percentage?',
      arabic: false,
    );
    expect(answer, contains('cannot exceed sent'));
  });

  test('supports Arabic digits for an expressly requested loss percentage', () {
    final answer = reply(
      'وصل ٩٠ ردا من أصل ١٢٠ اختبارا. أريد نسبة الفقد بالمئة، وليس نسبة النجاح.',
    );
    expect(answer.text, contains('25%'));
    expect(answer.repairedPlan, isNull);
  });

  test('an IPv4 /31 has no reserved directed broadcast', () {
    final answer = ExplicitNetworkObservations.answer(
      'For 192.0.2.21/31, list the network address and broadcast address.',
      arabic: false,
    );
    expect(answer, contains('192.0.2.20'));
    expect(answer, contains('no reserved directed broadcast'));
  });

  test('does not turn compound edit requests into arithmetic answers', () {
    expect(
      ExplicitEquipmentCapacity.answer(
        'Configure the switch. 8 cameras each draw 12 W on a 120 W PoE budget; '
        'how many watts remain?',
        arabic: false,
      ),
      isNull,
    );
    expect(
      ExplicitTransferMeasurements.answer(
        'Build a network. Measured goodput is 80 Mbps; how many seconds '
        'to upload 500 MB?',
        arabic: false,
      ),
      isNull,
    );
  });

  test('does not choose a trunk before a provider handoff is confirmed', () {
    final answer = reply(
      'I have not specified if the provider passes Ethernet frames for our '
      'VLANs or gives a routed IP handoff. What should I ask? No changes.',
    );
    expect(answer.text, contains('Layer 2 Ethernet'));
    expect(answer.text, contains('Layer 3 IP'));
    expect(answer.repairedPlan, isNull);
  });
}
