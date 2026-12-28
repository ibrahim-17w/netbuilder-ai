// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/models/typed_plan_config.dart';
import 'package:net_builder/services/scoped_port_preview.dart';
import 'package:net_builder/services/topology_scope.dart';

NetworkIntent lab(int size) {
  final nodes = <NetNode>[], ports = <InterfaceConfig>[], links = <NetLink>[];
  for (var i = 0; i < size; i++) {
    final sw = i % 25 == 0, name = 'D$i', group = i ~/ 25;
    nodes.add(
      NetNode(
        name: name,
        type: sw ? 'switch' : 'pc',
        siteId: 'Department $group',
      ),
    );
    if (!sw) {
      final access = 'D${group * 25}', iface = 'Fa0/${i % 25}';
      links.add(
        NetLink(a: access, aIf: iface, b: name, bIf: 'Fa0', cable: 'copper'),
      );
      ports.add(
        InterfaceConfig(
          device: access,
          iface: iface,
          mode: 'access',
          accessVlan: 10 + group % 4,
        ),
      );
    }
  }
  return NetworkIntent(
    projectName: 'Input fixture $size',
    nodes: nodes,
    links: links,
    interfaces: ports,
  );
}

void main() {
  for (final size in [317, 1000]) {
    test(
      '$size-device scope and edit interaction costs (desktop Dart, not mobile rendering)',
      () {
        final plan = lab(size), before = jsonEncode(plan.toJson());
        final totals = <String, List<int>>{};
        T time<T>(String name, T Function() f) {
          final w = Stopwatch()..start();
          final r = f();
          (totals[name] ??= []).add(w.elapsedMicroseconds);
          return r;
        }

        for (var run = 0; run < 21; run++) {
          final index = time('scopeIndex', () => TopologyScopeIndex(plan));
          expect(
            time(
              'focusSite',
              () => index.matching((site: 'Department 1', vlan: null)),
            )!.length,
            25,
          );
          final preview = time(
            'previewVlan',
            () => ScopedPortPreview.preview(
              plan,
              vlan: 11,
              description: 'Student devices',
            ),
          );
          final next = time('applyOneEdit', preview.apply);
          expect(preview.rows, isNotEmpty);
          for (final (_, p) in next.interfaces.indexed) {
            expect(
              p.description,
              p.accessVlan == 11 ? 'Student devices' : null,
            );
          }
          expect(next.nodes.length, size);
          expect(next.links.length, plan.links.length);
        }
        expect(jsonEncode(plan.toJson()), before);
        print(
          '$size devices; desktop plan operations in microseconds (median of 20 warm runs): ${totals.map((k, v) {
            final sorted = v.skip(1).toList()..sort();
            return MapEntry(k, sorted[10]);
          })}',
        );
      },
    );
  }
  test(
    'only access ports in exact site change, preview rejects command separators/newlines',
    () {
      final p = lab(50),
          plan = p.copyWith(
            interfaces: [
              ...p.interfaces,
              const InterfaceConfig(
                device: 'D0',
                iface: 'Gi0/1',
                mode: 'trunk',
              ),
            ],
          );
      final preview = ScopedPortPreview.preview(
        plan,
        site: 'Department 0',
        description: 'Lab clients',
      );
      expect(preview.rows.length, 24);
      expect(preview.apply().interfaces.last.description, isNull);
      expect(
        ScopedPortPreview.preview(
          plan,
          site: 'Unknown',
          description: 'Lab',
        ).rows,
        isEmpty,
      );
      expect(
        () => ScopedPortPreview.preview(
          plan,
          vlan: 10,
          description: 'line\nline',
        ),
        throwsArgumentError,
      );
    },
  );
}
