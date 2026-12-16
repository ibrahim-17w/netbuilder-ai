import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/nlu/slots.dart';

/// Quantity-phrasing gaps pinned in `test/fixtures/golden_cases.dart`
/// (`knownGaps`), closed in the slot pipeline (`lib/services/nlu/slots.dart`).
/// Each brief states what it MEANS; the counts are asserted through
/// [NetworkIntent.parseSimple], with [BriefSlotPipeline] spot-checks where
/// the offline hardware reader (brief_reader.dart) already adds bare model
/// nodes on the parseSimple path and the slot pipeline is the reader that
/// used to miss them.
int count(NetworkIntent intent, String type) =>
    intent.nodes.where((n) => n.type == type).length;

void expectParse(String brief, Map<String, int> expected) {
  final intent = NetworkIntent.parseSimple('quantity-fix', brief);
  for (final e in expected.entries) {
    expect(count(intent, e.key), e.value, reason: '${e.key} for: $brief');
  }
}

void expectSlots(String brief, Map<String, int> expected) {
  final slots = BriefSlotPipeline.extract('quantity-fix', brief);
  for (final e in expected.entries) {
    expect(slots.count(e.key), e.value, reason: '${e.key} slots for: $brief');
  }
}

void main() {
  group('fix 1: "both <kind>" counts two', () {
    test('"configure static routes on both routers" is two routers', () {
      expectParse('configure static routes on both routers', {'router': 2});
      expectSlots('configure static routes on both routers', {'router': 2});
    });

    test('"static routes on both routers" is two routers', () {
      expectParse('static routes on both routers', {'router': 2});
    });

    test('"both" quantifies only the kind right after it', () {
      // Regression spot-check: the switches joined by "and" are not swept
      // into the pair - they stay at the bare-mention one.
      expectParse('both routers and switches connect to the cloud', {
        'router': 2,
        'switch': 1,
      });
      expectParse('both routers and both switches', {'router': 2, 'switch': 2});
    });
  });

  group('fix 2: noun before number counts', () {
    test('"routers 2, switches 4, pcs 20"', () {
      expectParse('routers 2, switches 4, pcs 20', {
        'router': 2,
        'switch': 4,
        'pc': 20,
      });
      expectSlots('routers 2, switches 4, pcs 20', {
        'router': 2,
        'switch': 4,
        'pc': 20,
      });
    });

    test('the number-first order is unchanged (no double count)', () {
      // Regression spot-check: "3 routers 3 switches" must not also read
      // the noun-before-number readings ("routers 3", "switches 4" style)
      // as extra devices.
      expectParse('2 routers 2 switches 4 pcs', {
        'router': 2,
        'switch': 2,
        'pc': 4,
      });
      expectParse('3 routers 3 switches 9 pcs', {
        'router': 3,
        'switch': 3,
        'pc': 9,
      });
    });
  });

  group('fix 3: "N of them" resolves to the kind just counted', () {
    test('"2960 switches 3 of them and 6 pcs" is three switches', () {
      expectParse('2960 switches 3 of them and 6 pcs', {'switch': 3, 'pc': 6});
      expectSlots('2960 switches 3 of them and 6 pcs', {'switch': 3, 'pc': 6});
    });

    test('"catalyst 2960 switches 2 of them" is two switches', () {
      expectParse('catalyst 2960 switches 2 of them', {'switch': 2});
      expectSlots('catalyst 2960 switches 2 of them', {'switch': 2});
    });

    test('a comma before "of them" still resolves', () {
      expectParse('switches, 3 of them and 6 pcs', {'switch': 3, 'pc': 6});
    });
  });

  group('fix 4: bare model names count as devices', () {
    test('"a 2911 and a 2960 with 3 pcs"', () {
      expectParse('a 2911 and a 2960 with 3 pcs', {
        'router': 1,
        'switch': 1,
        'pc': 3,
      });
      // The slot pipeline used to miss both models entirely.
      expectSlots('a 2911 and a 2960 with 3 pcs', {
        'router': 1,
        'switch': 1,
        'pc': 3,
      });
    });

    test('"ISR4331 and ISR4331" is two routers', () {
      expectParse('ISR4331 and ISR4331', {'router': 2});
      expectSlots('ISR4331 and ISR4331', {'router': 2, 'switch': 0});
    });

    test('bare models with a type context stay single devices', () {
      // Regression spot-check (the drift guard case): the 2911 already
      // counted by its type word must not add a second router.
      expectParse('Cisco 2911 routers', {'router': 1});
      expectSlots('Cisco 2911 routers', {'router': 1});
      expectParse('2960 switches', {'switch': 1});
      expectSlots('2960 switches', {'switch': 1});
      // A trailing model restating a stated quantity adds nothing.
      expectParse('2 routers 2 switches 4 pcs, cisco 2911', {
        'router': 2,
        'switch': 2,
        'pc': 4,
      });
      expectSlots('2 routers 2 switches 4 pcs, cisco 2911', {'router': 2});
    });
  });

  group('fix 5: distribution phrasing does not overcount', () {
    test('"6 pcs spread over 2 switches" builds two switches, not three', () {
      expectParse('6 pcs spread over 2 switches', {'switch': 2, 'pc': 6});
      expectSlots('6 pcs spread over 2 switches', {'switch': 2, 'pc': 6});
    });

    test('"across" distribution was already exact and stays exact', () {
      expectParse('30 pcs across 2 switches', {'switch': 2, 'pc': 30});
    });

    test(
      '"spread over 2 sites" keeps the site completion, not a switch qty',
      () {
        expectParse('6 pcs spread over 2 sites', {'pc': 6});
      },
    );

    test('a real floor still floors: "more than 2 access points"', () {
      // Regression spot-check for the more-than rule the spread guard
      // must not weaken.
      expectParse('more than 2 access points and 1 switch', {
        'wireless': 3,
        'switch': 1,
      });
    });
  });

  group('fix 6: ratio sizing', () {
    test('"a switch per 10 pcs, 30 pcs total" sizes three switches', () {
      expectParse('a switch per 10 pcs, 30 pcs total', {'switch': 3, 'pc': 30});
      expectSlots('a switch per 10 pcs, 30 pcs total', {'switch': 3, 'pc': 30});
    });

    test('the ratio rounds up and reads without the total restatement', () {
      expectParse('a switch per 10 pcs, 20 pcs', {'switch': 2, 'pc': 20});
      expectParse('a switch per 10 pcs, 25 pcs', {'switch': 3, 'pc': 25});
    });
  });

  group('each with an unknown place noun (slots half)', () {
    test('"3 stores each with a router and 2 pcs" multiplies in slots', () {
      // parser.dart siteCount/perSiteCounts still do not know "stores";
      // the slot pipeline's own each-expansion now does, and parseSimple
      // consumes the pipeline counts.
      expectSlots('3 stores each with a router and 2 pcs', {
        'router': 3,
        'pc': 6,
      });
      expectParse('3 stores each with a router and 2 pcs', {
        'router': 3,
        'pc': 6,
      });
    });
  });
}
