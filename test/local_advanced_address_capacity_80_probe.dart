import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/beginner_remaining_budget.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  const ipv6 =
      'An office gets an IPv6 /64. It needs 2 equal /64 LANs. How many /64 LAN slots remain after those have been assigned?';
  const ipv4 =
      'An ordinary IPv4 /30 LAN has one IP gateway and 2 addresses reserved for infrastructure. Exclude network and broadcast. How many IP addresses are left for clients?';
  test('ordinary explicit address-capacity overdraw is bounded', () {
    for (final q in [ipv6, ipv4]) {
      final a = BeginnerRemainingBudget.explicitAddressRemainder(
        q,
        arabic: false,
      );
      expect(a, startsWith('Remaining 0'));
      expect(a, contains('by 1'));
      expect(
        BeginnerRemainingBudget.explicitAddressRemainder(
          '$q Build and export it.',
          arabic: false,
        ),
        isNull,
      );
    }
    expect(
      BeginnerRemainingBudget.explicitAddressRemainder(
        ipv4.replaceFirst('/30', '/31'),
        arabic: false,
      ),
      isNull,
    );
    expect(
      BeginnerRemainingBudget.explicitAddressRemainder(
        'How many /64 networks?',
        arabic: false,
      ),
      isNull,
    );
  });

  test('80 frozen advanced addresses use actual offline assistant', () async {
    final data =
        jsonDecode(
              await File(
                '.dart_tool/netbuilder_advanced_alt1000/fixture.json',
              ).readAsString(),
            )
            as List;
    final cases = data
        .where(
          (e) => const {
            'ipv6-site-capacity',
            'vlsm-gateway-capacity',
          }.contains(e['family']),
        )
        .toList();
    expect(cases, hasLength(80));
    for (final r in cases) {
      final q = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(a.intent, 'howto', reason: r['id'] as String);
      expect(a.repairedPlan, isNull, reason: r['id'] as String);
      expect(
        a.text,
        startsWith(
          '${r['lang'] == 'ar' ? 'بقي ' : 'Remaining '}${r['expected']} ',
        ),
        reason: r['id'] as String,
      );
    }
  });
}
