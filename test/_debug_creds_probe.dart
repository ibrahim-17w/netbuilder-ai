import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';

void main() {
  test('debug', () {
    const briefs = [
      '1 router, 1 switch, 4 pcs and 1 AAA server named ibrahim with password LabPass1',
      '1 router, 1 switch, 4 pcs and 1 AAA server with name ibrahim and password LabPass1',
      '1 router, 1 switch, 4 pcs, 1 DHCP server and 1 AAA server with name ibrahim and password LabPass1',
    ];
    for (final b in briefs) {
      // ignore: avoid_print
      print('\n=== $b');
      for (final c in NetworkIntent.readCredentials(b)) {
        // ignore: avoid_print
        print('cred at=${c.at} user=${c.username} pass=${c.password}');
      }
      final p = NetworkIntent.parseSimple('lab', b);
      // ignore: avoid_print
      print(
        'security user=${p.security.aaaUsername} pass=${p.security.aaaAccountPassword} server=${p.security.aaaServer}',
      );
      for (final n in p.nodes.where((n) => n.type == 'server')) {
        // ignore: avoid_print
        print('node ${n.name} roles=${n.services} rules=${n.serviceRules}');
      }
    }
  });
}
