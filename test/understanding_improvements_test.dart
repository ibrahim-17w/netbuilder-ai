import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/misparse_ledger.dart';
import 'package:net_builder/services/phrasing_memory_service.dart';

int count(NetworkIntent plan, String type) =>
    plan.nodes.where((node) => node.type == type).length;

/// Three places the brief reader still lost the user's words, plus the lesson
/// that the correction dialog now stores.
void main() {
  tearDown(PhrasingMemoryService.clearIndex);

  group('spoken counts', () {
    test('a hyphenated tens-and-ones number is one count', () {
      final plan = NetworkIntent.parseSimple(
        'lab',
        'twenty-five PCs and 2 routers',
      );
      expect(count(plan, 'pc'), 25);
      expect(count(plan, 'router'), 2);
    });

    test('a spaced tens-and-ones number is one count', () {
      final plan = NetworkIntent.parseSimple(
        'lab',
        'thirty two switches and 40 pcs',
      );
      expect(count(plan, 'switch'), 32);
    });

    test('three hundred is a value, not two', () {
      final plan = NetworkIntent.parseSimple('lab', 'three hundred pcs');
      expect(count(plan, 'pc'), 300);
    });
  });

  test("a counted device typed with an apostrophe still counts", () {
    final plan = NetworkIntent.parseSimple('lab', "5 pc's and 1 router");
    expect(count(plan, 'pc'), 5);
    expect(count(plan, 'router'), 1);
  });

  test('a possessive without a count is left alone', () {
    final plan = NetworkIntent.parseSimple(
      'lab',
      "1 router and show the router's gateway",
    );
    expect(count(plan, 'router'), 1);
    expect(count(plan, 'pc'), 0);
  });

  group('the phrasing index and stated counts', () {
    test('an exact taught wording replays even when it states counts', () {
      const words = 'not 99 servers 3 servers aaa dhcp http';
      PhrasingMemoryService.setIndex(<({String phrasing, String rewrite})>[
        (
          phrasing: PhrasingMemoryService.normalizeKey(words),
          rewrite: '3 servers aaa, dhcp, http',
        ),
      ]);

      final match = PhrasingMemoryService.lookupMatch(words);
      expect(match, isNotNull);
      expect(match!.exact, isTrue);
      expect(match.rewrite, '3 servers aaa, dhcp, http');
    });

    test('a near match never rewrites a brief that states counts', () {
      PhrasingMemoryService.setIndex(<({String phrasing, String rewrite})>[
        (
          phrasing: PhrasingMemoryService.normalizeKey(
            'a small office lan with servers',
          ),
          rewrite: '3 servers, 20 pcs',
        ),
      ]);

      expect(
        PhrasingMemoryService.lookupMatch('a small office lan with 4 servers'),
        isNull,
      );
    });
  });

  group('the lesson lookup repeats safely', () {
    test('the same wording gives the same lesson on every call', () {
      const words = 'not 99 servers 3 servers aaa dhcp http';
      PhrasingMemoryService.setIndex(<({String phrasing, String rewrite})>[
        (
          phrasing: PhrasingMemoryService.normalizeKey(words),
          rewrite: '3 servers aaa, dhcp, http',
        ),
      ]);

      final first = PhrasingMemoryService.lookupMatch(words);
      final second = PhrasingMemoryService.lookupMatch(words);
      expect(first?.rewrite, second?.rewrite);
      expect(first?.key, second?.key);
      expect(second?.exact, isTrue);
    });

    test('a compound number does not change when bridged twice', () {
      final once = NetworkIntent.bridgeBrief('twenty five pcs');
      expect(once, contains('25'));
      expect(NetworkIntent.bridgeBrief(once), once);
    });
  });

  group('the correction dialog', () {
    test('a slot fix is stored as a brief that parses back to the fix', () {
      final corrected = NetworkIntent.parseSimple('lab', '4 servers');
      final brief = MisparseLedger.correctedBrief(
        original: 'aaa server with dhcp',
        slot: 'count:server',
        value: '4',
        current: corrected,
      );

      expect(brief, isNotNull);
      expect(
        count(NetworkIntent.parseSimple('lab', brief!), 'server'),
        4,
        reason: 'the lesson must replay the corrected plan, not the word "4"',
      );
    });

    test('a count written in the words is corrected in place', () {
      final corrected = NetworkIntent.parseSimple('lab', '3 servers');
      final brief = MisparseLedger.correctedBrief(
        original: '2 servers aaa and dhcp',
        slot: 'count:server',
        value: '3',
        current: corrected,
      );

      expect(brief, '3 servers aaa and dhcp');
      expect(count(NetworkIntent.parseSimple('lab', brief!), 'server'), 3);
    });
  });
}
