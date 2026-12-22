import '../models/network_intent.dart';
import 'network_tools.dart';
import 'topology_reasoner.dart';

/// Printable/copyable teaching documents. Output is a whitelist: aliases,
/// validated IPv4 CIDRs, planned edges and model verdicts. Never export
/// credentials, original labels, notes, rule bodies or generated CLI.
class LabHandout {
  const LabHandout(this.student, this.answerKey);
  final String student;
  final String answerKey;

  factory LabHandout.fromPlan(NetworkIntent plan) {
    final labels = <String, String>{};
    final counts = <String, int>{};
    for (final node in plan.nodes) {
      final kind = switch (node.type.toLowerCase()) {
        'router' => 'Router',
        'switch' => 'Switch',
        'pc' => 'PC',
        'laptop' => 'Laptop',
        'server' => 'Server',
        _ => 'Device',
      };
      final count = counts.update(kind, (n) => n + 1, ifAbsent: () => 1);
      labels.putIfAbsent(node.name, () => '$kind$count');
    }
    final addressed = <String>{};
    final student = StringBuffer('# Student lab handout\n\n')
      ..writeln(
        'Use an offline simulator. Labels below are safe classroom aliases.',
      )
      ..writeln('\n## Topology diagram\n\n```mermaid\nflowchart LR');
    for (final label in labels.values) {
      student.writeln('  $label[$label]');
    }
    for (final link in plan.wiredLinks) {
      final a = labels[link.a], b = labels[link.b];
      if (a != null && b != null && a != b) student.writeln('  $a --- $b');
    }
    student.writeln('```\n\n## Planned IPv4 addressing\n');
    for (final row in plan.addressing) {
      final name = labels[row.node];
      final cidr = row.ipCidr;
      if (name == null ||
          !RegExp(r'^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$').hasMatch(cidr) ||
          NetworkTools.subnet(cidr) == null) {
        continue;
      }
      addressed.add(row.node);
      final iface =
          RegExp(
            r'^(?:[fgse]|fa|gi|te|eth|ethernet|fastethernet|gigabitethernet|serial|loopback|vlan)[0-9][0-9/.]*$',
            caseSensitive: false,
          ).hasMatch(row.iface)
          ? ' ${row.iface}'
          : '';
      student.writeln('- $name$iface: $cidr');
    }
    if (addressed.isEmpty) {
      student.writeln('- No valid planned IPv4 addresses.');
    }
    student
      ..writeln('\n## Lab steps\n')
      ..writeln('1. Recreate the topology and label each device as shown.')
      ..writeln(
        '2. Configure the planned addresses. Check local links and masks.',
      )
      ..writeln(
        '3. Run each ping in the simulator. Record what happens and compare with the model.',
      )
      ..writeln('\n## Checks to run\n');

    final answer = StringBuffer('# Instructor answer key\n\n')
      ..writeln(
        'Expected checks from the offline plan model, not measured results. '
        'The actual simulator can differ if it is configured differently.',
      )
      ..writeln('\n## Expected IPv4 checks\n');
    final preferred = [
      for (final node in plan.nodes)
        if (addressed.contains(node.name) &&
            const {'pc', 'laptop', 'server'}.contains(node.type.toLowerCase()))
          node.name,
    ];
    final endpoints = (preferred.length >= 2 ? preferred : addressed)
        .take(6)
        .toList();
    if (endpoints.length < 2) {
      student.writeln(
        'No pair check is available until at least two devices have IPv4 addresses.',
      );
      answer.writeln('No modeled pair verdict is available.');
    }
    var number = 0;
    for (var i = 0; i < endpoints.length; i++) {
      for (var j = i + 1; j < endpoints.length; j++) {
        if (number >= 12) break;
        final from = endpoints[i], to = endpoints[j];
        final caption = '${++number}. ${labels[from]} → ${labels[to]}';
        student.writeln(
          '$caption: record ping outcome and first failed check, if any.',
        );
        final verdict = TopologyReasoner.explain(
          plan: plan,
          from: from,
          to: to,
          target: 'classroom ping',
        );
        // The label below is fixed by the reasoner, but do not export
        // free-form reason details (which can echo imported strings).
        final stop = verdict.ladder.lastOrNull;
        final check =
            const {
              'Link',
              'Interface',
              'Addressing',
              'Subnet',
              'Gateway',
              'Duplicates',
              'Routing',
              'Cables',
              'STP',
              'VLAN',
              'ACL',
              'NAT',
            }.contains(stop?.check)
            ? ' (${stop!.check})'
            : '';
        answer.writeln(
          '$caption: ${switch (verdict.reachable) {
            true => 'expected reachable',
            false => 'expected blocked$check',
            null => 'not enough model information$check',
          }}.',
        );
      }
    }
    return LabHandout(student.toString(), answer.toString());
  }
}
