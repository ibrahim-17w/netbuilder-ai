import 'lab_evidence.dart';

enum DhcpFrame { discover, offer, request, ack, noOffer, renew, release }

enum DhcpOutcome { assigned, renewed, released, wrongScope, exhausted, noLease }

typedef DhcpLease = ({String client, String address, int expires});

class DhcpWalkthrough {
  static const clients = ['PC-A', 'PC-B', 'PC-C'];
  static const leaseDuration = 60;
  final _leases = <String, DhcpLease>{};
  int _time = 0;
  int get time => _time;
  List<DhcpLease> get leases => List.unmodifiable(_leases.values);

  void advance() {
    _time += leaseDuration;
    _leases.removeWhere((_, lease) => lease.expires <= _time);
  }

  void reset() {
    _leases.clear();
    _time = 0;
  }

  ({DhcpOutcome outcome, List<DhcpFrame> frames, String? ip}) request(
    String client, {
    required bool matchingScope,
    required bool oneAddress,
  }) {
    if (!clients.contains(client)) throw ArgumentError.value(client, 'client');
    final existing = _leases[client];
    if (!matchingScope) {
      return (
        outcome: DhcpOutcome.wrongScope,
        frames: existing == null
            ? const [DhcpFrame.discover, DhcpFrame.noOffer]
            : const [DhcpFrame.renew, DhcpFrame.noOffer],
        ip: null,
      );
    }
    if (existing != null) {
      _leases[client] = (
        client: client,
        address: existing.address,
        expires: _time + leaseDuration,
      );
      return (
        outcome: DhcpOutcome.renewed,
        frames: const [DhcpFrame.renew, DhcpFrame.ack],
        ip: existing.address,
      );
    }
    final pool = ['192.0.2.100', if (!oneAddress) '192.0.2.101'];
    final used = _leases.values.map((lease) => lease.address).toSet();
    final ip = pool.where((address) => !used.contains(address)).firstOrNull;
    if (ip == null) {
      return (
        outcome: DhcpOutcome.exhausted,
        frames: const [DhcpFrame.discover, DhcpFrame.noOffer],
        ip: null,
      );
    }
    _leases[client] = (
      client: client,
      address: ip,
      expires: _time + leaseDuration,
    );
    return (
      outcome: DhcpOutcome.assigned,
      frames: const [
        DhcpFrame.discover,
        DhcpFrame.offer,
        DhcpFrame.request,
        DhcpFrame.ack,
      ],
      ip: ip,
    );
  }

  ({DhcpOutcome outcome, List<DhcpFrame> frames, String? ip}) release(
    String client,
  ) {
    final existing = _leases.remove(client);
    return existing == null
        ? (outcome: DhcpOutcome.noLease, frames: const [], ip: null)
        : (
            outcome: DhcpOutcome.released,
            frames: const [DhcpFrame.release],
            ip: existing.address,
          );
  }
}

enum NeighborFrame { solicit, advertise, echoRequest, echoReply }

typedef NeighborRecord = ({String ipv6, String mac});

class NeighborWalkthrough {
  static const source = '2001:db8:1::a';
  static const targets = ['2001:db8:1::b', '2001:db8:1::10c'];
  static const _info = {
    '2001:db8:1::b': (group: 'ff02::1:ff00:b', mac: '02:00:00:00:00:0B'),
    '2001:db8:1::10c': (group: 'ff02::1:ff00:10c', mac: '02:00:00:00:01:0C'),
  };
  final _cache = <String, String>{};
  List<NeighborRecord> get cache =>
      List.unmodifiable(_cache.entries.map((e) => (ipv6: e.key, mac: e.value)));

  ({
    List<NeighborRecord> before,
    List<NeighborRecord> after,
    List<NeighborFrame> frames,
    String group,
  })
  ping(String target) {
    final node = _info[target];
    if (node == null) throw ArgumentError.value(target, 'target');
    final before = cache;
    final cold = !_cache.containsKey(target);
    if (cold) _cache[target] = node.mac;
    return (
      before: before,
      after: cache,
      frames: [
        if (cold) ...[NeighborFrame.solicit, NeighborFrame.advertise],
        NeighborFrame.echoRequest,
        NeighborFrame.echoReply,
      ],
      group: node.group,
    );
  }

  void reset() => _cache.clear();
}

enum LinkFault { unplugged, portDisabled }

enum IpFault { wrongGateway, wrongSubnet }

/// Repeatable (not random-at-runtime): seed fully determines the starter state.
class SeededFaultLab {
  SeededFaultLab(this.seed)
    : linkFault = LinkFault.values[seed % 2],
      ipFault = IpFault.values[(seed ~/ 2) % 2],
      octet = 20 + seed % 200 {
    if (seed < 0 || seed > 999999) throw ArgumentError.value(seed, 'seed');
    plugged = linkFault != LinkFault.unplugged;
    enabled = linkFault != LinkFault.portDisabled;
    gateway = ipFault == IpFault.wrongGateway ? '10.12.$octet.254' : routerIp;
    clientCidr = ipFault == IpFault.wrongSubnet
        ? '10.13.$octet.10/24'
        : '10.12.$octet.10/24';
  }

  final int seed, octet;
  final LinkFault linkFault;
  final IpFault ipFault;
  late bool plugged, enabled;
  late String gateway, clientCidr;
  String get routerIp => '10.12.$octet.1';
  String get destination => '198.51.100.20';

  ({bool link, bool address, bool localPing}) grade() {
    final link = plugged && enabled;
    final client = LabIpv4.tryParse(clientCidr);
    final router = LabIpv4.tryParse('$routerIp/24')!;
    final gatewayAddress = LabIpv4.tryParse(gateway);
    final offset = client == null ? 0 : client.address - router.network;
    final address =
        clientCidr.contains('/') &&
        !gateway.contains('/') &&
        client != null &&
        gatewayAddress?.address == router.address &&
        LabIpv4.sameSubnet(client, router) &&
        offset > 1 &&
        offset < 255;
    // There is only one route in this lesson, via the known adjacent router.
    return (link: link, address: address, localPing: link && address);
  }
}
