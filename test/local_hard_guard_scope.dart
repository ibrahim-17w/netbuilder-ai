// These tests and probes print what they measure; the output is the result.
// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  test('bounded advice and defer polarity', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>();
    final bad = [];
    var n = 0;
    for (final r in rows.where(
      (r) => [
        'same-hop',
        'tag-pvid',
        'dhcp-relay',
        'campus',
        'vlan-site',
      ].contains(r['family']),
    )) {
      n++;
      final p = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      final en = r['lang'] == 'en';
      final token = switch (r['family']) {
        'same-hop' => en ? 'shared router' : 'الراوتر المشترك',
        'tag-pvid' => 'PVID',
        'dhcp-relay' => en ? 'DHCP relay' : 'DHCP relay',
        _ => '',
      };
      final ok = token.isEmpty
          ? ReadOnlyNetworkAdvice.defersExport(p) &&
                !a.text.contains('Which one? Say')
          : a.text.contains(token) && a.repairedPlan == null;
      if (!ok) bad.add(r['id']);
    }
    print('pass ${n - bad.length}/$n');
    expect(bad, isEmpty);
    expect(
      ReadOnlyNetworkAdvice.defersExport('Export the Packet Tracer plan now.'),
      isFalse,
    );
  });
}
