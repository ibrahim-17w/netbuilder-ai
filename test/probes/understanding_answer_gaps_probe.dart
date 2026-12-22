import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/networking_playbooks.dart';
import 'package:net_builder/services/networking_triage.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/text_normalization_pipeline.dart';
import 'package:net_builder/services/troubleshoot_flows.dart';

String reply(String text, {bool withPlan = false}) =>
    OfflineAssistantService.reply(
      rawText: text,
      normalized: TextNormalizationPipeline.run(text).canonical,
      target: 'packet-tracer',
      plan: withPlan ? NetworkIntent.parseSimple('lab', text) : null,
    ).text;

const _probeInputs = <String>[
  "ospf's not forming",
  'ospf not formig',
  'ospf is not forming',
  'pcs are not getting ip addresses',
  'pcs are not getting an ip address',
  "interface g0/0 is administratively down",
  'the link between r1 and r2 is down',
  'the trunk between the switches is down',
  "vlan 20 hosts can't reach vlan 10 hosts",
  'i can ping websites by ip but not by name',
  'my laptop won\'t connect to wifi',
  "can't connect to wifi",
  'wifi won\'t connect',
  'cannot join the wifi',
  'ethernet works but wifi does not',
  'wifi works downstairs but not upstairs',
  'the wifi keeps dropping every few minutes',
  'my wifi is down',
  'the clock rate is not set',
];

void main() {
  test('probe', () {
    for (final input in _probeInputs) {
      final stage = TextNormalizationPipeline.run(input);
      final evidence = stage.evidence;
      // ignore: avoid_print
      print('=== INPUT: $input');
      // ignore: avoid_print
      print('  canonical: ${stage.canonical}');
      // ignore: avoid_print
      print('  understood: ${stage.understood}');
      // ignore: avoid_print
      print(
        '  playbooks: ${NetworkingPlaybooks.matches(evidence, limit: 4).map((m) => '${m.playbook.id}(${m.signalLength.toStringAsFixed(1)})').join(', ')}',
      );
      // ignore: avoid_print
      print('  flow: ${TroubleshootFlows.matchStart(stage.understood)}');
      final scenario = NetworkingTriage.scenario(evidence);
      // ignore: avoid_print
      print('  scenario: ${scenario?.topic}');
      // ignore: avoid_print
      print('  scope: ${NetworkingTriage.scopeAnswer(evidence)?.topic}');
      final r = reply(input);
      // ignore: avoid_print
      print('  REPLY(no plan): ${r.split('\n').take(4).join(' / ')}');
      final r2 = reply(input, withPlan: true);
      // ignore: avoid_print
      print('  REPLY(plan): ${r2.split('\n').take(3).join(' / ')}');
    }
  });
}
