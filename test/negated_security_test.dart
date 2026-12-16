import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';

/// Security controls read clause polarity the way routing already does:
/// a control the brief rejects must not be enabled, and rejecting one
/// control ("no SSH") must not suppress the named alternative ("Telnet").
void main() {
  group('negated security controls', () {
    test('no ssh, use telnet enables telnet and not ssh', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '2 routers 1 switch 2 pcs, no ssh use telnet',
      );
      expect(intent.security.ssh, isFalse);
      expect(intent.security.telnet, isTrue);
    });

    test('use ssh instead of telnet enables ssh and not telnet', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '2 routers 1 switch 2 pcs, use ssh instead of telnet',
      );
      expect(intent.security.ssh, isTrue);
      expect(intent.security.telnet, isFalse);
    });

    test('ssh is not needed stays off', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '2 routers 1 switch 2 pcs, ssh is not needed, telnet only',
      );
      expect(intent.security.ssh, isFalse);
      expect(intent.security.telnet, isTrue);
    });

    test('without any AAA provisions no AAA and no AAA server', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '1 router 1 switch 2 pcs without any AAA',
      );
      expect(intent.security.aaa, isFalse);
      expect(
        intent.nodes.where((n) => n.services.contains('aaa')),
        isEmpty,
        reason: 'a rejected AAA must not provision an AAA server',
      );
    });

    test('no vpn builds no tunnel', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '2 routers 1 switch 2 pcs, no vpn',
      );
      expect(intent.security.ipsecVpn, isFalse);
    });

    test('use lacp not pagp keeps the etherchannel on lacp', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '1 router 2 switches 4 pcs, use lacp not pagp',
      );
      expect(intent.security.etherChannel, isTrue);
      expect(intent.security.etherChannelProtocol, 'lacp');
    });

    test('radius not tacacs picks radius', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '1 router 1 switch 1 server, use radius not tacacs for logins',
      );
      expect(intent.security.aaa, isTrue);
      expect(intent.security.aaaProtocol, 'radius');
    });

    test('positive mentions still enable their controls', () {
      final intent = NetworkIntent.parseSimple(
        'neg-sec',
        '2 routers 1 switch 2 pcs, ssh please and port security',
      );
      expect(intent.security.ssh, isTrue);
      expect(intent.security.portSecurity, isTrue);
    });
  });
}
