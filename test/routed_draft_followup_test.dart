import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/adapters/cisco_adapter.dart';
import 'package:net_builder/services/routed_draft_followup.dart';
import 'package:net_builder/services/validator_service.dart';

void main() {
  final all =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_hard_1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map>();
  for (final kind in ['campus', 'ospf', 'serial']) {
    test(
      '$kind all 40 cleared drafts compile to the requested local topology',
      () {
        final rows = all.where((r) => r['family'] == kind).toList();
        expect(rows, hasLength(40));
        for (final row in rows) {
          final tag = row['id'] as String;
          final seed = RoutedDraftSeed.parse(
            row['prompt'] as String,
            row['lang'] == 'ar',
          );
          expect(seed, isNotNull, reason: tag);
          final p = seed!.draft(
            'isolated',
            assignment: const [0, 1, 1],
            serialLan: '172.30.0.0/24',
          );
          expect(p, isNotNull, reason: tag);
          final plan = p!;
          final i = row['i'] as int;
          expect(
            plan.nodes.where((n) => n.type == 'pc'),
            hasLength(89 + 4 * i),
            reason: tag,
          );
          expect(
            ValidatorService.hasErrors(
              ValidatorService.validate(plan, target: 'packet-tracer'),
            ),
            isFalse,
          );
          final cli = CiscoAdapter.render(plan);
          if (kind == 'campus') {
            expect(plan.vlans, [110 + i, 120 + i, 130 + i]);
            expect(
              plan.nodes.where((n) => n.siteId == 'A' && n.type == 'pc'),
              hasLength(57 + 2 * i),
            );
            expect(
              plan.nodes.where((n) => n.siteId == 'B' && n.type == 'pc'),
              hasLength(32 + 2 * i),
            );
            expect(
              CiscoAdapter.render(plan).values.fold<int>(
                0,
                (acc, c) => acc + RegExp('ip dhcp pool ').allMatches(c).length,
              ),
              3,
            );
            expect(
              plan.links.where(
                (l) => l.a.startsWith('R') && l.b.startsWith('R'),
              ),
              hasLength(1),
            );
          } else if (kind == 'ospf') {
            expect(
              plan.links.where(
                (l) => l.a.startsWith('R') && l.b.startsWith('R'),
              ),
              hasLength(3),
            );
            expect(
              plan.nodes.where((n) => n.type == 'server' && n.siteId == '1'),
              hasLength(1),
            );
            expect(cli['R1'], isNot(contains('ip helper-address')));
            expect(cli['R2'], contains('ip helper-address'));
            expect(cli['R3'], contains('ip helper-address'));
            expect(
              plan.routingInstances.every((r) => r.ospfAreas.single == 0),
              true,
            );
          } else {
            expect(plan.links.where((l) => l.isSerial), hasLength(2));
            expect(plan.links.where((l) => l.isSerial).map((l) => l.dceEnd), [
              'a',
              'a',
            ]);
            expect(RegExp(r'clock rate ').allMatches(cli['R1']!), hasLength(1));
            expect(RegExp(r'clock rate ').allMatches(cli['R2']!), hasLength(1));
            expect(cli['R3'], isNot(contains('clock rate')));
            for (final r in ['R1', 'R2', 'R3']) {
              expect(
                cli[r],
                allOf(contains('version 2'), contains('no auto-summary')),
              );
            }
          }
        }
      },
    );
  }
  test(
    'omitted, overlapping, insufficient, and ambiguous inputs produce no draft',
    () {
      RoutedDraftSeed pick(String f) {
        final row = all.firstWhere(
          (r) => r['family'] == f && r['lang'] == 'en',
        );
        return RoutedDraftSeed.parse(row['prompt'] as String, false)!;
      }

      expect(RoutedDraftSeed.placement('yes'), isNull);
      expect(
        RoutedDraftSeed.placement('Science in A, Library in A, Admin in A'),
        isNull,
      );
      expect(
        RoutedDraftSeed.placement('العلوم في أ، المكتبة في ب، الإدارة في ب'),
        [0, 1, 1],
      );
      expect(pick('campus').draft('p'), isNull);
      expect(pick('serial').draft('p'), isNull);
      expect(
        pick('serial').draft('p', serialLan: pick('serial').parent),
        isNull,
      );
      expect(pick('serial').draft('p', serialLan: '172.30.0.0/28'), isNull);
      expect(
        RoutedDraftSeed.parse('Explain the OSPF triangle.', false),
        isNull,
      );
    },
  );
}
