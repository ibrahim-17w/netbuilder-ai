import '../../models/network_intent.dart';
import '../network_tools.dart';
import '../topology_reasoner.dart';

/// Two small editable IPV4 labs. The grader sees only the resulting topology,
/// never the selected exercise, guessed fault or a "correct answer" flag.
class WiredRepairCase {
  static const addresses = <String>['10.24.8.2', '10.24.8.200'];
  static NetworkIntent plan(String desk, bool cable) => NetworkIntent(
    projectName: 'Branch desk recovery',
    nodes: const [
      NetNode(name: 'Desk', type: 'pc'),
      NetNode(name: 'Access', type: 'switch'),
      NetNode(name: 'Files', type: 'server'),
      NetNode(name: 'Print', type: 'printer'),
    ],
    links: [
      if (cable)
        const NetLink(a: 'Desk', aIf: 'Fa0', b: 'Access', bIf: 'Fa0/1'),
      const NetLink(a: 'Files', aIf: 'Fa0', b: 'Access', bIf: 'Fa0/2'),
      const NetLink(a: 'Print', aIf: 'Fa0', b: 'Access', bIf: 'Fa0/3'),
    ],
    addressing: [
      InterfaceAddr(node: 'Desk', iface: 'Fa0', ipCidr: desk),
      InterfaceAddr(
        node: 'Files',
        iface: 'Fa0',
        ipCidr: '${addresses.first}/24',
      ),
      InterfaceAddr(
        node: 'Print',
        iface: 'Fa0',
        ipCidr: '${addresses.last}/24',
      ),
    ],
  );
  static ({bool passed, String en, String ar}) grade(NetworkIntent p) {
    final used = <int>{};
    for (final a in p.addressing) {
      final parsed = NetworkTools.parseCidr(a.ipCidr),
          net = NetworkTools.subnet(a.ipCidr);
      if (parsed == null ||
          net == null ||
          parsed.$1 < NetworkTools.ipToInt(net.firstHost)! ||
          parsed.$1 > NetworkTools.ipToInt(net.lastHost)!) {
        return (
          passed: false,
          en: 'Invalid host address on ${a.node}.',
          ar: 'عنوان المضيف غير صالح على ${a.node}.',
        );
      }
      if (!used.add(parsed.$1)) {
        return (
          passed: false,
          en: 'Duplicate host address on the LAN.',
          ar: 'عنوان مضيف مكرر في الشبكة المحلية.',
        );
      }
    }
    for (final name in ['Files', 'Print']) {
      for (final pair in [('Desk', name), (name, 'Desk')]) {
        final trace = TopologyReasoner.explain(
          plan: p,
          from: pair.$1,
          to: pair.$2,
          target: 'packet-tracer',
        );
        if (trace.reachable != true) {
          return (
            passed: false,
            en: 'No verified path: ${pair.$1} → ${pair.$2}.',
            ar: 'تعذر التحقق من المسار: ${pair.$1} ← ${pair.$2}.',
          );
        }
        final from = p.addressing.firstWhere((a) => a.node == pair.$1),
            to = p.addressing.firstWhere((a) => a.node == pair.$2);
        final net = NetworkTools.subnet(from.ipCidr)!,
            dst = NetworkTools.parseCidr(to.ipCidr)!.$1;
        if (dst < NetworkTools.ipToInt(net.firstHost)! ||
            dst > NetworkTools.ipToInt(net.lastHost)!) {
          return (
            passed: false,
            en: '${pair.$1} considers ${pair.$2} off-link; there is no router.',
            ar: 'يعتبر ${pair.$1} أن ${pair.$2} خارج الشبكة ولا يوجد موجّه.',
          );
        }
      }
    }
    return (
      passed: true,
      en: 'Restored: both peers can exchange traffic with Desk in the model.',
      ar: 'تم الإصلاح: يمكن للجهازين تبادل البيانات مع Desk في النموذج.',
    );
  }
}
