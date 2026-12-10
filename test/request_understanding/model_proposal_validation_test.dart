import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_interpretation.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/request_understanding/model_proposal_service.dart';

const _text = 'rename R1 to Edge1';

NetworkIntent _plan() => const NetworkIntent(
  projectName: 'P1',
  nodes: [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
  ],
  links: [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
    NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/2'),
  ],
  addressing: [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '10.0.0.10/24'),
  ],
);

ProposalInput _input({
  NetworkIntent? plan,
  String text = _text,
  String fragmentText = _text,
}) {
  final base = plan ?? _plan();
  final span = SourceSpan.fromText(
    messageId: 'turn-1',
    originalText: text,
    start: 0,
    end: fragmentText.length,
  );
  return ProposalInput(
    text: text,
    local: RequestInterpretation(
      turnId: 'turn-1',
      conversationId: 'c1',
      projectId: base.projectName,
      basePlanRevision: base.revision,
      mode: RequestMode.edit,
      unresolvedFragments: [
        UnresolvedFragment(
          id: 'frag-1',
          text: fragmentText,
          sourceSpans: [span],
        ),
      ],
    ),
    base: base,
    target: 'packet-tracer',
    providerIdentity: 'fake',
    explicitlyRequested: true,
  );
}

String _proposal(
  ProposalInput input, {
  String? newName,
  String? baseRevision,
  String? kind,
  List<Map<String, Object?>>? spans,
}) {
  final span = input.local.unresolvedFragments.single.sourceSpans.single;
  return jsonEncode({
    'schemaVersion': 1,
    'projectId': input.local.projectId,
    'baseRevision': baseRevision ?? input.base.revision,
    'target': input.target,
    'operations': [
      {
        'kind': kind ?? 'renameDevice',
        'scope': {'kind': 'device', 'scopeId': 'R1'},
        'payload': {'deviceId': 'R1', 'newName': newName ?? 'Edge1'},
        'sourceSpans': spans ?? [span.toJson()],
        'resolves': ['frag-1'],
      },
    ],
  });
}

void main() {
  test('a grounded rename becomes one typed operation', () {
    final input = _input();
    final result = ModelProposalValidator.validate(_proposal(input), input);
    expect(result.mode, RequestMode.edit);
    expect(result.operations, hasLength(1));
    expect(result.operations.single.kind.name, 'renameDevice');
    expect(result.requirements.single.property, 'device_name');
    expect(result.requirements.single.value, 'Edge1');
    expect(result.unresolvedFragments, isEmpty);
    expect(result.reliability, contains(ReliabilityLabel.modelProposal));
    expect(result.mutationPolicy, MutationPolicy.commitIfValid);
  });

  test('a value the user never wrote is rejected', () {
    final input = _input();
    expect(
      () => ModelProposalValidator.validate(
        _proposal(input, newName: 'Edge2'),
        input,
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('not present'),
        ),
      ),
    );
  });

  test('a stale base revision is rejected', () {
    final input = _input();
    expect(
      () => ModelProposalValidator.validate(
        _proposal(input, baseRevision: 'stale'),
        input,
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('identity'),
        ),
      ),
    );
  });

  test('a partial citation is rejected', () {
    final input = _input();
    final span = input.local.unresolvedFragments.single.sourceSpans.single;
    final partial = SourceSpan(
      messageId: span.messageId,
      start: span.start,
      end: span.start + 'rename R1'.length,
      excerpt: 'rename R1',
    );
    expect(
      () => ModelProposalValidator.validate(
        _proposal(input, spans: [partial.toJson()]),
        input,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('a negated clause does not authorize the operation', () {
    const text = 'do not rename R1 to Edge1';
    final input = _input(text: text, fragmentText: text);
    expect(
      () => ModelProposalValidator.validate(_proposal(input), input),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('negative'),
        ),
      ),
    );
  });

  test('an established explicit constraint is not replaced', () {
    final base = _plan();
    final input = ProposalInput(
      text: _text,
      local: RequestInterpretation(
        turnId: 'turn-1',
        conversationId: 'c1',
        projectId: base.projectName,
        basePlanRevision: base.revision,
        mode: RequestMode.edit,
        requirements: [
          Requirement(
            id: 'keep-name',
            subject: 'R1',
            property: 'device_name',
            value: 'Core1',
            scope: const RequirementScope(
              kind: RequirementScopeKind.device,
              scopeId: 'R1',
            ),
            strength: RequirementStrength.explicit,
          ),
        ],
        unresolvedFragments: [
          UnresolvedFragment(
            id: 'frag-1',
            text: _text,
            sourceSpans: [
              SourceSpan.fromText(
                messageId: 'turn-1',
                originalText: _text,
                start: 0,
                end: _text.length,
              ),
            ],
          ),
        ],
      ),
      base: base,
      target: 'packet-tracer',
      providerIdentity: 'fake',
      explicitlyRequested: true,
    );
    expect(
      () => ModelProposalValidator.validate(_proposal(input), input),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('established explicit constraint'),
        ),
      ),
    );
  });
}
