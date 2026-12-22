// Regression pins for briefs that used to be misread silently. Each case
// comes from a probe that printed what the planner made of ordinary
// phrasings: a count that quietly changed, a device the brief named that
// never reached the plan, a VLAN count that was dropped. Nothing here was a
// crash, which is exactly why none of it was caught - the lab built fine,
// just not the one that was asked for.
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/nlu/slots.dart';

int count(NetworkIntent plan, String type) =>
    plan.nodes.where((node) => node.type == type).length;

Map<String, int> countsOf(String brief) {
  final bridged = NetworkIntent.bridgeBrief(brief);
  return BriefSlotPipeline.extractCounts(bridged.toLowerCase(), bridged);
}

void main() {
  group('brief reader: spelled numbers are read as one value', () {
    test('hundreds combine with what follows them', () {
      const cases = <(String, String)>[
        ('a hundred and twenty pcs', '120 pcs'),
        ('one hundred and twenty pcs', '120 pcs'),
        ('two hundred and fifty pcs', '250 pcs'),
        ('three hundred and fifty hosts', '350 hosts'),
        ('one hundred twenty three pcs', '123 pcs'),
        ('fifteen hundred pcs', '1500 pcs'),
        ('two thousand five hundred hosts', '2500 hosts'),
        ('a thousand pcs', '1000 pcs'),
      ];
      for (final (brief, expected) in cases) {
        expect(
          NetworkIntent.bridgeBrief(brief),
          expected,
          reason: '"$brief" was split into two counts',
        );
      }
    });

    test('tens and ones still combine in both spellings', () {
      expect(NetworkIntent.bridgeBrief('twenty-five pcs'), '25 pcs');
      expect(NetworkIntent.bridgeBrief('twenty nine switches'), '29 switches');
    });

    test('"and" only joins a number after a scale word', () {
      // A list of IDs is a list; it is not 2 + 3.
      expect(NetworkIntent.bridgeBrief('vlans two and three'), 'vlans 2 and 3');
    });

    test('an article is not the number one', () {
      expect(
        NetworkIntent.bridgeBrief('a router and a switch'),
        isNot(contains('1')),
      );
      expect(NetworkIntent.bridgeBrief('a hundred routers'), '100 routers');
    });

    test('a spelled number with its digits in brackets is one number', () {
      expect(NetworkIntent.bridgeBrief('two (2) routers'), '2 routers');
      expect(NetworkIntent.bridgeBrief('2 (2) routers'), '2 routers');
      // The brackets only echo the number when they say the same thing.
      expect(NetworkIntent.bridgeBrief('option 2 (3)'), 'option 2 (3)');
    });

    test('a plan built from "a hundred and twenty pcs" has 120 PCs', () {
      final plan = NetworkIntent.parseSimple('lab', 'a hundred and twenty pcs');
      expect(count(plan, 'pc'), 120);
    });

    test('a large explicit count is not silently reduced', () {
      // "two hundred and fifty" used to build fifty PCs. The plan must carry
      // the requested inventory independently of export support.
      final plan = NetworkIntent.parseSimple(
        'lab',
        'two hundred and fifty pcs',
      );
      expect(count(plan, 'pc'), 250);
      expect(plan.nodes.length, greaterThanOrEqualTo(250));
    });
  });

  group('planner: endpoints the brief actually named', () {
    test('thin clients, machines and clients are PCs', () {
      final thin = countsOf('15 thin clients a switch and a server');
      expect(thin['pc'], 15);
      expect(thin['switch'], 1);
      expect(thin['server'], 1);
      expect(countsOf('20 machines and a router')['pc'], 20);
      final clients = countsOf('30 clients and 3 access points');
      expect(clients['pc'], 30);
      expect(clients['wireless'], 3);
    });

    test('a longer technical compound still owns the count', () {
      // "wireless client" is its own device kind and is not read as a PC.
      final counts = countsOf('30 wireless clients and 3 access points');
      expect(counts['pc'] ?? 0, 0);
      expect(counts['wireless-end-device'], 30);
    });
  });

  group('planner: a wifi word in front of a device is an adjective', () {
    test('"6 wireless laptops" is six laptops and the one AP they need', () {
      final counts = countsOf('6 wireless laptops and a router');
      expect(counts['laptop'], 6);
      expect(counts['wireless'], 1);
      expect(counts['pc'] ?? 0, 0);
    });

    test('the same for "wifi laptops" and "wireless pcs"', () {
      expect(countsOf('6 wifi laptops and a router')['laptop'], 6);
      final counts = countsOf('6 wireless pcs and a router');
      expect(counts['pc'], 6);
      expect(counts['laptop'] ?? 0, 0);
    });

    test('"6 wireless access points" is still six access points', () {
      expect(countsOf('6 wireless access points')['wireless'], 6);
    });

    test('a bare "wireless" still means the wireless network', () {
      expect(countsOf('a router a switch and wifi')['wireless'], 1);
    });
  });

  group('planner: a count of VLANs', () {
    test('becomes that many VLANs when no ID is stated', () {
      expect(
        NetworkIntent.parseSimple(
          'lab',
          'six pcs one switch one router one server two vlans',
        ).vlans,
        [10, 20],
      );
      expect(
        NetworkIntent.parseSimple(
          'lab',
          '2 switches and 8 pcs with 3 vlans',
        ).vlans,
        [10, 20, 30],
      );
      expect(NetworkIntent.parseSimple('lab', 'divided into 4 vlans').vlans, [
        10,
        20,
        30,
        40,
      ]);
    });

    test('stated IDs always win over a count', () {
      expect(
        NetworkIntent.parseSimple('lab', '2 switches with vlan 30').vlans,
        [30],
      );
      expect(NetworkIntent.parseSimple('lab', 'vlans 10 and 20').vlans, [
        10,
        20,
      ]);
    });

    test('an ID after the keyword is never read as a count', () {
      expect(NetworkIntent.parseSimple('lab', 'vlan 10').vlans, [10]);
    });
  });

  group('planner: modifiers that used to hide a quantity', () {
    test('a port count between the number and the switch', () {
      final counts = countsOf('two 24 port switches with 20 pcs');
      expect(counts['switch'], 2);
      expect(counts['pc'], 20);
    });

    test('"separate" servers are still counted', () {
      expect(countsOf('3 separate servers for dns dhcp and web')['server'], 3);
    });

    test('"two of those access points" is a quantity', () {
      final counts = countsOf(
        'a dozen computers and two of those wireless access points',
      );
      expect(counts['pc'], 12);
      expect(counts['wireless'], 2);
    });

    test('"two (2) routers" is two routers', () {
      expect(
        countsOf('two (2) routers three (3) switches and six (6) pcs'),
        containsPair('router', 2),
      );
    });

    test('"routers:2 switches:3 pcs:6" is a whiteboard inventory', () {
      expect(countsOf('routers:2 switches:3 pcs:6'), {
        'router': 2,
        'switch': 3,
        'pc': 6,
        'server': 0,
      });
    });
  });

  group('planner: "each with" lists', () {
    test('"3 routers each with a switch and 2 pcs" repeats the list', () {
      expect(countsOf('3 routers each with a switch and 2 pcs'), {
        'router': 3,
        'switch': 3,
        'pc': 6,
        'server': 0,
      });
    });

    test('"4 pcs for each switch, and there are 3 switches" is 12 PCs', () {
      expect(
        countsOf(
          'i need four pcs for each switch and there are three switches',
        ),
        {'router': 0, 'switch': 3, 'pc': 12, 'server': 0},
      );
    });

    test('a router for the whole site is not repeated per room', () {
      final classrooms = countsOf(
        '4 classrooms each with 6 pcs and a switch, plus a router in the it room',
      );
      expect(classrooms['pc'], 24);
      expect(classrooms['switch'], 4);
      expect(classrooms['router'], 1);

      final floors = countsOf(
        '3 floors each with a switch and 10 pcs, and one router for the whole building',
      );
      expect(floors['pc'], 30);
      expect(floors['switch'], 3);
      expect(floors['router'], 1);
    });

    test(
      '"each" without a list opener states a property, not an inventory',
      () {
        expect(countsOf('3 routers each running ospf with 2 switches'), {
          'router': 3,
          'switch': 2,
          'pc': 0,
          'server': 0,
        });
      },
    );
  });

  group('follow-ups edit the lab that stands', () {
    const standing = '2 routers 2 switches 4 pcs running ospf';

    NetworkIntent after(String follow) {
      final base = NetworkIntent.parseSimple('lab', standing);
      return NetworkIntent.followUp(
        previous: base,
        previousBrief: standing,
        brief: follow,
        parsed: NetworkIntent.parseSimple('lab', follow),
      ).plan;
    }

    test('"remove ospf" returns the lab to static routing', () {
      final plan = after('remove ospf');
      expect(plan.routing, 'static');
      expect(count(plan, 'router'), 2);
      expect(count(plan, 'switch'), 2);
      expect(count(plan, 'pc'), 4);
    });

    test('"remove ospf from r1" is not a request to delete the router', () {
      // The device after "from" is the scope of the removal. Routing is a
      // property of the whole lab, so the plan asks instead of guessing.
      final plan = after('remove ospf from r1');
      expect(count(plan, 'router'), 2);
      expect(plan.routing, 'ospf');
      expect(plan.questions.last, contains('remove ospf'));
    });

    test('"add wifi" adds one access point and keeps the lab', () {
      final plan = after('add wifi');
      expect(count(plan, 'wireless'), 1);
      expect(count(plan, 'router'), 2);
      expect(count(plan, 'switch'), 2);
      expect(count(plan, 'pc'), 4);
    });

    test('"no, 4 switches" corrects the switch count and keeps the rest', () {
      // Neither form carried a correction cue, so the sentence was read as a
      // fresh request and the lab became four switches and nothing else.
      for (final follow in const ['no, 4 switches', 'no 4 switches']) {
        final plan = after(follow);
        expect(count(plan, 'switch'), 4, reason: follow);
        expect(count(plan, 'router'), 2, reason: follow);
        expect(count(plan, 'pc'), 4, reason: follow);
        expect(plan.routing, 'ospf', reason: follow);
      }
    });

    test('a device that IS the object of the removal still goes', () {
      for (final follow in const [
        'remove r1',
        'take r1 out',
        'get rid of r1',
        'remove r1 from the lab',
      ]) {
        expect(count(after(follow), 'router'), 1, reason: follow);
      }
    });

    test('devices that only scope a removal stay', () {
      final plan = after('remove the link between r1 and r2');
      expect(count(plan, 'router'), 2);
    });
  });
}
