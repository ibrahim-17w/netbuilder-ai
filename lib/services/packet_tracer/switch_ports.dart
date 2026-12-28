import '../../models/network_intent.dart';
import 'catalog.dart';
import 'hardware_check.dart';

/// Physical Ethernet ports, grouped from the same inventory the builder uses.
class SwitchPorts {
  static final _interface = RegExp(
    r'^(ethernet|fastethernet|gigabitethernet|tengigabitethernet)\d+(?:/\d+)*$',
  );

  static String? family(String name) =>
      _interface.firstMatch(ptPortName(name))?.group(1);

  static Set<String> inventory(NetNode node) {
    final variants = PtHardwareCheck.variantsForNode(node);
    return {
      for (final variant in variants)
        for (final port in variant.ports)
          if (family(port.name) != null) ptPortName(port.name),
    };
  }

  static int capacity(NetNode node) {
    final known = inventory(node);
    return known.isEmpty
        ? NetworkIntent.switchPortCapacity(node.model)
        : known.length;
  }
}
