import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/services/device_prompt_scope.dart';
import 'package:net_builder/services/session_state.dart';
import 'package:net_builder/services/request_understanding/model_proposal_service.dart';

void main() {
  final plan = NetworkIntent(
    projectName: 'campus',
    nodes: [
      for (var i = 0; i < 300; i++) NetNode(name: 'PC$i', type: 'pc'),
      const NetNode(name: 'SW12', type: 'switch'),
      const NetNode(name: 'R7', type: 'router'),
    ],
    addressing: [
      for (var i = 0; i < 300; i++)
        InterfaceAddr(
          node: 'PC$i',
          iface: 'Fa0',
          ipCidr: '10.2.${i ~/ 250}.${i % 250 + 2}/24',
        ),
      const InterfaceAddr(node: 'R7', iface: 'g0/0', ipCidr: '10.2.1.1/24'),
    ],
    links: const [
      NetLink(a: 'PC291', aIf: 'Fa0', b: 'SW12', bIf: 'Fa0/1'),
      NetLink(a: 'SW12', aIf: 'Gi0/1', b: 'R7', bIf: 'g0/0'),
    ],
  );
  final capture = {
    'version': 1,
    'devices': [
      {'name': 'PC291', 'type': 'pc', 'config': 'DoNotSend'},
      {'name': 'PC29', 'type': 'pc'},
    ],
    'interfaces': [
      {
        'device': 'PC291',
        'name': 'Fa0',
        'ip': '10.4.0.55',
        'mask': '255.255.255.0',
        'gateway': '10.4.0.254',
        'dhcp': false,
        'password': 'DoNotSend',
      },
    ],
    'findings': [
      for (var i = 0; i < 38; i++) {'device': 'PC29', 'text': 'unrelated $i'},
      {'device': 'PC291', 'text': 'Relevant target finding'},
    ],
  };
  ProposalInput input(String q, {String attachment = ''}) => ProposalInput(
    text: q,
    base: plan,
    providerIdentity: 'local-mock',
    target: 'packet-tracer',
    attachmentIdentity: attachment,
    local: RequestInterpretation(
      turnId: 'turn1',
      conversationId: 'c1',
      projectId: 'campus',
      basePlanRevision: plan.revision,
      mode: RequestMode.edit,
    ),
  );
  test(
    'large plan: asks for late device, not first fourteen; actual gateway from topology',
    () {
      final scope = DevicePromptScope.select(
        'What is the gateway for pc291?',
        plan: plan,
      )!;
      expect(scope.device, 'PC291');
      expect(scope.facts['plannedGateway'], '10.2.1.1');
      expect(jsonEncode(scope.facts), isNot(contains('"PC29"')));
      expect(jsonEncode(scope.facts), isNot(contains('"SW12"')));
    },
  );
  test(
    'fresh saved evidence wins, with allowlisted keys, explicit scope and no fixture secrets',
    () {
      for (final q in [
        'Show PC291 gateway',
        'Change PC291 gateway from 10.4.0.254 to 10.4.0.1',
        'اعرض البوابة الافتراضية للجهاز PC291',
      ]) {
        final s = DevicePromptScope.select(q, capture: capture, plan: plan)!;
        expect(jsonEncode(s.facts), contains('10.4.0.254'));
        expect(jsonEncode(s.facts), isNot(contains('DoNotSend')));
        expect(jsonEncode(s.facts), isNot(contains('10.2.1.1')));
      }
    },
  );
  test(
    'ambiguity, missing source, comparison, multi-device and diagnose requests stay broad',
    () {
      for (final q in [
        'show PC291 gateway and PC29 IP',
        'show gateway for missing',
        'why can PC291 not ping SW12?',
        'change all gateways to 10.2.1.5',
        'check gateway for PC291 and compare sites',
        'show PC291 gateway in live session',
        'set PC291 IP to 10.2.1.1',
      ]) {
        expect(DevicePromptScope.select(q, plan: plan), isNull, reason: q);
      }
      expect(
        DevicePromptScope.select(
          'show PC291 gateway',
          capture: {
            ...capture,
            'devices': [
              {'name': 'pc291'},
              {'name': 'PC291'},
            ],
          },
          plan: plan,
        ),
        isNull,
      );
      expect(
        DevicePromptScope.select(
          'show PC291 gateway',
          capture: {...capture, 'interfaces': []},
          plan: plan,
        ),
        isNull,
      );
    },
  );
  test(
    'provider plan projection keeps collision, revision and grounded requirements; broad retains complete base',
    () {
      final narrow = input('rename PC291 to pc29').toPrompt();
      final data = narrow['currentProjectData'] as Map;
      expect(data['name'], 'PC291');
      expect(data['requestedNameInUse'], true);
      expect(narrow['baseRevision'], plan.revision);
      expect(narrow, contains('requirements'));
      final big = input(
        'rename PC291 to NewHost and rebuild the campus',
      ).toPrompt();
      final withImage = input(
        'rename PC291 to pc29',
        attachment: 'mock-image',
      ).toPrompt();
      expect((big['currentProjectData'] as Map)['nodes'], hasLength(302));
      expect((withImage['currentProjectData'] as Map)['nodes'], hasLength(302));
      final before = utf8
          .encode(jsonEncode(plan.toJson(includeSecrets: false)))
          .length;
      final after = utf8.encode(jsonEncode(data)).length;
      expect(after, lessThan(before ~/ 20));
      // ignore: avoid_print // Local fixture metric, never a user project.
      print(
        '302-device synthetic project block: full $before bytes, scoped $after bytes (not full request).',
      );
    },
  );
  test(
    'session findings filter before bounding; broad context and snapshot cautions survive',
    () {
      final session = SessionState(
        project: 'campus',
        captureAnalysisJson: jsonEncode(capture),
      );
      final scoped = session.promptBlock(
        userText: 'show PC291 gateway',
        captureDevice: 'PC291',
        decodedCapture: capture,
      );
      expect(scoped, contains('Relevant target finding'));
      expect(scoped, isNot(contains('unrelated')));
      expect(scoped, contains('read-only snapshot'));
      expect(
        session.promptBlock(userText: 'review network'),
        contains('unrelated 0'),
      );
    },
  );
}
