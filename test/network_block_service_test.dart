import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/network_block_service.dart';

NetworkIntent _intent() => NetworkIntent(
  projectName: 'P1',
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'SW1', type: 'switch'),
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
  ],
  links: const [
    NetLink(a: 'R1', aIf: 'g0/0', b: 'SW1', bIf: 'f0/1'),
    NetLink(a: 'PC1', aIf: 'f0', b: 'SW1', bIf: 'f0/2'),
    NetLink(a: 'PC2', aIf: 'f0', b: 'SW1', bIf: 'f0/3'),
  ],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '192.168.1.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '192.168.1.10/24'),
    InterfaceAddr(node: 'PC2', iface: 'f0', ipCidr: '192.168.1.11/24'),
  ],
  layout: const {
    'R1': Offset(100, 100),
    'SW1': Offset(100, 200),
    'PC1': Offset(50, 300),
    'PC2': Offset(150, 300),
  },
);

NetworkBlock _block({String name = 'office'}) => NetworkBlock(
  name: name,
  nodes: const [
    NetNode(name: 'R1', type: 'router'),
    NetNode(name: 'PC1', type: 'pc'),
  ],
  links: const [NetLink(a: 'R1', aIf: 'g0/0', b: 'PC1', bIf: 'f0')],
  addressing: const [
    InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.0.0.1/24'),
    InterfaceAddr(node: 'PC1', iface: 'f0', ipCidr: '10.0.0.10/24'),
  ],
  layout: const {'R1': Offset(10, 10), 'PC1': Offset(10, 80)},
  observedRequirements: const [
    // A requirement naming the block's own device, so the remap is visible.
    // Built inline because Requirement has no const constructor.
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a selection keeps only the selected devices and internal cables', () {
    final block = NetworkBlock.fromSelection(
      name: '  HQ corner  ',
      intent: _intent(),
      selected: {'R1', 'SW1'},
    );
    expect(block.name, 'HQ corner');
    expect(block.nodes.map((n) => n.name), ['R1', 'SW1']);
    expect(block.links, hasLength(1));
    expect(block.links.single.b, 'SW1');
    expect(block.addressing.map((a) => a.node), ['R1']);
    // Positions are relative to the selection's top-left.
    expect(block.layout['R1'], Offset.zero);
    expect(block.layout['SW1'], const Offset(0, 100));
  });

  test(
    'saving, loading and deleting round-trips through preferences',
    () async {
      await NetworkBlockService.save(_block());
      var loaded = await NetworkBlockService.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.name, 'office');
      expect(loaded.single.nodes, hasLength(2));
      expect(loaded.single.layout['PC1'], const Offset(10, 80));

      await NetworkBlockService.save(_block(name: 'OFFICE'));
      loaded = await NetworkBlockService.load();
      expect(loaded, hasLength(1), reason: 'names replace case-insensitively');

      await NetworkBlockService.delete('office');
      expect(await NetworkBlockService.load(), isEmpty);
    },
  );

  test('a corrupt block store loads as empty instead of crashing', () async {
    SharedPreferences.setMockInitialValues({
      'net_builder.network_blocks.v1': '{not json',
    });
    expect(await NetworkBlockService.load(), isEmpty);
  });

  test('adding a block renames collisions and remaps its cables', () {
    final base = NetworkIntent(
      projectName: 'P1',
      nodes: const [NetNode(name: 'R1', type: 'router')],
    );
    final result = NetworkBlockService.addTo(base, _block());
    final names = result.intent.nodes.map((n) => n.name).toList();
    expect(names, containsAll(['R1', 'R1 copy 2', 'PC1']));
    final link = result.intent.links.single;
    expect(link.a, 'R1 copy 2');
    expect(link.b, 'PC1');
    expect(result.intent.addressing.any((a) => a.node == 'R1 copy 2'), isTrue);
    expect(result.nameMapping['R1'], 'R1 copy 2');
  });

  test('conflicting addresses are cleared and recorded, others kept', () {
    final base = NetworkIntent(
      projectName: 'P1',
      nodes: const [NetNode(name: 'X1', type: 'server')],
      addressing: const [
        InterfaceAddr(node: 'X1', iface: 'f0', ipCidr: '10.0.0.10/24'),
      ],
    );
    final result = NetworkBlockService.addTo(base, _block());
    expect(result.clearedAddressCount, 1);
    expect(result.clearedAddresses.single.ipCidr, '10.0.0.10/24');
    final kept = result.intent.addressing.firstWhere(
      (a) => a.ipCidr == '10.0.0.1/24',
    );
    expect(kept.node, 'R1');
    final cleared = result.intent.addressing.firstWhere(
      (a) => a.ipCidr.isEmpty,
    );
    expect(cleared.node, 'PC1');
    expect(
      result.unresolvedDetails.any((line) => line.contains('conflicting')),
      isTrue,
    );
  });

  test('the copied drawing sits to the right of the existing one', () {
    final base = NetworkIntent(
      projectName: 'P1',
      nodes: const [NetNode(name: 'X1', type: 'server')],
      layout: const {'X1': Offset(500, 100)},
    );
    final result = NetworkBlockService.addTo(base, _block());
    expect(result.intent.layout['X1'], const Offset(500, 100));
    final copied = result.intent.layout['R1']!;
    expect(copied.dx, greaterThan(500));
  });

  test('a block with duplicate source names is refused', () {
    final block = NetworkBlock(
      name: 'dup',
      nodes: const [
        NetNode(name: 'R1', type: 'router'),
        NetNode(name: 'r1', type: 'router'),
      ],
      links: const [],
      addressing: const [],
      layout: const {},
    );
    expect(
      () => NetworkBlockService.addTo(_intent(), block),
      throwsA(isA<FormatException>()),
    );
  });

  test('observed requirements are remapped, never trusted blindly', () {
    final requirement = Requirement(
      id: 'req-1',
      subject: 'R1',
      property: 'device_name',
      value: 'R1',
      scope: const RequirementScope(
        kind: RequirementScopeKind.device,
        scopeId: 'R1',
      ),
      origin: RequirementOrigin.derivedDefault,
      sourceSpans: [
        SourceSpan(messageId: 'm1', start: 0, end: 2, excerpt: 'R1'),
      ],
    );
    final block = NetworkBlock(
      name: 'with-facts',
      nodes: const [NetNode(name: 'R1', type: 'router')],
      links: const [],
      addressing: const [],
      layout: const {},
      observedRequirements: [requirement],
    );
    final result = NetworkBlockService.addTo(
      NetworkIntent(
        projectName: 'P1',
        nodes: const [NetNode(name: 'R1', type: 'router')],
      ),
      block,
      turnId: 't1',
    );
    final imported = result.importedRequirements.single;
    expect(imported.id, contains('@block-t1-'));
    expect(imported.origin, RequirementOrigin.imported);
    expect(imported.sourceTurnId, 't1');
    expect(imported.subject, 'R1 copy 2');
    expect(imported.value, 'R1 copy 2');
    expect(imported.scope.scopeId, 'R1 copy 2');
  });
}
