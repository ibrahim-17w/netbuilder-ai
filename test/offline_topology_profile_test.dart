import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import '../tool/offline_topology_profile.dart';

void main() {
  const seed = int.fromEnvironment(
    'NETBUILDER_PROFILE_SEED',
    defaultValue: OfflineTopologyFixture.defaultSeed,
  );
  const samples = int.fromEnvironment(
    'NETBUILDER_PROFILE_SAMPLES',
    defaultValue: 9,
  );
  const showReport = bool.fromEnvironment('NETBUILDER_PROFILE_REPORT');

  test(
    'fixture is repeatable, exact, fully connected, and has no shared port or IP',
    () {
      for (final n in OfflineTopologyFixture.sizes) {
        final fixture = OfflineTopologyFixture(n, seed: seed);
        final plan = fixture.plan;
        expect(
          OfflineTopologyFixture(n, seed: seed).plan.toJson(),
          plan.toJson(),
        );
        final alternate = seed == OfflineTopologyFixture.maxSeed ? 0 : seed + 1;
        expect(
          OfflineTopologyFixture(n, seed: alternate).positions,
          isNot(fixture.positions),
        );
        expect(plan.nodes.map((row) => row.name).toSet(), hasLength(n));
        expect(plan.links, hasLength(n - 1));
        expect(fixture.positions, hasLength(n));
        expect(
          plan.addressing.map((row) => row.ipCidr).toSet(),
          hasLength(plan.addressing.length),
        );
        expect(
          plan.links.every(
            (l) => l.exactPorts && l.aIf.isNotEmpty && l.bIf.isNotEmpty,
          ),
          isTrue,
        );
        final used = <String>{};
        for (final l in plan.links) {
          expect(used.add('${l.a}/${l.aIf}'), isTrue);
          expect(used.add('${l.b}/${l.bIf}'), isTrue);
        }
        final path = fixture.trace();
        expect(path.reachable, isTrue);
        expect(path.hopNodes.first, fixture.source);
        expect(path.hopNodes.last, fixture.destination);
      }
    },
  );

  test('only documented counts, seeds and measurement limits are accepted', () {
    for (final n in [0, 49, 301, 1000]) {
      expect(() => OfflineTopologyFixture(n), throwsArgumentError);
    }
    for (final s in [-1, OfflineTopologyFixture.maxSeed + 1]) {
      expect(() => OfflineTopologyFixture(50, seed: s), throwsRangeError);
    }
    expect(() => measureOfflineTopology(50, samples: 2), throwsRangeError);
    expect(() => measureOfflineTopology(50, samples: 32), throwsRangeError);
    expect(() => measureOfflineTopology(50, warmup: 7), throwsRangeError);
  });

  for (final n in OfflineTopologyFixture.sizes) {
    test('records real local operations for $n synthetic devices', () {
      final report = measureOfflineTopology(n, seed: seed, samples: samples);
      expect(report['devices'], n);
      expect(report['links'], n - 1);
      expect(report['layout_positions'], n);
      expect(report['path_reachable_in_model'], isTrue);
      expect(
        report['json_bytes'],
        isA<int>().having((x) => x, 'input bytes', greaterThan(0)),
      );
      final results = report['measured_results']! as Map<String, int>;
      expect(results['fixture_creation'], n);
      expect(results['topology_position_snap'], n);
      expect(results['plan_json_round_trip'], n);
      expect(results['offline_path_reasoning'], greaterThanOrEqualTo(3));
      expect(results['local_config_text'], greaterThan(0));
      expect(results['local_plan_validation'], 0);
      final times = report['timings']! as Map<String, Map<String, num>>;
      expect(times.keys.toSet(), results.keys.toSet());
      for (final timing in times.values) {
        expect(timing['samples'], samples);
        expect(timing['min_us'], greaterThanOrEqualTo(0));
        expect(timing['median_us'], greaterThanOrEqualTo(timing['min_us']!));
        expect(timing['p95_us'], greaterThanOrEqualTo(timing['median_us']!));
        expect(timing['max_us'], greaterThanOrEqualTo(timing['p95_us']!));
      }
      if (showReport) {
        // This report intentionally contains no protocol config or addresses.
        // ignore: avoid_print
        print(
          'NETBUILDER_OFFLINE_PROFILE ${jsonEncode({'runtime': Platform.version.split(' ').first, 'os': Platform.operatingSystem, ...report})}',
        );
      }
    });
  }
}
