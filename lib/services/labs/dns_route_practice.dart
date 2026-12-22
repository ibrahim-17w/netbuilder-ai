/// These exercises are fixed local examples. They never look up a real host,
/// run a command, or alter a saved network.
enum TeachingDnsName {
  studio('studio.example'),
  missing('missing.example');

  final String label;
  const TeachingDnsName(this.label);
}

enum TeachingDnsStatus { answer, notFound, resolverUnavailable }

typedef TeachingDnsResult = ({
  TeachingDnsStatus status,
  String? address,
  bool fromCache,
  int? remaining,
});

class TeachingDnsCache {
  static const answerTtl = 30;
  static const negativeTtl = 20;
  static const originalAddress = '192.0.2.10';
  static const newAddress = '192.0.2.20';

  int _now = 0;
  bool resolverOnline = true;
  String studioAddress = originalAddress;
  final _cache = <TeachingDnsName, ({String? address, int expires})>{};

  int get now => _now;
  void advance() => _now += 10;
  void updateRecord() => studioAddress = newAddress;

  TeachingDnsResult query(TeachingDnsName name) {
    final stored = _cache[name];
    if (stored != null && stored.expires > now) {
      return (
        status: stored.address == null
            ? TeachingDnsStatus.notFound
            : TeachingDnsStatus.answer,
        address: stored.address,
        fromCache: true,
        remaining: stored.expires - now,
      );
    }
    _cache.remove(name);
    if (!resolverOnline) {
      return (
        status: TeachingDnsStatus.resolverUnavailable,
        address: null,
        fromCache: false,
        remaining: null,
      );
    }
    final address = name == TeachingDnsName.studio ? studioAddress : null;
    final ttl = address == null ? negativeTtl : answerTtl;
    _cache[name] = (address: address, expires: now + ttl);
    return (
      status: address == null
          ? TeachingDnsStatus.notFound
          : TeachingDnsStatus.answer,
      address: address,
      fromCache: false,
      remaining: ttl,
    );
  }
}

class TeachingRoute {
  final String id;
  final int network;
  final int prefix;
  final String label;
  final String nextHop;
  const TeachingRoute(
    this.id,
    this.network,
    this.prefix,
    this.label,
    this.nextHop,
  );

  bool matches(int target) {
    if (prefix == 0) return true;
    final size = 1 << (32 - prefix);
    return (target ~/ size) == (network ~/ size);
  }
}

enum TeachingRouteTarget {
  specific('10.40.8.14', 0x0A28080E),
  broader('10.40.9.14', 0x0A28090E),
  outside('203.0.113.41', 0xCB007129);

  final String label;
  final int address;
  const TeachingRouteTarget(this.label, this.address);
}

class TeachingRouteWorksheet {
  static const rows = [
    TeachingRoute('default', 0, 0, '0.0.0.0/0', '192.0.2.1'),
    TeachingRoute('broad', 0x0A280000, 16, '10.40.0.0/16', '192.0.2.2'),
    TeachingRoute('specific', 0x0A280800, 24, '10.40.8.0/24', '192.0.2.3'),
  ];
  static const tie = TeachingRoute(
    'same',
    0x0A280800,
    24,
    '10.40.8.0/24',
    '192.0.2.4',
  );
  static const undecidable = 'tie';

  static List<TeachingRoute> options(bool includeTie) => [
    ...rows,
    if (includeTie) tie,
  ];

  static List<TeachingRoute> winners(
    TeachingRouteTarget target,
    bool includeTie,
  ) {
    final matched = options(includeTie).where((r) => r.matches(target.address));
    final longest = matched.fold<int>(
      0,
      (best, r) => r.prefix > best ? r.prefix : best,
    );
    return matched.where((r) => r.prefix == longest).toList(growable: false);
  }
}
