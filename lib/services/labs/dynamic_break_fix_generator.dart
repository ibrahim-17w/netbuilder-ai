import '../../models/network_intent.dart';
import '../topology_reasoner.dart';
import 'break_fix_scenarios.dart';

/// Turns the plan the user is actually working on into a Break-Fix lab.
///
/// The fault is chosen deterministically from what the plan already contains -
/// OSPF gets a passive transit interface, VLANs get a trunk that drops the
/// VLAN, and a routed host gets a shut uplink - and every device name, port and
/// address in the lab is taken from that plan, so practising never means
/// reading a different topology.
class DynamicBreakFixGenerator {
  const DynamicBreakFixGenerator._();

  static BreakFixScenario? fromPlan(NetworkIntent plan) {
    if (plan.nodes.length < 2) return null;
    final routing = plan.routing.toLowerCase();
    if (routing.contains('ospf')) return _ospfPassiveTransit(plan);
    if (plan.vlans.isNotEmpty) return _trunkMissingVlan(plan);
    return _shutdownUplink(plan);
  }

  static bool _isHost(NetNode node) {
    const kinds = {'pc', 'laptop', 'server', 'printer'};
    return kinds.contains(node.type.trim().toLowerCase());
  }

  static bool _isRouter(NetNode node) =>
      node.type.trim().toLowerCase().contains('router');

  static bool _isSwitch(NetNode node) =>
      node.type.trim().toLowerCase().contains('switch');

  static NetNode? _firstWhere(
    Iterable<NetNode> nodes,
    bool Function(NetNode) test,
  ) {
    for (final node in nodes) {
      if (test(node)) return node;
    }
    return null;
  }

  static NetLink? _firstWhereLink(
    Iterable<NetLink> links,
    bool Function(NetLink) test,
  ) {
    for (final link in links) {
      if (test(link)) return link;
    }
    return null;
  }

  static String? _ipOf(NetworkIntent plan, String node) {
    for (final addr in plan.addressing) {
      if (addr.node == node) return addr.ipCidr;
    }
    return null;
  }

  static String _plainIp(String? cidr) {
    final value = (cidr ?? '').trim();
    final slash = value.indexOf('/');
    return slash < 0 ? value : value.substring(0, slash);
  }

  // --- OSPF: the transit interface is marked passive ------------------------

  static BreakFixScenario _ospfPassiveTransit(NetworkIntent plan) {
    final router = _firstWhere(plan.nodes, _isRouter) ?? plan.nodes.first;
    NetLink? link;
    for (final candidate in plan.links) {
      if (candidate.a != router.name && candidate.b != router.name) continue;
      final other = candidate.a == router.name ? candidate.b : candidate.a;
      if (plan.nodes.any((n) => n.name == other && _isRouter(n))) {
        link = candidate;
        break;
      }
    }
    link ??= _firstWhereLink(
      plan.links,
      (l) => l.a == router.name || l.b == router.name,
    );
    final peerName = link == null
        ? plan.nodes.last.name
        : (link.a == router.name ? link.b : link.a);
    final localIf = link == null
        ? 'GigabitEthernet0/1'
        : (link.a == router.name ? link.aIf : link.bIf);
    final host =
        _firstWhere(plan.nodes.where((n) => n.name != peerName), _isHost) ??
        plan.nodes.first;
    final target =
        _firstWhere(plan.nodes.where((n) => n.name != host.name), _isHost) ??
        plan.nodes.last;
    final routerIp = _ipOf(plan, router.name);
    final peerIp = _plainIp(_ipOf(plan, peerName));

    NetworkIntent fixedPlan() =>
        plan.copyWith(projectName: 'Practice-${plan.projectName}');

    final hopNodes = <String>[host.name, router.name, peerName];
    if (target.name != peerName) hopNodes.add(target.name);

    return BreakFixScenario(
      id: 'bf-dynamic-ospf',
      title: 'OSPF transit interface ${router.name} $localIf is passive',
      titleAr:
          'واجهة العبور $localIf على ${router.name} مضبوطة passive في OSPF',
      difficulty: 'CCNP',
      difficultyAr: 'CCNP',
      symptom:
          '${host.name} cannot reach ${target.name}: ${router.name} never forms an OSPF '
          'adjacency with $peerName${peerIp.isEmpty ? '' : ' ($peerIp)'} because '
          '$localIf is marked passive-interface.',
      symptomAr:
          'لا يستطيع ${host.name} الوصول إلى ${target.name}: لا يبني ${router.name} جوار OSPF مع '
          '$peerName${peerIp.isEmpty ? '' : ' ($peerIp)'} لأن $localIf مضبوطة passive-interface.',
      hint:
          'Inspect `show ip ospf interface $localIf` on ${router.name}: passive interfaces '
          'listen but never send Hello packets.',
      hintAr:
          'افحص `show ip ospf interface $localIf` على ${router.name}: الواجهات passive تستمع '
          'ولا ترسل رسائل Hello.',
      sourceNode: host.name,
      targetNode: target.name,
      devices: [host.name, router.name, peerName, target.name],
      quickCommands: [
        'show ip ospf neighbor',
        'show ip ospf interface $localIf',
        'show running-config',
        'show ip route',
      ],
      fixOptions: [
        BreakFixOption(
          id: 'opt-dynamic-ospf',
          label: 'Remove the passive flag: `no passive-interface $localIf`',
          labelAr: 'إزالة الوضع passive: `no passive-interface $localIf`',
          cliCommand: 'router ospf 1\n no passive-interface $localIf',
          isCorrect: true,
          explanation:
              'Correct! $localIf faces $peerName, so it must send Hellos. Removing '
              'passive-interface restores the adjacency and the route to '
              '${target.name}.',
          explanationAr:
              'صحيح! الواجهة $localIf تواجه $peerName ويجب أن ترسل رسائل Hello؛ إزالة '
              'passive-interface تعيد الجوار والمسار إلى ${target.name}.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-ospf-passive',
          label: 'Keep it passive and raise the OSPF cost instead',
          labelAr: 'إبقاء الواجهة passive ورفع كلفة OSPF بدلاً من ذلك',
          cliCommand: 'interface $localIf\n ip ospf cost 65535',
          isCorrect: false,
          explanation:
              'Cost changes how a working adjacency is preferred; a passive '
              'interface has no adjacency at all.',
          explanationAr:
              'الكلفة تفضّل مساراً قائماً بالفعل، أما الواجهة passive فلا جوار لها أصلاً.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-ospf-area',
          label: 'Move $localIf into a different OSPF area',
          labelAr: 'نقل الواجهة $localIf إلى منطقة OSPF مختلفة',
          cliCommand: 'interface $localIf\n ip ospf 1 area 1',
          isCorrect: false,
          explanation:
              'Changing the area on one side creates an area mismatch and still '
              'leaves the interface passive.',
          explanationAr:
              'تغيير المنطقة من طرف واحد يسبب تعارض مناطق ويبقي الواجهة passive.',
        ),
      ],
      planFactory: ({required fixed}) => fixedPlan(),
      traceFactory: ({required fixed}) => ReachabilityVerdict(
        reachable: fixed,
        from: host.name,
        to: target.name,
        target: 'packet-tracer',
        hopNodes: fixed ? hopNodes : hopNodes.sublist(0, 3),
        hopEdges: [
          (from: host.name, to: router.name, ok: true),
          (from: router.name, to: peerName, ok: fixed),
          if (fixed && hopNodes.length > 3)
            (from: peerName, to: target.name, ok: true),
        ],
        ladder: [
          ReasonStep(
            check: 'Gateway',
            detail:
                '${host.name} reaches ${router.name} '
                '(${_plainIp(routerIp).isEmpty ? 'gateway' : _plainIp(routerIp)}).',
            linkFrom: host.name,
            linkTo: router.name,
          ),
          ReasonStep(
            check: 'OSPF Adjacency',
            detail: fixed
                ? '$localIf on ${router.name} sends Hellos and forms FULL with $peerName.'
                : '$localIf on ${router.name} is passive, so $peerName never becomes a neighbor.',
            blocked: !fixed,
            linkFrom: router.name,
            linkTo: peerName,
          ),
          if (fixed && hopNodes.length > 3)
            ReasonStep(
              check: 'Delivery',
              detail: '$peerName forwards the packet to ${target.name}.',
              linkFrom: peerName,
              linkTo: target.name,
            ),
        ],
      ),
      cliFactory: (device, command, {required fixed}) {
        final low = command.trim().toLowerCase();
        if (device == router.name && low.contains('neighbor')) {
          return fixed
              ? 'Neighbor ID  Pri  State    Dead Time  Address   Interface\n'
                    '$peerIp      1    FULL/DR  00:00:36   $peerIp  $localIf'
              : '(no OSPF neighbors formed - $localIf is passive)';
        }
        if (device == router.name && low.contains('running')) {
          return 'router ospf 1\n ${fixed ? 'no passive-interface' : 'passive-interface'} $localIf';
        }
        if (low.contains('route')) {
          return fixed
              ? 'O ${_plainIp(_ipOf(plan, target.name))}/24 [110/2] via $peerIp, $localIf'
              : 'C ${_plainIp(routerIp)}/24 $localIf\n! no OSPF route to ${target.name}';
        }
        return '$device# $command\n${fixed ? 'adjacency FULL' : 'no adjacency'}';
      },
      cliMatcher: (cli) {
        final low = cli.toLowerCase();
        return low.contains('no passive-interface') &&
            low.contains(localIf.toLowerCase());
      },
    );
  }

  // --- VLANs: the trunk does not allow the VLAN ----------------------------

  static BreakFixScenario _trunkMissingVlan(NetworkIntent plan) {
    final vlan = plan.vlans.first;
    final switches = plan.nodes.where(_isSwitch).toList();
    NetLink? trunk;
    for (final candidate in plan.links) {
      if (switches.any((s) => s.name == candidate.a) &&
          switches.any((s) => s.name == candidate.b)) {
        trunk = candidate;
        break;
      }
    }
    trunk ??= _firstWhereLink(
      plan.links,
      (l) =>
          switches.any((s) => s.name == l.a) ||
          switches.any((s) => s.name == l.b),
    );
    final a = trunk?.a ?? plan.nodes.first.name;
    final b = trunk?.b ?? plan.nodes.last.name;
    final aIf = trunk?.aIf ?? 'GigabitEthernet0/1';
    final hosts = plan.nodes.where(_isHost).toList();
    final source = hosts.isNotEmpty ? hosts.first : plan.nodes.first;
    final target = hosts.length > 1 ? hosts.last : plan.nodes.last;
    final otherVlan = plan.vlans.length > 1 ? plan.vlans.last : 1;
    final allowed = otherVlan == vlan ? 1 : otherVlan;

    NetworkIntent fixedPlan() =>
        plan.copyWith(projectName: 'Practice-${plan.projectName}');

    return BreakFixScenario(
      id: 'bf-dynamic-trunk',
      title: 'Trunk $a $aIf drops VLAN $vlan',
      titleAr: 'ترانك $a $aIf لا يمرر VLAN $vlan',
      difficulty: 'CCNA',
      difficultyAr: 'CCNA',
      symptom:
          '${source.name} cannot reach ${target.name} in VLAN $vlan: the $a-$b trunk '
          'only allows VLAN $allowed.',
      symptomAr:
          'لا يستطيع ${source.name} الوصول إلى ${target.name} في VLAN $vlan: ترانك $a-$b '
          'يسمح بـ VLAN $allowed فقط.',
      hint: 'Compare `show interfaces trunk` allowed lists on $a and $b.',
      hintAr: 'قارن قوائم VLAN المسموحة في `show interfaces trunk` على $a و$b.',
      sourceNode: source.name,
      targetNode: target.name,
      devices: [source.name, a, b, target.name],
      quickCommands: [
        'show interfaces trunk',
        'show vlan brief',
        'show running-config',
        'ping ${_plainIp(_ipOf(plan, target.name)).isEmpty ? target.name : _plainIp(_ipOf(plan, target.name))}',
      ],
      fixOptions: [
        BreakFixOption(
          id: 'opt-dynamic-trunk',
          label: 'Allow VLAN $vlan: `switchport trunk allowed vlan add $vlan`',
          labelAr:
              'السماح بـ VLAN $vlan: `switchport trunk allowed vlan add $vlan`',
          cliCommand:
              'interface $aIf\n switchport trunk allowed vlan add $vlan',
          isCorrect: true,
          explanation:
              'Correct! Adding VLAN $vlan to the trunk allow-list lets its tagged '
              'frames reach $b.',
          explanationAr:
              'صحيح! إضافة VLAN $vlan إلى قائمة الترانك تمرر إطاراتها إلى $b.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-access',
          label: 'Convert the $a-$b trunk to an access port',
          labelAr: 'تحويل ترانك $a-$b إلى منفذ access',
          cliCommand: 'interface $aIf\n switchport mode access',
          isCorrect: false,
          explanation:
              'An access port carries one untagged VLAN and breaks every other '
              'VLAN on the link.',
          explanationAr:
              'منفذ access يحمل VLAN واحداً غير موسوم ويعطّل بقية الشبكات على الوصلة.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-native',
          label: 'Set the native VLAN to $vlan on $a only',
          labelAr: 'تعيين Native VLAN إلى $vlan على $a فقط',
          cliCommand: 'interface $aIf\n switchport trunk native vlan $vlan',
          isCorrect: false,
          explanation:
              'Native VLAN affects untagged frames and does not add $vlan to the '
              'allowed list (and one-sided changes cause a mismatch).',
          explanationAr:
              'Native VLAN يخص الإطارات غير الموسومة ولا يضيف $vlan للقائمة المسموحة.',
        ),
      ],
      planFactory: ({required fixed}) => fixedPlan(),
      traceFactory: ({required fixed}) => ReachabilityVerdict(
        reachable: fixed,
        from: source.name,
        to: target.name,
        target: 'packet-tracer',
        hopNodes: fixed
            ? [source.name, a, b, target.name]
            : [source.name, a, b],
        hopEdges: [
          (from: source.name, to: a, ok: true),
          (from: a, to: b, ok: fixed),
          if (fixed) (from: b, to: target.name, ok: true),
        ],
        ladder: [
          ReasonStep(
            check: 'VLAN Tag',
            detail: '${source.name} is tagged into VLAN $vlan.',
            linkFrom: source.name,
            linkTo: a,
          ),
          ReasonStep(
            check: 'Trunk Allowed',
            detail: fixed
                ? '$a $aIf allows VLAN $vlan toward $b.'
                : '$a $aIf allows only VLAN $allowed, so VLAN $vlan frames are dropped.',
            blocked: !fixed,
            linkFrom: a,
            linkTo: b,
          ),
          if (fixed)
            ReasonStep(
              check: 'Delivery',
              detail: '$b delivers the frame to ${target.name}.',
              linkFrom: b,
              linkTo: target.name,
            ),
        ],
      ),
      cliFactory: (device, command, {required fixed}) {
        final low = command.trim().toLowerCase();
        if (low.contains('trunk')) {
          return 'Port      Mode         Encapsulation  Status        Native vlan\n'
              '$aIf     on           802.1q         trunking      1\n'
              'Port      Vlans allowed on trunk\n'
              '$aIf     ${fixed ? '$allowed,$vlan' : '$allowed'}';
        }
        if (low.contains('running')) {
          return 'interface $aIf\n switchport mode trunk\n'
              ' switchport trunk allowed vlan ${fixed ? '$allowed,$vlan' : '$allowed'}';
        }
        return '$device# $command\n'
            '${fixed ? 'VLAN $vlan forwarded' : 'VLAN $vlan filtered'}';
      },
      cliMatcher: (cli) {
        final low = cli.toLowerCase();
        return low.contains('allowed vlan add') && low.contains('$vlan');
      },
    );
  }

  // --- Routed host: its gateway interface is shut --------------------------

  static BreakFixScenario _shutdownUplink(NetworkIntent plan) {
    final router = _firstWhere(plan.nodes, _isRouter) ?? plan.nodes.first;
    final hostNames = plan.nodes.where(_isHost).map((n) => n.name).toSet();
    NetLink? link;
    for (final candidate in plan.links) {
      final touchesRouter =
          candidate.a == router.name || candidate.b == router.name;
      final other = candidate.a == router.name ? candidate.b : candidate.a;
      if (touchesRouter && hostNames.contains(other)) {
        link = candidate;
        break;
      }
    }
    link ??= _firstWhereLink(
      plan.links,
      (l) => l.a == router.name || l.b == router.name,
    );
    final linkedHost = link == null
        ? null
        : (link.a == router.name ? link.b : link.a);
    final host =
        (linkedHost == null
            ? null
            : _firstWhere(plan.nodes, (n) => n.name == linkedHost)) ??
        _firstWhere(plan.nodes, _isHost) ??
        plan.nodes.last;
    final routerIf = link == null
        ? 'GigabitEthernet0/0'
        : (link.a == router.name ? link.aIf : link.bIf);
    final gateway = _plainIp(_ipOf(plan, router.name));
    final hostIp = _plainIp(_ipOf(plan, host.name));

    NetworkIntent fixedPlan() =>
        plan.copyWith(projectName: 'Practice-${plan.projectName}');

    return BreakFixScenario(
      id: 'bf-dynamic-uplink',
      title: '${router.name} $routerIf is administratively down',
      titleAr: 'واجهة ${router.name} $routerIf معطّلة إدارياً',
      difficulty: 'CCNA',
      difficultyAr: 'CCNA',
      symptom:
          '${host.name}${hostIp.isEmpty ? '' : ' ($hostIp)'} has no connectivity: '
          '${router.name} $routerIf${gateway.isEmpty ? '' : ' ($gateway)'} is shut.',
      symptomAr:
          'يفقد ${host.name}${hostIp.isEmpty ? '' : ' ($hostIp)'} الاتصال: واجهة '
          '${router.name} $routerIf${gateway.isEmpty ? '' : ' ($gateway)'} معطّلة.',
      hint:
          '`show ip interface brief` shows administratively down for $routerIf.',
      hintAr:
          'يظهر `show ip interface brief` الحالة administratively down للواجهة $routerIf.',
      sourceNode: host.name,
      targetNode: router.name,
      devices: [host.name, router.name],
      quickCommands: [
        'show ip interface brief',
        'show running-config',
        'ping $gateway',
      ],
      fixOptions: [
        BreakFixOption(
          id: 'opt-dynamic-uplink',
          label:
              'Bring the interface up: `interface $routerIf` / `no shutdown`',
          labelAr: 'تفعيل الواجهة: `interface $routerIf` ثم `no shutdown`',
          cliCommand: 'interface $routerIf\n no shutdown',
          isCorrect: true,
          explanation:
              'Correct! $routerIf was shut, so ${host.name} had no gateway. '
              '`no shutdown` restores it.',
          explanationAr:
              'صحيح! الواجهة $routerIf كانت معطّلة فلم يجد ${host.name} بوابة؛ `no shutdown` يعيدها.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-gateway',
          label: 'Change the host gateway to a different address',
          labelAr: 'تغيير بوابة المضيف إلى عنوان آخر',
          cliCommand: 'ip default-gateway 192.0.2.1',
          isCorrect: false,
          explanation:
              'The gateway address is correct; the interface that owns it is down.',
          explanationAr: 'عنوان البوابة صحيح، لكن الواجهة التي تملكه معطّلة.',
        ),
        BreakFixOption(
          id: 'opt-dynamic-route',
          label: 'Add a static default route on ${router.name}',
          labelAr: 'إضافة مسار افتراضي ثابت على ${router.name}',
          cliCommand: 'ip route 0.0.0.0 0.0.0.0 192.0.2.1',
          isCorrect: false,
          explanation:
              'Routing is irrelevant while the local interface is administratively down.',
          explanationAr:
              'التوجيه لا يفيد ما دامت الواجهة المحلية معطّلة إدارياً.',
        ),
      ],
      planFactory: ({required fixed}) => fixedPlan(),
      traceFactory: ({required fixed}) => ReachabilityVerdict(
        reachable: fixed,
        from: host.name,
        to: router.name,
        target: 'packet-tracer',
        hopNodes: fixed ? [host.name, router.name] : [host.name],
        hopEdges: fixed
            ? [(from: host.name, to: router.name, ok: true)]
            : const [],
        ladder: [
          ReasonStep(
            check: 'Uplink',
            detail: fixed
                ? '$routerIf on ${router.name} is up/up and answers ARP for $gateway.'
                : '$routerIf on ${router.name} is administratively down, so ${host.name} has no gateway.',
            blocked: !fixed,
            linkFrom: host.name,
            linkTo: router.name,
          ),
        ],
      ),
      cliFactory: (device, command, {required fixed}) {
        final low = command.trim().toLowerCase();
        if (device == router.name && low.contains('brief')) {
          return '$routerIf  ${gateway.isEmpty ? 'unassigned' : gateway}  YES manual '
              '${fixed ? 'up                    up' : 'administratively down down'}';
        }
        if (device == router.name && low.contains('running')) {
          return 'interface $routerIf\n ip address ${gateway.isEmpty ? '192.0.2.1' : gateway} 255.255.255.0\n'
              '${fixed ? ' no shutdown' : ' shutdown'}';
        }
        return '$device# $command\n${fixed ? 'gateway replies' : 'no reply (interface down)'}';
      },
      cliMatcher: (cli) {
        final low = cli.toLowerCase();
        return low.contains('no shutdown') &&
            low.contains(routerIf.toLowerCase());
      },
    );
  }
}
