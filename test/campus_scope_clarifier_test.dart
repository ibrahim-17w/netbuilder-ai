import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/request_understanding/campus_scope_clarifier.dart';

/// The scope question is for a device count a brief leaves open. A brief that
/// already says what goes where must plan straight away: the harvest lab used
/// to be stopped with a question about its own "2 pcs", because "site-to-site
/// vpn" reads as a site.
void main() {
  test('a counted scope word with one device total is asked about', () {
    expect(
      CampusScopeClarifier.count(
        'Build a university network with 3 departments, 100 devices, VLANs, '
        'DHCP, OSPF and a central server.',
      ),
      '100',
    );
    expect(CampusScopeClarifier.count('Design 2 sites with 50 hosts.'), '50');
    // "Per branch or in all?" is still open next to an inventory.
    expect(
      CampusScopeClarifier.count(
        'Build 3 branches with 2 routers, 2 switches, 1 firewall and 30 pcs.',
      ),
      '30',
    );
    expect(
      CampusScopeClarifier.count('صمم شبكة لجامعة فيها 3 أقسام و100 أجهزة'),
      '100',
    );
  });

  test('an explicit scope is not asked about', () {
    expect(
      CampusScopeClarifier.count('Build 3 departments with 100 devices each.'),
      isNull,
    );
    expect(
      CampusScopeClarifier.count('Build 3 departments, 100 devices in total.'),
      isNull,
    );
  });

  test('a lab listed device by device is not asked about', () {
    const harvest =
        'build me a harvest lab: 2 routers, 2 switches, 1 firewall, '
        '1 access point, 1 server, 2 pcs and 1 laptop. '
        'ospf between the routers in area 0 and the HQ LAN in area 1. '
        'site-to-site ipsec vpn between R1 and R2 with pre-shared key '
        'HarvestKey. verify pc1 can ping pc2 and the laptop can ping the '
        'server.';
    expect(CampusScopeClarifier.count(harvest), isNull);
    // An uncounted scope word beside an inventory is not a scope question.
    expect(
      CampusScopeClarifier.count(
        'Build a branch lab with 2 routers, 2 switches, 1 firewall and 4 pcs.',
      ),
      isNull,
    );
    expect(
      CampusScopeClarifier.count(
        'ابني مختبراً لعدة فروع: 2 راوترات و2 سويتشات و1 جدار ناري و4 أجهزة.',
      ),
      isNull,
    );
  });

  test('"site-to-site" is a VPN, not a campus', () {
    expect(
      CampusScopeClarifier.count(
        'Build a lab with 40 pcs and a site-to-site vpn.',
      ),
      isNull,
    );
    expect(
      CampusScopeClarifier.count(
        'Build a lab with 40 pcs and a site to site tunnel.',
      ),
      isNull,
    );
  });

  test('two device counts leave nothing single to ask about', () {
    expect(
      CampusScopeClarifier.count('Build 3 sites with 20 pcs and 30 devices.'),
      isNull,
    );
  });
}
