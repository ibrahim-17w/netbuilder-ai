import 'raw_optic_lane_reader.dart';
import 'qos_policy_counter_evidence.dart';
import 'ipv6_ra_dhcp_evidence.dart';
import 'nat_return_evidence.dart';
import 'wifi_roam_evidence.dart';
import 'scoped_evidence_reasoning.dart';
import 'bgp_prefix_evidence.dart';
import 'network_incident_timeline.dart';
import '../models/network_intent.dart';
import 'raw_interface_counter_evidence.dart';
import 'dhcp_completion_evidence.dart';
import 'dns_alias_evidence.dart';
import 'ospf_neighbor_pair_evidence.dart';
import 'discovery_plan_evidence.dart';
import 'platform_command_evidence.dart';
import 'incident_dhcp_evidence.dart';
import 'optic_lane_evidence.dart';
import 'interface_counter_trend.dart';
import 'targeted_evidence_check.dart';
import 'ipv6_ping_mtu_output.dart';
import 'ipv6_mtu_evidence.dart';
import 'dhcp_capacity_evidence.dart';
import 'subnet_claim_check.dart';
import '../models/chat_message.dart';
import 'reasoning_followup.dart';
import 'dhcp_lease_timeline.dart';
import 'route_counterfactual_evidence.dart';
import 'lacp_raw_evidence.dart';
import 'hsrp_raw_evidence.dart';
import 'ios_route_pair_evidence.dart';
import 'hsrp_snapshot_evidence.dart';
import 'lacp_layered_evidence.dart';
import 'dhcp_relay_evidence.dart';
import 'linked_trunk_evidence.dart';
import 'paired_route_evidence.dart';

/// Correlate evidence before single-command parsers flatten device boundaries.
abstract final class CrossDeviceEvidence {
  static ({String command, String text})? reviewFollowup(
    String raw, {
    required bool arabic,
    required List<ChatMessage> history,
  }) => ReasoningFollowup.review(raw, arabic: arabic, history: history);

  static ({String command, String text})? review(
    String raw, {
    required bool arabic,
    List<ChatMessage> history = const [],
    NetworkIntent? plan,
  }) {
    final bgp = BgpPrefixEvidence.reply(raw, arabic: arabic);
    if (bgp != null) return bgp;
    final nat = NatReturnEvidence.reply(raw, arabic: arabic);
    if (nat != null) return (command: 'NAT return evidence', text: nat);
    final wifi = WifiRoamEvidence.reply(raw, arabic: arabic);
    if (wifi != null) return (command: 'Wi-Fi roam evidence', text: wifi);
    final scoped = ScopedEvidenceReasoning.reply(raw, arabic: arabic);
    if (scoped != null) {
      return (command: 'Scoped evidence review', text: scoped);
    }
    final incident = IncidentDhcpEvidence.reply(
      raw,
      arabic: arabic,
      history: history,
    );
    if (incident != null) return incident;
    final continuation = reviewFollowup(raw, arabic: arabic, history: history);
    if (continuation != null) return continuation;
    final claim = SubnetClaimCheck.reply(raw, arabic: arabic);
    if (claim != null) return (command: 'Subnet claim check', text: claim);
    final staged =
        RawInterfaceCounterEvidence.reply(raw, arabic: arabic) ??
        RawOpticLaneReader.reply(raw, arabic: arabic) ??
        DhcpCompletionEvidence.reply(raw, arabic: arabic) ??
        DnsAliasEvidence.reply(raw, arabic: arabic) ??
        OspfNeighborPairEvidence.reply(raw, arabic: arabic) ??
        DiscoveryPlanEvidence.reply(raw, arabic: arabic, plan: plan) ??
        PlatformCommandEvidence.reply(raw, arabic: arabic) ??
        NetworkIncidentTimeline.reply(raw, arabic: arabic) ??
        QosPolicyCounterEvidence.reply(raw, arabic: arabic) ??
        Ipv6RaDhcpEvidence.reply(raw, arabic: arabic);
    if (staged != null) {
      return (command: 'Scoped network evidence', text: staged);
    }
    if (!raw.contains('\n')) return null;
    final optics = OpticLaneEvidence.reply(raw, arabic: arabic);
    if (optics != null) {
      return (command: 'Optical receive-lane evidence', text: optics);
    }
    final trend = InterfaceCounterTrend.reply(raw, arabic: arabic);
    if (trend != null) return (command: 'Interface counter trend', text: trend);
    final next = TargetedEvidenceCheck.reply(raw, arabic: arabic);
    if (next != null) return (command: 'DHCP next evidence', text: next);
    final pingMtu = Ipv6PingMtuOutput.reply(raw, arabic: arabic);
    if (pingMtu != null) {
      return (command: 'IPv6 ping size evidence', text: pingMtu);
    }
    final mtu = Ipv6MtuEvidence.reply(raw, arabic: arabic);
    if (mtu != null) return (command: 'IPv6 path MTU reasoning', text: mtu);
    final whatIf = RouteCounterfactualEvidence.reply(raw, arabic: arabic);
    if (whatIf != null) {
      return (command: 'Route candidate reasoning', text: whatIf);
    }
    final lacpRaw = LacpRawEvidence.reply(raw, arabic: arabic);
    if (lacpRaw != null) {
      return (command: 'LACP port-channel capture', text: lacpRaw);
    }
    final lacp = LacpLayeredEvidence.reply(raw, arabic: arabic);
    if (lacp != null) {
      return (command: 'LACP bundle and VLAN evidence', text: lacp);
    }
    final hsrp = HsrpSnapshotEvidence.reply(raw, arabic: arabic);
    if (hsrp != null) return (command: 'HSRP tracking evidence', text: hsrp);
    final hsrpRaw = HsrpRawEvidence.reply(raw, arabic: arabic);
    if (hsrpRaw != null) return (command: 'show standby', text: hsrpRaw);
    final capacity = DhcpCapacityEvidence.reply(raw, arabic: arabic);
    if (capacity != null) {
      return (command: 'DHCP capacity reasoning', text: capacity);
    }
    final timeline = DhcpLeaseTimeline.reply(raw, arabic: arabic);
    if (timeline != null) {
      return (command: 'DHCP lease timeline reasoning', text: timeline);
    }
    final dhcp = DhcpRelayEvidence.reply(raw, arabic: arabic);
    if (dhcp != null) return (command: 'DHCPv4 relay evidence', text: dhcp);
    final iosRoutes = IosRoutePairEvidence.reply(raw, arabic: arabic);
    if (iosRoutes != null) return (command: 'show ip route', text: iosRoutes);
    final trunk = LinkedTrunkEvidence.reply(raw, arabic: arabic);
    final route =
        PairedRouteEvidence.reply(raw, arabic: arabic) ??
        (PairedRouteEvidence.containsMultipleLookups(raw)
            ? (arabic
                  ? '\u062a\u0639\u0630\u0651\u0631\u062a \u0645\u0642\u0627\u0631\u0646\u0629 \u0627\u0644\u0645\u0633\u0627\u0631\u0627\u062a. \u0623\u0631\u0633\u0644 \u0645\u062e\u0631\u062c\u064a\u0646 \u0643\u0627\u0645\u0644\u064a\u0646 \u0645\u0646 \u062c\u0647\u0627\u0632\u064a\u0646 \u0645\u0633\u0645\u0651\u064a\u064a\u0646 \u0645\u0639 \u0639\u0643\u0633 \u0639\u0646\u0648\u0627\u0646\u064a \u0627\u0644\u0645\u0635\u062f\u0631 \u0648\u0627\u0644\u0648\u062c\u0647\u0629.'
                  : 'These lookups cannot be compared safely as pasted. Supply two complete outputs from named endpoints with exact reversed source/destination addresses. If VRF, marks or other selectors matter, give the context for each endpoint rather than mixing the outputs.')
            : null);
    if (trunk == null && route == null) return null;
    return (
      command: [
        if (trunk != null) 'show interfaces trunk',
        if (route != null) 'ip route get',
      ].join(' + '),
      text: [?trunk, ?route].join('\n\n'),
    );
  }
}
