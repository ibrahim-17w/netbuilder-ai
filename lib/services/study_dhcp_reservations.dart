import '../models/network_intent.dart';
import 'network_study.dart';
import 'dhcp_pool_plan.dart';
import 'network_tools.dart';

/// An allowlisted build rule, never a study-text interpreter or IOS executor.
class StudyDhcpReservations {
  static const lessonId = 'op-edge-dhcp-pool-explicit-static-spacing';
  static const field = 'plannedStaticReservations';
  static const _ip = r'(?:[0-9]{1,3}\.){3}[0-9]{1,3}';
  static final _clause = RegExp(
    '(?:^|(?<=[.;!?؛])\\s+|\\n\\s*)'
    '(?:exclude|reserve|استثنِ?|استبعد|احجز)\\s+($_ip)'
    '(?:\\s*(?:-|–|through|to|إلى|الى)\\s*($_ip))?'
    '\\s+(?:from\\s+(?:the\\s+)?dhcp(?:\\s+pool)?|من\\s+(?:مجال\\s+)?dhcp)'
    '(?=\\s*(?:[.;!?؛]\\s|[.;!?؛]?\$))',
    caseSensitive: false,
  );
  final List<({int low, int high})> ranges;
  final bool invalid;
  final String remaining;

  StudyDhcpReservations._(this.ranges, this.invalid, this.remaining);

  factory StudyDhcpReservations.read(String input) {
    final ranges = <({int low, int high})>[];
    var invalid = false;
    final remaining = input.replaceAllMapped(_clause, (m) {
      final lo = NetworkTools.ipToInt(m[1]!);
      final hi = NetworkTools.ipToInt(m[2] ?? m[1]!);
      if (lo == null || hi == null || hi < lo) {
        invalid = true;
      } else {
        ranges.add((low: lo, high: hi));
      }
      return ' ';
    });
    return StudyDhcpReservations._(ranges, invalid, remaining);
  }

  NetworkIntent apply(NetworkIntent plan) {
    if (ranges.isEmpty && !invalid) return plan;
    NetworkIntent review(String why) => plan.copyWith(
      questions: [...plan.questions, 'DHCP reservation not applied: $why'],
    );
    if (invalid) return review('check the IPv4 addresses and range order.');
    if (NetworkStudy.byId(lessonId) == null) {
      return review('the supporting design lesson is unavailable.');
    }
    final owners = plan.nodes
        .where((n) => n.services.contains('dhcp'))
        .toList();
    if (owners.length != 1 || owners.single.type != 'server') {
      return review('identify a single DHCP server and its LAN.');
    }
    final owner = owners.single;
    final rules = owner.serviceRules['dhcp'];
    if ((rules is Map && rules.containsKey('pools')) ||
        plan.security.branchNetwork != null ||
        plan.addressing.any(
          (a) =>
              a.iface.contains('.') &&
              plan.nodes.any((n) => n.name == a.node && n.type == 'router'),
        )) {
      return review(
        'this scope uses explicit or multiple pools; select the pool to edit.',
      );
    }
    final addresses = plan.addressing
        .where((a) => a.node == owner.name)
        .toList();
    final subnet = addresses.length == 1
        ? NetworkTools.subnet(addresses.single.ipCidr)
        : null;
    if (subnet == null ||
        subnet.prefix >= 31 ||
        ranges.any(
          (r) =>
              r.low < NetworkTools.ipToInt(subnet.firstHost)! ||
              r.high > NetworkTools.ipToInt(subnet.lastHost)!,
        )) {
      return review(
        'the full reservation must be inside the serving LAN’s usable host range.',
      );
    }
    final updated = plan.copyWith(
      nodes: [
        for (final n in plan.nodes)
          if (n != owner)
            n
          else
            NetNode.fromJson({
              ...n.toJson(),
              'serviceRules': {
                ...n.serviceRules,
                'dhcp': {
                  if (rules is Map) ...Map<String, dynamic>.from(rules),
                  field: [
                    for (final r in ranges)
                      {
                        'first': NetworkTools.intToIp(r.low),
                        'last': NetworkTools.intToIp(r.high),
                      },
                  ],
                },
              },
            }),
      ],
      notes: [
        ...plan.notes,
        'The server will exclude the reserved IPv4 range from DHCP [$lessonId].',
      ],
    );
    final pools = DhcpPoolPlan.configFor(updated, owner.name)?['pools'];
    if (pools is! List || pools.isEmpty) {
      return updated.copyWith(
        questions: [
          ...updated.questions,
          'No contiguous DHCP addresses remain after exclusions. '
              'Reduce the requested reservation or enlarge the LAN.',
        ],
      );
    }
    return updated;
  }
}
