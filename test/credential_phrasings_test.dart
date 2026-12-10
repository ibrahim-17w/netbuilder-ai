import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';

/// A user should not have to guess the app's vocabulary to name an account.
/// These are the ways people actually write "AAA server with name X and
/// password Y": different nouns for the login, different separators, quoted
/// values, the password first, and Arabic.
const _base = '1 router, 1 switch, 4 pcs and 1 AAA server';

void _expectAccount(
  String brief, {
  String user = 'ibrahim',
  String pass = 'LabPass1',
}) {
  final plan = NetworkIntent.parseSimple('lab', brief);
  expect(plan.security.aaa, isTrue, reason: brief);
  expect(plan.security.aaaUsername, user, reason: brief);
  expect(plan.security.aaaAccountPassword, pass, reason: brief);
  final rows = plan.nodes
      .where((n) => (n.serviceRules['aaa'] as Map?)?['users'] != null)
      .expand(
        (n) => ((n.serviceRules['aaa'] as Map)['users'] as List).cast<Map>(),
      )
      .toList();
  expect(rows, hasLength(1), reason: brief);
  expect(rows.single['username'], user, reason: brief);
  expect(rows.single['password'], pass, reason: brief);
}

void main() {
  group('the noun for a user name', () {
    const labels = <String>[
      'name',
      'username',
      'user name',
      'user-name',
      'user_name',
      'userid',
      'user id',
      'user',
      'client name',
      'client-name',
      'client_name',
      'clientname',
      'clinet name',
      'clinet',
      'client',
      'login',
      'login name',
      'account',
      'account name',
      'acct name',
      'the name',
      'the username',
    ];
    for (final label in labels) {
      test('"$label ibrahim and password LabPass1"', () {
        _expectAccount('$_base with $label ibrahim and password LabPass1');
      });
    }
  });

  group('the verb and punctuation around the pair', () {
    const phrasings = <String>[
      'with name ibrahim and password LabPass1',
      'named ibrahim with password LabPass1',
      'name ibrahim password LabPass1',
      'with name ibrahim, password LabPass1',
      'with name is ibrahim and password is LabPass1',
      'with name: ibrahim and password: LabPass1',
      'with name = ibrahim and password = LabPass1',
      'with username: ibrahim, password: LabPass1',
      'with username = ibrahim and password = LabPass1',
      'with username "ibrahim" and password "LabPass1"',
      "with username 'ibrahim' and password 'LabPass1'",
      ', name ibrahim and password LabPass1',
      ', with name ibrahim, password LabPass1',
      'with name ibrahim and the password LabPass1',
      'with name ibrahim and its password LabPass1',
      'with name ibrahim and password of LabPass1',
      'with name ibrahim and pass LabPass1',
      'with name ibrahim and pwd LabPass1',
      'with name ibrahim and passwd LabPass1',
      'with name ibrahim and pass word LabPass1',
      'with name ibrahim and pass-word LabPass1',
      'with name ibrahim and secret LabPass1',
    ];
    for (final phrasing in phrasings) {
      test('"$phrasing"', () {
        _expectAccount('$_base $phrasing');
      });
    }
  });

  group('the password comes first', () {
    const phrasings = <String>[
      'with password LabPass1 for username ibrahim',
      'with password LabPass1 and user ibrahim',
      'with password: LabPass1, user: ibrahim',
      'with password for user ibrahim is LabPass1',
      'with password for the client ibrahim is LabPass1',
      'with password of the account ibrahim is LabPass1',
    ];
    for (final phrasing in phrasings) {
      test('"$phrasing"', () {
        _expectAccount('$_base $phrasing');
      });
    }
  });

  group('values that are not simple words', () {
    test('a dotted user name', () {
      _expectAccount(
        '$_base with name ibrahim.ali and password LabPass1',
        user: 'ibrahim.ali',
      );
    });

    test('a quoted password with spaces', () {
      _expectAccount(
        '$_base with name ibrahim and password "Lab Pass 1"',
        pass: 'Lab Pass 1',
      );
    });

    test('a password with symbols', () {
      _expectAccount(
        '$_base with name ibrahim and password P@ss.123!',
        pass: 'P@ss.123!',
      );
    });

    test('a trailing sentence full stop is not part of the password', () {
      _expectAccount('$_base with name ibrahim and password LabPass1.');
    });

    test('an Arabic first name is kept as written', () {
      _expectAccount(
        '$_base with name إبراهيم and password LabPass1',
        user: 'إبراهيم',
      );
    });
  });

  group('the account lands on the right server', () {
    test('AAA gets it and the DHCP server does not', () {
      const brief =
          '1 router, 1 switch, 4 pcs, 1 DHCP server and 1 AAA server with '
          'name ibrahim and password LabPass1';
      final plan = NetworkIntent.parseSimple('lab', brief);
      final aaa = plan.nodes.firstWhere(
        (n) =>
            ((n.serviceRules['aaa'] as Map?)?['users'] as List?)?.isNotEmpty ??
            false,
      );
      expect(aaa.name, 'SRV2');
      final dhcp = plan.nodes.firstWhere((n) => n.name == 'SRV1');
      expect(dhcp.serviceRules['aaa'], isNull);
    });
  });

  group('Arabic labels', () {
    test('باسم إبراهيم وكلمة المرور LabPass1', () {
      _expectAccount(
        '$_base باسم إبراهيم وكلمة المرور LabPass1',
        user: 'إبراهيم',
      );
    });

    test('اسم المستخدم إبراهيم وكلمة السر LabPass1', () {
      _expectAccount(
        '$_base اسم المستخدم إبراهيم وكلمة السر LabPass1',
        user: 'إبراهيم',
      );
    });
  });
}
