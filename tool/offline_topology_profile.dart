library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/build_artifact_service.dart';
import 'package:net_builder/services/topology_layout_tools.dart';
import 'package:net_builder/services/topology_reasoner.dart';
import 'package:net_builder/services/validator_service.dart';

/// Bounded, synthetic fixture. Does not look at preferences or user plans.
final class OfflineTopologyFixture {
  static const sizes = [50, 150, 300];
  static const defaultSeed = 42;
  static const maxSeed = 2147483645;
  final int seed;
  final NetworkIntent plan;
  final String source;
  final String destination;
  final Map<String, Offset> positions;

  OfflineTopologyFixture._(
    this.seed,
    this.plan,
    this.source,
    this.destination,
    Map<String, Offset> positions,
  ) : positions = Map.unmodifiable(positions);

  factory OfflineTopologyFixture(int count, {int seed = defaultSeed}) {
    if (!sizes.contains(count)) throw ArgumentError.value(count, 'count');
    RangeError.checkValueInInterval(seed, 0, maxSeed, 'seed');
    // Small deterministic generator local to this synthetic fixture. Its
    // sequence does not depend on dart:math Random's implementation.
    var state = seed + 1;
    int next(int upper) {
      state = (48271 * state) % 2147483647;
      return state % upper;
    }

    final switches = (count + 21) ~/ 23; // At most 22 endpoints per switch.
    final hosts = count - switches - 1; // One router anchors the wired LAN.
    final planNodes = <NetNode>[
      const NetNode(name: 'R1', type: 'router', model: '2911'),
    ];
    final links = <NetLink>[];
    final addresses = <InterfaceAddr>[
      const InterfaceAddr(node: 'R1', iface: 'g0/0', ipCidr: '10.54.0.1/23'),
    ];
    final layout = <String, Offset>{'R1': const Offset(48, 48)};
    String host(int index) => 'PC$index';
    void connect(String a, String portA, String b, String portB, String cable) {
      links.add(
        NetLink(
          a: a,
          aIf: portA,
          b: b,
          bIf: portB,
          cable: cable,
          exactPorts: true,
        ),
      );
    }

    var index = 1;
    for (var s = 1; s <= switches; s++) {
      final name = 'SW$s';
      planNodes.add(NetNode(name: name, type: 'switch', model: '2960-24TT'));
      connect(
        s == 1 ? 'R1' : 'SW${s - 1}',
        s == 1 ? 'g0/0' : 'g0/2',
        name,
        'g0/1',
        s == 1 ? 'copper' : 'copper-cross',
      );
      layout[name] = Offset(48 + s * 184.0, 85 + next(17).toDouble());
      // Rotate exact access-port use without changing the graph shape, and
      // preserve collision-free positions independently of random offsets.
      final accessOffset = next(24);
      for (var client = 0; client < 22 && index <= hosts; client++, index++) {
        final node = host(index);
        planNodes.add(NetNode(name: node, type: 'pc', model: 'PC-PT'));
        connect(
          name,
          'f0/${1 + (client + accessOffset) % 24}',
          node,
          'f0',
          'copper',
        );
        addresses.add(
          InterfaceAddr(
            node: node,
            iface: 'f0',
            ipCidr: '10.54.${(index + 1) ~/ 256}.${(index + 1) % 256}/23',
          ),
        );
        layout[node] = Offset(
          48 + s * 184.0 + (client % 2) * 71 + next(15),
          150 + (client ~/ 2) * 54.0 + next(15),
        );
      }
    }
    if (planNodes.length != count || index != hosts + 1) {
      throw StateError('Incomplete offline topology fixture');
    }
    final plan = NetworkIntent(
      projectName: 'Synthetic offline profile $count seed $seed',
      nodes: List.unmodifiable(planNodes),
      links: List.unmodifiable(links),
      addressing: List.unmodifiable(addresses),
      layout: Map.unmodifiable(layout),
    );
    return OfflineTopologyFixture._(seed, plan, host(1), host(hosts), layout);
  }

  ReachabilityVerdict trace() => TopologyReasoner.explain(
    plan: plan,
    from: source,
    to: destination,
    target: 'Synthetic plan path',
  );
}

/// Timings are observational, in microseconds. Never a CI wall-clock gate.
final class OfflineProfileTiming {
  final List<int> _sorted;
  OfflineProfileTiming._(List<int> samples) : _sorted = samples..sort();
  factory OfflineProfileTiming.fromSamples(List<int> values) {
    if (values.isEmpty || values.any((value) => value < 0)) {
      throw ArgumentError.value(values, 'values', 'nonempty, nonnegative');
    }
    return OfflineProfileTiming._(List<int>.of(values));
  }
  int get count => _sorted.length;
  int get minUs => _sorted.first;
  double get medianUs => (_sorted[(count - 1) ~/ 2] + _sorted[count ~/ 2]) / 2;
  int get p95Us => _sorted[math.max(0, (count * .95).ceil() - 1)];
  int get maxUs => _sorted.last;

  Map<String, num> toJson() => {
    'samples': count,
    'min_us': minUs,
    'median_us': medianUs,
    'p95_us': p95Us,
    'max_us': maxUs,
  };
}

Map<String, Object> measureOfflineTopology(
  int size, {
  int seed = OfflineTopologyFixture.defaultSeed,
  int samples = 9,
  int warmup = 2,
}) {
  RangeError.checkValueInInterval(samples, 3, 31, 'samples');
  RangeError.checkValueInInterval(warmup, 0, 6, 'warmup');
  final fixture = OfflineTopologyFixture(size, seed: seed);
  final plan = fixture.plan;
  final selected = fixture.positions.keys.toSet();
  final baseline = jsonEncode(plan.toJson());
  final trace = fixture.trace();

  int metric(Object? result) => switch (result) {
    final String data => data.length,
    final List<Object?> data => data.length,
    final Map<Object?, Object?> data => data.length,
    final NetworkIntent intent => intent.nodes.length,
    final ReachabilityVerdict verdict => verdict.hopNodes.length,
    _ => throw StateError('Profile work must produce a checked result'),
  };

  final operations = <String, Object Function()>{
    'fixture_creation': () => OfflineTopologyFixture(size, seed: seed).plan,
    'local_plan_validation': () => ValidatorService.validate(plan),
    'offline_path_reasoning': fixture.trace,
    'topology_position_snap': () =>
        TopologyLayoutTools.snap(fixture.positions, selected),
    'plan_json_round_trip': () => NetworkIntent.fromJson(
      jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>,
    ),
    'local_config_text': () =>
        BuildArtifactService.renderLocal(plan, 'packet-tracer'),
  };
  final timings = <String, Map<String, num>>{};
  final results = <String, int>{};
  for (final entry in operations.entries) {
    final timer = Stopwatch();
    final elapsed = <int>[];
    final expected = metric(entry.value());
    for (var i = 0; i < warmup + samples; i++) {
      timer.reset();
      timer.start();
      final result = entry.value();
      timer.stop();
      if (metric(result) != expected) {
        throw StateError('Nondeterministic work: ${entry.key}');
      }
      if (i >= warmup) elapsed.add(timer.elapsedMicroseconds);
    }
    timings[entry.key] = OfflineProfileTiming._(elapsed).toJson();
    results[entry.key] = expected;
  }
  return {
    'profile_version': 1,
    'fixture': 'wired_lan_v1',
    'seed': seed,
    'devices': plan.nodes.length,
    'links': plan.links.length,
    'address_rows': plan.addressing.length,
    'layout_positions': fixture.positions.length,
    'warmup': warmup,
    'json_bytes': utf8.encode(baseline).length,
    'path_reachable_in_model': trace.reachable == true,
    'measured_results': results,
    'timings': timings,
  };
}
