import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/wifi_roam_evidence.dart';

const scope =
    'Wi-Fi roam review: client=laptop interface=wlan0 session=boot-1 profile=7 at=2026-12-29T12:00:40Z';
const a =
    '2026-12-29T12:00:03Z laptop/wlan0 session=boot-1 <3>CTRL-EVENT-CONNECTED - Connection to 02:00:00:00:00:01 completed [id=7 id_str=]';
const down =
    '2026-12-29T12:00:05Z laptop/wlan0 session=boot-1 CTRL-EVENT-DISCONNECTED bssid=02:00:00:00:00:01 reason=3 locally_generated=1';
const b =
    '2026-12-29T12:00:09Z laptop/wlan0 session=boot-1 CTRL-EVENT-CONNECTED - Connection to 02:00:00:00:00:02 completed [id=7 id_str=]';
const scan =
    '2026-12-29T12:00:07Z laptop/wlan0 session=boot-1 CTRL-EVENT-SCAN-RESULTS';
String ask(List<String> rows, {bool ar = false}) =>
    WifiRoamEvidence.reply([scope, ...rows].join('\n'), arabic: ar)!;
void main() {
  test(
    'correlates completed BSSID move and reports event delta, not downtime',
    () {
      final raw = [scope, a, down, scan, b].join('\n');
      final result = OfflineAssistantService.reply(
        rawText: raw,
        normalized: raw,
        target: 'packet-tracer',
      );
      expect(result.readOnlyDiagnostics, isTrue);
      expect(result.repairedPlan, isNull);
      expect(result.text, contains('changed BSSID'));
      expect(result.text, contains('interval: 4 seconds'));
      expect(result.text, contains('not measured traffic downtime'));
      expect(result.text, contains('1 scan or off-scope row'));
      expect(result.text, contains('do not establish a roam trigger'));
    },
  );
  test('logs missing a disconnect do not prove continuity', () {
    final result = ask([a, b]);
    expect(result, contains('changed BSSID'));
    expect(result, contains('does not prove no interruption'));
    expect(result, isNot(contains('interval')));
    expect(
      ask([a, down, b.replaceFirst(':02 completed', ':01 completed')]),
      contains('not evidence of a move'),
    );
    expect(ask([a, scan]), contains('No verified change'));
  });
  test(
    'off-scope event and session, profile or order changes are not borrowed',
    () {
      expect(
        ask([a, b.replaceFirst('laptop/wlan0', 'other/wlan0')]),
        contains('No verified change'),
      );
      expect(
        ask([a, b.replaceFirst('boot-1', 'boot-2')]),
        contains('sequence ambiguous'),
      );
      expect(
        ask([a, b.replaceFirst('id=7', 'id=8')]),
        contains('sequence ambiguous'),
      );
      expect(ask([b, a]), contains('out of order'));
      expect(
        ask([a, down.replaceFirst(':01 reason', ':03 reason'), b]),
        contains('No verified change'),
      );
      expect(
        ask([a, b.replaceFirst('12:00:09Z', '11:55:09Z')]),
        contains('No verified change'),
      );
    },
  );
  test('same logged second does not mean zero downtime', () {
    final result = ask([a, down, b.replaceFirst('12:00:09Z', '12:00:05Z')]);
    expect(result, contains('same logged second'));
    expect(result, isNot(contains('interval: 0 seconds')));
    expect(ask([a, b], ar: true), contains('غيّر العميل BSSID'));
    expect(
      WifiRoamEvidence.reply('An AP is close to the user', arabic: false),
      isNull,
    );
  });
}
