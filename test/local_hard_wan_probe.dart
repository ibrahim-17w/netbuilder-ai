import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/read_only_network_advice.dart';

void main() {
  test('frozen WAN simultaneous upload', () {
    final rows =
        (jsonDecode(
                  File(
                    '.dart_tool/netbuilder_hard_1000/fixture.json',
                  ).readAsStringSync(),
                )
                as List)
            .cast<Map>()
            .where((r) => r['family'] == 'wan-busy')
            .toList();
    expect(rows.length, 40);
    final bad = [];
    for (final r in rows) {
      final p = r['prompt'] as String;
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      final n = r['n'];
      if (!a.text.startsWith(
            r['lang'] == 'ar' ? '$n ميغابت/ث فوق' : '$n Mbps over',
          ) ||
          a.repairedPlan != null) {
        bad.add(r['id']);
      }
    }
    expect(bad, isEmpty);
    final p = rows.first['prompt'] as String;
    String? a(String s) => ReadOnlyNetworkAdvice.authority(s, arabic: false);
    expect(
      a(p.replaceFirst('25 Mbps', '31 Mbps')),
      startsWith('0 Mbps of upload headroom'),
    );
    expect(
      a(p.replaceFirst('25 Mbps', '40 Mbps')),
      startsWith('9 Mbps of upload headroom'),
    );
    for (final x in [
      p.replaceFirst('25 Mbps', '25 MBps'),
      p.replaceFirst('at the same time', 'on different days'),
      '$p Build a new network.',
    ]) {
      expect(a(x), isNull);
    }
  });
}
