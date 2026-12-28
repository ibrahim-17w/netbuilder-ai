import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/physical_port_layouts.dart';

void main() {
  final rows =
      (jsonDecode(
                File(
                  '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
                ).readAsStringSync(),
              )
              as List)
          .where(
            (r) => const {
              'switch-capacity-ceiling',
              'access-port-vs-demand',
            }.contains(r['family']),
          )
          .toList();
  test(
    '80 frozen switch sizing prompts included',
    () => expect(rows, hasLength(80)),
  );
  test('sizing cannot infer ambiguous wiring, uplinks or permission', () {
    final min =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'switch-capacity-ceiling' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    final proposal =
        rows.firstWhere(
              (r) =>
                  r['family'] == 'access-port-vs-demand' &&
                  r['lang'] == 'en' &&
                  r['style'] == 'clean',
            )['prompt']
            as String;
    expect(
      PhysicalPortLayouts.proposalSizing(
        min.replaceFirst('23 ordinary', '0 ordinary'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      PhysicalPortLayouts.proposalSizing(
        min.replaceFirst(
          'after its own uplink is already reserved',
          'before its uplink is known',
        ),
        arabic: false,
      ),
      isNull,
    );
    expect(
      PhysicalPortLayouts.proposalSizing(
        proposal.replaceFirst('Wi-Fi-only', 'mixed wired and Wi-Fi'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      PhysicalPortLayouts.proposalSizing(
        proposal.replaceFirst("don't save/export", 'save and export'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      PhysicalPortLayouts.proposalSizing(
        '$proposal Buy this switch.',
        arabic: false,
      ),
      isNull,
    );
  });
  for (final r in rows) {
    test('switch proposal sizing offline ${r['id']}', () {
      final q = r['prompt'] as String,
          ar = r['lang'] == 'ar',
          n = r['expected'];
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      final count = r['family'] == 'switch-capacity-ceiling';
      expect(
        a.text,
        startsWith(
          count
              ? (ar ? 'الحد الأدنى: $n سويتش.' : 'Minimum: $n switches.')
              : (ar ? 'نقص المنافذ: $n.' : 'Port shortfall: $n.'),
        ),
      );
      expect(a.intent, 'howto');
      expect(a.repairedPlan, isNull);
    });
  }
}
