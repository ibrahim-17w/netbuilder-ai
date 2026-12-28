import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/adapters/packet_tracer_adapter.dart';

void main() {
  NetworkIntent plan(String brief) =>
      NetworkIntent.parseSimple('design-check', brief);
  Iterable<String> pcs(NetworkIntent n) =>
      n.addressing.where((a) => a.node.startsWith('PC')).map((a) => a.ipCidr);
  test('a requested /29 fits five PCs and a gateway without spilling', () {
    final n = plan('Build 1 router, 1 switch and 5 PCs on LAN 192.168.8.0/29.');
    expect(pcs(n).toSet(), {
      for (final i in [2, 3, 4, 5, 6]) '192.168.8.$i/29',
    });
    final cfg = PacketTracerAdapter.endpointIpConfig(n, 'PC1');
    expect(cfg['mask'], '255.255.255.248');
    expect(cfg['gw'], '192.168.8.1');
  });
  test(
    'a thousand endpoints get valid unique addresses without a count cap',
    () {
      final n = plan('1 router, 50 switches, 1001 PCs');
      expect(
        n.nodes.where((x) => x.type == 'pc').length,
        1001,
        reason: n.notes.join(' '),
      );
      expect(pcs(n).toSet().length, 1001, reason: n.notes.join(' '));
    },
  );
  test('gateway at customary first PC address is excluded', () {
    final n = plan(
      'Build 1 router, 1 switch and 2 PCs on LAN 192.168.8.0/24, gateway 192.168.8.10.',
    );
    expect(pcs(n).toSet(), {'192.168.8.11/24', '192.168.8.12/24'});
    expect(
      PacketTracerAdapter.endpointIpConfig(n, 'PC1')['gw'],
      '192.168.8.10',
    );
  });
  test(
    'oversubscribed pinned prefix does not produce an invalid partial lab',
    () {
      final n = plan(
        'Build 1 router, 1 switch and 6 PCs on LAN 192.168.8.0/29.',
      );
      expect(n.planningSource, 'address-capacity-review');
      expect(n.nodes, isEmpty);
      expect(n.addressing, isEmpty);
      expect(n.notes.join(' '), contains('7 are required'));
    },
  );
  test('endpoints can occupy every usable address of switch-only LAN', () {
    final n = plan(
      'Build 1 switch and 6 PCs on LAN 192.168.8.0/29 with no routers.',
    );
    expect(pcs(n).toSet(), {for (int i = 1; i <= 6; i++) '192.168.8.$i/29'});
  });
  test('a /30 LAN fits one gateway plus one PC; /31 and /32 do not', () {
    final n = plan('Build 1 router, 1 switch and 1 PC on LAN 192.168.8.4/30.');
    expect(pcs(n), contains('192.168.8.6/30'));
    for (final prefix in [31, 32]) {
      final n = plan(
        'Build 1 router, 1 switch and 1 PC on LAN 192.168.8.4/$prefix.',
      );
      expect(n.planningSource, 'address-capacity-review');
      expect(n.nodes, isEmpty);
    }
  });
  test('point-to-point /31 uses both addresses and /32 is held', () {
    final n = plan('Build 2 routers on WAN 10.3.0.4/31.');
    expect(
      n.addressing.map((a) => a.ipCidr),
      containsAll(['10.3.0.4/31', '10.3.0.5/31']),
    );
    expect(
      plan('Build 2 routers on WAN 10.3.0.4/32.').planningSource,
      'address-capacity-review',
    );
  });
  test('a large stated LAN is not reused by another generated LAN', () {
    final n = plan(
      'Build 2 routers, 2 switches and 4 PCs. First LAN is 192.168.0.0/23.',
    );
    final hosts = pcs(n).toList();
    expect(
      hosts.any((ip) => ip.endsWith('/23')),
      isTrue,
      reason: hosts.toString(),
    );
    final other = hosts.where((ip) => !ip.endsWith('/23')).toList();
    expect(other, isNotEmpty, reason: hosts.toString());
    for (final ip in other) {
      expect(
        NetworkIntent.sameNetwork(ip.split('/').first, '192.168.0.0', 23),
        isFalse,
      );
    }
  });
  test('high VLAN labels map to valid IPv4 octets', () {
    final n = plan(
      'Build 1 router, 1 switch and 4 PCs with inter-VLAN routing on VLAN 301 and VLAN 302.',
    );
    final tagged = n.addressing.where(
      (a) => a.iface.endsWith('.301') || a.iface.endsWith('.302'),
    );
    expect(
      tagged.length,
      2,
      reason: n.addressing.map((a) => a.iface).toString(),
    );
    for (final a in tagged) {
      expect(
        a.ipCidr
            .split('/')
            .first
            .split('.')
            .map(int.parse)
            .every((x) => x >= 0 && x < 256),
        isTrue,
      );
    }
  });
  test('English and Arabic growth allocate real headroom, not extra nodes', () {
    for (final brief in [
      'Build 1 router, 1 switch and 20 PCs; reserve 50% address growth.',
      'ابني شبكة فيها ١ راوتر و ١ سويتش و ٢٠ كمبيوتر، احجز ٥٠٪ للتوسع',
    ]) {
      final n = plan(brief);
      expect(pcs(n).length, 20, reason: brief);
      expect(pcs(n).every((a) => a.endsWith('/26')), isTrue, reason: brief);
      expect(
        PacketTracerAdapter.endpointIpConfig(n, 'PC1')['mask'],
        '255.255.255.192',
      );
      expect(n.assumptions.join(' '), contains('10 spare'));
    }
  });
  test('a growth name or a negated growth clause does not alter the mask', () {
    for (final suffix in [
      'Name it Growth Trunk.',
      'Do not reserve 50% address growth.',
    ]) {
      final n = plan('Build 1 router, 1 switch and 20 PCs. $suffix');
      expect(pcs(n).length, 20);
      expect(pcs(n).every((a) => a.endsWith('/24')), isTrue);
    }
  });
  test('pinned prefix preserved even with requested growth', () {
    final n = plan(
      'Build 1 router, 1 switch and 3 PCs on LAN 192.168.8.0/29; reserve 100% address growth.',
    );
    expect(n.planningSource, 'address-capacity-review');
    expect(n.nodes, isEmpty);
  });
}
