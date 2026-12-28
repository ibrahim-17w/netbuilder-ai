import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/widgets/pkt_guided_ping_fix.dart';
import 'package:net_builder/services/pkt/pkt_route_evidence.dart';

void main() {
  Future<void> open(WidgetTester t, {PingObservation? observed}) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PktGuidedPingFix(
            snapshot: {
              'devices': [],
              'interfaces': [
                {'device': 'R2', 'ip': '10.0.0.5'},
                {
                  'device': 'PC92',
                  'ip': '192.168.10.16',
                  'gateway': '192.168.10.1',
                },
              ],
            },
            source: 'PC49',
            destination: 'PC92',
            sourceIp: '192.168.13.13',
            destinationIp: '192.168.10.16',
            predicted: 'Likely reachable',
            observation: observed,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String s) async {
    final f = find.text(s);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  final campus = PingObservation(false, true, [
    '192.168.13.1',
    '10.0.0.5',
    '*',
  ], DateTime.utc(2026));
  testWidgets('PC49 -> PC92 narrows R2 without asserting missing gateway', (
    t,
  ) async {
    await open(t, observed: campus);
    await tap(t, 'Yes, allow ping');
    expect(find.text('Saved interface owner: R2'), findsOneWidget);
    expect(find.textContaining('show ip route 192.168.13.13'), findsOneWidget);
    await tap(t, 'Directly connected');
    expect(
      find.textContaining('ping 192.168.10.1\nping 192.168.10.16\nshow ip arp'),
      findsOneWidget,
    );
    await tap(t, 'Missing or incomplete');
    expect(find.textContaining('a clue, not proof'), findsOneWidget);
    await tap(t, 'Review a verified access VLAN mismatch');
    final button = find.widgetWithText(OutlinedButton, 'Preview correction');
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);
    Future<void> input(String key, String value) async {
      final f = find.byKey(ValueKey(key));
      await t.ensureVisible(f);
      await t.enterText(f, value);
      await t.pumpAndSettle();
    }

    await input('edge-id', 'SW6 Fa0/3');
    await input('edge-current', '10');
    await input('edge-expected', '10');
    await tap(
      t,
      'I confirmed the host cable, access mode and intended VLAN assignment.',
    );
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);
    await input('edge-expected', '20');
    await tap(t, 'Preview correction');
    expect(
      find.textContaining('SW6 Fa0/3: VLAN 10 → VLAN 20.'),
      findsOneWidget,
    );
    await input('edge-current', '4095');
    expect(t.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.textContaining('Proposed change for'), findsNothing);
  });
  testWidgets('intentional isolation does not offer configuration repair', (
    t,
  ) async {
    await open(t, observed: campus);
    await tap(t, 'Keep isolated');
    expect(find.textContaining('Keep the isolation policy'), findsOneWidget);
    expect(find.textContaining('show ip route'), findsNothing);
    expect(find.text('Preview correction'), findsNothing);
  });
  testWidgets('absent or passing runtime evidence not treated as a failure', (
    t,
  ) async {
    await open(t);
    expect(
      find.textContaining('No failure has been established'),
      findsOneWidget,
    );
    await open(
      t,
      observed: PingObservation(true, true, [], DateTime.utc(2026)),
    );
    expect(
      find.textContaining('No connectivity repair is justified'),
      findsOneWidget,
    );
    expect(find.text('Preview correction'), findsNothing);
  });
}
