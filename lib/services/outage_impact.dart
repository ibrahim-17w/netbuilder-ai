import '../models/network_intent.dart';
import 'labs/unplugged_link_exercise.dart';
import 'modeled_flow_comparison.dart';

enum OutageDifference { newlyBlocked, stillReachable, alreadyBlocked, unknown }

typedef OutageCase = ({String label, String? device, int? linkIndex});
typedef OutageRow = ({String name, String? site, OutageDifference result});

/// An offline counterfactual for one reference device. Never changes the plan.
class OutageImpact {
  static const maxNodes = 240;
  static const maxLinks = 600;
  static const _endpoints = {
    'pc',
    'laptop',
    'server',
    'printer',
    'phone',
    'tablet',
  };
  final NetworkIntent plan;
  const OutageImpact(this.plan);

  bool get supported =>
      plan.nodes.length <= maxNodes &&
      plan.links.length <= maxLinks &&
      plan.nodes.map((node) => node.name.toLowerCase()).toSet().length ==
          plan.nodes.length;

  List<OutageCase> get cases {
    if (!supported) return const [];
    final types = {
      for (final n in plan.nodes) n.name: n.type.trim().toLowerCase(),
    };
    bool networkNode(String name) =>
        const {'switch', 'router', 'firewall'}.contains(types[name]);
    return [
      for (final device in plan.nodes)
        if (types[device.name] == 'switch')
          (label: device.name, device: device.name, linkIndex: null),
      for (final (i, link) in plan.links.indexed)
        if (UnpluggedLinkExercise.isNetworkWire(link) &&
            networkNode(link.a) &&
            networkNode(link.b) &&
            (types[link.a] == 'switch' || types[link.b] == 'switch'))
          (
            label: '${link.a} ${link.aIf} ↔ ${link.b} ${link.bIf}',
            device: null,
            linkIndex: i,
          ),
    ];
  }

  List<String> references(OutageCase outage) => [
    for (final node in plan.nodes)
      if (node.name != outage.device) node.name,
  ];

  List<OutageRow> evaluate(OutageCase outage, String reference) {
    if (!supported ||
        !cases.contains(outage) ||
        !references(outage).contains(reference)) {
      return const [];
    }
    // Mask only the switch's path links so no address/routing facts get
    // rewritten by a topology edit or "auto repair".
    final after = outage.device == null
        ? ModeledFlowComparison.withoutCable(plan, outage.linkIndex!)
        : plan.copyWith(
            links: [
              for (final link in plan.links)
                if (link.a != outage.device && link.b != outage.device) link,
            ],
          );
    return [
      for (final node in plan.nodes)
        if (node.name != reference &&
            _endpoints.contains(node.type.toLowerCase()))
          (
            name: node.name,
            site: node.siteId,
            result: _compare(plan, after, node.name, reference),
          ),
    ];
  }

  static OutageDifference _compare(
    NetworkIntent before,
    NetworkIntent after,
    String from,
    String to,
  ) {
    final baseline = ModeledFlowComparison.exact(before, from, to)?.reachable;
    if (baseline == false) return OutageDifference.alreadyBlocked;
    if (baseline == null) return OutageDifference.unknown;
    final scenario = ModeledFlowComparison.exact(after, from, to)?.reachable;
    return switch (scenario) {
      true => OutageDifference.stillReachable,
      false => OutageDifference.newlyBlocked,
      null => OutageDifference.unknown,
    };
  }
}
