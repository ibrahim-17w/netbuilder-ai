import 'dart:convert';

import '../../models/network_intent.dart';
import '../topology_reasoner.dart';

/// Disposable, offline state. The saved plan and simulator are never touched.
class FirstRoutedLab {
  static const stageCount = 3;
  static const draftKey = 'first-routed-lab:draft';
  static const maxAddressLength = 32;

  /// Contains only this lesson's synthetic local inputs, not an active plan.
  String saveDraft(int stage, int hints) => jsonEncode({
    'v': 1,
    'stage': stage,
    'hints': hints,
    'addresses': addresses
        .map((a) => a.length <= maxAddressLength ? a : '')
        .toList(),
    'cables': cables,
    if (_routedEntryAddress != null) 'routedEntryAddress': _routedEntryAddress,
  });

  static ({FirstRoutedLab lab, int stage, int hints})? loadDraft(String? raw) {
    if (raw == null || raw.isEmpty || raw.length > 1024) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map || json['v'] != 1) return null;
      final stage = json['stage'], hints = json['hints'];
      if (stage is! int ||
          stage < 0 ||
          stage > stageCount ||
          hints is! int ||
          hints < 0 ||
          hints > 2) {
        return null;
      }
      final a = json['addresses'], c = json['cables'];
      final lab = FirstRoutedLab();
      if (a is! List ||
          a.length != lab.addresses.length ||
          c is! List ||
          c.length != lab.cables.length ||
          a.any((e) => e is! String || e.length > maxAddressLength) ||
          c.any((e) => e is! bool)) {
        return null;
      }
      lab.addresses.setAll(0, a.cast<String>());
      lab.cables.setAll(0, c.cast<bool>());
      final entry = json['routedEntryAddress'];
      if (entry is String &&
          entry.length <= maxAddressLength &&
          _validHost(entry, 10)) {
        lab._routedEntryAddress = entry;
      }
      // An invalid saved gate cannot skip a lesson or award completion.
      if (stage >= 2 && !lab.check(stage - 1)) return null;
      return (lab: lab, stage: stage, hints: hints);
    } on FormatException {
      return null;
    }
  }

  static const ids = [
    'PC1',
    'PC2',
    'R1 Gi0/0',
    'R1 Gi0/1',
    'PC1 gateway',
    'PC2 gateway',
  ];
  final addresses = List<String>.filled(ids.length, '');
  final cables = List<bool>.filled(4, false);

  static const _nodes = [
    NetNode(name: 'PC1', type: 'pc'),
    NetNode(name: 'PC2', type: 'pc'),
    NetNode(name: 'S1', type: 'switch'),
    NetNode(name: 'S2', type: 'switch'),
    NetNode(name: 'R1', type: 'router'),
  ];
  static const _links = [
    NetLink(a: 'PC1', aIf: 'Fa0', b: 'S1', bIf: 'Fa0/1'),
    NetLink(a: 'PC2', aIf: 'Fa0', b: 'S1', bIf: 'Fa0/2'),
    NetLink(a: 'S1', aIf: 'Fa0/3', b: 'R1', bIf: 'Gi0/0'),
    NetLink(a: 'S2', aIf: 'Fa0/3', b: 'R1', bIf: 'Gi0/1'),
  ];

  NetworkIntent plan(int stage) => NetworkIntent(
    projectName: 'First routed network',
    nodes: _nodes.take(stage == 0 ? 3 : 5).toList(),
    links: [
      if (cables[0]) _links[0],
      if (cables[1])
        stage == 0
            ? _links[1]
            : const NetLink(a: 'PC2', aIf: 'Fa0', b: 'S2', bIf: 'Fa0/2'),
      if (stage > 0 && cables[2]) _links[2],
      if (stage > 0 && cables[3]) _links[3],
    ],
    addressing: [
      for (final (i, node, port) in [
        (0, 'PC1', 'Fa0'),
        (1, 'PC2', 'Fa0'),
        if (stage > 0) ...[(2, 'R1', 'Gi0/0'), (3, 'R1', 'Gi0/1')],
      ])
        if (addresses[i].trim().isNotEmpty)
          InterfaceAddr(node: node, iface: port, ipCidr: addresses[i].trim()),
    ],
  );

  /// When stage 1 starts, the workbench supplies S2 but the learner still
  /// has to reconnect PC2 and cable both interfaces of R1.
  String? _routedEntryAddress;

  bool canResetStep(int stage) =>
      stage == 0 ||
      stage == 2 ||
      (stage == 1 && (_routedEntryAddress != null || _host(0, 10)));

  /// Restore only the inputs for the current step, keeping the earlier
  /// verified LAN work. Old drafts can use their still-valid retained PC1.
  void resetStep(int stage) {
    if (!canResetStep(stage)) return;
    if (stage == 2) {
      addresses.fillRange(4, 6, '');
      return;
    }
    if (stage == 0) {
      addresses.fillRange(0, 2, '');
      cables.fillRange(0, 2, false);
      return;
    }
    addresses[0] = _routedEntryAddress ?? addresses[0];
    cables[0] = true;
    addresses.fillRange(1, 4, '');
    cables.fillRange(1, 4, false);
  }

  void startRoutedStage() {
    _routedEntryAddress = addresses[0].trim();
    cables[1] = false;
    addresses[1] = '';
  }

  bool _host(int index, int subnet) => _validHost(addresses[index], subnet);

  static bool _validHost(String address, int subnet) {
    final match = RegExp(
      '^192\\.168\\.$subnet\\.([1-9][0-9]{0,2})/24\$',
    ).firstMatch(address.trim());
    return match != null && int.parse(match[1]!) <= 254;
  }

  bool check(int stage) {
    if (stage < 0 || stage >= stageCount) return false;
    final p = plan(stage);
    bool reaches(String a, String b) =>
        TopologyReasoner.explain(
          plan: p,
          from: a,
          to: b,
          target: 'packet-tracer',
        ).reachable ==
        true;
    if (!cables[0] ||
        !cables[1] ||
        !_host(0, 10) ||
        !_host(1, stage == 0 ? 10 : 20)) {
      return false;
    }
    if (stage == 0) {
      return addresses[0].trim() != addresses[1].trim() &&
          reaches('PC1', 'PC2') &&
          reaches('PC2', 'PC1');
    }
    if (!cables[2] ||
        !cables[3] ||
        !_host(2, 10) ||
        !_host(3, 20) ||
        addresses[0].trim() == addresses[2].trim() ||
        addresses[1].trim() == addresses[3].trim()) {
      return false;
    }
    // The shared reasoner derives gateway addresses from cabled ports. This
    // lesson additionally models manually entered PC gateways and rejects a
    // path if those settings don't match the ports that own the two LANs.
    final routed = reaches('PC1', 'PC2') && reaches('PC2', 'PC1');
    if (stage == 1) return routed;
    return routed &&
        addresses[4].trim() == addresses[2].trim().split('/').first &&
        addresses[5].trim() == addresses[3].trim().split('/').first;
  }
}
