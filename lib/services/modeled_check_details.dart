import '../models/network_intent.dart';
import 'modeled_route_decision.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';

const modeledAdminCheck = 'interface_admin';
const modeledRouteCheck = 'route_egress';

typedef ModeledExpectation = ({bool? matches, String detail});

abstract final class ModeledCheckDetails {
  static bool isNamedKind(String kind) =>
      kind == modeledAdminCheck || kind == modeledRouteCheck;

  static ModeledExpectation inspect(
    NetworkIntent plan, {
    required String kind,
    required String device,
    required String subject,
    required bool allow,
    String expectedPort = '',
  }) {
    if (plan.nodes.where((n) => n.name == device).length != 1) {
      return (
        matches: null,
        detail: 'Device is missing or ambiguous in this revision.',
      );
    }
    if (kind == modeledAdminCheck) {
      final port = ptPortName(subject);
      final values = {
        for (final p in plan.interfaces)
          if (p.device == device &&
              ptPortName(p.iface) == port &&
              p.shutdown != null)
            p.shutdown!,
      };
      if (port.isEmpty || values.length != 1) {
        return (
          matches: null,
          detail:
              'No single explicit administrative state is saved for this interface. Cabling does not prove it is enabled.',
        );
      }
      return (
        matches: !values.single == allow,
        detail: values.single
            ? 'The plan explicitly shuts this interface down. Operational state was not observed.'
            : 'The plan explicitly enables this interface. Operational state was not observed.',
      );
    }
    if (kind == modeledRouteCheck) {
      final route = ModeledRouteDecision.explain(plan, device, subject);
      final expected = ptPortName(expectedPort);
      final port = route.egress;
      final matches = port == null || expected.isEmpty
          ? null
          : ptPortName(port) == expected;
      return (matches: matches, detail: route.explanation);
    }
    return (matches: null, detail: 'This offline check type is not supported.');
  }

  static bool validSubject(String kind, String subject) => switch (kind) {
    modeledAdminCheck =>
      subject.trim().isNotEmpty && subject.trim().length <= 80,
    modeledRouteCheck => NetworkTools.ipToInt(subject.trim()) != null,
    _ => false,
  };

  static List<String> ports(NetworkIntent plan, String device) => {
    for (final p in plan.interfaces)
      if (p.device == device) p.iface.trim(),
    for (final p in plan.addressing)
      if (p.node == device) p.iface.trim(),
    for (final link in plan.links)
      if (link.a == device) link.aIf.trim(),
    for (final link in plan.links)
      if (link.b == device) link.bIf.trim(),
  }.where((s) => s.isNotEmpty).map(ptPortName).toSet().toList()..sort();
}
