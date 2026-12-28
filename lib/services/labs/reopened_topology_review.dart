import 'lab_evidence.dart';

/// A missing link in incomplete evidence is not proof of a disconnected node.
List<String> reopenedTopologyFindings(LabEvidence lab) {
  if (!lab.decoded || !lab.inventoryComplete) {
    return ['Not checked: the saved inventory is incomplete.'];
  }
  final counts = <String, int>{};
  for (final d in lab.devices) {
    counts.update(d.name, (v) => v + 1, ifAbsent: () => 1);
  }
  final touched = <String>{}, ports = <(String, String)>{}, out = <String>{};
  for (final e in counts.entries) {
    if (e.value > 1) {
      out.add(
        '${e.key}: duplicate device label; endpoint identity is ambiguous.',
      );
    }
  }
  for (final l in lab.links) {
    for (final e in [(l.a, l.aIf), (l.b, l.bIf)]) {
      final (name, rawPort) = e;
      if (counts[name] != 1) {
        out.add('$name: missing or ambiguous cable endpoint.');
        continue;
      }
      if (counts[l.a] == 1 && counts[l.b] == 1 && l.a != l.b) touched.add(name);
      final port = canonicalInterface(rawPort);
      if (port.isNotEmpty && !ports.add((name, port))) {
        out.add('$name $rawPort: more than one saved cable uses this port.');
      }
    }
  }
  if (lab.devices.length > 1) {
    for (final d in counts.keys.where(
      (d) => counts[d] == 1 && !touched.contains(d),
    )) {
      out.add(
        '$d: no saved cable to a different identified device. Wireless or deliberate isolation may be valid.',
      );
    }
  }
  return out.toList();
}
