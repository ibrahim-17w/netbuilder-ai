import 'dart:math' as math;
import 'dart:ui';
import 'dart:convert';
import '../models/network_intent.dart';
import '../models/typed_plan_config.dart';
import 'network_tools.dart';
import 'device_cli_simulator.dart';
import 'dhcp_pool_plan.dart';
import 'packet_tracer/catalog.dart';

typedef SignalEstimate = ({String ap, double dbm, int load});

typedef Partition = ({Offset a, Offset b, double loss});

typedef RadioReading = ({String ap, Offset position, double dbm});
typedef RadioLink = ({double dbm, double sinr, double margin});

class RadioEnvironment {
  // Primary 20 MHz channels, grouped into bonded blocks by band.
  static const channels = <int>[
    2412,
    2437,
    2462,
    5180,
    5200,
    5220,
    5240,
    5955,
    5975,
    5995,
    6015,
  ];
  final radios = <String, ({int mhz, double power, double utilization})>{};
  final readings = <RadioReading>[];
  final widths = <String, int>{},
      bands = <String, int>{},
      limits = <String, int>{};
  double reflection = 0, roamMargin = 5;
  int width(String name) =>
      (radios[name]?.mhz ?? 0) < 3000 ? 20 : widths[name] ?? 20;
  int limit(String name) => limits[name] ?? capacity;
  int bandOf(String name) {
    final f = radios[name]?.mhz ?? frequency * 1000;
    return f < 3000
        ? 2
        : f < 5900
        ? 5
        : 6;
  }

  double overlap(int a, int wa, int b, int wb) {
    double center(int f, int w) {
      if (w == 20) return f.toDouble();
      final base = f < 5900 ? 5180 : 5955;
      return base + ((f - base) ~/ w) * w + (w - 20) / 2;
    }

    final x = center(a, wa), y = center(b, wb);
    final shared =
        math.min(x + wa / 2, y + wb / 2) - math.max(x - wa / 2, y - wb / 2);
    return (shared / wb).clamp(0.0, 1.0).toDouble();
  }

  // One reflected path per finite wall using the image-source method.
  // Add powers incoherently for an averaged, wideband prediction.
  double reflectedLevel(Offset a, Offset b) {
    final direct = level(a, b);
    if (reflection <= 0 || partitions.isEmpty) return direct;
    var mw = math.pow(10, direct / 10).toDouble();
    double dot(Offset u, Offset v) => u.dx * v.dx + u.dy * v.dy;
    for (final wall in partitions) {
      final edge = wall.b - wall.a;
      if (edge.distanceSquared < .001) continue;
      final normal = Offset(-edge.dy, edge.dx) / edge.distance;
      final da = dot(a - wall.a, normal), db = dot(b - wall.a, normal);
      if (da * db <= 0) continue;
      final image = a - normal * (2 * da);
      final hit = image + (b - image) * (da / (da + db));
      final along = dot(hit - wall.a, edge) / edge.distanceSquared;
      if (along < 0 || along > 1) continue;
      final distance = (image - b).distance;
      final bounce = level(
        a,
        b,
        skip: wall,
        reflectedAt: hit,
        pathLength: distance,
      );
      mw +=
          math.pow(10, bounce / 10) *
          reflection *
          (1 - math.pow(10, -wall.loss / 10));
    }
    return 10 * math.log(mw) / math.ln10;
  }

  // Pick a non-overlapping centre frequency in the current band. Prefer
  // reusing channels on distant APs or on the other side of a partition.
  void distributeChannels(Map<String, Offset> sources) {
    final ordered = sources.keys.toList()..sort();
    final placed = <String>[];
    int band(double mhz) => mhz < 3000
        ? 2
        : mhz < 5900
        ? 5
        : 6;
    for (final name in ordered) {
      final current = radios[name];
      final group = band(current?.mhz.toDouble() ?? frequency * 1000);
      final options = channels.where((f) => band(f.toDouble()) == group);
      double cost(int f) {
        var sum = 0.0;
        for (final other in placed) {
          final r = radios[other]!;
          final fraction = overlap(
            f,
            group == 2 ? 20 : widths[name] ?? 20,
            r.mhz,
            width(other),
          );
          if (fraction == 0) continue;
          final dbm = level(sources[other]!, sources[name]!) + r.power - power;
          sum += fraction * r.utilization * math.pow(10, dbm / 10);
        }
        return sum;
      }

      final selected = options.reduce((a, b) => cost(b) < cost(a) ? b : a);
      radios[name] = (
        mhz: selected,
        power: current?.power ?? power,
        utilization: current?.utilization ?? .1,
      );
      placed.add(name);
    }
  }

  double Function(Offset) _predictor(String ap, Offset source) {
    final radio = radios[ap];
    double base(Offset point) =>
        reflectedLevel(source, point) +
        (radio == null
            ? 0
            : radio.power -
                  power -
                  20 * math.log(radio.mhz / (1000 * frequency)) / math.ln10);
    final samples = [
      for (final r in readings)
        if (r.ap == ap)
          (
            position: r.position,
            dbm: r.dbm,
            residual: r.dbm - base(r.position),
          ),
    ];
    return (target) {
      final raw = base(target);
      double weight = 0, bias = 0;
      for (final row in samples) {
        final d = (row.position - target).distance / scale;
        if (d < .001) return row.dbm;
        final w = 1 / (d * d);
        bias += row.residual * w;
        weight += w;
      }
      return raw + bias / (weight + .0025);
    };
  }

  Map<String, RadioLink> sample(Map<String, Offset> sources, Offset target) =>
      sampler(sources)(target);
  Map<String, RadioLink> Function(Offset) sampler(Map<String, Offset> sources) {
    final predictors = {
      for (final e in sources.entries) e.key: _predictor(e.key, e.value),
    };
    return (target) {
      final levels = {
        for (final e in predictors.entries) e.key: e.value(target),
      };
      final interference = <(int, int), double>{};
      for (final e in levels.entries) {
        final radio = radios[e.key];
        if (radio == null || radio.utilization <= 0) continue;
        interference.update(
          (radio.mhz, width(e.key)),
          (v) => v + math.pow(10, e.value / 10) * radio.utilization,
          ifAbsent: () => math.pow(10, e.value / 10) * radio.utilization,
        );
      }
      final links = <String, RadioLink>{};
      for (final e in levels.entries) {
        final r = radios[e.key];
        final w = width(e.key);
        double other = 0;
        if (r != null) {
          for (final block in interference.entries) {
            other +=
                block.value * overlap(r.mhz, w, block.key.$1, block.key.$2);
          }
          other = math.max(
            0.0,
            other - math.pow(10, e.value / 10) * r.utilization,
          );
        }
        final sinr =
            e.value -
            10 *
                math.log(math.pow(10, noise / 10) * (w / 20) + other) /
                math.ln10;
        links[e.key] = (
          dbm: e.value,
          sinr: sinr,
          margin: math.min(e.value - threshold, sinr - 15),
        );
      }
      return links;
    };
  }

  void record(String ap, Offset point, double dbm) {
    if (!point.isFinite || !dbm.isFinite || dbm < -120 || dbm > 0) {
      throw const FormatException('Invalid RSSI');
    }
    readings.removeWhere((s) => s.ap == ap && s.position == point);
    readings.add((ap: ap, position: point, dbm: dbm));
  }

  double scale = 10,
      frequency = 2.4,
      power = 15,
      exponent = 3.2,
      noise = -95,
      gain = 0,
      threshold = -80;
  int walls = 0, capacity = 25;
  final partitions = <Partition>[];
  RadioEnvironment();
  static RadioEnvironment load(NetworkIntent plan) {
    final note = plan.notes.where((n) => n.startsWith('rf-plan:')).lastOrNull;
    if (note == null) return RadioEnvironment();
    try {
      final data = jsonDecode(note.substring(8)) as Map;
      double get(String k, num min, num max) =>
          (data[k] as num).clamp(min, max).toDouble();
      final env = RadioEnvironment()
        ..scale = get('scale', 1, 50)
        ..frequency = get('frequency', 2.4, 6)
        ..power = get('power', 0, 30)
        ..gain = get('gain', -10, 15)
        ..threshold = get('threshold', -95, -55)
        ..exponent = get('exponent', 2, 5)
        ..noise = get('noise', -110, -60)
        ..walls = get('walls', 0, 8).round()
        ..capacity = get('capacity', 1, 100).round();
      env.reflection = ((data['reflection'] as num?) ?? 0)
          .clamp(0, 1)
          .toDouble();
      env.roamMargin = ((data['roam'] as num?) ?? 5).clamp(0, 15).toDouble();
      for (final node in plan.nodes) {
        final name = node.name;
        for (final (field, target, valid) in [
          ('widths', env.widths, const [20, 40, 80]),
          ('bands', env.bands, const [2, 5, 6]),
        ]) {
          final map = data[field];
          if (map is Map && map[name] is int && valid.contains(map[name]))
            target[name] = map[name] as int;
        }
        final saved = data['limits'];
        if (saved is Map && saved[name] is int)
          env.limits[name] = (saved[name] as int).clamp(1, 100).toInt();
      }
      final names = plan.nodes.where(RadioPlan.ap).map((n) => n.name).toSet();
      for (final row in (data['radios'] as List? ?? const [])) {
        if (row is List &&
            row.length == 4 &&
            names.contains(row[0]) &&
            channels.contains(row[1]) &&
            row[2] is num &&
            row[3] is num) {
          env.radios[row[0] as String] = (
            mhz: (row[1] as num).toInt(),
            power: (row[2] as num).clamp(0, 30).toDouble(),
            utilization: (row[3] as num).clamp(0, 1).toDouble(),
          );
        }
      }
      for (final row in (data['samples'] as List? ?? const [])) {
        if (row is List &&
            row.length == 4 &&
            names.contains(row[0]) &&
            row.skip(1).every((e) => e is num && e.isFinite) &&
            row[3] >= -120 &&
            row[3] <= 0) {
          env.record(
            row[0],
            Offset(row[1].toDouble(), row[2].toDouble()),
            row[3].toDouble(),
          );
        }
      }
      for (final row in (data['segments'] as List).take(100)) {
        final v = (row as List).cast<num>().map((e) => e.toDouble()).toList();
        if (v.length == 5 && v.every((x) => x.isFinite)) {
          env.partitions.add((
            a: Offset(v[0], v[1]),
            b: Offset(v[2], v[3]),
            loss: v[4].clamp(0, 60),
          ));
        }
      }
      return env;
    } catch (_) {
      return RadioEnvironment();
    }
  }

  NetworkIntent save(NetworkIntent plan) => plan.copyWith(
    notes: [
      ...plan.notes.where((n) => !n.startsWith('rf-plan:')),
      'rf-plan:${jsonEncode({
        'scale': scale,
        'frequency': frequency,
        'power': power,
        'gain': gain,
        'threshold': threshold,
        'noise': noise,
        'exponent': exponent,
        'walls': walls,
        'capacity': capacity,
        'widths': widths,
        'limits': limits,
        'bands': bands,
        'reflection': reflection,
        'roam': roamMargin,
        'radios': [
          for (final e in radios.entries) [e.key, e.value.mhz, e.value.power, e.value.utilization],
        ],
        'samples': [
          for (final s in readings) [s.ap, s.position.dx, s.position.dy, s.dbm],
        ],
        'segments': [
          for (final p in partitions) [p.a.dx, p.a.dy, p.b.dx, p.b.dy, p.loss],
        ],
      })}',
    ],
  );
  double get minimum => math.max(threshold, noise + 15);
  double level(
    Offset a,
    Offset b, {
    Partition? skip,
    Offset? reflectedAt,
    double? pathLength,
  }) {
    final meters = math.max(1.0, (pathLength ?? (a - b).distance) / scale);
    var db =
        power +
        gain -
        32.45 -
        20 * math.log(frequency) / math.ln10 -
        10 * exponent * math.log(meters) / math.ln10 -
        6 * walls;
    double cross(Offset x, Offset y) => x.dx * y.dy - x.dy * y.dx;
    void segment(Offset from, Offset to) {
      for (final wall in partitions) {
        if (wall == skip) continue;
        final d = to - from, w = wall.b - wall.a, q = wall.a - from;
        final denom = cross(d, w);
        if (denom.abs() < 1e-9) continue;
        final t = cross(q, w) / denom, u = cross(q, d) / denom;
        if (t > 0 && t < 1 && u >= 0 && u <= 1) db -= wall.loss;
      }
    }

    segment(a, reflectedAt ?? b);
    if (reflectedAt != null) segment(reflectedAt, b);
    return db;
  }
}

abstract final class RadioPlan {
  static bool ap(NetNode n) =>
      const {'wireless', 'accesspoint', 'wireless-router'}.contains(n.type);
  static bool client(NetNode n) => const {
    'pc',
    'laptop',
    'printer',
    'tablet',
    'phone',
    'smartphone',
  }.contains(n.type);
  static NetworkIntent assign(
    NetworkIntent p,
    String device,
    String ssid,
    String security,
    int? vlan, {
    bool append = false,
  }) {
    final node = p.nodes.singleWhere((n) => n.name == device);
    if (!ap(node) && !client(node) ||
        ssid.trim().isEmpty ||
        utf8.encode(ssid).length > 32 ||
        RegExp(r'[\x00-\x1f]').hasMatch(ssid) ||
        !['open', 'wpa2', 'wpa3', 'wpa2-eap'].contains(security) ||
        vlan != null && !p.vlans.contains(vlan)) {
      throw const FormatException('Check SSID, security and VLAN.');
    }
    if (node.serviceRules['wireless'] != null) {
      throw const FormatException(
        'A saved wireless rule already overrides this device. Edit the source rule first.',
      );
    }
    final old = p.wirelessProfiles.where((r) => r.device == device);
    if (old.any((r) => r.psk != null && (!append || r.ssid == ssid))) {
      throw const FormatException(
        'Existing credentials must be managed in the original profile.',
      );
    }
    return p.copyWith(
      wirelessProfiles: [
        for (final r in p.wirelessProfiles)
          if (r.device != device || append && r.ssid != ssid) r,
        WirelessProfileConfig(
          device: device,
          ssid: ssid,
          broadcast:
              old.where((r) => r.ssid == ssid).firstOrNull?.broadcast ?? true,
          security: security,
          vlan: vlan,
        ),
      ],
    );
  }

  static double signal(double meters, int walls) =>
      (RadioEnvironment()
            ..walls = walls
            ..scale = 1)
          .level(Offset.zero, Offset(meters, 0));
  static List<String> report(
    NetworkIntent plan,
    Map<String, Offset> positions, {
    bool arabic = false,
    String? clientName,
  }) {
    final env = RadioEnvironment.load(plan);
    final assigned = estimate(plan, positions, environment: env);
    final sources = {
      for (final n in plan.nodes)
        if (ap(n) && positions.containsKey(n.name)) n.name: positions[n.name]!,
    };
    final sample = env.sampler(sources);
    final lines = <String>[
      arabic
          ? 'تقدير لاسلكي محلي دون قياس مباشر'
          : 'Modeled wireless links · no live measurements',
    ];
    for (final entry in assigned.entries) {
      if (clientName != null && entry.key != clientName) continue;
      final position = positions[entry.key];
      final link = entry.value;
      if (position == null) {
        lines.add(
          '${entry.key} · ${arabic ? "الموقع غير محدد" : "missing position"}',
        );
        continue;
      }
      final levels = sample(position);
      if (link == null) {
        final full = candidates(plan, env, entry.key, levels).isNotEmpty;
        final why = full
            ? (arabic
                  ? 'بلغت النقاط المتوافقة حد السعة'
                  : 'compatible APs at capacity')
            : (arabic
                  ? 'لا توجد إشارة متوافقة كافية'
                  : 'no compatible signal above threshold');
        lines.add('${entry.key} · $why');
        continue;
      }
      final r = env.radios[link.ap];
      final mhz = r?.mhz ?? (env.frequency * 1000).round();
      final margin = levels[link.ap]!.sinr;
      lines.add(
        '${entry.key} → ${link.ap} · $mhz MHz / ${env.width(link.ap)} MHz · ${link.dbm.round()} dBm · SINR ${margin.toStringAsFixed(1)} dB · ${link.load}/${env.limit(link.ap)}',
      );
    }
    if (lines.length == 1)
      lines.add(
        arabic
            ? 'لم يُضبط ملف لاسلكي لعميل.'
            : 'No matching wireless client profile.',
      );
    return lines;
  }

  static Map<String, SignalEstimate?> estimate(
    NetworkIntent p,
    Map<String, Offset> pos, {
    double? unitsPerMeter,
    int? walls,
    RadioEnvironment? environment,
  }) {
    final env = environment ?? RadioEnvironment.load(p);
    if (unitsPerMeter != null) env.scale = unitsPerMeter;
    if (walls != null) env.walls = walls;
    final aps = p.nodes
        .where((n) => ap(n) && pos.containsKey(n.name))
        .map((n) => n.name)
        .toSet();
    final sample = env.sampler({for (final ap in aps) ap: pos[ap]!});
    final choices = <String, List<String>>{};
    final metrics = <String, Map<String, RadioLink>>{};
    for (final n in p.nodes.where(client)) {
      if (!p.wirelessProfiles.any((r) => r.device == n.name)) continue;
      final links = pos[n.name] == null
          ? <String, RadioLink>{}
          : sample(pos[n.name]!);
      metrics[n.name] = links;
      choices[n.name] = candidates(p, env, n.name, links);
    }
    final assignments = <String, String>{};
    final members = {for (final ap in aps) ap: <String>{}};
    // Prefer the strongest free link. If every compatible AP is full, try
    // moving a flexible client before declaring the new client unserved.
    bool place(String name, Set<String> visited) {
      void assign(String ap) {
        members[assignments[name]]?.remove(name);
        assignments[name] = ap;
        members[ap]!.add(name);
      }

      for (final ap in choices[name]!) {
        if (!visited.contains(ap) && members[ap]!.length < env.limit(ap)) {
          assign(ap);
          return true;
        }
      }
      for (final ap in choices[name]!) {
        if (!visited.add(ap)) continue;
        for (final peer in members[ap]!.toList()) {
          if (place(peer, visited)) {
            assign(ap);
            return true;
          }
        }
      }
      return false;
    }

    final order = choices.keys.toList()
      ..sort((a, b) {
        final delta = choices[a]!.length.compareTo(choices[b]!.length);
        return delta != 0 ? delta : a.compareTo(b);
      });
    for (final name in order) {
      place(name, {});
    }
    return {
      for (final name in choices.keys)
        name: assignments[name] == null
            ? null
            : (
                ap: assignments[name]!,
                dbm: metrics[name]![assignments[name]]!.dbm,
                load: members[assignments[name]]!.length,
              ),
    };
  }

  static List<String> candidates(
    NetworkIntent p,
    RadioEnvironment env,
    String name,
    Map<String, RadioLink> links,
  ) {
    final profiles = p.wirelessProfiles.where((r) => r.device == name).toList();
    final band = env.bands[name];
    final options = <String>{
      for (final ap in p.wirelessProfiles)
        if (links.containsKey(ap.device) &&
            links[ap.device]!.margin >= 0 &&
            (band == null || env.bandOf(ap.device) == band) &&
            profiles.any(
              (r) =>
                  r.ssid == ap.ssid &&
                  r.security == ap.security &&
                  r.vlan == ap.vlan &&
                  (r.psk == null || ap.psk == null || r.psk == ap.psk),
            ))
          ap.device,
    }.toList();
    options.sort((a, b) {
      final d = links[b]!.margin.compareTo(links[a]!.margin);
      return d != 0 ? d : a.compareTo(b);
    });
    return options;
  }

  static List<({Offset point, String? ap, double? dbm})> walk(
    NetworkIntent plan,
    RadioEnvironment env,
    Map<String, Offset> sources,
    String client,
    Offset from,
    Offset to,
    Map<String, SignalEstimate?> assigned,
  ) {
    final sample = env.sampler(sources);
    final loads = <String, int>{};
    for (final e in assigned.entries) {
      if (e.key != client && e.value != null)
        loads.update(e.value!.ap, (n) => n + 1, ifAbsent: () => 1);
    }
    var current = assigned[client]?.ap;
    return List.generate(41, (i) {
      final point = Offset.lerp(from, to, i / 40)!;
      final links = sample(point);
      final eligible = candidates(
        plan,
        env,
        client,
        links,
      ).where((ap) => (loads[ap] ?? 0) < env.limit(ap)).toList();
      final best = eligible.firstOrNull;
      if (!eligible.contains(current) ||
          best != null &&
              links[best]!.margin > links[current]!.margin + env.roamMargin)
        current = best;
      return (point: point, ap: current, dbm: links[current]?.dbm);
    });
  }
}

abstract final class ServiceEdits {
  static NetworkIntent http(NetworkIntent plan, String server) {
    final node = plan.nodes.singleWhere(
      (n) => n.name == server && n.type == 'server',
    );
    final old = node.serviceRules['http'];
    if (old != null && old is! Map) {
      throw const FormatException('Unknown HTTP configuration.');
    }
    final updated = NetNode.fromJson(
      node.toJson()
        ..['services'] = {...node.services, 'http'}.toList()
        ..['serviceRules'] = {
          ...node.serviceRules,
          'http': {if (old is Map) ...old, 'on': true},
        },
    );
    return plan.copyWith(
      nodes: [for (final n in plan.nodes) n == node ? updated : n],
    );
  }

  static NetworkIntent dhcp(NetworkIntent plan, String host, String server) {
    final client = plan.nodes.singleWhere((n) => n.name == host);
    final provider = plan.nodes.singleWhere((n) => n.name == server);
    if (!{'laptop', 'pc'}.contains(client.type) ||
        !{'router', 'server'}.contains(provider.type)) {
      throw const FormatException('Select a PC or laptop and a DHCP provider.');
    }
    final current = client.serviceRules['addressing'];
    if (current != null && current is! Map) {
      throw const FormatException('Unknown addressing mode.');
    }
    final next = NetNode.fromJson(
      client.toJson()
        ..['serviceRules'] = {
          ...client.serviceRules,
          'addressing': {if (current is Map) ...current, 'mode': 'dhcp'},
        },
    );
    var router = provider;
    if (!provider.services.contains('dhcp')) {
      final old = provider.serviceRules['dhcp'];
      final addr = plan.addressing.where((a) => a.node == host).toList();
      if (provider.type != 'router' || old != null || addr.length != 1) {
        throw const FormatException('Configure one explicit DHCP scope first.');
      }
      final subnet = NetworkTools.subnet(addr.single.ipCidr);
      if (subnet == null ||
          !DhcpPoolPlan.routerPools(plan, server).any(
            (p) =>
                p.network == subnet.network && p.prefixLength == subnet.prefix,
          )) {
        throw const FormatException('No matching router LAN.');
      }
      router = NetNode.fromJson(
        provider.toJson()
          ..['services'] = {...provider.services, 'dhcp'}.toList()
          ..['serviceRules'] = {
            ...provider.serviceRules,
            'dhcp': {
              'mode': 'server',
              'scopeNetworks': [subnet.network],
            },
          },
      );
    }
    final candidate = plan.copyWith(
      nodes: [
        for (final n in plan.nodes)
          n == client
              ? next
              : n == provider
              ? router
              : n,
      ],
    );
    DeviceCliSession(
      intent: candidate,
      deviceName: host,
    ).handle('ipconfig /renew');
    if (DeviceCliSession.offlineLeaseEvidence(candidate, host)?.server !=
        server) {
      throw const FormatException(
        'Could not verify a unique simulated lease from the selected provider.',
      );
    }
    return candidate;
  }

  static NetworkIntent dns(
    NetworkIntent plan,
    String server,
    String host,
    String ipv4,
  ) {
    final name = host.trim().toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (name.length > 253 ||
        name
            .split('.')
            .any(
              (part) => !RegExp(
                r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
              ).hasMatch(part),
            ) ||
        NetworkTools.ipToInt(ipv4) == null ||
        !plan.addressing.any((a) => a.ipCidr.split('/').first == ipv4)) {
      throw const FormatException(
        'Enter a valid hostname and a destination IPv4 address from the design.',
      );
    }
    final node = plan.nodes.singleWhere((n) => n.name == server);
    if (node.type != 'server') {
      throw const FormatException('Select a DNS server.');
    }
    final old = node.serviceRules['dns'];
    if (old != null && old is! Map) {
      throw const FormatException('Unknown DNS record format.');
    }
    final settings = <String, dynamic>{
      if (old is Map) ...Map<String, dynamic>.from(old),
    };
    final records = settings['records'] ?? [];
    if (records is! List || records.any((r) => r is! Map)) {
      throw const FormatException('Unknown DNS record format.');
    }
    bool match(dynamic row) =>
        '${row['name']}'.toLowerCase().replaceFirst(RegExp(r'\.$'), '') == name;
    final matches = records.where(match).toList();
    if (matches.length > 1 ||
        matches.any(
          (r) => !['a', '1'].contains('${r['type'] ?? 'A'}'.toLowerCase()),
        )) {
      throw const FormatException('Resolve the conflicting records first.');
    }
    final updated = NetNode.fromJson(
      node.toJson()
        ..['services'] = {...node.services, 'dns'}.toList()
        ..['serviceRules'] = {
          ...node.serviceRules,
          'dns': {
            ...settings,
            'on': true,
            'records': [
              for (final row in records)
                if (!match(row)) row,
              {
                if (matches.isNotEmpty) ...matches.first,
                'name': name,
                'address': ipv4,
              },
            ],
          },
        },
    );
    return plan.copyWith(
      nodes: [for (final n in plan.nodes) n == node ? updated : n],
    );
  }
}

abstract final class ServicePolicy {
  static const services = {
    'IP': ('ip', null),
    'Ping': ('icmp', null),
    'HTTP': ('tcp', '80'),
    'HTTPS': ('tcp', '443'),
    'DNS UDP': ('udp', '53'),
    'DNS TCP': ('tcp', '53'),
    'SSH': ('tcp', '22'),
  };
  static List<InterfaceAddr> gateways(NetworkIntent p) => p.addressing
      .where(
        (a) =>
            p.nodes.any((n) => n.type == 'router' && n.name == a.node) &&
            NetworkTools.subnet(a.ipCidr) != null &&
            (!a.iface.contains('.') ||
                p.security.interVlanRouting &&
                    p.vlans.contains(int.tryParse(a.iface.split('.').last))),
      )
      .toList();
  static String scope(InterfaceAddr a) {
    final subnet = NetworkTools.subnet(a.ipCidr)!;
    return '${subnet.network} ${NetworkTools.intToIp(subnet.totalAddresses - 1)}';
  }

  static String name(InterfaceAddr a) =>
      'NB_${a.ipCidr.split('/').first.replaceAll('.', '_')}';
  static AccessListConfig? acl(NetworkIntent p, InterfaceAddr a) => p
      .accessLists
      .where((l) => l.name == name(a) && l.device == a.node)
      .firstOrNull;
  static String? decision(
    NetworkIntent p,
    InterfaceAddr a,
    InterfaceAddr b,
    String service,
  ) {
    final (proto, port) = services[service]!;
    return acl(p, a)?.rules
        .where(
          (r) =>
              r.source == scope(a) &&
              r.destination == scope(b) &&
              r.protocol == proto &&
              r.eqPort == port,
        )
        .firstOrNull
        ?.action;
  }

  static NetworkIntent set(
    NetworkIntent p,
    InterfaceAddr a,
    InterfaceAddr b,
    String service,
    String? action,
  ) {
    if (!services.containsKey(service) ||
        !{null, 'permit', 'deny'}.contains(action) ||
        scope(a) == scope(b)) {
      throw const FormatException('Choose different networks.');
    }
    final port =
        p.interfaceConfigFor(a.node, a.iface) ??
        InterfaceConfig(device: a.node, iface: a.iface);
    final current = acl(p, a);
    final marker = 'policy:${a.node}:${a.iface}:${name(a)}';
    if (p.interfaces.any(
          (i) =>
              i.device == a.node &&
              ptPortName(i.iface) != ptPortName(a.iface) &&
              (i.aclIn == name(a) || i.aclOut == name(a)),
        ) ||
        current != null &&
            (current.rules.isEmpty ||
                current.rules.last.action != 'permit' ||
                current.rules.last.destination != 'any' ||
                current.rules.last.source != 'any' ||
                current.rules.last.protocol != 'ip') ||
        (port.aclIn != null && port.aclIn != name(a)) ||
        (current != null &&
            (!p.notes.contains(marker) || port.aclIn != name(a))) ||
        p.security.extendedAcl ||
        port.aclIn != null && current == null) {
      throw const FormatException(
        'Existing ACL protected. Review the interface configuration.',
      );
    }
    final (proto, eq) = services[service]!;
    final rules = [
      if (current != null)
        ...current.rules
            .take(current.rules.length - 1)
            .where(
              (r) =>
                  !(r.source == scope(a) &&
                      r.destination == scope(b) &&
                      r.protocol == proto &&
                      r.eqPort == eq),
            ),
      if (action != null)
        AclRule(
          action: action,
          source: scope(a),
          destination: scope(b),
          protocol: proto,
          eqPort: eq,
        ),
    ];
    rules.sort(
      (x, y) =>
          (x.protocol == 'ip' ? 1 : 0).compareTo(y.protocol == 'ip' ? 1 : 0),
    );
    final updated = InterfaceConfig.fromJson(
      port.toJson()..['aclIn'] = rules.isEmpty ? null : name(a),
    );
    return p.copyWith(
      interfaces: [
        for (final i in p.interfaces)
          if (i.device != a.node || ptPortName(i.iface) != ptPortName(a.iface))
            i,
        updated,
      ],
      notes: [
        for (final n in p.notes)
          if (n != marker) n,
        if (rules.isNotEmpty) marker,
      ],
      accessLists: [
        for (final l in p.accessLists)
          if (l != current) l,
        if (rules.isNotEmpty)
          AccessListConfig(
            device: a.node,
            name: name(a),
            extended: true,
            rules: [
              ...rules,
              const AclRule(
                action: 'permit',
                protocol: 'ip',
                source: 'any',
                destination: 'any',
              ),
            ],
          ),
      ],
    );
  }
}
