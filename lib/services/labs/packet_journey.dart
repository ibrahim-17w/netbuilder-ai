/// A fixed three-host, single-VLAN lesson. This model uses no network I/O.
enum JourneyFrame { arpRequest, arpReply, echoRequest, echoReply }

class JourneyHost {
  const JourneyHost(this.name, this.ip, this.mac, this.port);
  final String name, ip, mac, port;
}

typedef JourneyArpRow = ({String host, String ip, String mac});
typedef JourneyMacRow = ({String mac, String port});

class JourneyState {
  JourneyState(Iterable<JourneyArpRow> arp, Iterable<JourneyMacRow> mac)
    : arp = List.unmodifiable(arp),
      mac = List.unmodifiable(mac);
  final List<JourneyArpRow> arp;
  final List<JourneyMacRow> mac;
}

class JourneyStep {
  const JourneyStep(
    this.frame,
    this.from,
    this.to,
    this.deliveredTo,
    this.state,
  );
  final JourneyFrame frame;
  final JourneyHost from, to;
  final List<JourneyHost> deliveredTo;
  final JourneyState state;
  bool get broadcast => frame == JourneyFrame.arpRequest;
}

class JourneyRun {
  const JourneyRun(this.before, this.steps);
  final JourneyState before;
  final List<JourneyStep> steps;
  JourneyState get after => steps.last.state;
}

class PacketJourney {
  static const hosts = [
    JourneyHost('PC-A', '192.0.2.10', '02:00:00:00:00:0A', 'Fa0/1'),
    JourneyHost('PC-B', '192.0.2.20', '02:00:00:00:00:0B', 'Fa0/2'),
    JourneyHost('PC-C', '192.0.2.30', '02:00:00:00:00:0C', 'Fa0/3'),
  ];

  final _arp = <JourneyHost, Map<String, String>>{};
  final _mac = <String, String>{};

  JourneyState get state => JourneyState([
    for (final host in hosts)
      for (final row in (_arp[host] ?? const <String, String>{}).entries)
        (host: host.name, ip: row.key, mac: row.value),
  ], _mac.entries.map((e) => (mac: e.key, port: e.value)));

  void reset() {
    _arp.clear();
    _mac.clear();
  }

  JourneyRun ping(JourneyHost source, JourneyHost destination) {
    if (!hosts.contains(source) ||
        !hosts.contains(destination) ||
        source == destination) {
      throw ArgumentError('Use two different hosts from this lab.');
    }
    final before = state;
    final steps = <JourneyStep>[];

    void learn(JourneyHost receiver, JourneyHost sender) {
      (_arp[receiver] ??= {})[sender.ip] = sender.mac;
    }

    void send(JourneyFrame frame, JourneyHost from, JourneyHost to) {
      _mac[from.mac] = from.port;
      final broadcast = frame == JourneyFrame.arpRequest;
      // A switch learns the source MAC from the arrival port. It floods a
      // broadcast or unknown unicast to the other ports of this one VLAN.
      final outgoing = broadcast ? null : _mac[to.mac];
      final deliveredTo = hosts
          .where((h) => h != from && (outgoing == null || h.port == outgoing))
          .toList(growable: false);
      if (frame == JourneyFrame.arpRequest || frame == JourneyFrame.arpReply) {
        if (deliveredTo.contains(to)) learn(to, from);
      }
      steps.add(
        JourneyStep(frame, from, to, List.unmodifiable(deliveredTo), state),
      );
    }

    if (_arp[source]?[destination.ip] != destination.mac) {
      send(JourneyFrame.arpRequest, source, destination);
      send(JourneyFrame.arpReply, destination, source);
    }
    send(JourneyFrame.echoRequest, source, destination);
    send(JourneyFrame.echoReply, destination, source);
    return JourneyRun(before, List.unmodifiable(steps));
  }
}
